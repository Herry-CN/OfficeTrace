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

    test('fallback ignores news, welcome text, ads, and weak cards', () {
      List<Map<String, dynamic>> extract(String content) {
        return pipeline.fallbackExtractImportantMessages(
          pipeline.normalizeBusinessMessages([
            LeadChatMessage(
              sender: 'A',
              content: content,
              timestampMs:
                  DateTime(2026, 12, 31, 10).millisecondsSinceEpoch,
            ),
          ]),
        );
      }

      expect(extract('绿证最新月报来了，采购要看发电年份'), isEmpty);
      expect(extract('欢迎加入，他曾在采购岗位工作'), isEmpty);
      expect(extract('向你推荐国内顶尖质量专家老师'), isEmpty);
      expect(extract('[图文] 招聘会本周开幕'), isEmpty);
      expect(extract('现货出货，欢迎询盘'), isEmpty);
      expect(extract('寻求讲师，项目需要扫盲课'), isNotEmpty);
      expect(extract('计划采购光伏板、请报价'), isNotEmpty);
    });

    test('detectBusinessSignals ignores standalone 采购 and course ads', () {
      expect(
        pipeline.detectBusinessSignals('绿证最新月报来了，采购要看发电年份').labels,
        isEmpty,
      );
      expect(
        pipeline.detectBusinessSignals('欢迎咨询了解详情，课程预售中').labels,
        isEmpty,
      );
      expect(
        pipeline.detectBusinessSignals('寻求讲师做精益辅导').labels,
        contains('expert'),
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
