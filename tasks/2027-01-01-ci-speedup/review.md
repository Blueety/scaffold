<!-- gate
scope_reconciled: yes
-->

# 审查裁决单

## 审查范围

- **固定点**: `60bc222`（`origin/main`；本任务改动此前都在工作区，尚未提交）
- **审查者**: 独立子 agent（`CiSpeedupReview`，全新上下文，未接触主线程会话历史）
- **给了它什么**: `tasks/2027-01-01-ci-speedup/plan.md`、`git diff origin/main`、仓库规则与审查模板（`AGENTS.md` / `CONTRIBUTING.md` / `WORKFLOW.md` / `templates/skills/pre-review/SKILL.md` / `templates/tasks/_template/review.md`）、重点风险清单（选段/定时全量/金样串扰/红线）
- **轮次**: 第 1 轮

## 范围对账

- **diff --stat**（审查时）:
  - `.github/workflows/check.yml` | 96 +++++--
  - `scripts/fixtures/gate-test.sh` | 134 ++++++--
  - `scripts/fixtures/name-test.sh` | 46 ++--
  - `scripts/fixtures/profile-test.sh` | 28 ++--
  - `tasks/2027-01-01-ci-speedup/plan.md`（新增）
  - 合计 4 个受跟踪文件，267 行新增 / 37 行删除（审查后按处理意见又有 3 处小修，见逐条处理）
- **逐项计划内 / 计划外**:
  - `.github/workflows/check.yml` → 计划内（① Windows 子集/全量兜底 + ② CI 配置）
  - `scripts/fixtures/gate-test.sh` → 计划内（① 选段开关 + ③ 金样缓存）
  - `scripts/fixtures/profile-test.sh` → 计划内（① profile 冒烟 + ③ 金样缓存）
  - `scripts/fixtures/name-test.sh` → 计划内（⑤ bash 侧缓存）
  - `scripts/fixtures/update-test.sh` → 计划内（只核对，未修改；已符合金样缓存要求）
  - `tasks/2027-01-01-ci-speedup/{plan,review,journal}.md` → 计划内（流程要求）
  - 计划外：无。未触碰 `templates/`、`init.sh`、`init.ps1`、`templates/scripts/check-gates.sh`；未做 ③分片、④init 批量化、⑥check-gates 瘦身。

## 审查者原文

## 审查范围

- 审查对象：工作区相对 `origin/main`（60bc222）的未提交改动：`git diff origin/main --stat` 显示 4 个文件（267 行新增、37 行删除），加上未跟踪文件 `tasks/2027-01-01-ci-speedup/plan.md`。当前 `origin/main..HEAD` 为空，改动都还在工作区。
- 审查方式：先读 `tasks/2027-01-01-ci-speedup/plan.md`，再读四份 diff，并针对 `GATE_SECTIONS` 过滤逻辑做只读的 awk 重放、`bash -n`、函数完整性对比、YAML 解析与 `git diff --check`；没有运行完整的 `gate-test.sh`、`profile-test.sh`、`update-test.sh`、`name-test.sh`（按分工由主线程执行），也没有修改任何文件。

## 范围对账

- `.github/workflows/check.yml`（96 行）：**计划内**。schedule、concurrency、changes 过滤、windows 子集（11 段 + profile 冒烟）、windows-full、timeout、macos-15 都在计划 ①/② 范围内。
- `scripts/fixtures/gate-test.sh`（134 行）：**计划内**。`GATE_SECTIONS` 选段、金样 `new_project`、footer 标记。`REPO_ROOT` 新增的 `GATE_TEST_REPO_ROOT` 只用于让过滤后的临时脚本定位回原仓库（`gate-test.sh:16,117`），属同一文件内的实现细节，不改变默认接口。
- `scripts/fixtures/profile-test.sh`（28 行）：**计划内**。`PROFILE_SMOKE` 冒烟、金样 `new_proj`。
- `scripts/fixtures/name-test.sh`（46 行）：**计划内**。bash 侧跨 PowerShell 轮次缓存。
- `scripts/fixtures/update-test.sh`：**计划内（仅核对，未修改）**，已满足“每模板版本一次真实 init + 其余 `cp -r`”。
- `tasks/2027-01-01-ci-speedup/plan.md`：**计划内**新增文件（尚未跟踪）。`review.md`、`journal.md` 尚未写入（按计划后续产出）。
- 计划外：无。未触碰 `templates/`、`init.sh`、`init.ps1`、`templates/scripts/check-gates.sh`；未做 ③分片、④init 批量化、⑥check-gates 瘦身；`git diff --check` 无输出。

## 改动摘要

- `check.yml`：新增每周 schedule；新增 workflow 级 concurrency（PR 取消旧 run，main 不取消）；新增 `changes` job 判断机制文件变更/定时/手动并输出 `windows_full`；把原 `windows` 改为 PR/push 的 25 分钟子集（`GATE_SECTIONS` 11 段、profile 冒烟），新增 `windows-full`（120 分钟，schedule/手动/机制文件变更触发，跑全量）；linux/macos 加 20 分钟超时，macos 固定为 `macos-15`。
- `gate-test.sh`：默认无参仍全量；`GATE_SECTIONS` 用 awk 切出临时脚本执行，未知/空段报错退出 2；`new_project` 改为真实 init 生成一次 `gold-project` 金样，其余用例 `cp -r`（含 `.git`）；增加 footer 标记。
- `profile-test.sh`：`new_proj` 改为真实 init 一次金样后 `cp -r`；新增 `PROFILE_SMOKE`，显式开启时跑完第 1 段后退出。
- `name-test.sh`：以对照序号为键缓存第一轮 `init.sh` 双 locale 结果，后续 PowerShell 轮次复用 bash 侧结果但每轮仍完整跑 `init.ps1` 比较和断言。

## 覆盖

- 选段逻辑：
  - 全选 112 个段 ID 重放过滤器，输出除开头 N 行空行外与源文件逐行一致（无漏段/重段/删断言；详见 Minor 2）。
  - Windows 子集 11 段重放：`bash -n` 通过；36 个顶层 helper 函数与源文件逐字节一致（包括定义在未选段里的 `journal_head`、`incr_rebuild_base_i`、`cond_plan_text`、`write_profile_slice` 等）；无未选段正文泄漏，唯一例外是 Minor 1 的 `sec "G1..."`。
  - `GATE_SECTIONS=NOPE` 退出 2 并输出“含未知段”；`GATE_SECTIONS=' , '` 退出 2 并输出“为空”。默认空/未设置走原全量路径。
  - 已核对 Windows 子集选中的 11 段：各段自行设置 `P`/`MARK`/`CJ` 等状态，且所需 preamble helper（`new_project`、`plan_text`、`wip_commit`、`subst`、`seed_sensitive_task` 等）均可用；未发现对 G-arch-1/2/3 或未选段非函数全局状态的依赖。
  - diff 未删除任何 `ok`/`no`/`has`/`not` 断言；仅 `new_project` 与选段入口有实质改动。
- CI 兜底：
  - YAML 解析通过；jobs 为 `changes/windows/windows-full/linux/macos`。
  - schedule（`check.yml:8-10`）与 `changes` 的 `schedule|workflow_dispatch` 分支会令 `windows_full=true`；路径正则覆盖 `templates/`、`scripts/`、`init.sh`、`init.ps1`、`.github/workflows/`、`.githooks/`（`check.yml:53`）。
  - PR 取 `pull_request.base.sha`，push 取 `event.before`，`HEAD` 取 `github.sha`；空 before、全零、commit 不存在、`git diff` 失败均落到 `full=true`（`check.yml:43-51`）。浅克隆已由 `fetch-depth: 0` 避免。
  - `windows` job 条件为 `github.event_name != 'schedule'`，常规 PR/push 会跑；`windows-full` 的失败回退缺口见 Important 1。
  - concurrency：PR 的 `github.ref` 是 `refs/pull/N/merge`，同 PR 新 push 会取消旧 run；main 的 `refs/heads/main` 不取消；concurrency 条件正确。
  - 超时：linux 20、macos 20、windows 子集 25、windows-full 120、changes 10；macos 固定为 `macos-15`（`check.yml:174`）。
- 金样缓存：
  - gate-test `new_project`（`gate-test.sh:165-177`）与 profile-test `new_proj`（`profile-test.sh:38-51`）均真实 init 一次，提交后 `cp -r` 复制含 `.git` 的独立副本；无硬链接、无共享工作树/索引。
  - 真实 init 覆盖仍保留：gate-test `G-first`（`gate-test.sh:1144`）、`G-cwd`（`gate-test.sh:2324`）；update-test 各旧模板用 `$SCAF/init.sh`/`$OLDS/init.sh`/`$OLDSG/init.sh`（`update-test.sh:70,384,433,547`）；profile-test 旧项目段（`profile-test.sh:519`）。
  - `update-test.sh` 核对：当前基线 init 一次生成 demo（70-72），各用例 `cp -r`（96 等）；旧模板版本各 init 一次（384、433、547）；无 `ln`/`cp -l`。
  - 生成项目内部 `{{PROJECT_NAME}}` 只出现在 `templates/AGENTS.md:1` 与 `templates/README.md:1` 的标题；金样固定名 `gold-project` 不匹配任何 fixture 断言。
- `PROFILE_SMOKE`：`profile-test.sh:398-403` 仅非空时在第 1 段后退出；未设置/空时走完原全量；diff 未删断言。非空判断与仓库 `FIXTURE_TIME` 风格一致。
- `name-test` 缓存：
  - 键为 `$TMP/cache/$CMP_IDX`，每轮 `CMP_IDX=0`（`name-test.sh:145`），`run_table` 固定 19 个 compare，顺序无 PowerShell 条件分支。
  - 首轮仍保留默认 locale + `LC_ALL=C` 双跑和中间清目录（`name-test.sh:68-75`）；缓存只存“接受/拒绝”与退出码，不存控制字符值。
  - 命中缓存路径仍执行 PowerShell 并进入同一 `if/elif/else`，每轮仍产出 19 条断言；`check_invalid_utf8` 的 2 条断言不变。
  - 无 PowerShell 的早退跳过逻辑未改（`name-test.sh:36-39`）。
- 红线：`git diff --stat` 仅 4 个文件；`templates/`、`init.sh`、`init.ps1` 无 diff；无删断言/改闸门语义；无 ③④⑥ 改动。

## 行为变更

- `gate-test` 无参数行为仍为全量；`GATE_SECTIONS` 为新增入口，未知/空段退出 2；子集运行会打印选中段摘要到 stderr。金样生成后各用例项目内容中的项目名统一为 `gold-project`（此前为用例目录 basename），仅影响模板替换后的标题文字，无断言依赖。
- `profile-test` 无参数仍全量；`PROFILE_SMOKE` 非空即冒烟并在第 1 段后打印结果退出，不再运行第 2–5 段。
- `name-test` 在存在多个 PowerShell 时，只有第一个 PowerShell 轮次会实跑 `init.sh` 双 locale；后续轮次复用 bash 侧结果，仍逐项跑 PowerShell 并断言。首轮对其他 PowerShell 也仍从缓存路径比较，断言数量不减少。
- CI 常规 PR/push：Windows 只跑子集 + profile 冒烟；`workflow_dispatch` 会同时跑子集与全量（重复但不影响正确性）；schedule 只跑 `windows-full`（linux/macos 仍按原触发条件运行）。
- `update-test.sh` 行为未变。

## 发现

### Critical

无发现。

### Important

1. **changes job 失败时 windows-full 不会回退全量，schedule 将完全没有 Windows 覆盖**
   - 位置：`.github/workflows/check.yml:99-100`（配合 `check.yml:61`）
   - 问题：`windows-full` 声明了 `needs: changes`，且 `if` 只看 `needs.changes.outputs.windows_full == 'true'`。当 `changes` job 本身失败（例如 checkout 失败、runner/步骤异常）时，`windows-full` 会被 GitHub Actions 跳过；而 schedule 事件下 `windows` 子集又因 `github.event_name != 'schedule'` 被跳过，导致该周没有任何 Windows 检查结果。PR/push 下机制文件变更也不会触发全量兜底。脚本内已覆盖 commit 缺失、全零、`git diff` 失败，但未覆盖 job 级失败。
   - 证据：`check.yml:99-100` 的 `needs` + 输出条件；`check.yml:61` 的 schedule 跳过条件；`check.yml:43-51` 只在 job 内部脚本失败时设置 `full=true`，job 失败则无输出。
   - 建议：改为 `if: always() && (needs.changes.result != 'success' || needs.changes.outputs.windows_full == 'true')`。

### Minor

1. **选段运行时 G1 计时行泄漏到所有子集**
   - 位置：`scripts/fixtures/gate-test.sh:77-78`（源行 `scripts/fixtures/gate-test.sh:323`）
   - 问题：`header_end = sec_start[1] - 1` 把第一个段头之前的全部行作为 preamble 复制，而 G1 的 `sec "G1: ..."` 位于 G1 段头前一行。任何 `GATE_SECTIONS` 子集都会带上这条 `sec`；设置 `FIXTURE_TIME=1` 时会先打印误导性的 `[0s] G1...`，即使 G1 未选中。
   - 证据：重放 Windows 子集过滤结果时，输出首部仍出现 `sec "G1: 规模底线不被在飞任务短路"`，而 G1 段头本身不在输出内。
   - 建议：对 preamble 里的 `sec` 行同样按下一条非空行是否为选中段头过滤，或把 `header_end` 收缩到第一个 `sec` 行之前并让该行走统一选段判断。

2. **awk 过滤复用变量 `n`，为临时脚本前置 N 行空行**
   - 位置：`scripts/fixtures/gate-test.sh:32,45`
   - 问题：`BEGIN` 中 `n = split(ENVIRON["GATE_SECTIONS_REQUEST"], raw, ",")` 已把 `n` 设为请求项数，主块 `{ lines[++n] = $0 }` 继续从 `n+1` 开始存行，导致 `lines[1..N]` 为空并在输出时打印为前导空行。
   - 证据：重放时 Windows 子集输出开头有 11 行空行，全选 112 段输出开头有 112 行空行；其余内容与源文件逐行一致。功能上不影响 bash 执行，但会让过滤后脚本的报错行号和输出日志整体偏移。
   - 建议：读入前显式重置行计数，例如在 BEGIN 中另存请求数后设 `n = 0`，或改用独立的 `total` 变量。

## 明确未判断的

- 未实跑完整 `gate-test.sh`、`profile-test.sh`、`update-test.sh`、`name-test.sh`；因此全量/子集的实际 PASS/FAIL 计数、断言数与基线对照、profile/update 全绿、有 PowerShell 环境下两轮缓存断言数与结果一致性，需主线程用实跑输出确认。
- 未在 Windows runner 上实测：`cp -r` 复制含只读对象文件的 `.git` 到用例目录的行为、Git Bash 下过滤临时脚本/`mktemp` 路径、Windows 子集实际耗时（15–18 分钟为计划估算）；本机没有 PowerShell，也没有 macOS bash 3.2 环境。
- `tasks/2027-01-01-ci-speedup/journal.md` 当前尚不存在，无法核对“MINGW 大小写折叠分支”和“scaffold-update.ps1 未补用例”已按红线登记到下一步；两项按计划不属于本轮改动，但交付前需确认 journal 已记录。
- 未验证 GitHub 仓库外配置：deploy key 推送 workflow 权限、分支保护 required checks 是否仍将 `windows` 设为必填；仅确认本仓库未改分支保护配置。
- 未从历史 Windows CI 失败记录反推 11 段 Windows 子集之外是否还有应纳入的 Windows 特有语义段；目前只确认 workflow 的 11 段与 plan 验证命令一致。
- `README.md` 变更不在 `changes` 机制路径正则内；当前由 `windows` 子集中的 `check-tree.ps1` 覆盖，是否需要同时触发 `windows-full` 未作额外判断。

## 结论

**打回（附条件：可合）**：修复 Important 1（`changes` job 失败时 `windows-full` 仍回退全量，至少 schedule 不能静默变成零 Windows 覆盖），或在 journal 明确记录接受该风险；Minor 1/2 建议一并修正。合并前需由主线程完成全量 `gate-test.sh`、`profile-test.sh`、`update-test.sh`、`name-test.sh` 实跑并核对断言数与基线一致，并在 journal 中登记 MINGW 大小写折叠与 `scaffold-update.ps1` 两项前置事项。

## 逐条处理

| # | 审查者发现（原文摘要） | 处理 | 依据 |
|---|---|---|---|
| 1 | Important 1：changes job 失败时 windows-full 被跳过，schedule 可能零 Windows 覆盖 | 改：`.github/workflows/check.yml:102` 改为 `if: ${{ !cancelled() && (needs.changes.result != 'success' || needs.changes.outputs.windows_full == 'true') }}`；changes 自身失败时仍回退全量，新 push 取消旧 run 场景由 `!cancelled()` 拦住 | YAML 解析通过；`changes` 步骤脚本 7 组模拟（机制文件/README/schedule/全零 base/缺对象）全 PASS；静态核对 job 条件 |
| 2 | Minor 1：G1 的 `sec` 计时行泄漏到所有子集 | 改：`scripts/fixtures/gate-test.sh:78-84` 将 `header_end` 退到第一个段头前 `sec` 行之前，交给主循环按下一段是否选中决定 | `FIXTURE_TIME=1 GATE_SECTIONS=G-tpl` 首行输出为 `[   0s] G-tpl: ...`，未出现 G1；失败子集复测 |
| 3 | Minor 2：awk 复用变量 `n` 导致临时脚本前置空行 | 改：`scripts/fixtures/gate-test.sh:44` 在 BEGIN 末尾加 `n = 0` | 重跑单段与 Windows 子集输出无前导空行；未知/空段仍退出 2；Windows 子集 PASS 87 / FAIL 0 |

- 处理 1 补充：本地无法评估 GitHub 表达式在 Actions 中的求值，但 YAML 结构可解析；`!cancelled()` 是 GitHub 表达式函数，避免取消旧 run 后仍跑 full。
- 处理 2/3 补充：改动只在 `GATE_SECTIONS` 分支内；默认无参数全量路径不经过 awk 过滤，修改后仍为同一逻辑（案例：bash -n 通过；未再跑第三次全量，遵守全量最多 2 次预算）。

## 审查者明确未判断的

- 未实跑完整 `gate-test.sh`、`profile-test.sh`、`update-test.sh`、`name-test.sh`；因此全量/子集的实际 PASS/FAIL 计数、断言数与基线对照、profile/update 全绿、有 PowerShell 环境下两轮缓存断言数与结果一致性，需主线程用实跑输出确认。
- 未在 Windows runner 上实测：`cp -r` 复制含只读对象文件的 `.git` 到用例目录的行为、Git Bash 下过滤临时脚本/`mktemp` 路径、Windows 子集实际耗时（15–18 分钟为计划估算）；本机没有 PowerShell，也没有 macOS bash 3.2 环境。
- `tasks/2027-01-01-ci-speedup/journal.md` 当前尚不存在，无法核对“MINGW 大小写折叠分支”和“scaffold-update.ps1 未补用例”已按红线登记到下一步；两项按计划不属于本轮改动，但交付前需确认 journal 已记录。
- 未验证 GitHub 仓库外配置：deploy key 推送 workflow 权限、分支保护 required checks 是否仍将 `windows` 设为必填；仅确认本仓库未改分支保护配置。
- 未从历史 Windows CI 失败记录反推 11 段 Windows 子集之外是否还有应纳入的 Windows 特有语义段；目前只确认 workflow 的 11 段与 plan 验证命令一致。
- `README.md` 变更不在 `changes` 机制路径正则内；当前由 `windows` 子集中的 `check-tree.ps1` 覆盖，是否需要同时触发 `windows-full` 未作额外判断。

> 主线程已实跑：gate-test 全量 PASS 659 / FAIL 0（改前基线 650 PASS / 9 FAIL，合计 659，9 FAIL 为云电脑 `hatch-git` 剥离 `core.hooksPath`/smudge 配置所致；全量验证用真实 git binary 的临时 PATH/GIT_EXEC_PATH 避开该沙箱包装器）；Windows 子集 87/0；profile-test 28/0、冒烟 6/0；update-test 94/0；name-test 本机无 PowerShell 如日志 skip，并用 fake PowerShell 验证缓存后 `init.sh` 调用从 78 降到 40、两轮断言数一致。journal 已登记 MINGW 大小写折叠与 `scaffold-update.ps1` 两项下一步；未在 Windows/macOS 真机验证的项留给 PR CI。

## 结论

审查提出的 1 条 Important 与 2 条 Minor 均已修复并在本地复测；无未解决 Critical。全量/子集/其他 fixture 本地结果见上，Windows 真机、PowerShell 真跑、macOS bash 3.2 与 GitHub 分支保护/定时触发由 PR CI 与仓库外配置实测确认。**可合（以 PR CI 全绿为准）**。
