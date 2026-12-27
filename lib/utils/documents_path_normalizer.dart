import 'dart:io' show Platform;

import 'package:path/path.dart' as p;

/// 纠正误选到 EchoTrace / 账号目录的「文档缓存目录」。
///
/// 正确值应是文档根（如 `...\Documents`），应用会再拼 `EchoTrace/<账号>`。
/// 若用户把 `...\Documents\EchoTrace` 或 `...\EchoTrace\LyraHerry` 当成文档根，
/// 解密与读库会落到 `...\EchoTrace\LyraHerry\EchoTrace\LyraHerry\...` 的翻倍路径。
class DocumentsPathNormalizer {
  DocumentsPathNormalizer._();

  /// 剥掉末尾多余的 `EchoTrace` 或 `EchoTrace/<account>` 段，得到真正的文档根。
  static String normalizeRoot(String raw) {
    var path = p.normalize(raw.trim());
    if (path.isEmpty) return path;

    if (Platform.isWindows) {
      path = path.replaceAll('/', '\\');
    }

    // 最多剥两层：EchoTrace/<account> 再 EchoTrace
    for (var i = 0; i < 3; i++) {
      final base = p.basename(path);
      if (base.toLowerCase() == 'echotrace') {
        final parent = p.dirname(path);
        if (parent == path) break;
        path = parent;
        continue;
      }
      // .../EchoTrace/<account> 被误选为文档根
      final parent = p.dirname(path);
      if (parent != path && p.basename(parent).toLowerCase() == 'echotrace') {
        final docs = p.dirname(parent);
        if (docs != parent) {
          path = docs;
          continue;
        }
      }
      break;
    }

    return path;
  }

  /// 若 [raw] 会被规范化成不同路径，返回新路径；否则返回 null。
  static String? repairedRootOrNull(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final fixed = normalizeRoot(trimmed);
    if (_samePath(fixed, trimmed)) return null;
    return fixed;
  }

  static bool _samePath(String a, String b) {
    final na = p.normalize(a);
    final nb = p.normalize(b);
    if (Platform.isWindows) {
      return na.toLowerCase() == nb.toLowerCase();
    }
    return na == nb;
  }
}
