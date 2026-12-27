// 配置服务：通过 SharedPreferences 持久化密钥、数据库路径、模式与调试开关
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/documents_path_normalizer.dart';
import 'config_migration.dart';

/// 配置服务 - 用于持久化存储应用配置
class ConfigService {
  static bool _migrationAttempted = false;

  /// 启动时从旧 EchoTrace 配置迁移（幂等），并纠正误选文档目录。
  Future<int> migrateLegacyConfigIfNeeded() async {
    if (_migrationAttempted) return 0;
    _migrationAttempted = true;
    final migrated = await ConfigMigration.migrateFromEchoTraceIfNeeded();
    await ConfigMigration.repairNestedDocumentsPathIfNeeded();
    return migrated;
  }

  static const String _keyDecryptKey = 'decrypt_key';
  static const String _keyDatabasePath = 'database_path';
  static const String _keyIsConfigured = 'is_configured';
  static const String _keyDatabaseMode =
      'database_mode'; // 'realtime' 或 'backup'
  static const String _keyImageXorKey = 'image_xor_key'; // 图片XOR密钥
  static const String _keyImageAesKey = 'image_aes_key'; // 图片AES密钥
  static const String _keyManualWxid = 'manual_wxid'; // 手动输入的wxid
  static const String _keyDebugMode = 'debug_mode'; // 调试模式开关
  static const String _keyLaunchPending =
      'last_launch_pending'; // 上次是否未正常完成启动
  static const String _keyPrivacyAccepted = 'privacy_accepted'; // 隐私协议是否已同意
  static const String _keyDocumentsPath = 'documents_path'; // 自定义文档目录
  static const String _keyAnalyticsExcludedUsernames =
      'analytics_excluded_usernames'; // 数据分析排除名单
  static const String _keyOllamaBaseUrl = 'ollama_base_url';
  static const String _keyOpenaiApiKey = 'openai_api_key';
  static const String _keyOpenaiBaseUrl = 'openai_base_url';
  static const String _keyAiProvider = 'ai_provider'; // ollama | openai | auto
  static const String _keyAiModel = 'ai_model';
  static const String _keyConfidenceThreshold = 'lead_confidence_threshold';
  static const String _keyAiAnalysisHours = 'ai_analysis_hours';
  static const String _keyLeadPromptCategories = 'lead_prompt_categories';
  static const String _keyLeadPromptSchemeVersion = 'lead_prompt_scheme_version';
  static const String _keyLeadClassificationPrompt =
      'lead_classification_prompt';
  static const String _keyLeadExtractionPrompt = 'lead_extraction_prompt';
  static const String _keyMonitorIntervalSeconds = 'monitor_interval_seconds';
  static const String _keyMonitorAutoCapture = 'monitor_auto_capture';
  static const String _keyMonitorSelectedGroups = 'monitor_selected_groups';
  static const String _keyCaptureWatermarks = 'lead_capture_watermarks';

  /// 保存解密密钥
  Future<void> saveDecryptKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDecryptKey, key);
  }

  /// 获取解密密钥
  Future<String?> getDecryptKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyDecryptKey);
  }

  /// 保存数据库路径
  Future<void> saveDatabasePath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDatabasePath, path);
  }

  /// 获取数据库路径
  Future<String?> getDatabasePath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyDatabasePath);
  }

  /// 设置配置状态
  Future<void> setConfigured(bool configured) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsConfigured, configured);
  }

  /// 获取配置状态
  Future<bool> isConfigured() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsConfigured) ?? false;
  }

  /// 保存数据库模式
  Future<void> saveDatabaseMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDatabaseMode, mode);
  }

  /// 获取数据库模式（默认为备份模式）
  Future<String> getDatabaseMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyDatabaseMode) ?? 'backup';
  }

  /// 保存图片XOR密钥
  Future<void> saveImageXorKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyImageXorKey, key);
  }

  /// 获取图片XOR密钥
  Future<String?> getImageXorKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyImageXorKey);
  }

  /// 保存图片AES密钥
  Future<void> saveImageAesKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyImageAesKey, key);
  }

  /// 获取图片AES密钥
  Future<String?> getImageAesKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyImageAesKey);
  }

  /// 保存手动输入的wxid
  Future<void> saveManualWxid(String wxid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyManualWxid, wxid);
  }

  /// 获取手动输入的wxid
  Future<String?> getManualWxid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyManualWxid);
  }

  /// 保存自定义文档目录（自动纠正误选到 EchoTrace/账号目录的情况）
  Future<void> saveDocumentsPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = DocumentsPathNormalizer.normalizeRoot(path);
    await prefs.setString(_keyDocumentsPath, normalized);
  }

  /// 获取自定义文档目录。
  ///
  /// 返回值会按 [DocumentsPathNormalizer] 纠正翻倍路径，但**不**在此处写回配置；
  /// 持久化纠正与商机文件迁移由 [ConfigMigration.repairNestedDocumentsPathIfNeeded] 负责。
  Future<String?> getDocumentsPath() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyDocumentsPath);
    if (raw == null) return null;
    return DocumentsPathNormalizer.normalizeRoot(raw);
  }

  /// 清除自定义文档目录
  Future<void> clearDocumentsPath() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyDocumentsPath);
  }

  /// 保存调试模式状态
  Future<void> saveDebugMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDebugMode, enabled);
  }

  /// 获取调试模式状态（默认关闭）
  Future<bool> getDebugMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDebugMode) ?? false;
  }

  /// 保存数据分析排除名单
  Future<void> saveAnalyticsExcludedUsernames(List<String> usernames) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = usernames
        .map((name) => name.trim().toLowerCase())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    await prefs.setStringList(_keyAnalyticsExcludedUsernames, normalized);
  }

  /// 获取数据分析排除名单
  Future<List<String>> getAnalyticsExcludedUsernames() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyAnalyticsExcludedUsernames) ?? [];
    return list
        .map((name) => name.trim().toLowerCase())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  /// 是否已设置数据分析排除名单
  Future<bool> hasAnalyticsExcludedUsernames() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_keyAnalyticsExcludedUsernames);
  }

  /// 标记应用启动开始（用于检测异常退出）
  Future<void> markLaunchStarted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyLaunchPending, true);
  }

  /// 标记应用启动成功（清除异常退出标记）
  Future<void> markLaunchSuccessful() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyLaunchPending, false);
  }

  /// 标记应用发生异常退出
  Future<void> markLaunchCrashed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyLaunchPending, true);
  }

  /// 保存隐私协议同意状态
  Future<void> setPrivacyAccepted(bool accepted) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyPrivacyAccepted, accepted);
  }

  /// 获取隐私协议同意状态
  Future<bool> isPrivacyAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyPrivacyAccepted) ?? false;
  }

  /// 判断上次启动是否异常中断
  Future<bool> wasLastLaunchInterrupted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyLaunchPending) ?? false;
  }

  Future<void> saveOllamaBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyOllamaBaseUrl, url);
  }

  Future<String> getOllamaBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyOllamaBaseUrl) ?? 'http://localhost:11434';
  }

  Future<void> saveOpenaiApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyOpenaiApiKey, key);
  }

  Future<String?> getOpenaiApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString(_keyOpenaiApiKey);
    if (key == null || key.trim().isEmpty) return null;
    return key.trim();
  }

  Future<void> saveOpenaiBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyOpenaiBaseUrl, url);
  }

  Future<String> getOpenaiBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyOpenaiBaseUrl) ?? 'http://localhost:1234/v1';
  }

  Future<void> saveAiProvider(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiProvider, provider);
  }

  Future<String> getAiProvider() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAiProvider) ?? 'auto';
  }

  Future<void> saveAiModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiModel, model);
  }

  Future<String?> getAiModel() async {
    final prefs = await SharedPreferences.getInstance();
    final model = prefs.getString(_keyAiModel);
    if (model == null || model.trim().isEmpty) return null;
    return model.trim();
  }

  Future<void> saveConfidenceThreshold(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyConfidenceThreshold, value.clamp(0.5, 0.95));
  }

  Future<double> getConfidenceThreshold() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_keyConfidenceThreshold) ?? 0.75;
  }

  Future<void> saveAiAnalysisHours(int hours) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAiAnalysisHours, hours.clamp(1, 168));
  }

  Future<int> getAiAnalysisHours() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyAiAnalysisHours) ?? 24;
  }

  Future<void> saveLeadPromptCategories(String text) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLeadPromptCategories, text);
  }

  Future<String> getLeadPromptCategories() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLeadPromptCategories) ?? '';
  }

  Future<void> saveLeadPromptSchemeVersion(int version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyLeadPromptSchemeVersion, version);
  }

  Future<int> getLeadPromptSchemeVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyLeadPromptSchemeVersion) ?? 0;
  }

  Future<void> saveLeadClassificationPrompt(String text) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLeadClassificationPrompt, text);
  }

  Future<String> getLeadClassificationPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLeadClassificationPrompt) ?? '';
  }

  Future<void> saveLeadExtractionPrompt(String text) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLeadExtractionPrompt, text);
  }

  Future<String> getLeadExtractionPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLeadExtractionPrompt) ?? '';
  }

  Future<void> saveMonitorIntervalSeconds(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMonitorIntervalSeconds, seconds.clamp(15, 3600));
  }

  Future<int> getMonitorIntervalSeconds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyMonitorIntervalSeconds) ?? 60;
  }

  Future<void> saveMonitorAutoCapture(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMonitorAutoCapture, enabled);
  }

  Future<bool> getMonitorAutoCapture() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyMonitorAutoCapture) ?? false;
  }

  Future<void> saveMonitorSelectedGroups(List<String> usernames) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _keyMonitorSelectedGroups,
      usernames.where((u) => u.trim().isNotEmpty).toList(),
    );
  }

  Future<List<String>> getMonitorSelectedGroups() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyMonitorSelectedGroups) ?? const [];
  }

  /// 各群上次抓取时见到的最大消息 createTime（秒）。
  Future<Map<String, int>> getCaptureWatermarks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCaptureWatermarks);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, int>{};
      decoded.forEach((key, value) {
        final id = key.toString();
        final t = value is int
            ? value
            : int.tryParse(value?.toString() ?? '');
        if (id.isNotEmpty && t != null) out[id] = t;
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveCaptureWatermarks(Map<String, int> watermarks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCaptureWatermarks, jsonEncode(watermarks));
  }

  /// 清除所有配置
  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyDecryptKey);
    await prefs.remove(_keyDatabasePath);
    await prefs.remove(_keyIsConfigured);
    await prefs.remove(_keyDatabaseMode);
    await prefs.remove(_keyImageXorKey);
    await prefs.remove(_keyImageAesKey);
    await prefs.remove(_keyManualWxid);
    await prefs.remove(_keyDebugMode);
    await prefs.remove(_keyLaunchPending);
    await prefs.remove(_keyPrivacyAccepted);
    await prefs.remove(_keyDocumentsPath);
    await prefs.remove(_keyAnalyticsExcludedUsernames);
    await prefs.remove(_keyOllamaBaseUrl);
    await prefs.remove(_keyOpenaiApiKey);
    await prefs.remove(_keyOpenaiBaseUrl);
    await prefs.remove(_keyAiProvider);
    await prefs.remove(_keyAiModel);
    await prefs.remove(_keyConfidenceThreshold);
    await prefs.remove(_keyAiAnalysisHours);
    await prefs.remove(_keyLeadPromptCategories);
    await prefs.remove(_keyLeadClassificationPrompt);
    await prefs.remove(_keyLeadExtractionPrompt);
    await prefs.remove(_keyLeadPromptSchemeVersion);
    await prefs.remove(_keyMonitorIntervalSeconds);
    await prefs.remove(_keyMonitorAutoCapture);
    await prefs.remove(_keyMonitorSelectedGroups);
    await prefs.remove(_keyCaptureWatermarks);
  }
}
