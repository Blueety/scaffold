# {{PROJECT_NAME}}

> 一句话说明这个项目做什么。

## 技术栈

<!-- 「难换的」六项就算结论是「先不用」也写出来——那是决策，不是遗漏。
     带锁定成本的选择（数据库、认证、部署）另按 ADR 三条准入进 docs/adr/。 -->

- 数据库:
- 查询层:
- 认证与授权:
- 文件与对象存储:
- 缓存:
- 队列或后台任务:
- 语言 / 框架:
- 包管理:
- 测试:
- 部署:

## 快速开始

```bash
# 安装
<install 命令>

# 开发
<dev 命令>

# 测试
<test 命令>

# 构建
<build 命令>
```

## 项目结构

```
src/                  源代码
AGENTS.md             项目规范（提交前钩子、编码规范、人必到节点）
CONTEXT.md            领域词表
docs/                 项目知识和规则
docs/project-profile.md  项目画像四键（默认全 no；改画像走 T2 独立审查）
docs/release.md       发布手册（版本 / changelog / 灰度 / 回滚 / 观察项 / 分支保护）
docs/adr/             决策记录（为什么这么做）
docs/agents/          角色提示词和流程细则
tasks/                任务目录（含 _template/postmortem.md 事故复盘）
skills/               可复用流程（含 security-review/SKILL.md）
scripts/              闸门检查器（check-gates.sh + check-gates.awk）
.githooks/            钩子（commit / merge / push 三个入口）
.github/workflows/    CI 示例 gates.yml（闸门全量 + 受影响集）
gate.conf             闸门单项超时与总预算（按自己的耗时表校准；同步不覆盖已有文件）
```

## 项目画像与条件层

项目默认是最轻画像：`docs/project-profile.md` 四个键（`online_service` / `existing_data` / `auth` / `public_release`）全 `no`。按项目实际改成 `yes`，对应条件层才会在闸门启用（发布影响、数据影响、非功能预算、发布记录、安全审查、依赖登记）；拿不准先写 `no` 并在 `## 豁免` 记录复查日期。

- 改画像属于敏感路径：必须挂在 T2 / T3 任务下并已有独立 `review.md`，同时在 `## 变更记录` 留一行。
- 画像漂移（检测到迁移目录 / 部署配置 / lockfile / 登录依赖但画像为 no）只警告，不拦截；误报写豁免 + 理由 + 到期复查（YYYY-MM-DD），过期重新警告。
- 旧项目没有画像文件时只查核心层（不拦），同步模板后补上画像即可。
- 发布前按 `docs/release.md` 填版本、changelog、灰度、回滚与观察项；每次事故按 `tasks/_template/postmortem.md` 复盘并补一条新闸门或套件。

## 分支保护与 CI

`.github/workflows/gates.yml` 是示例 CI：push / PR 时跑 `scripts/check-gates.sh` 全量 + `docs/commands.md` 声明的受影响集。目标仓库的 `main` 分支保护至少要求：`gates` 为 required check、必须走 PR、禁止强推与删除分支（完整设置见 `docs/release.md` 的「分支保护设置指引」）。没有 CI 配置时，收尾 `journal.md` 的 `## CI 兜底` 必须写无 CI 兜底 + 理由，否则闸门打回。

## 开发约定

- 修改前先读 `docs/architecture.md`。
- 改动前先按 `docs/agents/任务分级.md` 声明档位。**T0 免检直接改，T1 的声明是通知**（发完就做，不等确认）；**T2 / T3 的计划要批准**。T1 起都必须把计划落到 `plan.md`，实施由执行者子 agent 按它做。
- 命名和描述用 `CONTEXT.md` 里的词。
- 修改行为前先跑测试。
- 修 bug 走 `skills/bug-fix/SKILL.md`：进根因假设前先有一条能对这个 bug 变红的命令（闸门 A）。
- 写测试走 `skills/tdd/SKILL.md`：先把 seam 写进 `plan.md`，再动手。
- 重构走 `skills/refactor/SKILL.md`：先造行为安全网，再改结构；行为一变就不是重构。
- 提交前走 `skills/pre-review/SKILL.md`：Standards / Spec 两轴分开报告。**T2 / T3 必须派独立子 agent 审**（派不出来就阻塞，不自审顶替），产出 `tasks/<日期>-<简述>/review.md`；T1 自己审。改动影响渲染时，裁决单里还要有截图路径或测量值。提交时 `scripts/check-gates.sh --staged --incremental`（pre-commit 默认）会拦 `[DEBUG-` 残留、`plan.md` / `journal.md` / 切片 / `review.md` 的字段、`architecture.md` 模块表与实际目录的偏差、**文档里指向不存在文件的相对路径**、**ADR 的取代关系只写一边**，以及**规模低报**（`src/` 下改 ≥ 4 个文件却没有 T2 / T3 的声明）。
- **用户路径走查**走 `skills/user-walkthrough/SKILL.md`：T0 豁免；T1 实现者从真实入口自走；T2 审查者走（能起界面 / 运行就自己走，起不了按视觉复核同款降级路径核对执行者证据并写明来源）；T3 或面向用户交付派 `docs/agents/验证者.md` 的独立验证者（全新上下文，只给产品入口、使用说明、`prd.md` 验收标准与测试账号，不看代码 / plan 实现细节 / diff / 会话历史）。走不通打回，测试全绿不能抵消；修复后重走完整路径并保留失败记录。不适用必须写理由或 CLI / API 等价替代。证据和走查报告脱敏后放 `tasks/<日期>-<简述>/evidence/walkthrough/` 随任务提交；journal 的 `## 用户路径走查`（第 12 节）与头块 `walkthrough:` = `done` / `na` / `failed` 由闸门查形式（`failed` 不许 `DONE` / `DONE_WITH_CONCERNS`；旧 journal 无该键豁免，不要删键）。
- 收到审查意见走 `skills/receiving-review/SKILL.md`：每条发现落到「改 / 不改 + 理由 / 不接受 + 反证」，改完重跑验证。
- **长期项目定期走查**走 `skills/self-audit/SKILL.md`：逐条实跑 `docs/commands.md` 的命令、逐条对 `architecture.md` 的接口契约与数据模型、逐个 grep `CONTEXT.md` 的术语、逐条实跑 `docs/pitfalls.md` 的解决命令。触发：T3 任务结束 / 每 10 个任务 / 你说「查一下」。产出不一致清单，每条落到「改文档 / 改代码 / 删掉」。
- **全仓代码质量审计**走 `skills/repo-audit/SKILL.md`：看整个仓库的 bug、安全、预期负载、缺测试、可删减，按 Must fix / Should fix / Nice to have 出一次只读报告。触发同上；和上面那轮**分两次**跑。
- 提交时闸门自动跑（`core.hooksPath` 指向 `.githooks`）。pre-commit 默认 `--staged --incremental`（只重跑受本次改动影响的项），合并提交走 `--staged` 全量，`git push` 前的自查走工作区全量（不读增量缓存）。**`scale` 与 `review_by_scope` 只在 `--staged` 跑，工作区全量 / `pre-push` 跳过**；`cherry-pick` / `rebase` / `--no-verify` 绕过 `pre-commit` 后这两项靠目标项目 CI / 人工审查（已知局限）。手动全量：`bash scripts/check-gates.sh`（Linux / macOS / Git Bash 都一样）。Windows 的 PowerShell 里如果 `bash` 指向 WSL 的桩（报错是一串 `?`），改用 Git 自带的 `sh scripts/check-gates.sh`——但**只在 sh 真是 bash 的机器上**，Ubuntu 的 `/bin/sh` 是 dash，跑不了这个脚本；临时绕过：`git commit --no-verify`（别习惯性用）。clone 到新机器后要跑一次 `git config core.hooksPath .githooks`——这个设置在 `.git/config` 里，不随仓库走。
- 每次闸门运行末尾都会打印每项耗时 / 上限 / 占比（跳过项标 `skipped`）。单项和总预算上限在根目录 `gate.conf`（纯文本 `key=value` 整数秒，`--staged` 从索引读、全量从工作区读；不存在用内置默认）：默认值只是保守下限，看耗时表手动校准，达到 80% 会有提示；闸门**不会自动改写**这个文件。超时按拦截处理并退出码 3，配置写错退出码 2。增量缓存放 `.git/gate-cache/`，不进仓库、不提交；本地伪造缓存与 `--no-verify` 同级，pre-push 工作区全量兜常规项但不兜 `scale` / `review_by_scope`。macOS/BSD `date` 下耗时与 80% 判定精度为整秒；setup 阶段命令中途无法打断，超总预算在收尾前按 exit 3 拦截。
- 要查外部一手事实走 `skills/research/SKILL.md`：派后台子 agent，产出带引用的 `tasks/<日期>-<简述>/research/<slug>.md`；结论进 `CONTEXT.md` / `docs/adr/`，文件本身过期即删。
- 复杂任务先写 `tasks/<日期>-<简述>/prd.md`。
- 完成前运行 `docs/commands.md` 里的完整检查。
- 任务结束：可复用的规则写 `docs/pitfalls.md`，决策写 `docs/adr/`，日志写 `tasks/<日期>-<简述>/journal.md`。

## 相关文档

- [领域词表](CONTEXT.md)
- [架构说明](docs/architecture.md)
- [命令说明](docs/commands.md)
- [易错点](docs/pitfalls.md)
- [缺陷基线](docs/defect-baseline.md)（可选；每种语言一节由项目自己填，空着则审查的 4b 不生效）
- [项目画像](docs/project-profile.md)
- [发布手册](docs/release.md)
- [事故复盘模板](tasks/_template/postmortem.md)
- [安全审查 skill](skills/security-review/SKILL.md)
- [决策记录](docs/adr/README.md)
- [任务分级](docs/agents/任务分级.md)
- [架构师角色](docs/agents/架构师.md)
- [执行者角色](docs/agents/执行者.md)
- [验证者角色](docs/agents/验证者.md)
- [用户路径走查 skill](skills/user-walkthrough/SKILL.md)
