import 'dart:convert';

import '../config_service.dart';
import 'lead_category.dart';

/// 商机抓取用的分类说明与提示词。设置页和群监控共用这一份。
class LeadPromptPack {
  const LeadPromptPack({
    required this.categories,
    required this.classificationPrompt,
    required this.extractionPrompt,
  });

  static const int exportVersion = 1;

  /// 分类说明：只让模型输出四类英文枚举。other 不给模型用。
  static const String defaultCategories = '''category 字段必须且只能取下列英文值之一（禁止中文类名、禁止用 | / 、拼接多个类、禁止输出 other）：
- recruitment：招聘、诚聘、急招、招人，以及带岗位职责或任职要求的岗位需求
- procurement：要买具体物品、服务、设备，或询价、要报价。有做……的吗、哪家能做、有货的私聊、麻烦推荐厂家，只要有具体标的，也归求购
- resource：寻找渠道、合作伙伴、场地或介绍，且没有具体采购标的
- expert：有人在找老师、讲师或顾问。课程广告、推荐老师、预售报名不是专家需求
other 只作为已入库历史和未能归类记录的存储值，模型不要输出 other''';

  static const String defaultClassificationPrompt = '''可选标签只有：
- recruitment
- procurement
- resource
- expert
- irrelevant

判定原则：
- 招聘、诚聘、急招、招人，或成句的岗位职责/任职要求 -> recruitment
- 要买具体物品、服务、设备，或询价、要报价 -> procurement
- 有做……的吗、哪家能做、有货的私聊、麻烦推荐厂家，且指向具体货品或服务 -> procurement
- 找渠道、找合作伙伴、找场地、找介绍，且没有具体采购标的 -> resource
- 找老师、找讲师、找顾问、项目要咨询 -> expert
- 普通聊天、寒暄、会议安排、政策转发、活动通知、资讯月报、入群欢迎、无明确需求 -> irrelevant

求购和资源：
- 有具体物品、服务、设备或报价需求，归 procurement，不要因为出现「供应商」就改判 resource
- 「供应商」不是求购和资源的共用定义词
- 供货、现货、出货、报价出售是卖方信息，不要判 resource；本产品只收需求方，卖方信息 -> irrelevant

专家只收需求方：
- 找老师、找讲师、找顾问、项目要匹配老师 -> expert
- 向你推荐、课程、预售、报名、课表、讲座广告 -> irrelevant
- 仅提到老师/顾问但没有求助意图 -> irrelevant

精度优先（减少错抓）：
- 对不上以上四类的内容 -> irrelevant
- 单独出现「采购」「岗位」「预算」「报价」「招聘」，但没有明确供需动作 -> irrelevant
- 资讯、欢迎词、闲聊里夹带这些字，不要判成商机
- 图文、链接卡片如果标题没有明确供需动词，不要仅凭「招聘」「采购」二字判为商机
- 单纯分享文章、表情、图片说明、无实质岗位或采购标的 -> irrelevant
- 必须有较明确的岗位需求、采购标的、资源诉求或咨询诉求之一，才判为商机类

召回保底（减少漏抓）：
- 出现「诚聘/急招/求购/找供应商/找渠道/找顾问/寻求讲师/找老师」等明确动词短语时，不要判 irrelevant
- 同时带联系方式或预算/薪资时，优先判为对应商机类

硬性约束：
- label 只能是上述 5 个英文词之一，禁止输出中文，禁止拼接多个标签
- 不要输出 other，也不要自造第五类''';

  static const String defaultExtractionPrompt = '''只提取下面四类，每条只归一类：
- 招聘、诚聘、急招、招人，或成句的岗位职责/任职要求 -> recruitment
- 要买具体物品、服务、设备，或询价、要报价 -> procurement
- 有做……的吗、哪家能做、有货的私聊、麻烦推荐厂家，且指向具体货品或服务 -> procurement
- 找渠道、找合作伙伴、找场地、找介绍，且没有具体采购标的 -> resource
- 找老师、找讲师、找顾问、项目要咨询 -> expert

以下内容不要提取：
- 普通寒暄、确认收到、表情回复
- 一般性见面安排、接送沟通、时间确认
- 政策转发、活动通知、资讯月报、入群欢迎，以及没有明确岗位、采购标的、资源或咨询需求的信息
- 仅口头提到「老师/顾问/资源」但无求助或供需意图
- 单独出现「采购」「岗位」「预算」「报价」「招聘」但没有明确供需动作
- 图文或链接标题没有明确供需动词时，不要仅凭「招聘」「采购」二字提取
- 课程广告、推荐老师、预售、报名、讲座通知
- 供货、现货、出货等卖方信息
- 重复复述同一岗位/需求（同一发送者同一时间点只保留一条）

提取要求：
- title 尽量保留原文关键句，避免过度改写（便于去重）
- sender / messageTime 必须与原文行一致
- category 只填一个英文类名，只能是 recruitment / procurement / resource / expert 之一
- 禁止把分类写成中文（如「招聘信息」「寻找资源」），禁止写成复合值（如 procurement|expert），禁止使用 other
- confidence：证据充分 ≥0.85；略含糊 0.6–0.8；拿不准则不要输出该条''';

  static const LeadPromptPack defaults = LeadPromptPack(
    categories: defaultCategories,
    classificationPrompt: defaultClassificationPrompt,
    extractionPrompt: defaultExtractionPrompt,
  );

  final String categories;
  final String classificationPrompt;
  final String extractionPrompt;

  /// 空白字段回落到内置默认，避免保存后提示词变空。
  LeadPromptPack normalized() {
    return LeadPromptPack(
      categories: _orDefault(categories, defaultCategories),
      classificationPrompt:
          _orDefault(classificationPrompt, defaultClassificationPrompt),
      extractionPrompt: _orDefault(extractionPrompt, defaultExtractionPrompt),
    );
  }

  static String _orDefault(String value, String fallback) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? fallback : trimmed;
  }

  /// 提示词方案版本：升级时一次性覆盖旧自由类名方案。
  ///
  /// 迁移说明：不要把该值升到会覆盖用户已保存提示词的数字，
  /// 除非同时提供迁移并写明原因。本机已保存方案版本可能高于此值；
  /// [load] 只在 version < [schemeVersion] 时用默认文案覆盖。
  /// 当前内置默认已改为四类、禁止 other。把新默认写进用户配置时，
  /// 应先备份 shared_preferences，再写入提示词文本，而不是靠抬高本版本静默覆盖。
  static const int schemeVersion = 2;

  static Future<LeadPromptPack> load(ConfigService config) async {
    final version = await config.getLeadPromptSchemeVersion();
    if (version < schemeVersion) {
      await defaults.persist(config);
      return defaults;
    }
    return LeadPromptPack(
      categories: await config.getLeadPromptCategories(),
      classificationPrompt: await config.getLeadClassificationPrompt(),
      extractionPrompt: await config.getLeadExtractionPrompt(),
    ).normalized();
  }

  /// 是否仍缺少英文枚举硬约束（用于识别旧文案；迁移靠 [schemeVersion]）。
  static bool needsSchemeUpgrade(LeadPromptPack pack) {
    final categories = pack.categories;
    final classification = pack.classificationPrompt;
    final extraction = pack.extractionPrompt;
    final hasCategoryConstraint = categories.contains('禁止中文类名');
    final hasClassifyConstraint = classification.contains('禁止输出中文') ||
        classification.contains('label 只能是上述');
    final hasExtractConstraint = extraction.contains('禁止把分类写成中文');
    return !hasCategoryConstraint ||
        !hasClassifyConstraint ||
        !hasExtractConstraint;
  }

  Future<void> persist(ConfigService config) async {
    final pack = normalized();
    await config.saveLeadPromptCategories(pack.categories);
    await config.saveLeadClassificationPrompt(pack.classificationPrompt);
    await config.saveLeadExtractionPrompt(pack.extractionPrompt);
    await config.saveLeadPromptSchemeVersion(schemeVersion);
  }

  String encodeExport() {
    return const JsonEncoder.withIndent('  ').convert({
      'version': exportVersion,
      'categories': categories,
      'classificationPrompt': classificationPrompt,
      'extractionPrompt': extractionPrompt,
    });
  }

  /// 解析导入 JSON。缺少任一项文本时抛出 [FormatException]。
  static LeadPromptPack parseImport(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('导入文件格式无效：根节点应为对象');
    }
    return LeadPromptPack(
      categories: _requireText(decoded, 'categories'),
      classificationPrompt: _requireText(decoded, 'classificationPrompt'),
      extractionPrompt: _requireText(decoded, 'extractionPrompt'),
    );
  }

  static String _requireText(Map<dynamic, dynamic> json, String key) {
    final value = json[key];
    if (value is! String) {
      throw FormatException('导入文件格式无效：缺少 $key 文本');
    }
    return value;
  }

  /// 从分类提示词里识别英文标签。只有 irrelevant 时表示提示词未声明标签。
  static Set<String> declaredLabels(String prompt) {
    final labels = <String>{'irrelevant'};
    final arrow = RegExp(r'->\s*([A-Za-z][\w-]{0,63})');
    final bullet =
        RegExp(r'^\s*-\s*([A-Za-z][\w-]{0,63})\s*$', multiLine: true);
    for (final match in arrow.allMatches(prompt)) {
      labels.add(match.group(1)!);
    }
    for (final match in bullet.allMatches(prompt)) {
      labels.add(match.group(1)!);
    }
    // 始终允许固定业务枚举，避免用户改提示词后丢标签
    labels.addAll(LeadCategory.defaults);
    labels.remove(LeadCategory.other);
    return labels;
  }

  /// 提示词声明了标签时，只接受这些标签；否则映射到固定枚举。
  /// 模型输出 other 时按无关处理，不入库。
  static String normalizeClassificationLabel(String? raw, String prompt) {
    final mapped = LeadCategory.mapAlias(raw);
    if (mapped == LeadCategory.irrelevant) return 'irrelevant';
    if (mapped == LeadCategory.other) return 'irrelevant';
    if (mapped != null && LeadCategory.defaults.contains(mapped)) {
      return mapped;
    }
    final label = (raw ?? '').trim();
    if (label.isEmpty) return 'irrelevant';
    if (label == LeadCategory.other) return 'irrelevant';
    final allowed = declaredLabels(prompt);
    if (allowed.contains(label)) return label;
    return 'irrelevant';
  }

  @override
  bool operator ==(Object other) {
    return other is LeadPromptPack &&
        other.categories == categories &&
        other.classificationPrompt == classificationPrompt &&
        other.extractionPrompt == extractionPrompt;
  }

  @override
  int get hashCode => Object.hash(
        categories,
        classificationPrompt,
        extractionPrompt,
      );
}
