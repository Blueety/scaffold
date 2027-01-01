<!-- gate
status: DONE_WITH_CONCERNS
commit: 91ce72ec04
rejections: 3
walkthrough: na
delivery: delivered
verification: isolated
blocked_reason:
verification_record: yes
conditional_process: yes
-->

# 执行日志

## 目标

缩短脚手架仓库 CI 一轮墙钟（重点 Windows 约 71 分钟），按报告排序只做 ①⑦②⑤：Windows 子集化+全量兜底、CI 并发/超时/runner 钉版本、三个 fixture 的金样项目缓存、name-test bash 侧跨 PowerShell 轮次缓存；不改闸门语义、不删断言、不改 templates/ 产物与 init 脚本。

## 主要提交

- `91ce72ec04`：`ci: 加速 Windows CI 并缓存 fixture 金样项目`（4 个受跟踪文件 + plan/review）

## 改动文件清单

| 文件 | 改动 |
|---|---|
| `.github/workflows/check.yml` | 新增 schedule（每周一 03:17 UTC）、workflow concurrency、`changes` 判定 job、`windows` 25 分钟子集 job、`windows-full` 120 分钟全量兜底 job；linux/macos 20 分钟超时；macos 钉 macos-15 |
| `scripts/fixtures/gate-test.sh` | 新增 `GATE_SECTIONS` 选段开关（默认空=全量，未知/空段退出 2；临时过滤脚本保留 helper/收尾；footer 标记）；`new_project` 改为真实 init 一次 `gold-project` 金样、其余 `cp -r`（含 .git） |
| `scripts/fixtures/profile-test.sh` | `new_proj` 改为真实 init 一次金样、其余 `cp -r`；新增 `PROFILE_SMOKE=1` 冒烟模式（只跑最轻画像 T1 路径，6 断言） |
| `scripts/fixtures/name-test.sh` | 首轮实跑 `init.sh` UTF-8 + `LC_ALL=C` 双 locale，结果按对照序号缓存给后续 PowerShell 轮次复用；每轮仍跑 `init.ps1` 与同样断言 |
| `scripts/fixtures/update-test.sh` | 未修改：核对确认已是每模板版本真实 init 一次 + 每用例 `cp -r`（含 .git），无硬链接 |
| `tasks/2027-01-01-ci-speedup/plan.md`、`review.md`、`journal.md` | 任务文档（T2 计划、独立审查裁决单、本日志） |

## 验证结果

| 命令 | 结果 |
|---|---|
| 改前基线：`FIXTURE_TIME=1 bash scripts/fixtures/gate-test.sh`（默认 PATH 的云电脑包装器） | `结果: PASS 650 / FAIL 9`；合计 659 条断言。9 FAIL 全为环境：`hatch-git` 剥离 `core.hooksPath`/smudge 配置（日志有 `hatch-git: moved .../.git/config`）。分项：G-idx 2、G-exempt3 1、G-hookmode 2、G-hp 3、G-scope 1 |
| 改后全量：`PATH=/tmp/git-real-shim:$PATH GIT_EXEC_PATH=/tmp/git-real-exec FIXTURE_TIME=1 bash scripts/fixtures/gate-test.sh` | `结果: PASS 659 / FAIL 0`；`EXIT:0`；`[   0s] G1...` 正常起步；**断言数 659 == 基线 659**（650+9 → 659+0）；耗时约 313s（本机 1.5 核） |
| 改后 Windows 子集：`GATE_SECTIONS=G-pristine,G-first,G-crlf,G-cwd,G-hookmode,G-hp,G-prepush,G-scope,G-tpl,G-timeout,G-incr-basic bash scripts/fixtures/gate-test.sh` | `[gate-test] GATE_SECTIONS 选中 11/112 段：G-pristine,G-first,G-hookmode,G-hp,G-crlf,G-tpl,G-scope,G-prepush,G-incr-basic,G-timeout,G-cwd`；`结果: PASS 87 / FAIL 0`；rc=0。选段清单（按源顺序）：`G-pristine,G-first,G-crlf,G-cwd,G-hookmode,G-hp,G-prepush,G-scope,G-tpl,G-timeout,G-incr-basic`（11 段，其余 101 段不执行，代码与断言未删） |
| 选段边界：`GATE_SECTIONS=NOPE bash ...` / `GATE_SECTIONS=' , ' bash ...` | `错误: GATE_SECTIONS 含未知段：NOPE` rc=2；`错误: GATE_SECTIONS 为空，没有可运行的段` rc=2（不会 0 断言假绿） |
| 单段过滤复测：`FIXTURE_TIME=1 GATE_SECTIONS=G-tpl bash scripts/fixtures/gate-test.sh` | 首行输出 `[   0s] G-tpl: 模板拷出来必须能过闸门（模板与判定器不许分叉）`（无 G1 计时行泄漏、无前导空行）；`结果: PASS 10 / FAIL 0`；rc=0 |
| `bash scripts/fixtures/profile-test.sh` | `结果: PASS 28 / FAIL 0`；rc=0；耗时约 9.4s |
| `PROFILE_SMOKE=1 bash scripts/fixtures/profile-test.sh` | `[冒烟] PROFILE_SMOKE=1：只跑最轻画像 + T1 闸门冒烟，跳过其余段`；`结果: PASS 6 / FAIL 0`；rc=0 |
| `bash scripts/fixtures/update-test.sh` | `结果: PASS 94 / FAIL 0`；rc=0；耗时约 20.8s |
| `bash scripts/fixtures/name-test.sh`（本机无 PowerShell） | `跳过：这台机器没有 PowerShell，无法比对 init.ps1 的接受集（这不是失败）`；rc=0（**如实标注 skip**） |
| name-test 缓存逻辑验证（/tmp 假 pwsh/powershell.exe 均退出 1，不提交） | `结果: PASS 32 / FAIL 8`（与全程拒绝的预期一致，两轮断言数相同）；`init.sh` 调用数 40（单轮 19×2 locale + 非法 UTF-8 2 = 40），未缓存时 78 |
| `bash -n` 四个 fixture 文件 | 通过（无输出） |
| `python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/check.yml"))'` | 通过；jobs=`changes/windows/windows-full/linux/macos`；concurrency/on 解析正常 |
| `.github/workflows/check.yml` 的 `changes` 步骤脚本模拟（临时 git 仓库，7 组） | 全部 PASS：机制路径（.github/workflows、scripts/fixtures）→ full=true；仅 README → false；schedule/全零 base/缺 base 对象 → full=true |
| `git diff --name-only origin/main -- templates init.sh init.ps1` | 空（templates 与 init 未动） |
| `git diff --check origin/main` | 无输出（无空白错误/CRLF） |
| `scripts/check-tree.ps1` | 未运行：Linux 上脚本自身拒绝（`exit 3`），由 PR 的 Windows `windows`/`windows-full` job 覆盖 |

## 用户路径走查

- **执行者**: 实现者自走（T2 审查者核对执行者提供的 CLI 输出）
- **步骤与结果**:
  1. 维护者无参数跑 gate-test → `PASS 659 / FAIL 0`（断言总数同基线 659）
  2. 带 Windows 子集选段跑 gate-test → 仅 11 段，`PASS 87 / FAIL 0`；未知/空段退出 2
  3. profile-test 全量/冒烟 → 28/0、6/0；update-test → 94/0；name-test → 无 PowerShell 打印跳过 rc=0
  4. 查看 check.yml → Windows 子集（25m）+ windows-full（120m 兜底：schedule/机制路径/changes 失败回退）；concurrency PR 取消旧 run、main 不取消；macos-15
- **证据**: 本日志「验证结果」表中的命令输出关键行；独立审查原文见 `review.md`
- **卡点**: 无
- **不适用理由或等价替代**: 本仓库是脚手架源码，无产品界面；以 fixture CLI 输出、单段/未知段边界测试、workflow 过滤脚本模拟与静态检查作为等价走查
- **结论**: 不适用（以 CLI 等价验证代替）
- **走查打回次数**: 0

## 验证记录

- **本轮全量次数**: 2（基线 1 次，终验 1 次；审查后只重跑选段/静态，未再跑全量，遵守最多 2 次预算）
- **各次全量耗时**: 基线 542s（环境 9 FAIL）；终验约 313s（PASS 659 / FAIL 0）。本机 1.5 核，且基线走 hatch-git 包装器、终验走真实 git binary，只报相对量级，不外推 CI
- **受影响集 / 单套耗时**: Windows 子集 11 段约 28s（含同命令 static/G-tpl 的合并耗时 27.7s）；profile-test 约 9.4s；update-test 约 20.8s；name-test skip（含 fake 缓存验证）

## 抖动登记

| 套件 | 失败形态 | 单跑复现结果 | 处置 |
|---|---|---|---|
| gate-test 全量（基线） | 9 FAIL：G-idx 2 / G-exempt3 1 / G-hookmode 2 / G-hp 3 / G-scope 1 | 同环境日志有 `hatch-git: moved .../.git/config ... (1 other entries dropped)`；换真实 git binary + 真实 GIT_EXEC_PATH 后全量 659/0 | 云电脑包装器剥离 `core.hooksPath`/smudge 配置，非仓库缺陷；未改产品迎合环境 |

## 发布记录

- **是否发布**: 否
- **发布不适用理由**: 仅改本仓库 CI 配置与维护者 fixture 脚本，不改 templates/ 分发产物、不改 init.sh/init.ps1，不发布版本

## 依赖登记

| 依赖 | 来源 | 用途 |
|---|---|---|
| 无 | — | — |

## 安全审查

- **是否触发**: 否
- **审查依据**: 改动仅在 `.github/workflows/check.yml` 与 `scripts/fixtures/`（CI 配置/测试夹具），不涉及 auth / 支付 / 登录 / 权限 / 密钥 / 对外输入解析；CI 配置敏感路径已按 T2 走独立审查（`tasks/2027-01-01-ci-speedup/review.md`）
- **安全审查结论**: 不适用
- **安全不适用理由**: 不涉及认证、密钥、外部输入解析或线上运行时代码；workflow 复用现有 deploy key 推送通道

## CI 兜底

- **CI 配置**: `.github/workflows/check.yml`
- **无 CI 兜底**: 无
- **CI 理由**: 仓库已有 GitHub Actions 三平台 CI，本次只调整触发/选段/超时/并发

## 遇到的问题

- **云电脑 `hatch-git` 包装器导致基线 9 FAIL**：`/usr/bin/git` 是 `hatch-git`，会隔离仓库 `.git/config` 里非 allowlist 键（`core.hooksPath`、`filter.smudge` 等）并在 `git commit` 的 `git maintenance` 子进程里再次触发。基线日志中 G-idx 的 smudge 2 条、G-exempt3 路径原文 1 条、G-hookmode 2 条、G-hp 3 条、G-scope 1 条因此失败。本地验证用 `/tmp/git-real-shim/git -> /usr/lib/git-core/git.real` + `/tmp/git-real-exec`（全部 `git-*` 指向 git.real）+ `PATH`/`GIT_EXEC_PATH` 覆盖；未改仓库脚本或产品逻辑。另：G-hp 原有用例标签里的反引号 `.githooks/` 在 bash 里会执行并打印 `.githooks/: Is a directory`，是既有输出噪声，不影响断言，本轮未改。
- **审查发现 3 条并已修复**：Important 1（changes job 失败时 windows-full 被跳过 → 改为 `!cancelled() && (needs.changes.result != 'success' || ...)`）、Minor 1（G1 `sec` 计时行泄漏到所有子集 → header_end 退到 sec 行前）、Minor 2（awk 变量 `n` 复用导致过滤脚本前置空行 → BEGIN 末尾 `n = 0`）。修复后复测：G-tpl 单段无泄漏/无空行、Windows 子集 87/0、未知/空段仍退出 2。
- **PR 自身会触发 `windows-full`**：本 PR 改动命中机制路径（`.github/workflows/`、`scripts/`），所以 PR CI 会同时跑 `windows` 子集与 `windows-full` 全量；这是路径过滤设计的预期结果，不能只看 `windows` 子集 job 的耗时判断整轮墙钟。
- **name-test 无 PowerShell 本机无法真跑 `init.ps1`**：用假 pwsh 验证了缓存命中、调用次数下降（78→40）和两轮断言数一致；真实 PowerShell 7/5 的接受集一致性留给 Windows CI。

## 下次注意什么

- `scripts/fixtures/gate-test.sh` 的 `GATE_SECTIONS` 有跨段依赖：`G-arch-2`/`G-arch-3` 依赖 `G-arch-1` 设置的 `$P`，若单独选它们会失败；Windows 子集 11 段已核对自包含。
  去向: journal
- 云电脑上跑依赖 hooks / smudge 的 fixture 前，先把真实 git binary 与真实 `GIT_EXEC_PATH` 放到 `PATH` 前（`/tmp/git-real-shim` + `/tmp/git-real-exec` 做法可复现）；否则 `hatch-git` 会制造 9 条环境假 FAIL，不要改产品去迎合。
  去向: journal
- Windows 子集首次 PR 实测后，确认 `windows` job 的 15–18 分钟预期与 `windows-full`/schedule 的兜底实际运行；不要因为 PR 自身触发全量就误判子集失败。
  去向: journal

## 涉及的 ADR

- 无

## 下一步

- PR 触发的真实 CI 实测（重点 Windows `windows` 子集耗时、`windows-full` 全量与 schedule/路径过滤实际触发、Windows 上 `cp -r` 复制 `.git` 与 Git Bash 过滤临时脚本的行为；本机无法验证）
  分级: 必须
  去向: journal
- 给 MINGW 大小写折叠分支补用例（报告指出的无覆盖项；本轮只登记不补）
  分级: 建议
  去向: journal
- 给 `scripts/scaffold-update.ps1` 补 fixture 验收（报告指出的无覆盖项；本轮只登记不补）
  分级: 建议
  去向: journal
- 报告建议的 macOS 设为非 required 需在 GitHub 分支保护设置里改（仓库文件外；本轮未擅自改也不具备权限，留给仓库管理员）
  分级: 建议
  去向: journal

## 雾区变化

- **解掉的雾区项**: 无
- **新增的雾区项**: Windows 子集在真实 runner 上的耗时与 `windows-full` 触发频率待首轮 PR CI 实测（不新增任务）

## 一致性走查

- **本次是否走查**: 未到触发条件

## 结束状态

- **计划收尾 rev**: 1
- **低于目标原因**: plan `target_verification: end_to_end`；本机无 Windows/PowerShell/macOS 真机，真实平台验证由 PR CI 完成，故本地验证标 isolated（DONE_WITH_CONCERNS）
- **worktree 清理**: 无并行切片
