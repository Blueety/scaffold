<!-- gate
tier: T2
type: refactor
target_delivery: delivered
target_verification: isolated
confidence: validated
rev: 1
verification_budget: yes
conditional_process: yes
-->

# 实施计划

## 任务概要

- **目标**: 按 `duplicate-scan.md` 保守口径执行第 1–12 条去重/指针化，减少 `templates/AGENTS.md`、`templates/tasks/README.md`、`templates/skills/pre-review/SKILL.md`、`templates/docs/agents/任务分级.md` 的重复表述，不改规则语义。
- **相关文件**:
  - `templates/AGENTS.md`
  - `templates/tasks/README.md`
  - `templates/skills/pre-review/SKILL.md`
  - `templates/docs/agents/任务分级.md`
  - `tasks/2027-01-01-doc-slimming/plan.md`
  - `tasks/2027-01-01-doc-slimming/review.md`
  - `tasks/2027-01-01-doc-slimming/journal.md`
- **验证命令**: 逐条字节对照；`bash -n` / CR 与 BOM 检查；`bash scripts/fixtures/profile-test.sh`、`bash scripts/fixtures/update-test.sh`、`bash scripts/fixtures/gate-test.sh` 抽样段。
- **最弱假设**: 无（纯文档改写，规则语义以原文与独立审查为准）。
- **置信度证据**: `~/workspace/goals/token/hidden_files/duplicate-scan.md`、`report-2026-12-31.md` 已实测列出重复段落与保守节省口径；本仓库 `CONTRIBUTING.md` 已写明验证命令。

## 验证预算

- **预估全量时长**: 全量 fixture 约 20–30 分钟（本机较慢），本次按失败只重跑失败段。
- **并行方式**: 无（串行）；单独抽样 `gate-test.sh` 相关段。
- **时间上限**: 30 分钟；超时即停下汇报。
- **T3 选档理由**: 不适用（T2）。

## 发布影响

- **是否发版**: 否
- **影响谁**: 不适用
- **回滚路径与时长**: 不适用
- **发布不适用理由**: 仅模板文档去重，无发布动作。

## 数据影响

- **迁移方式**: 无 schema 变更
- **备份与恢复演练**: 不涉及数据；改动可由 git 回滚。
- **数据不适用理由**: 纯文档改动，无存量数据。

## 非功能预算

- **性能**: 不适用（文档字节减少）
- **无障碍**: 不适用
- **兼容**: 不适用
- **非功能不适用理由**: 仅模板文档去重，无运行时行为变化。

## 并行评估

- **可并行切片**: 无
- **串行切片**: 01-docs
- **串行理由**: 四份文档的指针互相引用，需一次统一改完并统一审查；单切片串行。

## 步骤

| # | 步骤 | 文件范围 | 风险 | 验证 |
|---|---|---|---|---|
| 1 | 记录改前字节数，按保守清单逐条修改四份模板文档 | 四份模板文档 | 语义误删 / 指针悬空 | 改后字节对照、逐条核对 |
| 2 | 独立子 agent 审查 diff（语义、指针、刻意重复） | 审查报告 | 发现语义丢失 | 逐条处理审查发现 |
| 3 | 跑闸门相关 fixture 与文件一致性检查 | 四份模板文档 | 模板破坏闸门 | `gate-test.sh` 抽样、`profile-test.sh`、`update-test.sh` |
| 4 | 写 journal、提交并推送分支 | `tasks/2027-01-01-doc-slimming/` | — | git status / log |

## 验收-证据映射表

| 验收条目 | 证据方式 | 类型 |
|---|---|---|
| 第 1 条 用户路径走查四处的保守缩减（A L121、G L74 指针化，保留 P/T） | 改前后字节对照 + diff 核对 | 命令 |
| 第 2 条 视觉复核两处指针化（A L120、G L72，权威 P） | diff 核对 + 锚点存在检查 | 命令 |
| 第 3 条 谁审/派不出独立子 agent（A L119、P 理由段、T L122 缩减；保留表与输入清单） | diff 核对 | 命令 |
| 第 4 条 条件层 A L55–62 缩减并保留触发句 | diff 核对 + 字节对照 | 命令 |
| 第 5 条 敏感路径 A L63 保留，T L87 不动 | diff 核对 | 命令 |
| 第 6 条 安全审查四项保留，P 内 L237–239 与 L196 合并 | diff 核对 | 命令 |
| 第 7 条 轻量加严字段（G L84–90 只留适用性、A L125/L126 指针、T 内重复合并） | diff 核对 + 字节对照 | 命令 |
| 第 8 条 验证预算/抖动 G L117–119 指针 A | diff 核对 | 命令 |
| 第 9 条 一次性产物/evidence T L26 与 A L108 互指，A L107 保留 | diff 核对 | 命令 |
| 第 10 条 并行 worktree T L151–152 指针 A，T L150 保留 | diff 核对 | 命令 |
| 第 11 条 只缩 A L114 逐项枚举，L115–118 不动 | diff 核对 + 逐行确认 | 命令 |
| 第 12 条 纯文件同步 T L262 指针 G | diff 核对 | 命令 |
| 刻意重复未删（P 清单九条、谁执行表+输入清单、T 字段表、A 触发句层、Done Means、G 为什么论证、A L63、安全四项、A L117/118） | 独立审查报告逐条核对 | 人工确认 |
| 指针全部锚小节且目标存在 | 独立审查 + 锚点检查 | 人工确认 |
| 四份文件纯 LF、无 BOM | `file` / CR 检查 | 命令 |
| 闸门相关 fixture 通过 | `profile-test.sh`、`update-test.sh`、`gate-test.sh` 抽样段输出 | 命令 |
| 独立审查报告落 `review.md` 并逐条处理 | `review.md` | 人工确认 |
| 字节对照与 journal 记录 | 改前/改后 `wc -c` 对照表 + `journal.md` | 命令 |

## 测试 Seam

- **要测的 seam**: 不适用（纯文档改动，无行为 seam）。
- **公开接口是什么**: 不适用
- **错误与边界**: 不适用
- **为什么选这个 seam**: 不适用

## 用户路径走查

- **执行者**: 不适用（纯文档改动）
- **用户入口**: 不适用
- **主要路径与预期**: 不适用
- **最早端到端检查点切片**: 无
- **早期冒烟与收尾走查**: 不适用
- **不适用理由或等价替代**: 纯文档去重、无用户界面；等价验证为改前后字节对照 + 独立语义审查 + 相关 fixture 实跑。

## 豁免

- **项**: 无
- **理由**: 无
- **到期复查**: 无

## 修订记录

- 无

## 不做什么

- 不做 duplicate-scan.md 的激进项（第 4 条 T 指针化、第 5 条 T L87 指针化、第 7 条 G 全删、第 11 条 A L115–118 下沉、第 13 条 T L116–120 指针化、Done Means / P Output Format 合并等）。
- 不改任何规则语义；有歧义处保留原文并在 journal 标注。
- 不改 `templates/` 文件集合（CONTRIBUTING 树不变），不改 init 脚本。

## 预估 diff 范围

- 新增文件: `tasks/2027-01-01-doc-slimming/{plan,review,journal}.md`
- 修改文件: 上面四份模板文档
- 删除文件: 无

## 确认

- [x] 人已审阅计划（任务指令已给出保守口径与范围）
- [x] 档位声明与实际文件范围一致
- [x] 文件范围合理
- [x] 没有遗漏测试
- [x] 测试 seam 已写入本节
- [x] 验收清单包含真实用户路径走查（不适用已写明理由或等价替代）
- [x] 没有引入不必要依赖
- [x] 验收-证据映射表已填（T2 / T3）
- [x] speculative 的第一步是调研 / 探针，或用户明确接受风险并在确认里写固定行 `风险接受: <批准人> / <YYYY-MM-DD>`
- [x] 条件层按画像 / 触发填了发布影响、数据影响、非功能预算或写明不适用理由
- [x] 并行评估已先评估可并行切片；串行切片写了理由
