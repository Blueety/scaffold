<!-- gate
tier: T2
type: refactor
target_delivery: delivered
target_verification: end_to_end
confidence: plausible
rev: 1
verification_budget: yes
conditional_process: yes
-->

# 实施计划

## 任务概要

- **目标**: 缩短本仓库 CI 一轮墙钟（重点 Windows 71m），只做报告排序的 ①⑦②⑤：Windows 子集化+全量兜底、CI 并发/超时/runner 钉版本、三个 fixture 的金样项目缓存、name-test bash 侧跨 PowerShell 轮次缓存；不改闸门语义、不删断言、不改 templates/ 产物与 init 脚本。
- **相关文件**:
  - `.github/workflows/check.yml`
  - `scripts/fixtures/gate-test.sh`
  - `scripts/fixtures/profile-test.sh`
  - `scripts/fixtures/update-test.sh`
  - `scripts/fixtures/name-test.sh`
  - `tasks/2027-01-01-ci-speedup/plan.md`
  - `tasks/2027-01-01-ci-speedup/review.md`
  - `tasks/2027-01-01-ci-speedup/journal.md`
- **验证命令**: `bash scripts/fixtures/gate-test.sh`（全量）；`GATE_SECTIONS=G-pristine,G-first,G-crlf,G-cwd,G-hookmode,G-hp,G-prepush,G-scope,G-tpl,G-timeout,G-incr-basic bash scripts/fixtures/gate-test.sh`（Windows 子集）；`bash scripts/fixtures/profile-test.sh`；`PROFILE_SMOKE=1 bash scripts/fixtures/profile-test.sh`；`bash scripts/fixtures/update-test.sh`；`bash scripts/fixtures/name-test.sh`
- **最弱假设**: Windows 子集后的 15–18 分钟为报告估算，本机 1.5 核且无 PowerShell，无法实测 Windows runner；改后以 PR 触发的真实 CI 结果为准。若 Windows 子集选段漏掉跨平台依赖，PR CI 会暴露。
- **置信度证据**:

## 验证预算

- **预估全量时长**: 本机 gate-test 全量约 11 分钟（报告与实测基准），本次验证最多跑 2 次全量；其余 fixture 单跑
- **并行方式**: 无（串行）；本机 1.5 核并行无收益，且全量 gate-test 会写同一环境资源
- **时间上限**: 30 分钟（本地验证阶段）；超时停下并汇报
- **T3 选档理由**: 不适用

## 发布影响

- **是否发版**: 否
- **影响谁**: 不适用
- **回滚路径与时长**: 不适用
- **发布不适用理由**: 只改本仓库 CI 配置与维护者 fixture 脚本，不改 templates/ 分发产物、不改 init.sh/init.ps1，不发布版本

## 数据影响

- **迁移方式**: 无 schema 变更
- **备份与恢复演练**: 不涉及写数据
- **数据不适用理由**: CI 配置与 fixture 缓存改动不触碰任何存量数据

## 非功能预算

- **性能**: Windows 常规 PR/push CI 子集后预期 15–18 分钟（CI 实测验证，本机不外推）；本地 gate-test 全量断言数与改前一致（约 650 条）
- **无障碍**: 不适用（纯 CLI / CI 配置）
- **兼容**: 不改生成项目产物；保持 macOS 系统 bash 3.2 对分发脚本的约束，不向 templates/ 引入 bash 4 语法；profile-test 保持 bash 3.2+ 兼容
- **非功能不适用理由**: 不涉及界面；兼容性按现有 CI 三平台约束

## 并行评估

- **可并行切片**: 无（改动集中在共享的 check.yml 与 fixture 脚本，且验证依赖同一份工作区与全量 gate-test）
- **串行切片**: 01 窗口子集与全量兜底；02 CI 并发与超时；03 fixture 金样缓存；04 name-test 缓存
- **串行理由**: 文件重叠（check.yml 同时承载 01/02；gate-test/profile-test 同时承载 01/03）与依赖（选段与金样缓存都要在同一次全量验证中核对断言数）

## 步骤

| # | 步骤 | 文件范围 | 风险 | 验证 |
|---|---|---|---|---|
| 1 | 记录全量 gate-test 基线断言数（改前） | 只读运行 | 本机环境抖动（云电脑 git 安全过滤）会让个别断言失败 | 保存日志，失败只重跑失败段 |
| 2 | gate-test 加段选择开关（默认空=全量）+ 金样项目缓存 | scripts/fixtures/gate-test.sh | 选段丢 helper 或漏依赖导致子集假绿/假红；金样 .git 污染串扰 | 全量断言数对照；子集运行核对选中断言数；检查每个用例目录独立 |
| 3 | profile-test 加冒烟模式 + 金样项目缓存；确认 update-test 已是每模板版本一次 init + 每用例 cp -r | scripts/fixtures/profile-test.sh、scripts/fixtures/update-test.sh | 冒烟模式改变默认行为；金样拷贝串扰 | profile-test 全量与冒烟各跑；update-test 全跑 |
| 4 | name-test bash 侧结果跨 PowerShell 轮次缓存（保留 locale 双跑） | scripts/fixtures/name-test.sh | 缓存键错位导致两轮结果串；控制字符值不能当键 | 有 PowerShell 跑全；无 PowerShell 如实标注 skip，并静态检查计数逻辑 |
| 5 | check.yml：Windows 子集/全量 job、schedule+机制路径触发全量、concurrency、timeout-minutes、macos-15 | .github/workflows/check.yml | deploy key 推 workflow 被拒；路径过滤/条件写错导致全量不触发或子集漏跑 | YAML 解析；逻辑核对；推送后看 PR CI |
| 6 | 独立审查者审 diff（选段漏段、定时全量完整性、金样串扰）→ review.md | tasks/2027-01-01-ci-speedup/review.md | 派不出独立审查则阻塞上报 | 新子 agent 只给 diff/材料，无主线程历史 |
| 7 | 跑最终验证并写 journal.md，提交推送开 PR | tasks/2027-01-01-ci-speedup/journal.md | 提交钩子与推送权限 | 全量 + 各 fixture 输出原文；PR 链接或分支状态 |

## 验收-证据映射表

| 验收条目 | 证据方式 | 类型 |
|---|---|---|
| ① Windows 子集化：PR/push 时 Windows 跑 check-tree、name-test、gate-test 独有平台段、update-test，profile 只保留冒烟；默认无参数 gate-test 仍全量 | 检查 `.github/workflows/check.yml` 与子集运行输出；全量运行断言数与基线对照；独立审查逐段核对 | 命令 |
| ① 全量兜底：每周 schedule 跑 Windows 全量；机制文件（templates/scripts、scripts/fixtures、.github/workflows 等）变更触发全量 job | 审阅 `changes` 检测逻辑与 job 条件；构造路径匹配测试（本地 shell 模拟） | 命令 |
| ② CI 配置：concurrency 取消 PR 旧 run、main 不取消；macos 15–20、linux 20、windows 子集 25、windows 全量单独给足；macos 钉 macos-15 | 检查 YAML；YAML 解析命令 | 命令 |
| ② macos 非 required 建议只写进汇报，不改分支保护 | 汇报与 journal 记录；确认未改仓库外配置 | 人工确认 |
| ③ gate-test/profile-test 的 new_project 改为 init 一次生成金样、其余 cp -r 金样（含 .git），禁用硬链接；update-test 已按模板版本一次 init、其余 cp -r 核对无硬链接；保留真实 init 覆盖段 | 阅读脚本 diff；运行三个 fixture 全绿；检查同一金样被多个用例修改后不串扰 | 命令 |
| ④ name-test bash 侧结果跨 PowerShell 轮次缓存，locale 双跑保留，断言数不变 | 脚本静态核对；本机无 PowerShell 时如实标注跳过；有 PowerShell 环境由 Windows CI 验证 | 命令 |
| 红线：不改闸门语义、不删断言；本地默认全量断言数改前≈改后（约 650） | 基线日志与最终日志 PASS/FAIL 计数原文对照 | 命令 |
| 红线：templates/ 产物字节等价不变，init.sh/init.ps1 不动 | `git diff --stat` 确认未触 templates/ 与 init 脚本；本地生成物比对不回归 | 命令 |
| 红线：workflow 推送走 deploy key；若被 GitHub 拒绝则停下汇报不绕 | git push 输出原文与最终状态 | 命令 |
| 红线：两项无覆盖只登记 journal 下一步（MINGW 大小写折叠分支、scaffold-update.ps1） | journal.md「下一步」检查 | 人工确认 |
| 流程：T2 任务目录 plan/review/journal，独立子 agent 审 diff，结论落 review.md | 文件存在与审查者输出原文 | 人工确认 |
| 流程：本机全量 gate-test 至少一次全绿、profile-test、update-test、name-test 输出原文 | 命令输出日志与 journal 记录 | 命令 |
| 交付：提交并推送 feat/ci-speedup，开 PR（不可用则汇报分支已推），不合并 main | `git push` / PR 命令输出 | 命令 |

## 测试 Seam

- **要测的 seam**: 夹具脚本的命令行/环境变量入口（`GATE_SECTIONS`、`PROFILE_SMOKE`）与 CI workflow 触发条件；不新增产品接口
- **公开接口是什么**: `bash scripts/fixtures/gate-test.sh`（无参数全量）；`GATE_SECTIONS=...`；`bash scripts/fixtures/profile-test.sh`（默认全量）；`PROFILE_SMOKE=1`；CI workflow job 入口与路径/事件条件
- **错误与边界**: 未知 GATE_SECTIONS 段名必须报错退出 2（不能静默 0 断言通过）；空/重复段名；helper 定义在未选段内仍需加载；金样目录被多个用例复制后互不串扰；无 PowerShell 时 name-test 保持跳过退出 0；无机制路径变更时 windows-full 不跑
- **为什么选这个 seam**: 这是夹具与 CI 的对外行为入口，验收与回归都在此边界；不深入改闸门判定逻辑，避免触碰红线

## 用户路径走查

- **执行者**: T2 审查者核对执行者提供的命令输出（本仓库无运行时界面）
- **用户入口**: 维护者命令 `bash scripts/fixtures/{gate-test,profile-test,update-test,name-test}.sh` 与 GitHub PR CI
- **主要路径与预期**:
  1. 无参数运行 gate-test 全量 → PASS 数与基线一致、FAIL 0
  2. 带 GATE_SECTIONS 运行子集 → 仅输出选中段并 PASS，未选段不运行，未知段报错
  3. profile-test 默认全量与 PROFILE_SMOKE=1 → 全量断言不变，冒烟仅跑核心路径
  4. 查看 CI workflow → PR 子集、main 推送子集、机制变更/定时 full、concurrency/timeout 符合
- **最早端到端检查点切片**: 无（非面向用户切片）
- **早期冒烟与收尾走查**: 子集与冒烟本地运行即主路径子集；收尾核对 CI 配置与日志
- **不适用理由或等价替代**: 本仓库为脚手架源码无产品界面；用 CLI 命令输出与 workflow 审阅作为等价走查

## 修 bug 时必填

- **能变红的命令**: 不适用（type=refactor）
- **已实跑的输出**: 不适用
- **是否已最小化**: 不适用
- **3–5 个排序假设**: 不适用

## 豁免

- **项**:
- **理由**:
- **到期复查**:

## 修订记录

- 无

## 不做什么

- 不做 ③ gate-test 分片并行、④ init.sh 批量化、⑥ check-gates 瘦身（按范围排除）
- 不删用例断言、不改闸门判定语义、不改 templates/ 与 init.sh/init.ps1
- 不为 MINGW 大小写折叠分支、scaffold-update.ps1 补用例（只登记 journal 下一步）
- 不擅自修改 GitHub 分支保护 required checks（macos 非 required 只汇报）

## 预估 diff 范围

- 新增文件: `tasks/2027-01-01-ci-speedup/plan.md`、`review.md`、`journal.md`
- 修改文件: `.github/workflows/check.yml`、`scripts/fixtures/gate-test.sh`、`scripts/fixtures/profile-test.sh`、`scripts/fixtures/name-test.sh`（update-test 仅核对，必要时小改）
- 删除文件: 无

## 确认

- [x] 人已审阅计划（任务说明已授权范围）
- [x] 档位声明与实际文件范围一致
- [x] 文件范围合理
- [x] 没有遗漏测试
- [x] 测试 seam 已写入本节
- [x] 验收清单包含真实用户路径走查（不适用已写明理由或等价替代）
- [x] 没有引入不必要依赖
- [x] 验收-证据映射表已填（T2 / T3；T1 不填）
- [x] speculative 的第一步是调研 / 探针，或用户明确接受风险并在确认里写固定行 `风险接受: <批准人> / <YYYY-MM-DD>`
- [x] 条件层按画像 / 触发填了发布影响、数据影响、非功能预算或写明不适用理由
- [x] 并行评估已先评估可并行切片；串行切片写了理由
