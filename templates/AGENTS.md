# Agent Instructions — {{PROJECT_NAME}}

## Project Map

- `src/`: 源代码。
- `CONTEXT.md`: 领域词表。命名和描述一律用这里的词。
- `docs/`: 项目知识和规则。
- `docs/adr/`: 决策记录（为什么这么做）。
- `docs/agents/`: 角色提示词和流程细则。
- `docs/project-profile.md`: 项目画像四键（online_service / existing_data / auth / public_release）；默认全 no，改画像走 T2 独立审查。
- `docs/release.md`: 发布手册（版本 / changelog / 灰度 / 回滚 / 观察项 / 分支保护指引）。
- `tasks/`: 任务目录和交接记录（含事故复盘 `postmortem.md`）。
- `skills/`: 可复用流程（含 `skills/security-review/SKILL.md`）。
- `.github/workflows/gates.yml`: CI 示例（闸门全量 + 受影响集；分支保护把它设为 required check）。

## Required Reading

- 任何任务开始前：`docs/agents/任务分级.md`，然后按格式声明档位。
- 修改前：`docs/architecture.md`。
- 改行为前：`docs/commands.md`。
- 写代码时：用 `CONTEXT.md` 的词；术语冲突当场指出并更新它。
- 复杂任务：当前 `tasks/<日期>-<简述>/` 下的 prd.md / plan.md / journal.md。
- 修 bug：`skills/bug-fix/SKILL.md`。
- 写测试：`skills/tdd/SKILL.md`。
- 重构：`skills/refactor/SKILL.md`（先造行为安全网；行为一变就不是重构）。**批量机械改动**（同一个替换要落到很多处）也走这份：审查对象是元组清单或脚本 + 副本演练，不是 diff。
- 提交前审查：`skills/pre-review/SKILL.md`（T2 / T3 必须派**独立子 agent** 执行）。
- 真实用户路径走查：`skills/user-walkthrough/SKILL.md`（T0 豁免 / T1 实现者自走 / T2 审查者走（起不了界面按降级路径核对执行者证据并写明来源）/ T3 或面向用户交付派 `docs/agents/验证者.md` 的独立验证者）。
- 处理审查意见：`skills/receiving-review/SKILL.md`（每条发现落到「改 / 不改+理由 / 不接受+反证」）。
- 外部一手事实挡住决策时：`skills/research/SKILL.md`（派后台子 agent，只认官方文档 / 源码 / 规范，落一份带引用的 md）。
- 长期项目的定期走查：`skills/self-audit/SKILL.md`（T3 任务结束 / 每 10 个任务 / 用户说「查一下」时做，逐条实跑活文档）。
- 全仓代码质量审计：`skills/repo-audit/SKILL.md`（T3 结束 / 每 10 个任务 / 用户说「查质量」；与 self-audit 同一窗口时**分两轮**跑）。
- 条件层：任何任务开始前读 `docs/project-profile.md`（没有画像文件时只走核心层，并提示补画像，老项目不拦截）；动登录 / 权限 / 支付 / 密钥时读 `skills/security-review/SKILL.md`；要发版 / 对外发布时读 `docs/release.md`；事故复盘用 `tasks/_template/postmortem.md`。

## Commands

- Install: `<填写>`
- Test: `<填写>`
- Lint: `<填写>`
- Typecheck: `<填写>`
- Build: `<填写>`
- Dev: `<填写>`
- Dependency audit: `<填写>`（如 `npm audit` / `pip-audit` / `cargo audit`）

## 验证与重跑

- 验证失败先**只重跑失败项**并分类：真回归 / 抖动 / 环境问题——不要一看到红就重跑整轮。
- 中间迭代只跑**受影响集**；**全量只在收尾跑一次**。
- **全量重跑预算上限 2 次**：第 2 次仍失败必须停下来汇报并换策略（缩小范围、排查环境、修测试或升级给人），**禁止默默循环整轮重跑**。
- 验证命令按 `docs/commands.md` 声明的四种跑法（受影响集 / 单套 / 全量 / 并行）及预期时长执行；项目没声明的，在 `plan` 阶段先补齐再实施。
- `plan.md` 的「验证预算」（T2 / T3 必填；T0 / T1 可声明不适用）写清预估全量时长、并行方式、时间上限；超预算须升级汇报。局部 / UI 改动默认 T2 + 受影响集；选 T3 全量须在计划写理由。
- 抖动**不许改阈值放水**：登记进 `journal.md` 的「抖动登记」，登记且单跑通过才可放行。

## 条件层：核心 / 画像 / 触发

- **核心层永远查，不许声明不适用**：证据先于断言、闸门绿才提交、不丢代码和数据、journal 记实际结果。
- **画像层**（`docs/project-profile.md`，四键封闭，不许新增第五键）：
  - `online_service` / `public_release` 为 yes → plan 必填「发布影响」「非功能预算」；journal 必填「发布记录」（是否发布；已发布必须有版本 / 时间 / 冒烟结果 / 观察窗口）。
  - `existing_data` 为 yes → plan 必填「数据影响」（迁移方式 expand-contract / 备份与恢复演练）。
  - `auth` 为 yes → journal「安全审查」必须明确是否触发并给依据 / 结论；改动 auth / 登录 / 权限 / 支付 / 密钥源路径按 `skills/security-review/SKILL.md` 做四项检查（越权 / 注入 / 密钥落盘 / 日志泄密）。
- **触发层**：动表结构 / 迁移 →「数据影响」必填且写 expand-contract；动登录 / 权限 / 支付 → 安全审查结论必须为通过；要发版 → 发布记录；新增依赖 → journal「依赖登记」写来源 + 用途（改 lockfile 时闸门核对该节）。
- 条件字段不适用写「不适用 + 理由」，不要删节；审查者可以质疑并要求补证据。误报在画像 / plan 的 `## 豁免` 写 项 / 理由 / 到期复查（YYYY-MM-DD），过期闸门重新警告 / 按必填拦截，不许永久豁免。
- 画像漂移只警告不拦截（迁移目录、部署配置、lockfile、登录相关依赖与画像不符）；`docs/project-profile.md` 缺键 / 非法值才拦。
- **敏感路径自动升级审查（不看作者声明）**：auth / 支付 / 登录 / 权限 / 密钥路径、CI 配置（`.github/workflows/` 等）、闸门文件（`scripts/check-gates.*`、`.githooks/`、`gate.conf`）、画像文件（`docs/project-profile.md`）的改动必须属于一个 T2 / T3 任务、在「相关文件」列出且有非空 `review.md`；画像改动还须在 `## 变更记录` 留一行。**agent 不能改管自己的规则。**
- **无 CI 配置时**：journal 的 `## CI 兜底` 必须写「无 CI 兜底」+ 理由 / 本地替代命令；有 `.github/workflows/gates.yml` 等 CI 配置就写路径（分支保护设 required check、禁强推，见 `docs/release.md`）。
- **事故复盘**：每次事故在任务目录写 `postmortem.md`（时间线 / 影响 / 根因 / 为什么闸门没逮住 / 补什么新检查），且必须产出一条新闸门或新测试套件。

## 编码规范

<!-- Standards 轴（skills/pre-review/SKILL.md）的「硬违规」只能引用写在这里的东西。
     这一节留空，审查就只剩坏味道和缺陷基线（判断题），报不出硬违规。
     填这个仓库实际的约定，不要抄通用建议。 -->

- **命名**：`<文件 / 组件 / 函数 / 变量 / 常量 各用什么形式>`
- **目录与文件组织**：`<新文件放哪、什么算一个模块>`
- **错误处理**：`<抛还是返回、错误类型怎么定义、日志怎么打>`
- **输入校验**：`<哪些输入必须在服务端再校验一次——前端送来的东西一律不信任>`
- **密钥**：`<哪些密钥绝不能进客户端代码、绝不能提交>`
- **依赖**：`<能不能加新依赖、加了要走什么流程>`
- **测试**：`<放哪、怎么命名、什么算好测试>`
- **禁止**：`<这个仓库明确不要的做法>`

<!-- 接口层面的约定（URL 命名 / HTTP 方法 / 状态码 / 错误响应结构 / 版本 / 分页）
     写在 docs/architecture.md 的「接口契约 → 横切约定」，不在这里重复。 -->

## 协调者与派发

- **派发深度上限**：**协调者 = 主线程**，是唯一有派发权的角色：负责派发子 agent、决定合并顺序、落盘 `journal.md`。被派发的子 agent（执行者 / 审查者 / 验证者 / research）**不得再派发子 agent**，不得继续向下派发；需要协助时报告协调者，由协调者派发。派发深度最多一层。
- **并行切片独立 worktree（仅 T2 / T3 并行切片）**：协调者派发前为每个并行切片建独立 Git worktree + 分支，路径固定在仓库外同级目录 `../<项目名>-worktrees/<切片名>`（不建在仓库内，避免扫描与 `git status` 污染）；执行者在各自 worktree 内实施。T1 与串行任务不建，主目录直接改。
- 合并顺序由协调者定：逐个合并回主分支，每合并一个跑相关闸门，全部合并后跑全量闸门。任务完结（合并完成或切片 cancelled）必须删 worktree 与对应分支，不留残留；`journal.md` 收尾记录清理结果（`git worktree list` 只剩主目录）。取消切片直接删其 worktree + 分支，主目录零痕迹，并在 journal 记取消原因。
- 切片文件范围静态检查与 worktree 互补：静态检查事前拦非 `shared:` 重叠，worktree 提供物理隔离；`shared:` 文件合并时串行处理，冲突由协调者裁决并记 journal。
- 边界：worktree **不是沙箱**——端口、本地数据库、未入库文件（`.env` 等）不隔离；派发时协调者须向每个切片交代端口与本地配置；依赖目录不共享时注意磁盘与安装成本。

## Working Rules

- 先只读分析，再动手。不要把分析和实现混在一轮里。
- 在只读分析末尾声明档位（一行）。**T0 / T1 是通知**——发完继续做，不等人回；**T2 / T3 的计划等你批准**（见 `docs/agents/任务分级.md` 的「人检查点与独立审查」），批准即授权这个规模，不再单独确认档位。
- 计划保存到 `tasks/<日期>-<简述>/plan.md`（日期用当天 `YYYY-MM-DD`，简述用简短英文，如 `todo-title-search`）。
  计划包含：目标、涉及文件、实施步骤、验证命令、测试 seam、预估 diff 范围；新格式 plan 从 T1 起填 `rev` 与修订记录，T2 / T3 还要填 `target_delivery` / `target_verification`、`confidence`（最弱假设 + 证据引用）、验收-证据映射表。**只有 T0 可以不落盘**；T1 / T2 / T3 都要落——实施由执行者子 agent 做，它只认 `plan.md`，对话里的计划传不过去。
- **派执行者子 agent 实施（T1 / T2 / T3）**：写计划的人不实施。由**架构师**（写计划的那个角色）派一个**全新的子 agent** 按 `docs/agents/执行者.md` 实施，输入只给 `plan.md` + `prd.md`（T1 不要求 prd，没有就不给）+ 规范文件（`AGENTS.md`、`docs/architecture.md`、`docs/commands.md`、`CONTEXT.md`、`docs/pitfalls.md`），**不给规划过程的对话**——给了，它继承规划时的结论，`plan.md` 就约束不住实施。子 agent 报的「已完成」由主线程重跑关键命令复核，不能直接采信。T0 免检：不写计划，也就没有可派的东西。
- 保持 diff 最小，不重构无关代码。**（只能靠人看：机器不查 diff 里有没有顺手重构）**
- **有意的简化留天花板**：暂时只支持一种情况、先跳过某个边界时，注释写 `shortcut: <天花板>, <升级触发>`（例：`shortcut: 只支持 ASCII 键, 一旦出现非 ASCII 键就改实现`）。没有升级触发的标记提交时会被拦；`bash scripts/check-gates.sh --debt` 列出全部账本。
- 不引入新依赖，除非先说明理由并等待确认。**（只能靠人看：闸门不解析依赖清单）**
- 不修改 `.env`、生产配置、生成文件。**（只能靠人看；`[DEBUG-` 与架构漂移那类才有机器检查）**
- **不可逆的外部动作一律先报告、等确认**，不管档位多低：部署到生产、花钱、删改数据、改权限与密钥、隐私数据的读写与对外传输、会改变第三方状态的对外请求、申请新账号或新服务。
- 需求不清楚时先问，不要猜——但**可查证的事实自己查**：读代码、读文档、跑一条命令能得到答案的，不要拿来问。确实要人拍的板，**一次问完**（最多 3 条），不要边做边问。
- 每完成一个逻辑步骤后运行验证命令，不接受「应该可以」——必须实际运行。**跑不了 = 失败或阻塞**：命令不存在、环境起不来、工具不可用，都算没通过；写成「跳过」然后继续，等于把失败记成通过。
- **一次性产物默认不落项目内**：一次性脚本、演练副本、批量应用器一律放系统临时目录（`${TMPDIR:-/tmp}`，Windows 上是 `%TEMP%`）下的本任务目录 `${TMPDIR:-/tmp}/<项目名>/<任务目录名>/work/`（与 `tasks/` 下同名，两边对得上）。收尾（journal 写完后）删 `work/`——它们唯一的用途是再跑一遍，应用器按行号硬改、源码一变就跑歪，留着是风险；任务阻塞时保留，路径写进 journal 的「## 遇到的问题」。操作系统只保证最终会清、不保证什么时候，所以不靠它。**项目可以在下面的「## 项目约定」里覆盖这条**（例如沿用仓内忽略的 `work/`）：覆盖后以项目约定为准，`docs/agents/执行者.md`、`tasks/README.md`、`skills/pre-review/SKILL.md`、`skills/refactor/SKILL.md` 里写的系统临时目录也按覆盖后的位置执行——它们是 mechanism 文件，手改会被同步覆盖，所以裁决只写在这里。
- **`evidence/` 不是一次性产物**：截图、测量输出这些要随 `review.md` 一起被下一个人读到的证据，放 `tasks/<日期>-<简述>/evidence/`，**随任务目录一起提交**——放系统临时目录，下一次开工或换台机器就必然打不开。优先写测量值和取数命令（文本、体积小）；截图只留关键帧，在 `review.md` 里引用时写**仓内相对路径**，不写绝对路径。它不参与收尾清理；任务归档时随任务目录一起走。
- **批准之后只可加强**：`plan.md` 里的验证命令和验收标准，批准后只能加、不能删或放宽。真要放宽，说明原因并重新走一次批准——静默改弱的计划等于绕过那个检查点。
- 如有失败，先解释原因再修复，不要绕过问题。
- 修 bug 时：进入根因假设前，必须有一条已经实跑过、能对这个 bug 变红的命令（`skills/bug-fix/SKILL.md` 闸门 A）。
- 写测试前：先把要测的 seam 写进 `plan.md` 的「## 测试 Seam」一节（T1 写完即继续；**T0 不建 plan**，seam 一行写在回复里；T2 / T3 随 plan 一次批准）。没写下来、或与 `plan.md` 不符的，停下来问。
- 调试日志统一加 `[DEBUG-xxxx]` 前缀，提交前 grep 清干净。要保留谈论这个标记的脚本，把 `# gate-b: mentions-marker` 写成文件第一行（首行是 shebang 的可执行脚本写在第二行，行尾不许多余空白）——闸门 B 视为有意谈论，整文件豁免。
- 提交前闸门是**自动**的：`.githooks/pre-commit` 会跑 `scripts/check-gates.sh --staged --incremental`（只重跑受本次改动影响的项；缓存位于 `.git/gate-cache/`，不进仓库；merge 走 `--staged` 全量，push 前走工作区全量自查但跳过 `--staged` 专属的 `scale` / `review_by_scope`），检查 `[DEBUG-` 残留、`docs/architecture.md` 的模块表与实际目录是否对得上、**文档里写的相对路径是否真实存在**、**ADR 的 `Superseded-By` / `Supersedes` 是否互指**、`plan.md` 顶部 gate 头块里的档位/类型、闸门 A 字段、`journal.md` 的章节与验证结果、**journal 走查形式**（新格式头块的 `walkthrough:` 值域与必填字段、`failed` 不许 `DONE` / `DONE_WITH_CONCERNS`、结论与值一致；旧格式无此键豁免）、切片文件头块与正文里的字段（含 cancelled 取消原因、文件范围格式与切片间重叠、completed 时的 delivery）、**T2 / T3 的 `review.md` 是否存在且填全**；plan 的 target 双轴 / confidence / rev 与修订记录 / 验收-证据映射表；journal 的 delivery / verification / blocked_reason / 恢复条件 / 下一步分级与去向；旧格式（无新键）按旧格式豁免。条件层：`docs/project-profile.md` 四键校验（缺键 / 非法值拦）；T2 / T3 新格式 plan 的「发布影响」「数据影响」「非功能预算」「并行评估」按画像 / 触发检查必填与「不适用 + 理由」（`conditional_process:` 键为豁免标记）；新格式 journal 的「发布记录」「依赖登记」「安全审查」「CI 兜底」与已发布必须有冒烟结果、lockfile 变化对应依赖登记、无 CI 须声明兜底；敏感路径改动必须属于已有非空 `review.md` 的 T2 / T3 任务（`sensitive` 项）；画像漂移警告只提示不拦截；`postmortem.md` 五节非空且必须写新检查。旧 plan / journal 没有 `conditional_process:` 键时按旧格式豁免。被拦下就按提示补内容，**不要**用 `git commit --no-verify` 绕过。钩子跑的是**工作区**的 `scripts/check-gates.sh`，所以它开工前先按**字节哈希**核对 `scripts/check-gates.sh`、`scripts/check-gates.awk`、`.githooks/pre-commit`、`.githooks/pre-merge-commit`、`.githooks/pre-push` 五个文件的工作区版本与索引是否一致（用 `git diff` 判会被 `assume-unchanged` / `skip-worktree` 骗过去），不一致就拒绝提交。
- `git merge` **不调用** pre-commit，走的是 `.githooks/pre-merge-commit`（同一个检查）。`cherry-pick` / `rebase` / `am` 没有任何钩子入口，所以 `.githooks/pre-push` 会在 `git push` 前补跑一次**全量**自查——还有一条违规没清掉就推不上去。**但 `scale`（规模低报）与 `review_by_scope`（审查归属）是 `--staged` 专属，工作区全量 / `pre-push` 会跳过它们**，绕过 `pre-commit` 后这两项没有本地兜底，靠目标项目 CI 或人工审查（已知局限）。那三种操作之后也可以自己跑一次 `bash scripts/check-gates.sh`。`review.md` 有两道要求：提交碰到该任务目录时查整份裁决单；**只改代码的提交**里如果碰到了某个 T2 / T3 任务 `plan.md` 的「相关文件」，这个任务还没有非空的 `review.md` 就要拦。也就是说「先提交代码、后补审查」现在过不去——审查必须发生在代码进主干之前。手动全量检查：`bash scripts/check-gates.sh`。Windows 的 PowerShell 里 `bash` 可能是 WSL 的桩（报错是一串 `?`），改用 Git 自带的 `sh scripts/check-gates.sh`；Ubuntu 上不要用 `sh`（那是 dash，跑不了 bash 脚本）。
- 闸门每次运行末尾打印每项耗时 / 上限 / 占比（跳过项标 `skipped` 与原因）。单项上限与总预算写在根目录 `gate.conf`（整数秒；默认值是保守下限），按自己跑出来的耗时表手动校准；达到上限 80% 会提示，但闸门**不会自动改写** `gate.conf`。超时视为没查完、按拦截处理并退出码 3；配置写错（`0` / 小数 / 未知键 / 重复键）退出码 2。`--staged` 从索引读配置（未暂存的配置改动不生效），全量从工作区读；文件不存在用内置默认。macOS 自带 bash 3.2 / BSD `date` 下耗时与 80% 判定退化成整秒；setup 命令（write-tree / gate_fp / tasks 状态等）中途无法打断，超过总预算在收尾前按 exit 3 拦截。`.gitignore` / `.gitattributes` 变更会重跑 gate_b / debt / links / architecture；拿不准时自动退回全量。
- 动手前先确认钩子真的挂上了：`git config core.hooksPath` 要输出 `.githooks`。这个设置在 `.git/config` 里，**clone 之后不会跟着来**——丢了钩子就不跑，闸门静默失效。手动跑 `bash scripts/check-gates.sh` 时，`core.hooksPath` 不对会打一条 `[!]` 提示；配置对但 `.githooks/` 下的钩子在工作区或索引里缺失、或在索引里不是可执行文件（100755），全量自查会直接判失败。钩子丢了通常也就不会去跑自查，所以这一条仍要靠你动手前确认。是空的话跑一次 `git config core.hooksPath .githooks`。
- **闸门拦不住什么**（这些只能靠人 / CI，别以为钩子绿了就没问题）：`--no-verify`、本地 `core.hooksPath` 改掉、`write-tree` + `commit-tree` 这类直接写对象的管道、绕过分支保护强推、`cherry-pick` / `rebase` / `am`（无钩子入口，靠 `pre-push` 在推送时补查常规项；`scale` / `review_by_scope` 是 `--staged` 专属、`pre-push` 跳过，且推一个没检出的分支时它查的不是那个分支）、`tasks/_archive/` 下的任务（归档即视为已完成，不再按「计划范围」要求裁决单）、`相关文件` 里写 glob 的任务（glob 不作归属判据）、UTF-16 编码的源文件（闸门 B 按字节扫，UTF-16 的 `[DEBUG-` 不连续）、刻意伪装的标记（全角字母 `[ＤEBUG-]`、花式连字符 `[DEBUG－]` / 软连字符 / U+2212——闸门只认 ASCII 写法与「夹了零宽 / 控制字符」的写法，映射表按设计不做）、`# gate-b: mentions-marker` 声明的滥用（首行声明 = 整文件豁免，声明是否站得住机器不判，靠人或 CI 审）、文档里不带 `/` 的引用（`` `important.md` `` 这种，闸门不查——模板自己的示例名会让每个新项目一生成就红）、路径本身含 `:数字:` 且标记写在文件名里的极端情形；**语义权限改动**（把 `isAdmin` 判断写反、去掉 owner 过滤、权限默认放行等非显式路径改变）与**安全审查质量**机器判不了，只认显式敏感路径并靠审查者按 `skills/security-review/SKILL.md` 查；**画像漂移信号**是限深启发式扫描（迁移目录 / 部署配置 / lockfile / 登录依赖），不是穷举；**豁免理由是否站得住、依赖登记是否覆盖全部间接依赖、发布观察窗口是否真的盯了**也靠审查者，闸门只验理由非空、到期日期未过、对应依赖名已登记、发布字段齐全。另外两种是**本地就能关掉闸门**的：改/删 `.githooks/` 下的钩子（git 找不到钩子会静默跳过），以及给闸门文件配 `filter.*.smudge` 与 `clean` 互逆的过滤器（物化内容与 blob 哈希相同，检查器看到的是被改写的那份）。这两类只能靠 CI 兜；缓存伪造 / `--no-verify` 绕过后 `scale` / `review_by_scope` 也只能靠 CI / 人工审查（已知局限）。
- 提交前审查：T0 不审；T1 自己审；**T2 / T3 必须派一个全新的子 agent 审**（只给它 `prd.md`、`plan.md`、diff、相关规范，**不给它会话历史**），产出 `tasks/<日期>-<简述>/review.md`。轮次上限 2，超了升级给人。**派不出独立子 agent（harness 不支持、起不来、模型不可用）时任务停在这一步报告阻塞**，不许主线程自审或让实施者自己写一份顶替——闸门只验这份文件非空，验不了是谁写的。
- **改动影响渲染时（布局 / 样式 / 间距 / 层级 / 交互反馈 / 可见排版），独立审查必须包含视觉复核**：证据（截图路径或测量值）必须进 `review.md`，没留证据的按缺失处理，不按「看起来没问题」放行。谁来拍取决于 harness：审查者能起界面（浏览器 / 无头截图 / 真机）就自己拍；`skills/pre-review` 默认只放行读操作，起不了就由执行者提供截图或测量值 + 起界面命令与视口，审查者核对并在报告里写明**来源是执行者**。只读 diff 判不了「看上去对不对」。
- **真实用户路径走查按档位做**（T0 豁免；T1 实现者自走；T2 审查者走，能起界面 / 运行就自己走，起不了按视觉复核同一套降级路径——执行者按 `skills/user-walkthrough/SKILL.md` 走并交证据 + 启动命令 / 视口 / 测试账号，审查者核对并在 `review.md` 写明来源是审查者实测还是执行者提供；T3 或面向用户交付派 `docs/agents/验证者.md` 的**独立验证者**：全新上下文，只给产品入口、使用说明、`prd.md` 验收标准与测试账号，**不给源码 / plan 实现细节 / diff / 会话历史**）。走查从真实用户入口走主路径与关键分支，每步记操作 / 实际结果 / 证据 / 卡点；证据脱敏后放 `tasks/<任务>/evidence/walkthrough/` 随任务提交，引用仓内相对路径。面向用户的 T2 / T3 切片任务在 `plan.md` 指定最早端到端检查点切片：早期冒烟只走主路径子集并留证据，收尾走查补未走过的分支、不重走未变路径。走不通就打回，**不因单元测试 / 接口全绿放行**；验证者只报告不修 bug。修复后重走完整路径，失败记录保留不覆盖。不适用必须写理由或 CLI / API 等价替代，可被审查者质疑。未通过时 journal 头块 `walkthrough: failed` 不许配 `status: DONE` / `DONE_WITH_CONCERNS`（只许 BLOCKED / NEEDS_CONTEXT 或修好重走）；`rejections:` 仍只数 `review.md` 逐条处理条目，走查打回单独记 journal 走查段的「走查打回次数」。**不要删 journal 头块的 `walkthrough:` 键**——旧格式靠「无此键」豁免，删键是伪装。
- 收到审查意见后按 `skills/receiving-review/SKILL.md` 逐条处理：改 / 不改+理由 / 不接受+反证，**没有第四种**；不能静默跳过任何一条。
- 验证通过后，运行 `git diff` 检查改动范围；审查时审查者贴 `git diff --stat` 做范围对账，逐项标计划内 / 计划外，计划外须有理由或打回。
- 任务结束后：可复用的规则追加到 `docs/pitfalls.md`；符合 ADR 三条准入条件的决策写进 `docs/adr/NNNN-slug.md`。
- 任务结束后：日志写进 `tasks/<日期>-<简述>/journal.md`，内容包括目标、主要提交的 SHA、改动文件清单、验证结果、用户路径走查、验证记录、抖动登记、发布记录、依赖登记、安全审查、CI 兜底、遇到的问题、下次注意什么、涉及的 ADR 编号、下一步、雾区变化、一致性走查、结束状态（新格式另含 `## 发布记录` / `## 依赖登记` / `## 安全审查` / `## CI 兜底` 四节与头块 `conditional_process: yes`；旧 journal 无该键豁免）；新格式模板带 `walkthrough:` / `verification_record:` 以及 `delivery:` / `verification:` / `blocked_reason:` 键，闸门缺节或字段不一致会红；新模板从 T1 起就要 `delivery` / `verification` 双轴与「计划收尾 rev」，T2 / T3 再与 plan 目标对账；旧 journal 无新键按旧格式豁免，不要删新模板的键）。结束状态 / 主要提交 SHA / 被打回次数 / 走查结果 / 双轴状态写进文件顶部的 gate 头块（`status:` / `commit:` / `rejections:` / `walkthrough:` / `delivery:` / `verification:` / `blocked_reason:` / `verification_record:`），闸门只读那里；「下次注意什么」每条要有一行 `去向: docs` / `去向: adr` / `去向: memory` / `去向: journal`；「下一步」每条要有 `分级: 必须/建议` 与 `去向:`（DONE 时「必须」项的去向须是已建真实后续任务目录，不能是 `_template` / `_archive`）。`BLOCKED` / `NEEDS_CONTEXT` 时在头块填 `blocked_reason:` 并在正文写固定行 `恢复条件: ...`；收尾时在「## 结束状态」记下 `plan.md` 的 `rev` 与 worktree 清理结果。
- **验证成本治理的闸门字段**（与走查表头同一套豁免）：`plan.md` 头块有 `verification_budget:` 键时是验证预算新格式——T2 / T3 必须有「## 验证预算」（预估全量时长 / 并行方式 / 时间上限非空，T3 还须非「不适用」的「T3 选档理由」），T0 / T1 可写「不适用」；`journal.md` 头块有 `verification_record:` 键时是验证记录新格式——T2 / T3 必须有「## 验证记录」「## 抖动登记」两节且非空。头块没有对应键的旧 plan / 旧 journal 按旧格式豁免；不要删新模板的键。

## 项目约定

<!-- 覆盖本文件通用规则的唯一入口。写明覆盖了哪一条；没写的条目按上面的通用规则执行。
     不要改 mechanism 文件来表达项目差异——下次同步会覆盖它们。 -->

- <例如：一次性产物落仓内忽略的 `work/`，覆盖 Working Rules 的「一次性产物默认不落项目内」>

## Done Means

- 验收标准已满足。
- **声称完成前的四件事**都做了，或清楚标注未运行（见 `skills/pre-review/SKILL.md` 的「声称完成前」）：跑过相关测试 / 手动走过关键路径 / 跑过 lint 与 typecheck / 要改的文档已改。
- `[DEBUG-` 无残留（提交时 `scripts/check-gates.sh` 会自动验）；**项目内没有一次性脚本或演练副本**——它们从一开始就在系统临时目录（或项目约定的位置），结构上防住，不靠收尾删。收尾删掉了本任务的 `work/`；`review.md` 引用的 `evidence/` 在 `tasks/<日期>-<简述>/evidence/` 里随任务提交，换台机器也打得开。
- 影响渲染的改动：视觉复核证据已进 `review.md`（审查者实测，或执行者提供、审查者核对；写明来源）；没有就是没审。
- **用户路径走查**按档位完成：证据与结论在 `journal.md` 的 `## 用户路径走查`（`walkthrough:` 为 `done` / `na` / `failed`，与结论一致）；T2 的走查结论与来源在 `review.md`；T3 / 面向用户交付的验证者报告在 `tasks/<任务>/evidence/walkthrough/` 随任务提交；失败重走记录保留；未通过不放行、不写 `DONE`。
- diff 已摘要。
- **T2 / T3**：`review.md` 已按 `skills/receiving-review/SKILL.md` 处理完——每条发现都有归类，没有一条被静默跳过，「审查者明确未判断的」已列出。
- **条件层**：画像 / 触发对应的 plan 三段与并行评估已填或写明不适用 + 理由；journal 的发布记录 / 依赖登记 / 安全审查 / CI 兜底齐全且与实际一致（发版写冒烟结果、新增依赖写来源用途、无 CI 写兜底）；事故写了 `postmortem.md` 且产出新闸门或套件。
- 风险和后续工作已列出。
