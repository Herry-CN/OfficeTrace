# 群聊商机抓取流水线

实现位于 `lib/services/lead/`，逻辑移植自 fantastic-funicular 的 `TodoService.generateFromChat` + `AIService`。

## 流程

1. **取消息**：从 `DatabaseService` 读取目标群，按设置中的分析时窗（默认 24h）过滤文本消息  
2. **规范化**：转为 `[时间] [发送者]: 内容` 行，并做规则信号打分  
3. **分段**：时间间隙约 45 分钟、约 2200 字、最多 25 条、标签切换时可切段  
4. **分类**：规则分 + AI `classifyBusinessSegment`（recruitment / procurement / resource / expert / irrelevant）。`other` 不作为模型标签  
5. **提取**：相关段调用 `extractBusinessLeads`，并与规则兜底结果合并。单独的「采购 / 岗位 / 预算 / 报价 / 招聘」不能绕过模型的无关判断  
6. **滚动摘要**：相邻段保留上一两句摘要，减轻上下文割裂  
7. **过滤去重**：置信度阈值（默认 0.75）→ 同群同发送者时间 / 同标题 / 描述 Jaccard 去重  
8. **落库**：写入文档目录 `LeadTrace/leads.json`

## 关键类

| 类 | 职责 |
|----|------|
| `AiClientService` | Ollama/OpenAI、JSON 解析、分类/提取 prompt |
| `LeadPipelineService` | 分段、规则、合并、去重协调 |
| `LeadStore` | CRUD 与持久化 |
| `Lead` | 商机模型 |

## 分类口径

入库只存 `recruitment` / `procurement` / `resource` / `expert` / `other`。`other` 留给历史记录和未能归类的已入库商机，模型提示词要求不要输出 other。求购必须有具体物品、服务、设备或报价；资源是渠道、合作伙伴、场地或介绍且没有具体采购标的。专家只收找老师、讲师、顾问的需求方。

可在界面修改的只有分类说明、分类提示词、提取提示词。规则词、JSON 外壳和系统提示不能在界面修改。图文或链接标题如果没有明确供需动词，规则不会仅凭「招聘」「采购」入库。

## AI 配置

设置页「商机 AI 配置」：

- provider：`auto`（优先 LM Studio）/ `openai`（OpenAI 兼容，含 LM Studio）/ `ollama`
- OpenAI 兼容 Base URL（LM Studio 默认 `http://localhost:1234/v1`）
- Ollama Base URL（默认 `http://localhost:11434`）
- API Key（本地 LM Studio 可填 `lm-studio` 或留空）
- 模型名、置信度阈值、分析时窗

推荐本地组合（本机实测）：

- 硬件：RTX A1000 6GB + 32GB RAM
- 模型：`Qwen2.5-7B-Instruct` Q4_K_M（中文商机分类/提取效果好，显存友好）
- 服务：LM Studio Local Server `1234`，加载后 LeadTrace 选「OpenAI 兼容 / LM Studio」

活体对接测试：

```powershell
$env:LEADTRACE_LIVE_AI=1
flutter test test/lead_lmstudio_live_test.dart
```

## 后续可选增强

- 图片 OCR / 链接卡片商机  
- embedding 语义去重  
- CRM 导出
