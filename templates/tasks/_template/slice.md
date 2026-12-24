<!-- gate
type:
tier:
status:
commit:
delivery:
verification:
-->

# 切片

> 大需求装不进单个会话时，一个切片一个文件，放在任务目录下：`01-schema.md`、`02-api.md`。
> 拆解规则见 `tasks/README.md`。由 Agent 在只读分析后填写，人确认后再实施。

<!-- 机器字段只有这一个写法：文件第一行的 gate 头块，一行一键 `键: 值`（半角冒号 + 一个空格）。
     `type:` ∈ slice / decision（切片 = 「已经知道怎么做」的活；decision = 「待决策的问题」。
     判据是「能不能现在就把问题精确表述出来」，见 tasks/README.md。这个值决定下面哪一节必填）。
     `tier:` ∈ T0–T3；`status:` ∈ pending / in_progress / completed / cancelled；`commit:` = 完成时的 SHA。
     `delivery:` ∈ undelivered / partial / delivered；`verification:` ∈ unchecked / isolated / end_to_end。
     `status: completed` 时 delivery 必须是 delivered 且 verification 必须填；`pending` / `in_progress` 可留空。
     `status: cancelled` 时正文「取消原因」必填。
     旧切片（没有 delivery / verification 键）按旧格式豁免；不要删键来伪装旧格式。
     头块里留空 = 还没填；写歪了闸门会报违规并给出正确写法。 -->

## 切片必填

<!-- type = slice 时填这一节；type = decision 时整节留空。 -->

- **优先级**: P0
  <!-- P0 / P1 / P2。优先级 ≠ 可执行性：P0 也可能被前置切片挡着，
       那时它还不是「任务前沿」（所有前置都做完的那几张）。 -->
- **完成后可以看到什么**:
   <!-- 一句可演示的话——做完这条，打开什么、看到什么 -->
- **完成标准**:
   <!-- 命令或可观察现象，不是「功能正常」 -->
- **文件范围**:
   <!-- 每行一个路径，不许 glob；目录以 / 结尾。
       只拦真正的 glob：`*` / `?`、`{a,b}` 花括号展开、带范围或否定的字符类（如 `[a-z]` / `[!0-9]`）；
       Next.js / Astro 的 `[id]`、`[...slug]` 这类方括号动态段按普通路径字符处理。
        允许重叠的锁文件 / barrel / 配置以 `shared:` 开头（例：`shared: package-lock.json`），
       合并时串行处理并写明说明。非 shared 范围与其他切片重叠会被闸门拦下：
       重新切分 / 加依赖串行化 / 标 shared。 -->
  <!-- 与 plan.md 的「相关文件」不同：那个是任务级，这个是切片级。
       两个切片要改同一个文件，通常说明切片切得不干净，值得回头看一眼。 -->
- **被谁挡**: 无
   <!-- 只写真正卡住它的前置切片编号（1–2 位数字，如 `01`、`01, 02`），没有就写「无」；
        日期 / ADR 号等其它数字不会被当成依赖。 -->
- **worktree**:
  <!-- T2 / T3 并行切片由协调者填 `../<项目名>-worktrees/<切片名>`；T1 / 串行任务留空或写「无」。 -->
- **分支**:
  <!-- 对应 worktree 的 Git 分支名；T1 / 串行任务留空或写「无」。 -->
- **取消原因**:
  <!-- 仅 status: cancelled 时必填：为什么取消、范围怎么变化。 -->

## 决策条目必填

<!-- type = decision 时填这一节；type = slice 时整节留空。 -->

- **问题**:
  <!-- 要决定的到底是什么 -->
- **结论**:
- **依据**:
- **拆出的切片**:
  <!-- 拿到结论后拆成了哪几个切片编号 -->

## 不做什么

- <!-- 明确列出本切片不动的东西 -->

## 确认

- [ ] 人已审阅
- [ ] 切片是垂直的（贯穿 schema / API / UI / 测试），不是一个横向的层
- [ ] 做完后能独立演示或验证
- [ ] 「被谁挡」只写了真正卡住它的前置
- [ ] 文件范围每行一个路径、目录以 / 结尾；允许重叠的标了 `shared:`
- [ ] 并行切片的 worktree / 分支已由协调者填写（串行 / T1 写「无」或留空）
