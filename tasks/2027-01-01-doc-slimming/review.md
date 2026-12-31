<!-- gate
scope_reconciled: yes
-->

# 审查裁决单

## 审查范围

- **固定点**: `60bc222`（origin/main）
- **审查者**: 独立子 agent `DocSlimmingReview`——全新上下文，未接触主线程会话历史，只看下面列出的事物
- **给了它什么**: `tasks/2027-01-01-doc-slimming/plan.md`、`/home/hatch/workspace/goals/token/hidden_files/duplicate-scan.md`、`/tmp/doc-slimming-review.diff`（`git diff 60bc222 -- templates`）、`templates/skills/pre-review/SKILL.md`，以及本仓库工作区只读访问
- **轮次**: 2（第 1 轮 5 条发现，全部修改；第 2 轮复审确认 5 条全部关闭、0 条新发现）

## 范围对账

- **diff --stat**: `4 files changed, 31 insertions(+), 43 deletions(-)`（`templates/AGENTS.md` +8/-14、`templates/docs/agents/任务分级.md` +9/-11、`templates/skills/pre-review/SKILL.md` +3/-7、`templates/tasks/README.md` +11/-11）
- **逐项计划内 / 计划外**:
  - `templates/AGENTS.md:56`（原 55–62）— 计划内（scan 第 4 条，保留触发清单）
  - `templates/AGENTS.md:102`（原 108）— 计划内（scan 第 9 条）
  - `templates/AGENTS.md:108`（原 114）— 计划内（scan 第 11 条，仅缩 L114）
  - `templates/AGENTS.md:113–115`（原 119–121）— 计划内（scan 第 3 / 2 / 1 条）
  - `templates/AGENTS.md:119–120`（原 125–126）— 计划内（scan 第 7 条；日志内容清单按第 1 轮发现 5 恢复）
  - `templates/docs/agents/任务分级.md:72,74` — 计划内（scan 第 2 / 1 条）
  - `templates/docs/agents/任务分级.md:84–90` — 计划内（scan 第 7 条）
  - `templates/docs/agents/任务分级.md:117`（原 117–119）— 计划内（scan 第 8 条）
  - `templates/skills/pre-review/SKILL.md:35–37` — 计划内（scan 第 3 条 P 理由段）
  - `templates/skills/pre-review/SKILL.md:196` + 删除原 `## 安全审查（按触发）` — 计划内（scan 第 6 条；第 1 轮发现 1 修复后为旧 L196 + 旧 L239 语义并集）
  - `templates/tasks/README.md:26` — 计划内（scan 第 9 条）
  - `templates/tasks/README.md:92` — 计划内（scan 第 7 条延伸：验证治理段去重）
  - `templates/tasks/README.md:96,99–103,109` — 计划内（scan 第 7 条：新格式键提示合并）
  - `templates/tasks/README.md:123` — 计划内（scan 第 3 条）
  - `templates/tasks/README.md:152` — 计划内（scan 第 10 条）
  - `templates/tasks/README.md:262` — 计划内（scan 第 12 条）
  - 计划外: 无（第 1 轮发现 4 指出的收尾字段表两行已逐字还原，当前 diff 不再包含该改动）

## 审查者原文

### 第 1 轮（原文）

## 改动摘要

本次改动只涉及 `templates/` 下四份文档（`AGENTS.md`、`tasks/README.md`、`skills/pre-review/SKILL.md`、`docs/agents/任务分级.md`）。改动的性质量是按 `duplicate-scan.md` 的 1–12 条“保守口径”对重复段落做压缩和指针化：删掉多处重复的字段/流程枚举，改为指向权威小节（任务分级=概念、tasks/README=字段、pre-review=对账、skill=程序）。不新增/删除文件，不改模板文件集合、不改运行时逻辑或生成器。

影响范围：这四份文件是生成项目里 Agent 必读的流程/闸门说明，指针悬空或指错会让生成项目的流程规则失真。本次审查发现一处安全审查触发条件被合并时收窄，以及若干指针锚点/保留项偏离。

## 范围对账

- **diff --stat**（`git diff 60bc222 --stat -- templates`）：

```text
 templates/AGENTS.md                                | 22 ++++++++--------------
 "templates/docs/agents/\344\273\273\345\212\241\345\210\206\347\272\247.md" | 20 +++++++++-----------
 templates/skills/pre-review/SKILL.md               | 10 ++++-------
 templates/tasks/README.md                          | 26 ++++++++++++------------
 4 files changed, 33 insertions(+), 45 deletions(-)
```

- **逐项计划内 / 计划外**：
  - `templates/AGENTS.md:56`（旧 56–62）— 计划内（scan 第 4 条 A L55–62 缩减，保留触发清单句）
  - `templates/AGENTS.md:102`（旧 108）— 计划内（第 9 条 A L108 指针化）
  - `templates/AGENTS.md:108`（旧 114）— 计划内（第 11 条只缩 L114；旧 115–118 当前 L109–112 未动）
  - `templates/AGENTS.md:113`（旧 119）— 计划内（第 3 条）
  - `templates/AGENTS.md:114`（旧 120）— 计划内（第 2 条）
  - `templates/AGENTS.md:115`（旧 121）— 计划内（第 1 条；指针未锚小节见 Spec 发现 2）
  - `templates/AGENTS.md:119`（旧 125）— 计划内（第 7 条；指针目标覆盖不足见 Spec 发现 5）
  - `templates/AGENTS.md:120`（旧 126）— 计划内（第 7 条）
  - `templates/docs/agents/任务分级.md:72` — 计划内（第 2 条）
  - `templates/docs/agents/任务分级.md:74` — 计划内（第 1 条；指针未锚小节见 Spec 发现 3）
  - `templates/docs/agents/任务分级.md:84-90` — 计划内（第 7 条）
  - `templates/docs/agents/任务分级.md:117` — 计划内（第 8 条）
  - `templates/skills/pre-review/SKILL.md:35-37` — 计划内（第 3 条 P 理由段压缩）
  - `templates/skills/pre-review/SKILL.md:196` 及删除旧 237–240 — 计划内（第 6 条 P 内合并；合并造成语义收窄见 Spec 发现 1）
  - `templates/tasks/README.md:26` — 计划内（第 9 条）
  - `templates/tasks/README.md:92` — 计划内（第 7/8 条验证治理字段去重延伸；scan 未单列该行估算）
  - `templates/tasks/README.md:96,99-103` — 计划内（第 7 条 T 内键标记合并）
  - `templates/tasks/README.md:109` — 计划内（同文件指回头块表，第 7 条去重延伸）
  - `templates/tasks/README.md:123` — 计划内（第 3 条）
  - `templates/tasks/README.md:152` — 计划内（第 10 条）
  - `templates/tasks/README.md:202-203` — **计划外**：改动了 scan 第 1 条明确“保留（刻意自包含）”的 T 收尾字段表，删除了 `done`=通过/`failed`=未通过 映射与标记键名；plan 验收表未列此改动（见 Spec 发现 4）
  - `templates/tasks/README.md:262` — 计划内（第 12 条）

## 覆盖

- [templates/AGENTS.md] 已审 — 逐 hunk 对照旧 56–62、108、114、119–121、125–126，及全部新增指针目标。
- [templates/tasks/README.md] 已审 — 逐 hunk 对照旧 26、92、98–102、108、122、151–152、202–203、262，及全部新增指针目标。
- [templates/skills/pre-review/SKILL.md] 已审 — 对照旧 35、37、196、237–240，并检查删除标题在全仓是否被引用。
- [templates/docs/agents/任务分级.md] 已审 — 对照旧 72、74、84–90、117–119，及新增指针目标。

（`tasks/2027-01-01-doc-slimming/plan.md` 作为 Spec 来源读取，不属于被审 diff。）

## 行为变更

- 不适用（纯文档改动：不改公开接口、默认值、错误契约、CLI 参数、文件格式或配置 schema，也不改文件集合/生成器）。
- **规则语义影响**：`templates/skills/pre-review/SKILL.md:196` 合并后，安全审查触发条件从“改动触碰 **auth** / 登录 / …”变为“命中 `auth: yes` 或改动触碰登录 / 会话 / 权限 / 支付 / 密钥 / 用户输入解析 / …”，丢失了 `auth` 路径触发项（见 Spec 发现 1）。其余指针化/压缩逐条核对后，规则语义在指针目标文件中有对应表述（个别目标覆盖不全见发现 4、5）。

## Standards

### 硬违规

- 无。按仓库 `AGENTS.md` 硬约束核对：
  - `templates/` 纯 LF：四份文件 `CR=0`；
  - 无 BOM、编码未变：文件首字节分别为 `# ` / `# ` / `--` / `# `，`file` 均判 UTF-8；
  - 文件集合未变，`CONTRIBUTING.md` 目录树与 `init.sh` / `init.ps1` 无需改动；
  - 未新增依赖、未改脚本。

### 判断题（缺陷基线 / 坏味道）

- 无（纯文档去重；未发现仓库规范/坏味道基线层面的判断项。文档语义与流程问题统一记入 Spec 轴，避免重复报告）。

### 各维度

- **Correctness**：见 Spec 发现 1（安全审查触发收窄）与发现 4/5（指针目标覆盖不足）。
- **Performance**：不适用（文档体积减少）。
- **Tests**：未运行（见 Verification）；fixture 是否仍通过未验证。
- **Security**：`templates/skills/pre-review/SKILL.md:196` 安全审查触发列表丢失 `auth` 路径条件，见 Spec 发现 1。
- **Conventions**：LF/无 BOM/无 CR 通过；新增指针沿用「文件」的「小节」写法，但两处只指文件名未指小节（见 Spec 发现 2、3）。
- **Docs**：四份活文档自身已改；文件集合未变，`CONTRIBUTING.md` 树与 `README` 无需更新（与 plan 一致）。

## Spec

### 缺失 / 部分实现

- 无阻塞性遗漏：duplicate-scan 第 1–12 条保守项都已落地（逐条见下表）；但指针锚点、语义保持与保留项有下面 5 条发现。

### 范围蔓延

- **发现 4**：`templates/tasks/README.md:202-203` 改动了 scan 第 1 条要求保留的 T 收尾字段表，且 plan 验收项未列此改动。

### 实现可疑

- **发现 1 [P2，confidence 0.85]** — `templates/skills/pre-review/SKILL.md:196`
  - 旧 L196 写的是“改动触碰 **auth** / 登录 / 权限 / 支付 / 密钥 / 用户输入解析，或 CI 配置 / 闸门 / 画像文件时”必须做安全审查；删除的旧 L239 写的是“命中 `auth: yes`，或本次 diff 触碰登录 / 会话 / …”。合并到 L196 后变成“命中 `auth: yes` 或改动触碰登录 / 会话 / 权限 / 支付 / 密钥 / 用户输入解析 / …”，把原来的 **auth 路径触发**替换成了画像 `auth: yes` 条件，丢失了 diff 触碰 auth 路径的触发。`AGENTS.md:57` 和 `任务分级.md` 的敏感路径规则仍把 `auth` 列为一类路径，pre-review 审查清单与它们不一致，且违反 plan“不改任何规则语义”。
  - `跳过后果: 当改动的文件命中 auth 路径但画像 `auth: no`（或无画像），且改动描述不落入“登录/会话/权限/支付/密钥/用户输入解析”字样时，审查者按 L196 可能不触发安全审查，安全专项检查被漏做；旧规则明确要求这种改动也做四项核对。`

- **发现 2 [P2，confidence 0.90]** — `templates/AGENTS.md:115`
  - 新句“细则见 `docs/agents/任务分级.md` 的「人检查点与独立审查」与 `skills/user-walkthrough/SKILL.md`”：后者是整份文件指针，未指明小节；违反 plan 验收“指针全部锚小节且目标存在”与本次审查口径“禁止整份文件指针”。
  - `跳过后果: 读者按“细则见”无法直接定位规则，必须通读整份 user-walkthrough skill；若该 skill 后续改节标题/重排，这一指针也没有锚点可校验，容易漏掉真正约束（早期冒烟、降级路径、失败回路）。`

- **发现 3 [P2，confidence 0.90]** — `templates/docs/agents/任务分级.md:74`
  - 新句“细节（含早期冒烟）见 `skills/user-walkthrough/SKILL.md` 与 `skills/pre-review/SKILL.md` 的「用户路径走查（T2）」”：前者整份文件无小节，且“含早期冒烟”对应的章节是「早期冒烟与收尾走查（面向用户的 T2 / T3 切片任务）」。
  - `跳过后果: 与发现 2 相同——读者无法按指针直达早期冒烟/降级路径/失败回路的具体小节；该新增引用不满足计划对指针锚定的验收要求。`

- **发现 4 [P3，confidence 0.75]** — `templates/tasks/README.md:202-203`
  - scan 第 1 条明确“T 字段表保留（刻意自包含）”，plan 验收项 1 也写“保留 P/T”；但 diff 修改了收尾表 `## 用户路径走查` 与 `## 验证记录` 两行，删除了 `done` = 通过 / `failed` = 未通过的自包含映射以及 `verification_record:` 标记键名，这两处只能在同文件别处（如 L99、L102 的「规矩」）找到。
  - `跳过后果: 只读收尾字段表来核对 journal 的读者/检查者不再能从该表本身看出 `done`/`failed` 的结论对应关系与门禁标记键；这张表被刻意保留的“自包含”属性被削弱，且属于计划外改动。`

- **发现 5 [P3，confidence 0.80]** — `templates/AGENTS.md:119`
  - 旧 L125 明确列出 journal 内容清单（目标、主要提交 SHA、改动文件清单、验证结果、用户路径走查、验证记录、抖动登记、发布记录、依赖登记、安全审查、CI 兜底、遇到的问题、下次注意什么、涉及的 ADR 编号、下一步、雾区变化、一致性走查、结束状态）；新 L119 改为“各节与 gate 头块字段见 `tasks/README.md` 的「机器字段：gate 头块」与「收尾：journal.md 要给出**去向**」”。但这两个目标小节都没有列出：目标、改动文件清单、验证结果、涉及的 ADR 编号、雾区变化、一致性走查（tasks/README 的收尾表只列 7 节；`改动文件清单` 的全节要求只在 `tasks/_template/journal.md` 与 `check-gates.awk` 里）。指针声称“各节见”，目标却不含这些节。
  - `跳过后果: 新接手者若只按 AGENTS 指针读 tasks/README 两节而不看 journal 模板，会漏掉目标/改动文件清单/验证结果/涉及的 ADR/雾区变化/一致性走查这些必填节，生成项目闸门会按 `JOURNAL_SECS` 与 `改动文件清单` 检查报错（见 `templates/scripts/check-gates.awk:23-30,1881-1887`）。`

### 验收标准 → 证据（plan 验收表 + duplicate-scan 保守清单 1–12）

| plan 验收条目 / duplicate-scan 项 | 对应证据（当前工作区行号） | 结论 |
|---|---|---|
| 1. 用户路径走查四处缩减（A L121、G L74，保留 P/T） | `AGENTS.md:115`、`任务分级.md:74` 已指针化；P 程序段 `pre-review:249-260` 未动；T 收尾表 `tasks/README.md:202` 被改动 | 已做；T 字段表行改动见发现 4 |
| 2. 视觉复核两处指针化（A L120、G L72，权威 P） | `AGENTS.md:114`、`任务分级.md:72` → `pre-review:237`「视觉复核（改动影响渲染时）」存在；P 程序段未动 | 已做 |
| 3. 谁审/派不出独立子 agent 三处缩减（保留表与输入清单） | `AGENTS.md:113`、`pre-review:35,37`、`tasks/README.md:123`；`pre-review:25-52` 表与输入清单未动 | 已做；指针均锚到小节 |
| 4. 条件层 A L55–62 缩减并保留触发句 | `AGENTS.md:56` 保留触发清单句；指向 `任务分级:25`「条件层」与 `tasks/README:66`「条件层（画像 + 触发）」 | 已做；见未判断注 |
| 5. 敏感路径 A L63 保留，T L87 不动 | 当前 `AGENTS.md:57` 内容与旧 L63 一致；`tasks/README.md:87` diff 未触及 | 已做 |
| 6. 安全审查四项保留，P 内 L237–239 与 L196 合并 | `pre-review:196` 四项清单保留；旧 237–240 删除；无外部引用删除的标题 | 已做；合并导致语义收窄见发现 1 |
| 7. 轻量加严字段（G L84–90 只留适用性、A L125/L126 指针、T 内重复合并） | `任务分级.md:84-90`、`AGENTS.md:119-120`、`tasks/README.md:96,99-103`；P 清单 `pre-review:188-197` 保留 | 已做；指针覆盖见发现 5；T 键合并净字节未降（约 +150B，未达 scan 估算 859B） |
| 8. 验证预算/抖动 G L117–119 指针 A | `任务分级.md:117` → `AGENTS.md:44-50`、`tasks/README.md` 机器字段/规矩 | 已做 |
| 9. 一次性产物/evidence T L26 与 A L108 互指，A L107 保留 | `tasks/README.md:26`、`AGENTS.md:102`；`AGENTS.md:101` 覆盖裁决句未动 | 已做 |
| 10. 并行 worktree T L151–152 指针 A，T L150 保留 | `tasks/README.md:152` → `AGENTS.md:79-86`；`tasks/README.md:151` 文件范围写法未动 | 已做 |
| 11. 只缩 A L114，L115–118 不动 | 仅 `AGENTS.md:108`（旧 L114）改动；当前 `AGENTS.md:109-112`（旧 L115–118）未动 | 已做 |
| 12. 纯文件同步 T L262 指针 G | `tasks/README.md:262` → `任务分级.md:119`「纯文件同步」 | 已做 |
| 刻意重复：P 审查清单九条 | `pre-review:188-197` 九项未删（L196 为第 6 条计划内合并） | 保留 |
| 刻意重复：谁执行表 + 输入清单 | `pre-review:25-52` 未动（仅 L35/37 理由段压缩） | 保留 |
| 刻意重复：tasks/README 字段表 | 机器字段表 `tasks/README.md:58-70` 未动；收尾表 `L202-203` 被改 | 部分触碰（发现 4） |
| 刻意重复：AGENTS 触发句层 L18–32/L63/L96/L104 | Required Reading、当前 L57、旧 L96/L104 对应段均不在 diff | 保留 |
| 刻意重复：Done Means | `AGENTS.md:129` 起未在 diff | 保留 |
| 刻意重复：G「为什么」论证 | 任务分级「为什么 T2 也要独立审查」段未在 diff | 保留 |
| 刻意重复：敏感路径升级句（A 旧 L63） | 当前 `AGENTS.md:57` 未动 | 保留 |
| 刻意重复：安全审查四项清单 | `pre-review:196`、`执行者.md:48`、`commands.md:43`、`_template/journal.md:140`、`security-review/SKILL.md` 均保留；AGENTS 旧 L59 副本随第 4 条缩减删除 | 清单本体保留；边界见未判断 |
| 刻意重复：A 旧 L117 hooksPath 命令 / L118 闸门拦不住清单 | 当前 `AGENTS.md:111-112` 未动 | 保留 |
| 指针全部锚小节且目标存在 | 除 `AGENTS.md:115`、`任务分级.md:74` 两处整份文件指针外，其余新增指针目标均存在（`AGENTS:56→任务分级:25/T:66`、`AGENTS:102→T:12`、`AGENTS:108→T 机器字段/条件层/规矩`、`AGENTS:113→pre-review:25/任务分级:53`、`AGENTS:114→pre-review:237`、`AGENTS:119→T 收尾:196/机器字段`、`pre-review:37→任务分级:53`、`T:26→AGENTS:87/122`、`T:123→任务分级:53/pre-review:25`、`T:152→AGENTS:79`、`T:262→任务分级:119`）；删除的 `安全审查（按触发）` 标题在 baseline/当前均无其他引用 | 不通过（发现 2、3） |
| 四份文件纯 LF、无 BOM | `file` + CR 计数：4 文件 CR=0、UTF-8、无 BOM | 通过 |
| 闸门相关 fixture 通过 | 本次审查未运行（见 Verification / 未判断） | 未验证 |
| 独立审查报告落 `review.md` 并逐条处理 | 不在本次 diff；待主线程落盘 | 不在本次范围 |
| 字节对照与 journal 记录 | 实测：AGENTS 30,098→23,886（省 6,212B）；T 31,993→30,162（省 1,831B）；P 29,250→28,671（省 579B）；G 20,903→17,800（省 3,103B）；合计省 11,725B（scan 保守估算 13,225B，达成 88.7%）。journal 记录不在 diff，未核 | 实测达成但低于估算，不阻塞 |

### 指针与语义核对补充（非发现）

- `pre-review:196` 保存的四项清单（越权 / 注入 / 密钥落盘 / 日志泄密）仍在；`安全审查（按触发）` 原章节在 baseline 也无外部引用，删除无悬空引用。
- `tasks/README.md:92` 指针目标未列验证预算三字段名（预估全量时长 / 并行方式 / 时间上限），但字段名仍在 `AGENTS.md:50` 与 `tasks/_template/plan.md:53-59`，且闸门报错 `check-gates.awk:1351` 会给出字段名，视为可接受。
- `任务分级.md:84` 压缩掉切片文件范围细则（每行一个路径 / 不许 glob / 目录以 `/` 结尾），细则仍在 `tasks/README.md:151`（权威小节保留），视为可接受，但该句指针只点名机器字段/规矩，未点名 `切片文件范围与并行 worktree` 小节。
- `AGENTS.md:108` 把闸门检查枚举指向 tasks/README 三个小节，其中 `[DEBUG-` 残留 / 架构模块表 / 文档相对路径 / ADR 互指不在这些小节内；但相关规则仍在 `AGENTS.md:107/112`、`templates/README.md:78`、`docs/adr/README.md:99` 与 check-gates 源码，且 scan 第 11 条本就把它判为可删重复枚举，不列为发现。

## Verification

- **已运行**：
  - `git diff --stat 60bc222 -- templates`、`git diff -U0 60bc222 -- templates`（逐 hunk 与行号核对）
  - 行尾/编码检查：四文件 `CR=0`；`file` 判 UTF-8；首字节无 BOM
  - 字节对照：baseline（`git show 60bc222:<path> | wc -c`）vs 当前 `wc -c`
  - 指针目标存在性检索与 baseline 对照（`olem_explore` / 只读 git 查询）
- **未运行**：
  - `bash scripts/fixtures/gate-test.sh`（含 `G-pristine`）、`update-test.sh`、`profile-test.sh`：本次审查要求只读、不跑测试；需主线程/执行者运行，尤其 `G-pristine`（只改 templates 时首个会红）。
  - `bash -n`：未改 shell 脚本，不适用。
- **视觉证据**：不适用（改动不影响渲染）。
- **用户路径走查（T2）**：不适用（纯文档，无用户界面/入口）。已核对 plan 的等价替代（改前后字节对照 + 独立语义审查 + 相关 fixture 实跑）：前两项本次已做，fixture 实跑留给执行者/主线程。

## 未判断的

- **fixture / G-pristine 是否通过**：未运行测试，无法判断生成项目闸门是否零违规；需执行者/主线程实跑 `gate-test.sh`（至少 G-pristine）与 `profile-test.sh` / `update-test.sh` 相关段。
- **scan 第 6 条“四处清单不删”的具体四处**：scan 未点名四处；AGENTS 旧 L59 的四项清单副本随第 4 条缩减被删，是否属于第 6 条“误删”无法从 scan 原文明判。四项清单本体仍在 `pre-review:196`、`执行者.md:48`、`commands.md:43`、`_template/journal.md:140`、`security-review/SKILL.md`，语义未消失。
- **plan 验收表声称的执行证据**：`journal.md` 与 fixtures 输出未在本次输入/diff 中提供，无法核对“已跑过”的声明（plan 的 `[x]` 勾选不作为证据）。
- **逐项字节节省分解**：只实测了四文件总量（省 11,725B），未对每个 scan 子项做精确字节分解；T 内键合并的相对净变化为按行长的估算。

## 小结

- **Standards**：0 条（硬违规 0、判断题 0；LF/BOM/文件集合检查通过，文档问题归 Spec）。
- **Spec**：5 条，最严重 — `templates/skills/pre-review/SKILL.md:196` 安全审查触发条件合并时丢失了 `auth` 路径触发（P2），其余为两处整份文件指针（`AGENTS.md:115`、`任务分级.md:74`）、计划外改动保留的 T 收尾字段表（`tasks/README.md:202-203`）、以及 `AGENTS.md:119` 的指针目标未覆盖被删的 journal 小节清单。

### 第 2 轮（原文）

## 逐条核验（二轮）

1. **发现 1（已解决）** — `templates/skills/pre-review/SKILL.md:196`：当前为「命中 `auth: yes`，或改动触碰 auth / 登录 / 会话 / 权限 / 支付 / 密钥 / 用户输入解析 / CI 配置 / 闸门 / 画像文件时…」，`auth` 路径触发与 `会话` 均已补回，与旧 L196 + 旧 L239 的并集语义一致；四项清单（越权 / 注入 / 密钥落盘 / 日志泄密）仍在同一行，且并入「审查者原文 / journal 安全审查 / 与 Standards、Spec 并列 / 只看 diff 与证据」等原 L239 要求。语义恢复。
2. **发现 2（已解决）** — `templates/AGENTS.md:115`：指针改为 `docs/agents/任务分级.md` 的「人检查点与独立审查」与 `skills/user-walkthrough/SKILL.md` 的「走查步骤」「判定」；`skills/user-walkthrough/SKILL.md` 存在 `## 走查步骤` 与 `## 判定`，两处均为小节锚点，不再有整份文件指针。
3. **发现 3（已解决）** — `templates/docs/agents/任务分级.md:74`：改为锚 `skills/user-walkthrough/SKILL.md` 的「早期冒烟与收尾走查（面向用户的 T2 / T3 切片任务）」（与 `user-walkthrough:25` 标题逐字一致）与 `skills/pre-review/SKILL.md` 的「用户路径走查（T2）」（`pre-review:249` 存在）。两处目标小节均存在，不再有整份文件指针。
4. **发现 4（已解决）** — `templates/tasks/README.md:202-203`：当前 diff 在这两行已无 hunk，收尾表两行与基线逐字一致：L202 恢复「结论与值不一致（`done` = 通过 / `failed` = 未通过）」与「旧格式（无 `walkthrough:` 键）豁免」；L203 恢复「新格式（头块有 `verification_record:` 键）缺节或空节打回」「旧 journal 无该键豁免」。收尾字段表自包含性恢复，计划外改动已撤销。
5. **发现 5（已解决）** — `templates/AGENTS.md:119`：已恢复完整 journal 内容清单：目标、主要提交 SHA、改动文件清单、验证结果、用户路径走查、验证记录、抖动登记、发布记录、依赖登记、安全审查、CI 兜底、遇到的问题、下次注意什么、涉及的 ADR 编号、下一步、雾区变化、一致性走查、结束状态共 18 项；括号内仍保留指向 `tasks/README.md` 的「机器字段：gate 头块」与「收尾：journal.md 要给出**去向**」的字段/查法指针。不再遗漏节名。

**新问题检查**：更新后的 diff 无新增语义丢失、无整份文件指针、无计划外改动；新增/修改指针均锚到存在的小节（任务分级:25/53、pre-review:25/237/249、user-walkthrough:25/走查步骤/判定、AGENTS:44/79/87/122、tasks/README 对应标题与「规矩」块）。`templates/tasks/README.md:92,109` 的同文件指针压缩仍与首轮一致，目标小节存在且语义有等价规则，不列发现。

## 覆盖

- [templates/AGENTS.md] 已审 — 复核 L56、102、108、113–115、119–120 及全部指针目标。
- [templates/tasks/README.md] 已审 — 复核 L26、92、96、99–103、109、123、152、202–203、262；确认 202–203 恢复基线且 202/203 不再出现在 diff。
- [templates/skills/pre-review/SKILL.md] 已审 — 复核 L35、37、196 及删除的旧 237–240（`安全审查（按触发）` 仍无外部引用）。
- [templates/docs/agents/任务分级.md] 已审 — 复核 L72、74、84–90、117；确认 L74 标题精确匹配 `user-walkthrough:25`。
- 更新后 stat：`4 files changed, 31 insertions(+), 43 deletions(-)`；四文件 CR=0、UTF-8、无 BOM。

## 行为变更

- 不适用（纯文档改动，不改对外接口/运行时行为/文件集合）。
- 规则语义影响：首轮发现的 `pre-review:196` 安全审查触发收窄已修复，恢复触发 `auth` 路径与 `会话`；其余为指针化与压缩，未发现新增规则语义变化。

## Spec / Verification / 结论

- **二轮发现**：0 条（5 条首轮发现全部关闭；无新发现）。
- **字节节省**：实测当前总量省 **11,213B**：AGENTS 5,881B（30,098→24,217）、tasks/README 1,717B（31,993→30,276）、pre-review 569B（29,250→28,681）、任务分级 3,046B（20,903→17,857）。低于 scan 保守估算 13,225B（AGENTS 估算 6,892B，达成约 85%），前提是 1–12 条保守项均未遗漏、规则语义未改；**判定：不阻塞**。
- **未运行**：按只读审查要求未跑 `gate-test.sh`（含 `G-pristine`）/ `update-test.sh` / `profile-test.sh`；仍建议主线程/执行者在收尾前实跑（`G-pristine` 在只改 templates 时最先可能红）。视觉复核/用户路径走查：不适用（纯文档）。
- **结论**：**无未解决的 Critical / 阻塞项**；可进入下一流程（review.md 落盘、fixture 验证由主线程执行）。

## 逐条处理

| # | 审查者发现（原文摘要） | 处理 | 依据 |
|---|---|---|---|
| 1 | `pre-review:196` 安全审查触发合并时丢失 `auth` 路径触发（P2） | 改 | 补回为「命中 `auth: yes`，或改动触碰 auth / 登录 / 会话 / 权限 / 支付 / 密钥 / 用户输入解析 / CI 配置 / 闸门 / 画像文件时…」；第 2 轮已确认语义恢复（四项清单保留）。 |
| 2 | `AGENTS.md:115` 指向 `skills/user-walkthrough/SKILL.md` 未锚小节（P2） | 改 | 改为锚「走查步骤」「判定」；第 2 轮确认小节存在、非整份指针。 |
| 3 | `任务分级.md:74` 指向 `skills/user-walkthrough/SKILL.md` 未锚小节（P2） | 改 | 改为锚「早期冒烟与收尾走查（面向用户的 T2 / T3 切片任务）」与 pre-review 的「用户路径走查（T2）」；第 2 轮确认标题逐字匹配。 |
| 4 | `tasks/README.md:202-203` 改动保留的收尾字段表、自包含性削弱且计划外（P3） | 改 | 两行逐字还原基线文本；第 2 轮确认当前 diff 不再包含该两行。 |
| 5 | `AGENTS.md:119` journal 内容清单指针目标未覆盖被删节名（P3） | 改 | 恢复完整 18 项 journal 内容清单并保留 tasks/README 字段指针；第 2 轮确认无遗漏。 |

## 审查者明确未判断的

- **fixture / G-pristine 是否通过**：审查者只读未跑；已由主线程实跑抽样与相关 fixture（见 `journal.md` 的「验证结果」）。
- **scan 第 6 条“四处清单不删”的具体四处**：scan 未点名四处；四项清单本体仍在 `pre-review:196`、`执行者.md:48`、`commands.md:43`、`_template/journal.md:140`、`security-review/SKILL.md`，语义未消失。
- **plan 验收表声称的执行证据**：审查者未见 journal 与 fixture 输出（属正常，审查在验证之前）。
- **逐项字节节省分解**：只实测了四文件总量；逐项字节分解已记入 `journal.md`。

## 结论

第 1 轮 5 条发现全部按「改」处理并在第 2 轮由同一独立子 agent 确认关闭；第 2 轮 0 条新发现。**无未解决的 Critical / 阻塞项**，审查通过。相关 fixture 由主线程在提交前实跑（见 `journal.md`）。
