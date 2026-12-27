# 更新已生成的项目

> 脚手架在演进，已经生成的项目**不用重新生成**。这个脚本按文件把新模板推进去，保留本地改动。
>
> 参考手册。第一次用只看「两条命令」和「它碰什么、不碰什么」两节就够了，其余按需查。

## 两条命令

```bash
bash scripts/scaffold-update.sh ../my-project-name           # 预览，不写盘
bash scripts/scaffold-update.sh ../my-project-name --write   # 真的写
```

## 它碰什么、不碰什么

逐文件三方合并：**项目现状** × **生成时的旧模板** × **当前模板**。

| 情况 | 结果 |
|---|---|
| 项目没动过这个文件 | 直接升级到新模板 |
| 项目改过、模板没动 | 原样保留（`mechanism` 类除外：本地一改就取模板版，见下） |
| 两边都改过 | `templates/.scaffold-kinds` 标成 `mechanism` 的取模板版（本地改动备份到现场）；其余走 `git merge-file`，合不拢就写冲突标记并返回 1；`git merge-file` 本身出错时项目文件原样不动、返回 2 |
| 模板新增 | 加进去；项目已有同名文件则跳过，不覆盖（`mechanism` 类除外） |
| 模板删掉 | 项目没动过就删，改过就保留并报告 |

`mechanism` 的判定只看「本地 vs 模板」：两者不一致就取模板版，不管模板那一版动没动。理由是这类文件的正确状态就是模板原样，本地改动应当报上游；把「模板没动」当作放行条件，等于本地悄悄改过的钩子每次同步都原样通过。

只碰 `templates/` 里出现过的路径——`src/`、`tasks/<任务>`、`.git/` 一概不动。脚本不做提交，写完自己看 `git diff`。

## 升级注意

模板删掉一种约定时，项目里已经按旧约定生成的东西不会自己消失。更新器只碰 `templates/` 里出现过的路径（外加它自己的 `.scaffold-version`）：`tasks/<任务>/tmp/` 里的数据它不会动，也不会提示该怎么处理（预览里的「模板删掉」只覆盖模板文件本身）。所以按版本记在这里，同步完自己走一遍。

### 用户路径走查模板（journal 新增 `walkthrough:` 键）

这次升级带来：

- 新机制文件 `docs/agents/验证者.md`、`skills/user-walkthrough/SKILL.md`（均标 `mechanism`，同步时自动新增）；
- 任务模板升级（`plan.md` / `prd.md` / `journal.md` / `review.md`，也是 `mechanism`，取模板版）：`plan.md` 加「## 用户路径走查」，`journal.md` 的第 12 节加「## 用户路径走查」与头块 `walkthrough:` 键，`prd.md` / `review.md` 同步验收与来源说明。

**历史 journal 不会被新闸门打红。** 判定只认头块有没有 `walkthrough:` 键：没有这个键 → 按旧格式豁免，不要求第 12 节、不检查走查字段（不加日期兜底）。旧项目同步后历史任务原样保留即可。

**回填是可选的，不是治理项。** 还在长期读的旧任务想补，就按当前 `tasks/_template/journal.md` 在头块加 `walkthrough:`（`done` / `na` / `failed`，空 = 未填）并在正文加第 12 节；**只加键不写节会被闸门拦**。值域与形式：`done` 结论须为「通过」，`failed` 结论须为「未通过」；`failed` 时 `status` 只许 `BLOCKED` / `NEEDS_CONTEXT`（禁 `DONE` / `DONE_WITH_CONCERNS`）；`na` 必须写「不适用理由或等价替代」；`done` 必填 `执行者` / `步骤与结果` / `证据` / `结论` / `走查打回次数`（十进制整数），`failed` 必填 `执行者` / `步骤与结果` / `证据` / `卡点` / `结论`。

**不要删除新模板的 `walkthrough:` 键。** 删键会让这份 journal 退回旧格式豁免，等于绕过新检查——这属于表单伪装的剩余风险，靠审查和人看，文档写明不要删。

**口径不变**：`rejections:` 仍只数 `review.md`「逐条处理」条目数；走查打回单独记 journal 走查段的「走查打回次数」，不混入。走查证据与 T3 验证者报告放 `tasks/<任务>/evidence/walkthrough/` 随任务提交；T2 走查来源（审查者实测 / 执行者提供）写进 `review.md`。

> **条件层同步**：旧项目同步会带入 `docs/project-profile.md`（默认四项全 `no`，`content`：用户改过的画像不被覆盖）、`docs/release.md`、`.github/workflows/gates.yml` 等新增文件。注意同步后若一次提交里改了画像 / 闸门脚本 / `.githooks/` / `gate.conf` / CI 配置等敏感路径，`check-gates.sh --staged` 会要求这次改动属于一个 T2 / T3 任务且已有非空独立 `review.md`（敏感路径规则优先于「纯文件同步按 T1」）；画像修改另须在 `## 变更记录` 留一行。旧项目没有画像文件时新闸门只查核心层并提示补画像，不把老任务打红。

### 闸门增量、超时与 `gate.conf`（`content`）

这次升级带来：

- 根目录新增 `gate.conf`（模板文件，`content` 分类）：纯文本 `key=value` 整数秒，给每个检查项和总预算设上限。默认值只是保守下限，项目按自己跑出来的耗时表校准；**闸门不会自动改写它**。同步时：项目已有 `gate.conf` 不会被覆盖（更新器报告「跳过」并将它视为本地校准），项目没有则新增模板默认。`--staged` 从索引读配置（未暂存的配置改动不生效），全量从工作区读；文件不存在用内置默认；未知键 / 重复键 / 0 / 小数 / 字母退出码 2。
- `scripts/check-gates.sh` / `.awk` 与三个钩子（`mechanism`）升级：`pre-commit` 默认 `--staged --incremental`（只重跑受本次改动影响的项），`pre-merge-commit` 经 `pre-commit --full` 走 `--staged` 全量，`pre-push` 走工作区全量（不读增量缓存）；`--staged`（不带 `--incremental`）仍是全量语义，`--debt` 不变。超时（单项上限或 `limit.total` 总预算）退出码 3，违规+超时并存也取 3 并在输出分别列明；每次运行末尾打印每项耗时 / 上限 / 占比，达到 80% 提示但不自动调高。**注意 `scale` 与 `review_by_scope` 是 `--staged` 专属、工作区全量 / `pre-push` 会跳过**：`cherry-pick` / `rebase` / `--no-verify` 等绕过 `pre-commit` 后这两项靠目标项目 CI 或人工审查兜底（已知局限）；macOS/BSD `date` 下耗时与 80% 判定精度为整秒，setup 阶段命令中途无法打断、超总预算在收尾前按 exit 3 拦截。
- 增量缓存放 `<git-dir>/gate-cache/`（`meta`、`scope.cache`、`scale.cache`）：**不进仓库、不提交、不随 clone 或同步走**。只有 `--staged` 通过后才原子更新 `baseline_tree`（最近一次完全验证通过的索引树）；切分支 / 换提交、改 `gate.conf` 或机制文件 / `.gitattributes` / `MODULE_ROOT`、任意路径存在性变化（新增 / 删除 / 重命名 / 换类型，含工作区未暂存删除）、缓存损坏、任务子树或工作区 `tasks/` 变脏、索引有未合并条目，都会让缓存失效并退回全量或重跑对应项。本地可伪造 `.git/gate-cache`，与 `--no-verify` 同级；`pre-push` 工作区全量能兜住常规项，但 `scale` / `review_by_scope` 只在 `--staged` 跑、`pre-push` 跳过，靠目标项目 CI / 人工审查兜底（已知局限）。
- 校准方法：跑一次全量 / 增量，看末尾耗时表；某项接近上限（≥80% 会有提示）就手动改 `gate.conf` 对应键。默认值来源是基线实测（常规内部检查 30s、prepare 60s、task_files 60s、review_by_scope 90s、总预算 300s），不是跨项目常数。
- `.gitignore` / `.gitattributes` 变更会触发 gate_b / debt / links / architecture 重跑（排除与物化口径变了）。

### `8e5f11a` 起：`tasks/*/tmp/` 不再被忽略

旧模板的 `.gitignore` 有 `tasks/**/tmp/`，`tasks/README.md` 的目录树也列着 `tmp/`；`8e5f11a` 两处都删了，一次性产物改放系统临时目录。旧项目同步之后：

- `.gitignore` 没被本地改过 → 三方合并把这条规则删掉，`tasks/*/tmp/` 里的历史文件立刻成为未跟踪文件；
- `.gitignore` 本地改过 → 这条规则可能留在冲突里，处理方式相同。

同步后、下一次提交前：

1. 检查 `tasks/*/tmp/` 与仓内 `work/`：还要留的挪进 `tasks/<任务>/notes/`（或项目自己的约定位置）并提交，其余删除。`evidence/` 不在此列——它现在随任务目录提交，见 `AGENTS.md`。
2. 要继续忽略 `tasks/**/tmp/`：加回 `.gitignore` 并提交就行——规则被删之后，这一行属于项目的本地改动，三方合并会保留它（代价是与模板在这段上永久分歧，模板以后改到附近时可能起一次冲突）。只想本机生效、不动共享文件的，写 `.git/info/exclude`（更新器不碰 `.git/`，也不进版本库）。
3. 收尾再跑一次 `git status`，确认待提交列表里没有一次性产物——`skills/pre-review/SKILL.md` 的第一步是 `git add -A`，被忽略规则放出来的文件会被一起暂存。

## 写盘前后的三件事

**目标仓库有未提交改动时拒绝写盘**（退出码 2）：脚本写的是模板路径，你改的可能是同一批文件，混在一起提交就说不清谁写了什么。先提交或 stash，或加 `--force`。

**写盘时留现场**：`<项目>/.git/scaffold-work/<时间戳>/` 里有 `MANIFEST`（这次每条动作一行）、`REVISIONS`（base / new / 基线来源），冲突文件另有 `.ours` / `.base` / `.theirs`。放在 `.git/` 下是为了不进 `git status`——不用改项目的 `.gitignore`。

**写盘后会跑一次目标仓库的闸门**，报出存量违规数与分布，并记进 `.scaffold-version`（下次对比增减）。新装进去的规则对历史文件是全红的，这个数字应该在落盘那一刻就知道，而不是等你启用钩子才发现。

同步任务本身按 `docs/agents/任务分级.md` 的「纯文件同步」判档：只动文档与机制文件、`src/` 零改动时是 T1，不要因为文件多就升 T3（走查成本落在目标仓库，不在同步本身）。

**第一次同步可能带来 mode 变更，属预期。** 模板里 `scripts/` 下的文件现在是 `100755`，早先生成的项目是 `100644`；更新器写回脚本时会补上可执行位，所以 `git diff` 里会出现 `old mode 100644 / new mode 100755`。之后不再出现。

## 基线（旧模板）从哪来

按优先级：

| 来源 | 怎么来的 |
|---|---|
| `--from <sha>` | 你直接指定 |
| `.scaffold-version` 的 `commit=` | 生成时写入（`init` 记下当时的脚手架提交）；之后每次更新成功都会重写 |
| 按内容比对 | 拿项目文件对脚手架历史，挑最像的版本，报一致率 |

第三条是给**这个功能出现之前**生成的项目用的自举路径（以及用拷贝分发、没有 git 历史的脚手架）：`init` 发现 `templates/` 有未提交改动时记 `baseline_source=generated-dirty`、发现根本没有 `.git` 时记 `copy`，两种情况都会落到这条按内容比对的路径。一致率 < 80% 时**不合并**（退出码 2）：挑错版本会把「模板演进」和「本地改写」混成同一批冲突，比不合并危险得多。三条出路：

```bash
bash scripts/scaffold-update.sh ../p --from <sha>            # 知道就指定
bash scripts/scaffold-update.sh ../p --adopt-baseline        # 只记基线，不合并
bash scripts/scaffold-update.sh ../p --adopt-baseline <sha>
bash scripts/scaffold-update.sh ../p --accept-guess          # 确认可用，硬着头皮合
```

`--adopt-baseline` 专治「脚手架历史被重写过、按内容比对不可信」——写完基线，之后每次同步都从它算起。选中的来源会记进 `baseline_source=`，下次不再重猜。

## 三类文件

| 分类 | 例子 | 本地与模板不一致时 |
|---|---|---|
| `mechanism` | `docs/agents/*`、`skills/*`、`scripts/check-gates.*`、`.githooks/*`、`tasks/_template/*` | 取模板版；本地改动备份到现场。不论模板那一版动没动——这类文件本地改了应当报上游，而不是留着。新增的 `docs/agents/验证者.md`、`skills/user-walkthrough/SKILL.md`、`skills/security-review/SKILL.md`、`tasks/_template/postmortem.md` 也按此自动新增 |
| `content` | `AGENTS.md`、`docs/commands.md`、`docs/pitfalls.md`、`docs/project-profile.md`、`docs/release.md`、`.github/workflows/gates.yml`、`gate.conf` | 照常三方合并；项目已有同名 `gate.conf` / 画像 / 发布手册 / CI 配置时不覆盖（跳过）；想免掉反复冲突用下面的裁决 |
| 未列出 | 其余 | 默认三方合并，和不分类时一样 |

清单在 `templates/.scaffold-kinds`，只影响更新器，闸门不读它。

## 裁决：让「本地说了算」的文件不再反复冲突

`docs/commands.md`、`docs/pitfalls.md` 这类文件，模板只给骨架、项目填满内容。它们和模板的差异是**永久分歧**，不是待合并的临时差异——不记下来，每次同步都得重新判一遍，而且模板一合并就可能把项目内容拼进去。

```bash
# 这个文件永远保留项目版本
bash scripts/scaffold-update.sh ../p --write --keep-local docs/commands.md

# 这个文件取并集：模板新增的行追加进来，本地一行不删
bash scripts/scaffold-update.sh ../p --write --union .gitignore
```

裁决记在 `.scaffold-version` 的 `decision` 段，附上当时的模板 blob。之后：

- 模板没再变 → 直接跳过，不再打扰
- 模板又变了 → `keep-local` 会提示「重新判断」（内容不动，不会偷偷合并）
- `union` 会把新增的行追加进来，本地内容一条不丢

预览时裁决同样生效（只是不落盘），所以可以先看效果再决定要不要 `--write`。

## 其他开关

| 开关 | 作用 |
|---|---|
| `--diff` | 预览时打印改动内容；跳过的同名文件也给两边行数 |
| `--json <路径>` | 结果写成 JSON（基线、来源、每文件动作、闸门数），给 CI 用 |
| `--refresh-gate-count` | 只重跑闸门、更新计数，不合并（清零常跨几个工作日） |
| `--quiet` | 不打印动作清单 |
| `--force` | 目标仓库脏也写 |

## Windows

```powershell
powershell -ExecutionPolicy Bypass -File scripts\scaffold-update.ps1 ..\my-project --write
```

`PATH` 里的 `bash.exe` 常常是 System32 下的 WSL 桩，跑不了 Windows 路径，报错还会被控制台代码页吃成一行 `?`。这个包装器会先找 Git for Windows 自带的 bash，找不到就说清楚。脚本启动时也会自检 `find` 是不是 POSIX 的——Windows 的 `find.exe` 抢在前面时什么都不输出，会把「找不到文件」误读成别的结论。

脚手架 `templates/` 有未提交改动时照样能跑（「新版」取工作区），但**不记录基线提交**——下次更新会重新比对，等你把脚手架提交了就自愈。

这个**更新器**需要 bash 4 以上（macOS 自带的是 3.2，用 `brew install bash` 装的那个）。**生成出来的项目不需要**——`scripts/check-gates.sh` 只用 bash 3.2 就有的语法，macOS 上 `/bin/sh` 直接能跑（CI 的 macos 任务就是在验这条）。
