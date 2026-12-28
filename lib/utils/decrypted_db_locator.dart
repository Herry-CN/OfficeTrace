import 'dart:io';

import 'package:path/path.dart' as p;

/// 选择账号目录下用于连接的解密数据库。
///
/// 解密产物固定平铺在 `EchoTrace/<账号>/*.db`，消息库也只从这一层读取。
/// 因此这里只看账号目录根，避免选中隔离目录、备份目录或翻倍目录里的旧库。
class DecryptedDbLocator {
  DecryptedDbLocator._();

  /// 是否为隔离或备份目录，这类目录不能当作账号目录。
  static bool isExcludedDirName(String name) {
    final lower = name.toLowerCase();
    return lower.startsWith('echotrace_quarantine') ||
        lower.startsWith('_backup');
  }

  /// 返回账号目录根下的 `.db` 文件，`session.db` 排在最前。
  static Future<List<File>> listAccountDbFiles(Directory accountDir) async {
    final files = <File>[];
    try {
      await for (final entity in accountDir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.db')) {
          files.add(entity);
        }
      }
    } catch (_) {}

    files.sort((a, b) {
      final an = p.basename(a.path).toLowerCase();
      final bn = p.basename(b.path).toLowerCase();
      final rank = _rank(an).compareTo(_rank(bn));
      return rank != 0 ? rank : an.compareTo(bn);
    });
    return files;
  }

  static int _rank(String name) {
    if (name == 'session.db') return 0;
    if (name.contains('session')) return 1;
    return 2;
  }
}
