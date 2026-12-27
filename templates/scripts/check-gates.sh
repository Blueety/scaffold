#!/usr/bin/env bash
# gate-debt: mentions-marker
#
# >>> usage
# 闸门检查器 —— 把「能机器判定的闸门」变成可执行检查。
#
#   scripts/check-gates.sh                 检查全仓库：tasks/ 下在飞的任务 + 全仓库的闸门 B
#                                          （tasks/_archive/ 跳过——见 tasks/README.md 的「归档」）
#   scripts/check-gates.sh --staged        检查索引内容（= 这次提交后的仓库状态；
#                                          任务目录只挑这次改动涉及的，pre-commit 钩子用）
#   scripts/check-gates.sh --staged --incremental
#                                          在 --staged 全量语义上，按缓存只用重跑受本次改动
#                                          影响的检查项（仅供 pre-commit；--incremental 必须
#                                          与 --staged 同用，否则退出码 2）
#   scripts/check-gates.sh tasks/2026-08-04-add-login [...]
#   scripts/check-gates.sh --debt          列出全部 shortcut: 债务标记（只报告，不改代码）
#
# 超时与配置：
#   根目录 gate.conf（纯文本 key=value 整数秒，--staged 从索引读、全量从工作区读；
#   文件不存在用内置默认；未知键/重复键/非法值退出码 2；不 source）。
#   每项检查在独立子进程组里跑，超过单项上限或总预算（limit.total）即终止整个
#   进程组并立即停止后续检查；超时视为「没查完」按拦截处理。上限与总预算来自
#   gate.conf，闸门不会自动改写它；每次运行末尾打印每项耗时/上限/占比，达到
#   80% 给提示。缓存位于 <git-dir>/gate-cache/（不进仓库、不提交、不随 clone
#   或同步走），只有 --staged 通过后原子更新 baseline_tree；全量工作区模式与
#   pre-push 不读不写缓存，pre-merge-commit 走 --staged 全量。
#   毫秒精度在 macOS / BSD date 下退化成整秒（80% 提示按整秒判）；setup 命令
#   没法用单项看门狗打断，超总预算在收尾前按 exit 3 拦截。
#   scale 与 review_by_scope 只在 --staged 跑，全量工作区 / pre-push 跳过
#   （绕过 pre-commit 时靠目标项目 CI / 人工审查，文档已写明这一局限）。
#
# 覆盖：
#   - 闸门 B：非 .md 文件里没有 [DEBUG- 残留（大小写不敏感；.md 是文档，会引用这个约定）。
#              排除 scripts/check-gates.sh 自身、node_modules/、二进制文件；
#              全量模式还排除 .gitignore 命中的本地文件（那是数据不是代码）。
#              唯一豁免（文件级）：第一行精确等于 `# gate-b: mentions-marker`
#              的文件整体不报——由文件自己声明「本文在谈论这个标记」；
#              首行是 shebang 的可执行脚本看第二行。
#   - 债务标记：非 .md 文件的注释里出现 `shortcut:` 时，必须写成
#              `shortcut: <天花板>, <升级触发>`（半角或全角逗号都认）。
#              缺逗号、天花板为空、升级触发为空 → 违规。
#              二进制文件不扫（`git grep -I`）：`Binary file <path> matches`
#              不是一条注释，没有行号也判不了格式，混进来只会让闸门与
#              `--debt` 账本对同一份内容给出相反结论。
#              豁免同闸门 B：首行（shebang 则第二行）精确写 `# gate-debt: mentions-marker`。
#              触发条件是否合理机器判不了，留给 `--debt` 账本和人。
#   机器字段只有一个写法：文件第一行的 `<!-- gate` 头块，块内一行一键 `键: 值`
#   （半角冒号 + 一个空格，键固定 ASCII）。块内写歪（全角冒号、大小写变体、多余文字、
#   不认识的键）一律报违规并给出正确写法；`键:` 后面留空 = 还没填。散文区里写这些
#   字段不再被读取。每类文件只认自己那几个键：
#     plan.md    tier ∈ T0–T3、type ∈ feat / refactor / bug-repro / bug-norepro、
#                target_delivery ∈ undelivered / partial / delivered、
#                target_verification ∈ unchecked / isolated / end_to_end、
#                confidence ∈ speculative / plausible / validated / verified、rev = 正整数、
#                verification_budget ∈ yes（验证预算/选档理由新格式标记；旧 plan 无此键豁免）
#     prd.md     tier（可选）
#     journal.md status ∈ DONE / DONE_WITH_CONCERNS / BLOCKED / NEEDS_CONTEXT、
#                commit（一个 SHA）、rejections（十进制整数）、
#                walkthrough ∈ done / na / failed（空 = 未填；头块有这个键就是新格式）、
#                delivery ∈ undelivered / partial / delivered、
#                verification ∈ unchecked / isolated / end_to_end、
#                blocked_reason ∈ waiting_on / needs_user / cannot_complete、
#                verification_record ∈ yes（验证记录/抖动登记新格式标记；旧 journal 无此键豁免）
#     NN-*.md    type ∈ slice / decision、tier、
#                status ∈ pending / in_progress / completed / cancelled、commit、
#                delivery ∈ undelivered / partial / delivered、
#                verification ∈ unchecked / isolated / end_to_end
#   判注释只认**行首**的 `<!--`：正文/行内代码里出现的 `<!--` 当字面量（文档谈论闸门
#   机制时最自然的写法就是这个形）。行首的注释没闭合时只报这一条真因并跳过该文件的
#   其余检查——以前会把后文整篇吞掉，然后报十条「缺 N 节」。
#   - plan.md：头块里的档位与类型已声明、目标 / 相关文件 / 验证命令非空、步骤表非空、
#              确认清单至少一条且全勾、
#              目标不能写「无」、预估 diff 范围三行不能全空、
#              测试 Seam 四行要么全填要么全空、
#              bug 任务的闸门 A 字段（含 ≥3 条排序假设，数的是 `- **3–5 个排序假设**:`
#              下面列了几条，标签里带不带 `3–5 个` 都认）、bug-norepro 必须声明 T3
#              新格式（带 target_delivery / target_verification / confidence / rev / verification_budget 键之一）：
#                头块有 `verification_budget:` 键（新格式标记）时：T2 / T3 必须有「## 验证预算」
#                且「预估全量时长 / 并行方式 / 时间上限」非空（T0 / T1 可声明不适用），
#                T3 还必须有非「不适用」的「T3 选档理由」；旧 plan 无此键豁免；
#                rev 必填且为整数，rev>1 时「## 修订记录」非空；
#                T2 / T3 必须填 target_delivery / target_verification / confidence，
#                confidence 为 speculative / plausible 时「最弱假设」必填，
#                validated / verified 时「置信度证据」必填；
#                speculative 的第一步须含调研 / 探针，或计划里写明接受风险；
#                T2 / T3 的「## 验收-证据映射表」须存在、每行证据非空、类型合法，
#                「无」行必须带理由。旧 plan（无新键）按旧格式豁免。
#   - prd.md：验收标准非空且有条目；头块里的 tier 填了就必须合法（不强制存在）
#   - journal.md：章节齐全（含雾区变化 / 一致性走查）、头块的 status 合法、验证结果有内容且不写「应该可以」、
#                 改动清单已填且没留模板占位符（src/... 或 <...>）、
#                 status 是 DONE / DONE_WITH_CONCERNS 时头块的 commit 必须回填、
#                 「下次注意什么」每一条都有一行 `去向: docs` / `去向: adr` /
#                 `去向: memory` / `去向: journal`——只判有没有出口，不判内容质量。
#                 「验证结果」的判据是**有证据**：`- TODO`、`- 无`、`- 字段: 无` 一律不算
#                 结果（全过就写表格或带证据的条目，例如 `- npm test: 12 passed`）
#                 新格式（带 delivery / verification / blocked_reason 键之一）：
#                 收尾时 delivery / verification 必填；DONE ⇒ delivered 且 verification≠unchecked；
#                 DONE_WITH_CONCERNS ⇒ partial 或 isolated/unchecked；walkthrough done ⇒ end_to_end；
#                 BLOCKED / NEEDS_CONTEXT ⇒ delivery≠delivered、blocked_reason 必填、正文有
#                 `恢复条件: ...`；「结束状态」必填「计划收尾 rev」整数；「下一步」每条要有
#                 `分级: 必须/建议` 与 `去向:`（DONE 时「必须」项的去向须是已存在的后续
#                 tasks/<目录>，不能是本任务）；旧 journal（无新键）整体豁免。
#   - T2 / T3 且头块有 `verification_record:` 键（新格式）的 journal.md：必须有「## 验证记录」
#     与「## 抖动登记」两节且非空（记录验证成本与抖动处置；抖动不许改阈值放水），
#     头块没有 `verification_record:` 键的存量 journal 按旧格式豁免。
#   - journal.md 的用户路径走查形式（只看形式，不判质量）：
#                 头块有 `walkthrough:` 键（新格式）时必须有第 12 节「## 用户路径走查」；
#                 status 非空（收尾）时 `walkthrough:` 必须填 done / na / failed；
#                 failed 时 status 禁 DONE 与 DONE_WITH_CONCERNS（只许 BLOCKED / NEEDS_CONTEXT）；
#                 按值检查必填字段（done：执行者 / 步骤与结果 / 证据 / 结论 / 走查打回次数，
#                 且结论须为「通过」；failed：执行者 / 步骤与结果 / 证据 / 卡点 / 结论，
#                 且结论须为「未通过」；na：不适用理由或等价替代；走查打回次数为十进制整数）。
#                 头块没有 `walkthrough:` 键的旧 journal 按旧格式整体豁免（不要求第 12 节、
#                 不查走查字段）。`rejections:` 口径不变：仍只数 review.md 逐条处理条目，
#                 走查打回记在走查段的「走查打回次数」。
#   - NN-*.md（切片）：头块的 type / tier / status 合法、优先级（正文 `- **优先级**: P0`）合法、
#                      演示与完成标准非空、文件范围与被谁挡已填、确认清单至少一条且全勾、
#                      status 是 completed 时头块的 commit 必须回填；
#                      决策条目则要求问题 / 结论 / 依据三字段非空。
#                      新格式（带 delivery / verification 键之一）：completed 时 delivery 必须
#                      delivered 且 verification 必填；cancelled 时「取消原因」必填；
#                      文件范围每行一个路径、不许 glob、已有目录须以 / 结尾，`shared:` 为例外；
#                      填了 worktree 须以 `../` 开头且同时填分支（串行留空豁免）。
#   - 同任务跨文件（plan + journal + 切片，新键豁免旧格式）：T2 / T3 新格式 journal 的验证记录与
#     抖动登记段落；plan 双轴目标与 journal 双轴
#     对账（低于目标时已完成状态只能 DONE_WITH_CONCERNS 并写「低于目标原因」）；映射表有
#     「无」行时 journal verification 不许 end_to_end；收尾 rev 与 plan rev 一致；journal
#     delivered 而任一切片 partial / undelivered 拦；前置切片 cancelled 时下游不许 completed；
#     cancelled 切片且 journal delivered 时须在「下一步」说明取消与范围变化（否则降
#     DONE_WITH_CONCERNS）；非 shared 切片文件范围重叠联合拦下（两个 in_progress 额外标
#     动态兜底）；切片填了 worktree 时 journal 收尾须有「worktree 清理」记录。
#   - review.md（裁决单）：任务档位是 T2 / T3、且任务**已经开工**时必须存在——plan.md /
#                          prd.md / 切片里**任何一处**的头块写了 `tier: T2` / `tier: T3` 就算，
#                          不依赖 plan.md 是否存在；三个版本（索引 / HEAD / 工作区）取并集。
#                          （只提交了 prd.md 的计划阶段还不要求，那时候还没东西可审）
#                          章节齐全、固定点 / 审查者 / 给了它什么 / 轮次 / 结论都已填、
#                          审查者原文非空、逐条处理表非空、「审查者明确未判断的」不许留空
#   - 文档内相对引用：根目录 md、docs/、skills/、tasks/README.md 里用反引号或
#                      markdown 链接写下的相对路径必须存在（围栏代码块、带占位符的
#                      示例不算）。**不带 `/` 的引用不查**（`NOTHERE.md`、`0001-slug.md`）
#                      ——文档里这种名字绝大多数是示例或简称，模板自己的示例名会被
#                      误判，新项目一生成就红。其他位置的 md 不查——第三方目录里的
#                      README 是别人的文档，扫进来只会误报；tasks/ 其余部分是快照。
#                      --staged 时文档内容取索引，但引用目标的存在性回工作区判
#                      （产物在 .gitignore 里，索引物化树里没有）。
#   - docs/adr/*.md：文件里出现的任何 `ADR-NNNN` 引用都要有对应文件（其它文档里的
#                引用不查）；`Superseded-By` 与 `Supersedes` 必须互指；写了
#                Superseded-By 就不能还是 `Status: accepted`
#   - 活文档里不许写死 fixture 的断言项数（会漂）：同一行既有 `fixtures/*.sh` 又有
#                `N 项` 就报。真实项数只有跑完 fixture 才知道，所以规矩是「文档里
#                只写时长与覆盖范围」。
#   - 决策锚点（只提示，不影响退出码）：代码里的 `# 决策: ADR-NNNN` 注释，
#                指向不存在的 ADR 或没写目标时打一条 [!]。
#   - 架构：docs/architecture.md 的模块表 vs 实际模块目录（双向，模块根默认 src）。
#          表里全是宽声明（模块根本身或它的祖先）时，全量自查会提示一句：新增子目录不会被检查。
#          模块目录 = 模块根下**非空**的直接子目录（全量模式含还没 git add 的；--staged
#          取索引物化树，未跟踪目录不可见），点目录和被
#          .gitignore 命中的除外；空目录不算——git 不跟踪空目录，声明它反而会卡住提交。
#          模块根本身不查存在性（空目录进不了 git，clone 之后它会消失）
#
#   - 只改代码的提交（--staged）：如果这次动的文件出现在某个 T2/T3 任务 plan.md 的
#          「相关文件」里，而那个任务还没有非空的 review.md，拦下——这是「先提交代码、
#          后补审查」的入口。计划、prd、切片与裁决单都取 HEAD ∪ 索引 ∪ 工作区 的并集。
#   - 任务目录里的文件名：只认 plan / prd / journal / review 与 NN-*.md（NN 1–2 位）；
#          三位以上数字开头的按笔记算（只提示），其余报错——否则整份文件静默免检。
#   - 索引物化可信性（仅 --staged）：物化后核对「每个索引文件都在、内容哈希等于 blob」。
#          checkout-index 会跳过 skip-worktree、也会套 smudge 过滤器——两种情况下检查器
#          看到的都不是要提交的东西（任务整个消失 / 被洗白的 plan），一律中止（exit 2）。
#   - 规模底线（仅 --staged）：任务在模块根下**累计**改动的文件数 ≥ 4 时，必须有任务目录
#          声明 T2/T3。累计从 plan.md 进入历史的那次提交之前算起——按单次提交算的话，
#          把 T2 的活拆成两次提交就能溜过去。只查低报：T0 / T1 的档位声明不再等人确认，
#          这条是它的机械底线。只数模块根下的文件（文档、tasks/ 不计），阈值对齐 6 条信号。
#
#   - 条件层（更新器 current）：docs/project-profile.md 四键（online_service / existing_data /
#     auth / public_release，值只认 yes / no，缺键 / 非法值拦；`## 变更记录` 须有内容）。
#     文件缺失时 profile 项只提示补画像、不拦截（旧项目只查核心层）。漂移扫描（迁移目录 /
#     部署配置 / lockfile / 登录依赖）只输出 [!] 警告；误报在画像 `## 豁免` 写 项 / 理由 /
#     到期复查 YYYY-MM-DD，过期重新警告。plan.md / journal.md 头块有 `conditional_process: yes`
#     且画像存在时：T2 / T3 plan 的「发布影响」「数据影响」「非功能预算」「并行评估」按画像与
#     触发检查必填或「不适用 + 理由」（串行切片须写理由；豁免过期无效）；新格式 journal 的
#     「发布记录」（已发布必须有冒烟结果）、「依赖登记」（lockfile 变化对应来源 + 用途）、
#     「安全审查」（auth 敏感路径触发时结论必须通过）、「CI 兜底」（无 CI 配置须声明）检查。
#     旧 plan / journal 无该键时整体豁免。首次提交（尚无 HEAD）不触发敏感路径升级。
#   - 敏感路径（仅 --staged，sensitive 项）：auth / 登录 / 会话 / 权限 / 支付 / 密钥路径、
#     CI 配置（.github/workflows/ 等）、闸门文件（scripts/check-gates.* / .githooks/ /
#     gate.conf）与 docs/project-profile.md 的改动，必须属于一个 T2 / T3
#     任务（plan「相关文件」写明）且已有非空 review.md；画像修改还须在 diff 里给 `## 变更记录`
#     加一行（新增含 `|` 的行）。不看作者声明的档位。语义权限改动机器判不了，靠审查者。
#   - postmortem.md（任务目录下可出现）：时间线 / 影响 / 根因 / 为什么闸门没逮住 / 补什么新检查
#     五节必须有实质内容，且补什么新检查不能写「无」。
#
# 不覆盖（判断性内容，留在 skills/ 里由人确认）：
#   双轴不合并、走查质量（内容是否真的走过、证据是否充分）、一次性产物是否按生效口径摆放、命令是否真跑过、
#   档位**高报**（声明得比实际大），以及 6 条信号里的跨模块 / 动公开接口 /
#   行为变化 / 不可逆性四条——只有文件数一条两侧都查：≥ 4 必须在 T2/T3。
#   置信度定级是否诚实、worktree 是否真的隔离/清理、共享文件合并是否串行，机器也验不了。
#   **任务是否真的收尾了**（journal.md 在提交之后才写，机器判断不了「这个任务结束了没有」）。
#
# 退出码：0 = 通过，1 = 有违规，2 = 用法/环境/配置错误，3 = 超时或总预算没查完（按拦截处理）。
#
# 兼容性：**bash 3.2 起**。数组是本文件的基础设施，所以 dash 一类的 POSIX sh 跑不了；
# macOS 的 /bin/sh 是 bash 3.2 的 POSIX 模式，可以跑，但那种模式**没有进程替换**
# （`< <(cmd)` 会让整个文件解析失败，一条检查都跑不到）——按行读命令输出一律走
# 文件顶部定义的 `feed`。
# <<< usage

set -u

# 忽略 SIGPIPE。钩子是被 git 直接执行的：`git commit 2>&1 | head -1` 这类写法会让
# 读端提前退出，脚本写到第二行就吃 SIGPIPE，死在半路——实测 git 会**照常提交**
# （exit 0，闸门等于没跑）。把 SIGPIPE 改成写失败，脚本就能跑完并正常返回 1。
trap '' PIPE

violations=0

# 条件层（画像 / 触发 / 敏感路径）的状态。--_gate-item worker 是新进程，顶层初始化会重跑。
TODAY="$(date +%Y-%m-%d 2>/dev/null || true)"
PROFILE_EXISTS=0; PROFILE_ONLINE=no; PROFILE_DATA=no; PROFILE_AUTH=no; PROFILE_RELEASE=no
TRIG_DATA=0; TRIG_RELEASE=0; TRIG_AUTH=0; TRIG_NONFUNC=0
LOCKFILE_CHANGED=0; ADDED_DEPS=""; HAS_CI=1

# 闸门 B 的文件级豁免声明。只有这一种写法（ASCII、行尾不许多余空白）：
# 声明在允许写注释的位置的第一行——首行是 shebang 的脚本看第二行。
GATE_B_DECL='# gate-b: mentions-marker'
# 债务标记的豁免声明，规则同上：首行（shebang 则第二行）精确等于这行。
DEBT_DECL='# gate-debt: mentions-marker'
# 行尾 CR。判定必须与平台无关：MSYS 的工具在文本模式下替我们吞掉 CR，
# Linux / macOS 不吞。
CR=$'\r'

fail() { printf '  [x] %s\n' "$*"; violations=$((violations + 1)); }

# POSIX 的 sh 没有进程替换。macOS 的 /bin/sh 是 bash 3.2 的 POSIX 模式，脚本里写
# `done < <(cmd)` 会让**整个文件解析失败**（syntax error near unexpected token `<`），
# 一条检查都跑不到。所以「按行读某个命令的输出」一律改成先落盘再重定向：
#
#     while IFS= read -r x; do ...; done < "$(cmd | feed)"
#
# feed 把 stdin 写进临时文件并打印路径；循环体仍跑在当前 shell（变量不丢），
# 与进程替换语义相同。
#
# 临时目录在**顶层**建好、顶层注册 EXIT trap：feed 自己跑在 `$(...)` 子 shell 里，
# 在那里 mktemp -d 或注册 trap 都只作用于子 shell —— 目录会漏，trap 永远不执行。
# 命令替换的子 shell 不会触发 EXIT trap（实测），所以这一份在脚本结束时才删。
GATES_TMP="$(mktemp -d "${TMPDIR:-/tmp}/gates.XXXXXX")" || {
    printf '  [x] 无法创建临时目录（mktemp -d 失败）\n' >&2
    exit 2
}
trap 'rm -rf "$GATES_TMP"' EXIT

feed() {
    _feed_file="$(mktemp "$GATES_TMP/feed.XXXXXX")" || exit 2
    cat > "$_feed_file"
    printf '%s\n' "$_feed_file"
}

# 提示，不是失败：计入输出，不影响退出码。用于「检查器当前覆盖不到」这类
# 需要人知道、但项目现状本身没错的情况。
note() { printf '  [!] %s\n' "$*"; }

# ---------------------------------------------------------------- 配置 / 计时 / 进程组
#
# 下面这些是闸门 B（增量 + 超时）的基础设施。分发脚本必须保持 bash 3.2 兼容：
# 不用关联数组、不用 ${var,,}、不用进程替换；配置也绝不用 source 执行。

SELF="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/$(basename "$0")"
if [ -n "${BASH:-}" ]; then SH_BIN="$BASH"; else SH_BIN="/bin/sh"; fi

# 每项检查的固定顺序（耗时表按这个顺序打印，没跑到的项标 skipped）。
IT_NAMES=(prepare hooks gate_b debt architecture profile links adr doc_counts anchors task_files scale review_by_scope sensitive)
IT_STATUS=()
IT_ELAPSED=()
IT_LIMIT=()
IT_USED_LIMIT=()
IT_SOURCE=()
IT_REASON=()

TIMED_OUT=0
TIMEOUT_ITEM=""
TIMEOUT_ELAPSED_MS=0
TIMEOUT_LIMIT_S=0
TIMEOUT_SOURCE=""
TIMEOUT_IS_TOTAL=0
TOTAL_START_MS=0
TOTAL_LIMIT_S=300
TOTAL_LIMIT_SOURCE="内置默认: limit.total"
LAST_ITEM_RC=0

# 可移植毫秒时钟：EPOCHREALTIME（bash 5+）→ date +%N（GNU，验纯数字）→ date +%s。
now_ms() {
    local t s f n
    if [ -n "${EPOCHREALTIME:-}" ]; then
        t="${EPOCHREALTIME/,/.}"
        case "$t" in
            *.*) s="${t%%.*}"; f="${t#*.}" ;;
            *) s="$t"; f="000" ;;
        esac
        case "$s" in
            ''|*[!0-9]*) ;;
            *)
                case "$f" in
                    ''|*[!0-9]*) ;;
                    *)
                        f="${f}000"
                        printf '%d' $(( 10#$s * 1000 + 10#${f:0:3} ))
                        return 0
                        ;;
                esac
                ;;
        esac
    fi
    n="$(date +%N 2>/dev/null)"
    case "$n" in
        ''|*[!0-9]*) ;;
        *)
            s="$(date +%s 2>/dev/null)"
            case "$s" in
                ''|*[!0-9]*) ;;
                *)
                    n="${n}000"
                    printf '%d' $(( 10#$s * 1000 + 10#${n:0:3} ))
                    return 0
                    ;;
            esac
            ;;
    esac
    s="$(date +%s 2>/dev/null)"
    case "$s" in ''|*[!0-9]*) s=0 ;; esac
    printf '%d' $(( 10#$s * 1000 ))
}

fmt_sec() { # 毫秒 → X.XX
    local ms="$1"
    printf '%d.%02d' "$(( ms / 1000 ))" "$(( (ms % 1000) / 10 ))"
}

ratio_pct() { # 毫秒 上限秒
    local ms="$1" sec="$2" den=$(( $2 * 1000 ))
    [ "$den" -gt 0 ] || den=1
    printf '%d' $(( ms * 100 / den ))
}

# 缓存/派生表里的路径字段转义：反斜杠、制表符、换行、回车。
escape_field() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//$'\t'/\\t}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/\\r}"
    printf '%s' "$s"
}

unescape_field() {
    printf '%b' "$1"
}

trim_ws() {
    local _s="$1"
    _s="${_s#"${_s%%[![:space:]]*}"}"
    _s="${_s%"${_s##*[![:space:]]}"}"
    printf '%s' "$_s"
}

CONF_SET=""
CONF_LIMIT_DEFAULT=""
CONF_LIMIT_PREPARE=""
CONF_LIMIT_HOOKS=""
CONF_LIMIT_GATE_B=""
CONF_LIMIT_DEBT=""
CONF_LIMIT_ARCHITECTURE=""
CONF_LIMIT_PROFILE=""
CONF_LIMIT_LINKS=""
CONF_LIMIT_ADR=""
CONF_LIMIT_DOC_COUNTS=""
CONF_LIMIT_ANCHORS=""
CONF_LIMIT_TASK_FILES=""
CONF_LIMIT_SCALE=""
CONF_LIMIT_REVIEW_BY_SCOPE=""
CONF_LIMIT_SENSITIVE=""
CONF_LIMIT_TOTAL=""

conf_reset() {
    CONF_SET="|"
    CONF_LIMIT_DEFAULT=""; CONF_LIMIT_PREPARE=""; CONF_LIMIT_HOOKS=""
    CONF_LIMIT_GATE_B=""; CONF_LIMIT_DEBT=""; CONF_LIMIT_ARCHITECTURE=""
    CONF_LIMIT_PROFILE=""; CONF_LIMIT_LINKS=""; CONF_LIMIT_ADR=""; CONF_LIMIT_DOC_COUNTS=""
    CONF_LIMIT_ANCHORS=""; CONF_LIMIT_TASK_FILES=""; CONF_LIMIT_SCALE=""
    CONF_LIMIT_REVIEW_BY_SCOPE=""; CONF_LIMIT_SENSITIVE=""; CONF_LIMIT_TOTAL=""
}

conf_has_key() {
    case "$CONF_SET" in *"|$1|"*) return 0 ;; esac
    return 1
}

conf_set_value() {
    case "$1" in
        limit.default)          CONF_LIMIT_DEFAULT="$2" ;;
        limit.prepare)          CONF_LIMIT_PREPARE="$2" ;;
        limit.hooks)            CONF_LIMIT_HOOKS="$2" ;;
        limit.gate_b)           CONF_LIMIT_GATE_B="$2" ;;
        limit.debt)             CONF_LIMIT_DEBT="$2" ;;
        limit.architecture)     CONF_LIMIT_ARCHITECTURE="$2" ;;
        limit.profile)          CONF_LIMIT_PROFILE="$2" ;;
        limit.links)            CONF_LIMIT_LINKS="$2" ;;
        limit.adr)              CONF_LIMIT_ADR="$2" ;;
        limit.doc_counts)       CONF_LIMIT_DOC_COUNTS="$2" ;;
        limit.anchors)          CONF_LIMIT_ANCHORS="$2" ;;
        limit.task_files)       CONF_LIMIT_TASK_FILES="$2" ;;
        limit.scale)            CONF_LIMIT_SCALE="$2" ;;
        limit.review_by_scope)  CONF_LIMIT_REVIEW_BY_SCOPE="$2" ;;
        limit.sensitive)        CONF_LIMIT_SENSITIVE="$2" ;;
        limit.total)            CONF_LIMIT_TOTAL="$2" ;;
    esac
}

conf_get_value() {
    case "$1" in
        limit.default)          printf '%s' "$CONF_LIMIT_DEFAULT" ;;
        limit.prepare)          printf '%s' "$CONF_LIMIT_PREPARE" ;;
        limit.hooks)            printf '%s' "$CONF_LIMIT_HOOKS" ;;
        limit.gate_b)           printf '%s' "$CONF_LIMIT_GATE_B" ;;
        limit.debt)             printf '%s' "$CONF_LIMIT_DEBT" ;;
        limit.architecture)     printf '%s' "$CONF_LIMIT_ARCHITECTURE" ;;
        limit.profile)          printf '%s' "$CONF_LIMIT_PROFILE" ;;
        limit.links)            printf '%s' "$CONF_LIMIT_LINKS" ;;
        limit.adr)              printf '%s' "$CONF_LIMIT_ADR" ;;
        limit.doc_counts)       printf '%s' "$CONF_LIMIT_DOC_COUNTS" ;;
        limit.anchors)          printf '%s' "$CONF_LIMIT_ANCHORS" ;;
        limit.task_files)       printf '%s' "$CONF_LIMIT_TASK_FILES" ;;
        limit.scale)            printf '%s' "$CONF_LIMIT_SCALE" ;;
        limit.review_by_scope)  printf '%s' "$CONF_LIMIT_REVIEW_BY_SCOPE" ;;
        limit.sensitive)        printf '%s' "$CONF_LIMIT_SENSITIVE" ;;
        limit.total)            printf '%s' "$CONF_LIMIT_TOTAL" ;;
    esac
}

load_gate_conf() { # $1=文件（空/不存在用默认） $2=显示名
    local file="$1" label="${2:-gate.conf}" line key val lineno=0
    conf_reset
    [ -n "$file" ] && [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        lineno=$((lineno + 1))
        line="${line%$CR}"
        line="$(trim_ws "$line")"
        case "$line" in ''|'#'*) continue ;; esac
        case "$line" in
            *=*) key="${line%%=*}"; val="${line#*=}" ;;
            *)
                printf '  [x] 配置错误: %s:%s: 缺少 key=value（%s）\n' "$label" "$lineno" "$line" >&2
                return 2
                ;;
        esac
        key="$(trim_ws "$key")"
        val="$(trim_ws "$val")"
        case "$key" in
            limit.default|limit.prepare|limit.hooks|limit.gate_b|limit.debt|\
            limit.architecture|limit.profile|limit.links|limit.adr|limit.doc_counts|\
            limit.anchors|limit.task_files|limit.scale|limit.review_by_scope|\
            limit.sensitive|limit.total) ;;
            *)
                printf '  [x] 配置错误: %s:%s: 未知配置键 %s\n' "$label" "$lineno" "$key" >&2
                return 2
                ;;
        esac
        if conf_has_key "$key"; then
            printf '  [x] 配置错误: %s:%s: 重复配置键 %s\n' "$label" "$lineno" "$key" >&2
            return 2
        fi
        case "$val" in
            ''|*[!0-9]*|0*)
                printf '  [x] 配置错误: %s:%s: %s 的值「%s」不是正整数（单位秒）\n' "$label" "$lineno" "$key" "$val" >&2
                return 2
                ;;
        esac
        conf_set_value "$key" "$val"
        CONF_SET="${CONF_SET}${key}|"
    done < "$file"
    return 0
}

RESOLVED_LIMIT=30
RESOLVED_SOURCE="内置默认: limit.default"

conf_resolve_limit() { # $1=检查项名；结果放 RESOLVED_LIMIT / RESOLVED_SOURCE
    local item="$1"
    local key="limit.$item" val src
    if conf_has_key "$key"; then
        val="$(conf_get_value "$key")"
        RESOLVED_LIMIT="$val"
        RESOLVED_SOURCE="gate.conf: $key"
        return 0
    fi
    if conf_has_key "limit.default"; then
        val="$(conf_get_value limit.default)"
        RESOLVED_LIMIT="$val"
        RESOLVED_SOURCE="gate.conf: limit.default"
        return 0
    fi
    case "$item" in
        prepare|task_files) val=60 ;;
        review_by_scope) val=90 ;;
        *) val=30 ;;
    esac
    RESOLVED_LIMIT="$val"
    RESOLVED_SOURCE="内置默认: $key"
}

conf_resolve_total() {
    if conf_has_key "limit.total"; then
        TOTAL_LIMIT_S="$(conf_get_value limit.total)"
        TOTAL_LIMIT_SOURCE="gate.conf: limit.total"
    else
        TOTAL_LIMIT_S=300
        TOTAL_LIMIT_SOURCE="内置默认: limit.total"
    fi
}

item_index() {
    local name="$1" i=0
    while [ "$i" -lt "${#IT_NAMES[@]}" ]; do
        if [ "${IT_NAMES[$i]}" = "$name" ]; then
            printf '%s' "$i"
            return 0
        fi
        i=$((i + 1))
    done
    return 1
}

init_items() {
    local i=0
    IT_STATUS=(); IT_ELAPSED=(); IT_LIMIT=(); IT_USED_LIMIT=(); IT_SOURCE=(); IT_REASON=()
    while [ "$i" -lt "${#IT_NAMES[@]}" ]; do
        IT_STATUS[$i]=pending
        IT_ELAPSED[$i]=0
        IT_REASON[$i]=""
        conf_resolve_limit "${IT_NAMES[$i]}"
        IT_LIMIT[$i]="$RESOLVED_LIMIT"
        IT_USED_LIMIT[$i]="$RESOLVED_LIMIT"
        IT_SOURCE[$i]="$RESOLVED_SOURCE"
        i=$((i + 1))
    done
}

record_skip() { # $1=检查项 $2=原因
    local idx
    idx="$(item_index "$1")" || return 0
    IT_STATUS[$idx]=skipped
    IT_REASON[$idx]="$2"
    printf '[i] 跳过 %s（%s）\n' "$1" "$2"
}

# 进程组模式：setsid 优先（Linux / Git Bash 常见）；macOS 没有 setsid，用 bash
# 的 set -m 让后台作业成为独立进程组；两者都不可用时退回只杀主进程并警告。
if command -v setsid >/dev/null 2>&1; then
    GROUP_MODE=setsid
elif [ -n "${BASH_VERSION:-}" ]; then
    GROUP_MODE=setm
else
    GROUP_MODE=fallback
fi

spawn_item() { # $1=输出文件 $2=worker 函数 $3...=参数
    local out="$1"; shift
    local fn="$1"; shift
    local tree="${check_tree_tmp:-}"
    local pl="${RUN_ITEM_PATHLIST:-}"
    local so="${RUN_ITEM_SCOPE_OUT:-}"
    local sco="${RUN_ITEM_SCALE_OUT:-}"
    if [ "$GROUP_MODE" = setsid ]; then
        GATE_W_ROOT="$root" GATE_W_ROOT_PWD="$root_pwd" GATE_W_INVOKE_PWD="$invoke_pwd" \
        GATE_W_STAGED="$staged" GATE_W_AWK="$AWK_PROG" GATE_W_TREE="$tree" \
        GATE_W_MODULE_ROOT="$MODULE_ROOT" GATE_W_PATHLIST="$pl" \
        GATE_W_SCOPE_OUT="$so" GATE_W_SCALE_OUT="$sco" GATE_W_MARKER="${RUN_ITEM_MARKER:-}" \
            setsid "$SH_BIN" "$SELF" --_gate-item "$fn" -- "$@" > "$out" 2>&1 &
        SPAWN_PID=$!
    elif [ "$GROUP_MODE" = setm ]; then
        set -m
        GATE_W_ROOT="$root" GATE_W_ROOT_PWD="$root_pwd" GATE_W_INVOKE_PWD="$invoke_pwd" \
        GATE_W_STAGED="$staged" GATE_W_AWK="$AWK_PROG" GATE_W_TREE="$tree" \
        GATE_W_MODULE_ROOT="$MODULE_ROOT" GATE_W_PATHLIST="$pl" \
        GATE_W_SCOPE_OUT="$so" GATE_W_SCALE_OUT="$sco" GATE_W_MARKER="${RUN_ITEM_MARKER:-}" \
            "$SH_BIN" "$SELF" --_gate-item "$fn" -- "$@" > "$out" 2>&1 &
        SPAWN_PID=$!
        set +m
    else
        GATE_W_ROOT="$root" GATE_W_ROOT_PWD="$root_pwd" GATE_W_INVOKE_PWD="$invoke_pwd" \
        GATE_W_STAGED="$staged" GATE_W_AWK="$AWK_PROG" GATE_W_TREE="$tree" \
        GATE_W_MODULE_ROOT="$MODULE_ROOT" GATE_W_PATHLIST="$pl" \
        GATE_W_SCOPE_OUT="$so" GATE_W_SCALE_OUT="$sco" GATE_W_MARKER="${RUN_ITEM_MARKER:-}" \
            "$SH_BIN" "$SELF" --_gate-item "$fn" -- "$@" > "$out" 2>&1 &
        SPAWN_PID=$!
    fi
}

launch_watchdog() { # $1=上限秒 $2=超时标记 $3=目标 pid $4=目标模式 $5=错误文件
    local limit="$1" flag="$2" target="$3" mode="$4" errf="$5"
    local kind="group"
    [ "$mode" = fallback ] && kind="pid"
    if [ "$mode" = fallback ]; then
        # 退化路径用可移植的 sleep 循环，不用 `read -t`（dash 不支持）。
        # 每秒查一次目标进程是否还在；到上限就按秒粒度超时。
        local fscript='i=0; while kill -0 "$2" 2>/dev/null; do i=$((i+1)); if [ "$i" -ge "$1" ]; then : > "$3"; echo "  [!] 当前平台不支持进程组隔离，超时只终止检查进程（子进程可能残留）" >&2; kill -TERM "$2" 2>/dev/null; sleep 1; kill -KILL "$2" 2>/dev/null; exit 0; fi; sleep 1; done'
        "$SH_BIN" -c "$fscript" wd "$limit" "$target" "$flag" > "$errf" 2>&1 &
        WD_PID=$!
        return 0
    fi
    local script='sleep "$1"; : > "$2"; if [ "$4" = group ]; then kill -TERM "-$3" 2>/dev/null || { echo "  [!] 无法终止检查进程组，退化为只杀主进程（可能残留子进程）" >&2; kill -TERM "$3" 2>/dev/null; }; else echo "  [!] 当前平台不支持进程组隔离，超时只终止检查进程（子进程可能残留）" >&2; kill -TERM "$3" 2>/dev/null; fi; sleep 1; if [ "$4" = group ]; then kill -KILL "-$3" 2>/dev/null || kill -KILL "$3" 2>/dev/null; else kill -KILL "$3" 2>/dev/null; fi'
    if [ "$mode" = setsid ]; then
        setsid "$SH_BIN" -c "$script" wd "$limit" "$flag" "$target" "$kind" > "$errf" 2>&1 &
        WD_PID=$!
    elif [ "$mode" = setm ]; then
        set -m
        "$SH_BIN" -c "$script" wd "$limit" "$flag" "$target" "$kind" > "$errf" 2>&1 &
        WD_PID=$!
        set +m
    else
        "$SH_BIN" -c "$script" wd "$limit" "$flag" "$target" "$kind" > "$errf" 2>&1 &
        WD_PID=$!
    fi
}

kill_watchdog() { # $1=wd pid $2=mode
    local wd="$1" mode="$2"
    [ -n "$wd" ] || return 0
    if [ "$mode" = fallback ]; then
        kill -TERM "$wd" 2>/dev/null || true
        kill -KILL "$wd" 2>/dev/null || true
    else
        kill -TERM "-$wd" 2>/dev/null || kill -TERM "$wd" 2>/dev/null || true
        kill -KILL "-$wd" 2>/dev/null || kill -KILL "$wd" 2>/dev/null || true
    fi
    wait "$wd" 2>/dev/null || true
}

kill_item_group_now() { # $1=pid $2=mode
    local pid="$1" mode="$2"
    [ -n "$pid" ] || return 0
    if [ "$mode" = fallback ]; then
        kill -TERM "$pid" 2>/dev/null || true
        kill -KILL "$pid" 2>/dev/null || true
    else
        kill -TERM "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
        kill -KILL "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
    fi
}

print_item_output() { # $1=输出文件 $2=是否计入违规
    local file="$1" count_v="$2" line vc=0
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        printf '%s\n' "$line"
        case "$line" in
            '  [x] '*) vc=$((vc + 1)) ;;
        esac
    done < "$file"
    if [ "$count_v" -eq 1 ] && [ "$vc" -gt 0 ]; then
        violations=$((violations + vc))
    fi
}

run_item() { # $1=检查项名 $2=worker 函数 $3...=参数
    local name="$1"
    shift
    local fn="$1"
    shift
    local idx
    idx="$(item_index "$name")" || return 1
    local item_limit="${IT_LIMIT[$idx]}"
    local item_source="${IT_SOURCE[$idx]}"
    local now total_elapsed total_ms rem_ms rem_s eff budget_limited=0
    now="$(now_ms)"
    total_elapsed=$(( now - TOTAL_START_MS ))
    total_ms=$(( TOTAL_LIMIT_S * 1000 ))
    rem_ms=$(( total_ms - total_elapsed ))
    if [ "$rem_ms" -le 0 ]; then
        IT_STATUS[$idx]=skipped
        IT_REASON[$idx]="总预算已耗尽"
        TIMED_OUT=1
        TIMEOUT_ITEM="$name"
        TIMEOUT_ELAPSED_MS=$total_elapsed
        TIMEOUT_LIMIT_S="$TOTAL_LIMIT_S"
        TIMEOUT_SOURCE="$TOTAL_LIMIT_SOURCE"
        TIMEOUT_IS_TOTAL=1
        printf '  [x] 检查超时: 总预算已运行 %ss，上限 %ss（%s），正在跑 %s —— 本次提交没查完，按拦截处理\n' \
            "$(fmt_sec "$total_elapsed")" "$TOTAL_LIMIT_S" "$TOTAL_LIMIT_SOURCE" "$name"
        return 1
    fi
    rem_s=$(( (rem_ms + 999) / 1000 ))
    if [ "$rem_s" -lt "$item_limit" ]; then
        eff="$rem_s"
        budget_limited=1
    else
        eff="$item_limit"
    fi
    if [ "$eff" -le 0 ]; then
        eff=1
    fi
    local out="$GATES_TMP/item.${name}.out"
    local flag="$GATES_TMP/item.${name}.timeout"
    local wderrf="$GATES_TMP/item.${name}.wd"
    local done="$GATES_TMP/item.${name}.done"
    rm -f "$out" "$flag" "$wderrf" "$done"
    IT_USED_LIMIT[$idx]="$eff"
    local start child wd rc el timed=0
    start="$(now_ms)"
    RUN_ITEM_MARKER="$done"
    spawn_item "$out" "$fn" "$@"
    child="$SPAWN_PID"
    launch_watchdog "$eff" "$flag" "$child" "$GROUP_MODE" "$wderrf"
    wd="$WD_PID"
    wait "$child" 2>/dev/null
    rc=$?
    el=$(( $(now_ms) - start ))
    [ -f "$flag" ] && timed=1
    if [ "$timed" -eq 1 ]; then
        kill_item_group_now "$child" "$GROUP_MODE"
    fi
    kill_watchdog "$wd" "$GROUP_MODE"
    LAST_ITEM_RC=$rc
    IT_ELAPSED[$idx]=$el
    if [ "$timed" -eq 1 ]; then
        IT_STATUS[$idx]=timeout
        TIMED_OUT=1
        TIMEOUT_ITEM="$name"
        TIMEOUT_ELAPSED_MS=$el
        TIMEOUT_LIMIT_S="$eff"
        TIMEOUT_SOURCE="$item_source"
        TIMEOUT_IS_TOTAL=$budget_limited
        if [ "$name" != prepare ]; then
            print_item_output "$out" 1
        else
            print_item_output "$out" 0
        fi
        if [ "$budget_limited" -eq 1 ]; then
            local tel
            tel=$(( $(now_ms) - TOTAL_START_MS ))
            printf '  [x] 检查超时: 总预算已运行 %ss，上限 %ss（%s），正在跑 %s —— 本次提交没查完，按拦截处理\n' \
                "$(fmt_sec "$tel")" "$TOTAL_LIMIT_S" "$TOTAL_LIMIT_SOURCE" "$name"
        else
            printf '  [x] 检查超时: %s 已运行 %ss，上限 %ss（%s） —— 本次提交没查完，按拦截处理\n' \
                "$name" "$(fmt_sec "$el")" "$eff" "$item_source"
        fi
        if [ -s "$wderrf" ]; then
            local wl
            while IFS= read -r wl || [ -n "$wl" ]; do printf '%s\n' "$wl"; done < "$wderrf"
        fi
        return 1
    fi
    IT_STATUS[$idx]=run
    if [ "$name" = prepare ]; then
        print_item_output "$out" 0
        if [ "$rc" -eq 0 ] && [ ! -f "$done" ]; then
            printf '  [x] 检查项 prepare 异常退出（缺少完成标记，退出码 %s）\n' "$rc"
            LAST_ITEM_RC=1
        fi
    else
        print_item_output "$out" 1
        # 非超时的异常退出：worker 必须以退出码 0 正常跑完并写完成标记。
        # 只看「输出是否为空」会把「打印进度后崩溃 / 被杀 / return 非零」放行。
        if [ "$rc" -ne 0 ]; then
            printf '  [x] 检查项 %s 异常退出（退出码 %s）\n' "$name" "$rc"
            violations=$((violations + 1))
        elif [ ! -f "$done" ]; then
            printf '  [x] 检查项 %s 异常退出（缺少完成标记）\n' "$name"
            violations=$((violations + 1))
        fi
    fi
    return 0
}

print_gate_timing() {
    local i=0 total_el total_pct
    total_el=$(( $(now_ms) - TOTAL_START_MS ))
    printf '\n闸门耗时（上限来自 gate.conf / 内置默认）：\n'
    while [ "$i" -lt "${#IT_NAMES[@]}" ]; do
        local name="${IT_NAMES[$i]}"
        local status="${IT_STATUS[$i]}"
        local lim="${IT_USED_LIMIT[$i]:-${IT_LIMIT[$i]}}"
        if [ "$status" = skipped ]; then
            printf '  %-16s skipped（%s；上限 %ss）\n' "$name" "${IT_REASON[$i]}" "$lim"
        elif [ "$status" = timeout ]; then
            printf '  %-16s TIMEOUT %ss / %ss  (%s%%)\n' "$name" "$(fmt_sec "${IT_ELAPSED[$i]}")" "$lim" "$(ratio_pct "${IT_ELAPSED[$i]}" "$lim")"
        else
            printf '  %-16s %ss / %ss  (%s%%)\n' "$name" "$(fmt_sec "${IT_ELAPSED[$i]}")" "$lim" "$(ratio_pct "${IT_ELAPSED[$i]}" "$lim")"
        fi
        i=$((i + 1))
    done
    total_pct="$(ratio_pct "$total_el" "$TOTAL_LIMIT_S")"
    if [ "$TIMED_OUT" -eq 1 ] && [ "$TIMEOUT_IS_TOTAL" -eq 1 ]; then
        printf '  %-16s TIMEOUT %ss / %ss  (%s%%)\n' total "$(fmt_sec "$total_el")" "$TOTAL_LIMIT_S" "$total_pct"
    else
        printf '  %-16s %ss / %ss  (%s%%)\n' total "$(fmt_sec "$total_el")" "$TOTAL_LIMIT_S" "$total_pct"
    fi
    # ≥80% 提示：只在正常完成（非超时）时提示；绝不修改 gate.conf。
    i=0
    while [ "$i" -lt "${#IT_NAMES[@]}" ]; do
        if [ "${IT_STATUS[$i]}" = run ]; then
            local lim="${IT_USED_LIMIT[$i]}"
            local el="${IT_ELAPSED[$i]}"
            if [ $(( el * 100 )) -ge $(( lim * 1000 * 80 )) ]; then
                printf '  [!] %s 耗时 %ss / 上限 %ss（%s%%）已达 80%%：考虑优化或调 gate.conf（闸门不会自动调高）\n' \
                    "${IT_NAMES[$i]}" "$(fmt_sec "$el")" "$lim" "$(ratio_pct "$el" "$lim")"
            fi
        fi
        i=$((i + 1))
    done
    if [ "$TIMED_OUT" -eq 0 ] && [ $(( total_el * 100 )) -ge $(( TOTAL_LIMIT_S * 1000 * 80 )) ]; then
        printf '  [!] total 耗时 %ss / 上限 %ss（%s%%）已达 80%%：考虑优化或调 gate.conf（闸门不会自动调高）\n' \
            "$(fmt_sec "$total_el")" "$TOTAL_LIMIT_S" "$total_pct"
    fi
}

finish_run() { # $1=退出码
    local code="$1" i=0 total_now total_spent
    # 收尾前也做一次总预算判定（所有项都 skipped、setup / 收尾命令耗时超限都覆盖）。
    # setup 里的 git 命令（write-tree / compute_gate_fp / tasks_worktree_dirty 等）
    # 没有单项看门狗，运行中途无法打断，只能在这里按「没查完」拦截（exit 3）。
    if [ "$code" -ne 2 ] && [ "$code" -ne 3 ] && [ "$TIMED_OUT" -eq 0 ]; then
        total_now="$(now_ms)"
        total_spent=$(( total_now - TOTAL_START_MS ))
        if [ "$total_spent" -ge $(( TOTAL_LIMIT_S * 1000 )) ]; then
            TIMED_OUT=1
            TIMEOUT_ITEM="setup/收尾"
            TIMEOUT_ELAPSED_MS=$total_spent
            TIMEOUT_LIMIT_S="$TOTAL_LIMIT_S"
            TIMEOUT_SOURCE="$TOTAL_LIMIT_SOURCE"
            TIMEOUT_IS_TOTAL=1
            code=3
            printf '  [x] 检查超时: 总预算已运行 %ss，上限 %ss（%s） —— 本次提交没查完，按拦截处理\n' \
                "$(fmt_sec "$total_spent")" "$TOTAL_LIMIT_S" "$TOTAL_LIMIT_SOURCE"
        fi
    fi
    while [ "$i" -lt "${#IT_NAMES[@]}" ]; do
        if [ "${IT_STATUS[$i]}" = pending ]; then
            IT_STATUS[$i]=skipped
            IT_REASON[$i]="超时后未运行"
            [ "$code" -eq 3 ] || IT_REASON[$i]="提前结束未运行"
        fi
        i=$((i + 1))
    done
    case "$code" in
        0)
            printf '闸门检查通过。\n'
            ;;
        1)
            printf '闸门检查失败：%d 项。\n' "$violations"
            ;;
        3)
            if [ "$violations" -gt 0 ]; then
                printf '闸门检查失败：%d 项。\n' "$violations"
            fi
            printf '闸门检查超时：未查完（%s）—— 本次提交按拦截处理。\n' "${TIMEOUT_ITEM:-未知检查项}"
            ;;
        2)
            ;;
    esac
    print_gate_timing
    exit "$code"
}

# 「活文档」的位置定义——两处检查共用一份。排除清单会随时间变长，而「文档该放
# 哪儿」本来就是定好的：仓库根、`docs/`、`skills/`、`tasks/README.md` 三处之外
# 的 md 是快照（`tasks/<任务>/`）或别人的文档（`vendor/`、依赖包）。
is_doc_path() {
    case "$1" in
        tasks/README.md) return 0 ;;
        docs/*|skills/*) return 0 ;;
        */*) return 1 ;;
        *) return 0 ;;
    esac
}

# 用法说明就是文件头那段，用哨兵行圈出来 —— 写死行号会在加注释时漂移。
usage() {
    sed -n '/^# >>> usage$/,/^# <<< usage$/p' "${BASH_SOURCE[0]}" | sed '1d;$d' | sed 's/^# \{0,1\}//'
}

# ---------------------------------------------------------------- 各项检查
#
# 逐文件的判定逻辑整体在 check-gates.awk 里。为什么搬过去：本机起一个外部进程
# 约 27ms，而判定要做的字符串扫描（一个任务目录 40 来次、每次上百行）在 bash 里
# 约 13.7ms/120 行。两者叠加让全量自查变成分钟级；搬进 awk 后每个文件一次进程，
# 循环在 C 里跑。这里只负责挑文件、起进程、把违规行打出来并计数。

# 闸门 B：[DEBUG- 残留。
#   --staged 查索引（git grep --cached，范围 = 这次提交后的仓库，不物化临时树）；
#   全量扫工作区（含未跟踪，不含 .gitignore 命中的本地数据）；不在 git 仓库时退回 find。
# 不用 -I：按「二进制」跳过的判定含 NUL 字节、含 `.gitattributes` 的 `-diff`——
#   一行 `*.py -diff` 就能让所有 .py 免疫。改成用 -a 强制文本扫 + 按后缀排除（bins）。
# 判据只管 ASCII 写法和「夹了不可见字符」的写法：归一化删所有非 ASCII 字节，
#   `[DEBU<ZWSP>G-` 会拼回 `[DEBUG-`，预筛与归一化同一份序列、两边不漏。
#   刻意伪装的形态（全角字母、花式 / 软连字符、U+2212）不查——按码点写映射表
#   堵不完十五万个码点，真要绕过的人 `--no-verify` 更省事；判据只有 `[DEBUG-`
#   一种写法，`[DEBUG中文-]` 判成残留是安全方向的误报。
# 豁免（**唯一的机制，文件级**）：文件第一行精确等于 `# gate-b: mentions-marker`
#   （ASCII、单一写法、行尾不许有多余空白）→ 该文件整体不报——机器不再猜
#   「这行是不是搜索命令」（旧的逐行状态机正是打补丁的主产区），由文件自己
#   声明「本文在谈论这个标记」。首行是 `#!` 的脚本看第二行：可执行脚本的
#   shebang 必须占第一行，不给这条路，这种脚本就只能把模式拼成伪装形态。
#   staged 模式从 `git show :<路径>` 读头两行（看的是索引内容），
#   工作区 / find 模式直接读文件；二进制后缀与 .md 早已不在扫描范围。
check_gate_b() {
    local staged="$1" root="$2" hits f first second
    # 预筛模式带间隙且不限长（12 字节间隙也要进候选）；判据在归一化之后，宽没有代价。
    local -a pat=(-i -E -e '\[.{0,}D.{0,}E.{0,}B.{0,}U.{0,}G')
    # 后缀只写一份：git pathspec 和 find 回退都从 bins 生成，两处各写必漂。
    local -a bins=(md png jpg jpeg gif ico webp pdf zip gz tar tgz bz2 xz zst 7z rar
                   whl iso jar war class pyc so dll exe bin o a lib obj wasm pdb
                   apk ipa nupkg deb rpm msi dmg xlsx docx pptx mp3 mp4 mov wav db sqlite)
    local -a skip=(
        ':(exclude,icase)*.md'
        ':(exclude)scripts/check-gates.sh' ':(exclude)scripts/check-gates.awk' ':(exclude)node_modules/*' ':(exclude)*/node_modules/*'
    )
    local e files excl
    for e in "${bins[@]}"; do skip+=(":(exclude,icase)*.$e"); done
    local limited_file="${GATE_PATHLIST:-}"
    local -a limited=()
    if [ "$staged" -eq 1 ] && [ -n "$limited_file" ] && [ -f "$limited_file" ]; then
        while IFS= read -r f; do
            [ -n "$f" ] && limited+=("$f")
        done < "$limited_file"
        [ "${#limited[@]}" -gt 0 ] || return 0
        hits="$(git -C "$root" grep -a -i -n --cached "${pat[@]}" -- "${limited[@]}" "${skip[@]}" 2>/dev/null || true)"
    elif [ "$staged" -eq 1 ]; then
        hits="$(git -C "$root" grep -a -i -n --cached "${pat[@]}" -- "${skip[@]}" 2>/dev/null || true)"
    elif git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
        hits="$(git -C "$root" grep --untracked --exclude-standard -a -i -n "${pat[@]}" -- "${skip[@]}" 2>/dev/null || true)"
    else
        local -a fex=()
        for e in "${bins[@]}"; do fex+=(! -iname "*.$e"); done
        hits="$(find . -type f \
            ! -path './.git/*' ! -path '*/node_modules/*' \
            ! -path './scripts/check-gates.sh' ! -path './scripts/check-gates.awk' \
            "${fex[@]}" \
            -exec grep -H -a -i -n "${pat[@]}" {} + 2>/dev/null | sed 's|^\./||' || true)"
    fi
    [ -n "$hits" ] || return 0
    # 归一化三步：tab→空格、删控制字符、删所有非 ASCII 字节。输出**原始行**——
    # 整行归一化会把 `src/中文.js` 删成 `src/.js`。前缀取**第一个** `:数字:`
    # （非贪婪）：贪婪会把带时间戳的行连同前半行一起吞进「前缀」；tolower 对齐 -i。
    hits="$(printf '%s\n' "$hits" | LC_ALL=C awk '
        function norm(t) {
            gsub(/\011/, " ", t)
            gsub(/[\001-\037\177]/, "", t)
            gsub(/[\200-\377]/, "", t)
            return t
        }
        {
            if (!match($0, /:[0-9]+:/)) { print; next }
            s = norm(substr($0, RSTART + RLENGTH))
            if (tolower(s) ~ /\[debug[ \t]*-/) print
        }' 2>/dev/null || true)"
    [ -n "$hits" ] || return 0
    # 文件级豁免：违规行按文件去重，每个文件读头两行比对声明。
    files="$(printf '%s\n' "$hits" | LC_ALL=C awk '
        { if (match($0, /:[0-9]+:/)) print substr($0, 1, RSTART - 1) }' | sort -u)"
    excl="|"
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        first=""; second=""
        if [ "$staged" -eq 1 ]; then
            { IFS= read -r first; IFS= read -r second; } \
                < "$(git -C "$root" show ":$f" 2>/dev/null | feed)" || :
        elif [ -r "$root/$f" ]; then
            { IFS= read -r first; IFS= read -r second; } < "$root/$f" 2>/dev/null || :
        elif [ -r "$f" ]; then
            { IFS= read -r first; IFS= read -r second; } < "$f" 2>/dev/null || :
        fi
        # 行尾 CR 不算「多余空白」：MSYS 会替我们吞掉，Linux / macOS 不会，
        # 不剥的话同一份 CRLF 文件在两个平台上得到相反的结论。判定与平台无关。
        first="${first%$CR}"; second="${second%$CR}"
        # 声明在**第一行**；可执行脚本的 shebang 必须占第一行，所以首行是
        # `#!` 时看第二行——否则这种脚本没有任何诚实的出口（只能删掉，或者
        # 把模式拼成 `'[DEBU'"G-"` 那种伪装，这正是要消灭的写法）。
        if [ "$first" = "$GATE_B_DECL" ]; then
            excl="$excl$f|"
        else
            case "$first" in
                '#!'*) [ "$second" = "$GATE_B_DECL" ] && excl="$excl$f|" ;;
            esac
        fi
    done <<EOF
$files
EOF
    if [ "$excl" != "|" ]; then
        # 两端加 `|` 整段比对：`|a|` 不会误配 `|x/a|`。
        hits="$(printf '%s\n' "$hits" | EXEMPT="$excl" LC_ALL=C awk '
            { if (match($0, /:[0-9]+:/) && index(ENVIRON["EXEMPT"], "|" substr($0, 1, RSTART - 1) "|")) next
              print }')"
    fi
    if [ -n "$hits" ]; then
        printf '%s\n' "$hits" | while IFS= read -r line; do
            printf '  [x] 闸门 B: %s —— 调试标记残留\n' "$line"
        done
        violations=$((violations + $(printf '%s\n' "$hits" | wc -l)))
    fi
}

# 从 stdin 读 git grep 的 `path:line:content`，滤掉首行声明豁免的文件。
# 闸门与账本共用——两份实现正是「账本把豁免文件也列出来」的来源。
debt_filter_exempt() {
    local staged="$1" root="$2" f first second files excl="|" all
    all="$(cat)"
    [ -n "$all" ] || return 0
    files="$(printf '%s\n' "$all" | LC_ALL=C awk '
        { if (match($0, /:[0-9]+:/)) print substr($0, 1, RSTART - 1) }' | sort -u)"
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        first=""; second=""
        if [ "$staged" -eq 1 ]; then
            { IFS= read -r first; IFS= read -r second; } \
                < "$(git -C "$root" show ":$f" 2>/dev/null | feed)" || :
        elif [ -r "$root/$f" ]; then
            { IFS= read -r first; IFS= read -r second; } < "$root/$f" 2>/dev/null || :
        elif [ -r "$f" ]; then
            { IFS= read -r first; IFS= read -r second; } < "$f" 2>/dev/null || :
        fi
        first="${first%$CR}"; second="${second%$CR}"
        if [ "$first" = "$DEBT_DECL" ]; then
            excl="$excl$f|"
        else
            case "$first" in
                '#!'*) [ "$second" = "$DEBT_DECL" ] && excl="$excl$f|" ;;
            esac
        fi
    done <<EOF
$files
EOF
    if [ "$excl" = "|" ]; then
        printf '%s\n' "$all"
        return 0
    fi
    printf '%s\n' "$all" | EXEMPT="$excl" LC_ALL=C awk '
        { if (match($0, /:[0-9]+:/) && index(ENVIRON["EXEMPT"], "|" substr($0, 1, RSTART - 1) "|")) next
          print }'
}

# 债务标记：有意留下的简化必须写清天花板与升级触发。
# 约定（生成项目的 `AGENTS.md` 的 Working Rules）：注释里写
#   shortcut: <天花板>, <升级触发>
# 硬检查只判格式：没有逗号、天花板为空、升级触发为空 → 违规。内容是否真该升级
# 由 `--debt` 账本 + 人判断——机器判不了「以后」算不算触发条件。
# 注释前缀认一小组：`#` `//` `/*` `*` `--` `;` `%` `<!--`；要求标记紧跟前缀
# （允许空白），所以 `// keyboard shortcut: ...` 这种散文不会命中。`.md` 不扫。
check_debt() {
    local staged="$1" root="$2" hits rest ceil up line
    local -a pat=(-E -e '(^|[[:space:]])(#|//|/[*]|[*]|--|;|%|<!--)[[:space:]]*shortcut:')
    local -a skip=(':(exclude,icase)*.md' ':(exclude)node_modules/*' ':(exclude)*/node_modules/*')
    local limited_file="${GATE_PATHLIST:-}"
    local -a limited=()
    if [ "$staged" -eq 1 ] && [ -n "$limited_file" ] && [ -f "$limited_file" ]; then
        while IFS= read -r line; do
            [ -n "$line" ] && limited+=("$line")
        done < "$limited_file"
        [ "${#limited[@]}" -gt 0 ] || return 0
        hits="$(git -C "$root" grep -I -n --cached "${pat[@]}" -- "${limited[@]}" "${skip[@]}" 2>/dev/null || true)"
    elif [ "$staged" -eq 1 ]; then
        hits="$(git -C "$root" grep -I -n --cached "${pat[@]}" -- "${skip[@]}" 2>/dev/null || true)"
    elif git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
        hits="$(git -C "$root" grep -I --untracked --exclude-standard -n "${pat[@]}" -- "${skip[@]}" 2>/dev/null || true)"
    else
        return 0
    fi
    [ -n "$hits" ] || return 0

    hits="$(printf '%s\n' "$hits" | debt_filter_exempt "$staged" "$root")"
    [ -n "$hits" ] || return 0

    local out=""
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        rest="${line#*shortcut:}"
        case "$rest" in
            *,*) ceil="${rest%%,*}"; up="${rest#*,}" ;;
            *，*) ceil="${rest%%，*}"; up="${rest#*，}" ;;
            *) out="$out$line"$'\n'; continue ;;
        esac
        case "$ceil" in *[![:space:]]*) ;; *) out="$out$line"$'\n'; continue ;; esac
        case "$up" in *[![:space:]]*) ;; *) out="$out$line"$'\n'; continue ;; esac
    done <<EOF
$hits
EOF
    [ -n "$out" ] || return 0
    local n=0
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        printf '  [x] 债务标记: %s —— shortcut: 要写成「<天花板>, <升级触发>」\n' "$line"
        n=$((n + 1))
    done <<< "$out"
    violations=$((violations + n))
}

# --debt：把全部 shortcut 标记列成账本。只报告，不改代码、不影响退出码。
debt_ledger() {
    local root="$1" hits
    if ! git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
        printf '不是 git 仓库，无法列出债务标记。\n' >&2
        return 2
    fi
    local -a pat=(-E -e '(^|[[:space:]])(#|//|/[*]|[*]|--|;|%|<!--)[[:space:]]*shortcut:')
    local -a skip=(':(exclude,icase)*.md' ':(exclude)node_modules/*' ':(exclude)*/node_modules/*')
    hits="$(git -C "$root" grep -I --untracked --exclude-standard -n "${pat[@]}" -- "${skip[@]}" 2>/dev/null || true)"
    hits="$(printf '%s\n' "$hits" | debt_filter_exempt 0 "$root")"
    if [ -z "$hits" ]; then
        printf 'No shortcut debt. Clean ledger.\n'
        return 0
    fi
    printf 'shortcut 债务账本（%s）\n\n' "$(git -C "$root" rev-parse --show-toplevel 2>/dev/null)"
    printf '%s\n' "$hits" | LC_ALL=C awk '
        function trim(s) { gsub(/^[ \t]+/, "", s); gsub(/[ \t]+$/, "", s); return s }
        {
            if (!match($0, /:[0-9]+:/)) next
            file = substr($0, 1, RSTART - 1)
            num  = substr($0, RSTART + 1, RLENGTH - 2)
            rest = substr($0, RSTART + RLENGTH)
            sub(/^.*shortcut:[ \t]*/, "", rest)
            i = index(rest, ","); j = index(rest, "，")
            if (i && (!j || i < j)) { c = substr(rest, 1, i - 1); u = substr(rest, i + 1) }
            else if (j)             { c = substr(rest, 1, j - 1); u = substr(rest, j + 3) }
            else                    { c = rest; u = "" }
            c = trim(c); u = trim(u)
            if (c == "" || u == "") bad++
            n++
            printf "%s:%s  ceiling: %s | upgrade: %s\n", file, num, c, u
        }
        END { printf "\n共 %d 条；格式不完整 %d 条（提交时会被闸门拦下）。\n", n, bad }'
    return 0
}

# 把 awk 的输出原样打印，并把行数计进 violations。
# 不用 wc：$() 会吃掉尾换行，「行数 = 换行数 + 1」容易写错；违规行本来就少，
# 循环数一遍最省事，也不起进程。
emit_violations() {
    [ -n "$1" ] || return 0
    printf '%s\n' "$1"
    # 只数 `  [x] ` 开头的违规行。`  [!]` 是显式提示（如条件检查不适用 + 依据），
    # 打印但不计入违规；调用方攒出来的字符串末行换行也不再多算一条。
    local n=0 l
    while IFS= read -r l; do
        case "$l" in '  [x] '*) n=$((n + 1)) ;; esac
    done <<< "$1"
    violations=$((violations + n))
}

# 判定器里大量用 `==` / `!=` 对比中文字段值（「无」「不适用」「是否发版」等）。
# macOS 自带的 BWK awk（awk version 20200816）在 UTF-8 locale 下把多字节字符当零权重
# 比较：`"月謝" == "交通費"` 也返回真，于是中文值会被误判成占位符 / 空值 / 命中。
# 所以所有读项目内容的 awk 一律带 LC_ALL=C，按字节比——C locale 下各平台结论一致，
# 不是只绕 macOS。这与 check_links / check_doc_counts / 债务检查早就在做的口子相同。
#
# $1 = 判定种类（plan / prd / journal / slice / review / profile / postmortem），$2 = 文件
run_check() {
    emit_violations "$(LC_ALL=C awk -v kind="$1" -v fpath="$2" \
        -v today="$TODAY" -v prof_exists="$PROFILE_EXISTS" \
        -v prof_online="$PROFILE_ONLINE" -v prof_data="$PROFILE_DATA" \
        -v prof_auth="$PROFILE_AUTH" -v prof_release="$PROFILE_RELEASE" \
        -v trig_data="${CUR_TRIG_DATA:-$TRIG_DATA}" \
        -v trig_release="${CUR_TRIG_RELEASE:-$TRIG_RELEASE}" \
        -v trig_auth="${CUR_TRIG_AUTH:-$TRIG_AUTH}" \
        -v trig_nonfunc="${CUR_TRIG_NONFUNC:-$TRIG_NONFUNC}" \
        -v lockfile_changed="$LOCKFILE_CHANGED" \
        -v added_deps="$ADDED_DEPS" \
        -v has_ci="$HAS_CI" \
        -f "$AWK_PROG" "$2")"
}

check_plan()       { run_check plan       "$1"; }
check_prd()        { run_check prd        "$1"; }
check_journal()    { run_check journal    "$1"; }
check_slice()      { run_check slice      "$1"; }
check_profile()    { run_check profile    "$1"; }
check_postmortem() { run_check postmortem "$1"; }

# 同一任务目录里 plan / journal / 切片的跨文件一致性（双轴目标对账、
# 映射表「无」行、cancelled 依赖、切片文件范围重叠等）。旧格式按旧格式豁免。
check_task_cross() {
    local d="$1" f out rc=0
    local -a files=()
    [ -f "$d/plan.md" ] && files+=("$d/plan.md")
    [ -f "$d/journal.md" ] && files+=("$d/journal.md")
    for f in "$d"/[0-9][-_]*.md "$d"/[0-9][0-9][-_]*.md; do
        [ -f "$f" ] || continue
        files+=("$f")
    done
    [ "${#files[@]}" -gt 0 ] || return 0
    out="$(LC_ALL=C awk -v kind=task -v fpath="$d" -f "$AWK_PROG" "${files[@]}" 2>&1)" || rc=$?
    if [ "$rc" -ne 0 ]; then
        fail "跨文件一致性检查（${d}）执行失败：awk 退出码 $rc —— $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)"
        return
    fi
    emit_violations "$out"
}

# 文档里的相对引用必须指向真实存在的文件。
#
# 为什么要有这条：`templates/AGENTS.md` 曾经指向 `WORKFLOW.md`（那个文件不随模板
# 分发，生成出来的项目里根本没有），三个角色提示词指向 `architecture.md` 里不存在
# 的小节。这类断链只能靠人读到才发现，而这套规则的价值恰恰在于「换个人/AI 接手时
# 顺着指针能找到东西」。
#
# 只查**活文档**：根目录的 md、`docs/`、`skills/`、`tasks/README.md`。
# `tasks/<任务>/` 是快照（任务结束后可能改名、删文件，那里的断链是历史不是缺陷），
# `tasks/_template/` 是**填空模板**（里面的示例路径本来就指向还不存在的东西）——
# 这两类跳过。注意 `tasks/README.md` 是活文档，不跳过：
# 约定、归档流程、闸门说明都写在那里，它的断链和 `docs/` 里的一样有害。
#
# 只查**像文件**的引用（最后一段带扩展名）。纯目录引用（`src/`、`docs/adr/`）不查：
# 空目录进不了 git，模板里也用它们做示意。
check_links() {
    local staged_mode="${1:-0}"
    local f ref line n=0 out="" total=0 cand b
    local -a files=() all=()

    # 只查**活文档**：仓库根的 md、`docs/`、`skills/`、`tasks/README.md`。
    #
    # 为什么按位置划而不是「扫所有 md」：第三方代码目录（`vendor/`、依赖包里
    # 带的 README）是**别人的文档**，它们的相对链接在这个仓库里必然对不上。把
    # 它们算进来，唯一出路是加一份项目级忽略清单——那会变成永久豁免通道，
    # 而「文档放在哪儿」本来就是明确的，按位置划不需要任何例外。
    # 文件清单用 git 拿，**不用 `find`**：`find` 会扫进 `.gitignore` 里的东西
    # （venv/、node_modules/、构建产物、编辑器缓存），那些目录里成千上万个
    # 第三方 README 全是别人的相对链接，跟这个项目没关系。实测一个 Python 项目
    # 因此多出 313 条假违规。不在 git 仓库里时才退回 find。
    #
    # --staged 时 **cwd 已经是索引物化出来的临时树**，所以文件取自那里（要查的是
    # 「即将提交的内容」），而不是工作区。
    if [ "$staged_mode" -eq 1 ]; then
        while IFS= read -r f; do
            f="${f#./}"
            is_doc_path "$f" || continue
            files+=("$f")
        done < "$(find . -name '*.md' -type f 2>/dev/null | sort | feed)"
    elif git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
        # `core.quotepath=false`：默认会把非 ASCII 文件名转义成 `"\344\273..."`，
        # 那样 awk 打不开这些文件、直接报错退出，后面的文件一个都不会被扫到
        # （表现为「明明是断链却全绿」）。
        while IFS= read -r f; do
            is_doc_path "$f" || continue
            files+=("$f")
        done < "$(git -C "$root" -c core.quotepath=false ls-files -co --exclude-standard -- '*.md' 2>/dev/null | sort | feed)"
    else
        while IFS= read -r f; do
            f="${f#./}"
            is_doc_path "$f" || continue
            files+=("$f")
        done < "$(find . -name '*.md' -type f 2>/dev/null | sort | feed)"
    fi
    total="${#files[@]}"
    [ "$total" -gt 0 ] || return 0

    # 后缀索引用的文件清单也是「存在的文件」，--staged 时取两边的并集：
    # 只取物化树会漏掉被引用的产物，只取工作区会漏掉「已暂存、工作区还没建」的新文件。
    if [ "$staged_mode" -eq 1 ]; then
        # 只认**索引物化树**里的文件。并进工作区的未跟踪文件会让「已经从索引里删掉、
        # 工作区还留着」的目标被判存在——提交进去的树里它已经没了，链接是死的。
        # 产物（被 .gitignore 命中的）另有精确存在性豁免，不靠这份清单。
        while IFS= read -r f; do [ -n "$f" ] && all+=("${f#./}"); done \
            < "$(find . -type f 2>/dev/null | sort | feed)"
    elif git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
        while IFS= read -r f; do all+=("$f"); done \
            < "$(git -C "$root" -c core.quotepath=false ls-files -co --exclude-standard 2>/dev/null | feed)"
    else
        while IFS= read -r f; do all+=("${f#./}"); done \
            < "$(find . -type f -not -path './.git/*' 2>/dev/null | sort | feed)"
    fi

    # 后缀索引：文档里常写简称（`static/app.js` 而真实路径是 `web/static/app.js`）。
    # 未命中的引用再看有没有哪个已跟踪文件以 `/<ref>` 结尾。
    # 只用于**放行**，不用于报错——报错仍然要求精确匹配。
    #
    # 这段放在 awk 里而不是 bash：bash 的关联数组（`local -A`）是 4.0 才有的，
    # 而 macOS 自带的 `/bin/sh` 是 bash 3.2（Ubuntu 上是 dash），生成出来的项目要能在这两种
    # 环境里跑起来——用关联数组会让它在 macOS 上直接报错退出、在 dash 上根本解析不过。
    # awk 的数组在 3.2 与 5.x 上都一样，而且一次进程就够（按 ref 逐个起 grep 会慢一个量级）。
    local idx_tmp refs_tmp
    idx_tmp="$(mktemp "${TMPDIR:-/tmp}/gates-idx.XXXXXX")"
    refs_tmp="$(mktemp "${TMPDIR:-/tmp}/gates-refs.XXXXXX")"
    printf '%s\n' ${all[@]+"${all[@]}"} > "$idx_tmp" 2>/dev/null || true

    # 第一遍：只挑出「精确路径和产物回退都不成立」的引用，交给 awk 判后缀。
    # 大多数引用在 `[ -e ]` 这一步就放行了，所以这一步通常写出零行。
    while IFS=$'\t' read -r f ref; do
        [ -n "$ref" ] || continue
        [ -e "$ref" ] && continue
        # 存在性回**工作区**再判一次。文档引用的常常是**产物**（`reports/*.md`、
        # 截图、生成的 json），它们落在 .gitignore 里、索引物化树里永远没有。
        # 只看物化树的话，同一个文档全量自查通过、钩子报 4 条——每次提交都被拦。
        # 只有**被 .gitignore 命中的产物**才允许回工作区放行。否则「索引里已删、
        # 工作区还在」的目标会被判存在——提交进去的树里它已经没了，链接是死的。
        if [ -n "${root_pwd:-}" ] && [ -e "$root_pwd/$ref" ] \
           && git -C "$root" check-ignore -q -- "$ref" 2>/dev/null; then
            continue
        fi
        printf '%s\t%s\n' "$f" "$ref"
    # LC_ALL=C：百分号解码用 `sprintf("%c", 0xE6)` 生成**字节**，在 UTF-8 locale 下
    # gawk 会把它编码成 U+00E6（`æ`），中文路径就再也对不上了。C locale 下按字节输出。
    done < "$(LC_ALL=C awk -v kind=links -f "$AWK_PROG" "${files[@]}" 2>/dev/null | sort -u | feed)" > "$refs_tmp"

    out="$(LC_ALL=C awk -F'\t' -v idx="$idx_tmp" '
        BEGIN {
            while ((getline l < idx) > 0) {
                if (l == "") continue
                b = l; sub(/.*\//, "", b)
                map[b] = (b in map) ? map[b] "\n" l : l
            }
        }
        {
            f = $1; ref = $2
            b = ref; sub(/.*\//, "", b)
            if (b in map) {
                nn = split(map[b], cand, "\n")
                for (i = 1; i <= nn; i++) {
                    c = cand[i]
                    if (c == ref) next
                    if (length(c) > length(ref) && substr(c, length(c) - length(ref)) == "/" ref) next
                }
            }
            printf "  [x] %s: 引用的 %s 不存在\n", f, ref
        }' "$refs_tmp")"
    if [ -n "$out" ]; then
        while IFS= read -r line; do [ -n "$line" ] && n=$((n + 1)); done <<< "$out"
    fi
    rm -f "$idx_tmp" "$refs_tmp"

    [ "$n" -gt 0 ] && printf '检查文档内的相对引用（%d 个文件）\n' "$total"
    emit_violations "$out"
}

# ADR 的引用与取代关系。见 check-gates.awk 的 adr_check。
check_adr() {
    local -a adrs=()
    local p
    for p in docs/adr/[0-9][0-9][0-9][0-9]-*.md; do
        [ -f "$p" ] && adrs+=("$p")
    done
    [ "${#adrs[@]}" -gt 0 ] || return 0
    emit_violations "$(LC_ALL=C awk -v kind=adr -f "$AWK_PROG" "${adrs[@]}" 2>/dev/null)"
}

# 代码里的决策锚点：`# 决策: ADR-0003`（`//` 同理）。
#
# 只做**提示**（note，不影响退出码），因为它三条判据的价值不对称：
# 「悬空锚点」该修；「这条 ADR 没有代码引用」不该报（「用 SQLite」这类决定本来
# 就不落在某一行代码上）；「锚点格式不对」也可能只是注释里的自然行文。
# 加进失败会让全量自查常年红，而常年红的结果就是没人再看它。
#
# 为什么值得有：`docs/architecture.md` 讲的是模块级，「这行为什么这么写」在代码里
# 没有出口。注释指向 ADR 是唯一的低成本路径，而注释最容易在重构中变成死链。
check_doc_counts() {
    local staged_mode="${1:-0}" f ln
    local -a files=()

    # 判据：**同一行**里既有 `fixtures/<名字>.sh` 又有 `N 项`。这是「把会漂的
    # 数字写进文档」的唯一常见形态（`bash scripts/fixtures/gate-test.sh  # 187 项`）。
    #
    # 为什么不拿真实项数比对：真实项数只有跑完 fixture 才知道（十几分钟），钩子
    # 里不可能跑。也不需要——**唯一不需要维护的形态是文档里不出现这个数字**。
    # 所以这条守的是「别写回去」，不是「写得对不对」。
    if [ "$staged_mode" -eq 1 ]; then
        # cwd 已是索引物化树
        while IFS= read -r f; do
            f="${f#./}"
            is_doc_path "$f" && files+=("$f")
        done < "$(find . -name '*.md' -type f 2>/dev/null | sort | feed)"
    elif git -C . rev-parse --git-dir >/dev/null 2>&1; then
        while IFS= read -r f; do
            is_doc_path "$f" && files+=("$f")
        done < "$(git -c core.quotepath=false ls-files -co --exclude-standard -- '*.md' 2>/dev/null | sort | feed)"
    else
        while IFS= read -r f; do
            f="${f#./}"
            is_doc_path "$f" && files+=("$f")
        done < "$(find . -name '*.md' -type f 2>/dev/null | sort | feed)"
    fi
    [ "${#files[@]}" -gt 0 ] || return 0

    # awk 一次扫完：文档是 UTF-8，但只匹配 ASCII 模式，C locale 下也是字节安全。
    while IFS= read -r ln; do
        [ -n "$ln" ] || continue
        fail "活文档里写死了 fixture 的断言项数（每加一条断言就漂一次）：$ln —— 改成时长或覆盖范围，真实数字看 fixture 收尾输出"
    done < "$(LC_ALL=C awk '
        /fixtures\/[A-Za-z0-9_.-]+\.sh/ && /[0-9]+[ \t]*项/ { print FILENAME ":" FNR ": " $0 }
    ' "${files[@]}" 2>/dev/null | feed || true)"
}

check_anchors() {
    local staged="$1" root="$2" hits=""
    local -a adrs=()
    local p id line rest num found
    for p in "$root"/docs/adr/[0-9][0-9][0-9][0-9]-*.md; do
        [ -f "$p" ] || continue
        id="${p##*/}"; adrs+=("${id:0:4}")
    done

    if [ "$staged" -eq 1 ]; then
        hits="$(git -C "$root" grep -I -n --cached -e '决策:' -- \
            ':(exclude)*.md' ':(exclude)*check-gates.sh' \
            ':(exclude)node_modules/*' ':(exclude)*/node_modules/*' 2>/dev/null || true)"
    elif git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
        hits="$(git -C "$root" grep --untracked --exclude-standard -I -n -e '决策:' -- \
            ':(exclude)*.md' ':(exclude)*check-gates.sh' \
            ':(exclude)node_modules/*' ':(exclude)*/node_modules/*' 2>/dev/null || true)"
    else
        hits="$( cd "$root" && find . -type f \
            ! -path './.git/*' ! -path '*/node_modules/*' \
            ! -name '*.md' ! -name 'check-gates.sh' \
            -exec grep -H -I -n '决策:' {} + 2>/dev/null | sed 's|^\./||' || true)"
    fi
    [ -n "$hits" ] || return 0

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        case "$line" in
            *ADR-*) ;;
            *) note "锚点没写目标（应写成「决策: ADR-0001」）：$line"; continue ;;
        esac
        # 取 ADR- 之后的**前导数字**。不用 `substr`/`${v:0:4}`：
        # C locale 下那是按字节切，中文会被切坏（见 check-gates.awk 里同一类坑）。
        rest="${line#*ADR-}"
        num="${rest%%[!0-9]*}"
        case "$num" in
            [0-9][0-9][0-9][0-9]) ;;
            *) note "锚点的 ADR 编号不是 4 位数字：$line"; continue ;;
        esac
        if [ "${#adrs[@]}" -eq 0 ]; then
            note "锚点指向 ADR-${num}，但 docs/adr/ 里还没有任何 ADR：$line"
            continue
        fi
        found=0
        for id in "${adrs[@]}"; do
            [ "$id" = "$num" ] && { found=1; break; }
        done
        [ "$found" -eq 1 ] || note "锚点指向 ADR-${num}，但 docs/adr/ 里没有这个文件：$line"
    done <<< "$hits"
    return 0
}

# 任务是否已经「开工」——决定 T2/T3 的裁决单要不要。
# 判据是「任务目录里除了 prd.md / journal.md / review.md 还有没有别的文件」，
# 而不是「有没有 plan.md 或 NN-*.md」：后者能被改名绕过去（切片叫 `01_a.md`、
# 或把档位只写在 prd 里再补一份 DONE 的 journal，就整条免检了）。
# journal 宣告 DONE 也算开工——任务都收尾了，不能再拿「还没写计划」当挡箭牌。
task_has_started() {
    local d="$1" p st
    # 目录里除了这三份「任何任务都可能有的」文件之外还有别的东西 → 已经开工。
    # 文件、目录、非 .md 都算：`handoff.md` 和 `research/` 同样说明这个任务在推进。
    for p in "$d"/*; do
        [ -e "$p" ] || continue
        # plan.md 也算「规划产物」：计划落盘（3.5）之后才派执行者（3.5b）、
        # 才有代码，审查（3.8）在代码之后。把 plan.md 当成「已开工」会让
        # 「先提交计划、再提交代码」这条正常路径直接卡死——而卡死的结果不是补审查，
        # 是有人不提交计划，检查反而更弱。
        case "${p##*/}" in prd.md|plan.md|journal.md|review.md) ;; *) return 0 ;; esac
    done
    # 裁决单本身在（哪怕还空着）也算开工：它出现就说明任务已经走到 3.8 了。
    # 少了这一条，`prd + journal(状态空) + 空 review.md` 会因为「没开工」跳过
    # 整份裁决单检查——空裁决单直接放行。
    [ -f "$d/review.md" ] && return 0
    # journal 记了结束状态 → 任务至少跑到收尾了。任何非空状态都算，
    # 不能只认 DONE：`DONE_WITH_CONCERNS` / `BLOCKED` 同样是「跑过了」。
    [ -f "$d/journal.md" ] || return 1
    # 状态只认 gate 头块里的一行（整行精确匹配；四种结束状态是封闭集合），
    # 所以先把范围收在「第一行到第一个 `-->`」之间：正文里写 `status: DONE`
    # 不算开工依据。头块没闭合时 sed 读到 EOF —— 那种文件本来就判红。
    st="$(tr -d '\r' < "$d/journal.md" 2>/dev/null |
          sed -n '1,/^-->$/p' |
          grep -E '^status: (DONE|DONE_WITH_CONCERNS|BLOCKED|NEEDS_CONTEXT)$')"
    [ -n "$st" ]
}

# review.md（裁决单）：只有 T2 / T3 需要。
# 「文件在不在」的判断留在 bash —— 文件都不在的时候，awk 没机会开口。
check_review() {
    local d="$1" f="$d/review.md"
    # 还没开工的任务（3.2 落 prd、3.3 定档位与计划、3.8 出裁决单）不要求裁决单，
    # 否则 T2/T3 任务连「先把 prd 提交一次」都做不到。
    # 裁决单**被删掉**同样要拦：task_has_started 看的是「目录里还有什么」，
    # 一个只剩 plan.md 的 T2 目录会被判成「还没开工」，于是整份 review 检查被跳过。
    # 实测 `git rm review.md` 后提交代码能过。
    if git -C "$root" cat-file -e "HEAD:$f" 2>/dev/null &&
       ! git -C "$root" cat-file -e ":$f" 2>/dev/null; then
        fail "$f: 这份裁决单在 HEAD 里有、这次提交里没了 —— T2/T3 的审查记录不能删（要作废请写进 journal.md 并说明原因）"
        return
    fi
    task_has_started "$d" || return 0
    if [ ! -f "$f" ]; then
        fail "$f: 这个任务的档位是 T2/T3，但缺 review.md（这两档的审查必须由独立子 agent 做，见 docs/agents/任务分级.md）"
        return
    fi
    run_check review "$f"
}

# 本次提交的代码文件，是否属于某个「声明了 T2/T3 但还没裁决单」的在飞任务。
# 只认 plan.md 的「相关文件」——那是唯一把文件和任务连起来的机器可读字段。
check_review_by_scope() {
    local root="$1" d f rel hit t high review_ok
    local -a changed=() dirs=()
    local entry_file="" out_file="${SCOPE_CACHE_OUT:-}" esc_d="" el=""

    # 不限于 MODULE_ROOT：计划里写 `scripts/deploy.sh`、`app/main.py` 的任务同样要有
    # 裁决单。任务目录自己的改动排除在外（那是计划/日志，不是被审的代码）。
    while IFS= read -r f; do
        f="${f%$CR}"
        [ -n "$f" ] || continue
        case "$f" in tasks/*) continue ;; esac
        changed+=("$f")
    done < "$(git -C "$root" -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRD 2>/dev/null | feed)"
    [ "${#changed[@]}" -gt 0 ] || return 0
    if [ -n "$out_file" ]; then
        entry_file="$GATES_TMP/scope.entries"
        : > "$entry_file"
    fi

    # 候选任务取 **HEAD ∪ 索引 ∪ 工作区** 的并集。
    # 只看索引物化树的话：计划不暂存、被 `git rm --cached`、被 skip-worktree、
    # 或者本次提交里顺手归档，任务就从视野里消失，它范围内的代码可以免审进主干
    # （四条都实跑过）。任务一旦声明过 T2/T3，就别想靠「这次没带上它」躲开审查。
    # 注意 `find "$root/tasks"`：这时 cwd 已经是索引物化树，写 `find tasks` 扫的是
    # 临时树而不是工作区——「计划写在磁盘上但忘了 git add」正是这条检查要抓的情形。
    # 三处来源会有重复，下面按已见过的目录名去重（否则同一条违规打印两三次）。
    local seen=" "
    while IFS= read -r f; do
        f="${f#./}"
        case "$f" in tasks/*/plan.md) ;; *) continue ;; esac
        d="${f%/plan.md}"
        case "$seen" in *" $d "*) continue ;; esac
        seen="$seen$d "
        dirs+=("$d")
    done < "$({ git -C "$root" -c core.quotepath=false ls-tree -r --name-only HEAD 2>/dev/null;
             git -C "$root" -c core.quotepath=false ls-files 2>/dev/null;
             find "$root/tasks" -mindepth 2 -maxdepth 2 -name plan.md 2>/dev/null | sed "s|^${root%/}/||"; } | feed)"

    for d in ${dirs[@]+"${dirs[@]}"}; do
        case "$d" in tasks/_template|tasks/_archive/*|tasks/_template/*) continue ;; esac

        # tier 与「相关文件」对**三个版本各判一次，再取并集**。
        # 「先选一个版本」是不行的：HEAD 里是 T2、索引里改成 T1（或把文件列表删空），
        # 单版本判定就只看索引那份，等于把高档声明洗掉。实测两条都能过。
        local -a versions=()
        local v
        for v in ":""$d/plan.md" "HEAD:""$d/plan.md" ; do
            t="$(git -C "$root" cat-file blob "$v" 2>/dev/null)"
            [ -n "$t" ] && versions+=("$t")
        done
        [ -f "$root/$d/plan.md" ] && versions+=("$(cat "$root/$d/plan.md" 2>/dev/null)")
        [ "${#versions[@]}" -gt 0 ] || continue
        if [ -n "${GATE_DEBUG_SCOPE:-}" ]; then
            printf '  [debug] task=%s versions=%s\n' "$d" "${#versions[@]}" >&2
        fi

        # 档位来源要与 task_is_high_tier 一致：plan、prd、切片里**任何一处**声明了
        # T2/T3 就算高档。只看 plan 的话，「prd 写 T2、plan 写 T1」能绕过归属检查。
        high=0
        for v in "${versions[@]}"; do
            if printf '%s\n' "$v" | gate_tier_high; then
                high=1; break
            fi
        done
        if [ "$high" -eq 0 ]; then
            # 档位来源只有三类：plan.md、prd.md、切片（NN-*.md）——与 task_is_high_tier 同一张
            # 名单。把目录里所有 .md 都读会让 journal 里的一行 `tier: T2` 触发审查，
            # 而文档从没把 journal 当档位来源。
            # 每个文件同样读三版本：只读工作区的话，HEAD 里的 T2 被改成 T1 或直接删掉
            # 就能绕开归属检查（实测两条都能过）。
            local tf
            while IFS= read -r tf; do
                [ -n "$tf" ] || continue
                case "$tf" in
                    "$d/plan.md") continue ;;
                    "$d/prd.md"|"$d"/[0-9][0-9][-_]*.md|"$d"/[0-9][-_]*.md) ;;
                    *) continue ;;
                esac
                if [ "$(plan_versions_tier "$root" "$tf")" = "yes" ]; then
                    high=1; break
                fi
            done < "$({ git -C "$root" -c core.quotepath=false ls-files -- "$d" 2>/dev/null;
                     git -C "$root" -c core.quotepath=false ls-tree -r --name-only HEAD -- "$d" 2>/dev/null;
                     find "$root/$d" -maxdepth 1 -name '*.md' 2>/dev/null | sed "s|^${root%/}/||"; } | feed)"
        fi
        [ "$high" -eq 1 ] || continue
        if [ -n "${GATE_DEBUG_SCOPE:-}" ]; then
            printf '  [debug] task=%s high=%s\n' "$d" "$high" >&2
        fi

        # 非空裁决单：三个版本任一处有内容就算有（0 字节不算）
        review_ok=0
        for f in "$d/review.md"; do
            # 「非空」= 有非空白内容。只有空格/换行的裁决单顶不了一次审查。
            # 只认**索引或 HEAD**：一份未跟踪的本地 review.md 不算——那样代码进主干，
            # 审查记录却留在某人的工作区里，主干上永远没有这次审查。
            if git -C "$root" cat-file blob ":$f" 2>/dev/null | grep -q '[^[:space:]]'; then review_ok=1; fi
            if git -C "$root" cat-file blob "HEAD:$f" 2>/dev/null | grep -q '[^[:space:]]'; then review_ok=1; fi
        done
        [ "$review_ok" -eq 1 ] && continue

        # 相关文件同样取三版并集
        local -a rels=()
        for v in "${versions[@]}"; do
            while IFS= read -r rel; do
                rel="${rel%$CR}"
                [ -n "$rel" ] && rels+=("$rel")
            done < "$(printf '%s\n' "$v" | LC_ALL=C awk -v kind=related -f "$AWK_PROG" - 2>/dev/null | feed)"
        done
        [ "${#rels[@]}" -gt 0 ] || continue
        if [ -n "$entry_file" ]; then
            esc_d="$(escape_field "$d")"
            for rel in "${rels[@]}"; do
                printf 'task\t%s\t%s\n' "$esc_d" "$(escape_field "$rel")" >> "$entry_file"
            done
        fi
        # 排障用：GATE_DEBUG_SCOPE=1 时把两侧的候选原样打出来（含字符数）。
        # 只在夹具复现不出、CI 上才红时开——比再猜一轮便宜。
        if [ -n "${GATE_DEBUG_SCOPE:-}" ]; then
            printf '  [debug] task=%s changed=%s rels=%s\n' "$d" "${#changed[@]}" "${#rels[@]}" >&2
            for f in ${changed[@]+"${changed[@]}"}; do
                printf '  [debug] C[len=%s] %s\n' "${#f}" "$f" >&2
            done
            for rel in ${rels[@]+"${rels[@]}"}; do
                printf '  [debug] R[len=%s] %s\n' "${#rel}" "$rel" >&2
            done
        fi
        hit=""
        for f in "${changed[@]}"; do
            for rel in "${rels[@]}"; do
                rel="${rel%/}"
                case "$rel" in
                    # glob 当通配符展开等于让人用 `src/*` 声明一切——但它也没法用作
                    # 归属判据（`case` 里会被当模式）。直接跳过。
                    *'*'*|*'?'*|*'['*) continue ;;
                esac
                case "$f" in
                    "$rel"|"$rel"/*) hit="$f"; break ;;
                esac
            done
            [ -n "$hit" ] && break
        done
        [ -n "$hit" ] || continue
        fail "$d: 本次提交的 $hit 写在这个任务的「相关文件」里，而它是 T2/T3 且还没有非空的 review.md —— 独立审查要在代码进主干之前做完（3.8）。如果这些改动不属于这个任务，把它们拆到自己的提交里（先出裁决单再提交代码，或把计划里的文件范围写准）"
    done
    if [ -n "$out_file" ]; then
        printf 'format=1\ncomplete=1\n' > "$out_file"
        while IFS= read -r el || [ -n "$el" ]; do
            printf '%s\n' "$el"
        done < "$entry_file" >> "$out_file"
    fi
}

# 增量模式用缓存里的「危险任务范围表」匹配本次改动：不重扫全部任务目录。
# 缓存缺失/损坏时退回完整扫描（caller 已经校验过，这里仍保守兜底）。
check_review_by_scope_cached() {
    local root="$1" cache="$2" f line rest etask erel n=0 ok=1 i=0 j=0
    local -a changed=() ct=() cr=()
    local -a seen_up=()
    while IFS= read -r f; do
        f="${f%$CR}"
        [ -n "$f" ] || continue
        case "$f" in tasks/*) continue ;; esac
        changed+=("$f")
    done < "$(git -C "$root" -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRD 2>/dev/null | feed)"
    [ "${#changed[@]}" -gt 0 ] || return 0
    if [ ! -f "$cache" ]; then
        check_review_by_scope "$root"
        return $?
    fi
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        if [ "$n" -eq 1 ]; then
            [ "$line" = "format=1" ] || { ok=0; break; }
            continue
        fi
        if [ "$n" -eq 2 ]; then
            [ "$line" = "complete=1" ] || { ok=0; break; }
            continue
        fi
        case "$line" in
            task$'\t'*) rest="${line#task$'\t'}" ;;
            *) ok=0; break ;;
        esac
        etask="${rest%%$'\t'*}"
        erel="${rest#*$'\t'}"
        [ "$etask" != "$rest" ] || { ok=0; break; }
        [ -n "$etask" ] && [ -n "$erel" ] || { ok=0; break; }
        ct+=("$etask"); cr+=("$erel")
    done < "$cache"
    [ "$n" -ge 2 ] || ok=0
    if [ "$ok" -ne 1 ]; then
        check_review_by_scope "$root"
        return $?
    fi
    local hits=0
    while [ "$i" -lt "${#ct[@]}" ]; do
        local esct="${ct[$i]}"
        local already=0 k=0
        while [ "$k" -lt "${#seen_up[@]}" ]; do
            if [ "${seen_up[$k]}" = "$esct" ]; then already=1; break; fi
            k=$((k + 1))
        done
        if [ "$already" -eq 1 ]; then i=$((i + 1)); continue; fi
        seen_up+=("$esct")
        local task; task="$(unescape_field "$esct")"
        local hit=""
        j=0
        while [ "$j" -lt "${#ct[@]}" ]; do
            if [ "${ct[$j]}" = "$esct" ]; then
                local rel; rel="$(unescape_field "${cr[$j]}")"
                rel="${rel%/}"
                case "$rel" in
                    *'*'*|*'?'*|*'['*) j=$((j + 1)); continue ;;
                esac
                for f in ${changed[@]+"${changed[@]}"}; do
                    case "$f" in
                        "$rel"|"$rel"/*) hit="$f"; break ;;
                    esac
                done
                if [ -n "$hit" ]; then break; fi
            fi
            j=$((j + 1))
        done
        if [ -n "$hit" ]; then
            fail "$task: 本次提交的 $hit 写在这个任务的「相关文件」里，而它是 T2/T3 且还没有非空的 review.md —— 独立审查要在代码进主干之前做完（3.8）。如果这些改动不属于这个任务，把它们拆到自己的提交里（先出裁决单再提交代码，或把计划里的文件范围写准）"
            hits=$((hits + 1))
        fi
        i=$((i + 1))
    done
    return 0
}

# gate 头块里的档位是否是 T2/T3。头块必须在文件第一行、键只有一种写法，
# 所以一条整行精确匹配就够——散文里写「档位: T3」不会再被当成声明。
# 行尾 CR 先删掉：MSYS 的 grep 在文本模式下会吞，Linux / macOS 不会。
# 参数：文件名（可多个）；不带参数时读 stdin。
gate_tier_high() {
    if [ "$#" -gt 0 ]; then
        cat "$@" 2>/dev/null | tr -d '\r' | grep -qx 'tier: T[23]'
    else
        tr -d '\r' | grep -qx 'tier: T[23]'
    fi
}

# 一个文件（相对仓库根）在「索引 / HEAD / 工作区」三个版本里，任一版本的头块声明了
# T2/T3 就返回 yes。用于 prd.md 与切片——它们和 plan.md 一样是档位来源，
# 单版本判定会给「HEAD 写 T2、工作区改 T1」留下后门。
plan_versions_tier() {
    local root="$1" f="$2" v
    for v in ":$f" "HEAD:$f"; do
        if git -C "$root" cat-file blob "$v" 2>/dev/null | gate_tier_high; then
            printf 'yes'; return 0
        fi
    done
    if [ -f "$root/$f" ] && gate_tier_high "$root/$f"; then
        printf 'yes'; return 0
    fi
    printf 'no'
}

# 任务档位是否落在 T2/T3：plan.md / prd.md / 切片里任何一处头块声明了 T2/T3 就算。
# 不能只看 plan.md——档位也可能只写在 prd.md 或切片里；
# prd.md 的 tier 也是同一个键，只写在那里时同样得认。
task_is_high_tier() {
    local d="$1" f
    local files=()
    for f in "$d/plan.md" "$d/prd.md" "$d"/[0-9][-_]*.md "$d"/[0-9][0-9][-_]*.md; do
        [ -f "$f" ] && files+=("$f")
    done
    [ "${#files[@]}" -gt 0 ] || return 1
    gate_tier_high "${files[@]}"
}

# 规模底线：声明的档位不能低于**数得出来**的改动量。
#
# 只查低报，不查高报：高报只是多一次审查，低报是拿「小改动」换免打扰——而 T0 / T1
# 的档位声明不再等人确认之后，低报就是「没人看」的唯一入口。
#
# 6 条信号里能机械化的只有文件数这一条：跨模块 / 动公开接口 / 行为变化 / 不可逆性
# 没有判据，仍然靠人看 diff。只数 $MODULE_ROOT 下的文件——量的是「改了多少代码」，
# 文档、tasks/ 不算。阈值对齐 docs/agents/任务分级.md 的 6 条信号表：文件数 ≥ 4 → T2 起。
#
# 只在 --staged 跑：全量自查没有「这次提交」这个基准。${3}… = 本次改动涉及的任务目录。

# 数 $MODULE_ROOT 下从 ${1}（可为空 = 只看索引）到索引的改动文件数。
# -M：重命名算一次（和 `git diff --stat` 的文件数口径一致）；不认的话一次
# src/a → src/b 会被数成 2 个文件，小改动被误判成 T2。
count_code_changes() {
    local from="$1" root="$2" n=0 p range=()
    [ -n "$from" ] && range=("$from")
    while IFS= read -r p; do
        case "$p" in "${MODULE_ROOT%/}"/*) ;; *) continue ;; esac
        # 只数**代码**。模块根下也可能放文档、图片、快照；把它们算进「改了 4 个文件
        # 就是 T2」，会让「补 4 篇文档」被当成大改动。用法注释写的就是「文档不计」。
        case "${p##*.}" in
            md|markdown|txt|rst|png|jpg|jpeg|gif|svg|webp|ico|pdf|csv|json|yml|yaml) continue ;;
        esac
        n=$((n + 1))
    done < "$(git -c core.quotepath=false -C "$root" diff --cached --name-only -M \
             --diff-filter=ACMRD ${range[@]+"${range[@]}"} -- "${MODULE_ROOT%/}" 2>/dev/null | feed)"
    printf '%s' "$n"
}

scale_cache_add() { # $1=entry file $2=task dir $3=base commit $4=count
    [ -n "$1" ] && [ -n "$3" ] || return 0
    printf 'task\t%s\t%s\t%s\n' "$(escape_field "$2")" "$3" "$4" >> "$1"
}

check_scale() {
    local staged="$1" root="$2"; shift 2
    [ "$staged" -eq 1 ] || return 0
    # 索引里没有代码改动 ⇒ 没有「这次提交」可判。
    # 不短路的话，下面按任务累计的分支算的是 base→索引；索引等于 HEAD 时
    # 那就是「该任务开始以来的全部改动」，历史 T0/T1 任务一律 ≥4 ⇒ 空跑必红。
    git -C "$root" diff --cached --quiet -- "${MODULE_ROOT%/}" 2>/dev/null && return 0
    local d base n max=0 max_dir="" who
    # 空树的 SHA：任务起点那个提交本身就是根提交时，`base^` 不存在，
    # 从空树算起才等同于「这个任务从零开始」。
    local empty_tree=4b825dc642cb6eb9a060e54bf8d69288fbee4904
    local cands=("$@")
    local entry_file="" rawbase="" already=0 j=0 line=""
    local -a recorded=()
    if [ -n "${SCALE_CACHE_OUT:-}" ]; then
        entry_file="$GATES_TMP/scale.entries"
        : > "$entry_file"
    fi
    # 声明了 T2/T3 就免检——但**只有真写了计划的任务**才算数。
    # 否则 prd 里写一行 `T2`、再放一份空 journal，同一次提交 6 个 src 文件就全绿：
    # 没有 plan.md 就没有 3.4 的批准，也没有可审的对象，这个豁免没有任何依据。
    for d in ${cands[@]+"${cands[@]}"}; do
        if task_is_high_tier "$d"; then
            if [ -f "$d/plan.md" ]; then
                return 0
            fi
            fail "$d: 声明了 T2/T3，但没有 plan.md —— 没有计划就没有批准，也没有可审的对象。把计划落盘（3.3 / 3.5），或者这些改动不属于这个任务"
            return 0   # 已经报过，别再叠一条规模违规
        fi
    done
    if [ "${#cands[@]}" -eq 0 ]; then
        # 这次提交没碰任何任务目录——最常见的是「计划先提交、代码后提交」。
        # 这时不能只看本次索引：把 T2 的活拆成两次提交就能溜过去。
        # 但也不能退回「所有在飞任务」然后见到 T2 就让位——那样仓库里躺着一个
        # 没归档的 T2 任务，规模底线就永久失效。只累计**声明为 T0/T1** 的任务。
        #
        # 起点是「本次索引自己的改动数」：仓库里只有 T2/T3 在飞时（T0 不建目录，
        # 所以这是常态），没有任何 T0/T1 任务可以归属，这几处改动仍然要有人认领。
        max="$(count_code_changes "" "$root")"
        for d in "$root"/tasks/*/; do
            d="${d%/}"; d="${d#"$root"/}"
            # 模板目录不是任务：它的 plan.md 头块里 `tier:` 是空的，不算 T2/T3，
            # 而它的起点是脚手架落地那次提交——于是「累计」把项目至今的全部
            # src 改动都算进一个假任务里，任何只改代码的提交都被拦。
            case "$d" in tasks/_template) continue ;; esac
            [ -f "$root/$d/plan.md" ] || continue
            task_is_high_tier "$d" && continue
            rawbase="$(git -C "$root" log --diff-filter=A --format=%H -1 -- "$d/plan.md" 2>/dev/null)"
            base="$rawbase"
            [ -n "$base" ] || continue
            base="$(git -C "$root" rev-parse -q --verify "$base^" 2>/dev/null || printf '%s' "$empty_tree")"
            n="$(count_code_changes "$base" "$root")"
            scale_cache_add "$entry_file" "$d" "$rawbase" "$n"
            recorded+=("$d")
            if [ "$n" -gt "$max" ]; then max="$n"; max_dir="$d"; fi
        done
        n="$max"
    else
        # 按**任务**累计，不按单次提交：从 plan.md 进入历史的那次提交之前算起。
        # 只量本次 diff 的话，把 T2 的活拆成两次提交就能溜过去——而「一个任务
        # 对应一个主要提交」本来就是 tasks/README.md 的约定。
        for d in ${cands[@]+"${cands[@]}"}; do
            rawbase="$(git -C "$root" log --diff-filter=A --format=%H -1 -- "$d/plan.md" 2>/dev/null)"
            base="$rawbase"
            if [ -n "$base" ]; then
                base="$(git -C "$root" rev-parse -q --verify "$base^" 2>/dev/null || printf '%s' "$empty_tree")"
            fi
            n="$(count_code_changes "$base" "$root")"
            already=0; j=0
            while [ "$j" -lt "${#recorded[@]}" ]; do
                [ "${recorded[$j]}" = "$d" ] && { already=1; break; }
                j=$((j + 1))
            done
            if [ "$already" -eq 0 ]; then
                scale_cache_add "$entry_file" "$d" "$rawbase" "$n"
                recorded+=("$d")
            fi
            if [ "$n" -gt "$max" ]; then max="$n"; max_dir="$d"; fi
        done
        # 其余在飞的 T0/T1 任务也写进缓存，下次增量代码提交才能只用上界。
        for d in "$root"/tasks/*/; do
            d="${d%/}"; d="${d#"$root"/}"
            case "$d" in tasks/_template) continue ;; esac
            [ -f "$root/$d/plan.md" ] || continue
            task_is_high_tier "$d" && continue
            already=0; j=0
            while [ "$j" -lt "${#recorded[@]}" ]; do
                [ "${recorded[$j]}" = "$d" ] && { already=1; break; }
                j=$((j + 1))
            done
            [ "$already" -eq 0 ] || continue
            rawbase="$(git -C "$root" log --diff-filter=A --format=%H -1 -- "$d/plan.md" 2>/dev/null)"
            [ -n "$rawbase" ] || continue
            base="$(git -C "$root" rev-parse -q --verify "$rawbase^" 2>/dev/null || printf '%s' "$empty_tree")"
            n="$(count_code_changes "$base" "$root")"
            scale_cache_add "$entry_file" "$d" "$rawbase" "$n"
            recorded+=("$d")
        done
        n="$max"
    fi
    if [ -n "$entry_file" ] && [ -n "${SCALE_CACHE_OUT:-}" ]; then
        printf 'format=1\ncomplete=1\n' > "$SCALE_CACHE_OUT"
        while IFS= read -r line || [ -n "$line" ]; do
            printf '%s\n' "$line"
        done < "$entry_file" >> "$SCALE_CACHE_OUT"
    fi
    [ "$n" -ge 4 ] || return 0
    # 报出是哪个任务超的：仓库里几十个 T0/T1 任务时，只说「这个任务」等于让人手算。
    # 没有可归属的任务（改动全在本次索引里）时主语换成「本次改动」，别再拼出
    # 「任务 （本次改动） 的…」这种半句话。
    if [ -n "$max_dir" ]; then
        who="任务 $max_dir"
    else
        who="本次改动"
    fi
    fail "$who 的代码改动累计 $n 个 $MODULE_ROOT 下的文件，但没有声明 T2/T3 —— 按 docs/agents/任务分级.md 的 6 条信号，文件数 ≥ 4 就是 T2。把 plan.md 头块的 tier 改成 \`tier: T2\` 并补 review.md（3.4 批准 + 3.8 独立审查）；如果这些文件分属别的任务，说明这个提交混了多个任务，按「一个任务一个提交」拆开"
}

# ---------------------------------------------------------------- 架构

# 模块根：这个目录的直接子目录就是模块。项目布局不同时改这里，
# 或用环境变量覆盖：MODULE_ROOT=app bash scripts/check-gates.sh
MODULE_ROOT="${MODULE_ROOT:-src}"

# `## 模块划分` 表第 2 列声明的路径，去掉反引号与尾斜杠。
# 表本身的解析在 check-gates.awk 的 kind=modules 里——和逐文件检查共用同一套
# 注释剥离，省得两处对「注释算不算内容」有不同看法。
declared_module_paths() {
    LC_ALL=C awk -v kind=modules -f "$AWK_PROG" "$1" | sort -u
}

# 目录与路径的**存在性**以工作区为准，不取索引：索引里没有「空目录」这个概念，
# 而 src/ 恰恰是空的 —— 只看索引会在首次提交时误报「src 不存在」。
# 表的内容取索引版本（见 check_architecture）。
# 模块根下的子目录。在**哪棵树**里找，由调用方决定：全量模式 cd 在仓库里，
# 暂存模式 cd 在索引物化出的临时树里 —— 各自看各自该看的那份内容。
# 只算**非空**目录：
#   - 空目录 git 根本不跟踪，声明它会被规则 1 判「声明了却不存在」，
#     不声明又违反规则 2 —— 两头堵死。它本来也不是模块。
# 点目录和被 .gitignore 命中的不算：src/.cache 既进不了提交，也不该进模块表。
# 输出已按 norm_path 的规则归一（规则 2 直接拿它比，不再逐个归一）。
# $3 = 归一后的模块根，$4 = 1 表示 Windows 大小写折叠。
#
# 为什么批量：以前每个子目录起一次 `git ls-files`（还靠 `head -n 1` 截断），
# 每次都要扫一遍索引；MSYS 上单次 fork 约 40 ms，210 个目录实测 16 s，而表里
# 只写宽路径时这些结果全被覆盖判定吃掉——纯空转。现在一次 find + 一次 ls-files。
arch_module_dirs() {
    local staged="$1" root="$2" mr="$3" fold="$4" t
    [ -d "$MODULE_ROOT" ] || return 0
    t="$(mktemp -d "$GATES_TMP/arch.XXXXXX")" || return 1
    # 目录清单：只列一次、只归一次。sed 脚本与 norm_path 逐条对应
    # （反斜杠、反复剥离前导 `./`、压连续斜杠、去掉中间的 `/./`、去尾斜杠）。
    find "$MODULE_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null \
        | sed -e 's|\\|/|g' -e ':a' -e 's|^\./||' -e 'ta' \
              -e 's|//*|/|g' -e 's|/\./|/|g' -e 's|/$||' \
        | LC_ALL=C sort -u > "$t/dirs"
    if [ "$fold" -eq 1 ]; then
        tr 'A-Z' 'a-z' < "$t/dirs" > "$t/folded" && mv "$t/folded" "$t/dirs"
    fi
    # 「有没有内容」一次问完。不算的目录与旧实现一致：
    #   - 空目录 / 只含空子目录：git 不跟踪空目录，clone 之后它就不在
    #   - 只装着被 ignore 的文件的目录（`src/logs/` 下只有 *.log）
    #   - 符号链接：find -type d 不列它，交集里自然没有
    # 子模块算：find 列出目录，ls-files 列出 gitlink 路径 `mr/name`（没有后续斜杠），
    # 交集里有它 —— 与旧实现一致。
    # 目录列表来自 cwd（暂存模式是索引物化出的临时树），但「有没有内容」必须问
    # 真正的仓库：临时树不是 git 仓库，在那儿跑 git 会失败并静默返回空。
    # `-z` + `tr`：不带 `-z` 时 git 会对含制表符 / 引号 / 反斜杠的路径做 C-quote
    # （`"src/main/a\tb"`），前缀匹配失配，那个目录就从「有内容」里消失，架构规则 2
    # 对它假绿。NUL 不直接喂给 awk（`RS="\0"` 不是可移植写法）：先转成换行；
    # 含换行的文件名最多被切成不匹配任何目录的碎片，不会造成假绿。
    if [ "$staged" -eq 1 ]; then
        git -C "$root" -c core.quotepath=false ls-files -z -c -- "$MODULE_ROOT" 2>/dev/null | tr '\000' '\n' > "$t/files" || :
    else
        git -C "$root" -c core.quotepath=false ls-files -z -co --exclude-standard -- "$MODULE_ROOT" 2>/dev/null | tr '\000' '\n' > "$t/files" || :
    fi
    # 交集在 awk 里做：`find` 给真实存在的直接子目录，`ls-files` 给有内容的路径。
    # `mr` 为空或 `.` 时没有前缀可切，直接取第一段（模块根本身就是仓库根）。
    LC_ALL=C awk -v mr="$mr" -v fold="$fold" -v dfile="$t/dirs" '
        FILENAME == dfile { want[$0] = 1; next }
        {
            p = $0
            if (fold) p = tolower(p)
            pre = (mr == "" || mr == ".") ? "" : mr "/"
            if (pre == "") { rest = p }
            else {
                if (index(p, pre) != 1) next
                rest = substr(p, length(pre) + 1)
            }
            i = index(rest, "/")
            seg = (i ? substr(rest, 1, i - 1) : rest)
            if (seg == "" || substr(seg, 1, 1) == ".") next
            d = (mr == "" || mr == ".") ? seg : mr "/" seg
            if (d in want) have[d] = 1
        }
        END { for (d in have) print d }' "$t/dirs" "$t/files" | LC_ALL=C sort -u
    rm -rf "$t"
}

arch_path_exists() { [ -e "$1/$2" ]; }

# 模块表 vs 实际目录，双向比对。防两件事：模块被改名 / 移动 / 删除而表没跟着改，
# 以及新加了模块目录却没进表。
#
# 覆盖语义：声明的路径覆盖它自己、它的祖先和它的后代。所以表里写 `src` 等于
# 「整个 src 当一个模块」，子目录不再逐个要求；写具体子目录，则新加的子目录必须进表。
check_architecture() {
    local staged="$1" root="$2"
    local doc="docs/architecture.md"

    if [ "$staged" -eq 1 ]; then
        # 暂存模式下 cwd 是索引物化出的整棵树。
        # 只看**这次提交里**的架构表。以前在「索引和 HEAD 都没有」时会拷一份工作区版本
        # 进物化树，那会造成双向失真：提交里其实没有这个文件，闸门却按工作区那份放行
        # （`git rm --cached` 后提交能过、断链进主干）；而同一个文件又会让 check_links
        # 把「提交里不存在」的路径当成存在。索引里没有就是没有，直接报「不存在」。
        doc="$check_tree_tmp/docs/architecture.md"
    fi

    if [ ! -f "$doc" ]; then
        fail "docs/architecture.md 不存在"
        return
    fi

    local declared
    declared="$(declared_module_paths "$doc")"
    if [ -z "$declared" ]; then
        fail "docs/architecture.md 的「## 模块划分」表里没有声明任何模块"
        return
    fi

    # 模块根不存在 ⇒ 架构比对和规模底线都在空转，「闸门通过」是假的。
    # 不能 fail：`src/` 是空目录，git 不跟踪空目录，刚 clone 的仓库里它就不在。
    # 但必须说出来 —— 代码不在 src/ 的项目（`uv init`、`create-next-app` 的 app/）
    # 会得到一个全绿的闸门，而什么都没查。
    if [ ! -d "$root/$MODULE_ROOT" ]; then
        note "模块根 \`$MODULE_ROOT\` 不存在：模块表比对与规模底线都不生效。代码不在这个目录时，用 \`MODULE_ROOT=<真实目录> bash scripts/check-gates.sh\`，或改脚本里 MODULE_ROOT 的默认值。"
    fi

    # 路径归一化：`./src/a`、`.\src\a`、`src//a`、`src/a/` 都是同一个目录。
    # 不归一的话，表里换一种合法写法就会被判成「表里没有它」——规则 1 用 -e 认它，
    # 规则 2 用字符串比却不认，同一份表出现两种结论。
    # Windows（MSYS/Cygwin）的文件系统大小写不敏感，`src/Auth` 与 `src/auth` 是同一
    # 个目录，比较时折成小写；Linux/macOS 上大小写不同就是两个目录，不能折。
    local fold=0
    case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*) fold=1 ;; esac
    norm_path() {
        local v="$1"
        v="${v//\\//}"                       # 反斜杠 → 斜杠
        while [ "${v#./}" != "$v" ]; do v="${v#./}"; done
        # 连续斜杠压成一个。注意是压成 `/`，不是删掉——删掉会把 `src//a` 变成
        # `srca`，成了另一个路径（这条曾经是真实 bug）。
        v="$(printf '%s' "$v" | sed 's|//*|/|g')"
        # 中间的 `./` 段（`src/./a`）
        v="$(printf '%s' "$v" | sed 's|/\./|/|g')"
        v="${v%/}"
        [ "$fold" -eq 1 ] && v="$(printf '%s' "$v" | tr 'A-Z' 'a-z')"
        printf '%s' "$v"
    }
    local -a decl_norm=()
    local pn
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        pn="$(norm_path "$p")"
        [ -n "$pn" ] || continue
        decl_norm+=("$pn")
    done <<< "$declared"

    # 规则 1：声明的路径必须真实存在。
    # 例外：模块根本身（及它的祖先）不查 —— `src/` 是空目录，git 不跟踪空目录，
    # clone 之后它就不在了，而 Phase 2 的模块表正要求写宽路径 `src`。
    # 这条要是报错，新 clone 的仓库会卡到「所有提交都过不去」。
    local mr_norm
    mr_norm="$(norm_path "$MODULE_ROOT")"
    for p in ${decl_norm[@]+"${decl_norm[@]}"}; do
        [ -n "$p" ] || continue
        case "$mr_norm/" in "$p/"*) continue ;; esac
        arch_path_exists "$root" "$p" \
            || fail "docs/architecture.md 声明了模块「${p}」，但它不存在"
    done

    # 规则 2：$MODULE_ROOT 下的直接子目录必须被某个声明覆盖。
    #
    # 宽声明（表里写了模块根本身或它的祖先）时这条**恒真**：每个子目录都以
    # `$mr_norm/` 开头，一定落在声明路径之下。不短路的话，每个子目录还要一次
    # `git ls-files` 加一次归一化——25k 文件 / 210 个目录实测 67 s，全是空转。
    # 声明写成 `.` 时不算宽：规则 1 的豁免不认它，旧实现的覆盖判定也不认，
    # 短路会让这条检查从「报」变成「不报」。
    local wide=0
    for p in ${decl_norm[@]+"${decl_norm[@]}"}; do
        [ -n "$p" ] || continue
        [ "$p" = "." ] && continue
        case "$mr_norm/" in "$p/"*) wide=1; break ;; esac
    done

    if [ "$wide" -eq 0 ]; then
        local d covered q
        # arch_module_dirs 的输出已按 norm_path 归一，这里不再逐个归一。
        while IFS= read -r d; do
            [ -n "$d" ] || continue
            covered=0
            for q in ${decl_norm[@]+"${decl_norm[@]}"}; do
                case "$q/" in "$d/"*) covered=1; break ;; esac
                case "$d/" in "$q/"*) covered=1; break ;; esac
            done
            [ "$covered" -eq 1 ] \
                || fail "「${d}」是 $MODULE_ROOT 下的模块目录，但 docs/architecture.md 的模块表里没有它"
        done < "$(arch_module_dirs "$staged" "$root" "$mr_norm" "$fold" | feed)"
    fi

    # 提示（不是失败）：表里全是宽声明时，规则 2 永远不触发——新增模块目录不会被检查。
    # 只在全量自查时报；--staged 每次提交都跑，不适合反复提示。
    if [ "$staged" -eq 0 ]; then
        local specific=0
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            p="${p%/}"          # `src/` 与 `src` 是同一种声明，先去掉尾斜杠
            case "$p" in
                "$MODULE_ROOT"/*) specific=1; break ;;
            esac
        done <<< "$declared"
        if [ "$specific" -eq 0 ]; then
            note "模块表只声明了宽路径（$MODULE_ROOT 本身或它的祖先），所以「$MODULE_ROOT 下新增子目录」这条检查当前不会触发。"
            note "项目长大之后，把表拆成具体子模块（如 $MODULE_ROOT/auth、$MODULE_ROOT/billing），让这条检查生效。"
        fi
    fi
}

# 校验「临时树里的内容 == 索引 blob」。不一致就返回 1（调用方中止）。
# 用 `git hash-object --path=…` 而不是直接比字节：它走 clean 过滤器，与 git 建
# 索引时的口径一致（core.autocrlf=true 的仓库里，物化出来的 CRLF 文件哈希仍等于
# LF blob）。这既能容忍换行归一，又能抓出 smudge 造假。
verify_materialized() {
    local root="$1" tree="$2" mode sha path gitdir
    local -a paths=() shas=()
    local -a missing=() present=() present_sha=()
    local line has_nl=0

    # 用 `-z` 读：没有它，含空格/引号/换行的路径会被 C-quote 成 `"a b"` 这类字符串，
    # 在物化树里当然找不到，于是每次 --staged 都 exit 2（POSIX 上合法文件名）。
    while IFS= read -r -d '' line; do
        [ -n "$line" ] || continue
        # 格式是 `<mode> <sha> <stage>\t<path>`：**三段空格 + 一个制表符**。
        mode="${line%% *}"
        line="${line#* }"; sha="${line%% *}"
        path="${line#*$'\t'}"
        [ "$path" != "$line" ] || continue            # 没有制表符：不是标准 ls-files -s 行
        case "$mode" in
            160000) continue ;;                        # 子模块：没有 blob 可比
            120000) continue ;;                        # 符号链接：内容不在文件里，-f 判不了
        esac
        case "$path" in
            # `hash-object --stdin-paths` 按**行**读输入：含换行的合法 POSIX 文件名
            # 会被拆成两行，数量对不上就整次中止。这里先记下来，下面的存在性核对
            # 退回逐条判，并给出提示。
            *'
'*) has_nl=1 ;;
        esac
        paths+=("$path"); shas+=("$sha")
    done < "$(git -C "$root" ls-files -s -z 2>/dev/null | feed)"

    local i n="${#paths[@]}"
    [ "$n" -gt 0 ] || return 0

    # (1) 存在性：checkout-index 会跳过 skip-worktree（稀疏检出正是靠这个位），
    # 被跳过的 plan.md / 任务目录会从视野里整个消失，而提交照进。
    #
    # 批量比对：逐文件 `[ -f ]` 在 25k 文件上实测 13 s（bash 内建也要 0.5 ms/次），
    # `printf` + `find` + `sort` + `comm` 几个进程就够。含换行的路径没法按行比较，
    # 出现时退回逐条判（`hash-object --stdin-paths` 本来就按行读、要跳过它们）。
    if [ "$has_nl" -eq 0 ]; then
        printf '%s\n' "${paths[@]}" | LC_ALL=C sort > "$GATES_TMP/exist.want"
        ( cd "$tree" && find . -type f -print 2>/dev/null | sed 's|^\./||' | LC_ALL=C sort ) \
            > "$GATES_TMP/exist.have"
        while IFS= read -r line; do
            [ -n "$line" ] && missing+=("$line")
        done < "$(LC_ALL=C comm -23 "$GATES_TMP/exist.want" "$GATES_TMP/exist.have" | feed)"
        if [ "${#missing[@]}" -eq 0 ]; then
            present=("${paths[@]}"); present_sha=("${shas[@]}")
        fi
    fi
    if [ "$has_nl" -eq 1 ] || [ "${#missing[@]}" -gt 0 ]; then
        # 慢路径：只在「批量比出了缺失」或「路径含换行」时走。三个数组都重建，
        # 免得和批量那一步的结果叠加。
        missing=(); present=(); present_sha=()
        for ((i = 0; i < n; i++)); do
            case "${paths[i]}" in
                *'
'*) note "路径含换行，跳过内容核对：${paths[i]}"; continue ;;
            esac
            if [ -f "$tree/${paths[i]}" ]; then
                present+=("${paths[i]}"); present_sha+=("${shas[i]}")
            else
                missing+=("${paths[i]}")
            fi
        done
    fi

    # (2) 内容：**必须**核对。checkout-index 会套 smudge 过滤器（实测：索引 blob 是
    # `AAA`，物化出来可以是 `BBB`），于是检查器看到的是被洗白的 plan / review /
    # architecture，而提交进去的是另一份。一次批量 `hash-object` 就够——逐个文件起
    # 进程的做法在 Windows 上是 3 秒/文件，批量是 0.1 秒/30 文件。
    local -a forged=()
    if [ "${#present[@]}" -gt 0 ]; then
        gitdir="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null)"
        if [ -z "$gitdir" ]; then
            # Git < 2.13 没有 --absolute-git-dir（Ubuntu 16.04 的 2.7 就是）
            local gd
            gd="$(git -C "$root" rev-parse --git-dir 2>/dev/null)"
            case "$gd" in
                "") ;;
                /*|[A-Za-z]:/*) gitdir="$gd" ;;
                *) gitdir="$(cd "$root/$gd" 2>/dev/null && pwd)" ;;
            esac
        fi
        if [ -z "$gitdir" ]; then
            printf '  [x] 取不到 .git 目录，无法核对索引内容\n' >&2
            return 1
        fi
        local -a got=()
        while IFS= read -r line; do got+=("$line"); done < "$({
            cd "$tree" || exit 1
            printf '%s\n' "${present[@]}" |
                GIT_DIR="$gitdir" GIT_WORK_TREE="$tree" git hash-object --stdin-paths 2>/dev/null
        } | feed)"
        if [ "${#got[@]}" -ne "${#present[@]}" ]; then
            printf '  [x] 无法对索引内容求哈希（%s 个文件只拿到 %s 个）\n' "${#present[@]}" "${#got[@]}" >&2
            return 1
        fi
        for ((i = 0; i < ${#present[@]}; i++)); do
            [ "${got[i]}" = "${present_sha[i]}" ] || forged+=("${present[i]}")
        done
    fi

    if [ "${#missing[@]}" -gt 0 ] || [ "${#forged[@]}" -gt 0 ]; then
        if [ "${#missing[@]}" -gt 0 ]; then
            printf '  [x] 索引里有、物化树里没有（skip-worktree / 稀疏检出？）：\n' >&2
            printf '        %s\n' "${missing[@]:0:10}" >&2
        fi
        if [ "${#forged[@]}" -gt 0 ]; then
            printf '  [x] 物化出来的内容与索引 blob 不同（smudge 过滤器改写了内容？）：\n' >&2
            printf '        %s\n' "${forged[@]:0:10}" >&2
        fi
        printf '  检查的内容必须等于提交的内容。先关掉相关过滤/标记（\`git config --unset filter.<name>.smudge\`、\n' >&2
        printf '  \`git update-index --no-skip-worktree <path>\`）再提交；这几种状态下的「通过」没有意义。\n' >&2
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------- 主流程辅助

# 把索引物化到临时树并逐条核对（原来的 main 内联代码，抽成函数才能纳入单项超时）。
prepare_index() {
    mkdir -p "$check_tree_tmp" 2>/dev/null || {
        printf '  [x] 无法创建临时物化目录\n' >&2
        return 1
    }
    if ! git -C "$root" checkout-index -a --prefix="$check_tree_tmp/" 2>/dev/null; then
        printf '  [x] 无法把 git 索引物化到临时目录（checkout-index 失败），--staged 中止\n' >&2
        return 1
    fi
    if ! verify_materialized "$root" "$check_tree_tmp"; then
        printf '  [x] 无法可信地物化 git 索引（工作区与索引不一致，见上），--staged 中止\n' >&2
        return 1
    fi
    return 0
}

# 全量自查专属：钩子配置 / 可执行位 / 钩子缺失。
check_hooks_config() {
    local hp hp_norm f
    hp="$(git -C "$root" config core.hooksPath 2>/dev/null)"
    hp_norm="${hp%/}"
    case "$hp_norm" in
        ./.githooks) hp_norm=".githooks" ;;
    esac
    if [ -n "$hp_norm" ] && [ "$hp_norm" != ".githooks" ]; then
        case "$hp_norm" in /*|[A-Za-z]:/*)
            if [ "$(cd "$hp_norm" 2>/dev/null && pwd)" = "$(cd "$root/.githooks" && pwd)" ]; then
                hp_norm=".githooks"
            fi ;;
        esac
    fi
    if [ "$hp_norm" != ".githooks" ]; then
        note "core.hooksPath 不是 .githooks（当前：${hp:-未设置}）：提交前闸门不会自动执行。跑一次 \`git config core.hooksPath .githooks\`。"
    fi
    case "$(uname -s 2>/dev/null)" in
        MINGW*|MSYS*|CYGWIN*) ;;
        *)
            for f in .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push; do
                [ -f "$root/$f" ] || continue
                [ -x "$root/$f" ] ||
                    fail "$f 没有可执行位（工作区）—— git 会静默跳过它。跑 \`chmod +x $f\`"
            done
            ;;
    esac
    for f in .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push; do
        [ -f "$root/$f" ] || continue
        if [ -n "$(git -C "$root" ls-files -s -- "$f" 2>/dev/null | LC_ALL=C awk '$1 != "100755"')" ]; then
            fail "$f 在索引里不是可执行文件（100755）—— clone 到 Linux / macOS 后 git 会静默跳过这个钩子。跑 \`git update-index --chmod=+x $f\`"
        fi
    done
    if [ "$hp_norm" = ".githooks" ] &&
       { [ ! -f "$root/.githooks/pre-commit" ] ||
         ! git -C "$root" cat-file -e :.githooks/pre-commit 2>/dev/null ||
         [ ! -f "$root/.githooks/pre-merge-commit" ] ||
         ! git -C "$root" cat-file -e :.githooks/pre-merge-commit 2>/dev/null ||
         [ ! -f "$root/.githooks/pre-push" ] ||
         ! git -C "$root" cat-file -e :.githooks/pre-push 2>/dev/null; }; then
        fail "core.hooksPath 指向 .githooks，但 .githooks/{pre-commit,pre-merge-commit,pre-push} 有缺失（工作区或索引）—— 对应入口（commit / merge / push）的闸门不会执行（git 找不到钩子就静默跳过）。恢复它们（\`git checkout -- .githooks/\`）再继续"
    fi
}

# ---------------------------------------------------------------- 条件层：画像 / 漂移 / 触发 / 敏感路径

# 画像键值解析（当前工作目录 = --staged 的索引物化树或全量工作区根）。
# 文件缺失时只关条件层（旧项目不拦截）；语法与缺键由 awk kind=profile 报。
profile_load() {
    PROFILE_EXISTS=0; PROFILE_ONLINE=no; PROFILE_DATA=no; PROFILE_AUTH=no; PROFILE_RELEASE=no
    [ -f docs/project-profile.md ] || return 0
    PROFILE_EXISTS=1
    local line val in_hdr=0
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$CR}"
        if [ "$in_hdr" -eq 0 ]; then
            [ "$line" = "<!-- gate" ] && in_hdr=1
            continue
        fi
        [ "$line" = "-->" ] && break
        case "$line" in
            online_service:*)
                val="${line#online_service:}"; val="$(trim_ws "$val")"
                [ "$val" = "yes" ] && PROFILE_ONLINE=yes || PROFILE_ONLINE=no ;;
            existing_data:*)
                val="${line#existing_data:}"; val="$(trim_ws "$val")"
                [ "$val" = "yes" ] && PROFILE_DATA=yes || PROFILE_DATA=no ;;
            auth:*)
                val="${line#auth:}"; val="$(trim_ws "$val")"
                [ "$val" = "yes" ] && PROFILE_AUTH=yes || PROFILE_AUTH=no ;;
            public_release:*)
                val="${line#public_release:}"; val="$(trim_ws "$val")"
                [ "$val" = "yes" ] && PROFILE_RELEASE=yes || PROFILE_RELEASE=no ;;
        esac
    done < docs/project-profile.md
    return 0
}

path_is_data_trigger() {
    local p
    p="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
    case "$p" in
        migrations/*|migration/*|*/migrations/*|*/migration/*|*schema*.sql|*.prisma|db/migrations/*|*/db/migrations/*|alembic/*|*/alembic/*|flyway/*|*/flyway/*)
            return 0 ;;
    esac
    return 1
}
path_is_release_trigger() {
    local p
    p="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
    case "$p" in
        changelog*|*/changelog*|release/*|*/release/*|.github/workflows/release*|*/release-*.yml|*/release-*.yaml|version.txt|*/version.txt)
            return 0 ;;
    esac
    return 1
}
# auth / 支付 / 密钥路径：按路径段或文件名识别，避免 *auth* 误伤 author、token 误伤 tokenizer。
path_is_auth_sensitive() {
    local p
    p="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
    case "$p" in
        auth/*|*/auth/*|auth.*|*/auth.*|*/auth-*|*/authentication/*|*/authorization/*|\
        login/*|*/login/*|*/login.*|*/signin*|*/oauth*|*/session/*|*/session.*|\
        permission/*|*/permission/*|permissions/*|*/permissions/*|*/rbac/*|\
        payment/*|*/payment/*|payment.*|*/payment-*|billing/*|*/billing/*|checkout/*|*/checkout/*|\
        stripe/*|*/stripe/*|paypal/*|*/paypal/*|\
        secret/*|*/secret/*|*/secret.*|secrets/*|*/secrets/*|\
        credential/*|*/credential/*|credentials/*|*/credentials/*|\
        token/*|*/token/*|*/token.*|*/token-*|tokens/*|*/tokens/*)
            return 0 ;;
    esac
    return 1
}
path_is_auth_trigger() { path_is_auth_sensitive "$1"; }
path_is_nonfunc_trigger() {
    local p
    p="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
    case "$p" in
        *.css|*.scss|*.sass|*.less|*.html|*.htm|*.vue|*.svelte|*.jsx|*.tsx)
            return 0 ;;
    esac
    return 1
}
is_lockfile_name() {
    case "$1" in
        package-lock.json|npm-shrinkwrap.json|pnpm-lock.yaml|yarn.lock|bun.lock|bun.lockb|Cargo.lock|poetry.lock|uv.lock|go.sum|Gemfile.lock|composer.lock|Pipfile.lock|flake.lock|pubspec.lock|packages.lock.json)
            return 0 ;;
    esac
    return 1
}

# 敏感路径：auth / 支付 / CI 配置 / 闸门与画像文件。任务目录与普通文档不算。
is_sensitive_path() {
    local lc
    lc="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
    case "$lc" in
        tasks/*) return 1 ;;
        docs/project-profile.md|gate.conf|scripts/check-gates.sh|scripts/check-gates.awk|.githooks/*|.github/workflows/*|.gitlab-ci.yml|.circleci/*|azure-pipelines.yml|jenkinsfile|.travis.yml)
            return 0 ;;
        docs/*) return 1 ;;
    esac
    path_is_auth_sensitive "$lc"
}

# 读取 `## 豁免` 段里的某条项：输出 active / expired / invalid / none。
profile_exemption_state() { # $1=file $2=signal $3=today
    [ -f "$1" ] || { printf 'none'; return 0; }
    LC_ALL=C awk -v sig="$2" -v today="$3" '
        function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
        function evaluate() {
            if (item != sig || state == "active") return
            if (reason == "" || date !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) {
                if (state == "") state = "invalid"
                return
            }
            if (today == "" || date >= today) state = "active"
            else if (state != "active") state = "expired"
        }
        /^## 豁免/ { insec = 1; next }
        /^## / { if (insec) { evaluate(); insec = 0 } }
        insec && /^[ \t]*- \*\*项\*\*:/ { evaluate(); item = $0; sub(/^[^:]*:[ \t]*/, "", item); item = trim(item); reason = ""; date = ""; next }
        insec && /^[ \t]*- \*\*理由\*\*:/ { reason = $0; sub(/^[^:]*:[ \t]*/, "", reason); reason = trim(reason); next }
        insec && /^[ \t]*- \*\*到期复查\*\*:/ { date = $0; sub(/^[^:]*:[ \t]*/, "", date); date = trim(date); next }
        END { if (insec) evaluate(); print (state == "" ? "none" : state) }
    ' "$1" 2>/dev/null
}

drift_note() { # $1=signal $2=message
    local st
    st="$(profile_exemption_state docs/project-profile.md "$1" "$TODAY")"
    case "$st" in
        active)
            note "画像漂移已豁免（${1}）：$2" ;;
        expired)
            note "画像漂移豁免已过期（${1}，到期复查已过）重新警告：$2 —— 请重新确认并更新 docs/project-profile.md 的 ## 豁免 到期复查日期（不许永久豁免）" ;;
        invalid)
            note "画像漂移豁免写法无效（${1}）：需 项 / 理由 / 到期复查 YYYY-MM-DD；仍警告：$2" ;;
        *)
            note "画像漂移警告（${1}）：$2 —— 与 docs/project-profile.md 不符；若画像该改则更新（改画像走 T2 独立审查），若误报在 docs/project-profile.md 的 ## 豁免 写 项 / 理由 / 到期复查 YYYY-MM-DD" ;;
    esac
}

# 漂移信号只做常量级 / 限深探测（不遍历整棵源码树，避免大仓库把条件层拖慢）。
signal_migration_present() {
    local d f
    for d in migrations migration db/migrations prisma/migrations supabase/migrations alembic/versions flyway/sql; do
        [ -d "$d" ] && return 0
    done
    for f in schema.sql db/schema.sql schema.prisma prisma/schema.prisma; do
        [ -f "$f" ] && return 0
    done
    return 1
}
signal_deploy_present() {
    local f d
    for f in Dockerfile docker-compose.yml docker-compose.yaml compose.yml compose.yaml Procfile vercel.json netlify.toml fly.toml render.yaml railway.json app.yaml serverless.yml wrangler.toml; do
        [ -f "$f" ] && return 0
    done
    for d in k8s deploy helm infra; do
        [ -d "$d" ] && return 0
    done
    for f in .github/workflows/deploy*; do
        [ -f "$f" ] && return 0
    done
    return 1
}
signal_lockfile_present() {
    local f d
    for f in package-lock.json npm-shrinkwrap.json pnpm-lock.yaml yarn.lock bun.lock bun.lockb Cargo.lock poetry.lock uv.lock go.sum Gemfile.lock composer.lock Pipfile.lock flake.lock pubspec.lock packages.lock.json; do
        [ -f "$f" ] && return 0
    done
    for d in */; do
        case "$d" in .git/|node_modules/|tasks/|docs/|scripts/|skills/) continue ;; esac
        for f in package-lock.json pnpm-lock.yaml yarn.lock go.sum Cargo.lock poetry.lock uv.lock; do
            [ -f "$d$f" ] && return 0
        done
    done
    return 1
}
signal_auth_present() {
    local f d
    for f in package.json pyproject.toml requirements.txt requirements-dev.txt Cargo.toml go.mod Gemfile composer.json; do
        [ -f "$f" ] || continue
        if grep -Eiq '(passport|jsonwebtoken|next-auth|@auth/|oauth|clerk|bcrypt|argon2|flask-login|spring-security|django\.contrib\.auth|firebase[^ ]*auth|supabase[^ ]*auth)' "$f" 2>/dev/null; then
            return 0
        fi
    done
    for d in src/auth src/login src/permission src/permissions app/auth app/login lib/auth server/auth api/auth pages/login pages/auth; do
        [ -d "$d" ] && return 0
    done
    for f in src/auth.ts src/auth.js src/auth.py app/auth.ts app/auth.js; do
        [ -f "$f" ] && return 0
    done
    return 1
}

# 画像项校验 + 漂移扫描（只警告不拦截；耗时只做限深扫描，不遍历大仓库）。
check_profile_item() {
    profile_load
    if [ "$PROFILE_EXISTS" -eq 0 ]; then
        note "未找到 docs/project-profile.md：只查核心层，条件层未启用（存量项目不拦截）。建议补画像（新模板随同步带入），填四项 yes/no 后启用对应条件层。"
        return 0
    fi
    emit_violations "$(LC_ALL=C awk -v kind=profile -v fpath="docs/project-profile.md" -v today="$TODAY" -f "$AWK_PROG" docs/project-profile.md 2>/dev/null)"
    if [ "$PROFILE_DATA" != "yes" ] && signal_migration_present; then
        drift_note migration "检测到迁移 / 表结构文件，但画像 existing_data 是 no"
    fi
    if [ "$PROFILE_ONLINE" != "yes" ] && signal_deploy_present; then
        drift_note deploy "检测到部署配置，但画像 online_service 是 no"
    fi
    if [ "$PROFILE_RELEASE" != "yes" ] && signal_lockfile_present; then
        drift_note lockfile "检测到依赖 lockfile，但画像 public_release 是 no（自用应用可写豁免 + 到期复查日期）"
    fi
    if [ "$PROFILE_AUTH" != "yes" ] && signal_auth_present; then
        drift_note auth_deps "检测到登录 / 权限相关依赖或文件，但画像 auth 是 no"
    fi
    return 0
}

# 当前工作区 / 物化树里有没有 CI 配置。
compute_has_ci() {
    HAS_CI=0
    local f
    for f in .github/workflows/*.yml .github/workflows/*.yaml .gitlab-ci.yml .circleci/config.yml azure-pipelines.yml Jenkinsfile .travis.yml; do
        if [ -f "$f" ]; then HAS_CI=1; return 0; fi
    done
    return 0
}

# 本次 --staged 改动里采集触发层信号与 lockfile 新增依赖（只扫改动路径，不全仓遍历）。
collect_staged_triggers() {
    TRIG_DATA=0; TRIG_RELEASE=0; TRIG_AUTH=0; TRIG_NONFUNC=0
    LOCKFILE_CHANGED=0; ADDED_DEPS=""
    [ "$staged" -eq 1 ] || return 0
    local p base deps=""
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        case "$p" in tasks/*) continue ;; esac
        path_is_data_trigger "$p" && TRIG_DATA=1
        path_is_release_trigger "$p" && TRIG_RELEASE=1
        path_is_auth_trigger "$p" && TRIG_AUTH=1
        path_is_nonfunc_trigger "$p" && TRIG_NONFUNC=1
        base="${p##*/}"
        if is_lockfile_name "$base"; then LOCKFILE_CHANGED=1; fi
        case "$base" in
            package.json)
                deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+[[:space:]]*"\([^"]*\)"[[:space:]]*:[[:space:]]*"[~^0-9<>=].*/\1/p')" ;;
            go.mod)
                deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+[[:space:]]*\([^[:space:]]*\)[[:space:]]*v[0-9].*/\1/p')" ;;
            requirements*.txt)
                deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+\([A-Za-z0-9_.-]*\).*/\1/p')" ;;
            Gemfile)
                deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n "s/^+[[:space:]]*gem[[:space:]]*['\"]\\([^'\"]*\\)['\"].*/\\1/p")" ;;
            composer.json)
                deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+[[:space:]]*"\([a-z0-9_-]*\/[a-z0-9_-]*\)"[[:space:]]*:[[:space:]]*"[\^~0-9].*/\1/p')" ;;
        esac
    done < "$(git -C "$root" -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRD 2>/dev/null | feed)"
    if [ "$LOCKFILE_CHANGED" -eq 1 ] && [ -z "$(printf '%s' "$deps" | sed '/^[[:space:]]*$/d')" ]; then
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            base="${p##*/}"
            case "$base" in
                package-lock.json|npm-shrinkwrap.json)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+.*"node_modules\/\([^"]*\)".*/\1/p')" ;;
                pnpm-lock.yaml)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+  *\/\{0,1\}\([^@: ]*\)@.*/\1/p')" ;;
                yarn.lock)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+"\{0,1\}\([^@"]*\)@.*/\1/p')" ;;
                Cargo.lock|poetry.lock|uv.lock)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+name = "\([^"]*\)".*/\1/p')" ;;
                go.sum)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+\([^ ]*\) .*/\1/p')" ;;
                Gemfile.lock)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+    \([A-Za-z0-9_.-]*\) (.*/\1/p')" ;;
                composer.lock)
                    deps="$deps
$(git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | sed -n 's/^+.*"name": "\([^"]*\)".*/\1/p')" ;;
            esac
        done < "$(git -C "$root" -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRD 2>/dev/null | feed)"
    fi
    ADDED_DEPS="$(printf '%s\n' "$deps" | sed '/^[[:space:]]*$/d' | sort -u | head -n 40 | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
    return 0
}

# 每个任务目录的触发信号 = 本次提交的全局触发 + 该任务 plan「相关文件」里的路径触发。
load_task_triggers() { # $1=plan file
    CUR_TRIG_DATA="$TRIG_DATA"
    CUR_TRIG_RELEASE="$TRIG_RELEASE"
    CUR_TRIG_AUTH="$TRIG_AUTH"
    CUR_TRIG_NONFUNC="$TRIG_NONFUNC"
    [ -f "$1" ] || return 0
    local p
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        path_is_data_trigger "$p" && CUR_TRIG_DATA=1
        path_is_release_trigger "$p" && CUR_TRIG_RELEASE=1
        path_is_auth_trigger "$p" && CUR_TRIG_AUTH=1
        path_is_nonfunc_trigger "$p" && CUR_TRIG_NONFUNC=1
    done < "$(LC_ALL=C awk -v kind=related -f "$AWK_PROG" "$1" 2>/dev/null | feed)"
    return 0
}

# 敏感路径自动升级审查：只看 --staged；首次提交（尚无 HEAD）不触发。
# 要求每个敏感改动都落在某个 T2 / T3 任务的「相关文件」里，且该任务已有非空 review.md。
# 不看作者声明的档位高低——T1 / T0 声明不算。
check_sensitive() {
    local root="$1"
    [ "$staged" -eq 1 ] || return 0
    git -C "$root" rev-parse -q --verify HEAD >/dev/null 2>&1 || return 0
    local p
    local -a sens=()
    while IFS= read -r p; do
        p="${p%$CR}"
        [ -n "$p" ] || continue
        case "$p" in tasks/*) continue ;; esac
        if is_sensitive_path "$p"; then sens+=("$p"); fi
    done < "$(git -C "$root" -c core.quotepath=false diff --cached --name-only -M --diff-filter=ACMRD 2>/dev/null | feed)"
    [ "${#sens[@]}" -gt 0 ] || return 0

    local d f tf rel high review_ok covered rels_set
    local -a dirs=() rels=()
    local seen=" "
    while IFS= read -r f; do
        f="${f#./}"
        case "$f" in tasks/*/plan.md) ;; *) continue ;; esac
        d="${f%/plan.md}"
        case "$d" in tasks/_template|tasks/_archive|tasks/_archive/*) continue ;; esac
        case "$seen" in *" $d "*) continue ;; esac
        seen="$seen$d "
        dirs+=("$d")
    done < "$({ git -C "$root" -c core.quotepath=false ls-tree -r --name-only HEAD 2>/dev/null
             git -C "$root" -c core.quotepath=false ls-files 2>/dev/null
             find "$root/tasks" -mindepth 2 -maxdepth 2 -name plan.md 2>/dev/null | sed "s|^${root%/}/||"
           } | feed)"

    for p in "${sens[@]}"; do
        covered=0
        for d in ${dirs[@]+"${dirs[@]}"}; do
            high=0
            while IFS= read -r tf; do
                [ -n "$tf" ] || continue
                case "$tf" in
                    "$d/plan.md"|"$d/prd.md"|"$d"/[0-9][-_]*.md|"$d"/[0-9][0-9][-_]*.md) ;;
                    *) continue ;;
                esac
                if [ "$(plan_versions_tier "$root" "$tf")" = "yes" ]; then high=1; break; fi
            done < "$({ git -C "$root" -c core.quotepath=false ls-files -- "$d" 2>/dev/null
                     git -C "$root" -c core.quotepath=false ls-tree -r --name-only HEAD -- "$d" 2>/dev/null
                     find "$root/$d" -maxdepth 1 -name '*.md' 2>/dev/null | sed "s|^${root%/}/||"
                   } | sort -u | feed)"
            [ "$high" -eq 1 ] || continue
            review_ok=0
            if git -C "$root" cat-file blob ":$d/review.md" 2>/dev/null | grep -q '[^[:space:]]'; then review_ok=1; fi
            if git -C "$root" cat-file blob "HEAD:$d/review.md" 2>/dev/null | grep -q '[^[:space:]]'; then review_ok=1; fi
            [ "$review_ok" -eq 1 ] || continue
            rels=()
            local v tmpf="$GATES_TMP/sens-plan"
            for v in ":$d/plan.md" "HEAD:$d/plan.md"; do
                if git -C "$root" cat-file blob "$v" > "$tmpf" 2>/dev/null; then
                    while IFS= read -r rel; do
                        rel="${rel%$CR}"
                        [ -n "$rel" ] && rels+=("$rel")
                    done < "$(LC_ALL=C awk -v kind=related -f "$AWK_PROG" "$tmpf" 2>/dev/null | feed)"
                fi
            done
            if [ -f "$root/$d/plan.md" ]; then
                while IFS= read -r rel; do
                    rel="${rel%$CR}"
                    [ -n "$rel" ] && rels+=("$rel")
                done < "$(LC_ALL=C awk -v kind=related -f "$AWK_PROG" "$root/$d/plan.md" 2>/dev/null | feed)"
            fi
            for rel in ${rels[@]+"${rels[@]}"}; do
                rel="${rel%/}"
                case "$rel" in *'*'*|*'?'*|*'['*) continue ;; esac
                case "$p" in "$rel"|"$rel"/*) covered=1; break ;; esac
            done
            [ "$covered" -eq 1 ] && break
        done
        if [ "$covered" -ne 1 ]; then
            fail "$p: 敏感路径改动（auth / 支付 / CI 配置 / 闸门 / 画像）必须属于一个 T2 / T3 任务，且在「相关文件」里写明、已有非空 review.md（独立审查；不看作者声明）"
        fi
        if [ "$p" = "docs/project-profile.md" ] && git -C "$root" cat-file -e "HEAD:$p" 2>/dev/null; then
            if ! git -C "$root" diff --cached -U0 -- "$p" 2>/dev/null | grep -E '^\+.*\|' >/dev/null; then
                fail "docs/project-profile.md: 画像变更须在「## 变更记录」表加一行留痕（日期 / 改动 / 审查）"
            fi
        fi
    done
    return 0
}

# 任务目录循环（plan / prd / review / journal / 切片 / 未知文件名）。
run_task_files() {
    local d seen="|" any s u
    profile_load
    collect_staged_triggers
    compute_has_ci
    for d in "$@"; do
        case "$seen" in *"|$d|"*) continue ;; esac
        seen="$seen$d|"
        any=0
        load_task_triggers "$d/plan.md"
        if [ "$PROFILE_EXISTS" -eq 1 ] && [ -f "$d/plan.md" ] &&
           ! sed -n '1,/^-->$/p' "$d/plan.md" 2>/dev/null | tr -d '\r' | grep -q '^conditional_process:'; then
            note "$d/plan.md: 条件层检查不适用（旧格式没有 conditional_process 键，按旧格式豁免）"
        fi
        if [ -f "$d/plan.md" ]; then
            printf '%s\n' "检查 $d/plan.md"
            check_plan "$d/plan.md"
            any=1
        fi
        if [ -f "$d/prd.md" ]; then
            printf '%s\n' "检查 $d/prd.md"
            check_prd "$d/prd.md"
            any=1
        fi
        if task_is_high_tier "$d"; then
            check_review "$d"
            any=1
        fi
        if [ -f "$d/journal.md" ]; then
            printf '%s\n' "检查 $d/journal.md"
            check_journal "$d/journal.md"
            any=1
        fi
        if [ -f "$d/postmortem.md" ]; then
            printf '%s\n' "检查 $d/postmortem.md"
            check_postmortem "$d/postmortem.md"
            any=1
        fi
        for s in "$d"/[0-9][-_]*.md "$d"/[0-9][0-9][-_]*.md; do
            [ -f "$s" ] || continue
            printf '%s\n' "检查 $s"
            check_slice "$s"
            any=1
        done
        for u in "$d"/*.[mM][dD]; do
            [ -f "$u" ] || continue
            case "${u##*/}" in
                plan.md|prd.md|journal.md|review.md|postmortem.md) continue ;;
                [0-9][0-9][-_]*.md|[0-9][-_]*.md) continue ;;
                [0-9][0-9][0-9]*) note "$u: 三位以上数字开头，按 tasks/README.md 的约定当笔记处理，不检查"; continue ;;
            esac
            fail "$u: 不认识的任务文件名 —— 任务目录里只可能是 plan.md / prd.md / journal.md / review.md / postmortem.md，或 NN-*.md 切片（NN 是 1–2 位数字）"
            any=1
        done
        check_task_cross "$d"
        [ "$any" -eq 1 ] || printf '%s\n' "跳过 ${d}（还没有 plan.md / journal.md / NN-*.md）"
    done
}

# ---- 增量缓存 ----

get_git_dir_abs() { # $1=root
    local gd
    gd="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null)"
    if [ -z "$gd" ]; then
        gd="$(git -C "$1" rev-parse --git-dir 2>/dev/null)"
        case "$gd" in
            '') ;;
            /*|[A-Za-z]:/*) ;;
            *) gd="$(cd "$1/$gd" 2>/dev/null && pwd)" ;;
        esac
    fi
    printf '%s' "$gd"
}

compute_gate_fp() { # $1=root $2=materialized tree
    local root="$1" tree="$2" f
    {
        printf 'gate_fp v1\n'
        printf 'MODULE_ROOT=%s\n' "$MODULE_ROOT"
        for f in scripts/check-gates.sh scripts/check-gates.awk \
                 .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push \
                 .gitattributes gate.conf; do
            if [ -f "$tree/$f" ]; then
                printf 'file:%s\n' "$f"
                cat "$tree/$f"
                printf '\n'
            else
                printf 'missing:%s\n' "$f"
            fi
        done
    } | git -C "$root" hash-object --stdin 2>/dev/null
}

read_cache_meta() { # $1=meta file; sets META_FP / META_TREE / META_REASON
    local file="$1" line n=0 fmt="" fp="" tree="" seen_fmt=0 seen_fp=0 seen_tree=0
    META_FP=""; META_TREE=""; META_REASON=""
    [ -f "$file" ] || { META_REASON="缓存不存在"; return 1; }
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        line="${line%$CR}"
        case "$line" in
            format=*)
                [ "$seen_fmt" -eq 0 ] || { META_REASON="缓存元数据损坏（第 $n 行）"; return 1; }
                fmt="${line#format=}"; seen_fmt=1 ;;
            gate_fp=*)
                [ "$seen_fp" -eq 0 ] || { META_REASON="缓存元数据损坏（第 $n 行）"; return 1; }
                fp="${line#gate_fp=}"; seen_fp=1 ;;
            baseline_tree=*)
                [ "$seen_tree" -eq 0 ] || { META_REASON="缓存元数据损坏（第 $n 行）"; return 1; }
                tree="${line#baseline_tree=}"; seen_tree=1 ;;
            *)
                META_REASON="缓存元数据损坏（第 $n 行）"; return 1 ;;
        esac
    done < "$file"
    [ "$fmt" = "1" ] || { META_REASON="缓存格式版本不匹配"; return 1; }
    [ -n "$fp" ] && [ -n "$tree" ] || { META_REASON="缓存元数据不完整"; return 1; }
    META_FP="$fp"; META_TREE="$tree"
    return 0
}

scope_cache_valid() { # $1=file
    [ -f "$1" ] || return 1
    LC_ALL=C awk -F '\t' '
        BEGIN { ok = 1 }
        NR == 1 { if ($0 != "format=1") ok = 0; next }
        NR == 2 { if ($0 != "complete=1") ok = 0; next }
        NR > 2 {
            if (NF != 3 || $1 != "task" || $2 == "" || $3 == "") ok = 0
        }
        END {
            if (NR < 2) ok = 0
            exit (ok ? 0 : 1)
        }' "$1" 2>/dev/null
}

SC_NAME=(); SC_BASE=(); SC_UP=()
scale_cache_load() { # $1=file; populates SC_NAME/SC_BASE/SC_UP (escaped names)
    SC_NAME=(); SC_BASE=(); SC_UP=()
    [ -f "$1" ] || return 1
    local line n=0 kind name base up
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        if [ "$n" -eq 1 ]; then
            [ "$line" = "format=1" ] || return 1
            continue
        fi
        if [ "$n" -eq 2 ]; then
            [ "$line" = "complete=1" ] || return 1
            continue
        fi
        [ -n "$line" ] || return 1
        IFS=$'\t' read -r kind name base up <<< "$line" || return 1
        [ "$kind" = "task" ] || return 1
        [ -n "$name" ] && [ -n "$base" ] && [ -n "$up" ] || return 1
        case "$up" in *[!0-9]*) return 1 ;; esac
        [ "$up" -le 4 ] || return 1
        SC_NAME+=("$name"); SC_BASE+=("$base"); SC_UP+=("$up")
    done < "$1"
    [ "$n" -ge 2 ] || return 1
    return 0
}

scale_cache_write() { # $1=file
    local i=0
    {
        printf 'format=1\ncomplete=1\n'
        while [ "$i" -lt "${#SC_NAME[@]}" ]; do
            printf 'task\t%s\t%s\t%s\n' "${SC_NAME[$i]}" "${SC_BASE[$i]}" "${SC_UP[$i]}"
            i=$((i + 1))
        done
    } > "$1"
}

parse_staged_changes() { # $1=root; populates CHG_ST / CHG_P1 / CHG_P2
    CHG_ST=(); CHG_P1=(); CHG_P2=()
    local diff="$GATES_TMP/diff.changes" st p1 p2
    git -C "$1" -c core.quotepath=false diff --cached --name-status -M -z \
        --diff-filter=ACMRDT HEAD > "$diff" 2>/dev/null || return 1
    while IFS= read -r -d '' st; do
        case "$st" in
            A|M|D|T)
                IFS= read -r -d '' p1 || return 1
                p2=""
                ;;
            R*|C*)
                IFS= read -r -d '' p1 || return 1
                IFS= read -r -d '' p2 || return 1
                ;;
            *) return 1 ;;
        esac
        case "$st" in
            A*) st=A ;;
            M*) st=M ;;
            D*) st=D ;;
            T*) st=T ;;
            R*) st=R ;;
            C*) st=C ;;
            *) return 1 ;;
        esac
        CHG_ST+=("$st"); CHG_P1+=("$p1"); CHG_P2+=("$p2")
    done < "$diff"
    return 0
}

paths_safe_for_incr() {
    local i=0 p
    while [ "$i" -lt "${#CHG_ST[@]}" ]; do
        for p in "${CHG_P1[$i]}" "${CHG_P2[$i]}"; do
            [ -n "$p" ] || continue
            case "$p" in
                *$'\n'*|*$'\r'*|*$'\t'*|*\\*|*'*'*|*'?'*|*'['*|:*) return 1 ;;
            esac
        done
        i=$((i + 1))
    done
    return 0
}

CHG_ST=(); CHG_P1=(); CHG_P2=()
CHG_HAS_IGNORE=0; CHG_HAS_TARGET=0; CHG_ARCH=0; CHG_LINKS=0
CHG_ADR=0; CHG_DOCS=0; CHG_ANCHORS=0; CHG_NONTASK=0; CHG_MOD_ADD=0
INCR_TARGETS_FILE=""

compute_incremental_flags() {
    local i=0 st p1 p2 pp target mr has_doc is_adr is_ign is_arch
    CHG_HAS_IGNORE=0; CHG_HAS_TARGET=0; CHG_ARCH=0; CHG_LINKS=0
    CHG_ADR=0; CHG_DOCS=0; CHG_ANCHORS=0; CHG_NONTASK=0; CHG_MOD_ADD=0
    [ -n "$INCR_TARGETS_FILE" ] || INCR_TARGETS_FILE="$GATES_TMP/incr.targets"
    : > "$INCR_TARGETS_FILE"
    mr="${MODULE_ROOT%/}"
    while [ "$i" -lt "${#CHG_ST[@]}" ]; do
        st="${CHG_ST[$i]}"; p1="${CHG_P1[$i]}"; p2="${CHG_P2[$i]}"
        target=""
        case "$st" in
            A|M|T) target="$p1" ;;
            R|C) target="$p2" ;;
        esac
        if [ -n "$target" ]; then
            CHG_HAS_TARGET=1
            printf '%s\n' "$target" >> "$INCR_TARGETS_FILE"
        fi
        has_doc=0; is_adr=0; is_ign=0; is_arch=0
        for pp in "$p1" "$p2"; do
            [ -n "$pp" ] || continue
            case "$pp" in .gitignore|.gitattributes) is_ign=1 ;; esac
            is_doc_path "$pp" && has_doc=1
            case "$pp" in tasks/*) ;; *) CHG_NONTASK=1 ;; esac
            case "$pp" in docs/adr/*) is_adr=1 ;; esac
            case "$pp" in "$mr"/*) CHG_MOD_ADD=$((CHG_MOD_ADD + 1)) ;; esac
            # 任何路径的存在性变化（新增 / 删除 / 重命名 / 复制 / 换类型）都可能让
            # 模块表里声明的路径（不限于 MODULE_ROOT 内）消失或出现，保守重跑架构检查
            # ——检查本身便宜。架构表自身修改也要重跑。
            case "$pp" in docs/architecture.md) is_arch=1 ;; esac
            case "$st" in A|D|R|C|T) is_arch=1 ;; esac
        done
        [ "$is_ign" -eq 1 ] && CHG_HAS_IGNORE=1
        [ "$has_doc" -eq 1 ] && CHG_DOCS=1
        [ "$is_adr" -eq 1 ] && CHG_ADR=1
        [ "$is_arch" -eq 1 ] && CHG_ARCH=1
        if [ "$st" != M ] || [ "$has_doc" -eq 1 ]; then
            CHG_LINKS=1
        fi
        if [ -n "$target" ]; then
            case "$target" in *.md) ;; *) CHG_ANCHORS=1 ;; esac
        fi
        if [ "$is_adr" -eq 1 ]; then
            case "$st" in A|D|R|C) CHG_ANCHORS=1 ;; esac
        fi
        i=$((i + 1))
    done
    if worktree_has_exist_change "$root"; then
        CHG_ARCH=1
    fi
}

tasks_worktree_dirty() { # $1=root
    [ -n "$(git -C "$1" status --porcelain --untracked-files=all -- tasks 2>/dev/null)" ]
}

# 工作区相对索引的删除 / 重命名 / 换类型：check_architecture 的规则 1 读的是
# 工作区存在性，所以未暂存的删除也能让已声明路径消失。增量时保守触发架构重跑。
worktree_has_exist_change() { # $1=root
    [ -n "$(git -C "$1" -c core.quotepath=false diff --name-status -M --diff-filter=DRTC -- 2>/dev/null)" ]
}

cache_write_from_file() { # $1=src $2=dest
    local src="$1" dest="$2" tmp
    mkdir -p "$CACHE_DIR" 2>/dev/null || return 1
    tmp="$CACHE_DIR/.tmp.$$.$(basename "$dest")"
    if cp "$src" "$tmp" 2>/dev/null && mv "$tmp" "$dest" 2>/dev/null; then
        return 0
    fi
    rm -f "$tmp" 2>/dev/null || true
    return 1
}

cache_write_complete0() { # $1=dest
    local dest="$1" tmp
    mkdir -p "$CACHE_DIR" 2>/dev/null || return 1
    tmp="$CACHE_DIR/.tmp.$$.$(basename "$dest")"
    if printf 'format=1\ncomplete=0\n' > "$tmp" 2>/dev/null && mv "$tmp" "$dest" 2>/dev/null; then
        return 0
    fi
    rm -f "$tmp" 2>/dev/null || true
    return 1
}

# ---------------------------------------------------------------- 主流程

main() {
    if [ "${1:-}" = "--_gate-item" ]; then
        shift
        local _fn="${1:-}"
        [ "$#" -gt 0 ] && shift
        [ "${1:-}" = "--" ] && shift
        root="${GATE_W_ROOT:-}"
        root_pwd="${GATE_W_ROOT_PWD:-$root}"
        invoke_pwd="${GATE_W_INVOKE_PWD:-$root}"
        check_tree_tmp="${GATE_W_TREE:-}"
        AWK_PROG="${GATE_W_AWK:-}"
        MODULE_ROOT="${GATE_W_MODULE_ROOT:-src}"
        staged="${GATE_W_STAGED:-0}"
        GATE_PATHLIST="${GATE_W_PATHLIST:-}"
        SCOPE_CACHE_OUT="${GATE_W_SCOPE_OUT:-}"
        SCALE_CACHE_OUT="${GATE_W_SCALE_OUT:-}"
        local _fn_rc=0
        "$_fn" "$@"
        _fn_rc=$?
        if [ -n "${GATE_W_MARKER:-}" ]; then
            printf '%s\n' "$_fn_rc" > "$GATE_W_MARKER" 2>/dev/null || true
        fi
        exit "$_fn_rc"
    fi

    local staged=0
    local incremental=0
    local debt_only=0
    local task_args=()

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --staged) staged=1 ;;
            --incremental) incremental=1 ;;
            --debt) debt_only=1 ;;
            -h|--help) usage; exit 0 ;;
            --) shift; break ;;
            -*) printf '未知选项: %s\n' "$1" >&2; exit 2 ;;
            *) task_args+=("$1") ;;
        esac
        shift
    done
    while [ "$#" -gt 0 ]; do task_args+=("$1"); shift; done

    if [ "$incremental" -eq 1 ] && [ "$staged" -ne 1 ]; then
        printf '%s\n' '--incremental 只能与 --staged 同时使用（它只影响索引检查）。' >&2
        exit 2
    fi

    local root invoke_pwd root_pwd
    invoke_pwd="$(pwd)"
    root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    [ -n "$root" ] || root="$(cd "$(dirname "$0")/.." && pwd)"
    root_pwd="$(cd "$root" && pwd)"

    if [ "$debt_only" -eq 1 ]; then
        [ "$staged" -eq 1 ] && { printf '%s\n' '--debt 与 --staged 不能同时用（账本看工作区）。' >&2; exit 2; }
        debt_ledger "$root"
        exit $?
    fi

    AWK_PROG="$(cd "$(dirname "$0")" && pwd)/check-gates.awk"
    if [ ! -f "$AWK_PROG" ]; then
        printf '找不到 %s —— 它与 check-gates.sh 必须放在一起\n' "$AWK_PROG" >&2
        exit 2
    fi

    # gate.conf：staged 从索引读（未暂存的配置改动不生效），全量读工作区。
    local conf_path=""
    if [ "$staged" -eq 1 ]; then
        if git -C "$root" cat-file -e ":gate.conf" 2>/dev/null; then
            conf_path="$GATES_TMP/gate.conf.index"
            if ! git -C "$root" show ":gate.conf" > "$conf_path" 2>/dev/null; then
                printf '  [x] 配置错误: gate.conf: 无法从索引读取\n' >&2
                exit 2
            fi
        fi
    else
        [ -f "$root/gate.conf" ] && conf_path="$root/gate.conf"
    fi
    load_gate_conf "$conf_path" "gate.conf" || exit 2
    conf_resolve_total
    init_items

    RUN_ITEM_PATHLIST=""
    RUN_ITEM_SCOPE_OUT="$GATES_TMP/scope.new"
    RUN_ITEM_SCALE_OUT="$GATES_TMP/scale.new"
    INCR_TARGETS_FILE="$GATES_TMP/incr.targets"
    CACHE_DIR=""
    CURRENT_GATE_FP=""
    INDEX_TREE=""
    HEAD_TREE=""
    TASKS_DIRTY=0
    INCREMENTAL_ACTIVE=0
    SCOPE_CACHE_KEEP=0
    SCALE_CACHE_KEEP=0
    SCOPE_CACHE_FRESH=0
    SCALE_CACHE_FRESH=0

    if [ "$staged" -eq 1 ]; then
        if [ "$incremental" -eq 1 ]; then
            printf '[i] 运行模式：--staged --incremental\n'
        else
            printf '[i] 运行模式：--staged（全量）\n'
        fi
    else
        printf '[i] 运行模式：全量自查\n'
    fi

    TOTAL_START_MS="$(now_ms)"

    if [ "$staged" -eq 1 ]; then
        check_tree_tmp="$GATES_TMP/tree"
        run_item prepare prepare_index || true
        if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
        if [ "$LAST_ITEM_RC" -ne 0 ]; then finish_run 2; fi
        cd "$check_tree_tmp" || exit 2
        INDEX_TREE="$(git -C "$root" write-tree 2>/dev/null || true)"
        HEAD_TREE="$(git -C "$root" rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null || true)"
        CURRENT_GATE_FP="$(compute_gate_fp "$root" "$check_tree_tmp" 2>/dev/null || true)"
        local gd
        gd="$(get_git_dir_abs "$root")"
        [ -n "$gd" ] && CACHE_DIR="$gd/gate-cache"
        tasks_worktree_dirty "$root" && TASKS_DIRTY=1 || TASKS_DIRTY=0
    else
        record_skip prepare "全量模式无需物化索引"
        cd "$root" || exit 2
    fi

    if [ "$incremental" -eq 1 ]; then
        local inc_reason=""
        if [ -z "$CACHE_DIR" ]; then
            inc_reason="取不到 .git 目录"
        elif [ ! -d "$CACHE_DIR" ]; then
            inc_reason="缓存不存在（首次提交或从未通过全量检查）"
        elif ! read_cache_meta "$CACHE_DIR/meta"; then
            inc_reason="$META_REASON"
        elif [ -z "$CURRENT_GATE_FP" ]; then
            inc_reason="无法计算 gate_fp"
        elif [ "$META_FP" != "$CURRENT_GATE_FP" ]; then
            inc_reason="闸门机制/配置/.gitattributes/MODULE_ROOT 变化（gate_fp 不一致）"
        elif [ -z "$HEAD_TREE" ]; then
            inc_reason="尚无 HEAD（首次提交），先全量建立基线"
        elif [ "$HEAD_TREE" != "$META_TREE" ]; then
            inc_reason="HEAD 树与基线树不一致（切分支/切换提交/历史变化）"
        elif [ -z "$INDEX_TREE" ]; then
            inc_reason="git write-tree 失败（索引有未合并条目？）"
        elif [ "${#task_args[@]}" -gt 0 ]; then
            inc_reason="显式指定任务目录，退回全量"
        elif ! parse_staged_changes "$root"; then
            inc_reason="无法解析索引改动（git diff 失败或未知状态）"
        elif ! paths_safe_for_incr; then
            inc_reason="改动路径含特殊字符，保守退回全量"
        fi
        if [ -z "$inc_reason" ]; then
            INCREMENTAL_ACTIVE=1
            compute_incremental_flags
            printf '[i] 增量模式：基线树 %s，本次改动 %s 个文件\n' "$META_TREE" "${#CHG_ST[@]}"
        else
            INCREMENTAL_ACTIVE=0
            printf '[i] 增量模式不可用：%s，退回全量 --staged 检查\n' "$inc_reason"
        fi
    fi

    # 闸门 B
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_HAS_IGNORE" -eq 1 ]; then
            RUN_ITEM_PATHLIST=""
            printf '[i] 重跑 gate_b（.gitignore/.gitattributes 变化，排除/属性口径变化）\n'
            run_item gate_b check_gate_b "$staged" "$root" || true
        elif [ "$CHG_HAS_TARGET" -eq 1 ]; then
            RUN_ITEM_PATHLIST="$INCR_TARGETS_FILE"
            printf '[i] 重跑 gate_b（扫描本次新增/修改的目标路径）\n'
            run_item gate_b check_gate_b "$staged" "$root" || true
        else
            record_skip gate_b "本次无新增或修改文件"
        fi
    else
        RUN_ITEM_PATHLIST=""
        run_item gate_b check_gate_b "$staged" "$root" || true
    fi
    RUN_ITEM_PATHLIST=""
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # 债务标记
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_HAS_IGNORE" -eq 1 ]; then
            RUN_ITEM_PATHLIST=""
            printf '[i] 重跑 debt（.gitignore/.gitattributes 变化，排除/属性口径变化）\n'
            run_item debt check_debt "$staged" "$root" || true
        elif [ "$CHG_HAS_TARGET" -eq 1 ]; then
            RUN_ITEM_PATHLIST="$INCR_TARGETS_FILE"
            printf '[i] 重跑 debt（扫描本次新增/修改的目标路径）\n'
            run_item debt check_debt "$staged" "$root" || true
        else
            record_skip debt "本次无新增或修改文件"
        fi
    else
        RUN_ITEM_PATHLIST=""
        run_item debt check_debt "$staged" "$root" || true
    fi
    RUN_ITEM_PATHLIST=""
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # 画像键校验 + 漂移扫描（只警告不拦截；计入 gate.conf 的 limit.profile 预算）
    run_item profile check_profile_item || true
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # 架构
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_HAS_IGNORE" -eq 1 ]; then
            printf '[i] 重跑 architecture（.gitignore/.gitattributes 变化）\n'
            run_item architecture check_architecture "$staged" "$root" || true
        elif [ "$CHG_ARCH" -eq 1 ]; then
            printf '[i] 重跑 architecture（架构表或模块目录集合变化）\n'
            run_item architecture check_architecture "$staged" "$root" || true
        else
            record_skip architecture "架构表与模块目录未变"
        fi
    else
        run_item architecture check_architecture "$staged" "$root" || true
    fi
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # 钩子/配置检查（仅全量）
    if [ "$staged" -eq 1 ]; then
        record_skip hooks "仅全量模式（pre-commit 已核对五个机制文件）"
    else
        run_item hooks check_hooks_config || true
        if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
    fi

    # 文档内相对引用
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_HAS_IGNORE" -eq 1 ]; then
            printf '[i] 重跑 links（.gitignore/.gitattributes 变化）\n'
            run_item links check_links "$staged" || true
        elif [ "$CHG_LINKS" -eq 1 ]; then
            printf '[i] 重跑 links（活文档或文件集合变化）\n'
            run_item links check_links "$staged" || true
        else
            record_skip links "活文档与文件集合未变"
        fi
    else
        run_item links check_links "$staged" || true
    fi
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # ADR
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_ADR" -eq 1 ]; then
            printf '[i] 重跑 adr（docs/adr 变化）\n'
            run_item adr check_adr || true
        else
            record_skip adr "docs/adr 未变"
        fi
    else
        run_item adr check_adr || true
    fi
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # fixture 项数
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_DOCS" -eq 1 ]; then
            printf '[i] 重跑 doc_counts（活文档变化）\n'
            run_item doc_counts check_doc_counts "$staged" || true
        else
            record_skip doc_counts "活文档未变"
        fi
    else
        run_item doc_counts check_doc_counts "$staged" || true
    fi
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # 决策锚点
    if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
        if [ "$CHG_ANCHORS" -eq 1 ]; then
            printf '[i] 重跑 anchors（非 md 文件或 ADR 文件名变化）\n'
            run_item anchors check_anchors "$staged" "$root" || true
        else
            record_skip anchors "非 md 文件与 ADR 文件名未变"
        fi
    else
        run_item anchors check_anchors "$staged" "$root" || true
    fi
    if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi

    # 要检查哪些任务目录
    local dirs=()
    local d p rest st p1 p2 np arch_rename
    if [ "${#task_args[@]}" -gt 0 ]; then
        local a rel
        for a in "${task_args[@]}"; do
            case "$a" in
                /*|[A-Za-z]:[/\\]*) rel="$a" ;;
                *) rel="$invoke_pwd/$a" ;;
            esac
            case "$rel" in
                "$root_pwd"/*) rel="${rel#"$root_pwd"/}" ;;
            esac
            case "$rel" in
                tasks/_template|tasks/_template/)
                    printf '%s\n' "跳过 ${rel}（模板，不是任务）"
                    continue ;;
            esac
            if [ -d "$rel" ]; then dirs+=("$rel"); else fail "找不到任务目录: $a"; fi
        done
    elif [ "$staged" -eq 1 ]; then
        while IFS=$'\t' read -r st p1 p2; do
            case "$st" in R*|C*) np="$p2" ;; *) np="$p1" ;; esac
            [ -n "${np:-}" ] || continue
            case "$np" in
                tasks/_archive/*)
                    rest="${np#tasks/_archive/}"
                    case "$rest" in
                        */*) : ;;
                        *)
                            fail "$np: tasks/_archive/ 顶层不该有文件——归档要 'mkdir -p tasks/_archive' 之后再 git mv，见 tasks/README.md 的「归档」"
                            continue ;;
                    esac ;;
            esac
            if [ "$st" = R100 ] || [ "$st" = C100 ]; then
                # 纯重命名 / 复制只放行归档场景（旧路径在 tasks/ 下、新路径在
                # tasks/_archive/ 下）。其余（例如把外部文件 git mv 成任务目录里
                # 的未知文件名）要照常进 task_files 查任务文件名。
                arch_rename=0
                case "$p1" in tasks/*) arch_rename=1 ;; esac
                case "$p2" in tasks/_archive/*) ;; *) arch_rename=0 ;; esac
                [ "$arch_rename" -eq 1 ] && continue
            fi
            case "$np" in
                tasks/_archive/*/*)
                    rest="${np#tasks/_archive/}"
                    dirs+=("tasks/_archive/${rest%%/*}") ;;
                tasks/*/*)
                    rest="${np#tasks/}"
                    d="tasks/${rest%%/*}"
                    case "$d" in tasks/_template) continue ;; esac
                    dirs+=("$d") ;;
            esac
        done < "$(git -c core.quotepath=false -C "$root" diff --cached --name-status -M --diff-filter=ACMRD 2>/dev/null | feed)"
    else
        for f in tasks/_archive/*.md; do
            [ -f "$f" ] || continue
            fail "$f: tasks/_archive/ 顶层不该有文件——归档要 'mkdir -p tasks/_archive' 之后再 git mv，见 tasks/README.md 的「归档」"
            break
        done
        for d in tasks/*/; do
            [ -d "$d" ] || continue
            case "$d" in tasks/_template/|tasks/_archive/) continue ;; esac
            dirs+=("${d%/}")
        done
    fi

    # 规模底线
    if [ "$staged" -ne 1 ]; then
        record_skip scale "仅 --staged 检查"
    elif git -C "$root" diff --cached --quiet -- "${MODULE_ROOT%/}" 2>/dev/null; then
        record_skip scale "本次无模块根代码改动"
        if [ "$INCREMENTAL_ACTIVE" -eq 1 ] && [ "$TASKS_DIRTY" -eq 0 ]; then
            SCALE_CACHE_KEEP=1
        fi
    else
        local scale_run_exact=1 scale_reason=""
        if [ "$INCREMENTAL_ACTIVE" -eq 1 ] && [ "$TASKS_DIRTY" -eq 0 ]; then
            if scale_cache_load "$CACHE_DIR/scale.cache"; then
                local match_ok=1 cur_n any4 k j0 found idx0 new_up
                local -a cur_names=()
                for d in "$root"/tasks/*/; do
                    d="${d%/}"; d="${d#"$root"/}"
                    case "$d" in tasks/_template) continue ;; esac
                    [ -f "$root/$d/plan.md" ] || continue
                    task_is_high_tier "$d" && continue
                    cur_names+=("$(escape_field "$d")")
                done
                [ "${#cur_names[@]}" -eq "${#SC_NAME[@]}" ] || match_ok=0
                k=0
                while [ "$match_ok" -eq 1 ] && [ "$k" -lt "${#cur_names[@]}" ]; do
                    found=0; idx0=-1; j0=0
                    while [ "$j0" -lt "${#SC_NAME[@]}" ]; do
                        if [ "${SC_NAME[$j0]}" = "${cur_names[$k]}" ]; then
                            found=$((found + 1)); idx0=$j0
                        fi
                        j0=$((j0 + 1))
                    done
                    if [ "$found" -ne 1 ]; then match_ok=0; break; fi
                    new_up=$(( SC_UP[$idx0] + CHG_MOD_ADD ))
                    [ "$new_up" -gt 4 ] && new_up=4
                    SC_UP[$idx0]="$new_up"
                    k=$((k + 1))
                done
                cur_n="$(count_code_changes "" "$root")"
                any4=0
                j0=0
                while [ "$j0" -lt "${#SC_UP[@]}" ]; do
                    [ "${SC_UP[$j0]}" -ge 4 ] && any4=1
                    j0=$((j0 + 1))
                done
                if [ "$match_ok" -ne 1 ]; then
                    scale_reason="规模缓存与当前任务不一致，精确计算"
                elif [ "$cur_n" -ge 4 ]; then
                    scale_reason="本次改动计数 ≥ 4，精确复核"
                elif [ "$any4" -eq 1 ]; then
                    scale_reason="累计上界达到 4，精确复核"
                else
                    scale_run_exact=0
                    scale_cache_write "$RUN_ITEM_SCALE_OUT"
                    SCALE_CACHE_FRESH=1
                    record_skip scale "增量缓存上界 < 4（已累加上限）"
                fi
            else
                scale_reason="规模缓存缺失或损坏，精确计算"
            fi
        elif [ "$INCREMENTAL_ACTIVE" -eq 1 ] && [ "$TASKS_DIRTY" -eq 1 ]; then
            scale_reason="任务子树或工作区 tasks 变化，精确计算"
        fi
        if [ "$scale_run_exact" -eq 1 ]; then
            rm -f "$RUN_ITEM_SCALE_OUT"
            if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
                printf '[i] 重跑 scale（%s）\n' "${scale_reason:-依赖变化}"
            fi
            run_item scale check_scale "$staged" "$root" ${dirs[@]+"${dirs[@]}"} || true
            if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
            if [ -f "$RUN_ITEM_SCALE_OUT" ]; then SCALE_CACHE_FRESH=1; fi
        fi
    fi

    # 审查归属
    if [ "$staged" -ne 1 ]; then
        record_skip review_by_scope "仅 --staged 检查"
    else
        local scope_run_full=0 scope_run_cached=0 scope_reason=""
        if [ "$INCREMENTAL_ACTIVE" -ne 1 ]; then
            scope_run_full=1
        elif [ "$CHG_NONTASK" -eq 0 ]; then
            record_skip review_by_scope "本次无任务外文件改动"
            [ "$TASKS_DIRTY" -eq 0 ] && SCOPE_CACHE_KEEP=1
        elif [ "$TASKS_DIRTY" -eq 1 ]; then
            scope_run_full=1
            scope_reason="任务子树或工作区 tasks 变化，重建范围表"
        elif scope_cache_valid "$CACHE_DIR/scope.cache"; then
            scope_run_cached=1
        else
            scope_run_full=1
            scope_reason="范围缓存缺失或损坏，重建范围表"
        fi
        if [ "$scope_run_full" -eq 1 ]; then
            rm -f "$RUN_ITEM_SCOPE_OUT"
            if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
                printf '[i] 重跑 review_by_scope（%s）\n' "${scope_reason:-依赖变化}"
            fi
            run_item review_by_scope check_review_by_scope "$root" || true
            if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
            if [ -f "$RUN_ITEM_SCOPE_OUT" ]; then SCOPE_CACHE_FRESH=1; fi
        elif [ "$scope_run_cached" -eq 1 ]; then
            printf '[i] 重跑 review_by_scope（使用缓存范围表匹配本次改动）\n'
            run_item review_by_scope check_review_by_scope_cached "$root" "$CACHE_DIR/scope.cache" || true
            if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
            SCOPE_CACHE_KEEP=1
        fi
    fi

    # 敏感路径升级审查（仅 --staged）
    if [ "$staged" -ne 1 ]; then
        record_skip sensitive "仅 --staged 检查"
    else
        run_item sensitive check_sensitive "$root" || true
        if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
    fi

    # 任务目录逐文件检查
    if [ "${#dirs[@]}" -eq 0 ]; then
        if [ "$staged" -eq 1 ]; then
            record_skip task_files "本次未改动任务目录"
        else
            record_skip task_files "没有在飞任务目录"
        fi
    else
        if [ "$INCREMENTAL_ACTIVE" -eq 1 ]; then
            printf '[i] 重跑 task_files（任务目录改动）\n'
        fi
        run_item task_files run_task_files "${dirs[@]}" || true
        if [ "$TIMED_OUT" -eq 1 ]; then finish_run 3; fi
    fi

    if [ "$violations" -gt 0 ]; then
        finish_run 1
    fi

    if [ "$staged" -eq 1 ] && [ -n "$CACHE_DIR" ] && [ -n "$CURRENT_GATE_FP" ] && [ -n "$INDEX_TREE" ]; then
        local cache_ok=1
        if [ "$SCOPE_CACHE_FRESH" -eq 1 ] && [ -f "$RUN_ITEM_SCOPE_OUT" ]; then
            cache_write_from_file "$RUN_ITEM_SCOPE_OUT" "$CACHE_DIR/scope.cache" || cache_ok=0
        elif [ "$SCOPE_CACHE_KEEP" -eq 1 ] && [ -f "$CACHE_DIR/scope.cache" ]; then
            :
        else
            cache_write_complete0 "$CACHE_DIR/scope.cache" || cache_ok=0
        fi
        if [ "$SCALE_CACHE_FRESH" -eq 1 ] && [ -f "$RUN_ITEM_SCALE_OUT" ]; then
            cache_write_from_file "$RUN_ITEM_SCALE_OUT" "$CACHE_DIR/scale.cache" || cache_ok=0
        elif [ "$SCALE_CACHE_KEEP" -eq 1 ] && [ -f "$CACHE_DIR/scale.cache" ]; then
            :
        else
            cache_write_complete0 "$CACHE_DIR/scale.cache" || cache_ok=0
        fi
        if [ "$cache_ok" -eq 1 ]; then
            local meta_tmp="$GATES_TMP/meta.new"
            printf 'format=1\ngate_fp=%s\nbaseline_tree=%s\n' "$CURRENT_GATE_FP" "$INDEX_TREE" > "$meta_tmp"
            cache_write_from_file "$meta_tmp" "$CACHE_DIR/meta" || cache_ok=0
        fi
        if [ "$cache_ok" -ne 1 ]; then
            note "无法写入增量缓存（${CACHE_DIR}）"
        fi
    fi

    finish_run 0
}

main "$@"
