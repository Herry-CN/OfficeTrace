import 'package:flutter_test/flutter_test.dart';

import 'package:leadtrace/services/lead/lead_capture_rules.dart';

void main() {
  group('isCapturableText', () {
    test('rejects placeholders and empty', () {
      expect(LeadCaptureRules.isCapturableText('[图片]'), isFalse);
      expect(LeadCaptureRules.isCapturableText('[语音]'), isFalse);
      expect(LeadCaptureRules.isCapturableText('  '), isFalse);
    });

    test('accepts real text', () {
      expect(LeadCaptureRules.isCapturableText('诚聘质量顾问'), isTrue);
    });
  });

  group('gateRuleAgainstAi', () {
    test('AI irrelevant suppresses weak rule hits', () {
      final gated = LeadCaptureRules.gateRuleAgainstAi(
        aiItems: const [],
        ruleTodos: [
          {
            'title': '老师也很好',
            'description': '周末约老师吃饭',
            'category': 'expert',
            'confidence': 0.76,
          },
        ],
        aiLabel: 'irrelevant',
        aiConfidence: 0.8,
      );
      expect(gated, isEmpty);
    });

    test('AI irrelevant keeps strong recruitment rule', () {
      final gated = LeadCaptureRules.gateRuleAgainstAi(
        aiItems: const [],
        ruleTodos: [
          {
            'title': '诚聘质量工程师',
            'description': '诚聘质量工程师，薪资面议',
            'category': 'recruitment',
            'confidence': 0.9,
          },
        ],
        aiLabel: 'irrelevant',
        aiConfidence: 0.8,
      );
      expect(gated.length, 1);
    });

    test('AI irrelevant drops news that only mention 采购', () {
      final gated = LeadCaptureRules.gateRuleAgainstAi(
        aiItems: const [],
        ruleTodos: [
          {
            'title': '绿证最新月报来了，采购要看发电年份',
            'description': '绿证最新月报来了，采购要看发电年份',
            'category': 'procurement',
            'confidence': 0.88,
          },
        ],
        aiLabel: 'irrelevant',
        aiConfidence: 0.8,
      );
      expect(gated, isEmpty);
    });

    test('weak card titles cannot bypass AI rejection', () {
      expect(
        LeadCaptureRules.isStrongRuleCandidate({
          'title': '[图文] 招聘会资讯',
          'description': '[图文] 招聘会资讯',
          'category': 'recruitment',
          'confidence': 0.9,
        }),
        isFalse,
      );
      expect(
        LeadCaptureRules.cardTitleIsWeakClue('[图文] 当了8年顾问，中小工厂的这9个痛'),
        isTrue,
      );
      expect(
        LeadCaptureRules.cardTitleIsWeakClue('[图文] 诚聘质量工程师'),
        isFalse,
      );
    });
  });

  group('dedup', () {
    test('same fingerprint is duplicate', () {
      final fp = LeadCaptureRules.contentFingerprint(
        title: '招聘顾问',
        description: '浙江驻厂',
        sender: 'A',
        messageTime: '2026/4/4 18:58:37',
      );
      expect(
        LeadCaptureRules.isNearDuplicateCandidate(
          leftTitle: '招聘顾问',
          leftDescription: '浙江驻厂',
          leftSender: 'A',
          leftMessageTime: '2026/4/4 18:58:37',
          leftFingerprint: fp,
          rightTitle: '招聘顾问',
          rightDescription: '浙江驻厂',
          rightSender: 'A',
          rightMessageTime: '2026/4/4 18:58:37',
          rightFingerprint: fp,
        ),
        isTrue,
      );
    });

    test('normalized title equality catches punctuation variants', () {
      expect(
        LeadCaptureRules.isNearDuplicateCandidate(
          leftTitle: '招聘质量顾问！',
          leftDescription: '短',
          leftSender: 'A',
          leftMessageTime: 't1',
          rightTitle: '招聘质量顾问',
          rightDescription: '另',
          rightSender: 'B',
          rightMessageTime: 't2',
        ),
        isTrue,
      );
    });

    test('same sender card title and body title count as one lead', () {
      expect(
        LeadCaptureRules.isNearDuplicateCandidate(
          leftTitle: '[图文] 简世咨询诚聘精益顾问',
          leftDescription: '[图文] 简世咨询诚聘精益顾问',
          leftSender: '简世咨询',
          leftMessageTime: '2026/12/31 10:00:00',
          rightTitle: '简世咨询诚聘精益顾问，驻厂辅导',
          rightDescription: '简世咨询诚聘精益顾问，驻厂辅导，欢迎私聊',
          rightSender: '简世咨询',
          rightMessageTime: '2026/12/31 10:01:00',
        ),
        isTrue,
      );
    });
  });

  group('tightened standalone keywords', () {
    test('standalone 采购/招聘/岗位/预算/报价 are not strong intent', () {
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('采购'), isFalse);
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('招聘'), isFalse);
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('岗位'), isFalse);
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('预算'), isFalse);
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('报价'), isFalse);
      expect(
        LeadCaptureRules.strongBusinessIntent.hasMatch('欢迎加入，他曾在采购岗位工作'),
        isFalse,
      );
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('诚聘质量顾问'), isTrue);
      expect(LeadCaptureRules.strongBusinessIntent.hasMatch('求购传感器'), isTrue);
    });
  });

  group('shouldExtractSegment', () {
    test('honors aiShouldExtract with decent confidence', () {
      expect(
        LeadCaptureRules.shouldExtractSegment(
          hasRuleTodos: false,
          label: 'irrelevant',
          confidence: 0.6,
          aiShouldExtract: true,
        ),
        isTrue,
      );
    });
  });
}
