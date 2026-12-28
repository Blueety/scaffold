<div align="center">

# Vibecoding 工作流脚手架

`scaffold` —— 一条命令生成项目骨架：**不信任 AI 自报完成，把验收变成可检查的证据。** 钩子直接拒提交，不是再提醒一遍。

[English](README.en.md) | 简体中文

[![CI](https://github.com/Blueety/scaffold/actions/workflows/check.yml/badge.svg)](https://github.com/Blueety/scaffold/actions/workflows/check.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS-lightgrey)
![Shell](https://img.shields.io/badge/shell-bash%203.2%2B-informational)
![Runtime deps](https://img.shields.io/badge/runtime%20deps-none-success)

![闸门演示：接口测试全绿但用户路径走查未通过，journal 却标 DONE，提交被拒；改为 BLOCKED 后通过](assets/demo.svg)

<sub>真实终端输出：任务 journal 里 `npm test` 记着 12 passed、`walkthrough: failed`，结束状态却写 `DONE`；`pre-commit` 拒绝这次提交。改成 `BLOCKED`（`failed` 只许 `BLOCKED` / `NEEDS_CONTEXT`）后才通过。</sub>

</div>

和 AI 一起写代码，最危险的不是它不会写，而是它看起来写对了。

`scaffold` 的核心只有一句：**不信任 AI 自报完成，把验收变成可检查的证据。** 三道防线：

1. **计划与实施换人。** 写计划的人和实施的人不共享上下文；执行者只拿到 `plan.md`（有则 `prd.md`）和规范文件，不继承规划时的对话。
2. **验证必须有证据。** 任务日志要贴实际命令与输出；真实用户路径走查按档位由实现者、审查者或独立验证者执行，**测试全绿不能抵消走不通**。
3. **规矩做成机器闸门。** 能机器判定的规则写成 git 钩子：`pre-commit` 直接拒绝提交，报出文件和字段，不是再提醒一遍。

普通 prompt 模板和规范文档靠模型自觉；这里的规矩尽量是能跑的检查。生成出来的是 markdown 和纯 POSIX sh：项目规范、三个角色提示词与任务分级、十个流程 skill（含 `security-review`）、六份任务模板（含事故复盘 `postmortem`）、项目画像与发布手册、闸门检查器（`check-gates.sh` + `.awk`）、三个 git 钩子和一个示例 CI 工作流。没有语言、框架和依赖，技术栈你自己装，骨架只约定「AI 按什么流程干活」。

**流程按三层启停，不是一张全员清单**：核心层（证据先于断言、闸门绿才提交、不丢代码和数据）永远查；画像层按 `docs/project-profile.md` 四个键（线上服务 / 存量数据 / 登录权限 / 对外发布）启停条件段，默认全 no 最轻；触发层按本次改动启停（动表结构 → 数据迁移；动登录 / 权限 / 支付 → 安全审查；要发版 → 发布记录；新增依赖 → 依赖登记）。敏感路径（auth / 支付 / CI 配置 / 闸门 / 画像文件）改动自动强制 T2 以上 + 独立审查；画像漂移只警告不拦截，误报写带到期复查日期的豁免。无界面项目走 API 调用方路径；每次事故必须产出一条新闸门或新测试套件。

**这段设计从哪来**：早期版本只要求接口测试全绿。结果一个项目接口测试全过，真实用户一用全是 bug——问题不在断言，而在没人从用户入口走过一遍。于是补上了「用户路径走查」这一层：T1 实现者自走、T2 审查者走、T3 独立验证者走；走不通就打回，测试全绿也不能标 `DONE`。顶上那张图就是这一层在提交时拦人。

它假设你能派独立子 agent（Claude Code、Codex CLI，或任何能开子会话的编排器）：写计划的人和实施的人不共享上下文，这是整套设计的支点。没有这个原语的编辑器也能用其余部分，但那一条只能靠人自觉。

你要做的只有三件事：生成项目、把第一句话交给 Agent、在人工检查点出现时看两眼——**T0 / T1 不打断；T2 / T3 两次：批准 `plan.md`、读 `review.md` 裁决单**。其余由 Agent 按项目里的 `AGENTS.md` 执行。

![四段流程：Phase 1 网页对话 → Phase 2 终端搭建 → Phase 3 任务执行 → Phase 4 重复；check-gates.sh 在提交、合并、推送时自动运行](assets/flow.svg)

## 目录

- [为什么是它](#为什么是它)
- [适合谁，不适合谁](#适合谁不适合谁)
- [闸门到底拦什么](#闸门到底拦什么)
- [十分钟看到闸门拦一次](#十分钟看到闸门拦一次)
- [对 Agent 说什么](#对-agent-说什么)
- [三件容易踩的事](#三件容易踩的事)
- [更新已生成的项目](#更新已生成的项目)
- [参与贡献](#参与贡献)
- [其余文档](#其余文档)

## 为什么是它

- **小改不被仪式拖累。** 改一两个文件、行为不变是 T0：免检，直接做。T1 落一份 `plan.md` 后直接派执行者，也不等人批准。
- **大改不能自己说过了。** T2 / T3 必须独立审查；用户路径走查按档位换人做。走不通就重走，修完前不许 `DONE`。
- **每一步有产物。** 需求在 `prd.md`，计划在 `plan.md`，验证输出与走查在 `journal.md`，审查裁决在 `review.md`。换一个会话、换一个人都能接上。
- **经验不留聊天记录。** 坑进 `docs/pitfalls.md`，决策进 `docs/adr/`，术语进 `CONTEXT.md`；journal 的每条提醒必须标去向。

和普通 prompt 模板 / 规范文档的区别只有一句：**它们把规矩写下来，靠模型自觉；这里把能判定的规矩变成命令，钩子直接拒提交。** 机器只判形式，判不了质量——这条边界在下面的表里写清楚。

## 适合谁，不适合谁

**适合**：用 AI 写真实项目的个人或小团队，能派独立子 agent；希望小改不被流程拖累，大改有人和机器把关。

**不适合，或者先别用**：

- **要英文文档**：`README.en.md` 是唯一英文入口；生成出来的项目文档、任务模板、skill、角色提示词、闸门报错目前都是中文，完整英文版在路线图上。团队读不了中文，先按翻译项目算。
- **一次性脚本、几十行的实验**：整套流程比活本身大。
- **验证只能靠人眼、又建不出客观信号的项目**：流程的骨架是闸门，没有能变红的命令就没有闸门。视觉类项目可以进——截图像素基线也是客观信号。
- **想完全无人值守跑**：T2 / T3 的两个检查点是人工闸门，设计上不接受预先授权。
- **没有独立子 agent 原语**：任务目录和闸门照用，但「计划与实施换人」只能靠人自觉。

也不必一次用全：只用 `tasks/` + 闸门也算用上了。为什么这样取舍，见 [`INTRO.md`](INTRO.md)。

## 闸门到底拦什么

不是清单，是拒绝。下表是机器实际能拦的部分（完整判据见生成项目的 `scripts/check-gates.sh` 文件头）：

| 拦什么 | 为什么 | 谁来判 |
|---|---|---|
| `plan.md` 的 `tier` / `type`、目标 / 相关文件 / 验证命令、步骤表、确认清单、预估 diff 范围 | 计划是执行者唯一输入；缺字段，计划就约束不住实施 | `check-gates.sh` 自动 |
| `journal.md` 的验证结果必须有真实内容，不许写「应该可以」 | 不接受自报完成，必须有可复核的证据 | 自动 |
| `journal.md` 的用户路径走查形式：新格式必须填 `walkthrough:` 与第 12 节；`walkthrough: failed` 时结论须为「未通过」，结束状态不许 `DONE` / `DONE_WITH_CONCERNS` | 走不通就是没交付；测试全绿不能抵消 | 自动（只判形式；走查本身由人 / 独立验证者执行） |
| `journal.md` 每条「下次注意什么」必须有去向（`docs` / `adr` / `memory` / `journal`） | 任务归档后没人再读，没去向的经验等于没写 | 自动 |
| `docs/architecture.md` 的模块表与实际 `src/` 模块双向比对 | 活文档漂移会让下一个人按过期地图改代码 | 自动 |
| `[DEBUG-` 残留；`shortcut:` 标记缺天花板或升级触发 | 调试垃圾和没有还款计划的简化会留成债 | 自动 |
| 文档内相对路径指向不存在的文件；`docs/adr/` 的 `Superseded-By` / `Supersedes` 不互指 | 断链和只改一边的决策记录会误导后来者 | 自动 |
| `T2` / `T3` 任务必须存在并填全 `review.md`；任务累计改 ≥4 个 `src/` 文件却没声明 `T2` / `T3`，按规模低报拦下 | 独立审查不能省；规模低报是绕过检查点的后门 | 自动 |
| 条件层：`docs/project-profile.md` 四键校验、T2 / T3 plan 的发布影响 / 数据影响 / 非功能预算 / 并行评估、journal 的发布记录 / 依赖登记 / 安全审查 / CI 兜底；敏感路径强制 T2 / T3 + 独立审查；画像漂移只警告 | 全员清单会拖累小改；条件层按画像与触发决定必填，不适用也要写理由；语义权限 / 豁免理由 / 发布观察靠人 | `check-gates.sh` 自动（形式与路径）；审查者判质量 |
| 验证命令是否真跑过、走查质量、计划与实施是否换人、审查者是否独立、档位信号里机器看不见的部分 | 判断类和证据类内容机器判不了 | 人 / 独立审查者 / 独立验证者 |
| 不可逆外部动作（部署、花钱、删改数据、权限密钥、隐私外传、有副作用的第三方请求、申请新服务） | 后果在系统之外，机器不该也不能替你拍板 | 你本人，每次确认 |

机器只判形式，不判质量；`--no-verify`、`cherry-pick` / `rebase` 绕过等已知局限，以及增量缓存、超时预算、`gate.conf` 等实现细节，见 [`INTRO.md` 的「四道闸门」](INTRO.md#四道闸门) 与 [`WORKFLOW.md` 的「闸门检查器」](WORKFLOW.md#闸门检查器)。

## 十分钟看到闸门拦一次

最短的路径：生成项目，让 Agent 写计划，然后亲眼看钩子拒一次。

需要 `git`；Windows 上有 PowerShell 5.1+，Linux / macOS / WSL 上有 `bash`（3.2 即可）、`awk`、`sed`。生成出来的项目不需要 Node、Python 或任何运行时。

```bash
git clone https://github.com/Blueety/scaffold.git
cd scaffold
bash init.sh my-project-name
```

Windows 用 `.\init.ps1 my-project-name`。默认执行策略（`Restricted`）下这条会报「禁止运行脚本」，换这行：

```powershell
powershell -ExecutionPolicy Bypass -File .\init.ps1 my-project-name
```

脚本在当前目录建 `my-project-name/`，同时 `git init`、写 `core.quotepath=false`、把 `.githooks/` 挂成钩子目录。没有 `install` 步骤，这不是 npm 包。项目名允许字母、数字、`.`、`_`、`-` 和非 ASCII 字符（中文等，须是合法 UTF-8）；不能是 `.` / `..` / `.git`（不分大小写），不能以 `-` 开头或以 `.` 结尾，不能是 Windows 保留设备名（`CON` / `PRN` / `AUX` / `NUL` / `COM1`–`COM9` / `LPT1`–`LPT9`），也不能含空格、引号、路径分隔符、控制字符或 shell 元字符。

1. `cd my-project-name`。骨架不替你提交，第一个提交是你的。
2. 打开生成项目里的 `AGENTS.md`。整套流程就在那里，Agent 每轮读的就是它。
3. 让它改**一个**文件，看它声明档位 T0 后直接动手：没有计划，不打断。
4. 让它碰 2–3 个文件：必须先落 `tasks/<日期>-<简述>/plan.md`，里面带验证命令。
5. 打开 `tasks/` 下刚生成的那份 `plan.md`，删掉「目标」那行再 `git commit`——钩子会拒掉。这就是它。

## 对 Agent 说什么

进到新项目里，把流程要求和需求一起交给它：

```
读 AGENTS.md，按 tasks/README.md 建任务目录，先写 prd.md 和 plan.md，别直接改代码。
需求：<一句话>
```

T0（改一两个文件、行为不变）可以直接做；T1 落 `plan.md` 后直接派执行者，不打断；T2 / T3 停下来等你批准 `plan.md`，完成后你读 `review.md` 裁决单。其余时候你只需要在事后抽查两处：计划里的验证命令是不是真能跑，以及 `journal.md` 的验证结果是真实输出还是「应该可以」。

## 三件容易踩的事

**代码不在 `src/`。** 闸门默认只数 `src/` 下的模块和文件。技术栈把代码放在 `app/`、`web/`、`cmd/` 的话，用 `MODULE_ROOT=app` 跑闸门，或改 `scripts/check-gates.sh` 里那行默认值。不改的话模块表比对和规模底线会空转，闸门只打一条 `[!]` 提示，不拦。

**换了机器钩子失效。** `core.hooksPath` 写在 `.git/config` 里，不随 clone 走。clone 到别的机器后跑一次 `git config core.hooksPath .githooks`，否则钩子根本不执行。

**闸门说「写法不对」。** 机器只认文件第一行的 `<!-- gate -->` 头块，以及 `- **标签**:` 这种半角写法；全角冒号会被判成「没填」。模板是对的，照抄即可——真写歪了，报错会给出该写的样子。

## 更新已生成的项目

脚手架改了之后不用重新生成：

```bash
bash scripts/scaffold-update.sh ../my-project-name           # 预览，不写盘
bash scripts/scaffold-update.sh ../my-project-name --write   # 写盘（不提交）
```

只碰 `templates/` 里出现过的路径，`src/` 和 `tasks/` 一概不动。`gate.conf`、`docs/project-profile.md`、`docs/release.md` 属于 `content`：项目已有自己的内容不会被覆盖，没有时同步补上模板默认（画像四项默认全 no）。同步触及敏感路径（闸门 / 画像 / CI）时按敏感路径规则需要 T2 独立审查。裁决、冲突现场、全部开关在 [`UPDATE.md`](UPDATE.md)。

## 参与贡献

- 发现 bug、文档与实现不一致、或对某条取舍有不同意见：直接开 [issue](https://github.com/Blueety/scaffold/issues)。
- 想改这个脚手架本身（包括只改文档）：先读 [`CONTRIBUTING.md`](CONTRIBUTING.md)——改完跑什么、硬约束、CI 三组 job 都在那里；仓库硬规则在 [`AGENTS.md`](AGENTS.md)。
- 欢迎 Pull Request；改之前先对齐 issue，避免在机制设计上白做。

## 其余文档

| 想知道什么 | 看哪里 |
|---|---|
| 第一次接触：为什么这么设计、关键取舍、边界 | [`INTRO.md`](INTRO.md) |
| 一个任务从需求到提交的逐步操作（Phase 1–4） | [`WORKFLOW.md`](WORKFLOW.md) |
| 生成出来的目录结构（唯一一份，`check-tree.ps1` 守着它） | [`CONTRIBUTING.md` 的「生成出来的项目」](CONTRIBUTING.md#生成出来的项目) |
| 更新已生成的项目：基线、冲突、裁决 | [`UPDATE.md`](UPDATE.md) |
| 改这个脚手架本身：跑什么、约束、CI | [`CONTRIBUTING.md`](CONTRIBUTING.md) / [`AGENTS.md`](AGENTS.md) |
| 在网页 AI（GPT / Claude / Gemini）里把讨论整理成任务，再交接给本地 agent | [`web-chat-templates/`](web-chat-templates/README.md) |

## 社区友链

- [LINUX DO (https://linux.do/)](https://linux.do/)

## 许可

MIT，见 [`LICENSE`](LICENSE)。生成出来的项目属于你，没有署名要求。
