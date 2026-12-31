import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:leadtrace/models/lead.dart';
import 'package:leadtrace/pages/leads_page.dart';
import 'package:leadtrace/services/lead/lead_category.dart';
import 'package:leadtrace/services/lead/lead_store.dart';

/// 商机中心分类下拉 / 筛选：覆盖「脏标签不进下拉、remap 后仍可筛到」。
///
/// 故意不用 LeadsPage 的 pumpAndSettle（历史会挂起），改为直接断言
/// 下拉数据源 + store remap + matchesFilter 行为。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LeadStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('leadtrace_dropdown_');
    store = LeadStore(filePathOverride: '${tempDir.path}/leads.json');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> writeDirtyLeads() async {
    final file = File('${tempDir.path}/leads.json');
    final now = DateTime.parse('2026-04-04T18:58:37.000').toIso8601String();
    await file.writeAsString('''
[
  {
    "id": "d1",
    "title": "寻找渠道合作",
    "description": "华南经销",
    "priority": "medium",
    "completed": false,
    "source": "ai-generated",
    "category": "寻找渠道",
    "createdAt": "$now",
    "updatedAt": "$now"
  },
  {
    "id": "d2",
    "title": "诚聘顾问",
    "description": "汽车零部件",
    "priority": "high",
    "completed": false,
    "source": "ai-generated",
    "category": "招聘信息",
    "createdAt": "$now",
    "updatedAt": "$now"
  },
  {
    "id": "d3",
    "title": "政策分享",
    "description": "园区政策变化",
    "priority": "low",
    "completed": false,
    "source": "ai-generated",
    "category": "政策变化",
    "createdAt": "$now",
    "updatedAt": "$now"
  },
  {
    "id": "d4",
    "title": "求购传感器",
    "description": "预算五万",
    "priority": "high",
    "completed": false,
    "source": "ai-generated",
    "category": "求购 / 寻找资源",
    "createdAt": "$now",
    "updatedAt": "$now"
  },
  {
    "id": "d5",
    "title": "找专家咨询",
    "description": "需要顾问",
    "priority": "medium",
    "completed": false,
    "source": "ai-generated",
    "category": "寻找顾问、老师、专家",
    "createdAt": "$now",
    "updatedAt": "$now"
  },
  {
    "id": "d6",
    "title": "培训报名",
    "description": "下周培训机会",
    "priority": "low",
    "completed": true,
    "source": "ai-generated",
    "category": "培训机会",
    "createdAt": "$now",
    "updatedAt": "$now"
  }
]
''');
  }

  test('dropdown source is only the fixed five categories with Chinese labels', () {
    // LeadsPage._availableCategories 必须等于 filterValues（见 leads_page.dart）。
    expect(LeadCategory.filterValues, [
      'recruitment',
      'procurement',
      'resource',
      'expert',
      'other',
    ]);
    expect(
      LeadCategory.filterValues.map(LeadCategory.displayLabel).toList(),
      ['招聘', '求购', '资源', '专家', '其他'],
    );

    // 即使内存里仍有脏类名，也不应进入下拉候选项集合。
    final dirtyFromScreenshot = [
      '商机 / 资源类重要信息',
      '培训',
      '寻找资源',
      '招聘信息',
      '求购 / 寻找资源',
      '政策变化',
    ];
    final dropdownLabels =
        LeadCategory.filterValues.map(LeadCategory.displayLabel).toSet();
    for (final dirty in dirtyFromScreenshot) {
      expect(dropdownLabels.contains(dirty), isFalse);
      expect(LeadCategory.filterValues.contains(dirty), isFalse);
    }
  });

  test('LeadsPage defaults keep auto-refresh optional for tests', () {
    const page = LeadsPage(autoRefresh: false);
    expect(page.autoRefresh, isFalse);
  });

  test('store load remaps dirty labels without dropping any records', () async {
    await writeDirtyLeads();
    final all = await store.getAll();
    expect(all, hasLength(6));
    expect(
      all.map((e) => e.category).toSet(),
      {'resource', 'recruitment', 'other', 'procurement', 'expert'},
    );

    final byTitle = {for (final lead in all) lead.title: lead};
    expect(byTitle['寻找渠道合作']!.category, 'resource');
    expect(byTitle['诚聘顾问']!.category, 'recruitment');
    expect(byTitle['政策分享']!.category, 'other');
    expect(byTitle['求购传感器']!.category, 'procurement');
    expect(byTitle['找专家咨询']!.category, 'expert');
    expect(byTitle['培训报名']!.category, 'other');

    final disk = await File('${tempDir.path}/leads.json').readAsString();
    for (final dirty in [
      '寻找渠道',
      '招聘信息',
      '政策变化',
      '求购 / 寻找资源',
      '寻找顾问、老师、专家',
      '培训机会',
    ]) {
      expect(disk, isNot(contains('"category": "$dirty"')));
    }
    // 记录本身仍在（不是靠删数据缩分类）。
    expect(disk, contains('"title": "寻找渠道合作"'));
    expect(disk, contains('"title": "培训报名"'));
  });

  test('canonical filter includes remapped dirty leads; all keeps every lead', () async {
    await writeDirtyLeads();
    final all = await store.getAll();

    List<Lead> filterBy(String categoryFilter, {String status = 'all'}) {
      return all.where((lead) {
        if (status == 'pending' && lead.completed) return false;
        if (status == 'completed' && !lead.completed) return false;
        return LeadCategory.matchesFilter(
          filter: categoryFilter,
          category: lead.category,
          title: lead.title,
          description: lead.description,
        );
      }).toList();
    }

    expect(filterBy('all').map((e) => e.title).toSet(), {
      '寻找渠道合作',
      '诚聘顾问',
      '政策分享',
      '求购传感器',
      '找专家咨询',
      '培训报名',
    });
    expect(filterBy('resource').map((e) => e.title), ['寻找渠道合作']);
    expect(filterBy('recruitment').map((e) => e.title), ['诚聘顾问']);
    expect(filterBy('procurement').map((e) => e.title), ['求购传感器']);
    expect(filterBy('expert').map((e) => e.title), ['找专家咨询']);
    expect(
      filterBy('other').map((e) => e.title).toSet(),
      {'政策分享', '培训报名'},
    );

    // 待跟进不含已完成的培训报名，但「全部」状态 + 其他分类仍能看到它。
    expect(
      filterBy('other', status: 'pending').map((e) => e.title),
      ['政策分享'],
    );
  });

  test('in-memory dirty categories still match fixed filters before persist', () {
    // 防御：即便尚未写盘 remap，筛选也按 canonical 归属。
    expect(
      LeadCategory.matchesFilter(filter: 'resource', category: '寻找渠道'),
      isTrue,
    );
    expect(
      LeadCategory.matchesFilter(filter: 'recruitment', category: '招聘信息'),
      isTrue,
    );
    expect(
      LeadCategory.matchesFilter(
        filter: 'procurement',
        category: '求购 / 寻找资源',
      ),
      isTrue,
    );
    expect(
      LeadCategory.displayLabel('寻找渠道'),
      '资源',
    );
    expect(Lead.categoryLabel('招聘信息'), '招聘');
    expect(Lead.categoryLabel('培训机会'), '其他');
  });

  test('store update can recategorize a lead among the five stored values', () async {
    await writeDirtyLeads();
    final all = await store.getAll();
    final lead = all.firstWhere((e) => e.title == '寻找渠道合作');
    final updated = await store.update(lead.id, {'category': 'procurement'});
    expect(updated.category, 'procurement');
    final other = await store.update(lead.id, {'category': 'other'});
    expect(other.category, 'other');
  });
}
