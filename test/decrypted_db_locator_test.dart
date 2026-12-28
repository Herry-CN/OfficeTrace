import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:leadtrace/providers/app_state.dart';
import 'package:leadtrace/services/app_path_service.dart';
import 'package:leadtrace/utils/decrypted_db_locator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late Directory account;
  late Directory quarantine;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    AppPathService.clearCache();
    docs = await Directory.systemTemp.createTemp('db_locator_');
    account = Directory(p.join(docs.path, 'EchoTrace', 'LyraHerry'));
    quarantine = Directory(
      p.join(
        account.path,
        'EchoTrace_quarantine_malformed_20261213',
        'LyraHerry',
      ),
    );
    await quarantine.create(recursive: true);
  });

  tearDown(() async {
    AppPathService.clearCache();
    try {
      await docs.delete(recursive: true);
    } catch (_) {}
  });

  Future<String> sessionDb(Directory dir) async {
    await dir.create(recursive: true);
    final path = p.join(dir.path, 'session.db');
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('CREATE TABLE SessionTable(username TEXT PRIMARY KEY)');
    await db.close();
    return path;
  }

  Future<String?> connect({String? wxid}) async {
    SharedPreferences.setMockInitialValues({
      'documents_path': docs.path,
      'database_mode': 'backup',
      if (wxid != null) 'manual_wxid': wxid,
    });
    final app = AppState();
    await app.databaseService.initialize(factory: databaseFactoryFfi);
    await app.reconnectDatabase(retryCount: 1, retryDelay: 0);
    final path = app.databaseService.isConnected
        ? app.databaseService.dbPath
        : null;
    await app.databaseService.close();
    return path;
  }

  Matcher samePath(String expected) => predicate<String?>(
    (actual) => actual != null && p.equals(actual, expected),
    'same path as $expected',
  );

  test('lists only account-root dbs with session.db first', () async {
    for (final name in [
      'contact.db',
      'session.db',
      'message_0.db',
      'session.db-wal',
    ]) {
      await File(p.join(account.path, name)).writeAsBytes([1]);
    }
    await File(p.join(quarantine.path, 'session.db')).writeAsBytes([2]);

    final files = await DecryptedDbLocator.listAccountDbFiles(account);

    expect(files.map((f) => p.basename(f.path)), [
      'session.db',
      'contact.db',
      'message_0.db',
    ]);
    expect(files.every((f) => p.equals(f.parent.path, account.path)), isTrue);
  });

  test('recognizes quarantine and backup directories', () {
    expect(
      DecryptedDbLocator.isExcludedDirName('EchoTrace_quarantine_x'),
      isTrue,
    );
    expect(
      DecryptedDbLocator.isExcludedDirName('_backup_sqlite_corrupt'),
      isTrue,
    );
    expect(DecryptedDbLocator.isExcludedDirName('LyraHerry'), isFalse);
  });

  test(
    'AppState connects to account-root session.db over quarantined one',
    () async {
      await sessionDb(quarantine);
      final root = await sessionDb(account);

      expect(await connect(wxid: 'LyraHerry_2079'), samePath(root));
    },
  );

  test('AppState never falls back to a quarantined session.db', () async {
    await sessionDb(quarantine);

    expect(await connect(wxid: 'LyraHerry_2079'), isNull);
  });

  test('AppState skips quarantine folders directly under EchoTrace', () async {
    await sessionDb(
      Directory(p.join(docs.path, 'EchoTrace', 'EchoTrace_quarantine_old')),
    );
    await sessionDb(Directory(p.join(docs.path, 'EchoTrace', '_backup_old')));
    final root = await sessionDb(account);

    expect(await connect(), samePath(root));
  });
}
