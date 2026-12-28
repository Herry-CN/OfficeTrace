import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:leadtrace/models/chat_session.dart';
import 'package:leadtrace/pages/chat_page.dart';
import 'package:leadtrace/pages/group_monitor_page.dart';
import 'package:leadtrace/pages/home_page.dart';
import 'package:leadtrace/providers/app_state.dart';
import 'package:leadtrace/services/database_service.dart';
import 'package:leadtrace/services/incremental_decrypt_service.dart';
import 'package:leadtrace/services/lead/ai_client_service.dart';
import 'package:leadtrace/services/lead/group_monitor_controller.dart';
import 'package:leadtrace/services/lead/lead_store.dart';
import 'package:leadtrace/widgets/database_sync_gate.dart';

class _FakeDb extends DatabaseService {
  bool connected = true;

  @override
  bool get isConnected => connected;

  @override
  Future<List<ChatSession>> getSessions({
    int? limit,
    bool groupsOnly = false,
    bool enrichNames = true,
  }) async => const [];
}

class _FakeAi extends AiClientService {
  @override
  Future<void> loadFromConfig() async {
    isReady = true;
  }
}

class _HeldDecrypt implements IncrementalDecryptRunner {
  _HeldDecrypt(this.db);

  final _FakeDb db;
  late final release = Completer<void>();

  @override
  Future<IncrementalDecryptResult> runIncrementalUpdate({
    required DatabaseService databaseService,
    required Future<void> Function() reconnectDatabase,
    void Function(String status)? onStatus,
    void Function(int done, int total, String fileName)? onProgress,
    bool Function()? shouldCancel,
  }) async {
    db.connected = false;
    await release.future;
    await reconnectDatabase();
    return const IncrementalDecryptResult(
      scannedCount: 1,
      needsUpdateCount: 1,
      updatedCount: 1,
      failedCount: 0,
    );
  }
}

void main() {
  late _FakeDb db;
  late _HeldDecrypt decrypt;
  late GroupMonitorController monitor;
  late AppState app;
  late bool reconnectWorks;

  setUp(() {
    SharedPreferences.setMockInitialValues({'privacy_accepted': true});
    PackageInfo.setMockInitialValues(
      appName: 'LeadTrace',
      packageName: 'leadtrace',
      version: '1.0.2',
      buildNumber: '3',
      buildSignature: '',
    );
    reconnectWorks = true;
    db = _FakeDb();
    decrypt = _HeldDecrypt(db);
    monitor = GroupMonitorController(
      databaseService: db,
      aiClient: _FakeAi(),
      store: LeadStore(filePathOverride: 'unused-sync-gate.json'),
      decryptService: decrypt,
      reconnectDatabase: () async => db.connected = reconnectWorks,
    );
    app = AppState(databaseService: db, groupMonitor: monitor);
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: ThemeData(
            dividerTheme: const DividerThemeData(color: Colors.grey),
          ),
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> startSync(WidgetTester tester) async {
    monitor.setSyncEnabled(true);
    app.setLoading(true);
    await tester.pump();
  }

  Future<void> finishRound(WidgetTester tester) async {
    decrypt.release.complete();
    await tester.pump();
    app.setLoading(false);
    await tester.pump();
  }

  Future<void> stopSync(WidgetTester tester) async {
    monitor.setSyncEnabled(false);
    if (!decrypt.release.isCompleted) decrypt.release.complete();
    await tester.pump(const Duration(seconds: 1));
  }

  final badge = find.text(DatabaseSyncGate.syncingLabel);

  testWidgets('group monitor stays visible while syncing', (tester) async {
    await pumpPage(tester, const GroupMonitorPage());
    expect(find.text('自动同步'), findsOneWidget);

    await startSync(tester);
    expect(find.text('自动同步'), findsOneWidget);
    expect(badge, findsOneWidget);
    expect(find.text('需要先连接数据库'), findsNothing);

    await finishRound(tester);
    expect(find.text('自动同步'), findsOneWidget);
    expect(badge, findsNothing);

    await stopSync(tester);
  });

  testWidgets('group monitor shows guide when sync is off', (tester) async {
    db.connected = false;
    await pumpPage(tester, const GroupMonitorPage());
    expect(find.text('需要先连接数据库'), findsOneWidget);
    expect(badge, findsNothing);
  });

  testWidgets('group monitor shows guide after reconnect fails', (
    tester,
  ) async {
    reconnectWorks = false;
    await pumpPage(tester, const GroupMonitorPage());
    await startSync(tester);
    expect(badge, findsOneWidget);

    await finishRound(tester);
    expect(find.text('需要先连接数据库'), findsOneWidget);
    expect(badge, findsNothing);

    await stopSync(tester);
  });

  testWidgets('chat page stays visible while syncing', (tester) async {
    app.setCurrentPage('chat');
    await pumpPage(tester, const HomePage());
    await tester.pump(const Duration(milliseconds: 400));
    final chat = tester.state(find.byType(ChatPage));

    await startSync(tester);
    expect(tester.state(find.byType(ChatPage)), same(chat));
    expect(badge, findsOneWidget);
    expect(find.text('需要先完成解密'), findsNothing);
    expect(find.text('数据库未连接'), findsNothing);
    expect(find.byKey(const ValueKey('loading_overlay')), findsNothing);

    await finishRound(tester);
    expect(tester.state(find.byType(ChatPage)), same(chat));
    expect(badge, findsNothing);

    await stopSync(tester);
    db.connected = false;
    app.setLoading(false);
    await tester.pump();
    expect(find.text('需要先完成解密'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
