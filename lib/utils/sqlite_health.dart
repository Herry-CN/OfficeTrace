import 'dart:io';

import 'package:sqflite_common/sqflite.dart';

/// SQLite 损坏检测与快速完整性检查。
class SqliteHealth {
  SqliteHealth._();

  static final RegExp _corruptPattern = RegExp(
    r'database disk image is malformed|SQLITE_CORRUPT|sqlite_error:\s*11\b|SqliteException\(11\)',
    caseSensitive: false,
  );

  /// 是否为 SQLITE_CORRUPT / malformed 类错误。
  static bool isCorruptError(Object? error) {
    if (error == null) return false;
    return _corruptPattern.hasMatch(error.toString());
  }

  /// 对已打开的数据库执行 `PRAGMA quick_check`（比 full integrity_check 更快）。
  /// 返回 true 表示看起来健康；失败或非 ok 返回 false。
  static Future<bool> quickCheckOk(Database db) async {
    try {
      final rows = await db.rawQuery('PRAGMA quick_check');
      if (rows.isEmpty) return false;
      final value = rows.first.values.first?.toString().toLowerCase() ?? '';
      return value == 'ok';
    } catch (e) {
      if (isCorruptError(e)) return false;
      // 个别只读/定制 tokenizer 场景可能失败，不视为损坏
      return true;
    }
  }

  /// 以只读方式打开 [path] 并做 quick_check；用完即关。
  static Future<bool> fileQuickCheckOk(
    String path, {
    Future<Database> Function(String path)? openReadonly,
  }) async {
    final file = File(path);
    if (!await file.exists()) return false;
    Database? db;
    try {
      if (openReadonly != null) {
        db = await openReadonly(path);
      } else {
        db = await openDatabase(
          path,
          readOnly: true,
          singleInstance: false,
        );
      }
      return await quickCheckOk(db);
    } catch (_) {
      return false;
    } finally {
      try {
        await db?.close();
      } catch (_) {}
    }
  }

  /// 面向用户的简短说明。
  static String userFacingMessage({String? dbPath}) {
    final where = (dbPath == null || dbPath.isEmpty)
        ? '微信消息数据库'
        : dbPath;
    return '消息数据库已损坏（SQLITE_CORRUPT）：$where。'
        '请到「数据管理」重新增量解密该账号；自动同步已暂停以免反复弹窗。'
        '商机数据不会因此被删除。';
  }
}
