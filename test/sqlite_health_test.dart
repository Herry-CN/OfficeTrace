import 'package:flutter_test/flutter_test.dart';
import 'package:leadtrace/utils/sqlite_health.dart';

void main() {
  group('SqliteHealth', () {
    test('detects malformed / SQLITE_CORRUPT messages', () {
      expect(
        SqliteHealth.isCorruptError(
          Exception(
            'SqfliteFfiException(sqlite_error: 11, , SqliteException(11): '
            'database disk image is malformed',
          ),
        ),
        isTrue,
      );
      expect(
        SqliteHealth.isCorruptError('SQLITE_CORRUPT: page 3'),
        isTrue,
      );
      expect(SqliteHealth.isCorruptError('磁盘被占用'), isFalse);
      expect(SqliteHealth.isCorruptError(null), isFalse);
    });

    test('userFacingMessage mentions pause and leads safety', () {
      final msg = SqliteHealth.userFacingMessage(
        dbPath: r'C:\Users\hearl\Documents\EchoTrace\LyraHerry\message_0.db',
      );
      expect(msg, contains('损坏'));
      expect(msg, contains('暂停'));
      expect(msg, contains('商机'));
      expect(msg, contains('message_0.db'));
    });
  });
}
