#!/usr/bin/env bash
#
# 条件层（画像 / 触发 / 敏感路径 / 旧项目同步）验收 fixture。
# 覆盖：
#   1. init 临时目录生成三种画像项目（自用工具 / 线上服务 / 对外库）走真实闸门：
#      默认最轻画像、字段启停、缺必填被打回、合规放行
#   2. 存量项目没有 docs/project-profile.md：只查核心层、提示补画像、不拦截
#   3. scaffold-update 同步旧项目：带入画像文件（content）；用户改过的画像不被覆盖
#
# 用法：bash scripts/fixtures/profile-test.sh
#       冒烟（Windows CI 用）：PROFILE_SMOKE=1 bash scripts/fixtures/profile-test.sh
# 退出码 0 = 全过。需要 git 与 bash 3.2+。

set -u
trap '' PIPE

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
INIT="$REPO_ROOT/init.sh"
UPDATE="$REPO_ROOT/scripts/scaffold-update.sh"
TPL="$REPO_ROOT/templates"
B="${BASH:-bash}"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/profile-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
ok()  { printf '  ok   %s\n' "$1"; pass=$((pass + 1)); }
no()  { printf '  FAIL %s\n' "$1"; fail=$((fail + 1)); }
skip() { printf '  skip %s\n' "$1"; }
has() { if printf '%s' "$2" | grep -qF -- "$1"; then ok "$3"; else no "$3"; printf '    --- 输出 ---\n'; printf '%s\n' "$2" | sed -n '1,40p' | sed 's/^/    | /'; printf '    --- 结束 ---\n'; fi; }
not() { if printf '%s' "$2" | grep -qF -- "$1"; then no "$3"; else ok "$3"; fi; }
subst() { sed "$2" "$1" > "$1.tmp" && mv "$1.tmp" "$1"; }
# macOS 自带的 BWK awk 在 UTF-8 locale 下比较中文会误判相等（见 check-gates.sh），按字节比。
drop_section() { LC_ALL=C awk -v t="## $2" '$0 == t { skip = 1; next } skip && /^## / { skip = 0 } !skip { print }' "$1" > "$1.tmp" && mv "$1.tmp" "$1"; }

# 金样项目：用真实 init.sh 生成一次（含 .git 与 init 提交），其余用例只做普通
# 拷贝（cp -r，禁用硬链接），每个用例的目录与 .git 互不共享、变异不串扰。
GOLD_PROJ="$TMP/gold-project"
new_proj() { # $1=目标目录
    local d="$1"
    if [ ! -d "$GOLD_PROJ/.git" ]; then
        rm -rf "$GOLD_PROJ" "$TMP/gen/gold-project"
        mkdir -p "$TMP/gen"
        ( cd "$TMP/gen" && "$B" "$INIT" gold-project >/dev/null 2>&1 ) || return 1
        cp -r "$TMP/gen/gold-project" "$GOLD_PROJ" || return 1
        rm -rf "$TMP/gen/gold-project"
        ( cd "$GOLD_PROJ" && git add -A >/dev/null 2>&1 &&
          git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm init >/dev/null 2>&1 ) || return 1
    fi
    cp -r "$GOLD_PROJ" "$d"
}

run_gate() { ( cd "$1" && "$B" scripts/check-gates.sh 2>&1 ); }

set_profile() { subst "$1/docs/project-profile.md" "s/^$2: .*/$2: $3/"; }

plan_t1_light() {
    cat <<'MD'
<!-- gate
tier: T1
type: feat
confidence: plausible
rev: 1
verification_budget: yes
conditional_process: yes
-->

# 实施计划

## 任务概要

- **目标**: 加一个自用小脚本
- **相关文件**:
  - src/a.sh
- **验证命令**: `bash -c true`

## 验证预算

- **预估全量时长**: 不适用
- **并行方式**: 不适用
- **时间上限**: 不适用
- **T3 选档理由**: 不适用

## 步骤

| # | 步骤 | 文件范围 | 风险 | 验证 |
|---|---|---|---|---|
| 1 | 改 a | src/a.sh | 低 | 跑命令 |

## 预估 diff 范围

- 新增文件: src/a.sh
- 修改文件: 无
- 删除文件: 无

## 确认

- [x] 已确认
MD
}

plan_t2() {
    cat <<'MD'
<!-- gate
tier: T2
type: feat
target_delivery: delivered
target_verification: end_to_end
confidence: plausible
rev: 1
verification_budget: yes
conditional_process: yes
-->

# 实施计划

## 任务概要

- **目标**: 加一个功能
- **相关文件**:
  - src/a.js
- **验证命令**: `bash scripts/check-gates.sh`
- **最弱假设**: 接口参数不变，猜错代价是补校验

## 验证预算

- **预估全量时长**: 8 分钟
- **并行方式**: 无（串行）
- **时间上限**: 15 分钟
- **T3 选档理由**: 不适用

## 发布影响

- **是否发版**: 不适用
- **影响谁**: 不适用
- **回滚路径与时长**: 不适用
- **发布不适用理由**: 自用工具，无发布

## 数据影响

- **迁移方式**: 无 schema 变更
- **备份与恢复演练**: 不涉及写数据
- **数据不适用理由**: 无存量数据

## 非功能预算

- **性能**: 不适用
- **无障碍**: 不适用
- **兼容**: 不适用
- **非功能不适用理由**: 自用脚本，无界面无性能要求

## 并行评估

- **可并行切片**: 无
- **串行切片**: 无
- **串行理由**: 无

## 步骤

| # | 步骤 | 文件范围 | 风险 | 验证 |
|---|---|---|---|---|
| 1 | 改 a | src/a.js | 低 | 跑闸门 |

## 验收-证据映射表

| 验收条目 | 证据方式 | 类型 |
|---|---|---|
| 功能可用 | bash scripts/check-gates.sh | 命令 |

## 测试 Seam

## 用户路径走查

- **执行者**: T2 审查者走
- **用户入口**: README
- **主要路径与预期**:
  1. 打开 → 看到
- **不适用理由或等价替代**: 无

## 豁免

- **项**:
- **理由**:
- **到期复查**:

## 修订记录

- 无

## 预估 diff 范围

- 新增文件: src/a.js
- 修改文件: 无
- 删除文件: 无

## 确认

- [x] 已确认
MD
}

journal_cond() {
    cat <<'MD'
<!-- gate
status: DONE
commit: abc1234
rejections: 0
walkthrough: done
delivery: delivered
verification: end_to_end
blocked_reason:
verification_record: yes
conditional_process: yes
-->

# 执行日志

## 目标

- 做功能

## 主要提交

- abc1234

## 改动文件清单

| 文件 | 改动 |
|---|---|
| `src/a.js` | 新增 |

## 验证结果

| 命令 | 结果 |
|---|---|
| `bash scripts/check-gates.sh` | 通过 |

## 用户路径走查

- **执行者**: T2 审查者
- **步骤与结果**:
  1. 打开入口 → 看到结果
- **证据**: 无截图，命令输出 0
- **卡点**: 无
- **不适用理由或等价替代**: 无
- **结论**: 通过
- **走查打回次数**: 0

## 验证记录

- **本轮全量次数**: 1
- **各次全量耗时**: 8 分钟
- **受影响集 / 单套耗时**: 2 分钟

## 抖动登记

| 套件 | 失败形态 | 单跑复现结果 | 处置 |
|---|---|---|---|
| 无 | — | — | — |

## 发布记录

- **是否发布**: 否
- **发布版本**: 不适用
- **发布时间**: 不适用
- **冒烟结果**: 不适用
- **观察窗口**: 不适用
- **发布不适用理由**: 自用工具不发版

## 依赖登记

| 依赖 | 来源 | 用途 |
|---|---|---|
| 无 | — | — |

## 安全审查

- **是否触发**: 否
- **审查依据**: 只改纯函数，无权限 / 输入面
- **安全审查结论**: 不适用
- **安全不适用理由**: 无登录权限路径

## CI 兜底

- **CI 配置**: .github/workflows/gates.yml
- **无 CI 兜底**: 无
- **CI 理由**: 有 CI

## 遇到的问题

- 无

## 下次注意什么

- 无

## 涉及的 ADR

- 无

## 下一步

- 无

## 雾区变化

- **解掉的雾区项**: 无
- **新增的雾区项**: 无

## 一致性走查

- **本次是否走查**: 未到触发条件

## 结束状态

- **计划收尾 rev**: 1
- **低于目标原因**: 无
- **worktree 清理**: 无并行切片
恢复条件:
MD
}

review_text() {
    cat <<'MD'
<!-- gate
scope_reconciled: yes
-->

# 审查裁决单

## 审查范围

- **固定点**: abc1234
- **审查者**: 独立子 agent
- **给了它什么**: prd.md、plan.md、diff、AGENTS.md
- **轮次**: 1

## 范围对账

- **diff --stat**:
  - src/a.js | 1 +
- **逐项计划内 / 计划外**:
  - src/a.js → 计划内

## 审查者原文

## 改动摘要

补了边界判断。

## 覆盖

- src/a.js 已审

## 行为变更

不适用（改动不触及对外形状）

## 逐条处理

| # | 审查者发现（原文摘要） | 处理 | 依据 |
|---|---|---|---|
| 1 | 缺边界判断 | 改，补了 else 分支 | 重跑闸门通过 |

## 审查者明确未判断的

- 无

## 结论

可以合。
MD
}

seed_task() { # $1=project $2=plan-kind(t1/t2)
    local p="$1" kind="$2" d="$1/tasks/2026-12-27-profile"
    mkdir -p "$d" "$p/src"
    if [ "$kind" = "t1" ]; then
        plan_t1_light > "$d/plan.md"
    else
        plan_t2 > "$d/plan.md"
        review_text > "$d/review.md"
    fi
    journal_cond > "$d/journal.md"
}

echo "== 1. 自用工具（画像全 no，默认最轻） =="
P="$TMP/self"; new_proj "$P" || { echo "建项目失败"; exit 2; }
for k in online_service existing_data auth public_release; do
    if grep -qx "$k: no" "$P/docs/project-profile.md"; then ok "init 默认 $k: no"; else no "init 默认 $k 应为 no"; fi
done
seed_task "$P" t1
out="$(run_gate "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "自用工具 T1 不合条件段也放行（最轻）" || { no "自用工具 T1 应放行（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,40p'; }
not "并行评估" "$out" "最轻画像 T1 不要求并行评估"

# 冒烟模式（Windows CI）：只跑上面这一段最轻画像路径，其余全量段跳过。
if [ -n "${PROFILE_SMOKE:-}" ]; then
    printf '\n[冒烟] PROFILE_SMOKE=1：只跑最轻画像 + T1 闸门冒烟，跳过其余段\n'
    printf '\n结果: PASS %d / FAIL %d\n' "$pass" "$fail"
    [ "$fail" -eq 0 ]
    exit $?
fi

P="$TMP/self-t2"; new_proj "$P" || { echo "建项目失败"; exit 2; }
seed_task "$P" t2
drop_section "$P/tasks/2026-12-27-profile/plan.md" "并行评估"
out="$(run_gate "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "自用工具 T2 缺并行评估被打回" || { no "自用工具 T2 缺并行评估应被打回（实际 ${rc}）"; }
has "并行评估" "$out" "报出缺并行评估"

P="$TMP/self-ok"; new_proj "$P" || { echo "建项目失败"; exit 2; }
seed_task "$P" t2
out="$(run_gate "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "自用工具 T2 合规放行" || { no "自用工具 T2 合规应放行（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,40p'; }

echo "== 2. 线上服务（online_service / existing_data / auth = yes） =="
P="$TMP/online"; new_proj "$P" || { echo "建项目失败"; exit 2; }
set_profile "$P" online_service yes
set_profile "$P" existing_data yes
set_profile "$P" auth yes
seed_task "$P" t2
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*迁移方式\*\*: 无 schema 变更$/- **迁移方式**: 不适用/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*备份与恢复演练\*\*: 不涉及写数据$/- **备份与恢复演练**: 不适用/'
out="$(run_gate "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "线上服务缺条件字段被打回" || { no "线上服务缺条件字段应被打回（实际 ${rc}）"; }
has "不能写不适用" "$out" "报出 online_service=yes 不能写不适用"
has "迁移方式" "$out" "报出 existing_data=yes 数据影响必填"
has "性能" "$out" "报出非功能预算缺实测数字"

subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*是否发版\*\*: 不适用$/- **是否发版**: 否/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*影响谁\*\*: 不适用$/- **影响谁**: 不适用/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*回滚路径与时长\*\*: 不适用$/- **回滚路径与时长**: 不适用/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*发布不适用理由\*\*: .*$/- **发布不适用理由**: 本次只改内部只读查询，不发版/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*迁移方式\*\*: 不适用$/- **迁移方式**: 无 schema 变更，只加只读查询/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*备份与恢复演练\*\*: 不适用$/- **备份与恢复演练**: 不涉及写入，已核对只读路径/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*性能\*\*: 不适用$/- **性能**: p95 80ms（100 并发压测实测）/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*无障碍\*\*: 不适用$/- **无障碍**: 不适用（纯 API 无界面）/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*兼容\*\*: 不适用$/- **兼容**: Node 20 实测通过/'
out="$(run_gate "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "线上服务画像填齐合规放行" || { no "线上服务填齐应放行（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,60p'; }

echo "== 3. 对外库（public_release = yes） =="
P="$TMP/library"; new_proj "$P" || { echo "建项目失败"; exit 2; }
set_profile "$P" public_release yes
seed_task "$P" t2
out="$(run_gate "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "对外库缺发布影响 / 非功能预算被打回" || { no "对外库缺必填应被打回（实际 ${rc}）"; }
has "发布影响" "$out" "报出对外库缺发布影响"
has "非功能预算" "$out" "报出对外库缺非功能预算"

subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*是否发版\*\*: 不适用$/- **是否发版**: 是/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*影响谁\*\*: 不适用$/- **影响谁**: 下游 npm 包调用方/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*回滚路径与时长\*\*: 不适用$/- **回滚路径与时长**: 发 1.0.1 覆盖并 npm deprecate 旧版，5 分钟内/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*性能\*\*: 不适用$/- **性能**: 打包体积 12.3 kB（实测）/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*无障碍\*\*: 不适用$/- **无障碍**: 不适用（纯库无界面）/'
subst "$P/tasks/2026-12-27-profile/plan.md" 's/^- \*\*兼容\*\*: 不适用$/- **兼容**: Node 18 \/ 20 \/ 22 实测矩阵通过/'
subst "$P/tasks/2026-12-27-profile/journal.md" 's/^- \*\*是否发布\*\*: 否$/- **是否发布**: 是/'
subst "$P/tasks/2026-12-27-profile/journal.md" 's/^- \*\*发布版本\*\*: 不适用$/- **发布版本**: 1.0.1/'
subst "$P/tasks/2026-12-27-profile/journal.md" 's/^- \*\*发布时间\*\*: 不适用$/- **发布时间**: 2026-12-27T11:00+08:00/'
subst "$P/tasks/2026-12-27-profile/journal.md" 's/^- \*\*冒烟结果\*\*: 不适用$/- **冒烟结果**: npm pack + node 冒烟脚本通过/'
subst "$P/tasks/2026-12-27-profile/journal.md" 's/^- \*\*观察窗口\*\*: 不适用$/- **观察窗口**: 24 小时无回归 issue/'
out="$(run_gate "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "对外库画像填齐合规放行" || { no "对外库填齐应放行（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,60p'; }

echo "== 4. 存量项目无画像只查核心层、不拦截 =="
P="$TMP/old-noprofile"; new_proj "$P" || { echo "建项目失败"; exit 2; }
rm -f "$P/docs/project-profile.md"
for f in "$P"/AGENTS.md "$P"/README.md "$P"/docs/*.md "$P"/docs/agents/*.md "$P"/docs/adr/README.md "$P"/skills/*/SKILL.md "$P"/tasks/README.md; do
    [ -f "$f" ] || continue
    if grep -q 'docs/project-profile.md' "$f" 2>/dev/null; then
        grep -v 'docs/project-profile.md' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
    fi
done
seed_task "$P" t1
out="$(run_gate "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "老项目无画像时闸门不红" || { no "老项目无画像应通过（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,40p'; }
has "未找到 docs/project-profile.md" "$out" "提示补画像（不拦截）"

echo "== 5. scaffold-update 同步旧项目：带入画像且不覆盖用户画像 =="
# scaffold-update.sh 是维护者工具，用了关联数组，要求 bash 4+；macOS 自带 bash 3.2。
# 有 bash 4+ 就照常验；没有就明确跳过本节（更新器验收由 update-test.sh 在
# Windows / Linux CI 覆盖），不能把「环境没有 bash 4」记成产品失败。
find_bash4() {
    local cand path ver
    for cand in "${BASH:-}" bash bash4 /opt/homebrew/bin/bash /usr/local/bin/bash; do
        [ -n "$cand" ] || continue
        case "$cand" in
            /*) [ -x "$cand" ] && path="$cand" || continue ;;
            *) path="$(command -v "$cand" 2>/dev/null || true)"; [ -n "$path" ] || continue ;;
        esac
        ver="$("$path" -c 'printf "%s" "${BASH_VERSINFO[0]:-0}"' 2>/dev/null || true)"
        case "$ver" in ''|*[!0-9]*) continue ;; esac
        if [ "$ver" -ge 4 ]; then printf '%s\n' "$path"; return 0; fi
    done
    return 1
}
B4="$(find_bash4 || true)"
if [ -z "$B4" ]; then
    skip "scaffold-update 需要 bash 4+（当前 ${BASH_VERSION:-未知}，macOS 自带 bash 3.2）—— 更新器验收见 scripts/fixtures/update-test.sh（Windows / Linux CI）"
else
SCAF="$TMP/scaf"
mkdir -p "$SCAF/scripts"
cp -r "$TPL" "$SCAF/templates"
cp "$INIT" "$SCAF/init.sh"
cp "$UPDATE" "$SCAF/scripts/scaffold-update.sh"
# 造旧版模板：去掉条件层新增文件与 .scaffold-kinds 里的登记
rm -rf "$SCAF/templates/.github" "$SCAF/templates/skills/security-review"
rm -f "$SCAF/templates/docs/project-profile.md" "$SCAF/templates/docs/release.md" \
      "$SCAF/templates/tasks/_template/postmortem.md"
for p in 'content docs/project-profile.md' 'content docs/release.md' 'content .github/workflows/gates.yml' \
         'mechanism skills/security-review/SKILL.md' 'mechanism tasks/_template/postmortem.md'; do
    grep -vxF -- "$p" "$SCAF/templates/.scaffold-kinds" > "$SCAF/templates/.scaffold-kinds.tmp" && \
        mv "$SCAF/templates/.scaffold-kinds.tmp" "$SCAF/templates/.scaffold-kinds"
done
git -C "$SCAF" init -q . && git -C "$SCAF" add -A >/dev/null 2>&1
git -C "$SCAF" -c user.email=t@t -c user.name=t commit -qm old >/dev/null 2>&1
mkdir -p "$TMP/gen-old"
( cd "$TMP/gen-old" && "$B" "$SCAF/init.sh" oldproj >/dev/null 2>&1 ) || { echo "旧版 init 失败"; exit 2; }
OLD="$TMP/oldproj"
cp -r "$TMP/gen-old/oldproj" "$OLD"
( cd "$OLD" && git add -A >/dev/null 2>&1 &&
  git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm init >/dev/null 2>&1 )
if [ ! -f "$OLD/docs/project-profile.md" ]; then ok "旧项目生成时没有画像文件"; else no "旧项目不应有画像文件"; fi
# 升级脚手架模板到当前版本（先备份当前 templates 再覆盖进 ${SCAF}）
rm -rf "$SCAF/templates"
cp -r "$TPL" "$SCAF/templates"
git -C "$SCAF" add -A >/dev/null 2>&1
git -C "$SCAF" -c user.email=t@t -c user.name=t commit -qm new >/dev/null 2>&1
out="$("$B4" "$SCAF/scripts/scaffold-update.sh" "$OLD" --write 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "scaffold-update 同步旧项目成功" || { no "scaffold-update 应成功（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,60p'; }
has "新增   docs/project-profile.md" "$out" "同步带入画像文件"
if [ -f "$OLD/docs/project-profile.md" ] && grep -qx 'online_service: no' "$OLD/docs/project-profile.md"; then
    ok "带入的画像默认最轻（四项 no）"
else
    no "带入的画像默认应为全 no"
fi
if [ -f "$OLD/docs/release.md" ] && [ -f "$OLD/.github/workflows/gates.yml" ] && [ -f "$OLD/skills/security-review/SKILL.md" ]; then
    ok "同步带入发布手册 / CI 示例 / 安全审查 skill"
else
    no "同步缺少新增模板文件"
fi
( cd "$OLD" && git add -A >/dev/null 2>&1 &&
  git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm sync >/dev/null 2>&1 )
# 用户填了画像并提交以后再次同步（模板未变）不得覆盖
subst "$OLD/docs/project-profile.md" 's/^online_service: no$/online_service: yes/'
( cd "$OLD" && git add -A >/dev/null 2>&1 &&
  git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm profile >/dev/null 2>&1 )
out="$("$B4" "$SCAF/scripts/scaffold-update.sh" "$OLD" --write 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "二次同步成功" || { no "二次同步应成功（实际 ${rc}）"; }
if grep -qx 'online_service: yes' "$OLD/docs/project-profile.md"; then ok "用户填过的画像未被覆盖"; else no "用户画像被同步覆盖了"; fi
# 同步后新闸门能在项目里跑（此时画像存在、全部新文档/CI 已就位）
out="$(run_gate "$OLD")"; rc=$?
[ "$rc" -eq 0 ] && ok "同步后的老项目闸门全绿" || { no "同步后老项目闸门应全绿（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,60p'; }
fi

printf '\n结果: PASS %d / FAIL %d\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
