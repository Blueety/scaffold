# 任务目录

## 任务从哪来

复杂任务不是凭空开始的：先在网页对话里把需求聊清楚、压成一份 **Task Handoff**，再复制成本任务的 `prd.md`。交接卡里每一节都标了去处：

- 标 `→ prd.md` 的（Goal / Requirements / 验收标准 / Constraints / Risks）→ 抄进本任务的 `prd.md`
- 标 `→ 长期文档` 的（现状 / 数据 / 术语与决策）→ 进 `CONTEXT.md` 或 `docs/architecture.md`，**不要**再抄进 `prd.md`——活文档和快照混在一起，两边都会过期

够 ADR 三条准入（难以撤销 + 没有背景会困惑 + 是真实取舍）的决策进 `docs/adr/`；不够格的留在 `prd.md` 的 `## 术语与决策`，跟着任务目录走。

## 任务子目录

每个复杂任务创建一个子目录：

```
tasks/<日期>-<简述>/
  prd.md          需求文档
  plan.md         实施计划
  review.md       审查裁决单（只有 T2 / T3 需要）
  journal.md      执行日志
  evidence/       证据（按需；视觉复核 / 用户路径走查的截图、测量输出、走查报告，随任务提交；
                  走查证据 / 验证者报告建议放 evidence/walkthrough/）
```

一次性脚本、演练副本、批量应用器**不放在这里**：一律放系统临时目录（`${TMPDIR:-/tmp}`）下的本任务目录 `${TMPDIR:-/tmp}/<项目名>/<任务目录名>/work/`（与 `tasks/` 下同名，见 `AGENTS.md`；项目可在 `AGENTS.md` 的「## 项目约定」里覆盖位置）。收尾（journal 写完后）删 `work/`；阻塞时保留，路径写进 journal 的「## 遇到的问题」。项目里没有「收尾要删」的一次性脚本——删没删干净机器验不了，放外面就不用验。

**证据不是一次性产物**：截图、测量输出、用户路径走查报告放 `tasks/<日期>-<简述>/evidence/`（走查证据放 `evidence/walkthrough/`），**随任务目录提交**——它要跟 `review.md` 一起被下一个人、下一台机器读到，放系统临时目录必然打不开。优先写测量值和取数命令（文本、体积小），截图只留关键帧；引用时写**仓内相对路径**，不写绝对路径。走查证据要脱敏（token / 密码 / 个人数据不进仓库）。

## 模板目录

`tasks/_template/` 里有六个空白模板。新建任务时从这里复制（事故复盘只在出事故时用 `postmortem.md`）：

```bash
cp tasks/_template/prd.md tasks/2026-08-04-add-login/prd.md
cp tasks/_template/plan.md tasks/2026-08-04-add-login/plan.md
cp tasks/_template/journal.md tasks/2026-08-04-add-login/journal.md
# 档位是 T2 / T3 时必须（审查由独立子 agent 做，见 docs/agents/任务分级.md）
cp tasks/_template/review.md tasks/2026-08-04-add-login/review.md
# 只有需要拆成多个切片时才用（见下）
cp tasks/_template/slice.md tasks/2026-08-04-add-login/01-schema.md
# 事故复盘：时间线 / 影响 / 根因 / 为什么闸门没逮住 / 补什么新检查（必须产出新闸门或套件）
cp tasks/_template/postmortem.md tasks/2026-08-04-add-login/postmortem.md
```

## 机器字段：gate 头块

闸门要读的字段只有一个写法：**文件第一行的 HTML 注释块**。块内一行一键 `键: 值`（半角冒号 + 一个空格，键固定 ASCII），渲染时不可见，人读的正文照旧自由写。

```
<!-- gate
tier: T2
type: bug-repro
-->
```

| 文件 | 认的键 | 值域 |
|---|---|---|
| `plan.md` | `tier`、`type`、`target_delivery`、`target_verification`、`confidence`、`rev`、`verification_budget`、`conditional_process` | `tier` ∈ T0–T3；`type` ∈ `feat` / `refactor` / `bug-repro` / `bug-norepro`；`target_delivery` ∈ `undelivered` / `partial` / `delivered`；`target_verification` ∈ `unchecked` / `isolated` / `end_to_end`（T2 / T3 批准时必填）；`confidence` ∈ `speculative` / `plausible` / `validated` / `verified`（T2 / T3 批准时必填）；`rev` = 正整数（初始 1）；`verification_budget` = `yes`（验证预算/选档理由的新格式标记；旧 plan 没有这个键时按旧格式豁免）；`conditional_process` = `yes`（条件层新格式标记；旧 plan 无此键豁免） |
| `docs/project-profile.md` | `online_service`、`existing_data`、`auth`、`public_release` | 四个键全部声明，值只认 `yes` / `no`；不许新增第五键；`## 变更记录` 须有内容（改画像留痕） |
| `prd.md` | `tier` | 同上（可选：档位在 Step 3.3 才定） |
| `NN-*.md`（切片） | `type`、`tier`、`status`、`commit`、`delivery`、`verification` | `type` ∈ `slice` / `decision`；`status` ∈ `pending` / `in_progress` / `completed` / `cancelled`；`commit` = 一个 SHA；`delivery` ∈ `undelivered` / `partial` / `delivered`（completed 必须 delivered）；`verification` ∈ `unchecked` / `isolated` / `end_to_end`（completed 必须填） |
| `journal.md` | `status`、`commit`、`rejections`、`walkthrough`、`delivery`、`verification`、`blocked_reason`、`verification_record`、`conditional_process` | `status` ∈ `DONE` / `DONE_WITH_CONCERNS` / `BLOCKED` / `NEEDS_CONTEXT`；`commit` = 一个 SHA；`rejections` = 十进制整数（仍只数 `review.md`「逐条处理」条目）；`walkthrough` ∈ `done` / `na` / `failed`（空 = 未填）；`delivery` ∈ `undelivered` / `partial` / `delivered`；`verification` ∈ `unchecked` / `isolated` / `end_to_end`；`blocked_reason` ∈ `waiting_on` / `needs_user` / `cannot_complete`（仅 BLOCKED / NEEDS_CONTEXT 必填，正文写固定行 `恢复条件: ...`）；`verification_record` = `yes`（验证记录/抖动登记的新格式标记；旧 journal 没有这个键时按旧格式豁免）；`conditional_process` = `yes`（条件层新格式标记：发布记录 / 依赖登记 / 安全审查 / CI 兜底四节；旧 journal 无此键豁免） |
| `review.md` | `scope_reconciled` | `yes`（范围对账新格式标记；旧 review 没有这个键时按旧格式豁免；有键时必须填 `yes` 且「## 范围对账」非空） |

### 条件层（画像 + 触发）

`plan.md` 头块有 `conditional_process: yes` 时：

| 节 / 字段 | 何时必填或写「不适用 + 理由」 | 闸门查什么 |
|---|---|---|
| `## 发布影响`：是否发版 / 影响谁 / 回滚路径与时长 / 发布不适用理由 | T2 / T3、`online_service` 或 `public_release` 为 yes、命中发布触发 | 是 → 影响谁 + 回滚路径与时长必填；否 / 不适用 → 发布不适用理由必填；画像 yes 不能写不适用 |
| `## 数据影响`：迁移方式 / 备份与恢复演练 / 数据不适用理由 | T2 / T3、`existing_data` 为 yes、命中迁移 / 表结构触发 | 必填两字段；触发命中时迁移方式须含 expand-contract；误报在 plan `## 豁免` 写项 / 理由 / 到期复查 |
| `## 非功能预算`：性能 / 无障碍 / 兼容 / 非功能不适用理由 | T2 / T3、`online_service` / `public_release` 为 yes、命中 UI / 性能触发 | 必须实测数字或「不适用（理由）」；不许形容词；整节不适用写非功能不适用理由 |
| `## 并行评估`：可并行切片 / 串行切片 / 串行理由 | **T2 / T3 必填**（默认先评估并行） | 串行切片非「无」时必须写具体理由（文件重叠 / 依赖 / 共享状态等） |
| `## 豁免`：项 / 理由 / 到期复查 YYYY-MM-DD | 触发误报时使用 | 到期日期过期视为无效并报违规；不许永久豁免 |

`journal.md` 头块有 `conditional_process: yes` 时，必须带四节（旧 journal 无此键豁免）：

| 节 | 闸门查什么 |
|---|---|
| `## 发布记录`：是否发布 / 发布版本 / 发布时间 / 冒烟结果 / 观察窗口 / 发布不适用理由 | 收尾时是否发布须明确；标已发布必须有版本 / 时间 / 冒烟结果（失败或未跑打回）/ 观察窗口；否 / 不适用须理由；画像 online/public_release yes 不能写不适用 |
| `## 依赖登记`：`依赖 | 来源 | 用途` | 本次提交改 lockfile 时核对新增依赖有对应有效行（来源 + 用途）；无新增写「无」 |
| `## 安全审查`：是否触发 / 审查依据 / 安全审查结论 / 安全不适用理由 | 命中 auth 敏感路径时是否触发必须为是、结论必须为通过；画像 `auth: yes` 时必须明确是否触发（否写理由） |
| `## CI 兜底`：CI 配置 / 无 CI 兜底 / CI 理由 | 仓库没有 CI 配置且任务收尾时，必须写无 CI 兜底 + CI 理由 |

- **敏感路径自动升级审查**：`scripts/check-gates.sh --staged` 的 `sensitive` 项检查 auth / 支付 / 登录 / 权限 / 密钥路径、CI 配置、闸门文件（`scripts/check-gates.*` / `.githooks/` / `gate.conf`）与画像文件的改动必须属于一个 T2 / T3 任务、在「相关文件」列出且有非空 `review.md`；首次提交（尚无 HEAD）豁免。画像修改另须在 `## 变更记录` 加一行（diff 新增含 `|` 的行）。
- **画像漂移警告**：`profile` 项在检测到迁移目录 / 部署配置 / lockfile / 登录相关依赖而对应画像为 `no` 时只输出 `[!]` 警告（不拦截）；在 `docs/project-profile.md` 的 `## 豁免` 写 `项`（migration / deploy / lockfile / auth_deps）/ `理由` / `到期复查` 可抑制到到期；过期后重新警告。
- **旧项目兼容**：没有 `docs/project-profile.md` 时 `profile` 项只提示补画像、不拦截；旧 plan / journal 没有 `conditional_process:` 键时条件段检查整体豁免。
- **`postmortem.md`**（任务目录下可出现）：五节「时间线 / 影响 / 根因 / 为什么闸门没逮住 / 补什么新检查」必须有实质内容，且「补什么新检查」不能写「无」——每次事故必须产出一条新闸门或套件。

正文里的验证治理段（闸门检查）：`plan.md` 的「## 验证预算」（头块有 `verification_budget:` 键的新格式 plan：T2 / T3 必填预估全量时长 / 并行方式 / 时间上限，T3 还须「T3 选档理由」；T0 / T1 可写「不适用」；旧 plan 没有这个键时按旧格式豁免）；`journal.md` 的「## 验证记录」（本轮验证成本：全量次数 / 各次耗时）与「## 抖动登记」（套件 / 失败形态 / 单跑复现结果 / 处置；抖动不许改阈值放水，登记且单跑通过才可放行）——T2 / T3 且头块有 `verification_record:` 键（值 `yes`）的新格式 journal 必填，存量 journal 没有这个键时按旧格式豁免。

规矩：

- **写歪就是违规**：全角冒号、大小写变体（`t2` / `Done`）、多余文字（`tier: T2（可能升级）`）、不认识的键、同一个键写两遍——闸门都会报出来并给出正确写法。不再兼容旧的散文形态（`- **档位**:` 这种写法已经不再被读取）。
- **`键:` 后面留空 = 还没填**：模板里就是这样留位的。没填不算违规，该字段是否必填由各自的检查决定（`plan.md` 的档位/类型必填；`prd.md` 的档位可选；`journal.md` 的状态没填 = 还没收尾——这时不查 `commit`、`## 验证结果`、`## 改动文件清单` 等收尾字段；但带 `walkthrough:` 键的新格式仍要求第 12 节存在，且 `walkthrough:` 已填 `done` / `na` / `failed` 时走查字段照常按值检查，提前填了 `walkthrough: done` 就会查字段，历史日志不必回填）。
- **`walkthrough:` 键是新格式标记**：写 `done` / `na` / `failed`（空 = 未填）。旧 journal 没有这个键 → 按旧格式豁免：不要求第 12 节、不查走查字段。**不要删新模板的 `walkthrough:` 键**——删了就退化成旧格式豁免；只加键不写节会被拦。`failed` 时 `status` 不许写 `DONE` / `DONE_WITH_CONCERNS`，只许 `BLOCKED` / `NEEDS_CONTEXT`（或修好重走）。结论与值必须一致：`done` 的结论须精确为 `通过`，`failed` 须精确为 `未通过`。
- **`verification_budget:` 键是验证预算的新格式标记**：写 `yes`。头块有这个键时 T2 / T3 的 plan 必须有「## 验证预算」（三字段非空，T3 还须「T3 选档理由」）；T0 / T1 可写「不适用」。旧 plan（含基线 main 上带 target_* 但无此键的）按旧格式豁免，**不要删新模板的 `verification_budget:` 键**伪装旧格式。
- **`verification_record:` 键是新格式标记**：写 `yes`。T2 / T3 新格式 journal 必须有「## 验证记录」与「## 抖动登记」两节；旧 journal 没有这个键时按旧格式豁免，**不要删新模板的 `verification_record:` 键**伪装旧格式。
- **双轴状态（delivery × verification）**：新模板的 `delivery` / `verification` 键也是新格式标记；旧 journal / plan / 切片没有新键时按旧格式整体豁免，**不要删键伪装旧格式**。新模板带键留空 = 未填，收尾 / 批准时必填，闸门拦空值。一致性：`DONE` ⇒ delivered 且 verification≠unchecked；`DONE_WITH_CONCERNS` ⇒ partial 或 isolated / unchecked；`walkthrough: done` ⇒ verification=end_to_end；`BLOCKED` / `NEEDS_CONTEXT` ⇒ delivery≠delivered。T1 的新模板 journal 也要求双轴一致与「计划收尾 rev」（与 plan `rev` 对账），但不与 plan 目标对账；T2 / T3 的 plan `target_delivery` / `target_verification` 与 journal 收尾对账，低于目标只能 `DONE_WITH_CONCERNS` 并在「## 结束状态」写「低于目标原因」。
- **初始置信度与 rev**：T2 / T3 plan 的 `confidence` 按最弱一步定级：speculative / plausible / validated / verified。speculative / plausible 必填「最弱假设」（哪步是猜的、猜错代价）；validated / verified 必填「置信度证据」引用行（实测记录 / 文档 / 仓库路径），附不出就降级；speculative 的第一步必须是调研 / 探针，或在确认里写固定行 `风险接受: <批准人> / <YYYY-MM-DD>`（批准人与日期都要填；说明文字不算）。journal 不填完成置信度。`rev`（所有新格式 plan，T1 起）初始 1，修订 +1 并在「## 修订记录」加一行（改什么 / 为什么 / 谁批准）；`rev > 1` 时修订记录必须非空；收尾在 journal「## 结束状态」记「计划收尾 rev」，与 plan 的 `rev` 一致（不分档位）。
- **验收-证据映射表**：T2 / T3 plan 的「## 验收-证据映射表」逐行写 `| 验收条目 | 证据方式 | 类型 |`，类型只能是 命令 / 走查 / 人工确认 / 无；证据方式非空；「无」必须带理由；有「无」行时 journal 的 `verification` 不许 `end_to_end`。T1 不填。
- **阻塞与取消**：`BLOCKED` / `NEEDS_CONTEXT` 时头块 `blocked_reason` 必填，正文固定行 `恢复条件: ...` 必填。切片 `status: cancelled` 时「取消原因」必填；前置切片 cancelled 时下游不许 `completed`（除非计划修订去依赖）；有 cancelled 切片且 journal `delivery: delivered` 时须在「下一步」说明取消切片与范围变化，否则降 `DONE_WITH_CONCERNS`。
- **下一步分级与去向**：journal「## 下一步」每条要有 `分级: 必须` / `分级: 建议` 与 `去向:` 行；去向可为 `docs` / `adr` / `memory` / `journal` / `tasks/<日期>-<简述>/`。`DONE` 时「必须」项的去向必须是**已建**的后续任务目录，否则先建后续任务或把状态降为 `DONE_WITH_CONCERNS`。
- **头块必须在第一行**：`<!-- gate` 前面不能有空行、标题或别的注释；没闭合（缺 `-->`）也是违规。

`review.md` 只有一个范围对账新格式标记键 `scope_reconciled:`（`yes`）；旧 review 没有这个键时按旧格式豁免。`status` 与 `commit` 的人类可读说明仍写在 journal 的 `## 结束状态` / `## 主要提交` 两节里，但闸门只读头块。

正文里的字段行（`- **目标**:` / `- **相关文件**:` / `- **优先级**:` 这些）只认 `-` + 空格 + `**标签**` + 半角冒号。全角冒号、`*` / `+` 列表符会被当成**没填**，闸门会额外指一行「这一行写法不对」——看到这条就直接改成半角。

## 什么时候建任务目录

用 `docs/agents/任务分级.md` 的两轴模型判定（规模 × 类型，取更严的那个），不要凭感觉。信号、`怎么量`、阈值都在那份里，这里不复制。

- 两轴都落在免检线内 → **T0**：不建目录、不写 plan，直接改完跑测试
- 介于两条线之间 → **T1**：建目录、写 `plan.md`，不要求 `prd.md` 和 `review.md`。计划落盘是为了派执行者子 agent——它只认文件，对话里的计划传不过去
- 有信号落在升级线 → 建目录
- 升级线 + 涉及公开接口或跨模块 → 建目录，并且 seam 写进 `plan.md`（T2 / T3 随 plan 一次批准，不另设检查点）
- 修 bug 且现象无法稳定复现 → **不看规模，建目录并按 T3 走**

**T2 / T3 还要多一份 `review.md`**（审查裁决单）：这两档的审查必须由**独立子 agent** 做，报告原文贴进裁决单再逐条处理。`check-gates.sh` 会检查它是否存在且填全——见 `docs/agents/任务分级.md` 的「人检查点与独立审查」。**派不出独立子 agent 时任务阻塞在这一步**，不许主线程自审顶替；改动影响渲染时，裁决单里还要有视觉复核的证据（截图路径或测量值）。

两处容易踩的界线：

- **只提交 `plan.md` 不要求裁决单**（计划落盘这一步早于实施）；一旦提交的文件命中这份计划的「相关文件」，就必须先有非空的 `review.md`。这条判据取 `HEAD ∪ 索引 ∪ 工作区`——把计划从索引里删掉、或者根本没 `git add`，都躲不过去。
- **`相关文件` 里写 glob（`src/*`）不算归属判据**：闸门跳过它，等于这个任务名下的代码不受这条检查保护。写目录或具体文件才有效。

## 大需求拆成多个任务

一个 prd 装不进单个会话时，拆成多个**切片**（`NN-<简述>.md`，同一个任务目录里），每个声明它被谁挡着：

```
tasks/2026-08-04-add-login/
  prd.md            # 总目标
  01-schema.md      # 被谁挡: 无（可立即开始）
  02-api.md         # 被谁挡: 01
  03-ui.md          # 被谁挡: 02
```

切片文件名是 `NN-描述.md`：**1–2 位数字**开头（`01-`、`1-` 都行，分隔符用 `-` 或 `_` 都行），`check-gates.sh` 按这个规则找切片。三位以上数字开头的（`2026-10-31-调研.md`）当普通笔记，不检查——那种文件放 `tasks/` 外面更合适。

每个切片从 `tasks/_template/slice.md` 复制：档位 / 类型 / 状态 / 主要提交写在顶部的 gate 头块里（见上面「机器字段：gate 头块」），优先级 / 完成后可以看到什么 / 完成标准 / 文件范围 / 被谁挡写在正文里，`scripts/check-gates.sh` 会校验。两个容易搞错的点：

- **优先级 ≠ 可执行性。** P0 表示重要，依赖关系表示**现在能不能做**。一张 P0 的切片，如果前置还没完成，也要等。
- **任务前沿**：所有前置都已完成的那些切片，才是现在能动的。下一个该做的就是它们里面优先级最高的那个。

### 切片文件范围与并行 worktree

- **文件范围写法**：每行一个路径，不许 glob；目录以 `/` 结尾；允许与其他切片重叠的锁文件 / barrel / 配置用 `shared:` 前缀（例 `shared: package-lock.json`），合并时串行处理并写明说明。只拦真正的 glob：`*` / `?`、`{a,b}` 花括号展开、带范围或否定的字符类（如 `[a-z]` / `[!0-9]`）；Next.js / Astro 的 `[id]`、`[...slug]` 这类方括号动态段按普通路径字符处理。同任务非 shared 范围重叠会被闸门拦下（重新切分 / 加依赖串行化 / 标 shared；比较前统一归一化 `./` 与分隔符）；两个 `in_progress` 切片重叠同样拦（同工作树有效；并行 worktree 靠静态检查 + 审查范围对账）。新模板切片（T1 起）都查文件范围；`completed` 时 delivery=delivered 且 verification 必填。
- **并行切片（仅 T2 / T3）**：协调者派发前为每个并行切片建独立 Git worktree + 分支，固定放在仓库外同级目录 `../<项目名>-worktrees/<切片名>`（不建仓库内），切片正文填 `worktree` / `分支` 字段；T1 与串行任务留空或写「无」，主目录直接改。合并顺序由协调者定，逐个合并跑相关闸门，全部合并后跑全量闸门；完结或 cancelled 切片必须删 worktree + 分支，journal 收尾写清理结果（`git worktree list` 只剩主目录）。
- **边界**：worktree 不是沙箱——端口、本地数据库、未入库文件（`.env` 等）不隔离；协调者派发时交代各切片端口与本地配置；依赖目录不共享时注意磁盘与安装成本。

### 提交粒度

**一个任务目录对应一个主要提交。** 多切片任务里，多个切片可以合成同一个提交（一次 `git add -A` 后提交），把 SHA 回填到每个切片的「主要提交」，状态改成 `completed`。

**不要在每个切片做完时单独提交，除非那个切片已经过了审查。** T2 / T3 的代码提交要求 `review.md` 已经存在且非空（闸门按 `plan.md` 的「相关文件」判归属），而审查（Step 3.8）看的是「固定点到当前工作区」的 diff。切片级提交排在审查之前，会在提交时被拦下——那一步本来就不该发生。

这条不只是习惯：`skills/pre-review/SKILL.md` 要「从固定点到**当前工作区**的 diff」（`git add -A` 之后 `git diff --cached <固定点>`），固定点默认就是**上一个任务的主要提交**。粒度乱了，审查范围就无从确定。

### 决策条目 vs 执行切片

切片只装「已经知道怎么做」的活。若某一步本质是**待决策的问题**——选型、取哪个口径、要不要做、做到多大——别把它硬写成切片：先落一条**决策条目**（问题 + 一段结论 + 依据），拿到结论再拆执行切片。依据是「能不能现在就把问题**精确表述**出来」：

- 能精确表述 → 开（决策条目或执行切片）
- 不能 → 留在**雾区**（`prd.md` 的 `## Not yet specified`），**不要**预切成切片大小的假切片

### 雾区（Not yet specified）

确定在后面、但现在还看不清的东西，写进 `prd.md` 的 `## Not yet specified`：一两行「疑似的问题 + 什么时候回来看它」。它随任务推进会变清晰：每解掉一个决策条目，就回来看有没有能落成新切片/新决策条目的。判据同上——**能不能精确表述**，不是能不能现在回答。

规则：

- 每个切片是**垂直**的（贯穿 schema / API / UI / 测试），不是一个横向的层
- 切片**别落 T3**：规模轴到 `≥5 文件 / 跨会话`（见 `docs/agents/任务分级.md`）就是切太粗，再竖切一刀。垂直切片天然 4 文件左右，落在 T2 —— 别拿 T1 当上限，那和「必须垂直」直接打架
- 每个切片做完都能独立演示或验证
- **「被谁挡」**只写真正卡住它的前置切片编号（1–2 位数字，如 `01`、`01, 02`；日期 / ADR 号不算），没有就写「无」
- 任何前置都做完的切片，就是下一个该做的

## 需求变了怎么办

`prd.md` 是任务开始时的快照，不是活文档。需求后来变了，**先改 `prd.md` 并单独提交**，再继续实现——不要只在新一轮对话里补一句。

理由：`skills/pre-review/SKILL.md` 的 Spec 轴拿 `prd.md` 当基准去查范围蔓延和漏项。基准过期了，这一轴就变成噪音——要么放过真实缺口，要么把正确的实现报成蔓延。

四步：

1. 改 `prd.md`，把变化写进 Requirements / 验收标准 / Out of Scope
2. 检查 `plan.md` 和切片文件是否需要新增或作废
3. 改代码和测试
4. 重新对照完整 `prd.md` 验证旧行为没被破坏

**每次发现需求和实现不一致，都要明确判断方向**：是实现偏离了规格，还是规格已经落后于真实需求。两个方向都合法，但必须说清是哪个。

## 收尾：journal.md 要给出**去向**

`journal.md` 是任务的最后一份文件，也是唯一会被归档、之后没人再读的东西。所以它的两节不是「写点感想」，是**必须分流**：

| 节 | 要求 | 闸门查什么 |
|---|---|---|
| `## 用户路径走查` | 第 12 节（新格式带 `walkthrough:` 键时必填）：执行者 / 步骤与结果 / 证据 / 卡点 / 不适用理由或等价替代 / 结论 / 走查打回次数；走不通打回，修复后重走完整路径并保留失败记录；T2 来源写进 `review.md`，T3 验证者报告放 `evidence/walkthrough/`；走查打回**不混入** `rejections` | **查形式**：新格式缺节、字段空、结论与值不一致（`done` = 通过 / `failed` = 未通过）、`failed` 配 `DONE` / `DONE_WITH_CONCERNS`、`走查打回次数` 非十进制整数；旧格式（无 `walkthrough:` 键）豁免；不判内容质量 |
| `## 验证记录` | 本轮验证成本：全量跑了几次、每次多久；受影响集 / 单套关键耗时。T2 / T3 必填；T1 可写「不适用」 | **查形式**：T2 / T3 新格式（头块有 `verification_record:` 键）缺节或空节打回；T0 / T1 不强制；旧 journal 无该键豁免 |
| `## 抖动登记` | 套件名 / 失败形态 / 单跑复现结果 / 处置；没有抖动写「无」；抖动不许放宽阈值放水，登记且单跑通过才可放行 | **查形式**：同上；缺节或空节打回，不判内容质量 |
| `## 遇到的问题` | 每条带证据：提交 SHA / 闸门输出 / 「重跑了 N 次才过」的那条命令 | 不查（机器判不了「算不算证据」） |
| `## 下次注意什么` | 每条必须有去向，四选一 | **查**：按**条目**判，条目里要有一行正好是 `去向: docs` / `去向: adr` / `去向: memory` / `去向: journal`；箭头写法、全角冒号都算没写 |
| `## 下一步` | 每条有 `分级: 必须/建议` 与 `去向:`；`DONE` 时「必须」项去向是已建后续任务目录 | **查**（新格式）：分级与去向格式、`DONE` 时必须项指向存在的 `tasks/<目录>`；旧格式无新键豁免 |
| `## 结束状态` | 收尾记「计划收尾 rev」、低于目标原因、worktree 清理结果；阻塞时正文写 `恢复条件: ...` | **查**：新格式收尾必填「计划收尾 rev」整数；BLOCKED / NEEDS_CONTEXT 查 `blocked_reason` 与 `恢复条件`；低于目标 / worktree 清理在跨文件检查中查 |
| gate 头块的 `rejections` | N = `review.md`「逐条处理」的条目数（T1 写 0）。**只有一个定义**：不是「重跑了几次验证」，那个数写在 `## 遇到的问题` 里当证据；走查打回单独记在走查段的 `走查打回次数`，**不填这里** | 只验格式（十进制整数），不验内容 |

去向只有四种，写法是**整行** `去向: <值>`（写在那个条目里，可以是它的下一行）。四种字面量是：

```
去向: docs
去向: adr
去向: memory
去向: journal
```

它们的含义：

- `docs` —— 顺手写进 `docs/` 里的活文档（如 `docs/pitfalls.md`：问题 / 现象 / 原因 / 解决）
- `adr` —— 落成 `docs/adr/NNNN-slug.md`（够三条准入时）
- `memory` —— 写进跨会话的记忆，不进仓库文档
- `journal` —— 只对本次有效，留在本文件

整行必须**正好**是上面四行之一：后面跟一句说明、写成箭头（`→ docs`）、用全角冒号，都算没写。

为什么要求得这么死：`tasks/_archive/` 在全量自查里是跳过的，`skills/self-audit` 走查的是文档一致性、不读历史 journal。**没有去向的经验等于没写。** 闸门只查形式（有没有写出口），不查内容质量——判质量只会退化成勾选表演。

## 归档

头块的 `status` 是 `DONE` 且已经提交之后，把它移进 `tasks/_archive/`：

```bash
mkdir -p tasks/_archive
git mv tasks/2026-08-04-add-login tasks/_archive/
git commit -m "chore: 归档 add-login"
```

**先 `mkdir -p`**：目录不存在时 `git mv` 会把任务目录**改名成** `_archive`——文件被拍平到 `tasks/_archive/` 底下，任务名那层没了。更糟的是拍平之后 `tasks/_archive/` 会被全量自查当归档目录整个跳过，那些文件就再没有全量检查兜着了。

**单独提交，别混进实现提交**——否则 `pre-review` 的 diff 里会多出一堆重命名，掩盖真正的改动。

`tasks/` 只放**在飞的**任务。原因不是整洁，是成本：全量自查逐个任务目录扫，成本随目录数线性增长（本机 20 个目录约 6 秒），而 `tasks/` 只增不减。

归档的语义：

- **全量自查跳过** `tasks/_archive/`——那是已完成、不会再变的快照
- **`--staged` 不跳过**：改到归档里的文件，照样按正常闸门查
- **纯重命名（R100，内容一字未变）不算改动**——否则「归档」这个被推荐的动作本身会
  因为旧格式被判红。移动时顺手改了内容，就照常查。
- 反过来，**拍平归档照样报**：那层的文件从此不在任何全量检查的覆盖里，必须当场拦
- 显式点名也照查：`bash scripts/check-gates.sh tasks/_archive/2026-08-04-add-login`

`_archive/` 自己不是一个任务目录，它下面的子目录才是——往它顶层直接放文件会被 `check-gates.sh` 报错（那正是上面「改名成 `_archive`」的后果）。

## 闸门升级后的存量违规

模板的 `scripts/check-gates.sh` 会随脚手架更新一起进来，而**新规则对历史文件是全红的**：昨天还是零违规，今天可能是几百条。这不是你的代码坏了，是旧任务记录按旧格式写的。

**同步不是治理。** 上面这种情况要单列一个任务；同步本身只按 `docs/agents/任务分级.md` 的「纯文件同步」判档——只动文档与机制文件、`src/` 零改动时是 T1，别把两件事合成一个 T3。例外：`walkthrough:` / `verification_record:`（journal）与 `verification_budget:`（plan）是为存量兼容加的表头键——旧文件没有这些键时对应新段 / 新字段按旧格式豁免，同步后不会因缺第 12 节、验证记录 / 抖动登记或验证预算变红；想回填是可选，不是治理项。

先分类，再选路线——一刀切通常不是最省事的：

| 方案 | 适合 |
|---|---|
| 只归档「纯记录」目录，回填「还在用的」目录（承载验证脚本、被文档引用的） | 想保住手头的工具，其余当作历史快照 |
| 全部归档 | 任务记录已经没有参考价值 |
| 原地回填全部 | 记录还要长期读，且愿意逐文件补 |
| **不加豁免清单** | 这是默认：几百条是「旧格式」不是「不该管」，豁免会让新任务一起失去可信度 |

三条硬规矩：

- **归档前 `mkdir -p tasks/_archive`**（见上一节），否则文件被拍平、整层永久免检
- **改路径引用**：`tasks/<任务>/` → `tasks/_archive/<任务>/`，文档、脚本、`docs/pitfalls.md` 里的命令都要跟着改
- **回填要标注来源**：补的字段只能来自 `git log` 与原文；判断性的内容要写明「这是归档回填，不是当时的记录」，`review.md` 尤其不能伪造一次没发生过的审查
- **机器字段要换成 gate 头块**：旧写法的 `- **档位**:` / `- **类型**:` / `- **结束状态**:` 已经不再被读取，回填时补文件第一行的头块（见上面「机器字段：gate 头块」），否则那几条违规永远消不掉

闸门变绿不等于内容正确：它只校验结构，表里某一格被改错它看不出来。回填后自己读一遍。

## 命名规范

```
tasks/2026-08-04-add-login/
tasks/2026-08-05-fix-null-pointer/
```

用 `日期-简短英文描述`，不要用中文或空格。
