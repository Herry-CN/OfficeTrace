import 'dart:async';

import 'package:flutter/material.dart';

import '../models/lead.dart';
import '../services/lead/lead_category.dart';
import '../services/lead/lead_store.dart';

/// 商机中心：列表、筛选、跟进（抓取在「群监控」）
///
/// 不依赖数据库连接；列表每隔几秒自动刷新以显示新抓取的商机。
class LeadsPage extends StatefulWidget {
  const LeadsPage({
    super.key,
    this.store,
    this.autoRefresh = true,
  });

  /// 测试可注入；默认写入应用文档目录下的 leads.json。
  final LeadStore? store;

  /// 是否开启数秒一次的自动刷新（测试中可关闭以免挂起）。
  final bool autoRefresh;

  @override
  State<LeadsPage> createState() => _LeadsPageState();
}

class _LeadsPageState extends State<LeadsPage> {
  static const _autoRefreshInterval = Duration(seconds: 5);

  late final LeadStore _store = widget.store ?? LeadStore();

  List<Lead> _leads = [];
  String _categoryFilter = 'all';
  String _statusFilter = 'pending'; // pending | completed | all
  bool _loading = true;
  String? _statusMessage;
  Timer? _refreshTimer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      await _refreshLeads();
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = '加载失败: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (!mounted) return;
    if (!widget.autoRefresh) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(_autoRefreshInterval, (_) {
      unawaited(_refreshLeads(silent: true));
    });
  }

  Future<void> _refreshLeads({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final all = await _store.getAll();
      if (!mounted) return;
      setState(() {
        _leads = all;
        if (!silent) _statusMessage = null;
      });
    } catch (e) {
      if (mounted && !silent) {
        setState(() => _statusMessage = '刷新失败: $e');
      }
    } finally {
      _refreshing = false;
    }
  }

  /// 下拉只展示固定分类，禁止收集 leads 上的原始/脏类名。
  List<String> get _availableCategories => LeadCategory.filterValues;

  String get _effectiveCategoryFilter {
    if (_categoryFilter == 'all') return 'all';
    return _availableCategories.contains(_categoryFilter)
        ? _categoryFilter
        : 'all';
  }

  List<Lead> get _filtered {
    final categoryFilter = _effectiveCategoryFilter;
    return _leads.where((lead) {
      if (_statusFilter == 'pending' && lead.completed) return false;
      if (_statusFilter == 'completed' && !lead.completed) return false;
      // 按 canonical 匹配，确保脏标签 remap 后仍能被固定分类筛到。
      return LeadCategory.matchesFilter(
        filter: categoryFilter,
        category: lead.category,
        title: lead.title,
        description: lead.description,
      );
    }).toList();
  }

  Future<void> _showDetail(Lead lead) async {
    var selected = LeadCategory.canonical(
      lead.category,
      title: lead.title,
      description: lead.description,
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: SelectableText(lead.title),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: SelectionArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(lead.description),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: const ValueKey('lead-detail-category'),
                          value: selected,
                          decoration: const InputDecoration(
                            labelText: '分类',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            for (final value in LeadCategory.filterValues)
                              DropdownMenuItem(
                                value: value,
                                child: Text(LeadCategory.displayLabel(value)),
                              ),
                          ],
                          onChanged: (value) async {
                            if (value == null || value == selected) return;
                            await _store.update(lead.id, {'category': value});
                            setDialogState(() => selected = value);
                            await _refreshLeads(silent: true);
                          },
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          '置信度: ${lead.confidence == null ? '-' : (lead.confidence! * 100).toStringAsFixed(0)}%',
                        ),
                        SelectableText('群: ${lead.groupName ?? '-'}'),
                        SelectableText('发送者: ${lead.sender ?? '-'}'),
                        SelectableText('时间: ${lead.messageTime ?? '-'}'),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('关闭'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = _filtered;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '商机中心',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: '刷新',
                onPressed: () => _refreshLeads(),
                icon: const Icon(Icons.refresh),
              ),
              if (_statusMessage != null)
                Flexible(
                  child: Text(
                    _statusMessage!,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '请在「群监控」选择群并抓取；此处查看与跟进商机（约每 5 秒自动刷新）。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pending', label: Text('待跟进')),
                  ButtonSegment(value: 'completed', label: Text('已完成')),
                  ButtonSegment(value: 'all', label: Text('全部')),
                ],
                selected: {_statusFilter},
                onSelectionChanged: (s) =>
                    setState(() => _statusFilter = s.first),
              ),
              DropdownButton<String>(
                key: const ValueKey('lead-category-filter'),
                value: _effectiveCategoryFilter,
                items: [
                  const DropdownMenuItem(value: 'all', child: Text('全部分类')),
                  ..._availableCategories.map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(LeadCategory.displayLabel(c)),
                    ),
                  ),
                ],
                onChanged: (v) =>
                    setState(() => _categoryFilter = v ?? 'all'),
              ),
              Text(
                '共 ${filtered.length} 条',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      '暂无商机。请到「群监控」选择群后点击「立即抓取已选群」。',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.5),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final lead = filtered[index];
                      final conf = lead.confidence;
                      return Card(
                        child: ListTile(
                          title: Text(lead.title),
                          subtitle: Text(
                            [
                              LeadCategory.displayLabel(lead.category),
                              if (conf != null)
                                '${(conf * 100).toStringAsFixed(0)}%',
                              if (lead.groupName != null) lead.groupName!,
                              if (lead.sender != null) lead.sender!,
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          leading: Icon(
                            lead.completed
                                ? Icons.check_circle
                                : Icons.fiber_new,
                            color: lead.completed
                                ? Colors.green
                                : theme.colorScheme.primary,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: lead.completed ? '标为未完成' : '标为完成',
                                onPressed: () async {
                                  await _store.toggleComplete(lead.id);
                                  await _refreshLeads();
                                },
                                icon: Icon(
                                  lead.completed
                                      ? Icons.undo
                                      : Icons.done_all,
                                ),
                              ),
                              IconButton(
                                tooltip: '删除',
                                onPressed: () async {
                                  await _store.delete(lead.id);
                                  await _refreshLeads();
                                },
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                          onTap: () => _showDetail(lead),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
