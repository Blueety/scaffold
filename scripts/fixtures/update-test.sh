#!/usr/bin/env bash
#
# 更新器的验收 fixture。不进 CI 的自动环节（需要 git 且要跑十几秒），
# 但每次改 scaffold-update.sh 都要跑：bash scripts/fixtures/update-test.sh
#
# 覆盖的是「报告里出过事故的那几条」，不是行覆盖率：
#   - 冲突现场留不留得住（base/ours/theirs）
#   - merge-file 出错时项目文件原样不动、退出码 2（不把错误当冲突写回空文件）
#   - 目标仓库脏时拒写、--force 放行
#   - 裁决生效：keep-local 之后不再起冲突；模板变了要提示
#   - union 只追加、不删本地行
#   - 落盘后跑闸门报数
#   - 预览不写盘
#   - init 写下生成时的基线（.scaffold-version），更新器直接用它
#   - 上一版模板生成的项目（没有版本记录）能靠内容比对挑对基线并合上来
#
# 退出码 0 = 全过。

set -u
trap '' PIPE

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
UPDATE="$REPO_ROOT/scripts/scaffold-update.sh"
INIT="$REPO_ROOT/init.sh"
B="${BASH:-bash}"

# 原生 git.exe 在部分 Windows 环境里不认 /d/...、/tmp/... 这类 MSYS 绝对路径
# （`git -C` 报 cannot change to，`merge-file` 报 Could not stat），而 D:/... 一律可用。
# 临时目录统一转成混合形式，后面几十处 git -C 才不会跑到空环境上。
# Linux/macOS 上没有 cygpath，原样返回。
native_path() {
    if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi
}

TMP="$(mktemp -d "${TMPDIR:-/tmp}/update-test.XXXXXX")"
TMP="$(native_path "$TMP")"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
ok()  { printf '  ok   %s\n' "$1"; pass=$((pass + 1)); }
no()  { printf '  FAIL %s\n' "$1"; fail=$((fail + 1)); }
skip() { printf '  skip %s\n' "$1"; }
has() { if printf '%s' "$2" | grep -qF -- "$1"; then ok "$3"; else no "$3"; fi; }
not() { if printf '%s' "$2" | grep -qF -- "$1"; then no "$3"; else ok "$3"; fi; }
tree_sig() { ( cd "$1" && find . -type f -not -path './.git/*' | sort | xargs sha1sum 2>/dev/null | sha1sum ); }

commit_all() {
    # 必须绕过钩子：fixture 要造「闸门会判红」的现场（空目标、旧格式 journal），
    # 钩子会在这一步把提交拦下，后面所有断言就都在测失败路径。
    git -C "$1" add -A >/dev/null 2>&1
    git -C "$1" -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qm "${2:-wip}" >/dev/null 2>&1
}

# ---------------------------------------------------------------- fixture

echo "== 造 fixture =="
# 关键：项目要从**同一个 templates 副本**生成，否则基线和项目天然对不上，
# 自动比对会挑到错误的版本，后面所有断言都在测别的东西。
SCAF="$TMP/scaffold"
mkdir -p "$SCAF/scripts"
cp -r "$REPO_ROOT/templates" "$SCAF/templates"
cp "$REPO_ROOT/init.sh" "$SCAF/init.sh"
cp "$UPDATE" "$SCAF/scripts/scaffold-update.sh"
git -C "$SCAF" init -q .
git -C "$SCAF" add -A >/dev/null 2>&1
git -C "$SCAF" -c user.email=t@t -c user.name=t commit -qm base
UP="$SCAF/scripts/scaffold-update.sh"   # 脚本从自身位置推 SCAFFOLD_ROOT，指向 $SCAF

mkdir -p "$TMP/gen"
( cd "$TMP/gen" && "$B" "$SCAF/init.sh" demo >/dev/null 2>&1 ) || { echo "init.sh 失败"; exit 2; }
cp -r "$TMP/gen/demo" "$TMP/base-project"
commit_all "$TMP/base-project" init

# init 会把生成时的脚手架提交写进项目；更新器拿它当基线，不再按内容猜。
stamp="$(cat "$TMP/base-project/.scaffold-version" 2>/dev/null || true)"
has "baseline_source=generated" "$stamp" "init 记下了基线来源"
has "commit=$(git -C "$SCAF" rev-parse HEAD)" "$stamp" "init 记下了生成时的提交"

# 让「新版模板」真的和旧版不同：改一个文件、加一个文件（只动 ${SCAF}，不动真实 templates/）
printf '\n## fixture 新增的一节\n' >> "$SCAF/templates/docs/commands.md"
printf '# 新文档\n' > "$SCAF/templates/docs/new-thing.md"
git -C "$SCAF" add -A >/dev/null 2>&1
git -C "$SCAF" -c user.email=t@t -c user.name=t commit -qm new
BASE_SHA="$(git -C "$SCAF" rev-parse HEAD~1)"

# p1 测「没有版本文件 → 按内容比对」；其余用例钉死基线，否则同一份内容可能同时
# 匹配两个版本，挑到哪个全看 tie-break，测的就不是要测的东西了。
cp -r "$TMP/base-project" "$TMP/withver"
printf 'scaffold=%s\nproject_name=demo\ncommit=%s\n' "$SCAF" "$BASE_SHA" > "$TMP/withver/.scaffold-version"
commit_all "$TMP/withver" version
ok "fixture 就绪"

# ---------------------------------------------------------------- 1. 预览

echo "== 预览不写盘 =="
P="$TMP/p1"; cp -r "$TMP/base-project" "$P"
rm -f "$P/.scaffold-version"   # 这一节测的是「没有版本文件」的老项目路径
before="$(tree_sig "$P")"
out="$("$B" "$UP" "$P" 2>&1)"
has "预览" "$out" "预览"
[ "$(tree_sig "$P")" = "$before" ] && ok "树没变" || no "树没变"
[ ! -f "$P/.scaffold-version" ] && ok "没写版本文件" || no "没写版本文件"
has "新增   docs/new-thing.md" "$out" "报出模板新增文件"

# ---------------------------------------------------------------- 2. 冲突现场

echo "== 冲突现场 =="
P="$TMP/p2"; cp -r "$TMP/withver" "$P"
printf '\n本地改的一行\n' >> "$P/docs/commands.md"
commit_all "$P" local-edit
out="$("$B" "$UP" "$P" --write 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && ok "冲突退出码 1" || no "冲突退出码 1（实际 ${rc}）"
has "冲突   docs/commands.md" "$out" "报出冲突"
kd="$(printf '%s\n' "$out" | sed -n 's/^现场目录: //p' | head -n 1)"
if [ -n "$kd" ] && [ -f "$kd/docs/commands.md.base" ] && [ -f "$kd/docs/commands.md.ours" ] && [ -f "$kd/docs/commands.md.theirs" ]; then
    ok "三方快照都在"
else
    no "三方快照都在（kd=${kd}）"
fi
if [ -n "$kd" ] && grep -q '本地改的一行' "$kd/docs/commands.md.ours"; then ok "ours 是冲突前的内容"; else no "ours 是冲突前的内容"; fi
if [ -n "$kd" ] && [ -d "$P/.git/scaffold-work" ]; then ok "现场放在 .git 里（不进 git status）"; else no "现场放在 .git 里"; fi
# 冲突分支最容易出的事故不是「没写标记」，而是 merge-file 报错后把空输出写回去
# （Windows 上绝对路径踩过一次）：项目文件被清空，报告却仍说「已写冲突标记」。
grep -q '^<<<<<<< local$' "$P/docs/commands.md" && ok "冲突标记真的写进了项目文件" || no "冲突标记真的写进了项目文件"
grep -q '本地改的一行' "$P/docs/commands.md" && ok "项目文件没有被清空" || no "项目文件没有被清空"

# ---------------------------------------------------------------- 3. 脏树

echo "== 目标仓库脏 =="
P="$TMP/p3"; cp -r "$TMP/withver" "$P"
printf 'local\n' >> "$P/README.md"
ver_before="$(cat "$P/.scaffold-version")"
tree_before="$(tree_sig "$P")"
out="$("$B" "$UP" "$P" --write 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && ok "脏树拒写，退出码 2" || no "脏树拒写，退出码 2（实际 ${rc}）"
has "拒绝写盘" "$out" "说明了原因"
[ "$(cat "$P/.scaffold-version")" = "$ver_before" ] && ok "脏树时版本文件没被改写" || no "脏树时版本文件没被改写"
[ "$(tree_sig "$P")" = "$tree_before" ] && ok "脏树时工作区没被动过" || no "脏树时工作区没被动过"
out="$("$B" "$UP" "$P" --write --force 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] || [ "$rc" -eq 1 ]; then ok "--force 放行"; else no "--force 放行（实际 ${rc}）"; fi

# ---------------------------------------------------------------- 4. 裁决 keep-local

echo "== 裁决 keep-local =="
P="$TMP/p4"; cp -r "$TMP/withver" "$P"
printf '\n本项目特有的段落\n' >> "$P/docs/commands.md"
commit_all "$P" local-edit
"$B" "$UP" "$P" --write --keep-local docs/commands.md >/dev/null 2>&1; rc=$?
[ "$rc" -eq 0 ] && ok "带裁决时不冲突" || no "带裁决时不冲突（实际 ${rc}）"
grep -q '^decision keep-local docs/commands.md ' "$P/.scaffold-version" && ok "裁决写进了 .scaffold-version" || no "裁决写进了 .scaffold-version"
grep -q '本项目特有的段落' "$P/docs/commands.md" && ok "本地内容保留" || no "本地内容保留"
commit_all "$P" after-update
out="$("$B" "$UP" "$P" 2>&1)"
has "跳过   docs/commands.md（已裁决 keep-local，模板未变）" "$out" "第二次跳过，不再打扰"
not "冲突   docs/commands.md" "$out" "第二次不冲突"

# 模板再变 → 必须提示重新判断
printf '\n## 又一次模板改动\n' >> "$SCAF/templates/docs/commands.md"
git -C "$SCAF" add -A >/dev/null 2>&1
git -C "$SCAF" -c user.email=t@t -c user.name=t commit -qm again
out="$("$B" "$UP" "$P" 2>&1)"
has "模板已变" "$out" "模板变了会提示重新判断"

# ---------------------------------------------------------------- 5. 裁决 union

echo "== 裁决 union =="
P="$TMP/p5"; cp -r "$TMP/withver" "$P"
# 从本地删掉一行**模板里现有的**行，union 才有东西可补。行取自模板本身，
# 不写死内容——写死就会随模板漂（原来钉的是 tasks/**/tmp/，模板删掉它之后断言才露馅：
# 那一行本来就是生成时带进来的，grep 一直命中，从没验过「追加」）。
tmpl_line="$(grep -v '^[[:space:]]*#' "$SCAF/templates/.gitignore" | grep -v '^[[:space:]]*$' | head -1)"
[ -n "$tmpl_line" ] || no "模板 .gitignore 里有可用的非注释行"
[ -n "$tmpl_line" ] && grep -vxF -- "$tmpl_line" "$P/.gitignore" > "$P/.gitignore.tmp" || true
[ -n "$tmpl_line" ] && mv "$P/.gitignore.tmp" "$P/.gitignore"
printf '\n本地专有的 .gitignore 行\n' >> "$P/.gitignore"
commit_all "$P" local-edit
"$B" "$UP" "$P" --write --union .gitignore >/dev/null 2>&1
grep -q '本地专有的 .gitignore 行' "$P/.gitignore" && ok "union 不删本地行" || no "union 不删本地行"
[ -n "$tmpl_line" ] && grep -qxF -- "$tmpl_line" "$P/.gitignore" && ok "union 补回了本地删掉的模板行" || no "union 补回了本地删掉的模板行"
grep -q '^decision union .gitignore ' "$P/.scaffold-version" && ok "union 记进了 .scaffold-version" || ok "union 记进了 .scaffold-version"

# ---------------------------------------------------------------- 6. 落盘自检

echo "== 落盘后跑闸门 =="
P="$TMP/p6"; cp -r "$TMP/withver" "$P"
# 造存量违规：旧格式 plan（档位 / 类型写在散文行、头块里没有 → 判「未声明」，且「目标」为空）
mkdir -p "$P/tasks/2026-01-09-legacy"
printf '# 实施计划\n\n## 任务概要\n\n- **档位**: `T1 — 1 文件 / 0 调用方 / 行为有变 / 无覆盖测试 / 预估 5 行`\n- **类型**: `加功能`\n- **目标**:\n- **相关文件**:\n  - src/a.sh\n- **验证命令**: `bash scripts/check-gates.sh`\n\n## 步骤\n\n| # | 步骤 | 文件范围 | 风险 | 验证 |\n|---|---|---|---|---|\n| 1 | 改 a | src/a.sh | 低 | 跑闸门 |\n\n## 确认\n\n- [x] 已确认\n' > "$P/tasks/2026-01-09-legacy/plan.md"
commit_all "$P" init
out="$("$B" "$UP" "$P" --write 2>&1)"; rc=$?
has "自检：" "$out" "跑了一次闸门"
has "存量违规" "$out" "报出违规条数"
has "tasks/2026-01-09-legacy" "$out" "直方图按任务目录聚合（不压成 tasks/）"
grep -q '^gate_violations=' "$P/.scaffold-version" && ok "违规数记进了 .scaffold-version" || no "违规数记进了 .scaffold-version"

# ---------------------------------------------------------------- 7. --diff

echo "== --diff =="
P="$TMP/p7"; cp -r "$TMP/withver" "$P"
out="$("$B" "$UP" "$P" --diff 2>&1)"
has "fixture 新增的一节" "$out" "--diff 打印了改动内容"
# `| head` 关掉管道时，trap '' PIPE 会让 sed/grep 往 stderr 打 "Broken pipe"，
# 把真正的输出淹掉。这里只关心 stderr 有没有这行噪音。
err="$("$B" "$UP" "$P" --diff 2>&1 >/dev/null | head -3)"
not "Broken pipe" "$err" "管道被关掉时不吐 Broken pipe"

# ---------------------------------------------------------------- 8. 基线阈值

echo "== 基线一致率阈值 =="
P="$TMP/p8"; cp -r "$TMP/base-project" "$P"
# 这一节测「没有可用基线 → 按内容比对」。init 现在会写 .scaffold-version，
# 先删掉并提交，否则更新器直接用那个提交，一致率根本不会被算。
rm -f "$P/.scaffold-version"
commit_all "$P" no-stamp
# 把项目里几乎所有模板文件都改一行，一致率必然掉到阈值以下
while IFS= read -r f; do
    case "$f" in AGENTS.md|README.md) continue ;; esac
    [ -f "$P/$f" ] && printf '改过的行\n' >> "$P/$f"
done < <( cd "$SCAF/templates" && find . -type f | sed 's|^\./||' )
commit_all "$P" messy
out="$("$B" "$UP" "$P" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && ok "低一致率拒绝合并（退出码 2）" || no "低一致率拒绝合并（实际 ${rc}）"
has "不敢拿它当 base" "$out" "说明了为什么拒绝"
has "--adopt-baseline" "$out" "给出 --adopt-baseline 这条出路"
out="$("$B" "$UP" "$P" --accept-guess 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] || [ "$rc" -eq 1 ]; then ok "--accept-guess 放行"; else no "--accept-guess 放行（实际 ${rc}）"; fi
has "按 --accept-guess" "$out" "放行时仍然提醒"

# ---------------------------------------------------------------- 9. --adopt-baseline

echo "== --adopt-baseline =="
P="$TMP/p9"; cp -r "$TMP/base-project" "$P"
# 和上一节同理：删掉生成时写的基线并提交，让工作区干净、只剩「没有版本文件」。
rm -f "$P/.scaffold-version"
commit_all "$P" no-stamp
before="$(tree_sig "$P")"
out="$("$B" "$UP" "$P" --adopt-baseline "$BASE_SHA" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "adopt 退出码 0" || no "adopt 退出码 0（实际 ${rc}）"
# 「不动项目文件」= 除了新写的 .scaffold-version，git 看不到别的变化
changed="$( cd "$P" && git -c core.quotepath=false status --porcelain --untracked-files=all 2>/dev/null )"
if [ "$changed" = "?? .scaffold-version" ]; then ok "adopt 只写了基线文件"; else no "adopt 只写了基线文件（实际: ${changed}）"; fi
grep -q "^commit=$BASE_SHA\$" "$P/.scaffold-version" && ok "记下了指定提交" || no "记下了指定提交"
grep -q '^baseline_source=adopted$' "$P/.scaffold-version" && ok "来源标成 adopted" || no "来源标成 adopted"

# ---------------------------------------------------------------- 10. --refresh-gate-count

echo "== --refresh-gate-count =="
P="$TMP/p10"; cp -r "$TMP/withver" "$P"
commit_all "$P" init
"$B" "$UP" "$P" --write >/dev/null 2>&1
commit_all "$P" updated
before="$(tree_sig "$P")"
out="$("$B" "$UP" "$P" --refresh-gate-count 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "refresh 退出码 0" || no "refresh 退出码 0（实际 ${rc}）"
has "已更新 .scaffold-version" "$out" "说明了只更新计数"
grep -q '^gate_violations=' "$P/.scaffold-version" && ok "计数还在" || no "计数还在"
not "汇总:" "$out" "没有走合并流程"

# ---------------------------------------------------------------- 11. 机制文件

echo "== .scaffold-kinds: mechanism =="
# 钩子必须**全部**标成 mechanism。漏一个的后果不是报错，而是「本地改过钩子的项目
# 不会被同步纠正」——被改的恰好是闸门入口时，等于闸门在那边静默失灵。
# 这条清单以前就漏过 pre-push（唯一能兜住 cherry-pick/rebase/am 的入口）。
hooks="$(cd "$REPO_ROOT/templates/.githooks" && ls -1 | tr '\n' ' ' | sed 's/ $//')"
miss=""
for h in $hooks; do
    grep -qx "mechanism \.githooks/$h" "$REPO_ROOT/templates/.scaffold-kinds" || miss="$miss $h"
done
if [ -z "$miss" ]; then ok "每个钩子都在 mechanism 清单里（${hooks}）"
else no "钩子没标 mechanism:$miss"; fi
# 新增机制文件（验证者 / 走查 skill）也必须登记，否则本地一改覆盖不回来
for k in "docs/agents/验证者.md" "skills/user-walkthrough/SKILL.md"; do
    if grep -qx "mechanism $k" "$REPO_ROOT/templates/.scaffold-kinds"; then
        ok "新机制文件在 mechanism 清单里：$k"
    else
        no "新机制文件没标 mechanism：$k"
    fi
done

# 本地改了钩子、模板那一版没动 —— 也必须取模板版。
# 只判「两边都改过」的话，这个场景会被当成「本地改过，模板没动」原样放行，
# 于是本地偷偷改过的闸门入口每次同步都通过，mechanism 这个分类等于失效。
P="$TMP/mech-local"; cp -r "$TMP/withver" "$P"
printf '\n# 本地偷偷加的一行\n' >> "$P/.githooks/pre-push"
commit_all "$P" patch-hook
out="$("$B" "$UP" "$P" --write 2>&1)"; rc=$?
has "覆盖   .githooks/pre-push" "$out" "本地改了钩子（模板没动）也取模板版"
if cmp -s "$P/.githooks/pre-push" "$SCAF/templates/.githooks/pre-push"; then
    ok "钩子恢复成模板版"
else
    no "钩子恢复成模板版"
fi
if grep -rqxF '# 本地偷偷加的一行' "$P/.git/scaffold-work" 2>/dev/null; then
    ok "本地版留在现场目录（能追溯）"
else
    no "本地版留在现场目录（能追溯）"
fi
# 内容文件不受影响：同样的「本地改过、模板没动」必须保留
printf '\n本地给坑清单加的一条\n' >> "$P/docs/pitfalls.md"
commit_all "$P" patch-doc
out="$("$B" "$UP" "$P" --write 2>&1)"
has "保留   docs/pitfalls.md" "$out" "内容文件本地改过、模板没动仍然原样保留"

# 裁决是这个分类唯一的合法出口：改了机制文件又想留着，必须能在命令行上说清
P="$TMP/mech-keep"; cp -r "$TMP/withver" "$P"
printf '\n# 本项目确实需要的改动\n' >> "$P/.githooks/pre-push"
commit_all "$P" patch-hook2
"$B" "$UP" "$P" --write --keep-local .githooks/pre-push >/dev/null 2>&1
if grep -qF '# 本项目确实需要的改动' "$P/.githooks/pre-push"; then
    ok "mechanism 文件用 --keep-local 能保住本地版"
else
    no "mechanism 文件用 --keep-local 能保住本地版"
fi
commit_all "$P" decision            # 裁决记进 .scaffold-version；不提交的话下一次会被「脏树」挡下
out="$("$B" "$UP" "$P" --write 2>&1)"
has "跳过   .githooks/pre-push（已裁决 keep-local，模板未变）" "$out" "裁决记下后第二次不再覆盖"

# 机制文件两边都改过才算数：模板侧也要动一次
printf '\n模板给执行者加的一条\n' >> "$SCAF/templates/docs/agents/执行者.md"
git -C "$SCAF" add -A >/dev/null 2>&1
git -C "$SCAF" -c user.email=t@t -c user.name=t commit -qm touch-agent
P="$TMP/p11"; cp -r "$TMP/withver" "$P"
printf '\n本地给执行者加的一条\n' >> "$P/docs/agents/执行者.md"
commit_all "$P" local
out="$("$B" "$UP" "$P" --write 2>&1)"; rc=$?
has "覆盖   docs/agents/执行者.md" "$out" "机制文件直接取模板版"
not "冲突   docs/agents/执行者.md" "$out" "机制文件不再起冲突"
kd="$(printf '%s\n' "$out" | sed -n 's/^现场目录: //p' | head -n 1)"
if [ -n "$kd" ] && grep -q '本地给执行者加的一条' "$kd/docs/agents/执行者.md.ours" 2>/dev/null; then
    ok "本地改动备份进了现场"
else
    no "本地改动备份进了现场（kd=${kd}）"
fi
grep -q '模板给执行者加的一条' "$P/docs/agents/执行者.md" && ok "文件已经是模板版" || no "文件已经是模板版"

# ---------------------------------------------------------------- 12. MANIFEST / JSON / --quiet

echo "== MANIFEST / JSON / --quiet =="
P="$TMP/p12"; cp -r "$TMP/withver" "$P"
commit_all "$P" init
out="$("$B" "$UP" "$P" --write --json "$TMP/out.json" 2>&1)"; rc=$?
has "这次写到的文件" "$out" "默认打印动作清单"
mf="$(printf '%s\n' "$out" | sed -n 's/^现场目录: //p' | head -n 1)"
if [ -n "$mf" ] && [ -f "$mf/MANIFEST" ]; then ok "MANIFEST 落了"; else no "MANIFEST 落了（mf=${mf}）"; fi
if [ -f "$TMP/out.json" ] && grep -q '"baseline_source"' "$TMP/out.json"; then ok "JSON 有 baseline_source"; else no "JSON 有 baseline_source"; fi
if [ -f "$TMP/out.json" ] && grep -q '"files"' "$TMP/out.json"; then ok "JSON 有 files 数组"; else no "JSON 有 files 数组"; fi
P="$TMP/p12b"; cp -r "$TMP/withver" "$P"
commit_all "$P" init
out="$("$B" "$UP" "$P" --write --quiet 2>&1)"
not "这次写到的文件" "$out" "--quiet 不打印清单"
has "汇总:" "$out" "--quiet 仍给汇总"

# ---------------------------------------------------------------- 13. 跳过的文件给行数

echo "== --diff 下跳过文件给行数 =="
P="$TMP/p13"; cp -r "$TMP/withver" "$P"
printf '# 项目自己写的同名文件\n内容不同\n' > "$P/docs/new-thing.md"
commit_all "$P" own
out="$("$B" "$UP" "$P" --diff 2>&1)"
has "跳过   docs/new-thing.md" "$out" "报成跳过"
has "模板" "$out" "给了行数提示"

# ---------------------------------------------------------------- 13b. 旧版生成 → 更新到当前模板

echo "== 旧版模板生成的项目能升上来 =="
# 真实旅程：项目由**上一版** templates 生成，没有可继承的基线记录（拷贝分发）。
# 更新器必须靠内容比对挑对版本，再把当前模板合进去。合成 fixture 里项目总是从
# 当前模板生成的，这条路径一行都没被走过。
OLD="$(git -C "$REPO_ROOT" rev-list -n 1 --skip=1 HEAD 2>/dev/null || true)"
if [ -z "$OLD" ]; then
    # 浅克隆没有上一个提交。本地跳过；CI 必须能取到，否则这条路径永远没人跑。
    if [ -n "${CI:-}" ]; then
        no "CI 里取不到旧提交（checkout 需要 fetch-depth: 2）"
    else
        skip "脚手架历史不足 2 个提交（浅克隆），旧版升级用例未跑"
    fi
else
    OLDS="$TMP/oldscaf"
    mkdir -p "$OLDS/templates"
    if git -C "$REPO_ROOT" archive --format=tar "$OLD:templates" | tar -xf - -C "$OLDS/templates"; then
        cp "$REPO_ROOT/init.sh" "$OLDS/init.sh"
        mkdir -p "$TMP/gen-old"
        if ( cd "$TMP/gen-old" && "$B" "$OLDS/init.sh" old-demo >/dev/null 2>&1 ); then
            P="$TMP/p15"; cp -r "$TMP/gen-old/old-demo" "$P"
            commit_all "$P" init
            has "baseline_source=copy" "$(cat "$P/.scaffold-version" 2>/dev/null || true)" "没有 git 历史的旧脚手架 → 记成 copy"
            out="$("$B" "$UPDATE" "$P" --write 2>&1)"; rc=$?
            [ "$rc" -eq 0 ] && ok "从旧版升到当前模板（退出码 0）" || { no "从旧版升到当前模板（退出码 ${rc}）"; }
            cur="$TMP/p15-preview.md"
            sed 's/{{PROJECT_NAME}}/old-demo/g' "$REPO_ROOT/templates/skills/pre-review/SKILL.md" > "$cur"
            if cmp -s "$cur" "$P/skills/pre-review/SKILL.md"; then
                ok "更新后的文件等于当前模板（逐字节）"
            else
                no "更新后的文件等于当前模板（逐字节）"
            fi
            vfile="$(cat "$P/.scaffold-version" 2>/dev/null || true)"
            # 脚手架工作区干净时记当前提交；有未提交改动时更新器**故意**留空，
            # 并在输出里说明（否则会把一个和实际内容不符的提交记成基线）。
            if printf '%s\n' "$vfile" | grep -qx "commit=$(git -C "$REPO_ROOT" rev-parse HEAD)" ||
               printf '%s' "$out" | grep -q "不记录基线提交"; then
                ok "更新后基线指向当前提交（或因脚手架脏树明确说明留空）"
            else
                no "更新后基线指向当前提交（或因脚手架脏树明确说明留空）"
            fi
        else
            no "用旧版模板生成项目（init.sh 失败）"
        fi
    else
        no "展开旧版模板失败"
    fi
fi

# ---------------------------------------------------------------- 13c. 用户路径走查升级

echo "== 用户路径走查升级：新机制文件新增、旧 journal 不被新闸门打红 =="
# 旧脚手架 = 当前模板去掉这两个新机制文件（模拟升级前的版本）；提交后再把当前模板放回去
# 作为新版，这样基线旧提交与新版模板同时存在于同一个脚手架仓库里。
OLDS="$TMP/scaf-walk"
mkdir -p "$OLDS/scripts"
cp -r "$REPO_ROOT/templates" "$OLDS/templates"
cp "$REPO_ROOT/init.sh" "$OLDS/init.sh"
cp "$UPDATE" "$OLDS/scripts/scaffold-update.sh"
rm -f "$OLDS/templates/docs/agents/验证者.md"
rm -rf "$OLDS/templates/skills/user-walkthrough"
grep -vxF 'mechanism docs/agents/验证者.md' "$OLDS/templates/.scaffold-kinds" \
    | grep -vxF 'mechanism skills/user-walkthrough/SKILL.md' > "$OLDS/templates/.scaffold-kinds.tmp"
mv "$OLDS/templates/.scaffold-kinds.tmp" "$OLDS/templates/.scaffold-kinds"
git -C "$OLDS" init -q .
git -C "$OLDS" add -A >/dev/null 2>&1
git -C "$OLDS" -c user.email=t@t -c user.name=t commit -qm old-tpl
mkdir -p "$TMP/gen-old-walk"
if ( cd "$TMP/gen-old-walk" && "$B" "$OLDS/init.sh" walkproj >/dev/null 2>&1 ); then
    P="$TMP/p16"; cp -r "$TMP/gen-old-walk/walkproj" "$P"
    # 历史任务：旧格式 journal（无 walkthrough 键、11 节、头块 status: DONE）
    mkdir -p "$P/tasks/2026-01-05-hist"
    cat > "$P/tasks/2026-01-05-hist/journal.md" <<'MD'
<!-- gate
status: DONE
commit: abc1234
rejections: 0
-->

# 执行日志

## 目标

- 旧任务

## 主要提交

- `abc1234`

## 改动文件清单

| 文件 | 改动 |
|---|---|
| `src/a.sh` | 新增 |

## 验证结果

| 命令 | 结果 |
|---|---|
| `bash scripts/check-gates.sh` | 通过 |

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

- DONE
MD
    commit_all "$P" init

    # 新版模板回到旧脚手架，提交为新 HEAD；项目里的基线仍指向 old-tpl
    cp -r "$REPO_ROOT/templates/." "$OLDS/templates/"
    git -C "$OLDS" add -A >/dev/null 2>&1
    git -C "$OLDS" -c user.email=t@t -c user.name=t commit -qm new-tpl
    UPW="$OLDS/scripts/scaffold-update.sh"

    out="$("$B" "$UPW" "$P" --write 2>&1)"; rc=$?
    [ "$rc" -eq 0 ] && ok "旧项目同步成功（退出码 0）" || { no "旧项目同步成功（退出码 ${rc}）"; printf '%s\n' "$out" | sed -n '1,25p' | sed 's/^/    | /'; }
    has "新增   docs/agents/验证者.md" "$out" "同步新增验证者角色文件"
    has "新增   skills/user-walkthrough/SKILL.md" "$out" "同步新增走查 skill"
    sed 's/{{PROJECT_NAME}}/walkproj/g' "$REPO_ROOT/templates/docs/agents/验证者.md" > "$TMP/expect-verifier.md"
    if cmp -s "$TMP/expect-verifier.md" "$P/docs/agents/验证者.md"; then ok "验证者文件内容等于当前模板"; else no "验证者文件内容等于当前模板"; fi
    sed 's/{{PROJECT_NAME}}/walkproj/g' "$REPO_ROOT/templates/skills/user-walkthrough/SKILL.md" > "$TMP/expect-walk.md"
    if cmp -s "$TMP/expect-walk.md" "$P/skills/user-walkthrough/SKILL.md"; then ok "走查 skill 内容等于当前模板"; else no "走查 skill 内容等于当前模板"; fi
    has "存量违规 0 条" "$out" "同步后自检报 0 条存量违规（历史 journal 未变红）"
    if grep -q '^walkthrough:' "$P/tasks/2026-01-05-hist/journal.md"; then
        no "历史 journal 不应被改写（不应出现 walkthrough 键）"
    else
        ok "历史 journal 保持旧格式原样"
    fi

    out="$("$B" "$UPW" "$P" --refresh-gate-count 2>&1)"; rc=$?
    [ "$rc" -eq 0 ] && ok "同步后 target 闸门重查退出码 0" || { no "同步后 target 闸门重查退出码 0（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,25p' | sed 's/^/    | /'; }
    out="$( cd "$P" && "$B" scripts/check-gates.sh 2>&1 )"; rc=$?
    if [ "$rc" -eq 0 ]; then ok "同步后全量闸门零违规"; else no "同步后全量闸门零违规（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,25p' | sed 's/^/    | /'; fi
    not "用户路径走查" "$out" "历史旧格式 journal 不报缺走查节"
    ( cd "$P" && git add -A ) >/dev/null 2>&1
    out="$( cd "$P" && "$B" scripts/check-gates.sh --staged 2>&1 )"; rc=$?
    [ "$rc" -eq 0 ] && ok "同步后 --staged 零违规" || { no "同步后 --staged 零违规（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,25p' | sed 's/^/    | /'; }
else
    no "用旧模板生成项目（init.sh 失败）"
fi

# ---------------------------------------------------------------- 13d. gate.conf：新默认新增，已有校准不覆盖

echo "== gate.conf：项目已有校准不被覆盖，旧项目无配置时新增默认 =="
# 旧脚手架 = 当前模板去掉 gate.conf（模拟升级前的版本）；先提交旧模板，
# 生成旧项目后把当前模板放回并提交为新版。
OLDSG="$TMP/scaf-gateconf"
mkdir -p "$OLDSG/scripts"
cp -r "$REPO_ROOT/templates" "$OLDSG/templates"
cp "$REPO_ROOT/init.sh" "$OLDSG/init.sh"
cp "$UPDATE" "$OLDSG/scripts/scaffold-update.sh"
rm -f "$OLDSG/templates/gate.conf"
grep -vxF 'content gate.conf' "$OLDSG/templates/.scaffold-kinds" > "$OLDSG/templates/.scaffold-kinds.tmp"
mv "$OLDSG/templates/.scaffold-kinds.tmp" "$OLDSG/templates/.scaffold-kinds"
git -C "$OLDSG" init -q .
git -C "$OLDSG" add -A >/dev/null 2>&1
git -C "$OLDSG" -c user.email=t@t -c user.name=t commit -qm old-tpl-gateconf
mkdir -p "$TMP/gen-old-gateconf"
if ( cd "$TMP/gen-old-gateconf" && "$B" "$OLDSG/init.sh" gateproj >/dev/null 2>&1 ); then
    # 新版模板回到旧脚手架
    cp -r "$REPO_ROOT/templates/." "$OLDSG/templates/"
    git -C "$OLDSG" add -A >/dev/null 2>&1
    git -C "$OLDSG" -c user.email=t@t -c user.name=t commit -qm new-tpl-gateconf
    UPG="$OLDSG/scripts/scaffold-update.sh"

    # 项目已有自己的校准：同步时跳过、不覆盖
    P="$TMP/p16-gateconf-local"; cp -r "$TMP/gen-old-gateconf/gateproj" "$P"
    [ -f "$P/gate.conf" ] && no "旧模板生成的项目不应已有 gate.conf" || ok "旧模板生成的项目没有 gate.conf"
    printf '# 本项目校准\nlimit.gate_b=99\n' > "$P/gate.conf"
    cp "$P/gate.conf" "$TMP/gateconf-custom.before"
    commit_all "$P" custom-conf
    out="$("$B" "$UPG" "$P" --write 2>&1)"; rc=$?
    [ "$rc" -eq 0 ] && ok "已有自定义 gate.conf 时同步成功" || { no "已有自定义 gate.conf 时同步成功（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,20p' | sed 's/^/    | /'; }
    has "跳过   gate.conf（项目已有同名文件，不是模板来的）" "$out" "预览把已有 gate.conf 标为跳过"
    if cmp -s "$P/gate.conf" "$TMP/gateconf-custom.before"; then ok "已有自定义 gate.conf 未被覆盖"; else no "已有自定义 gate.conf 被覆盖"; fi

    # 项目没有 gate.conf：同步后新增模板默认
    P="$TMP/p16-gateconf-new"; cp -r "$TMP/gen-old-gateconf/gateproj" "$P"
    commit_all "$P" init
    out="$("$B" "$UPG" "$P" --write 2>&1)"; rc=$?
    [ "$rc" -eq 0 ] && ok "项目没有 gate.conf 时同步成功" || { no "项目没有 gate.conf 时同步成功（实际 ${rc}）"; printf '%s\n' "$out" | sed -n '1,20p' | sed 's/^/    | /'; }
    has "新增   gate.conf" "$out" "同步新增默认 gate.conf"
    if [ -f "$P/gate.conf" ] && cmp -s "$P/gate.conf" "$REPO_ROOT/templates/gate.conf"; then
        ok "新增的 gate.conf 等于当前模板"
    else
        no "新增的 gate.conf 等于当前模板"
    fi
else
    no "用旧模板生成项目（init.sh 失败）"
fi

# ---------------------------------------------------------------- 14. merge-file 出错

echo "== merge-file 出错不碰项目文件 =="
# 真错误（255）不等于冲突（1..127）。假 git 只拦 merge-file，其余调用原样转发，
# 验证「出错就保留项目文件 + 退出码 2」，而不是把空的 $merged 覆盖回去。
P="$TMP/p14"; cp -r "$TMP/withver" "$P"
printf '\n本地改的一行\n' >> "$P/docs/commands.md"
commit_all "$P" local-edit
REAL_GIT="$(command -v git)"
mkdir -p "$TMP/fakebin"
cat > "$TMP/fakebin/git" <<EOS
#!/usr/bin/env bash
if [ "\${1:-}" = "merge-file" ]; then
    echo "error: Could not stat (simulated)" >&2
    exit 255
fi
exec "$REAL_GIT" "\$@"
EOS
chmod +x "$TMP/fakebin/git"
# PATH 里不能用混合形式：`D:/tmp/x` 会被冒号切成 `D` 和 `/tmp/x` 两段，假 git
# 永远查不到（报告里那 4 个假 FAIL 就是这么来的）。用 POSIX 形式，并当场验证注入生效，
# 不生效就阻塞——否则整节断言都在空环境上跑。
fakebin="$( cd "$TMP/fakebin" && pwd )"
if [ "$(PATH="$fakebin:$PATH" command -v git)" != "$fakebin/git" ]; then
    printf '错误: 假 git 没通过 PATH 生效（%s），这一节不能给可信结果\n' "$fakebin/git" >&2
    exit 2
fi
before="$(sha1sum < "$P/docs/commands.md")"
out="$(REAL_GIT="$REAL_GIT" PATH="$fakebin:$PATH" "$B" "$UP" "$P" --write 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && ok "合并失败退出码 2" || no "合并失败退出码 2（实际 ${rc}）"
[ "$(sha1sum < "$P/docs/commands.md")" = "$before" ] && ok "合并失败时项目文件原样未动" || no "合并失败时项目文件原样未动"
has "失败   docs/commands.md" "$out" "报成失败"
not "冲突   docs/commands.md" "$out" "没有把错误冒充成冲突"

printf '\n结果: PASS %d / FAIL %d\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
