#!/usr/bin/env bash
#
# 闸门检查器的验收 fixture。覆盖的是「改过就会退化的那几条判据」，不是行覆盖率：
#   G1  规模底线：仓库里有 T2 任务时，纯代码提交不能靠它短路
#   G2  plan.md 不写「目标」要报
#   G3  纯重命名（归档）不算改动存活；但拍平归档必须报
#
# 用法：bash scripts/fixtures/gate-test.sh          # 默认全量（本地 / 定时不变）
#       GATE_SECTIONS=G-pristine,G-crlf bash scripts/fixtures/gate-test.sh
#       # 只跑列出的段（按段标题 `== ID: ... ==` 的 ID 精确匹配；未知 ID 报错退出 2）。
# 退出码 0 = 全过。需要 git 与 bash 4+。

set -u
trap '' PIPE

REPO_ROOT="${GATE_TEST_REPO_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}"
REPO="$REPO_ROOT"
TPL="$REPO_ROOT/templates"
INIT="$REPO_ROOT/init.sh"
B="${BASH:-bash}"

# 段选择：GATE_SECTIONS=id1,id2 只执行列出的段；空（默认）= 全量。
# 实现：按段标题切出临时脚本再跑（helper 函数定义与固定收尾始终保留；段内 helper
# 即使所在段未选中也会保留，供选中的段调用）。不删任何段的代码与断言。
if [ -n "${GATE_SECTIONS:-}" ]; then
    [ -f "$0" ] || { echo "错误: 段选择需要直接运行 gate-test.sh（$0 不是文件）" >&2; exit 2; }
    _gate_filtered="$(mktemp "${TMPDIR:-/tmp}/gate-test-filtered.XXXXXX")" || exit 2
    trap 'rm -f "$_gate_filtered"' EXIT
    GATE_SECTIONS_REQUEST="$GATE_SECTIONS" awk '
        BEGIN {
            nreq = 0
            n = split(ENVIRON["GATE_SECTIONS_REQUEST"], raw, ",")
            for (i = 1; i <= n; i++) {
                id = raw[i]
                gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", id)
                if (id == "") continue
                if (!(id in wanted)) { wanted[id] = 1; req[++nreq] = id }
            }
            if (nreq == 0) {
                print "错误: GATE_SECTIONS 为空，没有可运行的段" > "/dev/stderr"
                bad = 1
                exit 2
            }
            n = 0
        }
        { lines[++n] = $0 }
        END {
            if (bad) exit 2
            nsec = 0
            footer = 0
            for (i = 1; i <= n; i++) {
                line = lines[i]
                if (line ~ /^#@gate-test-footer[ \t]*$/) { footer = i; continue }
                if (line ~ /^echo "== .*=="$/) {
                    s = line
                    sub(/^echo "== /, "", s)
                    sub(/[ \t]*=="$/, "", s)
                    id = s
                    p = index(s, ":")
                    if (p > 0) id = substr(s, 1, p - 1)
                    gsub(/^[ \t]+|[ \t]+$/, "", id)
                    nsec++
                    sec_start[nsec] = i
                    sec_id[nsec] = id
                    sec_sel[nsec] = (id in wanted)
                    if (id in wanted) matched[id] = 1
                }
            }
            for (r = 1; r <= nreq; r++) {
                id = req[r]
                if (!(id in matched)) {
                    print "错误: GATE_SECTIONS 含未知段：" id > "/dev/stderr"
                    exit 2
                }
            }
            if (nsec == 0) { print "错误: gate-test 中没有找到段标题" > "/dev/stderr"; exit 2 }
            if (footer == 0) { print "错误: gate-test 缺少收尾标记" > "/dev/stderr"; exit 2 }
            header_end = sec_start[1] - 1
            # 第一段的 sec 计时行紧贴在第一个段头前，不能当 preamble 无条件打印；
            # 退回到该 sec 行之前，让主循环按下一段是否选中决定。
            j = header_end
            while (j >= 1 && lines[j] ~ /^[ \t]*$/) j--
            if (j >= 1 && lines[j] ~ /^sec "/) header_end = j - 1
            for (i = 1; i <= header_end; i++) print lines[i]
            sel_count = 0
            sel_names = ""
            for (k = 1; k <= nsec; k++) {
                is_head[sec_start[k]] = k
                if (sec_sel[k]) {
                    sel_count++
                    sel_names = sel_names (sel_names == "" ? "" : ",") sec_id[k]
                }
            }
            cur_sel = 0
            in_helper = 0
            for (i = header_end + 1; i <= footer - 1; i++) {
                line = lines[i]
                if (in_helper) {
                    print line
                    if (line ~ /^}[ \t]*$/) in_helper = 0
                    continue
                }
                if (i in is_head) cur_sel = sec_sel[is_head[i]]
                if (line ~ /^sec "/) {
                    j = i + 1
                    while (j <= n && lines[j] ~ /^[ \t]*$/) j++
                    if ((j in is_head) && sec_sel[is_head[j]]) print line
                    continue
                }
                if (line ~ /^[A-Za-z_][A-Za-z0-9_]*\(\)[ \t]*\{/) {
                    print line
                    if (line !~ /}[ \t]*$/) in_helper = 1
                    continue
                }
                if (cur_sel) print line
            }
            for (i = footer; i <= n; i++) print lines[i]
            printf "[gate-test] GATE_SECTIONS 选中 %d/%d 段：%s\n", sel_count, nsec, sel_names > "/dev/stderr"
        }
    ' "$0" > "$_gate_filtered"
    _gate_rc=$?
    if [ "$_gate_rc" -eq 0 ]; then
        GATE_SECTIONS= GATE_TEST_REPO_ROOT="$REPO_ROOT" "$B" "$_gate_filtered"
        _gate_rc=$?
    fi
    rm -f "$_gate_filtered"
    trap - EXIT
    exit "$_gate_rc"
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/gate-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
# 分段计时：闸门 fixture 一轮十几分钟，某一段变慢时没有这个就只能靠猜。
# 设置 FIXTURE_TIME=1 才打印，平时保持输出干净。
_t0=$SECONDS
sec() { if [ -n "${FIXTURE_TIME:-}" ]; then printf '[%4ds] %s\n' "$((SECONDS - _t0))" "$1"; fi; }
ok()  { printf '  ok   %s\n' "$1"; pass=$((pass + 1)); }
no()  { printf '  FAIL %s\n' "$1"; fail=$((fail + 1)); }

# 断言失败时把被断言的输出打出来（截前 40 行）。CI 上看不到本地环境，
# 只报「FAIL xxx」等于让人猜——这条曾让两个平台差异多查了一整轮。
dump_out() {
    [ -n "$1" ] || { printf '    --- 输出为空 ---\n'; return; }
    printf '    --- 输出 ---\n'
    printf '%s\n' "$1" | sed -n '1,40p' | sed 's/^/    | /'
    printf '    --- 结束 ---\n'
}
# 原地替换。不能用 `sed -i`：BSD（macOS 自带）的 -i 必须带备份后缀，
# 写成 `sed -i '...' file` 在 macOS 上直接报 invalid command code。
subst() { # $1=文件 $2=sed 脚本
    sed "$2" "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

drop_section() { # $1=文件 $2=节标题（不带 ## ）
    LC_ALL=C awk -v t="## $2" '
        $0 == t { skip = 1; next }
        skip && /^## / { skip = 0 }
        !skip { print }
    ' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

has() { if printf '%s' "$2" | grep -qF -- "$1"; then ok "$3"; else no "$3"; dump_out "$2"; fi; }
not() { if printf '%s' "$2" | grep -qF -- "$1"; then no "$3"; dump_out "$2"; else ok "$3"; fi; }

# 一个生成出来的项目 + git 仓库。金样用真实 init.sh 生成一次（含 .git 与 init
# 提交），其余用例只 cp -r 金样（禁用硬链接），每个用例目录与 .git 独立、变异不串扰。
# 钩子安装但提交时用 -c core.hooksPath=/dev/null 绕过：fixture 要造「闸门会判红」的
# 历史状态，不能让钩子拦在造数据的路上。
new_project() {
    local d="$1" gold="$TMP/gold-project"
    if [ ! -d "$gold/.git" ]; then
        rm -rf "$gold" "$TMP/gen/gold-project"
        mkdir -p "$TMP/gen"
        ( cd "$TMP/gen" && "$B" "$INIT" gold-project >/dev/null 2>&1 ) || return 1
        cp -r "$TMP/gen/gold-project" "$gold" || return 1
        rm -rf "$TMP/gen/gold-project"
        ( cd "$gold" && git add -A \
          && git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm init ) >/dev/null 2>&1 || return 1
    fi
    cp -r "$gold" "$d"
}

wip_commit() {
    ( cd "$1" && git add -A \
      && git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm wip ) >/dev/null 2>&1
}

# 跑 --staged。cwd 无关：脚本自己找仓库根。
run_staged() {
    ( cd "$1" && "$B" scripts/check-gates.sh --staged 2>&1 )
}

# 为敏感路径的合法提交造一个已审 T2 任务（相关文件覆盖给定路径）。
# 只给「测试其它机制却恰好要 stage 闸门/画像文件」的既有夹具用。
seed_sensitive_task() {
    local p="$1" d="$1/tasks/2026-12-27-gate-sens" path f
    shift
    mkdir -p "$d"
    plan_text T2 > "$d/plan.md"
    for path in "$@"; do
        awk -v add="  - $path" '{ print } /^  - src\/a\.sh$/ { print add }' "$d/plan.md" > "$d/plan.tmp" && mv "$d/plan.tmp" "$d/plan.md"
    done
    review_text > "$d/review.md"
    [ -n "${f:-}" ] || true
}

# 一份能过闸门的 plan.md，$2 可选地留空「目标」
plan_text() {
    local tier="$1" empty_goal="${2:-0}"
    printf '<!-- gate\ntier: %s\ntype: feat\n-->\n\n' "$tier"
    printf '# 实施计划\n\n## 任务概要\n\n'
    if [ "$empty_goal" = "1" ]; then
        printf -- '- **目标**:\n'
    else
        printf -- '- **目标**: 让 X 在 Y 时不再报错\n'
    fi
    printf -- '- **相关文件**:\n  - src/a.sh\n'
    printf -- '- **验证命令**: `bash scripts/check-gates.sh`\n\n'
    if [ "$tier" = "T2" ] || [ "$tier" = "T3" ]; then
        printf '## 验证预算\n\n- **预估全量时长**: 8 分钟\n- **并行方式**: 4 路分片\n- **时间上限**: 15 分钟\n- **T3 选档理由**: %s\n\n' \
            "$([ "$tier" = "T3" ] && printf '跨模块改动需要全量回归' || printf '不适用')"
    fi
    printf '## 步骤\n\n| # | 步骤 | 文件范围 | 风险 | 验证 |\n|---|---|---|---|---|\n'
    printf '| 1 | 改 a | src/a.sh | 低 | 跑闸门 |\n\n'
    printf '## 预估 diff 范围\n\n- 新增文件: 无\n- 修改文件: src/a.sh\n- 删除文件: 无\n\n'
    printf '## 确认\n\n- [x] 已确认\n'
}

# 一份能过闸门的 bug 类 plan.md。$1 = 排序假设写几条（默认 3）
bugplan_text() {
    local n="${1:-3}" i
    printf '<!-- gate\ntier: T2\ntype: bug-repro\n-->\n\n'
    printf '# 实施计划\n\n## 任务概要\n\n'
    printf -- '- **目标**: 让 X 在 Y 时不再报错\n'
    printf -- '- **相关文件**:\n  - src/a.sh\n'
    printf -- '- **验证命令**: `bash scripts/check-gates.sh`\n\n'
    printf '## 验证预算\n\n- **预估全量时长**: 8 分钟\n- **并行方式**: 4 路分片\n- **时间上限**: 15 分钟\n- **T3 选档理由**: 不适用\n\n'
    printf '## 步骤\n\n| # | 步骤 | 文件范围 | 风险 | 验证 |\n|---|---|---|---|---|\n'
    printf '| 1 | 改 a | src/a.sh | 低 | 跑闸门 |\n\n'
    printf '## 测试 Seam\n\n'
    printf -- '- **要测的 seam**: 解析入口\n'
    printf -- '- **公开接口是什么**: `parse()`\n'
    printf -- '- **错误与边界**: 空输入\n'
    printf -- '- **为什么选这个 seam**: 唯一能变红的地方\n\n'
    printf '## 修 bug 时必填\n\n'
    printf -- '- **能变红的命令**: `bash t.sh`\n'
    printf -- '- **已实跑的输出**: FAIL: expect 1 got 0\n'
    printf -- '- **是否已最小化**: 是\n'
    printf -- '- **3–5 个排序假设**: <!-- 每个带预测 -->\n'
    i=1
    while [ "$i" -le "$n" ]; do printf '  %d. 假设 %d\n' "$i" "$i"; i=$((i + 1)); done
    printf '\n## 预估 diff 范围\n\n- 新增文件: 无\n- 修改文件: src/a.sh\n- 删除文件: 无\n\n'
    printf '## 确认\n\n- [x] 已确认\n'
}

# 一份能过闸门的 prd.md。$1 = 头块里的档位（不传 = 头块里不声明档位）
prd_text() {
    printf '<!-- gate\n'
    [ -n "${1:-}" ] && printf 'tier: %s\n' "$1"
    printf -- '-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n'
}

# 一份能过闸门的 review.md。$1 可选地挖空某处：
#   empty_原文  empty_结论  empty_审查者  no_覆盖
#   no_scope（有头块键、删掉范围对账节）  empty_scope（只留占位符）
#   no_key_value（scope_reconciled 留空）  legacy（旧格式：无头块键、无范围对账节）
review_text() {
    local hole="${1:-}"
    if [ "$hole" != "legacy" ]; then
        printf '<!-- gate\n'
        [ "$hole" = "no_key_value" ] && printf 'scope_reconciled:\n' || printf 'scope_reconciled: yes\n'
        printf -- '-->\n\n'
    fi
    printf '# 审查裁决单\n\n## 审查范围\n\n'
    [ "$hole" = "empty_审查者" ] && printf -- '- **审查者**:\n' || printf -- '- **审查者**: 独立子 agent\n'
    printf -- '- **固定点**: `abc1234`\n'
    printf -- '- **给了它什么**: prd.md、plan.md、diff、AGENTS.md\n'
    printf -- '- **轮次**: 1\n\n'
    if [ "$hole" != "legacy" ] && [ "$hole" != "no_scope" ]; then
        printf '## 范围对账\n\n'
        if [ "$hole" = "empty_scope" ]; then
            printf -- '- **diff --stat**:\n- **逐项计划内 / 计划外**:\n  - <文件 / 项 → 计划内 / 计划外 + 理由>\n\n'
        else
            printf -- '- **diff --stat**:\n  - docs/commands.md | 2 +-\n  - src/a.sh | 10 +++++\n- **逐项计划内 / 计划外**:\n  - docs/commands.md → 计划内\n  - src/a.sh → 计划内\n\n'
        fi
    fi
    printf '## 审查者原文\n\n'
    if [ "$hole" != "empty_原文" ]; then
        printf '## 改动摘要\n\n补了边界判断。\n\n'
        [ "$hole" = "no_覆盖" ] || printf '## 覆盖\n\n- docs/commands.md 已审\n- src/a.sh 已审\n\n'
        printf '## 行为变更\n\n不适用（改动不触及对外形状）\n\n'
        printf '## Standards\n\n- [src/a.sh:3] 缺 else 分支\n\n## Spec\n\n无发现\n\n'
    fi
    printf '\n## 逐条处理\n\n| # | 审查者发现（原文摘要） | 处理 | 依据 |\n|---|---|---|---|\n| 1 | 缺边界判断 | 改，补了 else 分支 | 重跑闸门通过 |\n\n'
    printf '## 审查者明确未判断的\n\n- 无\n\n'
    printf '## 结论\n\n'
    [ "$hole" = "empty_结论" ] || printf '可以合。\n'
}

# 一份 journal 夹具。$1 = walkthrough 值（空串 = 头块留空），$2 = status，
# $3 = 格式：new（默认，带 walkthrough 键与第 12 节）/ nosection（带键不写第 12 节）
# / legacy（旧格式：无 walkthrough 键、11 节）。只造形式，不判质量。
journal_text() {
    local wt="$1" st="$2" mode="${3:-new}"
    printf '<!-- gate\nstatus:%s\ncommit: abc1234\nrejections: 0\n' "${st:+ $st}"
    [ "$mode" = "legacy" ] || printf 'walkthrough:%s\n' "${wt:+ $wt}"
    printf -- '-->\n\n# 执行日志\n\n## 目标\n\n- 让 X 可用\n\n## 主要提交\n\n- `abc1234`\n\n'
    printf '## 改动文件清单\n\n| 文件 | 改动 |\n|---|---|\n| `src/a.sh` | 新增 |\n\n'
    printf '## 验证结果\n\n| 命令 | 结果 |\n|---|---|\n| `bash scripts/check-gates.sh` | 通过 |\n\n'
    if [ "$mode" = "new" ]; then
        printf '## 用户路径走查\n\n'
        printf -- '- **执行者**: T1 实现者自走\n'
        printf -- '- **步骤与结果**:\n  1. 打开入口 → 看到结果\n'
        printf -- '- **证据**: `tasks/2026-02-01-walk/evidence/walkthrough/run.txt` 命令输出\n'
        printf -- '- **卡点**: 无\n'
        printf -- '- **不适用理由或等价替代**: 无\n'
        printf -- '- **结论**: 通过\n'
        printf -- '- **走查打回次数**: 0\n\n'
    fi
    printf '## 遇到的问题\n\n- 无\n\n## 下次注意什么\n\n- 无\n\n'
    printf '## 涉及的 ADR\n\n- 无\n\n## 下一步\n\n- 无\n\n'
    printf '## 雾区变化\n\n- **解掉的雾区项**: 无\n- **新增的雾区项**: 无\n\n'
    printf '## 一致性走查\n\n- **本次是否走查**: 未到触发条件\n\n'
    printf '## 结束状态\n\n- DONE\n'
}

sec "G1: 规模底线不被在飞任务短路"
echo "== G1: 规模底线不被在飞任务短路 =="
P="$TMP/g1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-big"
plan_text T2 > "$P/tasks/2026-01-01-big/plan.md"
prd_text T2 > "$P/tasks/2026-01-01-big/prd.md"
wip_commit "$P"
# 纯代码提交：5 个文件，不碰任何任务目录
mkdir -p "$P/src"; for i in 1 2 3 4 5; do printf 'echo %s\n' "$i" > "$P/src/f$i.sh"; done
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "没有声明 T2/T3" "$out" "5 个代码文件却只有 T2 任务在飞 → 仍然拦下"

echo "== G1b: 跨提交累计（代码提交不碰任务目录）=="
P="$TMP/g1b"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-07-split" "$P/src"
plan_text T1 > "$P/tasks/2026-01-07-split/plan.md"
wip_commit "$P"                                   # 计划先提交
printf 'echo 1\n' > "$P/src/a.sh"; printf 'echo 2\n' > "$P/src/b.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1               # 暂存但不提交：模拟「这次要提交的」
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
not "没有声明 T2/T3" "$out" "累计 2 个文件时不拦"
wip_commit "$P"                                         # 第一个提交：2 个文件
printf 'echo 3\n' > "$P/src/c.sh"; printf 'echo 4\n' > "$P/src/d.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1               # 第二个提交在索引里，这次不碰 tasks/
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "累计" "$out" "两次提交各 2 个文件，累计 4 个 → 拦下"

sec "G1c: 躺着一个没归档的 T2 任务时，T1 的规模底线仍然有效"
echo "== G1c: 躺着一个没归档的 T2 任务时，T1 的规模底线仍然有效 =="
P="$TMP/g1c"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-08-big" "$P/tasks/2026-01-08-small" "$P/src"
plan_text T2 > "$P/tasks/2026-01-08-big/plan.md"
plan_text T1 > "$P/tasks/2026-01-08-small/plan.md"
wip_commit "$P"
for i in 1 2 3 4 5; do printf 'echo %s\n' "$i" > "$P/src/f$i.sh"; done
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "累计" "$out" "T2 任务在飞不会让 T1 的底线失效"

sec "G-arch-1: 模块表一格写两个路径"
echo "== G-arch-1: 模块表一格写两个路径 =="
P="$TMP/ga1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src/a" "$P/src/b"
printf 'echo a\n' > "$P/src/a/x.sh"; printf 'echo b\n' > "$P/src/b/y.sh"
cat > "$P/docs/architecture.md" <<'MD'
# 架构

## 模块划分

| 模块 | 路径 | 职责 |
|---|---|---|
| a | `src/a/x.sh` + `src/b/y.sh` | 两个文件 |
| b | `src/b/` | 目录 |
MD
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
not "但它不存在" "$out" "一格两个路径都真实存在时不报错"

sec "G-arch-2: 一格里的第二个路径不存在仍要报"
echo "== G-arch-2: 一格里的第二个路径不存在仍要报 =="
subst "$P/docs/architecture.md" 's|`src/a/x.sh` + `src/b/y.sh`|`src/a/x.sh` + `src/b/nope.sh`|'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "但它不存在" "$out" "第二段不存在时照样拦下（修复不能变成静默忽略）"

sec "G-arch-3: 相对段按上一段目录解析"
echo "== G-arch-3: 相对段按上一段目录解析 =="
mkdir -p "$P/src/c/d"; printf 'x\n' > "$P/src/c/d/one.sh"; printf 'x\n' > "$P/src/c/d/two.sh"
# 先把 G-arch-2 的坏行改回来，再加一行「绝对路径 + 相对名」
subst "$P/docs/architecture.md" 's|`src/a/x.sh` + `src/b/nope.sh`|`src/a/x.sh` + `src/b/y.sh`|'
printf '| c | `src/c/d/one.sh` + `two.sh` | 相对段 |\n' >> "$P/docs/architecture.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
not "但它不存在" "$out" "相对段 two.sh 解析到 src/c/d/two.sh"

sec "G-arch-4: POSIX 特殊文件名下的模块归属"
echo "== G-arch-4: POSIX 特殊文件名下的模块归属 =="
# `git ls-files` 不带 `-z` 会把含制表符的路径 C-quote 成 `"src/main/a\tb.txt"`，
# 前缀匹配失配后 src/main 从「有内容」里消失，模块表漏掉它也不报——规则 2 假绿。
# 不能只按平台跳过：Git Bash（Windows）会接受制表符但把它落成 U+2009，git 也就
# 不做 C-quote，用例变成假绿。先造名字，再看 `git ls-files` 是否真的把它引号化了；
# 没有引号化就说明这条路径在这个平台上测不到那个 bug，明确 skip。
P="$TMP/ga4"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src/a" "$P/src/main"
printf 'x\n' > "$P/src/a/x.sh"
tab="$P/src/main/a$(printf '\t')b.txt"
quoted=0
if printf 'x\n' > "$tab" 2>/dev/null; then
    ( cd "$P" && git add -A ) >/dev/null 2>&1
    case "$(git -C "$P" -c core.quotepath=false ls-files -- src/main 2>/dev/null)" in
        \"*) quoted=1 ;;
    esac
fi
if [ "$quoted" -eq 0 ]; then
    echo "  skip: 当前文件系统 / git 不产生 C-quote 路径（Windows 文件名不允许制表符），Linux/macOS CI 覆盖"
else
    cat > "$P/docs/architecture.md" <<'MD'
# 架构

## 模块划分

| 模块 | 路径 | 职责 |
|---|---|---|
| a | `src/a/x.sh` | 一个文件 |
MD
    ( cd "$P" && git add -A ) >/dev/null 2>&1
    out="$(run_staged "$P")"
    has "模块表里没有它" "$out" "含制表符的文件名仍算进所在目录（-z）"
fi

sec "G-doc-1: 机制文件不许再要求「等人确认 seam」"
echo "== G-doc-1: 机制文件不许再要求「等人确认 seam」 =="
for f in docs/agents/执行者.md skills/tdd/SKILL.md AGENTS.md README.md tasks/README.md; do
    if grep -qE "seam 并等确认|并让用户确认|seam 并等待确认|需要 seam 确认|seam 已确认" "$REPO_ROOT/templates/$f"; then
        no "$f 仍要求等人确认 seam"
    else
        ok "$f 与任务分级一致"
    fi
done

sec "G1d: 索引干净时规模底线不误报"
echo "== G1d: 索引干净时规模底线不误报 =="
P="$TMP/g1d"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-09-old" "$P/src"
plan_text T1 > "$P/tasks/2026-01-09-old/plan.md"
for i in 1 2 3 4 5 6; do printf 'echo %s\n' "$i" > "$P/src/f$i.sh"; done
wip_commit "$P"                                   # 6 个文件进历史，任务声明是 T1
out="$(run_staged "$P")"                          # 索引干净
not "没有声明 T2/T3" "$out" "没有暂存改动时不报规模底线"
# 反向：真暂存一个代码文件，累计照旧生效，并且点名是哪个任务
printf 'echo 7\n' > "$P/src/f7.sh"; ( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "没有声明 T2/T3" "$out" "有暂存内容时累计照旧生效"
has "2026-01-09-old" "$out" "报错点出是哪个任务超了规模底线"

echo "== G1e: 模板目录不被当成任务（只改 src 时不许 100% 拦）=="
P="$TMP/g1e"; new_project "$P" || { echo "建项目失败"; exit 2; }
# 让「模板 plan.md 进入历史」那笔提交拉长：一段历史之后才出现代码
printf 'echo 1\n' > "$P/src/f1.sh"; wip_commit "$P" code1
printf 'echo 2\n' > "$P/src/f2.sh"; wip_commit "$P" code2
printf 'echo 3\n' > "$P/src/f3.sh"; wip_commit "$P" code3
printf 'echo 4\n' > "$P/src/f4.sh"; wip_commit "$P" code4
printf 'echo 5\n' > "$P/src/f5.sh"; wip_commit "$P" code5
# 现在只改 1 个 src 文件并暂存：没有任何任务目录被碰
printf 'echo 1 # 注释\n' > "$P/src/f1.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
not "tasks/_template" "$out" "模板目录不被当成任务累计"
# 反向：5 个文件全在索引里、仓库里只有 T2 任务在飞 → 仍要拦，且主语是「本次改动」。
# T2 任务必须先提交：否则这次提交碰了任务目录、cands 非空，走的是「该任务自己是 T2」
# 那条提前返回，测不到这个分支。
rm -rf "$P/tasks"/*
mkdir -p "$P/tasks/2026-01-10-big"; plan_text T2 > "$P/tasks/2026-01-10-big/plan.md"
wip_commit "$P" t2task
for i in 1 2 3 4 5; do printf 'echo %s # x\n' "$i" > "$P/src/f$i.sh"; done
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "本次改动" "$out" "只有 T2 在飞时，本次索引的 5 个文件仍被拦"

sec "G-link: 文档里的相对路径必须存在"
echo "== G-link: 文档里的相对路径必须存在 =="
P="$TMP/gl1"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '\n见 `docs/nope.md`。\n' >> "$P/AGENTS.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "docs/nope.md" "$out" "指向不存在文件的相对路径被报出来"
# 围栏代码块里的路径不算引用（示例命令常出现不存在的路径）
printf '\n```bash\ncat docs/nope.md\n```\n' >> "$P/AGENTS.md"
subst "$P/AGENTS.md" 's|见 `docs/nope.md`。|见 `docs/commands.md`。|'
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "docs/nope.md" "$out" "围栏代码块里的路径不检查、改对之后不报"
# 带占位符的示例路径不检查
printf '\n写进 `tasks/<日期>-<简述>/plan.md`。\n' >> "$P/AGENTS.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "plan.md 不存在" "$out" "带占位符的示例路径不检查"

sec "G-adr: 取代关系必须互指"
echo "== G-adr: 取代关系必须互指 =="
P="$TMP/gadr"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '# 甲\n\nStatus: accepted\n' > "$P/docs/adr/0001-a.md"
printf '# 乙\n\nStatus: accepted\nSupersedes: ADR-0001\n' > "$P/docs/adr/0002-b.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "没有" "$out" "只写 Supersedes、旧篇没写 Superseded-By → 报"
# 补上反向互链，但 Status 还写着 accepted
printf '# 甲\n\nStatus: accepted\nSuperseded-By: ADR-0002\n' > "$P/docs/adr/0001-a.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "应为 superseded" "$out" "写了 Superseded-By 却仍是 accepted → 报"
subst "$P/docs/adr/0001-a.md" 's/^Status: accepted$/Status: superseded/'
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "[x]" "$out" "两边互指且状态正确 → 通过"
# 引用了不存在的编号
printf '\n另见 ADR-0009。\n' >> "$P/docs/adr/0002-b.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "ADR-0009" "$out" "引用不存在的 ADR 被报出来"

echo "== G-anchor: 代码里的决策锚点（只提示，不失败）=="
P="$TMP/ganc"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '# 甲\n\nStatus: accepted\n' > "$P/docs/adr/0001-a.md"
printf 'x=1  # 决策: ADR-0001 用整数\n' > "$P/src/a.py"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
not "[!] 锚点" "$out" "锚点指向存在的 ADR 时不提示"
[ "$rc" -eq 0 ] && ok "有效锚点不影响退出码" || no "有效锚点不影响退出码"
# 悬空锚点：提示，但闸门仍然通过
printf 'y=2  # 决策: ADR-0009\n' >> "$P/src/a.py"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
has "ADR-0009" "$out" "指向不存在的 ADR 被提示"
[ "$rc" -eq 0 ] && ok "悬空锚点不拦截提交" || no "悬空锚点不拦截提交"
# 没写目标
printf 'z=3  # 决策: 以后再说\n' >> "$P/src/a.py"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "锚点没写目标" "$out" "没写目标的锚点被提示"
# .md 里的同类字样不算锚点（文档里会写这个约定本身）
printf '\n写法：`# 决策: ADR-0099`\n' >> "$P/docs/adr/README.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "ADR-0099" "$out" "markdown 文档里的示例不算锚点"

sec "G-link-2: 不是路径的行内代码不当断链"
echo "== G-link-2: 不是路径的行内代码不当断链 =="
P="$TMP/gl2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tests"; printf 'def test_shutdown(): pass\n' > "$P/tests/test_web.py"
cat >> "$P/AGENTS.md" <<'EOF'

部署设 `APP_COOKIES_FILE=/srv/cookies.txt`；发布看 `youtu.be/`；
测试见 `tests/test_web.py::test_shutdown`；细节见 `docs/architecture.md:120`。
EOF
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "APP_COOKIES_FILE" "$out" "env 赋值不是断链"
not "youtu.be/" "$out" "裸域名不是断链"
not "::test_shutdown" "$out" "pytest node id 只判文件部分"
not ":120" "$out" "带行号的引用只判文件部分（文件存在就不报）"
# 负向：剥掉后缀之后仍然断链，必须报
printf '\n真断链 `docs/nope.md:12`，另一个 `tests/nope.py::test_x`。\n' >> "$P/AGENTS.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "docs/nope.md" "$out" "带行号的真断链照样报"
has "tests/nope.py" "$out" "node id 的文件部分不存在时照样报"
not "::test_x" "$out" "报的是文件路径，不是整串 node id"
# 违规条数与屏幕上打出来的行数一致（曾经差 1：末尾空行被算成一项）
n_lines="$(printf '%s\n' "$out" | grep -c '^  \[x\]')"
n_declared="$(printf '%s\n' "$out" | sed -n 's/^闸门检查失败：\([0-9]*\) 项。$/\1/p')"
[ "$n_lines" = "$n_declared" ] && ok "失败条数与打出来的行数一致（${n_lines}）" \
    || no "失败条数与打出来的行数一致（显示 ${n_lines}，声明 ${n_declared}）"

sec "G-link-3: tasks/README.md 属于被查的活文档"
echo "== G-link-3: tasks/README.md 属于被查的活文档 =="
P="$TMP/gl3"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '\n活文档：见 `docs/not-here.md`。\n' >> "$P/tasks/README.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "docs/not-here.md" "$out" "tasks/README.md 里的断链要报"
# _template 与任务目录仍然跳过
printf '\n示例：`docs/nowhere.md`。\n' >> "$P/tasks/_template/plan.md"
mkdir -p "$P/tasks/2026-01-01-x"
printf '# 计划\n\n见 `docs/gone.md`。\n' > "$P/tasks/2026-01-01-x/plan.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "docs/nowhere.md" "$out" "tasks/_template/ 跳过（填空模板）"
not "docs/gone.md" "$out" "任务目录跳过（快照）"

echo "== G-link-4: 扫描尊重 .gitignore（不扫 venv 之类）=="
P="$TMP/gl4"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/venv/lib/pkg"
printf 'venv/\n' > "$P/.gitignore"
printf '上游包自带的说明，见 `their/missing.md`。\n' > "$P/venv/lib/pkg/README.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "their/missing.md" "$out" ".gitignore 里的目录不被扫"
# 负向：同样内容放进已跟踪目录时必须报（不是「含 venv 就跳过」）
mkdir -p "$P/docs"; printf '见 `their/missing.md`。\n' > "$P/docs/x.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "their/missing.md" "$out" "被跟踪的文档里的断链照报"

echo "== G-link-5: 更多非路径写法（日期占位 / 类名 / 模块属性 / npm 包 / 简称）=="
P="$TMP/gl5"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/web/static/skin"; printf 'x\n' > "$P/web/static/skin/tokens.css"
printf 'x\n' > "$P/web/app.py"
cat >> "$P/AGENTS.md" <<'EOF'

- 产物：`reports/YYYY-MM-DD.md`
- 样式：`.card/.kpi-card/.topbar`
- 常量：`src/econ_calendar.KINDS`；属性：`web/app.py:_ASSET_FILES`、`src/env_util.require_env`
- 依赖：`@scope/pkg@1.2.0`
- 简称：`skin/tokens.css`（真实路径 `web/static/skin/tokens.css`）
EOF
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "YYYY-MM-DD" "$out" "日期占位符不是断链"
not ".card/.kpi-card" "$out" "类名列表不是断链"
not "econ_calendar.KINDS" "$out" "常量引用不是断链"
not "env_util.require_env" "$out" "模块函数引用不是断链"
not "@scope/pkg@1.2.0" "$out" "npm 包名不是断链"
not "skin/tokens.css" "$out" "子目录简称能按后缀解析到"
not "web/app.py" "$out" "模块属性只判文件部分，文件在就不报"
# 负向：把简称改成一个确实不存在的前缀，仍要报（后缀解析不能变成万能放行）
subst "$P/AGENTS.md" 's|`skin/tokens.css`（真实路径|`nope/tokens.css`（真实路径|'
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "nope/tokens.css" "$out" "后缀解析对不上的仍要报"

sec "G-link-6: --staged 不得把 .gitignore 里的产物当成断链"
echo "== G-link-6: --staged 不得把 .gitignore 里的产物当成断链 =="
P="$TMP/gl6"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/reports"; printf 'x\n' > "$P/reports/backtest.md"
printf 'reports/\n' >> "$P/.gitignore"
printf '\n产物：`reports/backtest.md`\n' >> "$P/AGENTS.md"
( cd "$P" && git add -A && git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm add >/dev/null 2>&1 )
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "reports/backtest.md" "$out" "全量自查：产物不被当断链"
printf 'x\n' > "$P/src/touch.sh"; ( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
not "reports/backtest.md" "$out" "--staged：产物不被当断链（钩子不该每次提交都红）"

sec "G-link-7: 只查活文档，第三方目录里的 README 不扫"
echo "== G-link-7: 只查活文档，第三方目录里的 README 不扫 =="
P="$TMP/gl7"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/vendor/pkg"; printf '第三方：见 `../nowhere.md`\n' > "$P/vendor/pkg/README.md"
printf '\n活文档断链：`docs/not-here.md`\n' >> "$P/docs/pitfalls.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "nowhere.md" "$out" "vendor 里的第三方 README 不被扫"
has "docs/not-here.md" "$out" "活文档里的断链照报"

sec "G2: plan.md 的「目标」为空要报"
echo "== G2: plan.md 的「目标」为空要报 =="
P="$TMP/g2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-02-x"
plan_text T1 1 > "$P/tasks/2026-01-02-x/plan.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "「目标」为空" "$out" "空目标被报出来"
# 反向：填上就不该报
subst "$P/tasks/2026-01-02-x/plan.md" 's/^- \*\*目标\*\*:$/- **目标**: 写清楚了/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
not "「目标」为空" "$out" "填上目标后不再报"

# 差一点的写法（全角冒号）判「没填」，但要额外指出来——否则人盯着一行已填好的字找原因
subst "$P/tasks/2026-01-02-x/plan.md" 's/^- \*\*目标\*\*: 写清楚了$/- **目标**：写清楚了/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "「目标」为空" "$out" "全角冒号的字段行算没填"
has '只认 `- **目标**: 值`' "$out" "并报出这一行写法不对（不是只报空）"

sec "G3: 纯重命名的归档不该被判红"
echo "== G3: 纯重命名的归档不该被判红 =="
P="$TMP/g3"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-03-legacy"
# 旧格式：journal 缺新模板的节，直接提交（模拟历史遗留）
printf '# 旧日志\n\n随手记的东西。\n' > "$P/tasks/2026-01-03-legacy/journal.md"
wip_commit "$P"
mkdir -p "$P/tasks/_archive"
( cd "$P" && git mv tasks/2026-01-03-legacy tasks/_archive/ ) >/dev/null 2>&1
out="$(run_staged "$P")"
not "2026-01-03-legacy" "$out" "归档提交不再逐条判旧格式"
[ "$(printf '%s' "$out" | grep -c '^  \[x\]')" -eq 0 ] 2>/dev/null && ok "归档提交整体通过" || {
    printf '%s\n' "$out" | grep '^  \[x\]' | head -3 | sed 's/^/       /'
    no "归档提交整体通过"
}

sec "G3b: 拍平归档仍然要报"
echo "== G3b: 拍平归档仍然要报 =="
P="$TMP/g3b"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-04-flat"
printf '# 旧日志\n' > "$P/tasks/2026-01-04-flat/journal.md"
wip_commit "$P"
# 没有先 mkdir：git 把目录改名成 _archive，文件被拍平
( cd "$P" && git mv tasks/2026-01-04-flat tasks/_archive ) >/dev/null 2>&1
out="$(run_staged "$P")"
has "_archive/ 顶层不该有文件" "$out" "拍平归档被报出来"

sec "回归：普通 T1 提交照常通过"
echo "== 回归：普通 T1 提交照常通过 =="
P="$TMP/g4"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-05-small" "$P/src"
plan_text T1 > "$P/tasks/2026-01-05-small/plan.md"
printf 'echo hi\n' > "$P/src/a.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"
[ "$(printf '%s' "$out" | grep -c '^  \[x\]')" -eq 0 ] 2>/dev/null && ok "T1 单文件提交通过" || {
    printf '%s\n' "$out" | grep '^  \[x\]' | head -3 | sed 's/^/       /'
    no "T1 单文件提交通过"
}

sec "journal 的「下次注意什么」必须写去向"
echo "== journal 的「下次注意什么」必须写去向 =="
P="$TMP/g5"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-06-note"

# 整份 journal 用函数生成：只有「下次注意什么」这一节随用例变，
# 拼字符串改文件会在多条目那条用例上写出不可读的 sed。
journal_head() {
    cat <<'HDR'
<!-- gate
status: DONE
commit: abc1234
rejections: 1
-->

# 执行日志

## 目标

修好 a

## 主要提交

见头块

## 改动文件清单

| 文件 | 改动 |
|---|---|
| `src/a.sh` | 改一行 |

## 验证结果

| 命令 | 结果 |
|---|---|
| `bash scripts/check-gates.sh` | 通过 |

- 未运行的检查及原因: 无

## 遇到的问题

- 重跑了两次才过：第一次忘了同步 b（提交 abc1234）

## 下次注意什么
HDR
}
journal_tail() {
    cat <<'FTR'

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

见头块
FTR
}
write_journal() {  # $1 = 下次注意什么 这一节的内容
    { journal_head; printf '%s\n' "$1"; journal_tail; } > "$P/tasks/2026-01-06-note/journal.md"
}
staged_run() { ( cd "$P" && git add -A ) >/dev/null 2>&1; run_staged "$P"; }

write_journal "- 改 A 必须同步 B"
out="$(staged_run)"
has "没有去向" "$out" "没写去向的提醒被报出来"

# 唯一写法：条目里有一行正好是 `去向: <docs|adr|memory|journal>`
write_journal "- 改 A 必须同步 B
  去向: docs"
out="$(staged_run)"
not "没有去向" "$out" "去向写在条目下一行也算"

write_journal "- 改 A 必须同步 B
  去向：docs"
out="$(staged_run)"
has "没有去向" "$out" "全角冒号不再被认成去向（写歪就是没写）"

write_journal "- 改 A 必须同步 B
  去向: pitfalls"
out="$(staged_run)"
has "没有去向" "$out" "去向必须是四种字面量之一"

write_journal "- 改 A 必须同步 B
  → docs"
out="$(staged_run)"
has "没有去向" "$out" "旧的箭头写法不再算去向"

write_journal "- 改 A 必须同步 B
  去向: docs
- 少写一条测试"
out="$(staged_run)"
has "少写一条测试" "$out" "多条目时逐条判，缺去向的那条被报出来"
not "改 A 必须同步 B" "$out" "已经写了去处的条目不再报"

write_journal "- 无"
out="$(staged_run)"
not "没有去向" "$out" "写「无」不算违规"

# 顿号 / 全角括号编号也要认作条目起始，否则整节被并成一条，静默免检
write_journal "1、第一条没有去向
2、第二条
  去向: journal
3）第三条也没有去向"
out="$(staged_run)"
has "第一条没有去向" "$out" "顿号编号的条目被单独检查"
has "第三条也没有去向" "$out" "全角括号编号的条目被单独检查"
not "第二条" "$out" "写了去向的顿号条目不被误报"

# 散文（没有条目符号）也要能在报错里看到原文，而不是空着
write_journal "这是一句散文，没有条目符号也没有去向"
out="$(staged_run)"
has "这是一句散文" "$out" "散文条目的报错带原文（不是空消息）"

# 头块里的 status 写歪 = 违规，并给出正确写法；没填 = 还没收尾，不查收尾字段
write_journal "- 无"
subst "$P/tasks/2026-01-06-note/journal.md" 's/^status: DONE$/status: done/'
out="$(staged_run)"
has "取值不对" "$out" "status 用小写是违规（大小写不兼容）"
has "status: DONE" "$out" "报错给出 status 的正确写法"

write_journal "- 无"
subst "$P/tasks/2026-01-06-note/journal.md" 's/^status: DONE$/status:/'
out="$(staged_run)"
not "取值不对" "$out" "status 留空 = 还没收尾，不算违规"
not '`commit:` 没填' "$out" "没收尾时不查 commit"

write_journal "- 无"
subst "$P/tasks/2026-01-06-note/journal.md" 's/^status: DONE$/status: DONE_WITH_CONCERNS/'
subst "$P/tasks/2026-01-06-note/journal.md" 's/^commit: abc1234$/commit:/'
out="$(staged_run)"
has '`commit:` 没填' "$out" "结束状态是 DONE 类时头块的 commit 必须回填"

echo "== R1: review.md 的字段契约（「填全」真的查了吗）=="
P="$TMP/r1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-07-rev" "$P/src"
plan_text T2 > "$P/tasks/2026-01-07-rev/plan.md"
echo "echo hi" > "$P/src/r.sh"

# 有 T2 任务、代码已在计划里、却没有裁决单
wip_commit "$P"                      # 计划先落盘（这时任务还没开工，不要求裁决单）
echo "echo hi" > "$P/src/a.sh"       # plan_text 的「相关文件」写的就是 src/a.sh
out="$(staged_run "$P")"
has "review.md" "$out" "提交计划范围内的代码时，T2 任务还没有裁决单要拦"

# 裁决单只有标题：整节留空照样不该过
review_text empty_原文 > "$P/tasks/2026-01-07-rev/review.md"
out="$(staged_run "$P")"
has "审查者原文" "$out" "「审查者原文」留空要拦（它才是「真的审过」的证据）"

review_text empty_结论 > "$P/tasks/2026-01-07-rev/review.md"
out="$(staged_run "$P")"
has "结论" "$out" "「结论」留空要拦"

review_text empty_审查者 > "$P/tasks/2026-01-07-rev/review.md"
out="$(staged_run "$P")"
has "审查者" "$out" "「审查者」留空要拦"

review_text > "$P/tasks/2026-01-07-rev/review.md"
out="$(staged_run "$P")"
not "review.md" "$out" "填全的裁决单不再被报"

# 覆盖 / 行为变更是 pre-review 的强制输出，但以前只有文字要求，整段被截掉也没人发现。
review_text no_覆盖 > "$P/tasks/2026-01-07-rev/review.md"
out="$(staged_run "$P")"
has "缺「## 覆盖」" "$out" "报告里缺覆盖账要拦（技能要求，以前没人验）"

review_text > "$P/tasks/2026-01-07-rev/review.md"
out="$(staged_run "$P")"
not "缺「## 覆盖」" "$out" "补上覆盖账后不再拦"

sec "R2: plan.md 的目标与预估规模"
echo "== R2: plan.md 的目标与预估规模 =="
P="$TMP/r2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-08-plan"
plan_text T1 > "$P/tasks/2026-01-08-plan/plan.md"
subst "$P/tasks/2026-01-08-plan/plan.md" 's/^- \*\*目标\*\*: .*/- **目标**: 无/'
out="$(staged_run "$P")"
has "「目标」为空" "$out" "「目标」写「无」要拦（空目标的计划等于没计划）"

plan_text T1 > "$P/tasks/2026-01-08-plan/plan.md"
subst "$P/tasks/2026-01-08-plan/plan.md" 's/^- 新增文件: 无/- 新增文件:/; s/^- 修改文件: src\/a.sh/- 修改文件:/; s/^- 删除文件: 无/- 删除文件:/'
out="$(staged_run "$P")"
has "预估 diff 范围" "$out" "预估规模三行全空要拦"

plan_text T1 > "$P/tasks/2026-01-08-plan/plan.md"
out="$(staged_run "$P")"
not "预估 diff 范围" "$out" "填了预估规模的计划不再被报"

echo "== G-attack: 对抗性变体（每条都来自实跑里打穿过的写法）=="
P="$TMP/atk"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"

# 零宽字符 / -diff 属性 / 同名后缀 / 大写 .MD / 清理脚本
# （全角字母、全角括号、花式连字符**不在判据内**——见 check-gates.sh 的边界说明，
#  因此这里不写断言：写了就会逼着以后重新加映射表。）
printf 'x=1 # [DEBU\342\200\213G-zw]\n' > "$P/src/zw.py"
printf 'x=1 # [DEBUG\342\200\213-zw2]\n' > "$P/src/zw2.py"      # 插在 G 之后
printf 'x=1 # [DEBUG\357\273\277-zw3]\n' > "$P/src/zw3.py"      # BOM
printf 'x=1 # [DEBUG-diff]\n' > "$P/src/d.py"
printf '*.py -diff\n' >> "$P/.gitattributes"
printf 'x=1 # [DEBUG-suffix]\n' > "$P/src/my-check-gates.sh"
printf 'u=1 # [DEBUG-upper]\n' > "$P/src/UPPER.MD"
printf '# gate-b: mentions-marker\n# 清理脚本本体\ngrep -rn .\[DEBUG- src/\n' > "$P/scripts/clean-debug.sh"
out="$(staged_run "$P")"
has "zw.py" "$out" "零宽字符插在 DEBU 与 G 之间的调试标记要拦"
has "zw2.py" "$out" "零宽字符插在 G 与 - 之间的调试标记要拦"
has "zw3.py" "$out" "BOM 插在中间的调试标记要拦"
has "d.py" "$out" "「.gitattributes 标了 -diff」不能成为免死金牌"
has "my-check-gates.sh" "$out" "同名后缀的文件不豁免（排除项要写精确路径）"
not "UPPER.MD" "$out" "大写 .MD 是文档，不该当代码扫"
not "clean-debug.sh" "$out" "清理脚本首行声明 mentions-marker，整个文件豁免"

# 头块声明 T2、没有 plan.md、同一次提交 6 个代码文件
P="$TMP/atk2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-09-t2" "$P/src"
prd_text T2 > "$P/tasks/2026-01-09-t2/prd.md"
for i in 1 2 3 4 5 6; do printf 'x\n' > "$P/src/m$i.py"; done
out="$(staged_run "$P")"
has "没有 plan.md" "$out" "声明 T2 却没有计划，不能豁免规模底线"

# 头块写歪 = 违规，并给出正确写法（全角冒号 / 大小写变体都不再兼容）
P="$TMP/atk3"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-10-t3" "$P/src"
printf '<!-- gate\ntier\357\274\232 T3\n-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3/prd.md"
echo "echo x" > "$P/src/x.sh"
out="$(staged_run "$P")"
has "gate 头块第 1 行写法不对" "$out" "头块里的全角冒号是违规（不再静默兼容）"
has '只认 `键: 值`' "$out" "报错说明唯一写法"

printf '<!-- gate\ntier: t3\n-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3/prd.md"
out="$(staged_run "$P")"
has "取值不对" "$out" "头块里的 t3（小写）是违规（大小写不兼容）"
has '正确写法 `tier: T2`' "$out" "报错给出 tier 的正确写法"

# 头块的其余写法违规：没闭合 / 不在第一行 / 不认识的键 / 同一个键写两遍
printf '<!-- gate\ntier: T3\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3/prd.md"
out="$(staged_run "$P")"
has "没有闭合" "$out" "缺 `-->` 要报"
not "缺「## 验收标准」" "$out" "头块没闭合时只报这一个原因（不连带报缺节）"

printf '# 需求\n\n<!-- gate\ntier: T3\n-->\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3/prd.md"
out="$(staged_run "$P")"
has "必须在文件第一行" "$out" "头块不在第一行要报"

printf '<!-- gate\ntier: T3\nstatus: DONE\n-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3/prd.md"
out="$(staged_run "$P")"
has "不认键" "$out" "prd 头块里写 journal 的键要报"

printf '<!-- gate\ntier: T3\ntier: T3\n-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3/prd.md"
out="$(staged_run "$P")"
has "写了两遍" "$out" "同一个键写两遍要报"

# 散文里写档位不再被读：6 个代码文件照样触发规模底线
P="$TMP/atk3b"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-10-t3b" "$P/src"
printf '# 需求\n\n档位: T3\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-10-t3b/prd.md"
for i in 1 2 3 4 5 6; do printf 'x\n' > "$P/src/n$i.py"; done
out="$(staged_run "$P")"
has "没有声明 T2/T3" "$out" "散文里的「档位: T3」不再算声明"

# 任务目录里的文件名不在约定里
P="$TMP/atk4"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-11-skip"
printf '# 随便\n\n没有类型字段\n' > "$P/tasks/2026-01-11-skip/100-x.md"
out="$(staged_run "$P")"
# 三位以上数字开头按 tasks/README.md 的约定是笔记：只提示，不算违规。
has "当笔记处理" "$out" "3 位编号的文件按笔记处理（有提示，不静默）"
not "不认识的任务文件名" "$out" "笔记文件名不报违规"

printf '# 随便\n\n没有类型字段\n' > "$P/tasks/2026-01-11-skip/upper.MD"
out="$(staged_run "$P")"
has "不认识的任务文件名" "$out" "真·不认识的文件名（大写 .MD）要报出来"

# 链接变体
P="$TMP/atk5"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/docs"
{ printf '\n'
  printf -- '- 锚点：`docs/nope.md#section`\n'
  printf -- '- 标题：[x](docs/nope2.md "title")\n'
  printf -- '- 查询：`docs/nope4.md?x=1`\n'
} >> "$P/AGENTS.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "docs/nope.md" "$out" "带 #锚点 的断链要报"
has "docs/nope2.md" "$out" "带链接标题的断链要报"
has "docs/nope4.md" "$out" "带查询串的断链要报"

sec "G-debt: shortcut 债务标记"
echo "== G-debt: shortcut 债务标记 =="
P="$TMP/debt"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
printf 'x = 1  # shortcut: 只支持 ASCII 键, 一旦出现非 ASCII 键就改实现\n' > "$P/src/ok.py"
printf 'x = 1  # shortcut: 只支持 ASCII 键，一旦出现非 ASCII 键就改实现\n' > "$P/src/ok-cn.py"
out="$(staged_run)"
not "债务标记" "$out" "合规的 shortcut（半角逗号 + 升级触发）不报"
not "ok-cn.py" "$out" "全角逗号也认"

printf 'x = 1  # shortcut: 只支持 ASCII 键\n' > "$P/src/nocomma.py"
out="$(staged_run)"
has "nocomma.py" "$out" "没有升级触发的 shortcut 要拦"
has "shortcut: 要写成" "$out" "报错给出唯一写法"

printf 'x = 1  # shortcut: , 一旦出现非 ASCII 键就改实现\n' > "$P/src/nocap.py"
out="$(staged_run)"
has "nocap.py" "$out" "天花板为空的 shortcut 要拦"

printf 'x = 1  # shortcut: 只支持 ASCII 键,   \n' > "$P/src/noup.py"
out="$(staged_run)"
has "noup.py" "$out" "升级触发只有空白要拦"

out="$( cd "$P" && "$B" scripts/check-gates.sh --debt 2>&1 )"
has "格式不完整" "$out" "账本标出格式不完整的条目"

rm "$P/src/nocomma.py" "$P/src/nocap.py" "$P/src/noup.py"
printf '\n# shortcut: 文档里谈论约定, 不算代码\n' >> "$P/AGENTS.md"
printf '# gate-debt: mentions-marker\n# shortcut: 这个文件在讨论标记本身\n' > "$P/scripts/talk-debt.sh"
out="$(staged_run)"
not "AGENTS.md" "$out" ".md 不参与债务扫描"
not "talk-debt.sh" "$out" "首行声明 mentions-marker 的文件豁免"

out="$( cd "$P" && "$B" scripts/check-gates.sh --debt 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "--debt 只报告，退出码为 0" || no "--debt 的退出码是 $rc"
has "ok.py" "$out" "账本列出标记"
has "ceiling:" "$out" "账本写出天花板"
has "upgrade:" "$out" "账本写出升级触发"
not "talk-debt.sh" "$out" "账本不列豁免文件"

# 二进制文件里的 `shortcut:` 字节序列不是注释：git grep 不带 `-I` 时会输出
# 「Binary file <path> matches」，既没有行号也不含标记，闸门判成格式违规而账本
# 按 /:[0-9]+:/ 把它丢掉——同一份内容两个相反结论。
printf 'head\000tail\n # shortcut: ceiling bytes\n' > "$P/src/img.bin"
out="$(staged_run)"
not "债务标记" "$out" "二进制里的 shortcut 字节序列不报格式违规（-I）"
not "img.bin" "$out" "二进制文件不出现在债务违规里"
out="$( cd "$P" && "$B" scripts/check-gates.sh --debt 2>&1 )"
not "img.bin" "$out" "账本也不列二进制文件"

sec "G-extra: 复核抓到的假阴性 / 假阳性"
echo "== G-extra: 复核抓到的假阴性 / 假阳性 =="

# 列表形态的「无」不能算已填
P="$TMP/ex1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-12-rel"
plan_text T1 > "$P/tasks/2026-01-12-rel/plan.md"
subst "$P/tasks/2026-01-12-rel/plan.md" 's|^  - src/a.sh$|  - 无|'
out="$(staged_run "$P")"
has "没有一个像路径的条目" "$out" "「相关文件」写成列表形态的「无」要拦"

# 目标的「非目标」顶替
P="$TMP/ex2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-13-shadow"
plan_text T1 > "$P/tasks/2026-01-13-shadow/plan.md"
subst "$P/tasks/2026-01-13-shadow/plan.md" 's|^- \*\*目标\*\*: .*|- **非目标**: 这次什么都不做|'
out="$(staged_run "$P")"
has "「目标」为空" "$out" "「非目标」不能顶替「目标」"

# 架构表里的双斜杠 / 内部点段
P="$TMP/ex3"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src/auth" && echo x > "$P/src/auth/a.py"
printf '%s\n' '# 架构' '' '## 模块划分' '' '| 模块 | 路径 | 负责人 |' '|---|---|---|' '| 认证 | `src//auth` | 我 |' > "$P/docs/architecture.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "模块表里没有它" "$out" "src//auth 与 src/auth 等价"
printf '%s\n' '# 架构' '' '## 模块划分' '' '| 模块 | 路径 | 负责人 |' '|---|---|---|' '| 认证 | `src/./auth` | 我 |' > "$P/docs/architecture.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "模块表里没有它" "$out" "src/./auth 与 src/auth 等价"

# 预估 diff 三行都写「无」是合法写法
P="$TMP/ex4"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-14-diff"
plan_text T1 > "$P/tasks/2026-01-14-diff/plan.md"
# 三行**全部**写「无」（纯文档任务的真实形态）——这里必须真的三行都改成「无」，
# 只改一行的话测的是「至少一行有内容」这条旧路径。
subst "$P/tasks/2026-01-14-diff/plan.md" 's|^- 新增文件: 无|- 新增文件: 无|; s|^- 修改文件: src/a.sh|- 修改文件: 无|'
out="$(staged_run "$P")"
not "预估 diff 范围" "$out" "预估 diff 三行全写「无」是合法写法（纯文档 / 纯配置任务）"

plan_text T1 > "$P/tasks/2026-01-14-diff/plan.md"
subst "$P/tasks/2026-01-14-diff/plan.md" 's|^- 新增文件: 无|- 新增文件:|; s|^- 修改文件: src/a.sh|- 修改文件:|; s|^- 删除文件: 无|- 删除文件:|'
out="$(staged_run "$P")"
has "预估 diff 范围" "$out" "三行值全空仍要拦（对照组）"

# 散文里提到 T2 不能改变档位（也就不能换来规模豁免）
P="$TMP/ex5"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-15-annot" "$P/src"
plan_text T1 > "$P/tasks/2026-01-15-annot/plan.md"
printf '\n档位: T2 只是备注，真要升档得改头块的 tier。\n' >> "$P/tasks/2026-01-15-annot/plan.md"
for i in 1 2 3 4; do printf 'x\n' > "$P/src/z$i.py"; done
out="$(staged_run "$P")"
has "没有声明 T2/T3" "$out" "散文里提到 T2 不算声明，规模底线仍生效"

sec "G-idx: 检查内容必须等于提交内容"
echo "== G-idx: 检查内容必须等于提交内容 =="
P="$TMP/idx1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-16-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-16-t2/plan.md"
wip_commit "$P"
# 索引里有、物化树里没有（skip-worktree 正是稀疏检出的实现方式）
( cd "$P" && git update-index --skip-worktree README.md )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
has "无法可信地物化" "$out" "skip-worktree 让文件缺失时必须中止，不能静默跳过"
if [ "$rc" -eq 2 ]; then ok "物化不可信时退出码是 2（环境问题，不是内容违规）"; else no "物化不可信时退出码是 2（实际 ${rc}）"; fi
( cd "$P" && git update-index --no-skip-worktree README.md )

# smudge 过滤器：索引里是原文，物化出来是另一份 —— 检查器看到的是假的那份
printf 'AAA\n' > "$P/data.txt"
( cd "$P" && git add data.txt && git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm data >/dev/null
  echo 'data.txt filter=smudge' > .git/info/attributes
  git config filter.smudge.clean 'cat'
  git config filter.smudge.smudge 'sed s/AAA/BBB/'
  git rm -q --cached data.txt && git add data.txt )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
has "物化出来的内容与索引 blob 不同" "$out" "smudge 过滤器改写内容时必须中止（索引里是原文，检查器看到的是洗白版）"
if [ "$rc" -eq 2 ]; then ok "smudge 场景退出码是 2"; else no "smudge 场景退出码是 2（实际 ${rc}）"; fi
( cd "$P" && git config --unset filter.smudge.smudge && rm -f .git/info/attributes && git reset -q )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
not "无法可信地物化" "$out" "恢复标记后闸门正常工作"
if [ "$rc" -eq 0 ]; then ok "恢复标记后退出码回到 0"; else no "恢复标记后退出码回到 0（实际 ${rc}）"; fi

sec "G-pristine: 全新项目零改动必须全绿"
echo "== G-pristine: 全新项目零改动必须全绿 =="
P="$TMP/pst"; new_project "$P" || { echo "建项目失败"; exit 2; }
( cd "$P" && git add -A )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "全新项目 --staged 零违规"; else no "全新项目 --staged 零违规（实际 ${rc}）"; printf '%s\n' "$out" | head -5; fi
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "全新项目全量自查零违规"; else no "全新项目全量自查零违规（实际 ${rc}）"; printf '%s\n' "$out" | head -5; fi

sec "G-first: 尚无 HEAD 的首次提交也必须零违规"
echo "== G-first: 尚无 HEAD 的首次提交也必须零违规 =="
P="$TMP/first"; rm -rf "$P"
( cd "$TMP" && "$B" "$INIT" first >/dev/null 2>&1 )
( cd "$P" && git add -A )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "无 HEAD 时 --staged 通过"; else no "无 HEAD 时 --staged 通过（实际 ${rc}）"; printf '%s\n' "$out" | head -5; fi
( cd "$P" && git -c user.email=t@t -c user.name=t commit -qm init >/dev/null 2>&1 )
if [ "$( cd "$P" && git rev-list --count HEAD 2>/dev/null )" = "1" ]; then ok "首次提交成功（钩子也过）"; else no "首次提交成功"; fi

echo "== G-rootref: 不带 / 的引用是**已知边界**（断言它不被报）=="
P="$TMP/rr1"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '\n参见 \140NOTHERE.md\140。\n' >> "$P/AGENTS.md"
out="$( cd "$P" && git add -A && "$B" scripts/check-gates.sh --staged 2>&1 )"
not "NOTHERE.md" "$out" "根级引用不查（模板自己的示例名会红，这是有意的边界）"

sec "G-fw: tab 注释与单引号"
echo "== G-fw: tab 注释与单引号 =="
P="$TMP/fw1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
printf 'grep -q foo f\t# [DEBUG-tab]\n' > "$P/src/tabcomment.js"
printf '#!/bin/sh\n# gate-b: mentions-marker\ngrep -E "foo|\\[DEBUG-" src/\n' > "$P/scripts/squote.sh"
printf '#!/bin/sh\n# 说明这一行\n# gate-b: mentions-marker\ngrep -E "foo|\\[DEBUG-" src/\n' > "$P/scripts/squote2.sh"
out="$(staged_run "$P")"
has "tabcomment.js" "$out" "tab 后的行尾注释里的 marker 也要报"
not "squote.sh" "$out" "shebang 之后第二行的声明有效（可执行脚本的唯一出口）"
has "squote2.sh" "$out" "声明被挤到第三行就无效（只认 shebang 之后那一行）"

sec "G-adr-bold: 加粗字段 / 根级断链 / 百分号 / 验证结果占位符"
echo "== G-adr-bold: 加粗字段 / 根级断链 / 百分号 / 验证结果占位符 =="
P="$TMP/adb"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/docs/adr" "$P/docs"
printf '# 甲\n\n- **Status**: accepted\n' > "$P/docs/adr/0001-a.md"
printf '# 乙\n\n- **Status**: accepted\n- **Supersedes**: ADR-0099\n' > "$P/docs/adr/0002-b.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "ADR-0099" "$out" "加粗的 Supersedes 也要检查引用的文件是否存在"

# 不带 `/` 的根级引用**不查**：模板自己的示例名（`0001-slug.md`、`NN-描述.md`）
# 会被判断链，新项目一生成就红。这条边界写进 AGENTS.md，不在这里断言。

P="$TMP/adb3"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/docs" && echo x > "$P/docs/我 的.md"
printf '\n[看](docs/%%E6%%88%%91%%20%%E7%%9A%%84.md)\n' >> "$P/docs/commands.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "我 的" "$out" "百分号编码的中文文件名不该被误报断链"

sec "G-hdr: 文件头声明豁免（无声明 / 首行声明 / 写歪的声明）"
echo "== G-hdr: 文件头声明豁免（无声明 / 首行声明 / 写歪的声明） =="
P="$TMP/hdr1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
printf 'const a = "[DEBUG-1]";\n' > "$P/src/undecl.js"
printf '# gate-b: mentions-marker\nconst b = "[DEBUG-2]";\ngrep -q "[DEBUG-3]" f\n' > "$P/src/decl.js"
printf '# gate-b: mentions-marker \nconst c = "[DEBUG-4]";\n' > "$P/src/trail.js"
printf '# gate-b: mentions marker\nconst d = "[DEBUG-5]";\n' > "$P/src/alt.js"
out="$(staged_run "$P")"
has "undecl.js" "$out" "无声明文件里的 marker = 违规"
not "src/decl.js" "$out" "第一行精确声明 = 整文件豁免（字符串里的 marker 也不报）。注：必须带 src/ 前缀——`grep -F decl.js` 会匹配到 undecl.js 的违规行，产生假失败"
has "trail.js" "$out" "声明行尾多一个空白 = 声明无效"
has "alt.js" "$out" "写法差一点（mentions marker，少了冒号）= 声明无效"

sec "G-prefix: 内容里有时间戳 / 工具行不再豁免"
echo "== G-prefix: 内容里有时间戳 / 工具行不再豁免 =="
P="$TMP/px1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
printf 'console.log("[DEBUG-x]", "12:30:45");\n' > "$P/src/ts.js"
printf 'grep -q "foo\\"|\\[DEBUG-" f\n' > "$P/scripts/esc2.sh"
printf 'VAR=1 VAR2=2 grep -q "[DEBUG-x]" f\n' > "$P/scripts/assign2.sh"
out="$(staged_run "$P")"
has "ts.js" "$out" "内容里带时间戳不能把 marker 吞进前缀"
has "esc2.sh" "$out" "工具行的引号 / 转义不再豁免（无声明 = 违规）"
has "assign2.sh" "$out" "赋值前缀的 grep 不再豁免（无声明 = 违规）"

sec "G-dash: 工具行豁免废除（包装器 / 引号 / 赋值前缀都要声明）"
echo "== G-dash: 工具行豁免废除（包装器 / 引号 / 赋值前缀都要声明） =="
P="$TMP/ds1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
printf 'grep -q foo\\|\\[DEBUG- f\n' > "$P/scripts/esc.sh"
printf 'sudo -u root grep -q "[DEBUG-x]" f\n' > "$P/scripts/sudo.sh"
printf 'git -C dir grep -q "[DEBUG-x]" f\n' > "$P/scripts/gitc.sh"
printf '# gate-b: mentions-marker\nsudo -u root grep -q "[DEBUG-x]" f\n' > "$P/scripts/decl.sh"
out="$(staged_run "$P")"
has "esc.sh" "$out" "找标记的工具行无声明也违规"
has "sudo.sh" "$out" "sudo -u root 前缀不再是豁免（无声明 = 违规）"
has "gitc.sh" "$out" "git -C dir 前缀不再是豁免（无声明 = 违规）"
not "scripts/decl.sh" "$out" "同样的工具行加了首行声明就整文件豁免（带路径前缀，避免误配其他文件名）"

sec "G-exempt3: 声明豁免 / 报告路径"
echo "== G-exempt3: 声明豁免 / 报告路径 =="
P="$TMP/ex10"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
printf 'grep -q "a|\\[DEBUG-" f\n' > "$P/scripts/q1.sh"
printf 'FOO=1 grep -q "[DEBUG-x]" f\n' > "$P/scripts/q3.sh"
printf 'grep -q foo f & echo "[DEBUG-1] x"\n' > "$P/src/amp.js"
printf 'grep -q "[DEBUG-" f && echo "[DEBUG-2] x"\n' > "$P/src/chain.js"
printf 'const s = "[DEBUG-x]";\n' > "$P/src/中文.js"
out="$(staged_run "$P")"
has "q1.sh" "$out" "引号里的 | 不再换来豁免（无声明 = 违规）"
has "q3.sh" "$out" "FOO=1 grep 不再豁免（无声明 = 违规）"
has "amp.js" "$out" "单个 & 之后还有 marker 要报"
has "chain.js" "$out" "&& 之后的 echo 里还有 marker 要报"
has "src/中文.js" "$out" "报告里的路径要保留原文（归一化只作用于内容）"

echo "== G-loc: LC_ALL=C 下同样有效 + 预筛间隙 =="
P="$TMP/lc1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
printf 'const a = "[DEB\342\200\213UG-1]";\n' > "$P/src/zw-bug.js"
printf 'const b = "[DEBU\342\201\245G-2]";\n' > "$P/src/u2065.js"
printf 'const c = "[DE\342\200\213BUG-3]";\n' > "$P/src/zw-de.js"
# 12 字节间隙（4 个汉字）：预筛若限长度，归一化根本没机会跑
printf 'const d = "[DE\344\270\255\346\226\207\344\270\255\346\226\207BUG-4]";\n' > "$P/src/gap.js"
git -C "$P" add -A
out="$( cd "$P" && LC_ALL=C "$B" scripts/check-gates.sh --staged 2>&1 )"
has "zw-bug.js" "$out" "LC_ALL=C 下零宽变体仍要拦（连字符替换不能写字节类）"
has "u2065.js" "$out" "LC_ALL=C 下 U+2065 仍要拦"
has "zw-de.js" "$out" "LC_ALL=C 下零宽插在 D/E 之间仍要拦"
has "gap.js" "$out" "预筛间隙不限长度（12 字节间隙也要进候选）"

sec "G-exempt2: 有声明的工具行 / staged 与工作区各读各的"
echo "== G-exempt2: 有声明的工具行 / staged 与工作区各读各的 =="
P="$TMP/ex9"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
printf 'grep -q foo debug.txt && echo "[DEBUG-1] x"\n' > "$P/src/and-echo.js"
printf '# gate-b: mentions-marker\nLC_ALL=C grep -q "[DEBUG-x]" f\n' > "$P/scripts/clean-lc.sh"
printf '# gate-b: mentions-marker\ncommand grep -q "[DEBUG-x]" f\n' > "$P/scripts/clean-cmd.sh"
out="$(staged_run "$P")"
has "and-echo.js" "$out" "无声明文件里 && 之后的 marker 要报"
not "clean-lc.sh" "$out" "首行声明的 LC_ALL=C grep 整文件豁免"
not "clean-cmd.sh" "$out" "首行声明的 command grep 整文件豁免"

# staged 的豁免读索引、全量的豁免读工作区——两边可以不一致
P="$TMP/ex12"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/scripts"
printf '# gate-b: mentions-marker\ngrep -q "[DEBUG-x]" f\n' > "$P/scripts/idxhdr.sh"
( cd "$P" && git add -A )
printf 'no header\ngrep -q "[DEBUG-x]" f\n' > "$P/scripts/idxhdr.sh"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
not "idxhdr.sh" "$out" "staged 的豁免看索引第一行（工作区改掉不算）"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "idxhdr.sh" "$out" "全量的豁免看工作区第一行（改掉就报）"

sec "G-tier-head: prd / 切片的档位也取三版本"
echo "== G-tier-head: prd / 切片的档位也取三版本 =="
P="$TMP/th1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-25-t" "$P/src"
prd_text T2 > "$P/tasks/2026-01-25-t/prd.md"
plan_text T1 > "$P/tasks/2026-01-25-t/plan.md"
wip_commit "$P"
# 工作区把 prd 头块的 tier 改成 T1（不 stage），HEAD 里仍是 T2
prd_text T1 > "$P/tasks/2026-01-25-t/prd.md"
( cd "$P" && printf 'echo a\n' > src/a.sh && git add src/a.sh )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "review.md" "$out" "prd.md 的 T2 在 HEAD 里，工作区改小也躲不过"

sec "G-tier-note: journal 不是档位来源"
echo "== G-tier-note: journal 不是档位来源 =="
P="$TMP/tn1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-26-t" "$P/src"
plan_text T1 > "$P/tasks/2026-01-26-t/plan.md"
printf '# 日志\n\n档位: T2（散文，不是头块）\n' > "$P/tasks/2026-01-26-t/journal.md"
wip_commit "$P"
( cd "$P" && printf 'echo a\n' > src/a.sh && git add src/a.sh )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
not "review.md" "$out" "journal 里的档位散文不触发审查（它不是档位来源）"

echo "== G-norm: 归一化（控制字符 / 未列出的格式字符 / locale）=="
P="$TMP/nm1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
printf 'const a = "[DE\001BUG-1]";\n' > "$P/src/soh-in.js"
printf 'const b = "[DEBUG\001-2]";\n' > "$P/src/soh-after.js"
printf 'const c = "[DEBU\335\234G-3]";\n' > "$P/src/u061c.js"
printf 'const d = "[DEBUG\343\200\200-4]";\n' > "$P/src/ideosp.js"
out="$(staged_run "$P")"
has "soh-in.js" "$out" "ASCII 控制字符插在 DEBUG 内部要拦"
has "soh-after.js" "$out" "控制字符插在连字符前要拦"
has "u061c.js" "$out" "未列出的 Unicode 格式字符（U+061C）要拦"
has "ideosp.js" "$out" "全角空格当连字符前的空白也要拦"
# LC_ALL=C 下行为一致（CI 常用 C locale）
( cd "$P" && LC_ALL=C "$B" scripts/check-gates.sh --staged ) | grep -q "u061c.js" \
    && ok "LC_ALL=C 下同样拦（判据不依赖 locale）" || no "LC_ALL=C 下同样拦"

P="$TMP/nm2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
printf 'const x = "[DEBUG-1]";\n' > "$P/x.apk"
printf 'const y = "[DEBUG-2]";\n' > "$P/y.o"
printf 'const z = "[DEBUG-3]";\n' > "$P/z.tar"
out="$(staged_run "$P")"
not "x.apk" "$out" "归档/目标文件后缀（.apk）不参与闸门 B"
not "y.o" "$out" "目标文件后缀（.o）不参与闸门 B"
not "z.tar" "$out" "归档后缀（.tar）不参与闸门 B"

sec "G-adr-fmt: ADR 编号必须是 4 位"
echo "== G-adr-fmt: ADR 编号必须是 4 位 =="
P="$TMP/ad1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/docs/adr"
printf '# 甲\n\nStatus: accepted\n' > "$P/docs/adr/0001-a.md"
printf '# 乙\n\nStatus: accepted\nSupersedes: ADR-00012\n' > "$P/docs/adr/0002-b.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "编号必须是 4 位" "$out" "5 位编号不能被静默截成 4 位"
n="$(printf '%s' "$out" | grep -c '编号必须是 4 位')"
if [ "$n" -le 1 ]; then ok "同一处编号只报一次"; else no "同一处编号只报一次（实际 $n 次）"; fi

sec "G-hookmode: 钩子缺失与可执行位"
echo "== G-hookmode: 钩子缺失与可执行位 =="
P="$TMP/hm1"; new_project "$P" || { echo "建项目失败"; exit 2; }
( cd "$P" && rm -f .githooks/pre-merge-commit )
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
has "有缺失" "$out" "工作区缺 pre-merge-commit 时全量自查要判失败（否则 merge 不经过任何检查）"
if [ "$rc" -eq 1 ]; then ok "缺 merge 钩子时退出码 1"; else no "缺 merge 钩子时退出码 1（实际 ${rc}）"; fi

sec "G-revdel: 删掉裁决单也要拦"
echo "== G-revdel: 删掉裁决单也要拦 =="
P="$TMP/rd1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-24-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-24-t2/plan.md"
review_text > "$P/tasks/2026-01-24-t2/review.md"
wip_commit "$P"
( cd "$P" && git rm -q tasks/2026-01-24-t2/review.md )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "不能删" "$out" "T2 任务把 review.md 删掉的提交要拦"

sec "G-resid: 闸门 B 的残余变体"
echo "== G-resid: 闸门 B 的残余变体 =="
P="$TMP/rs1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/scripts"
# 两个不可见字符同时打断 BUG 与 DEB
printf 'const a = "[DE\342\200\213B\342\200\213UG-1]";\n' > "$P/src/two-zw.js"
# U+180E（蒙古文元音分隔符）
printf 'const b = "[DEBU\341\240\216G-2]";\n' > "$P/src/u180e.js"
# 归档里的标记不该被当成残留（.tar 不在后缀排除表里会把提交永久卡死）
printf 'const x = "[DEBUG-1]";\n' > "$P/a.js"
( cd "$P" && tar cf src/mini.tar a.js && rm -f a.js )
# 带声明的找标记脚本（工具行豁免已废除，声明是唯一出路）
printf '# gate-b: mentions-marker\nenv FOO=1 grep -n .\\[DEBUG- src/two-zw.js\n' > "$P/scripts/clean2.sh"
out="$(staged_run "$P")"
has "two-zw.js" "$out" "两个不可见字符同时打断 BUG/DEB 也要拦"
has "u180e.js" "$out" "U+180E 插在 BUG 里也要拦"
not "mini.tar" "$out" "压缩包里的标记不参与闸门 B（否则提交永远红）"
not "clean2.sh" "$out" "首行声明的 env VAR=1 grep 整文件豁免"

sec "G-union: tier 与相关文件对三个版本取并集"
echo "== G-union: tier 与相关文件对三个版本取并集 =="
P="$TMP/un1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-22-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-22-t2/plan.md"
wip_commit "$P"
# HEAD 是 T2；把索引里的计划降成 T1（相关文件留着），再提交范围内的代码
plan_text T1 > "$P/tasks/2026-01-22-t2/plan.md"
( cd "$P" && printf 'echo a\n' > src/a.sh && git add src/a.sh tasks/2026-01-22-t2/plan.md )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "review.md" "$out" "HEAD 里的 T2 声明不能被索引里的 T1 洗掉"

P="$TMP/un2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-23-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-23-t2/plan.md"
wip_commit "$P"
# 索引里仍是 src/a.sh；工作区把「相关文件」改成 src/b.sh（不 stage），只提交 src/b.sh
subst "$P/tasks/2026-01-23-t2/plan.md" 's|src/a.sh|src/b.sh|g'
( cd "$P" && printf 'echo b\n' > src/b.sh && git add src/b.sh )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "review.md" "$out" "工作区版本的相关文件同样算归属"

sec "G-case: 闸门 B 大小写与 BUG 内部的零宽"
echo "== G-case: 闸门 B 大小写与 BUG 内部的零宽 =="
P="$TMP/ca1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
printf 'const a = "[debug-x]";\n' > "$P/src/lower.js"
printf 'const b = "[DEB\342\200\213UG-x]";\n' > "$P/src/zw-bug.js"
printf 'const c = "[DEBU\342\200\213G-x]";\n' > "$P/src/zw-ug.js"
out="$(staged_run "$P")"
has "lower.js" "$out" "小写 [debug-x] 也要拦（说法是大小写不敏感）"
has "zw-bug.js" "$out" "零宽插在 BUG 内部也要拦"
has "zw-ug.js" "$out" "零宽插在 U/G 之间也要拦"

sec "G-hp: core.hooksPath 的等价写法与钩子缺失"
echo "== G-hp: core.hooksPath 的等价写法与钩子缺失 =="
P="$TMP/hp1"; new_project "$P" || { echo "建项目失败"; exit 2; }
( cd "$P" && git config core.hooksPath .githooks/ )
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
not "core.hooksPath 不是" "$out" "`.githooks/`（尾斜杠）是等价写法，不该提示没装钩子"
if [ "$rc" -eq 0 ]; then ok "尾斜杠写法下全量自查通过"; else no "尾斜杠写法下全量自查通过（实际 ${rc}）"; fi
( cd "$P" && git config core.hooksPath .githooks && git rm -q --cached .githooks/pre-commit )
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
has "有缺失" "$out" "钩子不在索引里要判失败（不只是提示）"
if [ "$rc" -eq 1 ]; then ok "钩子缺失时退出码 1"; else no "钩子缺失时退出码 1（实际 ${rc}）"; fi

sec "G-planonly: 只提交计划不该被 review 拦"
echo "== G-planonly: 只提交计划不该被 review 拦 =="
P="$TMP/po1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-17-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-17-t2/plan.md"
out="$(staged_run "$P")"
not "review.md" "$out" "T2 只提交 plan.md（还没开工）不要求裁决单 —— 否则「先提交计划」这条路被堵死"

# 「开工」的依据也只有 gate 头块：头块宣告结束状态 = 已开工，裁决单躲不掉；
# 头块 status 留空、或只在正文里写结束状态，都还算计划阶段。
printf '<!-- gate\nstatus: DONE\ncommit: abc1234\nrejections: 0\n-->\n\n# 执行日志\n' > "$P/tasks/2026-01-17-t2/journal.md"
out="$(staged_run "$P")"
has "review.md" "$out" "journal 头块宣告 DONE = 已开工，T2 必须有裁决单"

printf '<!-- gate\nstatus:\ncommit:\nrejections: 0\n-->\n\n# 执行日志\n' > "$P/tasks/2026-01-17-t2/journal.md"
out="$(staged_run "$P")"
not "review.md" "$out" "journal 头块 status 留空 = 还没收尾，不要求裁决单"

printf '# 执行日志\n\n## 结束状态\n\n- **结束状态**: `DONE`\n' > "$P/tasks/2026-01-17-t2/journal.md"
out="$(staged_run "$P")"
not "review.md" "$out" "正文里写结束状态不再算开工依据（只读头块）"

sec "G-crlf: 行尾 CR 不能让判定变样（MSYS 会吞，Linux / macOS 不会）"
echo "== G-crlf: 行尾 CR 不能让判定变样 =="
P="$TMP/crlf"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-28-t2"
plan_text T2 > "$P/tasks/2026-01-28-t2/plan.md"
# awk 造 CRLF：macOS 的 sed 不认替换里的 \r，BSD / GNU 都吃 awk 这条路
awk 'BEGIN{ORS="\r\n"}{print}' "$P/tasks/2026-01-28-t2/plan.md" > "$P/tasks/2026-01-28-t2/p.tmp" &&
    mv "$P/tasks/2026-01-28-t2/p.tmp" "$P/tasks/2026-01-28-t2/plan.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "起始行写法不对" "$out" "CRLF 的 plan.md：头块照样认得（行尾 CR 不算多余空白）"
not "档位未声明" "$out" "CRLF 的 plan.md：tier 读得到"
# 开工判定的 grep 也是行首行尾锚定，同样不能被 CR 打断
printf '<!-- gate\r\nstatus: DONE\r\ncommit: abc1234\r\nrejections: 0\r\n-->\r\n\r\n# 执行日志\r\n' > "$P/tasks/2026-01-28-t2/journal.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "review.md" "$out" "CRLF 的 journal 头块 status 照样算开工（T2 要裁决单）"

sec "G-prdopt: prd.md 的 tier 可选，但填了就要合法"
echo "== G-prdopt: prd.md 的 tier 可选，但填了就要合法 =="
P="$TMP/prdopt"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-29-prd"
# 计划阶段的正常形态：prd 先落盘、档位在 Step 3.3 才定，头块里留空
printf '<!-- gate\ntier:\n-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-29-prd/prd.md"
out="$(staged_run "$P")"
not "档位" "$out" "prd.md 头块 tier 留空不报（档位 3.3 才定）"
not "gate 头块" "$out" "prd.md 的空头块本身不是语法错误"
# 填了就按值域判
printf '<!-- gate\ntier: T9\n-->\n\n# 需求\n\n## 验收标准\n\n- 能跑\n' > "$P/tasks/2026-01-29-prd/prd.md"
out="$(staged_run "$P")"
has "取值不对" "$out" "prd.md 头块 tier 写错值要报"

sec "G-walk-form: journal 走查形式检查（新格式）"
echo "== G-walk-form: journal 走查形式检查（新格式） =="
P="$TMP/walk-form"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-02-01-walk"
J="$P/tasks/2026-02-01-walk/journal.md"
run_walk_staged() { ( cd "$P" && git add -A >/dev/null 2>&1 && "$B" scripts/check-gates.sh --staged 2>&1 ); }

journal_text done DONE > "$J"
out="$(run_walk_staged)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "walkthrough: done + 字段齐全 + 结论通过 → 通过"; else no "walkthrough: done + 字段齐全 + 结论通过 → 通过（实际 ${rc}）"; dump_out "$out"; fi

journal_text done DONE nosection > "$J"
out="$(run_walk_staged)"; rc=$?
has "缺「## 用户路径走查」" "$out" "带 walkthrough 键却缺第 12 节 → 报缺节"
[ "$rc" -eq 1 ] && ok "缺节退出码 1" || no "缺节退出码 1（实际 ${rc}）"

journal_text na DONE > "$J"
subst "$J" 's|^- \*\*不适用理由或等价替代\*\*: 无$|- **不适用理由或等价替代**:|'
out="$(run_walk_staged)"; rc=$?
has "不适用理由或等价替代" "$out" "walkthrough: na 但理由为空 → 报错"
[ "$rc" -eq 1 ] && ok "na 空理由退出码 1" || no "na 空理由退出码 1（实际 ${rc}）"

journal_text na DONE > "$J"
subst "$J" 's|^- \*\*不适用理由或等价替代\*\*: 无$|- **不适用理由或等价替代**: 纯文档改动，无运行时入口|'
out="$(run_walk_staged)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "walkthrough: na + 写明理由 → 通过"; else no "walkthrough: na + 写明理由 → 通过（实际 ${rc}）"; dump_out "$out"; fi

journal_text failed DONE > "$J"
subst "$J" 's|^- \*\*卡点\*\*: 无$|- **卡点**: 打开入口后报错，主路径走不通|'
subst "$J" 's|^- \*\*结论\*\*: 通过$|- **结论**: 未通过|'
out="$(run_walk_staged)"; rc=$?
has "不许写 DONE" "$out" "walkthrough: failed + status: DONE → 拦下"
[ "$rc" -eq 1 ] && ok "failed+DONE 退出码 1" || no "failed+DONE 退出码 1（实际 ${rc}）"

journal_text failed DONE_WITH_CONCERNS > "$J"
subst "$J" 's|^- \*\*卡点\*\*: 无$|- **卡点**: 打开入口后报错，主路径走不通|'
subst "$J" 's|^- \*\*结论\*\*: 通过$|- **结论**: 未通过|'
out="$(run_walk_staged)"; rc=$?
has "DONE_WITH_CONCERNS" "$out" "walkthrough: failed + status: DONE_WITH_CONCERNS → 也拦下"
[ "$rc" -eq 1 ] && ok "failed+DONE_WITH_CONCERNS 退出码 1" || no "failed+DONE_WITH_CONCERNS 退出码 1（实际 ${rc}）"

journal_text failed BLOCKED > "$J"
subst "$J" 's|^- \*\*卡点\*\*: 无$|- **卡点**: 打开入口后报错，主路径走不通|'
subst "$J" 's|^- \*\*结论\*\*: 通过$|- **结论**: 未通过|'
out="$(run_walk_staged)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "walkthrough: failed + status: BLOCKED + 卡点/结论齐全 → 通过"; else no "walkthrough: failed + status: BLOCKED → 通过（实际 ${rc}）"; dump_out "$out"; fi

journal_text done DONE > "$J"
subst "$J" 's|^- \*\*证据\*\*:.*$|- **证据**:|'
out="$(run_walk_staged)"; rc=$?
has "「证据」为空" "$out" "walkthrough: done 但证据为空 → 报错"

journal_text bad DONE > "$J"
out="$(run_walk_staged)"; rc=$?
has "取值不对" "$out" "walkthrough 坏值 → 报值域错误"
has "walkthrough: done" "$out" "坏值提示正确写法"
[ "$rc" -eq 1 ] && ok "坏值退出码 1" || no "坏值退出码 1（实际 ${rc}）"

journal_text "" "" > "$J"
out="$(run_walk_staged)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "walkthrough 留空 + status 留空（未收尾）→ 不查收尾字段"; else no "walkthrough 留空 + status 留空 → 通过（实际 ${rc}）"; dump_out "$out"; fi

journal_text "" DONE > "$J"
out="$(run_walk_staged)"; rc=$?
has 'walkthrough:` 没填' "$out" "walkthrough 留空但 status: DONE → 报未填"

journal_text done DONE > "$J"
subst "$J" 's|^- \*\*结论\*\*: 通过$|- **结论**: 未通过|'
out="$(run_walk_staged)"; rc=$?
has "必须是「通过」" "$out" "walkthrough: done 但结论不是通过 → 报结论不一致"

journal_text failed BLOCKED > "$J"
subst "$J" 's|^- \*\*卡点\*\*: 无$|- **卡点**: 打开入口后报错|'
out="$(run_walk_staged)"; rc=$?
has "必须是「未通过」" "$out" "walkthrough: failed 但结论不是未通过 → 报结论不一致"

journal_text done DONE > "$J"
subst "$J" 's|^- \*\*走查打回次数\*\*: 0$|- **走查打回次数**: 一次|'
out="$(run_walk_staged)"; rc=$?
has "十进制整数" "$out" "走查打回次数不是十进制整数 → 报错"

# 模板 <...> 占位符不算已填：只填 status / walkthrough / 结论，其余照模板保留
journal_text done DONE > "$J"
subst "$J" 's|^- \*\*执行者\*\*:.*$|- **执行者**: <T1 实现者 / T2 审查者 / T3 验证者>|'
subst "$J" 's|^  1\. 打开入口.*$|  1. <实际操作 → 实际结果>|'
subst "$J" 's|^- \*\*证据\*\*:.*$|- **证据**: <`tasks/<本任务>/evidence/walkthrough/...` 仓内相对路径>|'
out="$(run_walk_staged)"; rc=$?
has "「执行者」为空" "$out" "walkthrough: done 保留 <...> 执行者占位符 → 报错"
has "「步骤与结果」为空" "$out" "walkthrough: done 保留 <...> 步骤占位符 → 报错"
has "「证据」为空" "$out" "walkthrough: done 保留 <...> 证据占位符 → 报错"
[ "$rc" -eq 1 ] && ok "done 占位符被拦退出码 1" || no "done 占位符被拦退出码 1（实际 ${rc}）"

journal_text na DONE > "$J"
subst "$J" 's|^- \*\*不适用理由或等价替代\*\*:.*$|- **不适用理由或等价替代**: <无 / 理由 / CLI 或 API 等价命令>|'
out="$(run_walk_staged)"; rc=$?
has "「不适用理由或等价替代」为空" "$out" "walkthrough: na 保留 <...> 理由占位符 → 报错"
[ "$rc" -eq 1 ] && ok "na 占位符被拦退出码 1" || no "na 占位符被拦退出码 1（实际 ${rc}）"

# 字段查找限定在「## 用户路径走查」节内：删掉证据行，在别的节写同名标签不能顶替
journal_text done DONE > "$J"
subst "$J" '/^- \*\*证据\*\*:.*$/d'
awk '/^## 遇到的问题$/ { print; print "- **证据**: fake"; next } { print }' "$J" > "$J.tmp" && mv "$J.tmp" "$J"
out="$(run_walk_staged)"; rc=$?
has "「证据」为空" "$out" "走查节删掉证据行 + 其他节同名标签 → 仍报错"
[ "$rc" -eq 1 ] && ok "跨节同名标签被拦退出码 1" || no "跨节同名标签被拦退出码 1（实际 ${rc}）"

journal_text failed BLOCKED > "$J"
subst "$J" 's|^- \*\*结论\*\*: 通过$|- **结论**: 未通过|'
out="$(run_walk_staged)"; rc=$?
has "「卡点」为空" "$out" "walkthrough: failed 但卡点为空 → 报错"

sec "G-walk-legacy: 旧格式 journal 无 walkthrough 键豁免"
echo "== G-walk-legacy: 旧格式 journal 无 walkthrough 键豁免 =="
P="$TMP/walk-legacy"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-15-old"
J="$P/tasks/2026-01-15-old/journal.md"
journal_text "" DONE legacy > "$J"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"; rc=$?
if [ "$rc" -eq 0 ]; then ok "旧格式 journal --staged 零违规"; else no "旧格式 journal --staged 零违规（实际 ${rc}）"; dump_out "$out"; fi
not "用户路径走查" "$out" "旧格式 --staged 不要求第 12 节"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "旧格式 journal 全量自查零违规"; else no "旧格式 journal 全量自查零违规（实际 ${rc}）"; dump_out "$out"; fi
not "用户路径走查" "$out" "旧格式全量自查不要求第 12 节"
# 旧任务改一下文件：--staged 仍不因缺第 12 节报错
printf '\n- 旧任务改一行\n' >> "$J"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$(run_staged "$P")"; rc=$?
if [ "$rc" -eq 0 ]; then ok "旧任务改动后 --staged 仍零违规"; else no "旧任务改动后 --staged 仍零违规（实际 ${rc}）"; dump_out "$out"; fi
not "用户路径走查" "$out" "旧任务改动后不因缺走查节报错"

sec "G-tpl: 模板拷出来必须能过闸门（模板与判定器不许分叉）"
echo "== G-tpl: 模板拷出来必须能过闸门（模板与判定器不许分叉） =="
# 1) 文本级：模板里的字段行只允许 `- **标签**:` 一种写法。全角冒号、标签后带括注
#    都会被闸门当成「没填」，而拷模板的人不会怀疑模板，于是每个新任务都要手改一次。
bad="$(grep -nE '^[[:space:]]*[-*+][[:space:]]+\*\*[^*]+\*\*([^:]|$)' "$TPL"/tasks/_template/*.md 2>/dev/null)"
if [ -z "$bad" ]; then ok "模板里的字段行只用半角冒号、标签后不带括注"
else no "模板里有非规范字段行：$bad"; fi
# 2) 行为级：按各自的 kind 判一遍，不许出现「写法不对」
for k in plan prd journal slice review; do
    out="$( cd "$REPO" && LC_ALL=C awk -v kind="$k" -v fpath="$k.md" \
            -f templates/scripts/check-gates.awk "templates/tasks/_template/$k.md" 2>&1 )"
    not "写法不对" "$out" "模板 $k.md 自身没有写法违规"
done
out="$( cd "$REPO" && LC_ALL=C awk -v kind=profile -v fpath=profile.md \
        -f templates/scripts/check-gates.awk "templates/docs/project-profile.md" 2>&1 )"
not "写法不对" "$out" "模板 project-profile.md 自身没有写法违规"
not "画像缺键" "$out" "模板 project-profile.md 四键齐全"
# 3) 可移植性：随项目分发的 sh 脚本不许用进程替换。macOS 的 /bin/sh 是 bash 3.2 的
#    POSIX 模式，`< <(cmd)` 会让**整个文件解析失败**（CI macos 实测：闸门一行都跑不到）。
#    这类写法在 Windows / Linux 上完全正常，只有 macOS 会红——所以必须静态挡。
bashish="$(grep -nE '(^|[^<])<\(|(^|[^>])>\(' \
    "$TPL"/scripts/check-gates.sh "$TPL"/.githooks/* 2>/dev/null |
    grep -vE ':[0-9]+:[[:space:]]*#')"
if [ -z "$bashish" ]; then ok "分发的 sh 脚本不用进程替换（POSIX sh 能解析）"
else no "有进程替换，macOS 的 /bin/sh 会解析失败：$bashish"; fi
# 4) 可移植性：awk 的方括号表达式**按字节比较**。多字节字符放进 `[...]` 只匹配它的
#    第一个字节，于是「在中文标点处截断」会从汉字中间切开，留下半个字节序列——
#    Windows CI 实测：`src/我的 文件.js` 被读成 `src/<半个字节>`，归属检查静默失配。
#    必须静态挡：这条在 Linux / macOS 上不红，只有 Git for Windows 的 gawk 才露馅。
mb="$(LC_ALL=C awk '
    /^[ \t]*#/ { next }
    {
        line = $0
        p = index(line, "#")
        if (p > 0) line = substr(line, 1, p - 1)
        while ((i = index(line, "[")) > 0) {
            rest = substr(line, i)
            j = index(rest, "]")
            if (j == 0) break
            seg = substr(rest, 1, j)
            if (seg ~ /[^\001-\177]/) { print FNR ": " seg; break }
            line = substr(rest, j + 1)
        }
    }' "$TPL/scripts/check-gates.awk" 2>/dev/null)"
if [ -z "$mb" ]; then ok "awk 判定器里没有多字节方括号（按字节比会切碎中文）"
else no "awk 判定器把多字节字符放进了方括号：$mb"; fi

sec "G-cmt: 正文里的 <!-- 不许静默吞掉整篇"
echo "== G-cmt: 正文里的 <!-- 不许静默吞掉整篇 =="
P="$TMP/cmt"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-30-cmt"
# 行内代码里提到这个机制是**最自然**的写法（模板自己就这么写），它不能是注释起点
printf '## 目标\n\n- 机器字段搬进 `<!-- gate` 头块。\n\n## 主要提交\n\n- `abc1234`\n\n## 验证结果\n\n| 命令 | 结果 |\n|---|---|\n| cmd | 通过 |\n' > "$P/tasks/2026-01-30-cmt/journal.md"
out="$(staged_run "$P")"
not "缺「## 主要提交」" "$out" "行内出现的「<!-- gate」不吞后文（## 主要提交 仍读得到）"
not "缺「## 验证结果」" "$out" "行内出现的「<!-- gate」不吞后文（## 验证结果 仍读得到）"
# 行首未闭合：只报这一条真因，不连带报十条「缺节」
printf '## 目标\n\n- 说明\n\n<!-- 忘了闭合\n\n## 主要提交\n\n- `abc1234`\n' > "$P/tasks/2026-01-30-cmt/journal.md"
out="$(staged_run "$P")"
has "未闭合的 markdown 注释" "$out" "行首未闭合的注释要报出来"
not "缺「## 主要提交」" "$out" "未闭合注释只报真因，不报「缺 N 节」"

sec "G-hyp: 排序假设按模板的行首标签数（3–5 个）"
echo "== G-hyp: 排序假设按模板的行首标签数（3–5 个） =="
P="$TMP/hyp"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-31-bug"
bugplan_text 3 > "$P/tasks/2026-01-31-bug/plan.md"
out="$(staged_run "$P")"
not "排序假设只有" "$out" "按模板写三条假设就够（标签是「3–5 个排序假设」）"
bugplan_text 2 > "$P/tasks/2026-01-31-bug/plan.md"
out="$(staged_run "$P")"
has "排序假设只有 2 条" "$out" "只写两条要报（标签里的数量范围不被当成已写满）"

sec "G-scope: 审查归属取 HEAD ∪ 索引 ∪ 工作区"
echo "== G-scope: 审查归属取 HEAD ∪ 索引 ∪ 工作区 =="
P="$TMP/su1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-18-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-18-t2/plan.md"
wip_commit "$P"
# 计划从索引里消失、只提交计划范围内的代码
( cd "$P" && git rm -q --cached tasks/2026-01-18-t2/plan.md && printf 'echo a\n' > src/a.sh && git add src/a.sh )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "review.md" "$out" "计划被移出索引后，范围内的代码仍要求裁决单（HEAD 里还有那份计划）"
( cd "$P" && git reset -q && git checkout -- tasks/2026-01-18-t2/plan.md 2>/dev/null )

# 计划只写在工作区、根本没 git add —— 归属照样要生效（这一条以前漏掉：find 扫的是物化树）
P="$TMP/su2"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-19-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-19-t2/plan.md"
( cd "$P" && printf 'echo a\n' > src/a.sh && git add src/a.sh )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "review.md" "$out" "计划没 git add 也要算归属（工作区也是候选来源）"

# 「相关文件」不在 src 下（scripts/）同样要归属
P="$TMP/su3"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-20-t2" "$P/scripts"
plan_text T2 > "$P/tasks/2026-01-20-t2/plan.md"
subst "$P/tasks/2026-01-20-t2/plan.md" 's|src/|scripts/|g'
wip_commit "$P"
# 计划的「相关文件」经上面的 sed 已变成 scripts/a.sh，提交的必须是同一个文件
( cd "$P" && printf '#!/bin/sh\n' > scripts/a.sh && git add scripts/a.sh )
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
has "review.md" "$out" "归属不限 MODULE_ROOT（scripts/ 下的文件同样要审查）"

# 文件名带空格：整行候选也要能匹配上
P="$TMP/su4"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-21-t2" "$P/src"
plan_text T2 > "$P/tasks/2026-01-21-t2/plan.md"
subst "$P/tasks/2026-01-21-t2/plan.md" 's|src/a.sh|src/我的 文件.js|g'
wip_commit "$P"
( cd "$P" && printf 'x\n' > "src/我的 文件.js" && git add "src/我的 文件.js" )
# 前置条件先验一遍：这条断言只有在「文件名确实进了索引」时才有意义。
# Windows CI 上它红过而本地红不了——先把它拆出来，红了就知道是夹具造不出这种
# 文件名，还是闸门真的漏判。
staged_names="$( cd "$P" && git -c core.quotepath=false diff --cached --name-only )"
case "$staged_names" in
    *"我的 文件.js"*) ok "前置：CJK + 空格的文件名进了索引" ;;
    *) no "前置：CJK + 空格的文件名没进索引（后面的断言因此失去意义）"
       dump_out "$staged_names" ;;
esac
# 计划里的「相关文件」也要真的变成新名字，否则归属检查根本看不到它
plan_rel="$( grep -F '我的 文件.js' "$P/tasks/2026-01-21-t2/plan.md" 2>/dev/null )"
if [ -n "$plan_rel" ]; then ok "前置：计划的「相关文件」已改成带空格的名字"
else no "前置：计划里的「相关文件」没被 sed 替换（模式或编码不匹配）"; fi
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"
if ! printf '%s' "$out" | grep -qF 'review.md'; then
    dump_out "$out"
    # 闸门没报这条，两侧候选到底长什么样？只在失败时重跑一次带调试的。
    dump_out "$( cd "$P" && GATE_DEBUG_SCOPE=1 "$B" scripts/check-gates.sh --staged 2>&1 )"
fi
has "review.md" "$out" "带空格的文件名不能因为按空格切词而逃过归属检查"
# 同一条违规不该打印两次
n="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 | grep -c '本次提交的' )"
if [ "$n" -le 1 ]; then ok "同一任务的归属违规只报一次"; else no "同一任务的归属违规只报一次（实际 $n 次）"; fi

echo "== G-env: 模块根缺失与钩子丢失要说出来（只提示，不拦）=="
P="$TMP/genv"; new_project "$P" || { echo "建项目失败"; exit 2; }

# init.sh 会建空 src/，但 git 不跟踪空目录 —— 模拟 clone 之后的样子
rmdir "$P/src" 2>/dev/null || true
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "模块根" "$out" "模块根不存在时给出提示（否则闸门全绿但什么都没查）"
( cd "$P" && "$B" scripts/check-gates.sh >/dev/null 2>&1 ); rc=$?
[ "$rc" -eq 0 ] && ok "模块根提示不影响退出码" || no "模块根提示把退出码变成了 $rc"

mkdir -p "$P/src"
( cd "$P" && git config core.hooksPath other-hooks ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "core.hooksPath" "$out" "钩子目录不是 .githooks 时提示（钩子丢了是静默的）"
( cd "$P" && git config core.hooksPath .githooks ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "core.hooksPath" "$out" "设置正确后不再提示"

sec "G-dcount: 活文档里不许写死 fixture 的断言项数"
echo "== G-dcount: 活文档里不许写死 fixture 的断言项数 =="
P="$TMP/dcount"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src" "$P/tasks/2026-01-22-old"
# 文档里写死项数 → 报（数字每加一条断言就漂一次，钩子里没法核对真实值）
printf '\n先跑 \140bash scripts/fixtures/gate-test.sh\140 —— 187 项。\n' >> "$P/docs/architecture.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
has "写死了 fixture 的断言项数" "$out" "活文档里写死项数要报"
# 只写时长 → 不报
subst "$P/docs/architecture.md" 's/187 项/约 12 分钟/'
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "写死了 fixture 的断言项数" "$out" "只写时长不报"
# 任务目录是快照，不查
printf '\n本次跑了 \140scripts/fixtures/gate-test.sh\140，187 项全过。\n' >> "$P/tasks/2026-01-22-old/journal.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"
not "写死了 fixture 的断言项数" "$out" "任务目录是快照，里面的项数不查"

sec "G-prepush: 推送前补跑全量自查"
echo "== G-prepush: 推送前补跑全量自查（cherry-pick / rebase / am 没有钩子入口）=="
P="$TMP/prepush"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
# 造一条「绕过 pre-commit」的违规：残留调试标记。真实场景里这种提交由
# cherry-pick / rebase / am 带进来，那三条路径不调用任何钩子。
printf 'const x = 1; // [DEBUG-x]\n' > "$P/src/app.js"
wip_commit "$P"
hook="$P/.githooks/pre-push"
local_sha="$( cd "$P" && git rev-parse HEAD )"
# git 通过 stdin 喂 <local ref> <local sha> <remote ref> <remote sha>
out="$( cd "$P" && printf 'refs/heads/main %s refs/heads/main 0000000000000000000000000000000000000000\n' "$local_sha" | sh "$hook" 2>&1 )"
has "推送被拦下" "$out" "有违规时拒绝推送"
( cd "$P" && printf 'refs/heads/main %s refs/heads/main 0000000000000000000000000000000000000000\n' "$local_sha" | sh "$hook" >/dev/null 2>&1 ); rc=$?
[ "$rc" -ne 0 ] && ok "拒绝推送的退出码非零（实际 ${rc}）" || no "有违规时退出码是 0，推送会成功"
# 删远端分支：local sha 全零，没有内容可查
out="$( cd "$P" && printf 'refs/heads/gone 0000000000000000000000000000000000000000 refs/heads/gone %s\n' "$local_sha" | sh "$hook" 2>&1 )"
( cd "$P" && printf 'refs/heads/gone 0000000000000000000000000000000000000000 refs/heads/gone %s\n' "$local_sha" | sh "$hook" >/dev/null 2>&1 ); rc=$?
[ "$rc" -eq 0 ] && ok "删除远端分支时不做检查" || no "删除远端分支被拦下了（退出码 ${rc}）"
# 清掉违规后放行
printf 'const x = 1;\n' > "$P/src/app.js"
wip_commit "$P"
out="$( cd "$P" && printf 'refs/heads/main %s refs/heads/main 0000000000000000000000000000000000000000\n' "$local_sha" | sh "$hook" 2>&1 )"
( cd "$P" && printf 'refs/heads/main %s refs/heads/main 0000000000000000000000000000000000000000\n' "$local_sha" | sh "$hook" >/dev/null 2>&1 ); rc=$?
[ "$rc" -eq 0 ] && ok "干净时放行推送" || no "干净时仍被拦下（退出码 ${rc}）"
# 手工运行（没有 stdin）也要检查，否则行为依赖调用方式
printf 'const y = 1; // [DEBUG-y]\n' > "$P/src/app.js"
wip_commit "$P"
out="$( cd "$P" && sh "$hook" < /dev/null 2>&1 )"
has "推送被拦下" "$out" "手工运行（无 stdin）也会查"
# 钩子被 git 调用时才传 ref：这里确认文件本身可执行（Windows 上 git add 记 100644 会让 clone 后静默跳过）
modes="$( cd "$P" && git ls-files -s .githooks/pre-push | cut -d" " -f1 )"
[ "$modes" = "100755" ] && ok "pre-push 在索引里是可执行文件（100755）" || no "pre-push 在索引里的模式是 ${modes}，clone 后会被静默跳过"

sec "G-abnormal: worker 非超时非零退出即使有输出也算异常"
echo "== G-abnormal: worker 非超时非零退出即使有输出也算异常 =="
P="$TMP/abnormal"; new_project "$P" || { echo "建项目失败"; exit 2; }
awk '
    /^check_gate_b\(\) \{/ {
        print
        print "    printf \"normal progress line\\n\""
        print "    return 7"
        next
    }
    { print }' "$P/scripts/check-gates.sh" > "$P/scripts/check-gates.sh.new"
mv "$P/scripts/check-gates.sh.new" "$P/scripts/check-gates.sh"
chmod +x "$P/scripts/check-gates.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
has "检查项 gate_b 异常退出（退出码 7）" "$out" "worker return 7 且输出非空 → 报异常退出"
has "normal progress line" "$out" "异常 worker 的已有输出仍打印"
[ "$rc" -eq 1 ] && ok "异常退出被拦（rc=1）" || no "异常退出被拦（实际 ${rc}）"

sec "G-arch-incr: 增量架构检查覆盖 MODULE_ROOT 外的声明路径与工作区删除"
echo "== G-arch-incr: 增量架构检查覆盖 MODULE_ROOT 外的声明路径与工作区删除 =="
P="$TMP/arch-incr"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/lib" "$P/src/core"
printf 'module.exports = 1;\n' > "$P/lib/tool.js"
printf 'module.exports = 1;\n' > "$P/src/core/a.js"
cat > "$P/docs/architecture.md" <<'MD'
# 架构说明

## 模块划分

| 模块 | 路径 | 职责 |
|---|---|---|
| core | src/core | 核心逻辑 |
| tool | lib/tool.js | 工具 |
MD
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "arch-incr 基线建立" || { no "arch-incr 基线建立（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"
# 删除 MODULE_ROOT 外、模块表声明的路径
( cd "$P" && git rm -q lib/tool.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "重跑 architecture" "$out" "删除 MODULE_ROOT 外已声明路径触发 architecture 重跑"
has "声明了模块「lib/tool.js」" "$out" "删除 MODULE_ROOT 外已声明路径在增量模式被拦"
[ "$rc" -eq 1 ] && ok "删除 lib/tool.js 增量被拦（rc=1）" || no "删除 lib/tool.js 增量被拦（实际 ${rc}）"
( cd "$P" && git reset -q HEAD -- lib/tool.js && git checkout -- lib/tool.js ) >/dev/null 2>&1
# 工作区未暂存删除也触发（check_architecture 规则 1 读工作区存在性）
printf 'module.exports = 2;\n' > "$P/src/core/a.js"
( cd "$P" && git add src/core/a.js ) >/dev/null 2>&1
rm -f "$P/lib/tool.js"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "重跑 architecture" "$out" "工作区未暂存删除已声明路径触发 architecture 重跑"
has "声明了模块「lib/tool.js」" "$out" "工作区未暂存删除已声明路径在增量模式被拦"
[ "$rc" -eq 1 ] && ok "工作区删除 lib/tool.js 增量被拦（rc=1）" || no "工作区删除 lib/tool.js 增量被拦（实际 ${rc}）"
( cd "$P" && git checkout -- lib/tool.js && git reset -q HEAD -- src/core/a.js && git checkout -- src/core/a.js ) >/dev/null 2>&1

sec "G-r100: 纯重命名跳过 task_files 只放行归档"
echo "== G-r100: 纯重命名跳过 task_files 只放行归档 =="
P="$TMP/r100"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf 'note\n' > "$P/notes.md"
wip_commit "$P"
( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental >/dev/null 2>&1 ) || true
mkdir -p "$P/tasks/2026-02-02-evil"
( cd "$P" && git mv notes.md tasks/2026-02-02-evil/evil.md ) >/dev/null 2>&1
st="$( cd "$P" && git -c core.quotepath=false diff --cached --name-status -M | head -1 )"
case "$st" in R100*) ok "前置：git mv 外部文件成任务目录未知文件名是 R100" ;; *) no "前置：重命名状态不是 R100（实际 ${st}）" ;; esac
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
has "不认识的任务文件名" "$out" "外部文件 R100 移入任务目录未知文件名被拦（--staged）"
[ "$rc" -eq 1 ] && ok "R100 移入任务目录 --staged 被拦（rc=1）" || no "R100 移入任务目录 --staged 被拦（实际 ${rc}）"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "不认识的任务文件名" "$out" "外部文件 R100 移入任务目录未知文件名被拦（增量）"
[ "$rc" -eq 1 ] && ok "R100 移入任务目录增量被拦（rc=1）" || no "R100 移入任务目录增量被拦（实际 ${rc}）"

P="$TMP/r100-arch"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-02-03-old"
printf '# 旧日志\n' > "$P/tasks/2026-02-03-old/journal.md"
wip_commit "$P"
( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental >/dev/null 2>&1 ) || true
mkdir -p "$P/tasks/_archive"
( cd "$P" && git mv tasks/2026-02-03-old tasks/_archive/ ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "归档纯重命名 R100 仍放行（增量）" || { no "归档纯重命名 R100 仍放行（增量，实际 ${rc}）"; dump_out "$out"; }

sec "G-incr-basic: 增量只跑受本次改动影响的检查（违规仍拦）"
echo "== G-incr-basic: 增量只跑受本次改动影响的检查（违规仍拦） =="
P="$TMP/incr-basic"; new_project "$P" || { echo "建项目失败"; exit 2; }
incr_reset_file() { ( cd "$1" && git reset -q HEAD -- "$2" >/dev/null 2>&1; git checkout -- "$2" >/dev/null 2>&1 ); }
incr_rebuild_base() { ( cd "$P" && "$B" scripts/check-gates.sh --staged >/dev/null 2>&1 ); }
mkdir -p "$P/src/core"
printf 'module.exports = 1;\n' > "$P/src/core/a.js"
# 把架构表拆成具体模块 src/core，让新增子目录能被规则 2 抓到。
cat > "$P/docs/architecture.md" <<'MD'
# 架构说明

## 模块划分

| 模块 | 路径 | 职责 |
|---|---|---|
| core | `src/core` | 核心逻辑 |
MD
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "首次增量（无缓存）退回全量建立基线并通过"; else no "首次增量建立基线（实际 ${rc}）"; dump_out "$out"; fi
has "退回全量" "$out" "无缓存时输出说明退回全量"
has "闸门耗时" "$out" "输出含耗时表"
has "skipped" "$out" "耗时表把不跑的项标成 skipped"
wip_commit "$P"

printf 'module.exports = 2;\n' > "$P/src/core/a.js"
( cd "$P" && git add src/core/a.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "缓存有效时改一个源文件增量通过"; else no "改一个源文件增量通过（实际 ${rc}）"; dump_out "$out"; fi
has "增量模式：基线树" "$out" "增量输出打印基线与改动数"
has "重跑 gate_b" "$out" "改动源文件触发 gate_b"
has "重跑 debt" "$out" "改动源文件触发 debt"
has "跳过 links" "$out" "未改活文档跳过 links"
has "跳过 doc_counts" "$out" "未改活文档跳过 doc_counts"
has "跳过 adr" "$out" "未改 ADR 跳过 adr"
has "skipped（活文档与文件集合未变" "$out" "耗时表列出 links 跳过原因"
wip_commit "$P"

printf 'module.exports = 3; // [DEBUG-inc]\n' > "$P/src/core/a.js"
( cd "$P" && git add src/core/a.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "增量模式改动文件里的 [DEBUG-] 仍被拦（rc=1）"; else no "增量模式 DEBUG 拦截（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 gate_b" "$out" "增量扫描本次改动路径"
has "DEBUG-inc" "$out" "报出本次改动文件里的调试残留"
incr_reset_file "$P" src/core/a.js

printf '\n参见 \140docs/nowhere.md\140\n' >> "$P/README.md"
( cd "$P" && git add README.md ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "改文档断链在增量模式仍被拦（rc=1）"; else no "增量模式断链拦截（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 links" "$out" "活文档变化触发 links 重跑"
has "docs/nowhere.md" "$out" "报出断链目标"
incr_reset_file "$P" README.md

mkdir -p "$P/src/newmod"
printf 'module.exports = 9;\n' > "$P/src/newmod/b.js"
( cd "$P" && git add src/newmod/b.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "新增未声明模块目录在增量模式仍被架构检查拦（rc=1）"; else no "增量模式架构检查拦截（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 architecture" "$out" "模块根新增文件触发 architecture 重跑"
has "src/newmod" "$out" "报出未声明模块目录"
( cd "$P" && git reset -q HEAD -- src/newmod/b.js >/dev/null 2>&1 ); rm -rf "$P/src/newmod"

# T2 任务计划改完后，增量改代码命中相关文件仍要被 review_by_scope 拦
mkdir -p "$P/tasks/2026-04-01-t2"
plan_text T2 | sed 's|src/a\.sh|src/core/a.js|g' > "$P/tasks/2026-04-01-t2/plan.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "提交 T2 计划（无代码改动）通过" || { no "提交 T2 计划通过（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"
printf 'module.exports = 4;\n' > "$P/src/core/a.js"
( cd "$P" && git add src/core/a.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "T2 计划后改相关代码在增量模式仍被 review_by_scope 拦（rc=1）"; else no "T2 scope 增量拦截（实际 ${rc}）"; dump_out "$out"; fi
has "2026-04-01-t2" "$out" "报出缺裁决单的 T2 任务"
has "还没有非空的 review.md" "$out" "报出缺 review 的原因"

sec "G-incr-invalidate: 缓存失效逐条"
echo "== G-incr-invalidate: 缓存失效逐条 =="
P="$TMP/incr-invalidate"; new_project "$P" || { echo "建项目失败"; exit 2; }
incr_rebuild_base_i() { ( cd "$P" && "$B" scripts/check-gates.sh --staged >/dev/null 2>&1 ); }
mkdir -p "$P/docs"
printf '# ref\n' > "$P/docs/ref.md"
printf '\n参见 \140docs/ref.md\140\n' >> "$P/README.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "建立初始缓存基线" || { no "建立初始缓存基线（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"
MAIN_BR="$( cd "$P" && git rev-parse --abbrev-ref HEAD )"

# 切到另一个提交（树不同）→ 退回全量
( cd "$P" && git checkout -q -b incr-side HEAD~1 ) >/dev/null 2>&1
( cd "$P" && mkdir -p src && printf 'x\n' > src/side.js && git add src/side.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "退回全量" "$out" "切换提交后缓存失效退回全量"
has "HEAD 树与基线树不一致" "$out" "说明基线树不一致原因"
( cd "$P" && git reset -q --hard "$MAIN_BR" >/dev/null 2>&1 && git checkout -q "$MAIN_BR" >/dev/null 2>&1 )
incr_rebuild_base_i

# 改 gate.conf 并暂存 → gate_fp 变化
sed 's/^limit\.gate_b=30$/limit.gate_b=31/' "$P/gate.conf" > "$P/gate.conf.tmp" && mv "$P/gate.conf.tmp" "$P/gate.conf"
( cd "$P" && git add gate.conf ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "退回全量" "$out" "改 gate.conf 后缓存失效退回全量"
has "gate_fp 不一致" "$out" "说明 gate_fp 变化原因"
incr_reset_file "$P" gate.conf
incr_rebuild_base_i

# 改闸门脚本 → gate_fp 变化
printf '\n# incr test comment\n' >> "$P/scripts/check-gates.sh"
( cd "$P" && git add scripts/check-gates.sh ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "退回全量" "$out" "改 check-gates.sh 后缓存失效退回全量"
has "gate_fp 不一致" "$out" "说明脚本变化使 gate_fp 失效"
incr_reset_file "$P" scripts/check-gates.sh
incr_rebuild_base_i

# 删除被文档引用的文件 → links 重跑并报断链
( cd "$P" && git rm -q docs/ref.md ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "删除被引用文件后增量模式报断链（rc=1）"; else no "删除被引用文件报断链（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 links" "$out" "删除文件触发 links 重跑"
has "docs/ref.md" "$out" "报出缺失的被引用文件"
( cd "$P" && git reset -q HEAD -- docs/ref.md >/dev/null 2>&1 && git checkout -- docs/ref.md >/dev/null 2>&1 )

# 重命名被引用文件 → links 重跑
( cd "$P" && git mv docs/ref.md docs/renamed.md ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "重命名被引用文件后增量模式报断链（rc=1）"; else no "重命名被引用文件报断链（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 links" "$out" "重命名触发 links 重跑"
( cd "$P" && git reset -q HEAD -- docs/ref.md docs/renamed.md >/dev/null 2>&1 && git checkout -- docs/ref.md >/dev/null 2>&1 ); rm -f "$P/docs/renamed.md"

# 缓存 meta 写坏 → 退回全量并能发现违规
mkdir -p "$P/src"
printf 'y\n' > "$P/src/x.js"
( cd "$P" && git add src/x.js ) >/dev/null 2>&1
printf 'garbage\n' > "$P/.git/gate-cache/meta"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "缓存 meta 损坏后退回全量并正常通过"; else no "缓存 meta 损坏后退回全量（实际 ${rc}）"; dump_out "$out"; fi
has "退回全量" "$out" "meta 损坏说明退回全量"
has "缓存元数据损坏" "$out" "报出缓存元数据损坏"
wip_commit "$P"

# scope.cache 损坏 → 只重建范围表
printf 'y2\n' > "$P/src/x.js"
( cd "$P" && git add src/x.js ) >/dev/null 2>&1
printf 'bad scope\n' > "$P/.git/gate-cache/scope.cache"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "scope.cache 损坏时重建范围表并通过"; else no "scope.cache 损坏重建（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 review_by_scope（范围缓存缺失或损坏" "$out" "scope 缓存损坏触发完整重建"
wip_commit "$P"

# scale.cache 损坏 → 精确重算规模
printf 'y3\n' > "$P/src/x.js"
( cd "$P" && git add src/x.js ) >/dev/null 2>&1
printf 'bad scale\n' > "$P/.git/gate-cache/scale.cache"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "scale.cache 损坏时精确计算并通过"; else no "scale.cache 损坏精确计算（实际 ${rc}）"; dump_out "$out"; fi
has "重跑 scale（规模缓存缺失或损坏" "$out" "scale 缓存损坏触发精算"
wip_commit "$P"

# 失败不更新基线：带违规的增量拦截后，修好再提交仍按有效缓存增量跑
meta_before="$(cat "$P/.git/gate-cache/meta")"
printf 'y4; // [DEBUG-base]\n' > "$P/src/x.js"
( cd "$P" && git add src/x.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
if [ "$rc" -eq 1 ]; then ok "带违规的增量仍被拦（rc=1）"; else no "带违规增量拦截（实际 ${rc}）"; dump_out "$out"; fi
[ "$(cat "$P/.git/gate-cache/meta")" = "$meta_before" ] && ok "失败不更新 baseline_tree 缓存" || no "失败却更新了缓存"
printf 'y5\n' > "$P/src/x.js"
( cd "$P" && git add src/x.js ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "失败修正后增量通过" || { no "失败修正后增量通过（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"

# .gitignore / .gitattributes 变更触发 gate_b/debt/links/architecture
printf 'ignored/\n' >> "$P/.gitignore"
( cd "$P" && git add .gitignore ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok ".gitignore 变更后增量通过" || { no ".gitignore 变更后增量通过（实际 ${rc}）"; dump_out "$out"; }
has "重跑 gate_b（.gitignore/.gitattributes" "$out" ".gitignore 变更触发 gate_b 重跑"
has "重跑 debt（.gitignore/.gitattributes" "$out" ".gitignore 变更触发 debt 重跑"
has "重跑 links（.gitignore/.gitattributes" "$out" ".gitignore 变更触发 links 重跑"
has "重跑 architecture（.gitignore/.gitattributes" "$out" ".gitignore 变更触发 architecture 重跑"
incr_reset_file "$P" .gitignore
incr_rebuild_base_i

# MODULE_ROOT 环境值纳入 gate_fp
out="$( cd "$P" && MODULE_ROOT=lib "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
has "退回全量" "$out" "MODULE_ROOT 变化使缓存失效退回全量"
has "gate_fp 不一致" "$out" "MODULE_ROOT 参与 gate_fp"

sec "G-timeout: 超时、总预算、进程组清理与配置错误"
echo "== G-timeout: 超时、总预算、进程组清理与配置错误 =="
P="$TMP/timeout"; new_project "$P" || { echo "建项目失败"; exit 2; }
MARK="$TMP/timeout-child.pid"
awk -v mk="$MARK" '
    /^check_gate_b\(\) \{/ {
        print
        printf "    sleep 30 & echo $! > \"%s\"; sleep 30\n", mk
        next
    }
    { print }' "$P/scripts/check-gates.sh" > "$P/scripts/check-gates.sh.new"
mv "$P/scripts/check-gates.sh.new" "$P/scripts/check-gates.sh"
chmod +x "$P/scripts/check-gates.sh"
printf 'limit.gate_b=1\nlimit.total=60\n' > "$P/gate.conf"
( cd "$P" && git add -A ) >/dev/null 2>&1
rm -f "$MARK"
t0=$SECONDS
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
dt=$((SECONDS - t0))
if [ "$rc" -eq 3 ]; then ok "单项超时退出码 3"; else no "单项超时退出码 3（实际 ${rc}）"; dump_out "$out"; fi
has "检查超时" "$out" "超时输出含检查超时"
has "gate_b" "$out" "超时输出指明哪一项"
has "上限 1s" "$out" "超时输出含上限"
has "gate.conf: limit.gate_b" "$out" "超时输出含配置来源"
[ "$dt" -le 8 ] && ok "超时在上限附近停止（${dt}s，不是 sleep 30）" || no "超时耗时过长（${dt}s）"
if [ -f "$MARK" ]; then
    pid="$(cat "$MARK")"
    sleep 0.3
    if kill -0 "$pid" 2>/dev/null; then no "超时后后台子进程仍存活（PID ${pid}）"; kill -9 "$pid" 2>/dev/null; else ok "超时后整个进程组的后台子进程已清理"; fi
else
    no "注入的后台子进程没写出 PID（注入没执行？）"
fi

# 总预算
printf 'limit.total=2\nlimit.gate_b=30\nlimit.debt=30\n' > "$P/gate.conf"
( cd "$P" && git add gate.conf ) >/dev/null 2>&1
rm -f "$MARK"
t0=$SECONDS
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
dt=$((SECONDS - t0))
if [ "$rc" -eq 3 ]; then ok "总预算耗尽退出码 3"; else no "总预算耗尽退出码 3（实际 ${rc}）"; dump_out "$out"; fi
has "总预算" "$out" "总预算超时输出说明总预算"
has "limit.total" "$out" "总预算超时输出含配置来源"
[ "$dt" -le 10 ] && ok "总预算按预算附近停止（${dt}s）" || no "总预算停止过慢（${dt}s）"
if [ -f "$MARK" ]; then
    pid="$(cat "$MARK")"
    sleep 0.3
    if kill -0 "$pid" 2>/dev/null; then no "总预算超时后后台子进程仍存活（PID ${pid}）"; kill -9 "$pid" 2>/dev/null; else ok "总预算超时后进程组后台子进程已清理"; fi
else
    no "总预算用例的后台子进程没写出 PID"
fi

# 非法配置一律 exit 2
for bad in 'limit.gate_b=0' 'limit.gate_b=abc' 'limit.nope=5' $'limit.gate_b=1\nlimit.gate_b=2'; do
    printf '%s\n' "$bad" > "$P/gate.conf"
    ( cd "$P" && git add gate.conf ) >/dev/null 2>&1
    out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
    if [ "$rc" -eq 2 ]; then ok "非法配置 exit 2（$(printf '%s' "$bad" | tr '\n' ' ')）"; else no "非法配置应 exit 2（实际 ${rc}）：$(printf '%s' "$bad" | tr '\n' ' ')"; fi
    has "配置错误" "$out" "非法配置输出含配置错误"
done

# 删除 gate.conf：用内置默认正常通过（恢复未注入的脚本）
cp "$TPL/scripts/check-gates.sh" "$P/scripts/check-gates.sh"
seed_sensitive_task "$P" scripts/check-gates.sh gate.conf
( cd "$P" && git add -A && git rm -q --cached gate.conf >/dev/null 2>&1 || true ) >/dev/null 2>&1
rm -f "$P/gate.conf"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "删除 gate.conf 后用内置默认正常通过"; else no "删除 gate.conf 后通过（实际 ${rc}）"; dump_out "$out"; fi
has "prepare" "$out" "无 gate.conf 耗时表仍列出检查项"
has "/ 60s" "$out" "无 gate.conf 时 prepare 使用内置默认 60s"

sec "G-prep-timeout: prepare 超时 exit 3（与物化失败 exit 2 区分）"
echo "== G-prep-timeout: prepare 超时 exit 3（与物化失败 exit 2 区分）=="
P="$TMP/prep-timeout"; new_project "$P" || { echo "建项目失败"; exit 2; }
awk '
    /^prepare_index\(\) \{/ { print; print "    sleep 20"; next }
    { print }' "$P/scripts/check-gates.sh" > "$P/scripts/check-gates.sh.new"
mv "$P/scripts/check-gates.sh.new" "$P/scripts/check-gates.sh"
chmod +x "$P/scripts/check-gates.sh"
printf 'limit.prepare=1\nlimit.total=60\n' > "$P/gate.conf"
( cd "$P" && git add -A ) >/dev/null 2>&1
t0=$SECONDS
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
dt=$((SECONDS - t0))
if [ "$rc" -eq 3 ]; then ok "prepare 超时退出码 3"; else no "prepare 超时退出码 3（实际 ${rc}）"; dump_out "$out"; fi
has "检查超时" "$out" "prepare 超时输出含检查超时"
has "prepare" "$out" "prepare 超时输出指明 prepare"
has "上限 1s" "$out" "prepare 超时输出含上限"
has "gate.conf: limit.prepare" "$out" "prepare 超时输出含配置来源"
not "无法可信地物化" "$out" "prepare 超时不被当成物化失败（后者 exit 2）"
[ "$dt" -le 8 ] && ok "prepare 超时在上限附近停止（${dt}s）" || no "prepare 超时耗时过长（${dt}s）"

sec "G-viol-timeout: 违规+超时同时发生取 exit 3 且分别列明"
echo "== G-viol-timeout: 违规+超时同时发生取 exit 3 且分别列明 =="
P="$TMP/viol-timeout"; new_project "$P" || { echo "建项目失败"; exit 2; }
awk '
    /^check_debt\(\) \{/ {
        print
        print "    printf \"  [x] 注入违规行\\n\" >&2"
        print "    sleep 30"
        next
    }
    { print }' "$P/scripts/check-gates.sh" > "$P/scripts/check-gates.sh.new"
mv "$P/scripts/check-gates.sh.new" "$P/scripts/check-gates.sh"
chmod +x "$P/scripts/check-gates.sh"
printf 'limit.debt=1\nlimit.total=60\n' > "$P/gate.conf"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 3 ]; then ok "违规+超时同时发生退出码 3"; else no "违规+超时同时发生退出码 3（实际 ${rc}）"; dump_out "$out"; fi
has "注入违规行" "$out" "违规+超时同时发生仍列出违规内容"
has "闸门检查失败" "$out" "违规+超时同时发生列出失败汇总"
has "检查超时" "$out" "违规+超时同时发生列出超时"
has "debt" "$out" "违规+超时同时发生指明超时项 debt"
has "本次提交没查完" "$out" "违规+超时同时发生写明没查完按拦截处理"

sec "G-conf-index: --staged 读索引里的 gate.conf"
echo "== G-conf-index: --staged 读索引里的 gate.conf =="
P="$TMP/conf-index"; new_project "$P" || { echo "建项目失败"; exit 2; }
# 工作区改成非法，索引仍是合法默认：--staged 应通过，全量应 exit 2
printf 'limit.gate_b=0\n' > "$P/gate.conf"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "--staged 读索引 gate.conf（未暂存配置改动不生效）"; else no "--staged 应读索引 gate.conf（实际 ${rc}）"; dump_out "$out"; fi
not "配置错误" "$out" "--staged 不读工作区的非法配置"
out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
if [ "$rc" -eq 2 ]; then ok "全量自查读工作区 gate.conf（非法值 exit 2）"; else no "全量应读工作区 gate.conf（实际 ${rc}）"; dump_out "$out"; fi
has "配置错误" "$out" "全量报告配置错误"
# 暂存非法配置、工作区改回合法：--staged 仍读索引，应 exit 2
( cd "$P" && git add gate.conf ) >/dev/null 2>&1
printf 'limit.gate_b=30\n' > "$P/gate.conf"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 2 ]; then ok "--staged 读已暂存的非法 gate.conf（exit 2）"; else no "--staged 应读已暂存非法配置（实际 ${rc}）"; dump_out "$out"; fi
has "配置错误" "$out" "--staged 报告已暂存配置错误"

sec "G-scale-up: 规模上界递增到 4 时精确复核"
echo "== G-scale-up: 规模上界递增到 4 时精确复核 =="
P="$TMP/scale-up"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-05-01-sz" "$P/src"
plan_text T1 > "$P/tasks/2026-05-01-sz/plan.md"
wip_commit "$P"                    # 先让 plan.md 进历史，规模缓存才有基准提交可记
printf 'echo 1\n' > "$P/src/a.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "scale-up 基线建立" || { no "scale-up 基线建立（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"
i=1
while [ "$i" -le 3 ]; do
    printf 'echo %s\n' "$((i + 1))" > "$P/src/a.sh"
    ( cd "$P" && git add src/a.sh ) >/dev/null 2>&1
    out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
    if [ "$i" -lt 3 ]; then
        [ "$rc" -eq 0 ] && ok "第 $i 次修改仅累加上界通过" || { no "第 $i 次修改应通过（实际 ${rc}）"; dump_out "$out"; }
        has "增量缓存上界 < 4" "$out" "上界 < 4 时跳过 scale 并记录原因"
    else
        [ "$rc" -eq 0 ] && ok "上界到 4 精确复核后通过" || { no "上界到 4 精确复核后通过（实际 ${rc}）"; dump_out "$out"; }
        has "累计上界达到 4，精确复核" "$out" "上界到 4 触发精确复核"
        has "重跑 scale（累计上界达到 4" "$out" "输出精确复核原因"
    fi
    wip_commit "$P"
    i=$((i + 1))
done

sec "G-scope-dirty: 任务子树变脏时重建范围表"
echo "== G-scope-dirty: 任务子树变脏时重建范围表 =="
P="$TMP/scope-dirty"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-06-01-t1" "$P/src"
plan_text T1 > "$P/tasks/2026-06-01-t1/plan.md"
printf 'echo 1\n' > "$P/src/a.sh"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "scope-dirty 基线建立" || { no "scope-dirty 基线建立（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"
printf 'echo 2\n' > "$P/src/a.sh"
( cd "$P" && git add src/a.sh ) >/dev/null 2>&1
printf 'dirty\n' > "$P/tasks/2026-06-01-t1/scratch.md"
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "任务子树变脏时范围表重建后通过" || { no "任务子树变脏时范围表重建（实际 ${rc}）"; dump_out "$out"; }
has "重跑 review_by_scope（任务子树或工作区 tasks 变化，重建范围表）" "$out" "任务子树变脏触发范围表重建"

sec "G-timeout-warn: 80% 提示且不自动改 gate.conf"
echo "== G-timeout-warn: 80% 提示且不自动改 gate.conf =="
P="$TMP/timeout-warn"; new_project "$P" || { echo "建项目失败"; exit 2; }
# 上限 6s、sleep 5s：BSD date 只有整秒精度时取下整后仍至少 5/6 ≈ 83%（≥80%），
# 并留 1s 余量给进程启动/慢环境，避免 3.2s/4s 时整秒取整成 3s（75%）漏提示。
awk '
    /^check_gate_b\(\) \{/ { print; print "    sleep 5"; next }
    { print }' "$P/scripts/check-gates.sh" > "$P/scripts/check-gates.sh.new"
mv "$P/scripts/check-gates.sh.new" "$P/scripts/check-gates.sh"
chmod +x "$P/scripts/check-gates.sh"
printf 'limit.gate_b=6\n' > "$P/gate.conf"
cp "$P/gate.conf" "$TMP/warn-gate.before"
seed_sensitive_task "$P" scripts/check-gates.sh gate.conf
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
if [ "$rc" -eq 0 ]; then ok "达到 80% 但未超时仍返回 0"; else no "80% 用例未超时应返回 0（实际 ${rc}）"; dump_out "$out"; fi
has "已达 80%" "$out" "输出 80% 提示"
has "上限 6s" "$out" "输出配置里的上限（6s）"
cmp -s "$P/gate.conf" "$TMP/warn-gate.before" && ok "80% 提示后 gate.conf 未被改写" || no "gate.conf 被自动改写"
has "闸门不会自动调高" "$out" "提示里写明不会自动调高"

sec "G-merge-full: pre-merge 走全量、pre-commit 默认增量、pre-push 全量"
echo "== G-merge-full: pre-merge 走全量、pre-commit 默认增量、pre-push 全量 =="
P="$TMP/merge-full"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src"
printf 'a = 1;\n' > "$P/src/a.js"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged --incremental 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "merge-full 基线增量建立" || { no "merge-full 基线建立（实际 ${rc}）"; dump_out "$out"; }
wip_commit "$P"
printf 'a = 2;\n' > "$P/src/a.js"
( cd "$P" && git add src/a.js ) >/dev/null 2>&1
out="$( cd "$P" && sh .githooks/pre-commit 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "pre-commit 默认走增量并通过" || { no "pre-commit 默认增量（实际 ${rc}）"; dump_out "$out"; }
has "运行模式：--staged --incremental" "$out" "pre-commit 默认传 --staged --incremental"
has "跳过 links" "$out" "pre-commit 增量跳过未改项"
out="$( cd "$P" && sh .githooks/pre-merge-commit 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "pre-merge-commit 走全量并通过" || { no "pre-merge-commit 全量（实际 ${rc}）"; dump_out "$out"; }
has "运行模式：--staged（全量）" "$out" "pre-merge-commit 调用 pre-commit --full 走全量 staged"
not "运行模式：--staged --incremental" "$out" "pre-merge 不走增量"
not "跳过 links" "$out" "pre-merge 全量检查 links（不跳过）"
not "跳过 doc_counts" "$out" "pre-merge 全量检查 doc_counts（不跳过）"

# 缓存存在时 pre-push 仍全量检查工作区（未改动文件里的违规也抓）
printf 'const bad = 1; // [DEBUG-push]\n' > "$P/src/a.js"
out="$( cd "$P" && sh .githooks/pre-push < /dev/null 2>&1 )"; rc=$?
if [ "$rc" -ne 0 ]; then ok "pre-push 全量抓到未改动文件（未暂存）里的违规"; else no "pre-push 应拦截（实际 ${rc}）"; dump_out "$out"; fi
has "运行模式：全量自查" "$out" "pre-push 走全量工作区模式"
has "DEBUG-push" "$out" "pre-push 报出工作区违规"
not "增量模式" "$out" "pre-push 不走增量"
printf 'a = 1;\n' > "$P/src/a.js"

# ---------------------------------------------------------------- 中文 + 空格的工作目录

echo "== G-cwd: 中文与空格的工作目录 =="
# CI 的临时目录永远是 ASCII 的。中文用户名、带空格的目录（`我的 项目`）是真实存在的，
# 而 awk / git / find 在这些路径上失败的方式往往不是报错，是静默跳过。
CJ="$TMP/中文 目录"
mkdir -p "$CJ"
if ( cd "$CJ" && "$B" "$INIT" cjk-proj >/dev/null 2>&1 ); then
    ok "在中文+空格目录里生成项目"
    CJP="$CJ/cjk-proj"
    out="$( cd "$CJP" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
    if [ "$rc" -eq 0 ]; then ok "该路径下闸门能跑"; else no "该路径下闸门能跑（退出码 ${rc}）"; dump_out "$out"; fi
    # 钩子是文档里的下一步（git add . && git commit）：第一次提交就要能过，
    # 而且是在这个路径下通过 core.hooksPath 起的子进程跑。
    if ( cd "$CJP" && git add -A >/dev/null 2>&1 &&
         git -c user.email=t@t -c user.name=t commit -qm init >/dev/null 2>&1 ); then
        ok "该路径下第一次提交能过钩子"
    else
        no "该路径下第一次提交能过钩子"
    fi
else
    no "在中文+空格目录里生成项目"
fi

# ---------------------------------------------------------------- 十条改进（双轴 / 映射表 / 置信度 / 下一步 / 阻塞取消 / rev / 切片范围 / worktree）

new_plan_text() {
    local tier="${1:-T2}" td="${2:-delivered}" tv="${3:-end_to_end}" conf="${4:-plausible}" rev="${5:-1}"
    local record="${6:-- 无}"
    local mapping="${7:-| 功能可用 | bash scripts/check-gates.sh | 命令 |}"
    local weakest="${8-假设接口可用，猜错代价是改接口层}"
    local evidence="${9-}"
    local step1="${10-改 a}"
    printf '<!-- gate\ntier: %s\ntype: feat\ntarget_delivery: %s\ntarget_verification: %s\nconfidence: %s\nrev: %s\nverification_budget: yes\n-->\n\n' \
        "$tier" "$td" "$tv" "$conf" "$rev"
    printf '# 实施计划\n\n## 任务概要\n\n'
    printf -- '- **目标**: 做一个功能\n- **相关文件**:\n  - src/a.sh\n- **验证命令**: `bash scripts/check-gates.sh`\n'
    printf -- '- **最弱假设**: %s\n- **置信度证据**: %s\n\n' "$weakest" "$evidence"
    if [ "$tier" = "T3" ]; then
        printf '## 验证预算\n\n- **预估全量时长**: 12 分钟\n- **并行方式**: 4 路分片\n- **时间上限**: 20 分钟\n- **T3 选档理由**: 跨模块改动需要全量回归\n\n'
    elif [ "$tier" = "T2" ]; then
        printf '## 验证预算\n\n- **预估全量时长**: 8 分钟\n- **并行方式**: 4 路分片\n- **时间上限**: 15 分钟\n- **T3 选档理由**: 不适用\n\n'
    else
        printf '## 验证预算\n\n- **预估全量时长**: 不适用\n- **并行方式**: 不适用\n- **时间上限**: 不适用\n- **T3 选档理由**: 不适用\n\n'
    fi
    printf '## 步骤\n\n| # | 步骤 | 文件范围 | 风险 | 验证 |\n|---|---|---|---|---|\n| 1 | %s | src/a.sh | 低 | 跑闸门 |\n\n' "$step1"
    printf '## 验收-证据映射表\n\n| 验收条目 | 证据方式 | 类型 |\n|---|---|---|\n%s\n\n' "$mapping"
    printf '## 测试 Seam\n\n## 用户路径走查\n\n- **执行者**: T2 审查者走\n- **用户入口**: README\n- **主要路径与预期**:\n  1. 打开 → 看到\n- **不适用理由或等价替代**: 无\n\n'
    printf '## 修订记录\n\n%s\n\n' "$record"
    printf '## 预估 diff 范围\n\n- 新增文件: 无\n- 修改文件: src/a.sh\n- 删除文件: 无\n\n## 确认\n\n- [x] 已确认\n'
}

new_journal_text() {
    local status="${1:-DONE}" del="${2:-delivered}" ver="${3:-end_to_end}" wt="${4:-done}" br="${5:-}" rev="${6:-1}"
    printf '<!-- gate\nstatus: %s\ncommit: abc1234\nrejections: 0\nwalkthrough: %s\ndelivery: %s\nverification: %s\nblocked_reason: %s\nverification_record: yes\n-->\n\n' \
        "$status" "$wt" "$del" "$ver" "$br"
    cat <<'MD'
# 执行日志

## 目标

- 做功能

## 主要提交

- abc1234

## 改动文件清单

| 文件 | 改动 |
|---|---|
| `src/a.sh` | 新增 |

## 验证结果

| 命令 | 结果 |
|---|---|
| `bash scripts/check-gates.sh` | 通过 |

## 用户路径走查

- **执行者**: T2 审查者
- **步骤与结果**:
  1. 打开入口 → 看到结果
- **证据**: `tasks/2026-01-01-t2/evidence/walkthrough/run.txt`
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

MD
    printf -- '- **计划收尾 rev**: %s\n- **低于目标原因**: 无\n- **worktree 清理**: 无并行切片\n恢复条件:\n' "$rev"
}

# 条件层 plan（新格式，带 conditional_process 与三段 / 并行评估；全部合法默认）。
cond_plan_text() {
    local tier="${1:-T2}"
    printf '<!-- gate\ntier: %s\ntype: feat\ntarget_delivery: delivered\ntarget_verification: end_to_end\nconfidence: plausible\nrev: 1\nverification_budget: yes\nconditional_process: yes\n-->\n\n' "$tier"
    cat <<'MD'
# 实施计划

## 任务概要

- **目标**: 加一个纯函数
- **相关文件**:
  - src/a.js
- **验证命令**: `bash scripts/check-gates.sh`
- **最弱假设**: 函数输入不变，猜错代价是补参数校验
- **置信度证据**: 无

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

# 条件层 journal（新格式，带四节且全部合法默认；状态 DONE）。
cond_journal_text() {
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

write_slice() { # file status delivery verification deps paths_block [worktree] [branch] [cancel]
    local f="$1" st="$2" del="$3" ver="$4" deps="$5" paths="$6" wtree="${7:-}" branch="${8:-}" cancel="${9:-}"
    cat > "$f" <<MD
<!-- gate
type: slice
tier: T2
status: $st
commit: abc1234
delivery: $del
verification: $ver
-->

# 切片

## 切片必填

- **优先级**: P0
- **完成后可以看到什么**: 页面上看到
- **完成标准**: 命令退出 0
- **文件范围**:
$paths
- **被谁挡**: $deps
- **worktree**: $wtree
- **分支**: $branch
- **取消原因**: $cancel

## 不做什么

- 无

## 确认

- [x] 已确认
MD
}

set_next_steps() { # file text
    REPL="$2" awk '
        BEGIN { n = split(ENVIRON["REPL"], A, "\n") }
        /^## 下一步$/ { print; print ""; for (i = 1; i <= n; i++) print A[i]; skipping = 1; next }
        skipping && /^## 雾区变化$/ { skipping = 0 }
        !skipping { print }
    ' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

seed_t2() { # project dir
    local p="$1" d="$1/tasks/2026-01-01-t2"
    mkdir -p "$d"
    new_plan_text > "$d/plan.md"
    review_text > "$d/review.md"
    new_journal_text > "$d/journal.md"
}

run_full() { ( cd "$1" && "$B" scripts/check-gates.sh 2>&1 ); }

sec "T1: 双轴 / 映射表 / 置信度 / rev / 下一步 / 阻塞 / 取消 / 切片重叠 / worktree"
echo "== T-new: T2 新格式基线（plan + review + journal）通过 =="
P="$TMP/tnew"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
out="$(run_full "$P")"; rc=$?
if [ "$rc" -eq 0 ]; then ok "T2 新格式基线通过"; else no "T2 新格式基线通过（实际 ${rc}）"; dump_out "$out"; fi

echo "== T-dual: DONE 但 delivery=partial 拦下 =="
P="$TMP/tdual"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^delivery: delivered$/delivery: partial/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "DONE + delivery=partial 被拦" || { no "DONE + delivery=partial 应被拦"; dump_out "$out"; }
has "DONE 必须 delivery=delivered" "$out" "报出 DONE 的 delivery 约束"

echo "== T-slice-completed: 切片 completed 但 delivery≠delivered 拦下 =="
P="$TMP/tslc"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" completed partial isolated 无 "  - src/one.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "completed 切片 delivery=partial 被拦" || { no "completed 切片 delivery=partial 应被拦"; dump_out "$out"; }
has "完成的切片 delivery 必须是 delivered" "$out" "报出切片 completed 的 delivery 约束"

echo "== T-mapping: 映射表「无」行 + verification=end_to_end 拦下；无理由也拦 =="
P="$TMP/tmap"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 delivered end_to_end plausible 1 "- 无" "| 功能可用 | 没有可自动验证的部分 | 无 |" > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "映射表「无」行 + end_to_end 被拦" || { no "映射表「无」行 + end_to_end 应被拦"; dump_out "$out"; }
has "有「无」类型行" "$out" "报出映射表「无」行与 verification 冲突"
P="$TMP/tmap2"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 delivered isolated plausible 1 "- 无" "| 功能可用 | 无 | 无 |" > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "映射表「无」行不带理由被拦" || { no "映射表「无」行不带理由应被拦"; dump_out "$out"; }
has "证据方式必须写理由" "$out" "报出「无」行缺少理由"

echo "== T-confidence: validated 无证据引用拦下；speculative 无最弱假设拦下 =="
P="$TMP/tconf"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 delivered end_to_end validated 1 "- 无" "| 功能可用 | bash scripts/check-gates.sh | 命令 |" "" "" > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "validated 无置信度证据被拦" || { no "validated 无置信度证据应被拦"; dump_out "$out"; }
has "「置信度证据」必填" "$out" "报出 validated 缺证据引用"
P="$TMP/tspec"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 delivered end_to_end speculative 1 "- 无" "| 功能可用 | bash scripts/check-gates.sh | 命令 |" "" "" > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "speculative 无最弱假设被拦" || { no "speculative 无最弱假设应被拦"; dump_out "$out"; }
has "「最弱假设」必填" "$out" "报出 speculative / plausible 缺最弱假设"

echo "== T-next: DONE 时下一步「必须」项去向非任务目录拦下 =="
P="$TMP/tnext"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
set_next_steps "$P/tasks/2026-01-01-t2/journal.md" $'- 补文档\n  分级: 必须\n  去向: docs'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "DONE + 必须项去向 docs 被拦" || { no "DONE + 必须项去向 docs 应被拦"; dump_out "$out"; }
has "「必须」项去向必须是后续 task 目录" "$out" "报出必须项去向非后续任务目录"
mkdir -p "$P/tasks/2026-01-02-followup"
cd "$P" && git add -A >/dev/null 2>&1 && git -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm followup >/dev/null 2>&1
set_next_steps "$P/tasks/2026-01-01-t2/journal.md" $'- 建后续任务\n  分级: 必须\n  去向: tasks/2026-01-02-followup/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "必须项指向已建后续任务目录放行" || { no "必须项指向已建后续任务目录应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== T-block: BLOCKED 缺 blocked_reason / 恢复条件拦下 =="
P="$TMP/tblock"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_journal_text BLOCKED partial end_to_end done "" > "$P/tasks/2026-01-01-t2/journal.md"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^blocked_reason: $/blocked_reason: needs_user/; s/^恢复条件:$/恢复条件: 等用户提供接口清单/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "BLOCKED 填全 blocked_reason 与恢复条件放行" || { no "BLOCKED 填全应放行（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^blocked_reason: needs_user$/blocked_reason: /'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "BLOCKED 缺 blocked_reason 被拦" || { no "BLOCKED 缺 blocked_reason 应被拦"; dump_out "$out"; }
has "blocked_reason" "$out" "报出 blocked_reason 未填"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^blocked_reason: $/blocked_reason: needs_user/; s/^恢复条件: 等用户提供接口清单$//'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "BLOCKED 缺恢复条件被拦" || { no "BLOCKED 缺恢复条件应被拦"; dump_out "$out"; }
has "缺固定行" "$out" "报出缺恢复条件固定行"

echo "== T-cancel: cancelled 前置切片 + 下游 completed 拦下 =="
P="$TMP/tcancel"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" cancelled "" "" 无 "  - src/one.sh" "" "" "需求取消"
write_slice "$P/tasks/2026-01-01-t2/02-b.md" completed delivered isolated 01 "  - src/two.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "前置 cancelled 而下游 completed 被拦" || { no "前置 cancelled 下游 completed 应被拦"; dump_out "$out"; }
has "已 cancelled" "$out" "报出 cancelled 前置约束"

echo "== T-rev: rev>1 但修订记录为空拦下 =="
P="$TMP/trev"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 delivered end_to_end plausible 2 "- 无" > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "rev=2 且修订记录为空被拦" || { no "rev=2 空修订记录应被拦"; dump_out "$out"; }
has "「## 修订记录」为空" "$out" "报出 rev>1 修订记录为空"

echo "== T-overlap: 非 shared 切片范围重叠拦下；shared 放行 =="
P="$TMP/toverlap"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" pending "" "" 无 "  - src/one.sh"
write_slice "$P/tasks/2026-01-01-t2/02-b.md" pending "" "" 无 "  - src/one.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "非 shared 重叠被拦" || { no "非 shared 重叠应被拦"; dump_out "$out"; }
has "重叠" "$out" "报出重叠路径与处理方式"
write_slice "$P/tasks/2026-01-01-t2/02-b.md" pending "" "" 无 "  - shared: src/one.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "shared 重叠放行" || { no "shared 重叠应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== T-journal-slice: journal delivered 但切片 partial 拦下 =="
P="$TMP/tjsl"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" in_progress partial isolated 无 "  - src/one.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "journal delivered + 切片 partial 被拦" || { no "journal delivered + 切片 partial 应被拦"; dump_out "$out"; }
has "任一切片 partial / undelivered" "$out" "报出 journal delivered 与切片冲突"

echo "== T-target: 低于 plan 目标只能 DONE_WITH_CONCERNS 并写原因 =="
P="$TMP/ttarget"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_journal_text DONE_WITH_CONCERNS partial end_to_end done "" > "$P/tasks/2026-01-01-t2/journal.md"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^- \*\*低于目标原因\*\*: 无$/- **低于目标原因**:/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "低于目标未写原因被拦" || { no "低于目标未写原因应被拦"; dump_out "$out"; }
has "低于目标原因" "$out" "报出低于目标须写明原因"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^- \*\*低于目标原因\*\*:$/- **低于目标原因**: 用户要求先交付核心路径/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "低于目标写原因且 DONE_WITH_CONCERNS 放行" || { no "低于目标写原因应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== T-cancel-scope: cancelled 切片 + journal delivered 须说明范围变化 =="
P="$TMP/tcs"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" cancelled "" "" 无 "  - src/one.sh" "" "" "需求取消"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "cancelled 切片 + delivered 未说明范围变化被拦" || { no "cancelled + delivered 未说明应被拦"; dump_out "$out"; }
has "写明取消的切片与范围变化" "$out" "报出 cancelled 切片范围变化说明"
set_next_steps "$P/tasks/2026-01-01-t2/journal.md" $'- 01-a 已取消，范围变化：只交付剩余切片\n  分级: 建议\n  去向: journal'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "cancelled 切片 + 下一步说明范围变化放行" || { no "cancelled + 下一步说明应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== T-worktree: 填了 worktree 须记录清理结果 =="
P="$TMP/twt"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" in_progress "" "" 无 "  - src/one.sh" "../p-worktrees/01" "slice-01"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^- \*\*worktree 清理\*\*: 无并行切片$/- **worktree 清理**:/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "有 worktree 但未写清理结果被拦" || { no "有 worktree 未写清理应被拦"; dump_out "$out"; }
has "worktree 清理" "$out" "报出 worktree 清理记录缺失"
subst "$P/tasks/2026-01-01-t2/journal.md" 's/^- \*\*worktree 清理\*\*:$/- **worktree 清理**: git worktree list 只剩主目录/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "worktree 清理已记录放行" || { no "worktree 清理已记录应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== T-legacy: 旧格式 journal（无新键）豁免 =="
P="$TMP/tlegacy"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-old"
plan_text T1 > "$P/tasks/2026-01-01-old/plan.md"
journal_text done DONE > "$P/tasks/2026-01-01-old/journal.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "旧格式 journal 通过（新规则豁免）" || { no "旧格式 journal 应通过（实际 ${rc}）"; dump_out "$out"; }

echo "== T-t1: T1 不填验收-证据映射表通过 =="
P="$TMP/tt1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-t1"
new_plan_text T1 delivered end_to_end plausible 1 > "$P/tasks/2026-01-01-t1/plan.md"
awk '/^## 验收-证据映射表$/{skip=1; next} skip && /^## 测试 Seam$/{skip=0} !skip{print}' \
    "$P/tasks/2026-01-01-t1/plan.md" > "$P/tasks/2026-01-01-t1/plan.md.tmp"
mv "$P/tasks/2026-01-01-t1/plan.md.tmp" "$P/tasks/2026-01-01-t1/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T1 不填验收-证据映射表通过" || { no "T1 不填验收-证据映射表应通过（实际 ${rc}）"; dump_out "$out"; }

sec "T2: 审查问题修复轮回归（speculative / rev / 依赖 / glob / 去向 / 归一化 / review / awk 错误）"

echo "== T-spec-tpl: 真实模板复制 + speculative 非探针第一步，说明文字含「接受风险」不能放行 =="
P="$TMP/tspec-tpl"; new_project "$P" || { echo "建项目失败"; exit 2; }
D="$P/tasks/2026-01-01-spec"; mkdir -p "$D"
cp "$P/tasks/_template/plan.md" "$D/plan.md"
cp "$P/tasks/_template/journal.md" "$D/journal.md"
subst "$D/plan.md" 's/^tier:$/tier: T2/; s/^type:$/type: feat/; s/^target_delivery:$/target_delivery: delivered/; s/^target_verification:$/target_verification: end_to_end/; s/^confidence:$/confidence: speculative/; s/^rev:$/rev: 1/; s/^- \*\*目标\*\*:/- **目标**: 改一个地方/; s/^| 1 | | | | |$/| 1 | 改 a | src\/a.sh | 低 | 跑闸门 |/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "真实模板复制 + speculative 绕过被拦" || { no "真实模板复制 + speculative 绕过应被拦"; dump_out "$out"; }
has "confidence=speculative 时第一步必须是调研 / 探针" "$out" "报出 speculative 须调研 / 探针或固定风险接受行"
has "接受风险" "$(cat "$D/plan.md")" "模板正文仍保留说明文字，证明不是靠删字样放行"

echo "== T-spec-ok: 「## 确认」固定行 风险接受: 批准人 / 日期 放行；缺日期拦下 =="
P="$TMP/tspec-ok"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 delivered end_to_end speculative 1 "- 无" "| 功能可用 | bash scripts/check-gates.sh | 命令 |" "假设接口可用，猜错代价是改接口层" "" "改 a" > "$P/tasks/2026-01-01-t2/plan.md"
printf '\n- 风险接受: 张三 / 2026-12-24\n' >> "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "确认里固定风险接受行（批准人+日期）放行" || { no "确认里固定风险接受行应放行（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-01-01-t2/plan.md" 's/风险接受: 张三 \/ 2026-12-24/风险接受: 张三/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "风险接受缺日期被拦" || { no "风险接受缺日期应被拦"; dump_out "$out"; }
has "confidence=speculative 时第一步必须是调研 / 探针" "$out" "缺日期的风险接受行不算结构化声明"

echo "== T-rev-t1: T1 的 plan rev 与 journal 计划收尾 rev 不一致要拦 =="
P="$TMP/trev-t1"; new_project "$P" || { echo "建项目失败"; exit 2; }
D="$P/tasks/2026-01-01-t1"; mkdir -p "$D"
new_plan_text T1 delivered end_to_end plausible 1 > "$D/plan.md"
new_journal_text DONE delivered end_to_end done "" 2 > "$D/journal.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T1 rev 不一致被拦" || { no "T1 rev 不一致应被拦"; dump_out "$out"; }
has "计划收尾 rev" "$out" "报出 T1 计划收尾 rev 与 plan 不一致"
subst "$D/journal.md" 's/^- \*\*计划收尾 rev\*\*: 2$/- **计划收尾 rev**: 1/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T1 rev 一致放行" || { no "T1 rev 一致应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== T-deps-date: 被谁挡里的日期 / ADR 号不当作切片依赖 =="
P="$TMP/tdepdate"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" cancelled "" "" 无 "  - src/one.sh" "" "" "需求取消"
write_slice "$P/tasks/2026-01-01-t2/02-b.md" completed delivered isolated "2026-01-01, 2026/01/01, ADR-0001" "  - src/two.sh"
set_next_steps "$P/tasks/2026-01-01-t2/journal.md" $'- 01-a 已取消，范围变化：只交付剩余切片\n  分级: 建议\n  去向: journal'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "被谁挡写日期 / ADR 号不误拦" || { no "被谁挡写日期 / ADR 号不该被当作依赖（实际 ${rc}）"; dump_out "$out"; }

echo "== T-cancel-id: 「下一步」日期里的数字不能冒充 cancelled 切片编号 =="
P="$TMP/tcsdate"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" cancelled "" "" 无 "  - src/one.sh" "" "" "需求取消"
set_next_steps "$P/tasks/2026-01-01-t2/journal.md" $'- 2026-01-02 交付剩余范围\n  分级: 建议\n  去向: journal'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "下一步日期里的 01 不能充当取消切片说明" || { no "下一步日期里的 01 不应冒充切片编号"; dump_out "$out"; }
has "写明取消的切片与范围变化" "$out" "仍报出须写明取消的切片与范围变化"

echo "== T-glob: 文件范围只拦真正的 glob，[id] 等动态段放行 =="
P="$TMP/tglobok"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" pending "" "" 无 $'  - src/app/[id]/page.tsx\n  - src/app/[...slug]/page.tsx\n  - src/app/[[...slug]]/page.tsx'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "文件范围 [id] / [...slug] 动态段放行" || { no "文件范围动态段应放行（实际 ${rc}）"; dump_out "$out"; }
P="$TMP/tglobstar"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" pending "" "" 无 "  - src/*.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "文件范围 * 被拦" || { no "文件范围 * 应被拦"; dump_out "$out"; }
has "含 glob" "$out" "报出 * glob"
P="$TMP/tglobcls"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" pending "" "" 无 "  - src/app/[a-z]/page.tsx"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "文件范围字符类 [a-z] 被拦" || { no "文件范围 [a-z] 应被拦"; dump_out "$out"; }
has "含 glob" "$out" "报出字符类 glob"

echo "== T-dest-tpl: DONE 必须项去向不能是 tasks/_template =="
P="$TMP/tnext-tpl"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
set_next_steps "$P/tasks/2026-01-01-t2/journal.md" $'- 补后续\n  分级: 必须\n  去向: tasks/_template/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "DONE 必须项指向 tasks/_template 被拦" || { no "DONE 必须项指向模板应被拦"; dump_out "$out"; }
has "「必须」项去向必须是后续 task 目录" "$out" "报出必须项去向须是真实后续任务目录"

echo "== T-overlap-norm: ./src/a.sh 与 src/a.sh 归一化后重叠被拦 =="
P="$TMP/toverlap-norm"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
write_slice "$P/tasks/2026-01-01-t2/01-a.md" pending "" "" 无 "  - src/a.sh"
write_slice "$P/tasks/2026-01-01-t2/02-b.md" pending "" "" 无 "  - ./src/a.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "./ 前缀路径重叠被拦" || { no "./ 前缀路径重叠应被拦"; dump_out "$out"; }
has "重叠" "$out" "报出归一化后的路径重叠"
write_slice "$P/tasks/2026-01-01-t2/02-b.md" pending "" "" 无 "  - ./src/b.sh"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "./ 前缀不同路径归一化后不误报重叠" || { no "./ 前缀不同路径不应误报（实际 ${rc}）"; dump_out "$out"; }

echo "== T-review-scope: 新格式 review 范围对账节与键必须卡；旧格式豁免 =="
P="$TMP/treview-scope"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
review_text no_scope > "$P/tasks/2026-01-01-t2/review.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "review 删掉范围对账节被拦" || { no "review 删掉范围对账应被拦"; dump_out "$out"; }
has "范围对账" "$out" "报出缺范围对账节"
review_text empty_scope > "$P/tasks/2026-01-01-t2/review.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "review 范围对账只留占位符被拦" || { no "review 范围对账占位符应被拦"; dump_out "$out"; }
has "「## 范围对账」留空" "$out" "报出范围对账内容为空"
review_text no_key_value > "$P/tasks/2026-01-01-t2/review.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "review scope_reconciled 留空被拦" || { no "review scope_reconciled 留空应被拦"; dump_out "$out"; }
has "scope_reconciled" "$out" "报出 scope_reconciled 未填"
review_text legacy > "$P/tasks/2026-01-01-t2/review.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "旧格式 review（无新键、无范围对账）豁免" || { no "旧格式 review 应豁免（实际 ${rc}）"; dump_out "$out"; }

echo "== T-cross-awk: check_task_cross 的 awk 非零退出必须报失败 =="
P="$TMP/tcross-err"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
printf 'function broken(\n' > "$P/scripts/check-gates.awk"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "跨文件检查 awk 报错不再静默通过" || { no "跨文件检查 awk 报错应判失败"; dump_out "$out"; }
has "跨文件一致性检查" "$out" "报出跨文件检查执行失败"

echo "== V-plan-budget: T2 / T3 plan 缺验证预算打回，补齐放行 =="
P="$TMP/vplan-budget"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T2 > "$P/tasks/2026-01-01-t2/plan.md"
drop_section "$P/tasks/2026-01-01-t2/plan.md" "验证预算"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 plan 缺验证预算被拦" || { no "T2 plan 缺验证预算应被拦"; dump_out "$out"; }
has "「## 验证预算」" "$out" "报出缺验证预算一节"
new_plan_text T2 > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T2 plan 补齐验证预算放行" || { no "T2 plan 补齐验证预算应放行（实际 ${rc}）"; dump_out "$out"; }

subst "$P/tasks/2026-01-01-t2/plan.md" 's/^- \*\*并行方式\*\*: .*/- **并行方式**: 不适用/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 验证预算写「不适用」被拦" || { no "T2 验证预算写不适用应被拦"; dump_out "$out"; }
has "「并行方式」" "$out" "报出并行方式不能写不适用"
new_plan_text T2 > "$P/tasks/2026-01-01-t2/plan.md"

awk '$0 ~ /^- \*\*并行方式\*\*: / { print "- **并行方式**:"; print "  - 不适用"; next } { print }' \
    "$P/tasks/2026-01-01-t2/plan.md" > "$P/tasks/2026-01-01-t2/plan.md.tmp" \
    && mv "$P/tasks/2026-01-01-t2/plan.md.tmp" "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 验证预算换行列表写「不适用」被拦" || { no "T2 验证预算换行写不适用应被拦"; dump_out "$out"; }
has "「并行方式」" "$out" "换行列表的「不适用」不算已填"
new_plan_text T2 > "$P/tasks/2026-01-01-t2/plan.md"

subst "$P/tasks/2026-01-01-t2/plan.md" 's/^verification_budget: yes$/verification_budget:/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "新格式 T2 plan 头块缺 verification_budget 值被拦" || { no "T2 plan 缺 verification_budget 值应被拦"; dump_out "$out"; }
has "verification_budget" "$out" "报出 verification_budget 未填"
new_plan_text T2 > "$P/tasks/2026-01-01-t2/plan.md"

P="$TMP/vplan-t3"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
new_plan_text T3 > "$P/tasks/2026-01-01-t2/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T3 plan 写选档理由放行" || { no "T3 plan 写选档理由应放行（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-01-01-t2/plan.md" 's/^- \*\*T3 选档理由\*\*: .*/- **T3 选档理由**: 不适用/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T3 plan 选档理由写不适用被拦" || { no "T3 plan 缺选档理由应被拦"; dump_out "$out"; }
has "「T3 选档理由」" "$out" "报出 T3 必须写选全量理由"

P="$TMP/vplan-t1"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-t1"
new_plan_text T1 > "$P/tasks/2026-01-01-t1/plan.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T1 plan 验证预算写不适用放行" || { no "T1 验证预算可写不适用（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/vplan-legacy"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-old"
plan_text T2 > "$P/tasks/2026-01-01-old/plan.md"
drop_section "$P/tasks/2026-01-01-old/plan.md" "验证预算"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "旧格式 T2 plan（无新键、无验证预算）豁免" || { no "旧格式 T2 plan 应豁免（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/vplan-main-legacy"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-old"
new_plan_text T2 > "$P/tasks/2026-01-01-old/plan.md"
subst "$P/tasks/2026-01-01-old/plan.md" '/^verification_budget: yes$/d'
drop_section "$P/tasks/2026-01-01-old/plan.md" "验证预算"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "基线 main 形态 T2 plan（有 target_*、无 verification_budget）豁免" || { no "基线 main 形态 T2 plan 应豁免（实际 ${rc}）"; dump_out "$out"; }

echo "== V-journal-records: T2 journal 缺验证记录 / 抖动登记打回，补齐放行；旧格式豁免 =="
P="$TMP/vjournal-records"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_t2 "$P"
drop_section "$P/tasks/2026-01-01-t2/journal.md" "验证记录"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 journal 缺验证记录被拦" || { no "T2 journal 缺验证记录应被拦"; dump_out "$out"; }
has "「## 验证记录」" "$out" "报出缺验证记录一节"
new_journal_text > "$P/tasks/2026-01-01-t2/journal.md"
drop_section "$P/tasks/2026-01-01-t2/journal.md" "抖动登记"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 journal 缺抖动登记被拦" || { no "T2 journal 缺抖动登记应被拦"; dump_out "$out"; }
has "「## 抖动登记」" "$out" "报出缺抖动登记一节"
new_journal_text > "$P/tasks/2026-01-01-t2/journal.md"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T2 journal 补齐验证记录与抖动登记放行" || { no "T2 journal 补齐两节应放行（实际 ${rc}）"; dump_out "$out"; }

subst "$P/tasks/2026-01-01-t2/journal.md" 's/^verification_record: yes$/verification_record:/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 新格式 journal 收尾缺 verification_record 值被拦" || { no "T2 journal 缺 verification_record 值应被拦"; dump_out "$out"; }
has "verification_record" "$out" "报出 verification_record 未填"

P="$TMP/vjournal-legacy"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-01-01-old"
new_plan_text T2 > "$P/tasks/2026-01-01-old/plan.md"
review_text > "$P/tasks/2026-01-01-old/review.md"
new_journal_text > "$P/tasks/2026-01-01-old/journal.md"
# 模拟存量 journal：新模板之前写的（无 verification_record 标记、无新增段落）
subst "$P/tasks/2026-01-01-old/journal.md" '/^verification_record: yes$/d'
drop_section "$P/tasks/2026-01-01-old/journal.md" "验证记录"
drop_section "$P/tasks/2026-01-01-old/journal.md" "抖动登记"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "T2 存量 journal（无 verification_record 键）豁免新段落" || { no "T2 存量 journal 应豁免（实际 ${rc}）"; dump_out "$out"; }

sec "CP: 条件层——画像 / 漂移 / 计划三段 / 并行评估 / 发布依赖安全 CI / 敏感路径 / 复盘"
echo "== CP-profile: 画像键校验与旧项目无画像只查核心层 =="

seed_cond() { # $1=project
    local p="$1" d="$1/tasks/2026-12-27-cond"
    mkdir -p "$d" "$p/src"
    cond_plan_text > "$d/plan.md"
    review_text > "$d/review.md"
    cond_journal_text > "$d/journal.md"
}

set_profile() { # $1=project $2=key $3=value
    subst "$1/docs/project-profile.md" "s/^$2: .*/$2: $3/"
}

write_profile_exempt() { # $1=project $2=date
    cat > "$1/docs/project-profile.md" <<MD
<!-- gate
online_service: no
existing_data: no
auth: no
public_release: no
-->

# 项目画像

## 豁免

- **项**: migration
- **理由**: 夹具误报
- **到期复查**: $2
- **项**: deploy
- **理由**: 夹具误报
- **到期复查**: $2
- **项**: lockfile
- **理由**: 夹具误报
- **到期复查**: $2
- **项**: auth_deps
- **理由**: 夹具误报
- **到期复查**: $2

## 变更记录

| 日期 | 改动 | 审查 |
|---|---|---|
| 初始化 | 默认最轻画像 | 无 |
MD
}

P="$TMP/cp-prof-bad"; new_project "$P" || { echo "建项目失败"; exit 2; }
subst "$P/docs/project-profile.md" 's/^online_service: no$/online_service: maybe/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "画像非法值被拦" || { no "画像非法值应被拦（实际 ${rc}）"; dump_out "$out"; }
has "取值不对" "$out" "报出画像键取值不对"
P="$TMP/cp-prof-miss"; new_project "$P" || { echo "建项目失败"; exit 2; }
subst "$P/docs/project-profile.md" '/^auth: no$/d'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "画像缺键被拦" || { no "画像缺键应被拦（实际 ${rc}）"; dump_out "$out"; }
has "画像缺键" "$out" "报出画像缺 auth 键"

P="$TMP/cp-prof-old"; new_project "$P" || { echo "建项目失败"; exit 2; }
rm -f "$P/docs/project-profile.md"
# 模拟存量项目：旧文档里本来没有画像路径引用（新模板文档里的引用会构成断链）
for f in "$P"/AGENTS.md "$P"/README.md "$P"/docs/*.md "$P"/docs/agents/*.md "$P"/docs/adr/README.md "$P"/skills/*/SKILL.md "$P"/tasks/README.md; do
    [ -f "$f" ] || continue
    if grep -q 'docs/project-profile.md' "$f" 2>/dev/null; then
        grep -v 'docs/project-profile.md' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
    fi
done
seed_cond "$P"
# 旧项目无画像：条件段即使缺失/条件层字段不填也不应拦（只查核心层）
drop_section "$P/tasks/2026-12-27-cond/plan.md" "并行评估"
drop_section "$P/tasks/2026-12-27-cond/plan.md" "发布影响"
drop_section "$P/tasks/2026-12-27-cond/journal.md" "发布记录"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "无画像旧项目只查核心层、不因缺条件段被打红" || { no "无画像旧项目应只查核心层（实际 ${rc}）"; dump_out "$out"; }
has "未找到 docs/project-profile.md" "$out" "无画像时提示补画像但不拦截"

echo "== CP-drift: 画像漂移警告与带到期复查的豁免 =="
P="$TMP/cp-drift"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/migrations" "$P/src/auth"
printf 'CREATE TABLE t (id int);\n' > "$P/migrations/001.sql"
printf 'FROM node:20\n' > "$P/Dockerfile"
printf '{}\n' > "$P/package-lock.json"
printf 'x\n' > "$P/src/auth/login.js"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "画像漂移只警告不拦截" || { no "画像漂移警告不应拦截（实际 ${rc}）"; dump_out "$out"; }
has "画像漂移警告（migration）" "$out" "报出迁移信号漂移"
has "画像漂移警告（deploy）" "$out" "报出部署信号漂移"
has "画像漂移警告（lockfile）" "$out" "报出 lockfile 信号漂移"
has "画像漂移警告（auth_deps）" "$out" "报出登录依赖信号漂移"
write_profile_exempt "$P" 2099-01-01
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "有未过期豁免时漂移警告被抑制" || { no "未过期豁免应放行（实际 ${rc}）"; dump_out "$out"; }
has "画像漂移已豁免" "$out" "输出已豁免提示"
not "画像漂移警告" "$out" "未过期豁免不再警告"
write_profile_exempt "$P" 2020-01-01
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "过期豁免仍只警告不拦截" || { no "过期豁免不应拦截（实际 ${rc}）"; dump_out "$out"; }
has "豁免已过期" "$out" "过期豁免重新警告"
has "重新警告" "$out" "过期豁免明确重新警告"

echo "== CP-plan: 条件层 plan 三段 / 并行评估 / 豁免 =="
P="$TMP/cp-plan"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "条件层 plan 基线通过" || { no "条件层 plan 基线应通过（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-parallel"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
drop_section "$P/tasks/2026-12-27-cond/plan.md" "并行评估"
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "T2 plan 缺并行评估被拦" || { no "T2 plan 缺并行评估应被拦（实际 ${rc}）"; dump_out "$out"; }
has "并行评估" "$out" "报出缺并行评估"
cond_plan_text > "$P/tasks/2026-12-27-cond/plan.md"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*串行切片\*\*: 无$/- **串行切片**: 01/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "有串行切片但串行理由是「无」被拦" || { no "有串行切片缺理由应被拦（实际 ${rc}）"; dump_out "$out"; }
has "串行理由" "$out" "报出串行理由缺失"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*串行理由\*\*: 无$/- **串行理由**: 文件重叠：两个切片都改 src\/a.js/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "串行切片写明文件重叠理由放行" || { no "串行切片写明理由应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-release"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
set_profile "$P" online_service yes
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "online_service=yes 时发布影响写不适用被拦" || { no "online_service=yes 时发布不适用应被拦（实际 ${rc}）"; dump_out "$out"; }
has "不能写不适用" "$out" "报出画像 yes 不能写不适用"
has "性能" "$out" "同时报出非功能预算缺实测数字"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*是否发版\*\*: 不适用$/- **是否发版**: 是/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "发版=是缺影响谁/回滚被拦" || { no "发版=是缺影响谁/回滚应被拦（实际 ${rc}）"; dump_out "$out"; }
has "影响谁" "$out" "报出影响谁必填"
has "回滚路径与时长" "$out" "报出回滚路径与时长必填"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*影响谁\*\*: 不适用$/- **影响谁**: 全体在线用户/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*回滚路径与时长\*\*: 不适用$/- **回滚路径与时长**: 切回上一镜像，10 分钟内/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*性能\*\*: 不适用$/- **性能**: 首屏 1.2s（本地 prod 实测）/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*无障碍\*\*: 不适用$/- **无障碍**: 不适用（纯 CLI 无界面）/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*兼容\*\*: 不适用$/- **兼容**: Node 20 实测通过/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "画像 online_service=yes 填齐发布影响与非功能数字放行" || { no "online_service=yes 填齐应放行（实际 ${rc}）"; dump_out "$out"; }
cond_plan_text > "$P/tasks/2026-12-27-cond/plan.md"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*影响谁\*\*: 不适用$/- **影响谁**: 全体在线用户/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*回滚路径与时长\*\*: 不适用$/- **回滚路径与时长**: 切回上一镜像，10 分钟内/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*性能\*\*: 不适用$/- **性能**: 很快/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*是否发版\*\*: 不适用$/- **是否发版**: 是/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*无障碍\*\*: 不适用$/- **无障碍**: 不适用（纯 CLI 无界面）/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*兼容\*\*: 不适用$/- **兼容**: Node 20 实测通过/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "非功能预算只写形容词被拦" || { no "非功能预算写形容词应被拦（实际 ${rc}）"; dump_out "$out"; }
has "必须写实测数字" "$out" "报出性能须实测数字"

P="$TMP/cp-data"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
set_profile "$P" existing_data yes
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*迁移方式\*\*: 无 schema 变更$/- **迁移方式**: 不适用/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*备份与恢复演练\*\*: 不涉及写数据$/- **备份与恢复演练**: 不适用/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "existing_data=yes 数据影响缺必填被拦" || { no "existing_data=yes 缺数据影响必填应被拦（实际 ${rc}）"; dump_out "$out"; }
has "迁移方式" "$out" "报出迁移方式必填"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*迁移方式\*\*: 不适用$/- **迁移方式**: 无 schema 变更，只加索引/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*备份与恢复演练\*\*: 不适用$/- **备份与恢复演练**: 已做恢复演练，见任务证据/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "existing_data=yes 数据影响填齐放行" || { no "existing_data=yes 填齐应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-releasetrig"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
printf '# 1.0.0\n' > "$P/CHANGELOG.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "改 CHANGELOG 命中发布触发但发布影响写不适用被拦" || { no "发布触发缺发布影响应被拦（实际 ${rc}）"; dump_out "$out"; }
has "命中发布触发" "$out" "报出命中发布触发"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*是否发版\*\*: 不适用$/- **是否发版**: 是/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*影响谁\*\*: 不适用$/- **影响谁**: 下游用户/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*回滚路径与时长\*\*: 不适用$/- **回滚路径与时长**: 回退到上一版本，5 分钟内/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "发布触发填齐发布影响放行" || { no "发布触发填齐应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-nftrig"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
mkdir -p "$P/src"
printf 'body { color: red; }\n' > "$P/src/app.css"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "改样式命中非功能触发但性能写不适用被拦" || { no "非功能触发缺实测数字应被拦（实际 ${rc}）"; dump_out "$out"; }
has "性能" "$out" "报出性能须实测数字"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*性能\*\*: 不适用$/- **性能**: 首屏 1.2s（实测）/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*无障碍\*\*: 不适用$/- **无障碍**: 不适用（纯 CLI 无界面）/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*兼容\*\*: 不适用$/- **兼容**: Node 20 实测通过/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "非功能触发填实测数字放行" || { no "非功能触发填实测数字应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-datatrig"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
mkdir -p "$P/migrations"
printf 'ALTER TABLE users ADD COLUMN x int;\n' > "$P/migrations/001.sql"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "动迁移目录但迁移方式无 expand-contract 被拦" || { no "迁移触发缺 expand-contract 应被拦（实际 ${rc}）"; dump_out "$out"; }
has "expand-contract" "$out" "报出迁移方式须 expand-contract"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*迁移方式\*\*: 无 schema 变更$/- **迁移方式**: expand-contract：先加可空列再收缩/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "迁移触发写 expand-contract 放行" || { no "迁移触发写 expand-contract 应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-exempt"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
mkdir -p "$P/migrations"
printf 'ALTER TABLE users ADD COLUMN x int;\n' > "$P/migrations/001.sql"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*迁移方式\*\*: 无 schema 变更$/- **迁移方式**: 不适用/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*备份与恢复演练\*\*: 不涉及写数据$/- **备份与恢复演练**: 不适用/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*数据不适用理由\*\*: 无存量数据$/- **数据不适用理由**: 迁移只改注释，不碰存量数据/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*项\*\*: *$/- **项**: 数据触发/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*理由\*\*: *$/- **理由**: 迁移文件只改注释/'
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*到期复查\*\*: *$/- **到期复查**: 2020-01-01/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "过期豁免不再生效被拦" || { no "过期豁免应被拦（实际 ${rc}）"; dump_out "$out"; }
has "已过期" "$out" "报出豁免过期"
subst "$P/tasks/2026-12-27-cond/plan.md" 's/^- \*\*到期复查\*\*: 2020-01-01$/- **到期复查**: 2099-01-01/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "未过期豁免放行" || { no "未过期豁免应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== CP-journal: 发布记录 / 依赖登记 / 安全审查 / CI 兜底 =="
P="$TMP/cp-jrelease"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*是否发布\*\*: 否$/- **是否发布**: 是/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "标已发布无冒烟结果被拦" || { no "已发布无冒烟结果应被拦（实际 ${rc}）"; dump_out "$out"; }
has "冒烟结果" "$out" "报出已发布缺冒烟结果"
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*发布版本\*\*: 不适用$/- **发布版本**: 1.0.0/'
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*发布时间\*\*: 不适用$/- **发布时间**: 2026-12-27T10:00+08:00/'
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*冒烟结果\*\*: 不适用$/- **冒烟结果**: bash scripts\/smoke.sh 通过/'
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*观察窗口\*\*: 不适用$/- **观察窗口**: 30 分钟，错误率与 p95 正常/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "已发布填齐版本/时间/冒烟/观察窗口放行" || { no "已发布填齐应放行（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*冒烟结果\*\*: .*$/- **冒烟结果**: 未跑，待补/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "已发布冒烟结果未跑被拦" || { no "已发布冒烟未跑应被拦（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-jdeps"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
printf '{\n  "dependencies": {\n    "left-pad": "^1.3.0"\n  }\n}\n' > "$P/package.json"
printf '{\n  "packages": {\n    "": {},\n    "node_modules/left-pad": { "version": "1.3.0" }\n  }\n}\n' > "$P/package-lock.json"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "lockfile 变化但依赖未登记被拦" || { no "lockfile 变化未登记应被拦（实际 ${rc}）"; dump_out "$out"; }
has "left-pad" "$out" "报出未登记的依赖名"
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^| 无 | — | — |$/| left-pad | npm registry | 字符串补齐 |/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "依赖登记来源与用途放行" || { no "依赖登记齐全应放行（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^| left-pad | npm registry | 字符串补齐 |$/| left-pad |  | 字符串补齐 |/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "依赖登记缺来源被拦" || { no "依赖登记缺来源应被拦（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-jci"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
( cd "$P" && git rm -q .github/workflows/gates.yml ) >/dev/null 2>&1
# 没有 CI 的项目，活文档也不应再引用这个已删除的路径（否则先报断链而不是 CI 兜底）
for f in "$P"/AGENTS.md "$P"/README.md "$P"/docs/*.md "$P"/docs/agents/*.md "$P"/skills/*/SKILL.md "$P"/tasks/README.md; do
    [ -f "$f" ] || continue
    if grep -q '.github/workflows/gates.yml' "$f" 2>/dev/null; then
        grep -v '.github/workflows/gates.yml' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
    fi
done
awk -v add='  - .github/workflows/gates.yml' '{ print } /^  - src\/a\.js$/ { print add }' \
    "$P/tasks/2026-12-27-cond/plan.md" > "$P/tasks/2026-12-27-cond/plan.tmp" && \
    mv "$P/tasks/2026-12-27-cond/plan.tmp" "$P/tasks/2026-12-27-cond/plan.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "无 CI 配置且 journal 未声明无 CI 兜底被拦" || { no "无 CI 未声明兜底应被拦（实际 ${rc}）"; dump_out "$out"; }
has "无 CI 兜底" "$out" "报出缺无 CI 兜底"
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*无 CI 兜底\*\*: 无$/- **无 CI 兜底**: 提交前手动 bash scripts\/check-gates.sh/'
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*CI 理由\*\*: 有 CI$/- **CI 理由**: 单人本地项目，不接云端 CI/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "无 CI 配置声明兜底与理由放行（同时覆盖 CI 敏感路径的已审任务）" || { no "无 CI 声明兜底应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-jsec"; new_project "$P" || { echo "建项目失败"; exit 2; }
seed_cond "$P"
awk -v add='  - src/auth/login.js' '{ print } /^  - src\/a\.js$/ { print add }' \
    "$P/tasks/2026-12-27-cond/plan.md" > "$P/tasks/2026-12-27-cond/plan.tmp" && \
    mv "$P/tasks/2026-12-27-cond/plan.tmp" "$P/tasks/2026-12-27-cond/plan.md"
mkdir -p "$P/src/auth"
printf 'export function login() { return true; }\n' > "$P/src/auth/login.js"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "动 auth 路径但安全审查未触发被拦" || { no "动 auth 路径安全审查应被拦（实际 ${rc}）"; dump_out "$out"; }
has "安全审查" "$out" "报出安全审查未触发"
has "登录 / 权限 / 支付" "$out" "报出命中敏感路径"
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*是否触发\*\*: 否$/- **是否触发**: 是/'
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*审查依据\*\*: .*$/- **审查依据**: 按 security-review 四项检查，无发现/'
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*安全审查结论\*\*: .*$/- **安全审查结论**: 不通过/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "安全审查结论不通过被拦" || { no "安全审查结论不通过应被拦（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-12-27-cond/journal.md" 's/^- \*\*安全审查结论\*\*: 不通过$/- **安全审查结论**: 通过/'
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "auth 路径已有已审 T2 任务 + 安全审查通过放行" || { no "auth 路径安全审查通过应放行（实际 ${rc}）"; dump_out "$out"; }

echo "== CP-sensitive: 敏感路径自动升级 T2 独立审查 / 画像留痕 =="
P="$TMP/cp-sens-auth"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/src/auth"
printf 'x\n' > "$P/src/auth/login.js"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "auth 路径无 T2 任务/审查被拦" || { no "auth 路径无任务应被拦（实际 ${rc}）"; dump_out "$out"; }
has "敏感路径" "$out" "报出敏感路径升级要求"

P="$TMP/cp-sens-prof"; new_project "$P" || { echo "建项目失败"; exit 2; }
subst "$P/docs/project-profile.md" 's/^online_service: no$/online_service: yes/'
awk '/^\| 初始化 \|/ { print; print "| 2026-12-27 | online_service=yes | 任务审查 |"; next } { print }' \
    "$P/docs/project-profile.md" > "$P/docs/project-profile.md.tmp" && mv "$P/docs/project-profile.md.tmp" "$P/docs/project-profile.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "画像改动无 T2 任务/审查被拦" || { no "画像改动无任务应被拦（实际 ${rc}）"; dump_out "$out"; }
has "docs/project-profile.md" "$out" "报出画像敏感路径"
mkdir -p "$P/tasks/2026-12-27-prof"
plan_text T2 > "$P/tasks/2026-12-27-prof/plan.md"
awk -v add='  - docs/project-profile.md' '{ print } /^  - src\/a\.sh$/ { print add }' \
    "$P/tasks/2026-12-27-prof/plan.md" > "$P/tasks/2026-12-27-prof/plan.tmp" && \
    mv "$P/tasks/2026-12-27-prof/plan.tmp" "$P/tasks/2026-12-27-prof/plan.md"
review_text > "$P/tasks/2026-12-27-prof/review.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -eq 0 ] && ok "画像改动有 T2 已审任务 + 变更记录留痕放行" || { no "画像改动有已审任务应放行（实际 ${rc}）"; dump_out "$out"; }

P="$TMP/cp-sens-log"; new_project "$P" || { echo "建项目失败"; exit 2; }
subst "$P/docs/project-profile.md" 's/^auth: no$/auth: yes/'
mkdir -p "$P/tasks/2026-12-27-prof"
plan_text T2 > "$P/tasks/2026-12-27-prof/plan.md"
awk -v add='  - docs/project-profile.md' '{ print } /^  - src\/a\.js$/ { print add }' \
    "$P/tasks/2026-12-27-prof/plan.md" > "$P/tasks/2026-12-27-prof/plan.tmp" && \
    mv "$P/tasks/2026-12-27-prof/plan.tmp" "$P/tasks/2026-12-27-prof/plan.md"
review_text > "$P/tasks/2026-12-27-prof/review.md"
( cd "$P" && git add -A ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "画像改动有 T2 任务但未在变更记录留痕被拦" || { no "画像改动缺留痕应被拦（实际 ${rc}）"; dump_out "$out"; }
has "变更记录" "$out" "报出画像变更记录留痕缺失"

P="$TMP/cp-sens-gate"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '\n# sens test comment\n' >> "$P/scripts/check-gates.sh"
( cd "$P" && git add scripts/check-gates.sh ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "闸门脚本改动无 T2 任务/审查被拦" || { no "闸门脚本改动无任务应被拦（实际 ${rc}）"; dump_out "$out"; }
has "scripts/check-gates.sh" "$out" "报出闸门敏感路径"

P="$TMP/cp-sens-ci"; new_project "$P" || { echo "建项目失败"; exit 2; }
printf '\n# ci test comment\n' >> "$P/.github/workflows/gates.yml"
( cd "$P" && git add .github/workflows/gates.yml ) >/dev/null 2>&1
out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
[ "$rc" -ne 0 ] && ok "CI 配置改动无 T2 任务/审查被拦" || { no "CI 配置改动无任务应被拦（实际 ${rc}）"; dump_out "$out"; }
has ".github/workflows/gates.yml" "$out" "报出 CI 配置敏感路径"

echo "== CP-postmortem: 事故复盘五节非空且必须产出新检查 =="
P="$TMP/cp-post"; new_project "$P" || { echo "建项目失败"; exit 2; }
mkdir -p "$P/tasks/2026-12-27-inc"
cat > "$P/tasks/2026-12-27-inc/postmortem.md" <<'MD'
# 事故复盘

## 时间线

- 2026-12-27 10:00 发现错误率上升，10:20 回滚完成

## 影响

- 10 分钟内 5% 请求失败，无数据丢失

## 根因

- 新查询漏了租户过滤条件

## 为什么闸门没逮住

- 单测只覆盖了单租户路径，没有跨租户调用方的断言

## 补什么新检查

- 新增 `scripts/check-gates.sh` 规则 / CI 跨租户回归套件 `tests/tenant-isolation.test.ts`
MD
out="$(run_full "$P")"; rc=$?
[ "$rc" -eq 0 ] && ok "完整事故复盘放行" || { no "完整事故复盘应放行（实际 ${rc}）"; dump_out "$out"; }
subst "$P/tasks/2026-12-27-inc/postmortem.md" 's/^- 新增 .*$/- 无/'
out="$(run_full "$P")"; rc=$?
[ "$rc" -ne 0 ] && ok "事故复盘未产出新检查被拦" || { no "事故复盘缺新检查应被拦（实际 ${rc}）"; dump_out "$out"; }
has "补什么新检查" "$out" "报出补什么新检查为空"

echo "== T-docs: 模板与角色文件文档核对 =="
has '## 验证预算' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含验证预算节"
has 'verification_budget:' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含 verification_budget 新格式标记"
has 'T3 选档理由' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含 T3 选档理由字段"
has 'verification_record:' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含 verification_record 新格式标记"
has '## 验证记录' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含验证记录节"
has '## 抖动登记' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含抖动登记节"
has '## 跑法声明' "$(cat "$TPL/docs/commands.md")" "commands 模板含四种跑法声明"
has '重跑预算上限 2 次' "$(cat "$TPL/AGENTS.md")" "AGENTS 含全量重跑预算"
has '## 范围对账' "$(cat "$TPL/tasks/_template/review.md")" "review 模板含范围对账节"
has '## 范围对账' "$(cat "$TPL/skills/pre-review/SKILL.md")" "pre-review 含范围对账节"
has 'scope_reconciled' "$(cat "$TPL/tasks/_template/review.md")" "review 模板含 scope_reconciled 新格式键"
has '风险接受: <批准人> / <YYYY-MM-DD>' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含结构化风险接受固定行说明"
has '记在下面的「## 结束状态」' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板 worktree 清理指向结束状态"
not 'worktree 清理结果也记在这里' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板不再把 worktree 清理指向下一步"
has '[id]' "$(cat "$TPL/tasks/_template/slice.md")" "slice 模板写清 [id] 按普通路径字符"
has '派发深度上限' "$(cat "$TPL/AGENTS.md")" "AGENTS 含派发深度上限"
has '派发深度上限' "$(cat "$TPL/docs/agents/架构师.md")" "架构师角色含派发深度上限"
has '派发深度上限' "$(cat "$TPL/docs/agents/执行者.md")" "执行者角色含派发深度上限"
has '派发深度上限' "$(cat "$TPL/docs/agents/验证者.md")" "验证者角色含派发深度上限"
has '【工具输出纪律】' "$(cat "$TPL/docs/agents/执行者.md")" "执行者含工具输出纪律节"
has '先省这里' "$(cat "$TPL/docs/agents/执行者.md")" "工具输出纪律正文含原文"
has 'online_service' "$(cat "$TPL/docs/project-profile.md")" "profile 模板含四键 online_service"
has 'existing_data' "$(cat "$TPL/docs/project-profile.md")" "profile 模板含四键 existing_data"
has 'auth' "$(cat "$TPL/docs/project-profile.md")" "profile 模板含 auth 键"
has 'public_release' "$(cat "$TPL/docs/project-profile.md")" "profile 模板含 public_release"
has '变更记录' "$(cat "$TPL/docs/project-profile.md")" "profile 模板含变更记录"
has '回滚命令' "$(cat "$TPL/docs/release.md")" "release 模板含回滚命令"
has '冒烟' "$(cat "$TPL/docs/release.md")" "release 模板含冒烟 / 观察"
has '分支保护' "$(cat "$TPL/docs/release.md")" "release 模板含分支保护设置指引"
has '补什么新检查' "$(cat "$TPL/tasks/_template/postmortem.md")" "postmortem 模板含补什么新检查"
has '越权' "$(cat "$TPL/skills/security-review/SKILL.md")" "security-review 含越权"
has '注入' "$(cat "$TPL/skills/security-review/SKILL.md")" "security-review 含注入"
has '密钥落盘' "$(cat "$TPL/skills/security-review/SKILL.md")" "security-review 含密钥落盘"
has '日志泄密' "$(cat "$TPL/skills/security-review/SKILL.md")" "security-review 含日志泄密"
has 'scripts/check-gates.sh' "$(cat "$TPL/.github/workflows/gates.yml")" "gates.yml 跑 check-gates 全量"
has 'pull_request' "$(cat "$TPL/.github/workflows/gates.yml")" "gates.yml 在 PR 触发"
has '## 发布影响' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含发布影响"
has '## 数据影响' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含数据影响"
has '## 非功能预算' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含非功能预算"
has '## 并行评估' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含并行评估"
has 'conditional_process:' "$(cat "$TPL/tasks/_template/plan.md")" "plan 模板含 conditional_process 标记"
has '## 发布记录' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含发布记录"
has '## 依赖登记' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含依赖登记"
has '## 安全审查' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含安全审查"
has '## CI 兜底' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含 CI 兜底"
has 'conditional_process:' "$(cat "$TPL/tasks/_template/journal.md")" "journal 模板含 conditional_process 标记"
has '依赖审计' "$(cat "$TPL/docs/commands.md")" "commands 模板含依赖审计命令位"
has '敏感路径' "$(cat "$TPL/docs/agents/任务分级.md")" "任务分级含敏感路径升级"
has 'security-review' "$(cat "$TPL/skills/pre-review/SKILL.md")" "pre-review 引用 security-review"
has '分支保护' "$(cat "$TPL/README.md")" "README 含分支保护指引"
has 'API 调用方' "$(cat "$TPL/skills/user-walkthrough/SKILL.md")" "user-walkthrough 含 API 调用方路径"
has '选型' "$(cat "$TPL/skills/research/SKILL.md")" "research 含选型触发"
has '截图基线' "$(cat "$TPL/skills/tdd/SKILL.md")" "tdd 含纯样式截图替代"
has '长期项目' "$(cat "$TPL/docs/adr/README.md")" "ADR 含长期项目条件化"

#@gate-test-footer
printf '\n结果: PASS %d / FAIL %d\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
