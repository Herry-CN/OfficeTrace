import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:leadtrace/models/lead.dart';
import 'package:leadtrace/services/lead/lead_store.dart';

void main() {
  group('Lead model', () {
    test('toJson/fromJson roundtrip', () {
      final now = DateTime.parse('2026-04-04T18:58:37.000');
      final lead = Lead(
        id: 'abc',
        title: '招聘质量顾问',
        description: '浙江地区',
        priority: 'high',
        category: 'recruitment',
        confidence: 0.92,
        groupName: '测试群',
        sender: '李老师',
        messageTime: '2026/4/4 18:58:37',
        source: 'ai-generated',
        createdAt: now,
        updatedAt: now,
      );
      final restored = Lead.fromJson(lead.toJson());
      expect(restored.id, 'abc');
      expect(restored.title, '招聘质量顾问');
      expect(restored.confidence, closeTo(0.92, 0.001));
      expect(restored.category, 'recruitment');
      expect(Lead.categoryLabel(restored.category), '招聘');
    });
  });

  group('LeadStore', () {
    late Directory tempDir;
    late LeadStore store;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('leadtrace_leads_');
      store = LeadStore(filePathOverride: '${tempDir.path}/leads.json');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('create persist and reload', () async {
      final created = await store.create({
        'title': '求购传感器',
        'description': '预算5万',
        'category': 'procurement',
        'confidence': 0.88,
        'groupName': '采购群',
        'source': 'ai-generated',
      });
      expect(created.id, isNotEmpty);

      final reloaded = LeadStore(filePathOverride: '${tempDir.path}/leads.json');
      final all = await reloaded.getAll();
      expect(all.length, 1);
      expect(all.first.title, '求购传感器');
      expect(all.first.confidence, closeTo(0.88, 0.001));
    });

    test('load remaps dirty Chinese categories to fixed enum', () async {
      final file = File('${tempDir.path}/leads.json');
      final now = DateTime.parse('2026-04-04T18:58:37.000').toIso8601String();
      await file.writeAsString('''
[
  {
    "id": "dirty1",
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
    "id": "dirty2",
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
    "id": "dirty3",
    "title": "园区培训",
    "description": "下周有培训机会",
    "priority": "low",
    "completed": false,
    "source": "ai-generated",
    "category": "培训机会",
    "createdAt": "$now",
    "updatedAt": "$now"
  },
  {
    "id": "dirty4",
    "title": "求购设备",
    "description": "也在找资源",
    "priority": "medium",
    "completed": false,
    "source": "ai-generated",
    "category": "求购 / 寻找资源",
    "createdAt": "$now",
    "updatedAt": "$now"
  }
]
''');
      final all = await store.getAll();
      expect(all, hasLength(4));
      expect(
        all.map((e) => e.category).toSet(),
        {'resource', 'recruitment', 'other', 'procurement'},
      );
      final disk = await file.readAsString();
      expect(disk, contains('"category": "resource"'));
      expect(disk, contains('"category": "recruitment"'));
      expect(disk, contains('"category": "other"'));
      expect(disk, contains('"category": "procurement"'));
      expect(disk, isNot(contains('"category": "寻找渠道"')));
      expect(disk, isNot(contains('"category": "招聘信息"')));
      expect(disk, isNot(contains('"category": "培训机会"')));
      expect(disk, isNot(contains('"category": "求购 / 寻找资源"')));
      // Records themselves are preserved (not deleted to shrink categories).
      expect(disk, contains('"title": "寻找渠道合作"'));
      expect(disk, contains('"title": "诚聘顾问"'));
      expect(disk, contains('"title": "园区培训"'));
      expect(disk, contains('"title": "求购设备"'));
    });

    test('update can change category to a fixed enum', () async {
      final lead = await store.create({
        'title': '找渠道合作',
        'category': 'resource',
      });
      final updated = await store.update(lead.id, {'category': 'procurement'});
      expect(updated.category, 'procurement');
      final reloaded = await store.getById(lead.id);
      expect(reloaded!.category, 'procurement');
    });

    test('toggleComplete and delete', () async {
      final lead = await store.create({'title': '找渠道', 'category': 'resource'});
      final toggled = await store.toggleComplete(lead.id);
      expect(toggled.completed, isTrue);
      await store.delete(lead.id);
      final all = await store.getAll();
      expect(all, isEmpty);
    });

    test('isDuplicateOfExisting', () async {
      await store.create({
        'title': '招聘顾问',
        'groupName': '群A',
        'messageTime': '2026/4/4 18:58:37',
        'sender': '李老师',
      });
      expect(
        store.isDuplicateOfExisting({
          'title': '其他标题',
          'messageTime': '2026/4/4 18:58:37',
          'sender': '李老师',
        }, '群A'),
        isTrue,
      );
    });
  });
}
