import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import 'decrypt_required_gate.dart';

/// 数据库未连接时显示引导页；自动同步临时关闭数据库时保留 [child]。
class DatabaseSyncGate extends StatelessWidget {
  const DatabaseSyncGate({
    super.key,
    required this.child,
    required this.gate,
    this.blockInputWhileSyncing = false,
  });

  static const String syncingLabel = '正在同步数据库';

  final Widget child;
  final DecryptRequiredGate gate;
  final bool blockInputWhileSyncing;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final monitor = appState.groupMonitor;
    return ListenableBuilder(
      listenable: monitor,
      builder: (context, _) {
        final connected = appState.databaseService.isConnected;
        final syncing = !connected && monitor.isSyncingDatabase;
        if (!connected && !syncing) return gate;

        // 保持同一棵子树，避免同步前后丢失页面状态。
        return Stack(
          fit: StackFit.passthrough,
          children: [
            AbsorbPointer(
              absorbing: syncing && blockInputWhileSyncing,
              child: child,
            ),
            if (syncing)
              const Positioned(
                top: 12,
                right: 16,
                child: IgnorePointer(child: _SyncingBadge()),
              ),
          ],
        );
      },
    );
  }
}

class _SyncingBadge extends StatelessWidget {
  const _SyncingBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 2,
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              DatabaseSyncGate.syncingLabel,
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}
