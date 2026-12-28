import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:leadtrace/services/config_migration.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ConfigMigration.sqliteQuickCheckOverride = null;
    temp = await Directory.systemTemp.createTemp('docs_repair_');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDown(() async {
    ConfigMigration.sqliteQuickCheckOverride = null;
    if (await temp.exists()) {
      try {
        await temp.delete(recursive: true);
      } catch (_) {
        // Windows 偶发文件锁，忽略清理失败
      }
    }
  });

  Future<void> writeTinySqlite(String path, {int payloadBytes = 64}) async {
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('CREATE TABLE t(x INTEGER, blob BLOB)');
    await db.insert('t', {
      'x': 1,
      'blob': Uint8List(payloadBytes)..fillRange(0, payloadBytes, 7),
    });
    await db.close();
  }

  test('repair moves leads and promotes nested echotrace dbs', () async {
    final wrongDocs = Directory(p.join(temp.path, 'EchoTrace', 'Acct'));
    await wrongDocs.create(recursive: true);
    final nestedAccount = Directory(
      p.join(wrongDocs.path, 'EchoTrace', 'Acct'),
    );
    await nestedAccount.create(recursive: true);

    final leadsDir = Directory(p.join(wrongDocs.path, 'LeadTrace'));
    await leadsDir.create(recursive: true);
    final leadsFile = File(p.join(leadsDir.path, 'leads.json'));
    await leadsFile.writeAsString(jsonEncode([
      {'id': '1', 'title': 'keep-me'},
    ]));

    final nestedDbPath = p.join(nestedAccount.path, 'message_1.db');
    await writeTinySqlite(nestedDbPath, payloadBytes: 4096);

    final oldTargetDir = Directory(p.join(temp.path, 'EchoTrace', 'Acct'));
    await oldTargetDir.create(recursive: true);
    final oldDbPath = p.join(oldTargetDir.path, 'message_1.db');
    await writeTinySqlite(oldDbPath, payloadBytes: 8);

    SharedPreferences.setMockInitialValues({
      'documents_path': wrongDocs.path,
      'database_path': r'C:\xwechat_files',
    });
    final prefs = await SharedPreferences.getInstance();

    final repaired =
        await ConfigMigration.repairNestedDocumentsPathIfNeeded(prefs: prefs);
    expect(repaired, isTrue);
    expect(prefs.getString('documents_path'), temp.path);

    final migratedLeads = File(p.join(temp.path, 'LeadTrace', 'leads.json'));
    expect(await migratedLeads.exists(), isTrue);
    expect(await migratedLeads.readAsString(), contains('keep-me'));

    final promoted = File(p.join(temp.path, 'EchoTrace', 'Acct', 'message_1.db'));
    expect(await promoted.exists(), isTrue);
    expect(await promoted.length(), greaterThan(100));
  });

  test('promote skips corrupt source db', () async {
    final wrongDocs = Directory(p.join(temp.path, 'EchoTrace', 'Acct'));
    await wrongDocs.create(recursive: true);
    final nestedAccount = Directory(
      p.join(wrongDocs.path, 'EchoTrace', 'Acct'),
    );
    await nestedAccount.create(recursive: true);

    final corrupt = File(p.join(nestedAccount.path, 'message_0.db'));
    await corrupt.writeAsBytes(List<int>.filled(8192, 9));

    final oldTargetDir = Directory(p.join(temp.path, 'EchoTrace', 'Acct'));
    await oldTargetDir.create(recursive: true);
    final healthyPath = p.join(oldTargetDir.path, 'message_0.db');
    await writeTinySqlite(healthyPath, payloadBytes: 32);
    final beforeLen = await File(healthyPath).length();

    SharedPreferences.setMockInitialValues({
      'documents_path': wrongDocs.path,
    });
    final prefs = await SharedPreferences.getInstance();

    final repaired =
        await ConfigMigration.repairNestedDocumentsPathIfNeeded(prefs: prefs);
    expect(repaired, isTrue);
    expect(await File(healthyPath).length(), beforeLen);
  });

  test('quarantineDoubledEchoTraceDirs moves nested EchoTrace outside', () async {
    final account = Directory(p.join(temp.path, 'EchoTrace', 'LyraHerry'));
    final doubled = Directory(p.join(account.path, 'EchoTrace', 'LyraHerry'));
    await doubled.create(recursive: true);
    await File(p.join(doubled.path, 'message_0.db')).writeAsBytes([1, 2, 3]);

    final n = await ConfigMigration.quarantineDoubledEchoTraceDirs(temp.path);
    expect(n, 1);
    expect(await Directory(p.join(account.path, 'EchoTrace')).exists(), isFalse);
    expect(account.listSync(), isEmpty);

    final quarantined = Directory(ConfigMigration.quarantineRoot(temp.path))
        .listSync()
        .whereType<Directory>()
        .toList();
    expect(quarantined, hasLength(1));
    final moved = quarantined.single.path;
    expect(p.isWithin(p.join(temp.path, 'EchoTrace'), moved), isFalse);
    expect(p.basename(moved), startsWith('EchoTrace_quarantine_doubled_LyraHerry_'));
    expect(
      await File(p.join(moved, 'LyraHerry', 'message_0.db')).readAsBytes(),
      [1, 2, 3],
    );
  });

  test('repair is no-op for healthy documents path', () async {
    SharedPreferences.setMockInitialValues({
      'documents_path': temp.path,
    });
    final prefs = await SharedPreferences.getInstance();
    final repaired =
        await ConfigMigration.repairNestedDocumentsPathIfNeeded(prefs: prefs);
    expect(repaired, isFalse);
    expect(prefs.getString('documents_path'), temp.path);
  });
}
