import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../utils/documents_path_normalizer.dart';
import '../utils/sqlite_health.dart';

/// 从旧版 EchoTrace 的 SharedPreferences 迁移到 LeadTrace。
///
/// Windows 上 SharedPreferences 目录为 `%APPDATA%\<CompanyName>\<ProductName>`，
/// 产品名从 echotrace 改为 LeadTrace 后会变成全新空配置，导致找不到数据库。
class ConfigMigration {
  static const _legacyRelativePaths = <String>[
    'com.example\\echotrace\\shared_preferences.json',
    'com.example\\EchoTrace\\shared_preferences.json',
  ];

  /// 测试可注入：覆盖 promote 前的 SQLite 健康检查。
  static Future<bool> Function(String path)? sqliteQuickCheckOverride;

  /// 纠正误选的 documents_path，并把误路径下的 LeadTrace 商机/事件文件迁到正确位置。
  ///
  /// 同时把 `旧根/EchoTrace/<账号>/*.db` 提升到 `新根/EchoTrace/<账号>/`
  /// （仅当源文件更新或明显更大、且源库 quick_check 通过时），
  /// 避免纠正路径后仍读到过期的小副本，也避免把损坏的大文件盖掉健康副本。
  ///
  /// 返回是否发生了路径修复（不含文件拷贝失败的情况仍可能为 true）。
  static Future<bool> repairNestedDocumentsPathIfNeeded({
    SharedPreferences? prefs,
  }) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final raw = store.getString('documents_path');
    final fixed = DocumentsPathNormalizer.repairedRootOrNull(raw);
    if (fixed == null || raw == null) return false;

    final fromRoot = raw.trim();
    await _migrateLeadTraceFiles(fromDocsRoot: fromRoot, toDocsRoot: fixed);
    await _promoteNestedEchoTraceDbs(fromDocsRoot: fromRoot, toDocsRoot: fixed);
    await quarantineDoubledEchoTraceDirs(fixed);
    await store.setString('documents_path', fixed);
    return true;
  }

  /// 隔离目录的根，与 `EchoTrace` 同级，避免被当作账号数据读取。
  static const String quarantineRootName = 'EchoTrace_quarantine';

  static String quarantineRoot(String documentsRoot) =>
      p.join(documentsRoot, quarantineRootName);

  /// 把 `Documents/EchoTrace/<账号>/EchoTrace` 翻倍目录移到
  /// `Documents/EchoTrace_quarantine/` 下，避免读库扫到损坏副本。
  ///
  /// 返回成功移动的目录数量。
  static Future<int> quarantineDoubledEchoTraceDirs(String documentsRoot) async {
    final echo = Directory(p.join(documentsRoot, 'EchoTrace'));
    if (!await echo.exists()) return 0;
    var count = 0;
    await for (final entity in echo.list()) {
      if (entity is! Directory) continue;
      final accountName = p.basename(entity.path);
      if (accountName.isEmpty ||
          accountName.startsWith('.') ||
          accountName.startsWith('_backup') ||
          accountName.startsWith('EchoTrace_quarantine')) {
        continue;
      }
      final doubled = Directory(p.join(entity.path, 'EchoTrace'));
      if (!await doubled.exists()) continue;
      final dest = p.join(
        quarantineRoot(documentsRoot),
        'EchoTrace_quarantine_doubled_${accountName}_'
            '${DateTime.now().millisecondsSinceEpoch}',
      );
      try {
        await Directory(quarantineRoot(documentsRoot)).create(recursive: true);
        await doubled.rename(dest);
        count++;
      } catch (_) {
        // 占用中则跳过，下次启动再试
      }
    }
    return count;
  }

  static Future<void> _migrateLeadTraceFiles({
    required String fromDocsRoot,
    required String toDocsRoot,
  }) async {
    final names = ['leads.json', 'monitor_events.json'];
    final fromDir = Directory(p.join(fromDocsRoot, 'LeadTrace'));
    final toDir = Directory(p.join(toDocsRoot, 'LeadTrace'));
    if (!await fromDir.exists()) return;
    if (!await toDir.exists()) {
      await toDir.create(recursive: true);
    }
    for (final name in names) {
      final src = File(p.join(fromDir.path, name));
      final dst = File(p.join(toDir.path, name));
      if (!await src.exists()) continue;
      if (await dst.exists()) {
        final srcLen = await src.length();
        final dstLen = await dst.length();
        // 目标已有更大或相等文件则不覆盖，避免丢商机
        if (dstLen >= srcLen) continue;
      }
      await src.copy(dst.path);
    }
  }

  static Future<void> _promoteNestedEchoTraceDbs({
    required String fromDocsRoot,
    required String toDocsRoot,
  }) async {
    final nestedEcho = Directory(p.join(fromDocsRoot, 'EchoTrace'));
    if (!await nestedEcho.exists()) return;

    await for (final entity in nestedEcho.list()) {
      if (entity is! Directory) continue;
      final accountName = p.basename(entity.path);
      if (accountName.isEmpty || accountName.startsWith('.')) continue;
      final targetDir = Directory(p.join(toDocsRoot, 'EchoTrace', accountName));
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      await for (final fileEntity in entity.list()) {
        if (fileEntity is! File) continue;
        if (!fileEntity.path.toLowerCase().endsWith('.db')) continue;
        final name = p.basename(fileEntity.path);
        final dst = File(p.join(targetDir.path, name));
        try {
          final srcStat = await fileEntity.stat();
          if (srcStat.size <= 0) continue;
          if (await dst.exists()) {
            final dstStat = await dst.stat();
            final newer = srcStat.modified.isAfter(dstStat.modified);
            final muchLarger = srcStat.size > dstStat.size * 2;
            if (!newer && !muchLarger) continue;
          }
          // 损坏源绝不能提升：否则会用 malformed 大文件盖掉仍可读的小副本
          if (!await _sqliteQuickCheckOk(fileEntity.path)) {
            continue;
          }
          if (await dst.exists()) {
            // 备份将被替换的旧副本，避免不可逆覆盖
            final bak = File(
              '${dst.path}.prepromote.${DateTime.now().millisecondsSinceEpoch}',
            );
            try {
              await dst.rename(bak.path);
            } catch (_) {
              await dst.copy(bak.path);
            }
          }
          await fileEntity.copy(dst.path);
        } catch (_) {
          // 单文件失败不影响其余迁移
        }
      }
    }
  }

  static Future<bool> _sqliteQuickCheckOk(String path) async {
    final override = sqliteQuickCheckOverride;
    if (override != null) {
      return override(path);
    }
    try {
      sqfliteFfiInit();
      return SqliteHealth.fileQuickCheckOk(
        path,
        openReadonly: (dbPath) => databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            readOnly: true,
            singleInstance: false,
          ),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// 若当前缺少 database_path，则从旧 EchoTrace 配置导入关键项。
  /// 返回迁移写入的键数量；0 表示未迁移。
  static Future<int> migrateFromEchoTraceIfNeeded({
    SharedPreferences? prefs,
    String? appDataRoamingOverride,
    List<String>? legacyFileOverrides,
  }) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    // 无论是否已配置，都尝试纠正翻倍的文档目录
    await repairNestedDocumentsPathIfNeeded(prefs: store);

    final currentPath = store.getString('database_path');
    if (currentPath != null && currentPath.trim().isNotEmpty) {
      return 0;
    }

    final legacy = await _loadLegacyMap(
      appDataRoamingOverride: appDataRoamingOverride,
      legacyFileOverrides: legacyFileOverrides,
    );
    if (legacy == null || legacy.isEmpty) {
      return 0;
    }

    var written = 0;
    for (final entry in legacy.entries) {
      final key = _stripFlutterPrefix(entry.key);
      if (key.isEmpty) continue;
      // 已有值（例如新同意的隐私协议）不覆盖
      if (store.containsKey(key)) continue;
      final value = entry.value;
      if (value is bool) {
        await store.setBool(key, value);
        written++;
      } else if (value is int) {
        await store.setInt(key, value);
        written++;
      } else if (value is double) {
        await store.setDouble(key, value);
        written++;
      } else if (value is String) {
        await store.setString(key, value);
        written++;
      } else if (value is List) {
        await store.setStringList(
          key,
          value.map((e) => e.toString()).toList(),
        );
        written++;
      }
    }
    return written;
  }

  static String _stripFlutterPrefix(String key) {
    const prefix = 'flutter.';
    if (key.startsWith(prefix)) {
      return key.substring(prefix.length);
    }
    return key;
  }

  static Future<Map<String, dynamic>?> _loadLegacyMap({
    String? appDataRoamingOverride,
    List<String>? legacyFileOverrides,
  }) async {
    final files = <String>[
      ...?legacyFileOverrides,
    ];
    if (files.isEmpty && Platform.isWindows) {
      final roaming = appDataRoamingOverride ??
          Platform.environment['APPDATA'] ??
          '';
      if (roaming.isNotEmpty) {
        for (final rel in _legacyRelativePaths) {
          files.add('$roaming${Platform.pathSeparator}$rel');
        }
      }
    }

    for (final path in files) {
      final file = File(path);
      if (!await file.exists()) continue;
      try {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {
        // try next candidate
      }
    }
    return null;
  }
}
