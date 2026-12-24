# 个人项目工作流程

从想法到可运行代码的完整步骤。

流程骨架是四段：**Phase 1 网页对话澄清 → Phase 2 终端搭建 → Phase 3 单任务执行 → Phase 4 循环**。每次只改一件事，每件事都有产物，产物落在仓库里而不是聊天记录里。

四段的全景图在 [`INTRO.md` 的「全景：四段流程」](INTRO.md#全景四段流程)，下面按段展开。

## 这套流程不适用于

三条判据，任一条成立就别套：

- **需求每小时都在变**——`prd.md` 和 Spec 轴审查都建立在「有一份能当基准的需求」上，基准立不住，两者都是空转
- **验证没有客观信号，而且建不出来**——闸门 A 拿不出能变红的命令，闸门 B 无关，只剩记录部分在跑
- **直接操作生产数据**——「先跑再改」和「回滚」都假设你能安全重来

第二条最容易被误判：**「看着像只能靠人眼」不等于「真的没有客观信号」**。视觉类改动大多能落成确定性断言——截图基线（pixel diff）、对比度（WCAG 公式，纯计算）、溢出（`scrollWidth > clientWidth`）、触控目标尺寸、axe-core、token 硬编码扫描。**这些建起来就能进流程，是待办，不是判据。**

真正进不来的只有三类：**游戏手感**（需要人玩；帧率、输入延迟能测，「对不对」不能）、**文案质量**（占位符 / 截断 / 术语不一致能测，「动不动人」不能）、**数据探索**（它根本不是验证，是决定看什么）。

不是「不能做」，是**做了也是形式**。这类活儿直接干，干完看结果。

---

## Phase 1: 想法澄清（网页对话）

> 工具: 浏览器里的 GPT / Claude / Gemini

### Step 1.1: 自由讨论

打开网页对话，聊你的想法。不需要管格式。

`web-chat-templates/` 里的模板按这个顺序用（不必严格照做，关键是聊清楚）：

| 顺序 | 模板 | 什么时候用 |
|---|---|---|
| 1 | `project-kickoff.md` | 第一次聊新项目：理清想法、需求、验收标准、边界、术语 |
| 2 | `tech-stack-decision.md` | 定技术栈。也可以直接在聊天里问，不必走模板 |
| 3 | `frontend-design.md` | 定界面。**必须在技术栈之后**；有界面的项目才做，纯后端 / CLI 跳过 |
| 按需 | `approach-comparison.md` | 某处有几个方案拿不准，随时插进来比一比 |

```
我想做一个 XXX，大概的需求是...
```

#### 讨论中要定的两件事

**技术栈**——问 AI：

```
根据这个项目的需求，推荐技术栈。
给出：语言、框架、包管理器、测试工具。
说明为什么选这些，有没有替代方案。
```

把决定抄成 `web-chat-templates/tech-stack-decision.md` 的「记下来」那个块——**那是唯一一份**（这里只留指针，不复写，免得两边漂）。两个去处：整块写进项目 `README.md` 的「技术栈」段；其中「难换的」六项按 ADR 三条准入进 `docs/adr/`。

不要等到 Phase 2 再想技术栈——那时候你已经在终端里了，来回切换成本更高。带锁定成本的选择（数据库、认证服务商、部署目标）会被 Phase 2 的 Agent 写进 `docs/adr/`。

**前端设计**——有界面的项目才做，纯后端 / CLI 跳过。参考 `web-chat-templates/frontend-design.md`，把界面决策钉死：界面清单和线框图、视觉方向（hex / 字号 / 间距 / 参考物）、组件库、交互与状态、数据层、响应式、视觉验收标准。

关键：**不要让 AI 只给形容词**。「现代、简洁、大气」这类词没有信息量，本地 Agent 拿到会自己发挥，结果是它最熟悉的默认长相（居中 hero、紫色渐变、圆角卡片网格）。要么给具体值，要么明确排除。

前端讨论的结论按 `web-chat-templates/frontend-design.md` 收尾那段压缩，和 Step 1.2 的 Task Brief 一起进 Step 1.3 的 Task Handoff。

#### 讨论中注意收集四类东西

它们之后会进项目仓库长期维护，而不是跟着聊天记录丢掉：

1. **术语** — 你反复用到的关键词，以及容易混淆的近义词
2. **被排除的方案** — 考虑过但没选的，以及为什么
3. **刻意偏离常规的地方** — 你要求反着来做的，以及理由（否则以后会被「修好」）
4. **代码里看不见的约束** — 合规、对方接口限制、环境限制，附出处

**完成这一步后**：需求你能用自己的话讲清楚；上面四类里凡是出现过的，都已经记下来（不是只留在聊天记录里）；技术栈决定块有结论（`web-chat-templates/tech-stack-decision.md` 的「记下来」）；有界面的项目界面决策已钉死（且没有出现「现代、简洁、大气」这类形容词）。

### Step 1.2: 生成 Task Brief

讨论清楚后，用 `web-chat-templates/task-brief.md` 的模板；提示词在 `web-chat-templates/README.md` 的「在网页对话中使用的提示词」一节。只此一处，别复制到别处。

**完成这一步后**：拿到一份含 Goal / User Stories / 验收标准 / Out of Scope / 术语与决策 的 Task Brief。没有「验收标准」那一段就是没做完——它会一路缺到 `prd.md`。

### Step 1.3: 压缩成 Task Handoff

拿到 Task Brief 后，参考 `web-chat-templates/task-handoff.md` 模板，压缩成 Task Handoff 交接卡。

**压缩规则：删讨论过程，留术语和决策。**

重点保留 Goal、验收标准、Constraints。讨论过程的寒暄、试错、来回确认删掉——本地 Agent 不需要你的聊天记录。

但下面四类内容**原样带过来**，不要当成「冗余」删掉：

- 术语
- 已排除的方案
- 刻意反常规的地方
- 看不见的约束

四类内容的归宿（**不是全都进 ADR**——ADR 有准入条件，不满足的会被挡掉）：

| 内容 | 归宿 |
|---|---|
| 术语 | `CONTEXT.md`（无条件） |
| 代码里看不见的约束 | `docs/architecture.md` 的 `## 约束`（无条件） |
| 已排除的方案 / 刻意反常规的地方 | `docs/adr/`——**满足三条准入才写**（难以撤销 + 没背景会困惑 + 真实取舍）。不满足的留在该任务的 `prd.md`（快照，跟着任务目录走），不进知识库 |

删了就永久丢了——尤其前两类，它们没有任何其他地方承载。

**完成这一步后**：交接卡里讨论过程已删，但那四类内容一条没少。

### Step 1.4: 保存 Task Handoff

把 Task Handoff 保存到一个临时位置，Phase 3 会用到。

可以保存为：
- 浏览器剪贴板（直接复制）
- 或者一个临时文件，比如 `%TEMP%\task-handoff.md` / `/tmp/task-handoff.md`

不要关掉网页对话前没保存，丢了就得重新整理。

**完成这一步后**：文件已经在磁盘上或剪贴板里，关掉网页对话也拿得到。

---

## Phase 2: 项目搭建（终端 + 本地 Agent）

> 工具: PowerShell / Bash + Claude Code / Codex / OpenCode

### Step 2.1: 创建项目脚手架

```bash
# 进入你的工作目录
cd <你的项目工作目录>

# 跑初始化脚本（在本仓库目录下）
bash init.sh my-project-name          # Linux / macOS / WSL
.\init.ps1 my-project-name            # Windows PowerShell

# 进入项目
cd my-project-name
```

此时项目只有空壳目录和模板文件，还没有源代码。

生成的骨架见 [`CONTRIBUTING.md` 的「生成出来的项目」](CONTRIBUTING.md#生成出来的项目)——那里是**唯一**一份目录树，由 `scripts/check-tree.ps1` 校验它与 `templates/` 的实际内容一致。

**完成这一步后**：`my-app/` 已生成，目录树与 [`CONTRIBUTING.md` 的「生成出来的项目」](CONTRIBUTING.md#生成出来的项目)一致；`.git` 已建好（**初始提交在 Step 2.4**，init 脚本只 `git init`，不提交）。

### Step 2.2: 初始化技术栈

根据你要做的项目，初始化实际的技术栈。这时候项目里才会出现 package.json、配置文件等。

常见示例（在项目目录内执行）：

```bash
# Next.js 项目（在当前目录初始化）
npx create-next-app@latest . --typescript --tailwind --app

# React + Vite 项目
npm create vite@latest . -- --template react-ts

# Node.js 后端
npm init -y
npm install express typescript @types/express

# Python 项目
uv init
uv add fastapi uvicorn
```

注意：有些框架的初始化命令会询问覆盖已有文件，选"否"保留脚手架文件。

初始化完后，项目里就有了 package.json（或 pyproject.toml）、配置文件、依赖目录。

### Step 2.3: 让 Agent 填写规范文件

空项目 Agent 没东西可读。技术栈初始化完、配置文件就位后，再让 Agent 帮你填。

对本地 Agent 说：

```
这个项目刚初始化完，技术栈是 [你说的具体技术栈]。

请帮我完成六件事：

1. 先阅读项目里的配置文件（package.json、tsconfig.json 等），
   了解实际用了什么工具和命令。

2. 填写 AGENTS.md 里的 Commands 部分（写实际命令，不要猜）。

3. 填写 docs/commands.md（列出所有验证命令和何时跑什么）。

4. 按 docs/agents/架构师.md 的「项目尺度架构设计」填 docs/architecture.md
   —— 模块划分 / 接口契约 / 数据模型 / 数据流。
   模块按 Task Handoff 里「这一版要做的功能」切，不要按现有目录反推。
   但这时还没有代码，模块表只能写宽路径（`src`）——`check-gates.sh` 会拒绝
   声明了却不存在的路径。等 Phase 3 写出子目录，再把表拆成具体子模块。
   数据模型用 Task Handoff 的「数据」那节，不要自己重新设计一遍。

5. 把下面这份 Task Handoff 里的术语与决策，落成长期文档：
   - 术语 → CONTEXT.md
   - 代码里看不见的约束 → docs/architecture.md 的「约束」段
   - 符合「难以撤销 + 没有背景会让人困惑 + 是真实取舍的结果」三条的决策 → docs/adr/0001-*.md
   - 只影响实现的细节不用写 ADR

   如果哪一条信息不足以判断，列出来问我，不要替我猜。

6. 在 AGENTS.md 里补「编码规范」段：有现成的 lint / formatter 配置就照着写，
   没有就按项目实际写法归纳几条（命名、目录组织、错误处理）。
   pre-review 的 Standards 轴只能引用写在这里的东西——留空它永远报不出硬违规。

[粘贴 Step 1.3 的 Task Handoff]
```

Agent 会读你的配置文件，写出**实际命令**，不是猜的。

**完成这一步后**：`AGENTS.md` 的 Commands 与编码规范、`docs/commands.md`、`docs/architecture.md` 都有实质内容；Task Handoff 的术语进了 `CONTEXT.md`，够格的决策进了 `docs/adr/`。任何一处还是模板原文，就是没做完。

另外，`skills/` 目录里有流程模板（目录即清单，这里不重复计数）：

| skill | 什么时候用 |
|---|---|
| `bug-fix` | 修 bug。核心是闸门 A：进入根因假设前必须先有一条能对**这个** bug 变红的命令 |
| `pre-review` | 提交前审查。Standards / Spec 双轴，分开报告不合并。**T2 / T3 由独立子 agent 执行**，产出 `review.md` |
| `receiving-review` | 处理审查意见。每条发现落到「改 / 不改+理由 / 不接受+反证」，没有第四种 |
| `repo-audit` | **全仓代码质量审计**：看整个仓库的 bug、安全、预期负载、缺测试、可删减，出只读报告。触发同 `self-audit`；与它同一窗口时分两轮跑 |
| `self-audit` | **一致性走查**：逐条实跑活文档里写的东西，看和仓库现实还对得上吗。触发：T3 任务结束 / 每 10 个任务 / 你说「查一下」 |
| `user-walkthrough` | **真实用户路径走查**：从真实入口走主路径，不是接口测试全绿。T0 豁免 / T1 实现者自走 / T2 审查者走（起不了界面按降级路径核对执行者证据）/ T3 或面向用户交付派独立验证者 |
| `tdd` | 写测试。写之前先把 seam 写进 `plan.md`（T2/T3 随 plan 批准） |
| `refactor` | 重构（行为不变只改结构）。核心是先造行为安全网；行为一变就不是重构，转 bug-fix |
| `research` | 外部一手事实挡路（第三方 API / 规范原文 / 版本声明）。派后台子 agent，产出带引用的 md；结论进 `CONTEXT.md` / ADR，文件本身过期即删 |

```
请参考 skills/bug-fix/SKILL.md 的流程来修这个 bug。
```

`docs/agents/` 里是角色提示词和流程细则（`架构师.md` / `执行者.md` / `验证者.md` 是角色；`任务分级.md` 是判档规则），不用再手动粘贴：

```
请阅读 docs/agents/执行者.md，按它的要求工作。
```

角色和 skill 不是一回事：角色是「谁在干活」（`docs/agents/`），流程是「怎么干」（`skills/`）。所以 `pre-review` 只有 `skills/pre-review/SKILL.md`，没有对应的角色文件——它是一次审查动作，不是一个人设。

### Step 2.4: 初始提交

init 脚本已创建 git 仓库，直接提交即可：

```bash
git add .
git commit -m "init: 项目脚手架 + 技术栈初始化"
```

到这里项目搭建完成。现在你有了：技术栈、项目规范（AGENTS.md）、领域词表（CONTEXT.md）、决策记录目录（docs/adr/）、文档目录（docs/）、任务目录（tasks/）、流程 skill（skills/）。

接下来进入 Phase 3，建议从小任务开始：修一个 bug、加一个小功能、补一个测试。

---

## Phase 3: 第一个任务（本地 Agent）

> 工具: Claude Code / Codex / OpenCode

### Step 3.1: 建任务目录

```bash
# 格式: tasks/<日期>-<简述>
mkdir tasks\2026-08-04-add-login
```

小改不用建目录，判定标准见 `docs/agents/任务分级.md`。T0 级别（单文件、无行为变化、受影响调用方 0–1）直接改直接跑测试。

建目录时顺手清掉上一轮的一次性产物。任务"结束"不是可靠事件（会话断、换方向、任务被重开），所以清理挂在"新建任务目录"这个必然发生的动作上：

```bash
# 项目外，只装一次性产物。证据不在这里——它随任务目录提交。
P="<项目名>"   # 真名写死，别用变量拼接；为空时下面一行不能跑
[ -n "$P" ] && rm -rf -- "${TMPDIR:-/tmp}/$P"
```

删完再建本任务的临时目录：`${TMPDIR:-/tmp}/<项目名>/<任务目录名>/work`。证据目录不是临时目录：`tasks/<日期>-<简述>/evidence/`（随任务提交，见 `AGENTS.md`）。项目在 `AGENTS.md` 的「## 项目约定」里覆盖了临时产物位置时，按覆盖后的位置建。

### Step 3.2: 写 prd.md

把 Task Handoff 复制到 `tasks/<日期>-<简述>/prd.md`。
按 prd.md 模板逐项填写：Goal、这一版要验证什么、Requirements、User Stories、验收标准、Out of Scope、Not yet specified、Constraints、Context Pointers、Testing Decisions、Risks、术语与决策、Verification Plan。

交接卡里标「→ 长期文档」的节（现状、数据）**不要在 prd.md 里再抄一遍**——Phase 2 已经把它们的对应部分落成 `CONTEXT.md` / `docs/adr/` / `docs/architecture.md`。只有「已排除的方案 / 刻意反常规」里不够 ADR 三条准入的那部分留在 prd.md 的 `## 术语与决策`。

`Not yet specified` 是**雾区**：确定在后面、但现在还没法精确表述的东西写在这里，**不要**硬拆成假切片。判据是「能不能现在就把问题写清楚」——能就开切片或决策条目，不能就留在这。每解掉一个决策，回来看一次这节。详见 `tasks/README.md`。

`## 验收标准` 至少一条是「真实用户从入口走通主路径」的可观察验收；确实走不了时写明不适用理由或 CLI / API 等价替代；`## Verification Plan` 里保留走查那一项。

`prd.md` 顶部 gate 头块里的 `tier:` **留空**——网页对话的 AI 没见过代码，判不了。由本地 Agent 在 3.3 只读分析后填（写法见 `tasks/README.md` 的「机器字段：gate 头块」）。

```bash
# 例如
copy task-handoff.md tasks\2026-08-04-add-login\prd.md
```

### Step 3.3: 给 Agent 第一条消息

不要让 Agent 直接实现。先让它读代码：

```
下面是一份从网页对话整理出的 Task Handoff。
请先不要修改文件。

你的第一步：
1. 阅读相关代码和项目规范。
2. 先读 CONTEXT.md，之后描述和命名统一用里面的词；术语冲突当场指出。
3. 特别注意 prd.md 中的 Context Pointers 部分，优先阅读这些文件。
4. 找出现有相似实现。
5. 按 docs/agents/任务分级.md 声明档位，只落一行。
6. 如果这次改动引入了项目尺度的决定（升级规则 4），先说一声，再按
   docs/agents/架构师.md 的「项目尺度架构设计」给出 docs/architecture.md
   四节的内容 —— 然后才出任务计划。
7. 总结你理解的任务、要改的文件、风险和验证命令。
8. 若某条关键信息只能从外部一手来源拿到，先按 skills/research/SKILL.md 落一份 research 文件，不要在主线程里读。
9. 等我确认后再实施。

[粘贴 prd.md 内容]
```

Agent 应该给出这样一行：

```
档位: T1 — 2 文件 / 0 调用方 / 行为有变 / 无覆盖测试 / 预估 40 行
```

档位是**建议值**，你可以一句话覆盖（`T3，我不确定根因`）。

#### 如果引入了项目尺度的决定：先做架构设计

`任务分级.md` 升级规则 4 触发时（新增模块 / 改依赖方向 / 改数据归属 / 定新接口形状 / 改客户端服务端分界），**不要直接出任务计划**：

```
这次引入了项目尺度的决定。先按 docs/agents/架构师.md 的「项目尺度架构设计」做一轮：
逐条问那五个问题，给出 docs/architecture.md 的
模块划分 / 接口契约 / 数据模型 / 数据流 四节内容，以及符合三条准入的 ADR。
落盘和这次任务一起做。
```

两条边界：

- **只设计到边界为止** —— 模块内部怎么实现、具体算法、字段用什么类型，留给任务计划
- **只设计这一版要做的** —— 以后可能做的归 `prd.md` 的 `## Not yet specified（雾区）`

为什么单列一步：不做的话，这些决定会散进各个任务的 `plan.md`，**每个任务重新决定一遍边界**，而 `plan.md` 是任务结束后就冻结的快照。

#### 如果是修 bug：闸门 A

类型轴 = bug 时，在进入根因假设之前，Agent 必须先建出一条**能对这个 bug 变红**的命令，并实跑一次给你看输出。

```
先别猜根因。按 skills/bug-fix/SKILL.md 的 Phase 1 做：
构造一条能对这个 bug 变红的命令（测试 / curl / 无头浏览器 / 一次性 harness 都行），
实际跑一次，把调用和输出（脱敏后）贴给我。
拿不出这条命令就先停下，告诉我你试了哪些构造方式、缺什么。
```

拿不出这条命令就退回这一步。规模小也一样——改一个字符修一个偶发竞态，照样需要它。

### Step 3.4: 审阅计划

Agent 应该输出一个计划。检查：

- [ ] 档位声明与实际文件范围一致
- [ ] 文件范围合理
- [ ] 没有不必要的依赖
- [ ] 包含了测试，且 `## 测试 Seam` 一节填了（要测的 seam、公开接口是什么、为什么选它）
- [ ] 列出了验证命令
- [ ] `## 用户路径走查` 一节填了：执行者（T1 自走 / T2 审查者 / T3 独立验证者）、用户入口、主要路径与预期、不适用理由或等价替代；面向用户的 T2 / T3 切片任务指定最早端到端检查点切片与早期冒烟
- [ ] 修 bug 时：`## 修 bug 时必填` 一节填了（回路命令、已实跑输出、3–5 个带预测的假设）
- [ ] 引入项目尺度决定时（升级规则 4）：`docs/architecture.md` 的对应节已更新，需要的话写了 ADR
- [ ] 新模板 plan：头块 `rev` 已填（初始 1）；`rev > 1` 时「修订记录」非空（T1 起）
- [ ] T2 / T3：头块填了 `target_delivery` / `target_verification`、`confidence`（按最弱一步定级；speculative / plausible 写「最弱假设」；validated / verified 写「置信度证据」引用行）
- [ ] T2 / T3：`## 验收-证据映射表` 已填（验收条目 | 证据方式 | 类型：命令 / 走查 / 人工确认 / 无；「无」带理由）
- [ ] 切片任务：文件范围每行一个路径、不许 glob、目录以 `/` 结尾；允许重叠的标了 `shared:`；并行切片的 `worktree` / `分支` 字段已由协调者填

没问题就说"存盘吧"——批准的是**计划**，不是"开工"。有问题就纠正。

**T2 / T3 时，这一次批准就是本次任务唯一的计划确认。** 档位、架构设计、闸门 A、seam 四处都在这份计划里一起看——批准之后你不会再被逐项打断，直到 Step 3.8 的裁决单（见 `docs/agents/任务分级.md` 的「人检查点与独立审查」）。

### Step 3.5: 保存计划

让 Agent 把计划写入文件：

```
请把你刚才的计划保存到 tasks/<日期>-<简述>/plan.md。
```

**只有 T0 跳过这一步**（它不建任务目录）；T1 / T2 / T3 都落盘——执行者子 agent 只认 `plan.md`，对话里的计划传不过去；T2 / T3 还多一条：`review.md` 的审查基准就是它。

下次会话接手时，Agent 先读 plan.md 就知道做到哪了。

### Step 3.5b: 交接 —— 架构师派执行者子 agent

**写计划的人不实施。** 架构师把计划交给一个**执行者子 agent**，自己不动手——也不用你手动开第二个会话。T1 / T2 / T3 都派（T1 不等批准，声明完直接派）；T0 免检，没有计划可派。

理由和 Step 3.8 的独立审查是同一个：同一个上下文里，实施者分不清「`plan.md` 写的」和「我记得写计划时的意图」，`plan.md` 就从约束退化成事后合理化的文档——T2 / T3 上你批准的是书面计划，实际实施的却是记得全部设计推理的那个 agent。

派发时输入**自包含**，和 `skills/pre-review/SKILL.md` 给审查者的那份一个道理，给全：

- `docs/agents/执行者.md`（它按什么规范干）
- `tasks/<日期>-<简述>/prd.md` 和 `plan.md`
- 要当规范读的活文档：`AGENTS.md`、`docs/architecture.md`、`docs/commands.md`、`CONTEXT.md`、`docs/pitfalls.md`、`docs/defect-baseline.md`（有内容时）

**不要给它规划过程的对话，也不要解释「我当时为什么这么定」**——给了，它继承规划时的结论，`plan.md` 又变成摆设。计划没写清楚的地方是计划的缺陷：回到 3.4 补计划，不要靠嘴补。

**协调者是主线程**：只有它有派发权，负责派发、合并顺序与 `journal.md` 落盘；被派发的子 agent（执行者 / 审查者 / 验证者 / research）不得再派发子 agent，需要协助时报告协调者。**T2 / T3 并行切片**派发前，协调者为每个并行切片建独立 Git worktree + 分支（仓库外同级目录 `../<项目名>-worktrees/<切片名>`），把该切片与其 worktree / 分支交给执行者；T1 与串行任务不建，主目录直接改。派发时交代各切片的端口与本地配置（worktree 不是沙箱：端口 / 本地数据库 / `.env` 等未入库文件不隔离；依赖目录不共享时注意磁盘与安装成本）。

`plan.md` 里的档位已经批过，让执行者照它走、不要重新声明——重新声明就是第三次检查点。

**子 agent 的「已完成」不是证据**（`skills/pre-review/SKILL.md` 的「声称完成前」）：至少重跑它列的第一条验证命令，再用 `git diff --stat` 对一遍 `plan.md` 的文件范围。复核不要也外包给子 agent——那只是把信任传递了一次。

收尾的 `journal.md` / `pitfalls.md` / ADR 由主线程写：只有它同时拿得到子 agent 的报告和 3.9 的提交 SHA。

T1 的计划也落在 `plan.md` 里，子 agent 直接读文件——不需要你转贴对话里的计划。

harness 没有子 agent 能力时，退回到「你开一个新会话，把 3.5b 那份输入贴过去」——但**不要**退回到「架构师自己实施」，那是这一条要防的事。

### Step 3.6: 实现

派一个执行者子 agent（输入见 3.5b），任务文本：

```
读 docs/agents/执行者.md，按它工作。
按 tasks/<日期>-<简述>/plan.md 实施。保持最小改动，不要重构无关代码。
每完成一个逻辑步骤后运行验证。

写测试按 skills/tdd/SKILL.md：先红后绿，一次一个切片，
不要先把测试全写完再写实现。

调试日志统一加 [DEBUG-xxxx] 前缀，方便收尾清除。

完成后返回：改了哪些文件（git diff --stat）、跑了哪些命令及各自的输出、
哪一步偏离了计划及原因、闸门 B 的三项自查结果。
并行切片在自己的 worktree 与分支内实施（`../<项目名>-worktrees/<切片名>`）；T1 与串行任务在主目录直接改。
```

### Step 3.7: 验证

不要接受"应该可以"。让 Agent 跑检查：

```
运行你计划里的验证命令。
如果 docs/commands.md 中有相关命令也一并运行。
如果有失败，先解释原因再修复。

修 bug 的话，第一步是重跑 Phase 1 那条回路命令，
把原症状已经消失的证据贴出来，然后再跑测试和 lint。
```

**按档位做真实用户路径走查**（`skills/user-walkthrough/SKILL.md`）：T0 豁免；T1 自己从真实入口走一遍（步骤 / 实际结果 / 证据 / 卡点 / 结论写进报告的 journal 草稿）；T2 由审查者走（见 3.8）；T3 或面向用户交付另派独立验证者（`docs/agents/验证者.md`）——全新上下文，只给产品入口、使用说明、`prd.md` 验收标准与测试账号，不给代码 / plan 实现细节 / diff / 会话历史，报告与证据放 `tasks/<任务>/evidence/walkthrough/`。走不通就打回，**测试全绿不能抵消**；修复后重走完整路径，失败记录保留。不适用要写明理由或 CLI / API 等价替代。**面向用户的 T2 / T3 切片任务**：plan 指定的最早端到端检查点切片只做早期冒烟（主路径子集，证据留 `evidence/walkthrough/`）；收尾走查补未走过的分支，不重走未变路径，通过时 journal `verification: end_to_end`。

### Step 3.7b: 闸门 B — 清理

提交之前必须过。让 Agent 自证：

```
提交前确认并贴出命令输出：
1. grep [DEBUG- 没有残留（有意保留谈论标记的文件，第一行必须精确声明 `# gate-b: mentions-marker`；首行是 shebang 的脚本写在第二行）
2. 一次性原型 / 临时脚本不在项目里——按 `AGENTS.md` 的生效口径摆放（默认系统临时目录 `${TMPDIR:-/tmp}`），项目内没有可删的一次性脚本
3. 如果新建了文件却只是为了调试，已经清掉
4. `shortcut:` 标记都有升级触发（`bash scripts/check-gates.sh --debt` 能列出账本；提交时闸门自动查格式）
```

### Step 3.8: 审 diff

先看档位——**审查由谁做、要做到什么程度，由档位决定**：

| 档位 | 谁审 | 产出 |
|---|---|---|
| T0 | 不审 | — |
| T1 | 自己审 | 报告贴回对话，人只看 diff |
| **T2 / T3** | **独立子 agent** | `tasks/<日期>-<简述>/review.md` |

#### T2 / T3：派独立审查者

```bash
# 先暂存，让新文件也进 diff。然后跟固定点比。
# 不要用 `git diff <固定点>...HEAD`——本任务的改动到 Step 3.9 才提交，
# 那时 HEAD 还停在固定点上，审出来是空 diff。
git add -A
git diff --cached <固定点>
```

**把这几样给一个全新的子 agent**，按 `skills/pre-review/SKILL.md` 的清单**给全**：`prd.md`、`plan.md`、上面那条 diff、`AGENTS.md`、`docs/architecture.md`、`docs/pitfalls.md`、`docs/commands.md`、`CONTEXT.md`、`docs/defect-baseline.md`（有内容时）、既有测试、以及改动文件清单（`git diff --cached --stat`）。少给一件，它就会把「我没看到」误报成「没问题」。

**审查者的报告固定含「范围对账」一节**：贴 `git diff --cached <固定点> --stat`，逐项标「计划内 / 计划外」；计划外条目必须写出理由，写不出理由就打回。`review.md` 的新格式头块写 `scope_reconciled: yes` 且这一节不能空（旧格式无该键豁免）。审查时还会逐行核对验收-证据映射表、双轴目标、置信度与「下一步」分级（见 `skills/pre-review/SKILL.md` 的新增清单）。

**不要给它主线程的会话历史，也不要解释「我为什么这么改」**——给了，它就继承了主线程的结论，那只是换个地方自我确认。

**派不出独立子 agent 就是阻塞，不是降级**：harness 不支持、子 agent 起不来、模型不可用——任务停在这一步报告，不要退回主线程自审，也不要让实施者自己写一份 `review.md`。闸门只验这份文件非空，验不了作者是谁。

**改动影响渲染时（布局 / 样式 / 间距 / 层级 / 交互反馈），这次审查必须包含视觉复核**：证据（截图路径或测量值）必须进 `review.md`。审查者能起界面（harness 放行）就用 `docs/commands.md` 里的 dev / start 起真实界面自己拍；`skills/pre-review` 默认只放行读操作，起不了就由执行者按同一对参数（起界面命令 + 视口）拍好交给它核对，报告里写明来源是审查者实测还是执行者提供。只读 diff 判不了「看上去对不对」；没留证据的视觉验收条按缺失报。

**T2 审查者还要负责真实用户路径走查**（`skills/user-walkthrough/SKILL.md`）：能启动产品 / 运行命令就自己从真实入口走主路径（harness 放行时）；默认工具集起不了时走与视觉复核同一套降级路径——向派发方要执行者按 skill 产出的走查记录、证据（`tasks/<本任务>/evidence/walkthrough/`）、启动命令、视口与测试账号，核对路径打得开、取数方式可复现、与改动和验收标准对得上，并写明**来源是审查者实测还是执行者提供**。走查结论写进 `review.md` 的「审查者原文」（可含 `## 用户路径走查` 小节），`journal.md` 摘要并引用；走不通按发现报告，不因测试全绿放行，只报告不修 bug。

**T3 或面向用户交付的走查另派独立验证者**（`docs/agents/验证者.md`）：全新上下文，只给产品入口与启动说明、用户可见文档、`prd.md` 的 User Stories / 验收标准、测试账号与复现参数；**不给源码 / plan 实现细节 / diff / 会话历史**。验证者只报告不修 bug，报告与证据放 `tasks/<任务>/evidence/walkthrough/` 随任务提交，journal 摘要 + 引用；卡点交回主线程 / 执行者修复后重走完整路径，旧失败记录保留。

派发提示词：

```
请按 skills/pre-review/SKILL.md 审查下面这个 diff。
两轴分别报告，不要合并，不要跨轴排序。
你只能看到我给你的材料，不要读别的东西。
凡是你看不到依据、判断不了的，明确写「未判断」并列出来。
如果这次改动影响渲染，视觉证据必须进报告：harness 放行了起界面和写文件，你就自己起界面截图或写测量值；
没放行就核对执行者提供的截图 / 测量值（路径打得开、有取数方式、与 diff 对得上），并写明来源。
用户路径走查同理：按 skills/user-walkthrough/SKILL.md 自己走，或核对执行者的走查记录与证据并写明
「来源：执行者提供」；走不通按发现报告，不要拿测试全绿代替。
不要用「看起来没问题」代替证据。
```

拿到报告后：**原文逐字贴进 `review.md`**，再按 `skills/receiving-review/SKILL.md` 逐条处理（改 / 不改+理由 / 不接受+反证，没有第四种）。**轮次上限 2**——两轮还有未解决的 Critical 就停下，升级给人。

先判断这批发现落在代码层还是计划层：命中 `receiving-review` 的「什么时候不该逐条改，该退回计划」那四条判据，就提前升级，把修正后的计划一起附上，人一次批完。

**升级给人之后**，人读 `review.md` 的「逐条处理」和「审查者明确未判断的」，三选一：

1. **接受现状并记下风险**——在 `journal.md` 的「下一步」里写清遗留了什么，结束状态写 `DONE_WITH_CONCERNS`
2. **指定怎么改**——把决定写进 `plan.md`，再走一轮
3. **放弃这次改动**——回滚，把原因写进 `journal.md`（结束状态 `BLOCKED` 或直接作废这个任务目录）

**不要**把未解决的 Critical 静默带过——`review.md` 里「仍有未解决的 Critical 时不要往下走」那句话是靠人执行的，机器验不了。

#### T1：自己审

```
请按 skills/pre-review/SKILL.md 审查从 <固定点> 到 HEAD 的 diff。
两轴分别报告，不要合并，不要跨轴排序。
```

#### 人还要自己看的（所有档位）

- [ ] 只有你预期的文件被改了
- [ ] 没有无关的格式化改动
- [ ] 没有遗留调试代码
- [ ] 有测试
- [ ] T2 / T3：`review.md` 里**没有一条被静默删掉**，「审查者明确未判断的」那一节你看得懂
- [ ] 走查按档位做了：journal 的 `## 用户路径走查` 有步骤 / 证据 / 结论（或写明不适用理由 / 等价替代）；T2 来源写进 `review.md`；T3 验证者报告在 `evidence/walkthrough/`

### Step 3.9: 提交

```bash
git add .
git commit -m "feat: 添加 XXX 功能"
```

修 bug 时，commit message 里加一句根因（那个最终被证实的假设），让下一个调试的人能学到东西。

**一个任务目录对应一个主要提交。** 多切片任务里，每个切片完成时提交一次，把 SHA 回填到该切片文件的「主要提交」，状态改成 `completed`。

这条不只是习惯：Step 3.8 的双轴审查要「从固定点到**当前工作区**的 diff」，而固定点默认就是**上一个任务的主要提交**（T0 免检的提交也算）。粒度乱了，审查范围就无从确定。

### Step 3.10: 记录经验

问 Agent：

```
这次任务有没有可以沉淀的规则或决策？
1. 会复用的规则 → docs/pitfalls.md（journal 里那条提醒写 `去向: docs`）
2. 同时满足下面三条的决策 → docs/adr/NNNN-slug.md（编号取现有最大值 +1；journal 里写 `去向: adr`）
   - 难以撤销
   - 没有背景会让人困惑
   - 是真实取舍的结果
只列会复用的，不要写泛化建议。不符合 ADR 三条的不要硬写。
```

### Step 3.11: 写执行日志

让 Agent 把这次任务的关键信息写入文件：

```
请把这次任务的执行日志保存到 tasks/<日期>-<简述>/journal.md。
内容包括：目标、主要提交的 SHA、改了哪些文件、验证结果、用户路径走查、遇到的问题、下次注意什么、涉及的 ADR 编号、下一步、雾区变化、一致性走查、结束状态（12 节；新格式模板带 `walkthrough:` 以及 `delivery:` / `verification:` / `blocked_reason:` 键，闸门缺节、字段空、结论与值不一致、双轴与 status 不一致或 failed 配 DONE / DONE_WITH_CONCERNS 都会红；新模板从 T1 起就要 `delivery` / `verification` 双轴与「计划收尾 rev」，T2 / T3 再与 plan 目标对账、写「低于目标原因」；旧 journal 无新键按旧格式豁免）。

主要提交的 SHA、结束状态、被打回次数、走查结果、双轴状态写进 `journal.md` 顶部的 gate 头块（`status:` / `commit:` / `rejections:` / `walkthrough:` / `delivery:` / `verification:` / `blocked_reason:`）——那是闸门唯一读的地方，`## 主要提交` / `## 结束状态` 两节留给人读。`rejections:` 仍只数 `review.md`「逐条处理」条目，走查打回单独记在走查段的「走查打回次数」。不要删新键——删了会被当旧格式豁免。
收尾还要：`## 下一步` 每条写 `分级: 必须/建议` 与 `去向:`（DONE 时「必须」项去向须是已建真实后续任务目录，不能是 `_template` / `_archive`）；`## 结束状态` 记「计划收尾 rev」（与 plan `rev` 对账，不分档位）、低于 plan 目标时写「低于目标原因」（T2 / T3）、并行切片在「worktree 清理」写清理结果；`BLOCKED` / `NEEDS_CONTEXT` 时头块填 `blocked_reason:` 并在正文写固定行 `恢复条件: ...`。
```

日志写完，收尾删掉本任务的 `work/`（脚本、演练副本、应用器；默认在项目外，见 `AGENTS.md`）：

```bash
rm -rf -- "${TMPDIR:-/tmp}/<项目名>/<任务目录名>/work"
```

`tasks/<任务>/evidence/` **不用删**——它是随任务提交的仓库内容，`review.md` 里的截图路径换台机器也打得开。任务阻塞时 `work/` 也留着，路径写进 `journal.md` 的「## 遇到的问题」。

这步的作用：下次会话接手时，Agent 读 journal.md 就知道前因后果，不用从头解释。

**「结束状态」决定下一个会话怎么接手**——不写它，接手的人只能靠猜：

| 结束状态 | 下一个会话做什么 |
|---|---|
| `DONE` | 正常推进下一个任务 |
| `DONE_WITH_CONCERNS` | 先读「下一步」里列的问题，判断是先处理还是继续往下做 |
| `BLOCKED` | **不要继续做这个任务**——先解决它写明的阻塞（通常需要人介入） |
| `NEEDS_CONTEXT` | 先把缺的信息补上（通常走 `skills/research`），再继续 |

---

## Phase 4: 重复

每个新任务走一遍：

```
1. 判定档位（T0 免检，直接改）
2. 建 tasks/<日期>-<简述>/ 目录，从 tasks/_template/ 复制模板，写 prd.md
3. Agent 读代码 → 声明档位（T0 / T1 是通知，不停）→ 给计划 → **T2 / T3** 你批准 → 存 plan.md
   修 bug 时：先过闸门 A（能变红的命令）
   引入项目尺度决定时：先做架构设计，更新 docs/architecture.md
4. 派执行者子 agent（T1 / T2 / T3）→ 它读 plan.md 实施 → 跑检查（含 docs/commands.md）→ 过闸门 B（清理）→ 你复核它的报告
   并行切片（仅 T2 / T3）：协调者按切片建独立 worktree + 分支（`../<项目名>-worktrees/<切片名>`），确定合并顺序；逐个合并跑相关闸门，全部合并后跑全量闸门；完结或 cancelled 切片删 worktree + 分支，journal 记清理结果
5. 用户路径走查（T0 豁免）：T1 实现者自走 / T2 审查者走（起不了界面核对执行者证据并写明来源）/ T3 或面向用户交付派独立验证者（全新上下文，只给入口 + 使用说明 + 验收标准 + 测试账号）；走不通打回，修完重走，未通过不许 DONE；面向用户的 T2 / T3 切片按最早端到端检查点做早期冒烟、收尾补分支
6. 审 diff —— T1 自审；**T2 / T3 派独立子 agent 审，产出 `review.md`** → 你读裁决单（含范围对账、映射表、双轴与置信度核对）
7. commit → 记录经验（pitfalls / ADR）→ 写 journal.md（12 节，含用户路径走查；头块带 `walkthrough:` / `delivery:` / `verification:` / `blocked_reason:`；下一步写分级与去向；结束状态记计划收尾 rev 与 worktree 清理）
8. 到了走查触发条件就做一次（T3 任务结束 / 每 10 个任务 / 你说「查一下」）：
   按 skills/self-audit/SKILL.md 逐条实跑活文档，产出不一致清单 → 结论写回 journal.md
   同一窗口再按 skills/repo-audit/SKILL.md 做一次全仓代码质量审计——两轮分开跑，报告默认只留在对话里
```

### 无人值守 / 自动循环

上面每一步都默认由你确认。想让 Agent 自己跑一段（过夜、批量修同一类 bug）时，先配齐下面五道护栏——**少一道就别无人值守**：

| 护栏 | 具体做法 |
|---|---|
| **迭代上限** | 一个硬性上限（20–100 之间）。没有上限的循环迟早烧光预算 |
| **唯一完成标记** | 指定一个明确唯一的字符串（如 `<TASK_DONE>`）作为完成信号。不要用「完成了」「看起来可以」这类模糊词——判据必须机器可判。这个标记只用于**循环控制**（「循环可以停了」），和 `journal.md` 的「结束状态」不是一回事（「这个任务的结果是什么」）——收尾时两个都要写 |
| **目标每轮重注入** | 每轮把原始 prompt 和验收标准重新喂一遍，不要指望上下文里还留着 |
| **空转检测** | 连续 N 轮没有实质 diff 就停：`[ -z "$(git status --porcelain)" ] && exit 1`。用 `git status` 而不是 `git diff HEAD~5`——提交数不足 5 时后者直接报错，而不是「检测到无进展」。它检测的是**无进展**，闸门 B 管不到这个维度 |
| **授权闸门必须停** | 循环遇到 7 类人必到节点（部署 / 花钱 / 删改数据 / 权限密钥 / 隐私外传 / 改变第三方状态的请求 / 申请新服务），或 T2 / T3 的两个检查点，**立即停**。这两类闸门不接受预先授权——「每 10 轮暂停」不构成授权。**规划与实施也不许同上下文**：循环里的 Agent 既写 plan 又实施，`plan.md` 就只是事后记录——派不出子 agent（子 agent 共享上下文）就别无人值守跑 T2 / T3 |
| **人工检查点** | 每 10 轮暂停问一次，而不是等跑完再看 |

外加一条前置判据：**只有「能定义明确完成标准 + 有客观验证方法（测试 / 构建 / 类型检查）」的任务才允许无人值守。** 两个问题答不上来，就老实一步一步来。

大需求装不进单个会话时，先拆成多个任务文件 + 声明依赖，再做：

```
tasks/2026-08-04-add-login/
  prd.md            # 总目标
  01-schema.md      # 被谁挡: 无
  02-api.md         # 被谁挡: 01
  03-ui.md          # 被谁挡: 02
```

每个切片从 `tasks/_template/slice.md` 复制：类型 / 档位 / 状态 / 主要提交 / 双轴（delivery / verification）写在顶部的 gate 头块里，优先级 / 完成后可以看到什么 / 完成标准 / 文件范围 / 被谁挡 / worktree / 分支 / 取消原因写在正文里（写法见 `tasks/README.md` 的「机器字段：gate 头块」与「切片文件范围与并行 worktree」），`scripts/check-gates.sh` 会校验。

### 并行切片与 worktree（仅 T2 / T3）

**切片文件范围**：每行一个路径，不许 glob，目录以 `/` 结尾；允许重叠的锁文件 / barrel / 配置用 `shared:` 前缀，合并时串行处理。同任务非 shared 范围重叠会被闸门拦下（重新切分 / 加依赖串行化 / 标 shared）；两个 `in_progress` 切片范围重叠同样拦（同一工作树；并行 worktree 靠静态检查 + 审查范围对账）。

**并行流程**：协调者（主线程，唯一派发权）派发前为每个并行切片建独立 worktree + 分支，固定放在仓库外同级目录 `../<项目名>-worktrees/<切片名>`（不建仓库内）；执行者在各自 worktree 内实施，切片正文填 `worktree` / `分支`。T1 与串行任务不建 worktree，主目录直接改。合并顺序由协调者定：逐个合并回主分支，每合并一个跑相关闸门，全部合并后跑全量闸门；`shared:` 文件合并时串行处理，冲突由协调者裁决并记 journal。任务完结（合并完成或切片 cancelled）必须删 worktree 与对应分支，不留残留；journal 收尾记录清理结果（`git worktree list` 只剩主目录）。取消切片（`status: cancelled`）直接删其 worktree + 分支，主目录零痕迹；切片写「取消原因」，journal 的「下一步」写明取消切片与范围变化。

**边界**：worktree 不是沙箱——端口、本地数据库、未入库文件（`.env` 等）不隔离；派发时协调者交代各切片端口与本地配置；依赖目录不共享时注意磁盘与安装成本。被派发的子 agent 不得再派发子 agent（派发深度上限）。

拆分时守住三条：

- **切片只装「已经知道怎么做」的活。** 某一步本质是待决策的问题（选型、取哪个口径、要不要做、做到多大）→ 先落一条**决策条目**（问题 + 结论 + 依据），拿到结论再拆执行切片。别把问题硬写成切片。
- **判据是「能不能现在就把问题精确表述出来」**，不是「能不能现在回答」。表述不出来 → 留在 `prd.md` 的 `## Not yet specified`（雾区），不要预切成切片大小的假切片。
- **切片必须垂直**（贯穿 schema / API / UI / 测试），不是一个横向的层；每个切片做完都能独立演示或验证。

**优先级 ≠ 可执行性。** P0 表示重要，依赖表示**现在能不能做**。所有前置都做完的切片叫**任务前沿**——下一个该做的就是前沿里优先级最高的那个。

每解掉一个决策条目，回来看一次雾区有没有能落成新切片 / 新决策条目的。

规则见 `tasks/README.md`。

---

## 文档的生命周期

同一个仓库里两种文档。混了就会出现「文档看起来有效、实际早已落后」：

| 模式 | 是什么 | 本流程里有哪些 | 怎么对待 |
|---|---|---|---|
| **快照**（Spec-first） | 写下当时的决定，之后不再改。价值是「当时怎么想的」 | `tasks/<日期>-<简述>/` 下的 `prd.md`、`plan.md`、`journal.md`、`review.md`、`research/*.md`，以及**切片 `NN-*.md`** | 任务结束即冻结。**过期不是缺陷**，不要去「修」它 |
| **活文档**（Spec-anchored） | 必须和代码一致，不一致就是 bug | `docs/architecture.md`、`CONTEXT.md`、`docs/commands.md`、`docs/pitfalls.md`、`AGENTS.md` | 改动时同步更新。`pre-review` 的 Docs 维度会查；`architecture.md` 的模块表还有 `check-gates.sh` 自动双向比对 |

判断标准一句话：**这份文档过期了会不会误导人？** 会 → 活文档；不会（它就是某次任务的历史记录）→ 快照。

`docs/adr/` 是特殊情况：**正文是快照，状态是活的**。决策被推翻时不要改正文（它记的是当时的理由），写两行——`Status: superseded` 与 `Superseded-By: ADR-NNNN`。一行写法（`Status: superseded by ADR-NNNN`）闸门认不出来，互指检查会被绕过。

三份核心文档的分工：`prd.md` 说「这次要做什么」（快照），`architecture.md` 说「系统现在长什么样」（活），`docs/adr/` 说「为什么长成这样」（快照 + 状态）。

---

## 快速参考

| 阶段 | 工具 | 产出 |
|---|---|---|
| 想法 | 网页对话 | Task Handoff 交接卡（含术语与决策） |
| 搭建 | 终端 + init 脚本 + 本地 Agent | 完整项目：技术栈 + AGENTS.md + CONTEXT.md + docs/ + tasks/ + skills/ |
| 任务 | 本地 Agent | prd.md → plan.md → 派执行者子 agent → diff → commit → journal.md |
| 外查 | 后台子 agent（`skills/research`） | `tasks/<日期>-<简述>/research/<slug>.md`（每条论断带一手链接） |
| 走查 | 实现者 / 审查者 / 独立验证者（按档位） | journal 的用户路径走查段 / review.md 原文 / `tasks/<任务>/evidence/walkthrough/` |
| 审查 | 双轴 pre-review（T2 / T3 由独立子 agent 做）+ 你的眼睛 | `review.md` 裁决单（T2 / T3）+ 验证过的变更 |
| 记录 | pitfalls.md / docs/adr/ / CONTEXT.md | 下次能用的经验和决策 |

### 闸门清单

| 闸门 | 位置 | 判据 | 谁执行 |
|---|---|---|---|
| 档位声明 | 3.3 | 一段话或一行，6 条信号，可被用户覆盖（`docs/agents/任务分级.md`）；落盘到 `plan.md` 时写进 gate 头块的 `tier:` | Agent 声明；**T0 / T1 是通知**（不停），T2 / T3 合进 3.4 批准。`check-gates.sh` 验头块里 `tier` 的取值、`--staged` 下验文件数（那 6 条信号机器验不了） |
| 项目尺度架构设计 | 3.3 末尾，升级规则 4 触发 | `architecture.md` 四节内容 + 符合三条准入的 ADR | 人确认；**四节的内容**机器验不了，但「模块表 ↔ 实际目录」的双向比对由 `check-gates.sh` 自动做 |
| 闸门 A 反馈回路 | 3.3 末尾，仅修 bug | 一条**已实跑过**、能对**这个** bug 变红的命令 | 人确认；`check-gates.sh` 验字段非空 |
| seam 落盘 | 3.4，涉及写测试 | 要测的 seam 写进 `plan.md` | `check-gates.sh` 验四行要么全填要么全空；T2/T3 随 plan 一次批准 |
| 规划 / 实施分离 | 3.5b | 实施者是**执行者子 agent**，输入只有 `plan.md`（+ 有则 `prd.md`）+ 规范文件，没有规划过程的对话 | 架构师派发（T1 / T2 / T3）；机器验不了 |
| 闸门 B 清理 | 3.7b | `grep [DEBUG-` 无残留；一次性产物按 `AGENTS.md` 的生效口径摆放 | **`check-gates.sh` 自动**（一次性产物那条靠约定：默认放项目外就没有可删的东西） |
| 双轴不合并 | 3.8 | Standards 与 Spec 分别出结论，不跨轴排序 | **T2 / T3 由独立子 agent 出**，产出 `review.md`；T1 自己审 |
| 审查者换人 | 3.8，T2 / T3 | 审查者是没参与实现的独立子 agent；派不出来就停在这一步阻塞，不许自审顶替。改动影响渲染时还要在裁决单里留截图或测量值 | 机器验不了（闸门只验 `review.md` 非空，验不了作者） |
| 用户路径走查 | 3.7 / 3.8 | T0 豁免 / T1 实现者自走 / T2 审查者走（或降级核对执行者证据并写明来源）/ T3 或面向用户交付派独立验证者；从真实入口走主路径，走不通打回，测试全绿不能抵消；证据脱敏后进 `evidence/walkthrough/`；面向用户的 T2 / T3 切片按最早端到端检查点早期冒烟、收尾补分支 | 审查者 / 验证者；`check-gates.sh` 只验 journal 走查形式（新格式 `walkthrough:` 与第 12 节；旧格式无键豁免；`failed` 不许 `DONE` / `DONE_WITH_CONCERNS`；结论与值一致；`done` ⇒ verification=end_to_end） |
| 双轴 / 映射表 / 置信度 / rev | 3.4 批准 / 3.11 收尾 | T1 起：plan 写 `rev` + 修订记录；journal 写 `delivery` / `verification` 双轴与「计划收尾 rev」并与 plan `rev` 对账。T2 / T3 再加 `target_delivery` / `target_verification`、`confidence`（最弱假设 / 证据引用）、验收-证据映射表（类型：命令 / 走查 / 人工确认 / 无；「无」带理由）；journal 与目标对账，低于目标只能 `DONE_WITH_CONCERNS` | `check-gates.sh` 验字段非空、值域、映射表、rev>1 修订记录、跨文件 rev / 目标对账与「无」行约束；旧格式无新键豁免；置信度判断质量靠审查者 |
| 下一步分级 / 阻塞 / 取消 | 3.11 收尾 | 「下一步」每条写 `分级: 必须/建议` 与 `去向:`；DONE 时「必须」去向为已建后续任务目录；BLOCKED / NEEDS_CONTEXT 填 `blocked_reason` 与正文 `恢复条件: ...`；切片 cancelled 写取消原因、下游不许 completed、journal delivered 须说明范围变化 | `check-gates.sh` 验格式、去向目录存在、阻塞字段、取消依赖与范围说明；旧格式无新键豁免 |
| 切片范围重叠 / 并行 worktree | 切片拆分 / 3.5b | 文件范围每行一个路径、不许 glob、目录以 / 结尾；`shared:` 例外；非 shared 重叠拦下；T2 / T3 并行切片各自独立 worktree + 分支（仓库外同级目录），协调者定合并顺序并负责清理 | `check-gates.sh` 静态解析切片范围拦重叠（及两个 in_progress 动态兜底）；worktree 清理靠流程与 journal 记录（机器验不了实际隔离） |

前四条的「人确认」：**T0 / T1 的档位是通知**（发完就做，不停）；**T2 / T3 上这四处合成一次批准**（Step 3.4 的计划审阅）——档位、架构、闸门 A、seam 合在一起看，不是四次打断。见 `docs/agents/任务分级.md` 的「人检查点与独立审查」。

前三条的「已实跑过」「合理」这类判断，机器只能验字段非空，验不了内容——别把检查通过当成闸门通过。同理：头块的 `commit:` 只验非空，验不了那串 SHA 是不是真的工作提交；`tier` 只验取值和 `--staged` 下的文件数，验不了那 6 条信号是不是真量出来的。

### 人必到节点

上面那张表管的是**流程合规**。下面这张管的是另一件事：**不可逆的外部动作**。这些动作不管档位多低、闸门全过，都必须你本人确认——机器验不了，也不该验。

| 动作 | 为什么 |
|---|---|
| 部署到生产 / 发布 | 影响真实用户，回滚代价高 |
| 花钱（云资源、第三方 API 配额、付费服务） | 支出不可撤销 |
| 删除或覆盖数据（尤其生产数据、数据迁移） | 不可逆 |
| 改账号权限 / 密钥 / 访问控制 | 安全边界 |
| 隐私数据的读取与对外传输 | 合规 |
| 会改变第三方状态的对外请求（发消息、提交表单、调外部写接口） | 副作用在系统之外 |
| 申请新账号 / 新服务 / 新域名 | 引入外部依赖 |

配合 `AGENTS.md` 的边界：Agent 不得自行执行上述任何一项，**先报告、等确认**。

**这两类闸门不接受预先授权。** 独立审查（T2 / T3 派子 agent）只覆盖**判断类和证据类**；上面这张表的 7 类，**每次都要你本人确认**——不存在「以后这类都不用问我了」。档位声明的授权只落在 **T2 / T3 的 plan 批准**上（T0 / T1 是通知），也同样不接受「以后小改动都按最高档走」这种一揽子授权。

### 闸门检查器

`scripts/check-gates.sh` 把能机器判定的那部分固化下来：

```bash
scripts/check-gates.sh                           # 全仓库自查（工作区 + 未跟踪；不读不写增量缓存）
scripts/check-gates.sh --staged                  # 检查索引内容（全量时留的语义；pre-merge-commit 用）
scripts/check-gates.sh --staged --incremental    # 按缓存只重跑受本次改动影响的项（pre-commit 默认）
scripts/check-gates.sh --debt                    # 列出 shortcut: 债务账本
```

它随项目分发，并在 `git init` 后被 `core.hooksPath` 挂成 pre-commit 钩子——所以闸门 B 是**自动**过的，不靠自觉。临时绕过用 `git commit --no-verify`。

覆盖范围要说清：`git commit` 走 `.githooks/pre-commit`（默认 `--staged --incremental`），`git merge` 走 `.githooks/pre-merge-commit`（经 `pre-commit --full` 走 `--staged` 全量）；`cherry-pick` / `rebase` / `am` **不触发任何钩子**，所以 `.githooks/pre-push` 在 `git push` 前补跑一次**全量**自查（工作区模式，不读增量缓存）——还有违规没清掉就推不上去。它只看当前检出的那份内容：推一个没检出的分支时，查的不是那个分支。**但 `scale`（规模低报）与 `review_by_scope`（审查归属）是 `--staged` 专属，工作区全量 / `pre-push` 会跳过它们**；绕过 `pre-commit`（`cherry-pick` / `rebase` / `am`、`--no-verify`、改钩子、伪造缓存）后这两项没有本地兜底，只能靠目标项目的 CI 或人工审查（已知局限）。要更早发现，就在那三种操作之后自己跑一次 `bash scripts/check-gates.sh`，或者把闸门架上 CI。

**增量只影响 pre-commit**：`--incremental` 必须与 `--staged` 同用（否则退出码 2），每次先物化并核对整个索引，再按 `git diff --cached` 的改动路径决定哪些项重跑：闸门 B / 债务只扫本次新增或修改的目标路径，架构看 `docs/architecture.md` 或任意路径存在性变化（A/D/R/T/C，含工作区未暂存删除 / 重命名；声明路径不限于 `MODULE_ROOT` 内），links 看活文档或文件增删，ADR 看 `docs/adr/`，doc_counts 看活文档，anchors 看非 md 文件或 ADR 文件名；任务目录只跑本次涉及的，`scale` 用在飞 T0/T1 任务的累计上界（上界未知先精确算，只增不减，达到 4 再精确复核），`review_by_scope` 用缓存的范围表匹配本次改动；`scale` 与 `review_by_scope` 只在 `--staged` 跑（全量工作区 / `pre-push` 跳过，见上）。`.gitignore` / `.gitattributes` 变化触发 gate_b / debt / links / architecture 重跑。拿不准（路径含特殊字符、未知状态、缓存缺失或损坏等）就退回全量，并打印原因。每次增量运行会打印模式、基线树、本次改动数、跳过与重跑原因。

**超时与 `gate.conf`**：根目录 `gate.conf` 是纯文本 `key=value` 整数秒（不是可执行脚本；闸门不 `source` 它）：`limit.prepare` / `limit.hooks` / `limit.gate_b` / `limit.debt` / `limit.architecture` / `limit.links` / `limit.adr` / `limit.doc_counts` / `limit.anchors` / `limit.task_files` / `limit.scale` / `limit.review_by_scope` / `limit.total`，以及兜底的 `limit.default`。`--staged` 从索引读（未暂存的配置改动不生效），全量从工作区读；文件不存在用内置默认；未知键 / 重复键 / 非正整数（`0` / 小数 / 字母）退出码 2。默认值只是保守下限（常规内部检查 30s、prepare 60s、task_files 60s、review_by_scope 90s、总预算 300s），按每次运行末尾打印的耗时表手动校准——某项达到 80% 会有提示，闸门**不会自动改写** `gate.conf`。每项在独立进程组里跑（Linux / Git Bash 用 `setsid`，macOS 用 `set -m`，都不可用时退化并警告），超时杀整个进程组、立即停止后续项并退出码 3（违规与超时同时发生也取 3，并在输出分别列明）；每项有效上限 = `min(单项上限, 剩余总预算)`。**精度局限**：macOS 自带 bash 3.2 没有 `EPOCHREALTIME`、BSD `date` 不支持 `%N`，耗时退化成整秒（秒级项可能显示 `0.00s`），80% 提示也按整秒判；需要精确校准请用 GNU date 环境看耗时表。**setup 局限**：物化后的 `git write-tree` / `compute_gate_fp` / `tasks_worktree_dirty` 等 setup 命令没有单项看门狗，运行中途卡住无法打断；它们耗时超过 `limit.total` 时会在收尾前按 exit 3（没查完）拦截。

**缓存与失效**：增量缓存位于 `<git-dir>/gate-cache/`（`meta`、`scope.cache`、`scale.cache`），**不进入工作区、不提交、不随 clone 或同步走**；只有 `--staged` 通过后才原子写入 `baseline_tree`（最近一次完全验证通过的索引树）与 `gate_fp`（闸门机制文件 + `gate.conf` + `.gitattributes` + `MODULE_ROOT` 环境值的摘要）。全量工作区模式与 `pre-push` 不读不写缓存。切分支 / 换提交、改 `gate.conf`、机制文件或 `.gitattributes`、变 `MODULE_ROOT`、任意路径存在性变化（新增 / 删除 / 重命名 / 换类型，含工作区未暂存删除）、缓存缺失或损坏、任务子树或工作区 `tasks/` 变脏、索引有未合并条目——逐条都会让缓存失效并退回全量或重跑对应项。本地用户伪造 `.git/gate-cache` 与 `--no-verify` 同级：缓存是本地优化；`pre-push` 工作区全量能兜住常规项，但 `scale` / `review_by_scope` 只在 `--staged` 跑、`pre-push` 跳过，这两项靠目标项目 CI / 人工审查兜底（已知局限）。退出码：`0` 通过，`1` 有违规，`2` 用法 / 环境 / 配置错误，`3` 超时或总预算没查完（按拦截处理）。

`--staged` 检查的是**索引里的内容**，不是工作区：「先 `git add` 了坏版本、事后又把文件改好」不会放行。任务目录只挑这次改动涉及的那些，其余检查（闸门 B、架构）和全量自查同范围。

journal 还有一条走查形式检查（全量 / `--staged` 都查）：头块有 `walkthrough:` 键（新格式）时必须有 `## 用户路径走查` 第 12 节，按值检查必填字段（`done` / `na` / `failed`；`done` 结论须为「通过」，`failed` 须为「未通过」，`failed` 时 `status` 禁 `DONE` / `DONE_WITH_CONCERNS`，`走查打回次数` 为十进制整数）；没有这个键的旧 journal 按旧格式整体豁免。只查形式，不判走查质量。

`--staged` 还做一件全量自查做不了的事：数这个任务**累计**改了几个 `$MODULE_ROOT` 下的文件（从 `plan.md` 进入历史的那次提交算起），**≥ 4 而没有 T2 / T3 的声明就拦下**。这是 6 条信号里唯一可数的「文件数」，也是 T0 / T1 的档位声明不再等人确认之后的机械底线——不打扰的前提是别把 T2 的活说成 T1。

同一任务目录里的跨文件检查（`plan.md` + `journal.md` + 切片）也在这里跑：plan 双轴目标 vs journal 双轴、映射表「无」行 vs verification、收尾 rev 与 plan rev、journal delivered vs 切片 partial / undelivered、cancelled 前置与下游 completed、切片非 shared 文件范围重叠（含两个 in_progress 动态兜底）、worktree 清理记录；旧格式（没有新键）按旧格式豁免。

判断归属只认**这次提交碰到的任务目录**。没碰任何任务目录（计划先提交、代码后提交）时，量的是**两者取大**：本次索引的改动数，以及所有在飞的 T0 / T1 任务各自的累计值。**不会**因为仓库里另有一个 T2 任务就放行——那样等于给规模底线开了个永久后门；也不会退回「所有在飞任务」——那样一个没归档的 T2 任务会让底线永久失效。反过来，只要这次提交涉及的任务里有一个声明了 T2 / T3，就不按规模拦截——但那要求该任务**有 `plan.md`**：只在 `prd.md` 里写 `T2`、没有计划的，**本次提交碰到该任务目录时**闸门会先报「声明了 T2/T3，但没有 plan.md」再接规模检查（没有计划就没有批准，也没有可审的对象）：改动的文件没法可靠地归到具体某个任务，硬归会把跨任务提交误判成 T2。

分工要说清：模块表**的内容**和「`$MODULE_ROOT` 下有哪些目录」在 `--staged` 下都取**索引物化树**（索引里没有空目录这个概念，验证存在性时回工作区，所以空 `src/` 不会把每个提交卡住）。结果是「暂存了 `src/auth`、事后又把工作区里的它删掉」仍会被报成「声明了模块但它不存在」——这是有意的：提交里那个目录没有文件。

---

## 紧急恢复: Agent 跑偏时

如果 Agent 改错文件或卡住了：

```
停止实现。进入恢复模式。

请先不要修改文件，完成以下分析：
1. 当前任务原目标是什么。
2. 当前 diff 改了哪些文件。
3. 哪些改动和目标相关，哪些可能无关。
4. 当前失败的具体现象是什么。
5. 最可能的根因是什么。
6. 你建议保留、修改、撤销哪些改动。

注意：不要回滚用户已有改动。
```

然后决定：修复、撤销 Agent 的改动、还是开新会话重做。
