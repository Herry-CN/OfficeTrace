import 'package:flutter_test/flutter_test.dart';
import 'package:leadtrace/models/lead.dart';
import 'package:leadtrace/services/lead/lead_pipeline_service.dart';
import 'package:leadtrace/services/lead/lead_store.dart';
import 'package:leadtrace/services/lead/ai_client_service.dart';

void main() {
  group('LeadPipelineService segmentation', () {
    late LeadPipelineService pipeline;

    setUp(() {
      pipeline = LeadPipelineService(
        aiClient: AiClientService(),
        store: LeadStore(filePathOverride: ''),
      );
    });

    test('detectBusinessSignals finds recruitment', () {
      final signals = pipeline.detectBusinessSignals('急招质量工程师，薪资面议，请私聊');
      expect(signals.labels, contains('recruitment'));
      expect(signals.isRelevant, isTrue);
      expect(signals.score, greaterThan(0.5));
    });

    test('detectBusinessSignals ignores bare 资源/老师 without intent', () {
      final weak = pipeline.detectBusinessSignals('资源不错，老师也很好');
      expect(weak.labels, isEmpty);
      expect(weak.isRelevant, isFalse);
    });

    test('detectBusinessSignals finds intentful resource request', () {
      final signals = pipeline.detectBusinessSignals('找资源对接仓储物流渠道');
      expect(signals.labels, contains('resource'));
    });

    test('buildBusinessSegments splits on large time gap', () {
      final now = DateTime(2026, 4, 4, 10).millisecondsSinceEpoch;
      final msgs = pipeline.normalizeBusinessMessages([
        LeadChatMessage(
          sender: 'A',
          content: '招聘质量顾问，电话13800000000',
          timestampMs: now,
        ),
        LeadChatMessage(
          sender: 'B',
          content: '求购一批传感器，预算5万',
          timestampMs: now + 2 * 60 * 60 * 1000,
        ),
      ]);
      final segments = pipeline.buildBusinessSegments(msgs);
      expect(segments.length, greaterThanOrEqualTo(2));
    });

    test('fallbackExtractImportantMessages extracts recruitment', () {
      final msgs = pipeline.normalizeBusinessMessages([
        LeadChatMessage(
          sender: '李老师',
          content: '诚聘质量驻厂顾问，要求汽车零部件经验',
          timestampMs: DateTime(2026, 4, 4, 18, 58, 37).millisecondsSinceEpoch,
        ),
      ]);
      final items = pipeline.fallbackExtractImportantMessages(msgs);
      expect(items, isNotEmpty);
      expect(items.first['category'], 'recruitment');
      expect(items.first['confidence'], greaterThanOrEqualTo(0.9));
    });

    test('captures lecturer扫盲课 forward as expert lead', () {
      const sample = '''帮人转发，有了了解产品知识的老战友可以自行联系
背景：做PCB的企业，未来会做华为交换机和服务器的业务，目前提前需要了解这方面的内容，先做一轮产品知识扫盲，内容方向：交换机/服务器发展史与趋势、产品技术及对PCB要求、产品应用
时长：2小时扫盲课；地点：惠州；联系人微信：13651748260''';
      final signals = pipeline.detectBusinessSignals(sample);
      expect(signals.labels, contains('expert'));
      expect(signals.isRelevant, isTrue);

      final msgs = pipeline.normalizeBusinessMessages([
        LeadChatMessage(
          sender: '冯德刚',
          content: sample,
          timestampMs: DateTime(2026, 4, 16, 17, 41).millisecondsSinceEpoch,
        ),
      ]);
      final items = pipeline.fallbackExtractImportantMessages(msgs);
      expect(items, isNotEmpty);
      expect(items.first['category'], 'expert');
      expect(items.first['confidence'], greaterThanOrEqualTo(0.75));
      expect(
        items.first['description']?.toString() ?? '',
        contains('扫盲课'),
      );
    });

    test('isDuplicateLeadCandidate by title', () {
      final a = {'title': '招聘顾问', 'description': 'abc'};
      final b = {'title': '招聘顾问', 'description': 'xyz'};
      expect(pipeline.isDuplicateLeadCandidate(a, b), isTrue);
    });

    test('jaccardSimilarity high for similar strings', () {
      final sim = LeadStore.jaccardSimilarity('招聘质量顾问电话联系', '招聘质量顾问请电话联系');
      expect(sim, greaterThan(0.7));
    });
  });
}
