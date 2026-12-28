# Vibecoding 工作流脚手架 —— 一份介绍

> 给第一次接触的人。读完你应该知道：它解决什么问题、怎么开始、一个任务走一遍长什么样、以及它不适合什么场景。
>
> 想直接动手：看 [README 的「十分钟看到闸门拦一次」](README.md#十分钟看到闸门拦一次)。

## 一句话

一条命令生成完整项目骨架，骨架里带**一套让 AI 按流程干活、并且能被机器检查的规则**。

它不是目录模板，是流程模板：目录、文档、角色提示词、闸门检查器、提交钩子，全都预置好并对齐。

## 它解决什么问题

和 AI 一起写代码，真正崩掉的地方通常不是模型不够强，而是这四件事：

| 症状 | 这里的对策 |
|---|---|
| 需求聊得很透，然后在聊天记录里蒸发了 | 任务目录 `tasks/<日期>-<简述>/` 存 `prd.md` / `plan.md` / `journal.md`。开一个新会话，读这三份就能接上 |
| AI 说「已完成」，但没有真的跑过 | 每个流程有**退出门槛**，不是步骤清单：修 bug 先要一条能对**这个** bug 变红的命令；提交前要真跑验证命令并贴输出 |
| 计划写一套、实现另一套 | 计划和实现**换人**：规划的人停在自己的计划上，派一个只拿到 `prd.md` + `plan.md` 的执行者去做；大改动的审查再换第三个上下文 |
| 上次踩过的坑这次再踩 | 坑进 `docs/pitfalls.md`，决策进 `docs/adr/`，术语进 `CONTEXT.md`，任务提醒必须标去向——都不留在聊天里 |

核心判断：**写下来的规则靠自觉，能跑起来的规则才靠得住。** 所以这里的规矩大多是命令，不是提醒。

## 全景：四段流程

`WORKFLOW.md` 把流程分成四段，产物全落在仓库里，不在聊天记录里：Phase 1 网页对话澄清、Phase 2 终端搭建、Phase 3 单任务执行、Phase 4 循环。检查器在三个 git 时机自动跑；人工检查点集中在 T2 / T3 那两次，另加 7 类不可逆外部动作随时会停。

![四段流程：Phase 1 网页对话 → Phase 2 终端搭建 → Phase 3 任务执行 → Phase 4 重复；check-gates.sh 在提交、合并、推送时自动运行](assets/flow.svg)

Phase 3 内部按档位分流（T0 免检、T1 落 plan 后直接做、T2 / T3 停两次），展开见[「一个任务走一遍」](#一个任务走一遍)。

## 怎么开始（摘要）

最短路径——clone、init、Windows / Linux 命令、前十分钟看到闸门拦一次——在 [`README.md` 的「十分钟看到闸门拦一次」](README.md#十分钟看到闸门拦一次)。这里只留两件第一次接触要知道的事。

平台状态：Windows、Linux、macOS 三平台都已在 CI 上实际跑过——Windows 做全量目录树校验与三个验收 fixture；Linux 做 `templates/` 与 `init.sh` 产物的逐字节比对并跑 fixture；macOS 用系统 bash 3.2 生成项目、再用系统 `/bin/sh` 跑闸门。

唯一要记住的是：`core.hooksPath` 存在 `.git/config` 里，**不随 clone 走**——把项目 clone 到别的机器后要重跑一次 `git config core.hooksPath .githooks`。项目名接受集以两个 init 脚本为准（两边完全一致），规则见 README 的「十分钟看到闸门拦一次」。

### 生成出来的东西

**完整的目录树只有一份**：[`CONTRIBUTING.md` 的「生成出来的项目」](CONTRIBUTING.md#生成出来的项目)。这里只说它给了你什么（树不复制，复制出来的会漂）：

> 下表和本文其它地方出现的 `docs/…`、`skills/…`、`tasks/…` 都是**生成出来的那个项目里**的路径，不是本脚手架仓库的路径（本仓库里它们在 `templates/` 下）。

| 位置 | 作用 |
|---|---|
| `AGENTS.md` | 项目规范，AI 每轮必读 |
| `CONTEXT.md` | 领域词表，术语定案时填 |
| `docs/architecture.md` | 模块边界，提交时和实际模块目录双向比对 |
| `docs/commands.md` | 验证命令写死在文档里，不让 AI 猜 |
| `docs/pitfalls.md` | 踩过的坑：问题 / 现象 / 原因 / 解决 |
| `docs/adr/` | 决策记录 |
| `docs/agents/` | 三个角色的提示词（架构师 / 执行者 / 验证者）+ 任务分级 |
| `docs/project-profile.md` | 项目画像四键（线上服务 / 存量数据 / 登录权限 / 对外发布）；默认全 no，改画像走 T2 独立审查 |
| `docs/release.md` | 发布手册：版本 / changelog / 灰度 / 回滚 / 观察项 / 分支保护指引 |
| `skills/` | 10 个流程：tdd、refactor、bug-fix、pre-review、receiving-review、research、repo-audit、self-audit、user-walkthrough、security-review |
| `tasks/README.md` | 任务目录怎么建、怎么归档、条件层字段、闸门升级后的存量违规怎么治 |
| `tasks/_template/` | prd、plan、journal、review、slice、postmortem 六个模板 |
| `scripts/check-gates.sh` `.awk` | 闸门检查器（核心层 + 画像层 + 触发层 + 敏感路径升级） |
| `.githooks/` | `pre-commit` 提交时跑 `--staged --incremental`；`pre-merge-commit` 合并时跑 `--staged` 全量；`pre-push` 推送前补一次工作区全量（不读增量缓存） |
| `.github/workflows/` | 示例 CI `gates.yml`：push / PR 跑闸门全量 + 受影响集；分支保护设 required check、禁强推 |
| `src/` | 空目录，你的代码 |

## 一个任务走一遍

```mermaid
flowchart TD
    A[提一句需求] --> B[AI 只读分析<br/>声明档位 T0–T3]
    B -->|T0<br/>免检| G
    B -->|T1<br/>通知后直接做| C1[计划落盘 plan.md]
    B -->|T2 / T3| C[人批准 plan<br/>检查点 ①]
    C --> D
    C1 --> D
    D[架构师派执行者子 agent<br/>只给 prd + plan<br/>不给规划过程的对话]
    D --> F[按 plan 实施 → 跑验证 → 闸门 B 清理]
    F --> W[用户路径走查<br/>T0 豁免 / T1 自走 / T2 审查者 / T3 独立验证者]
    W --> H{档位?}
    H -->|T1| K[自审 diff]
    H -->|T2 / T3| I[独立子 agent 双轴审查<br/>含 T2 走查 / 产出 review.md]
    I --> J[人读裁决单<br/>检查点 ②]
    J --> G
    K --> G
    G[commit] --> L[journal.md<br/>证据 + 每条提醒标去向]
```

真实用户路径走查不是「接口测试全绿就算过」：T0 豁免；T1 由实现者从真实用户入口走一遍；T2 由独立审查者走（能起界面 / 运行就自己走，起不了就核对执行者按同一 skill 提供的证据，并在 `review.md` 写明来源是审查者实测还是执行者提供）；T3 或面向用户交付派全新上下文的**独立验证者**，只给产品入口、使用说明、`prd.md` 验收标准与测试账号，不看代码 / plan 实现细节 / diff / 会话历史。走不通就打回，修完重走完整路径；失败记录保留，未通过不许 `DONE`。面向用户的 T2 / T3 切片任务在 plan 指定最早端到端检查点切片，早期冒烟只走主路径子集，收尾走查补分支、不重走未变路径。

条件层按三层启停：核心层永远查（证据先于断言、闸门绿才提交、不丢代码和数据、journal 记实际结果）；画像层按 `docs/project-profile.md` 四键（`online_service` / `existing_data` / `auth` / `public_release`，默认全 no，语义固定、不许第五键）启停发布影响 / 数据影响 / 非功能预算 / 发布记录 / 安全审查 / 依赖登记；触发层按本次改动启停（动表结构 → 数据迁移；动登录 / 权限 / 支付 → 安全审查；要发版 → 发布记录；新增依赖 → 依赖登记）。不适用写理由、可被审查者打回；误报在画像 / plan 的 `## 豁免` 写项 / 理由 / 到期复查（YYYY-MM-DD），过期重新警告。旧项目没有画像文件时只查核心层并提示补画像，不拦截。敏感路径（auth / 支付 / CI 配置 / 闸门 / 画像文件）改动强制 T2 / T3 + 独立 `review.md`；画像漂移只警告；无 CI 配置时 journal 必须写「无 CI 兜底 + 理由」；事故复盘用 `postmortem.md` 且必须产出一条新闸门或套件。条件化环节：自用工具 PRD 可一句话需求、research 选型触发、TDD 逻辑 / bug 触发（纯文案样式用截图 / 测量替代）、无界面项目走查走 API 调用方路径、ADR 面向长期项目。

新模板从 T1 起带几项秒级字段：`plan.md` 的 `rev`（初始 1，修订 +1 并在「修订记录」写一行）；`journal.md` 收尾写 `delivery` / `verification` 双轴（与 `status` 一致）、`## 结束状态` 记「计划收尾 rev」并与 plan 的 `rev` 对账、阻塞时写 `blocked_reason` 与固定行 `恢复条件: ...`、「下一步」每条写 `分级: 必须/建议` 与 `去向:`（DONE 时「必须」项须指向已建的真实后续任务目录）；切片写文件范围（每行一个路径、不许 glob、目录以 `/` 结尾，completed 时 delivery=delivered 并填 verification）。T2 / T3 再加 `target_delivery` / `target_verification`（双轴目标）、`confidence`（按最弱一步定级；最弱假设或证据引用行）、验收-证据映射表（「无」行须带理由），journal 双轴与目标对账，审查者贴 `git diff --stat` 做范围对账。旧任务文件没有这些新键时按旧格式豁免。

大需求拆成并行切片时：切片文件范围每行一个路径、不许 glob、目录以 `/` 结尾；允许重叠的锁文件 / barrel / 配置标 `shared:` 并串行合并；非 shared 重叠会被闸门拦下。仅 T2 / T3 并行切片由**协调者**（主线程）为每个切片建独立 worktree + 分支（仓库外同级目录 `../<项目名>-worktrees/<切片名>`），决定合并顺序并负责清理；T1 与串行任务不建，主目录直接改。被派发的子 agent（执行者 / 审查者 / 验证者 / research）不得再派发。

### 档位：先量事实，再决定重量

档位由**两条轴**定，取更严的那个：

- **规模轴**：T0 单文件无行为变化 / T1 ≤3 文件行为局部 / T2 4 文件或跨模块或动公开接口 / T3 ≥5 文件或架构级或跨会话
- **类型轴**：加功能·重构 / bug 可复现 / bug 不可复现（最后一类**不看规模直接 T3**）

判据必须来自量出来的事实——文件数、`lsp references` 条数、有没有现成测试——不能来自「这个很简单」。

### 打断次数

| 档位 | 你要做的事 |
|---|---|
| T0 | 无 |
| T1 | 无。AI 发一行档位声明就继续做，你事后看 diff |
| T2 / T3 | 2 次：批准 `plan.md`、读 `review.md` 裁决单 |

另有 7 类**不可逆外部动作**随时会停：部署、花钱、删改数据、权限密钥、隐私外传、有副作用的第三方请求、申请新服务。这两类检查点不接受预先授权。

## 四道闸门

这里挑的是**四条最贵的**：人工判断最贵、绕过代价最高的那种。完整的机器检查清单在下一节，`WORKFLOW.md` 的「闸门清单」另有 7 行，三者是「重点 / 全部 / 流程节点」三种视角，不是三套不同的东西。

| 闸门 | 卡在哪 | 判据 | 谁来判 |
|---|---|---|---|
| 闸门 A | 修 bug，进根因假设前 | 一条**已实跑过**、能对**这个** bug 变红的命令 | 人确认；检查器验字段非空 |
| 规划 / 实施分离 | 计划批准后 | 实施者是独立子 agent，输入只有 `plan.md`（+ 有则 `prd.md`）+ 规范文件 | 机器验不了，靠流程与审查 |
| 闸门 B | 提交前 | 非 `.md` 文件里没有 `[DEBUG-` 残留（自动；确实要谈论这个标记的文件，首行写 `# gate-b: mentions-marker` 自我声明）；一次性产物按 `AGENTS.md` 的生效口径摆放（默认在项目外），项目里没有可删的一次性脚本 | `check-gates.sh` 自动 |
| 规模底线 | 提交时 | 任务累计改 ≥4 个 `src/` 文件却没声明 T2/T3 | `check-gates.sh` 自动 |

`pre-commit` 钩子跑的是 `scripts/check-gates.sh --staged`，它检查的东西包括：

- `[DEBUG-` 残留
- `docs/architecture.md` 的模块表 vs 实际模块目录（双向）
- `plan.md`：头块里的档位 / 类型，正文里的目标 / 相关文件 / 验证命令 / 步骤表 / 确认清单
- `journal.md`：章节齐全（含用户路径走查，仅新格式）、头块里的结束状态与走查值合法、`walkthrough: failed` 不许 `DONE` / `DONE_WITH_CONCERNS`、验证结果有内容且不写「应该可以」、每条提醒都有去向
- 切片文件、`review.md`（T2/T3 必须存在且填全；新格式还需「## 范围对账」非空，`scope_reconciled: yes` 标新格式，旧格式无该键豁免）
- **新格式 plan（T1 起）**：`rev` 与 `rev > 1` 时的修订记录；T2 / T3 另有 `target_delivery` / `target_verification` / `confidence`、验收-证据映射表（类型只能是命令 / 走查 / 人工确认 / 无；「无」须有理由、与 journal verification 咬合）
- **journal 新字段（T1 起）**：`delivery` / `verification` 与 status 一致性、`## 结束状态` 的「计划收尾 rev」与 plan `rev` 对账（T2 / T3 再与目标对账）、`blocked_reason` 与 `恢复条件: ...`、「下一步」分级与去向（DONE 时「必须」项须指向已建真实后续任务目录）、取消切片范围说明
- **切片与跨文件一致性**：新格式切片文件范围非空、每行一个路径、不许 glob（`[id]` 等动态段除外）、目录以 `/` 结尾；切片 `completed` 时 delivery=delivered 并填 verification、`cancelled` 取消原因、前置 cancelled 时下游不许 completed、非 shared 文件范围重叠（及两个 in_progress 动态兜底）
- **规模低报**：`src/` 下累计 ≥4 个文件却没有 T2/T3 声明

被拦下就补内容，不要 `--no-verify` 绕过。

检查跑在三个时机：`git commit` 前查这次要提交的内容、`git merge` 时查合并结果、`git push` 前再跑一次工作区全量自查（不读增量缓存；`cherry-pick` / `rebase` / `am` 造出来的提交没有钩子入口，靠这一步补常规项）。提交钩子默认**增量**（`--staged --incremental`）：先物化并核对整个索引，再按本次改动只重跑受影响的检查，输出模式、基线树、改动数与跳过/重跑原因；`git merge` 走 `--staged` 全量，`git push` 走工作区全量，拿不准（路径含特殊字符、缓存损坏、切分支、改配置或闸门脚本等）自动退回全量。**`scale`（规模低报）与 `review_by_scope`（审查归属）只在 `--staged` 跑**，工作区全量 / `pre-push` 会跳过它们；`cherry-pick` / `rebase` / `--no-verify` 绕过 `pre-commit` 后这两项没有本地兜底，靠目标项目的 CI 或人工审查（已知局限）。

每次运行末尾会打印每项耗时 / 上限 / 占比（跳过项标 `skipped`）。单项和总预算上限在根目录 `gate.conf`（整数秒；`--staged` 从索引读、全量从工作区读；文件不存在用内置默认；未知键 / 重复键 / 非正整数退出码 2）。默认值只是保守下限：按耗时表手动校准，达到 80% 会有提示，但闸门**不会自动改写** `gate.conf`。超时立即终止该项进程组并停止后续检查，按拦截处理（退出码 3；违规与超时并存也取 3，分别列明）。增量缓存放 `<git-dir>/gate-cache/`，不进仓库、不提交，本地可伪造与 `--no-verify` 同级——`git push` 前工作区全量自查能兜住常规项，但兜不住只在 `--staged` 跑的 `scale` / `review_by_scope`（靠目标项目 CI / 人工审查，已知局限）。

## 几个不太直观、但关键的决定

| 决定 | 理由 |
|---|---|
| 规则做成可执行检查，不写成提示词 | 提示词靠自觉，钩子不会忘 |
| 计划和实现不在同一个上下文里 | 同一上下文里，实施者分不清「`plan.md` 写的」和「我记得当时为什么这么定」，计划就退化成事后合理化的文档 |
| 审查同样不给会话历史 | 写代码的人恰恰最看不见「谁还在按老接口用」 |
| 闸门只判**形式**，不判质量 | 「写了去向」机器能验，「写得对不对」不能。硬判质量，最后只会得到 `- [x] 已复盘` 这种勾选表演 |
| 流程加严按档位分层 | T0 零负担；新模板秒级字段从 T1 起生效（plan `rev`、journal `delivery` / `verification` 双轴与「计划收尾 rev」、下一步分级去向、切片文件范围与重叠）；T2 / T3 再加 `target_*` 目标与 `confidence`、验收-证据映射表、独立 review 裁决单（含范围对账）、并行切片 worktree；旧格式无新键豁免，存量任务不因同步变红 |
| 并行切片各有 worktree | T2 / T3 并行切片换独立工作树与分支（仓库外同级目录），协调者定合并顺序并负责清理；静态范围检查事前拦重叠，worktree 物理隔离兜底（不是沙箱：端口 / 数据库 / `.env` 不隔离） |
| journal 的每条提醒必须有去向 | `tasks/_archive/` 在全量自查里被跳过，走查也不读历史 journal；没有去向的经验等于没写。去向四选一，写法是条目里的一行 `去向: docs` / `去向: adr` / `去向: memory` / `去向: journal` |
| 生成出来的项目能跟上脚手架演进 | `scaffold-update.sh` 逐文件三方合并：项目现状 × 生成时的旧模板 × 当前模板。保留本地改动，冲突写标记并留 `.ours/.base/.theirs` 快照 |

## 更新已生成的项目

脚手架在演进，已生成的项目不用重新生成：在脚手架仓库根跑 `bash scripts/scaffold-update.sh /path/to/my-project`（预览）或加 `--write`（写盘，不提交）。它逐文件三方合并，只碰 `templates/` 里出现过的路径，`src/` 与 `tasks/` 不动；机制 / 内容两类文件的差别、基线选择和冲突裁决详见 [`UPDATE.md`](UPDATE.md)。命令摘要与 `gate.conf` 的处理见 [`README.md` 的「更新已生成的项目」](README.md#更新已生成的项目)。

## 边界

完整适配清单（含英文文档、独立子 agent 前提等）在前面 [`README.md` 的「适合谁，不适合谁」](README.md#适合谁不适合谁)；这里只讲取舍的理由：流程的骨架是闸门，验证没有客观信号时机器没有可判的东西，流程只剩记录；两个人工检查点是设计的一部分，所以它不适合完全无人值守；一次性小活的仪式成本会超过活本身。视觉类项目不是例外——截图像素基线也是客观信号。

也不必一次用全：只用 `tasks/` + 闸门也算用上了；角色分工和独立审查可以等任务真变大了加。

## 想试的话

按 [`README.md` 的「十分钟看到闸门拦一次」](README.md#十分钟看到闸门拦一次) 走一遍，感受 T1 不打断、T2 / T3 两次检查点在审什么；然后按 [`WORKFLOW.md`](WORKFLOW.md) 的 Phase 2 让 Agent 填技术栈和规范，找一个真需求走一遍 Phase 3。

## 进一步阅读

| 想知道什么 | 看哪里 |
|---|---|
| 完整工作流程（Phase 1–4，每步的具体操作） | [`WORKFLOW.md`](WORKFLOW.md) |
| 生成出来的目录树（唯一一份） | [`CONTRIBUTING.md` 的「生成出来的项目」](CONTRIBUTING.md#生成出来的项目) |
| 更新已生成的项目 | [`UPDATE.md`](UPDATE.md) |
| 档位怎么定、检查点在哪、独立审查谁做 | `docs/agents/任务分级.md`（生成后） |
| 闸门检查器覆盖了什么 | `scripts/check-gates.sh` 文件头（生成后） |
| 任务目录的用法与归档 | `tasks/README.md`（生成后） |
| 怎么改这个脚手架本身 | [`CONTRIBUTING.md`](CONTRIBUTING.md) / [`AGENTS.md`](AGENTS.md) |
