# 缺陷基线（可选）

Standards 轴的补充判据：只列**需要读调用点、所有权、同步和输入边界**才能确认的运行期缺陷。

<!-- 这份文件不是仓库规范。

     硬违规只能引用 AGENTS.md / docs/architecture.md 写明的条目；本文件里的每一条
     都是判断题，必须给出 文件:行号、触发条件，以及判断得了的「何时不报」。
     判不了就写进审查报告的「未判断的」，并抄进 review.md 的「审查者明确未判断的」。

     怎么填：
     - 只保留本项目实际使用的语言，其余整节删掉。下面 Go / Python 两节是摘编样例。
     - **删掉样例不等于填完了**：非 Go / Python 的项目在删完之后**必须**自己建一节
       `## 本项目：<语言>` 并写条目（格式见下）。文件里只剩说明、一条条目都没有时，
       `skills/pre-review/SKILL.md` 的「4b. 缺陷基线」永远不生效——等于这套判据白装，
       而且没有任何东西会提醒你（闸门只查「文件在不在」，不查「有没有内容」）。
     - 只留 lint / 编译器 / vet / staticcheck / ruff / mypy 判不出的条目；
       确定性工具能查的抄进来只会增加噪音。
     - 条目格式：触发条件 → 后果（何时不报）。
     - 上游更新不会自动同步；升级时人工比对，并改下面的版本号。 -->

## 与确定性工具的分工

- 格式、导入顺序、命名、未使用符号、可静态判定的类型错误：交给工具，不写进来。
- 本文件只写运行期缺陷：资源与所有权、错误语义、并发与取消、边界与溢出、信任边界。

## 来源

摘编自 [Open Code Review](https://github.com/alibaba/open-code-review) 的语言规则文档（Apache-2.0，版权归 Alibaba 及贡献者所有），版本 v1.14.3。原文位于上游仓库的 rule_docs 目录：

```
internal/config/rules/rule_docs/go.md
internal/config/rules/rule_docs/python.md
```

## 本项目：<语言>

<!-- 删掉 Go / Python 两节之后在这里建你自己的段落（标题改成你实际用的语言，例如
     `## 本项目：TypeScript`），然后删掉这段注释。三件必须写清的事：

     1. **来源与版本**：摘编自哪份规范（含许可与版本号），或「本仓自撰 vN（日期）」。
        上游没有你这门语言的规则文档时，就从本仓真实踩过的坑反推（`docs/pitfalls.md`、
        各任务 `journal.md` 的「遇到的问题」），别硬凑通用建议。
     2. **分组**：信任边界与输入校验 / 资源与所有权 / 生命周期与监听 /
        并发、时序与取消 / 错误语义 / 持久化与兼容。每组 2–4 条，宁少勿滥。
     3. **边界**：每条都要能说出「何时不报」。说不出来的是硬违规（归 AGENTS.md /
        docs/architecture.md）或纯偏好（不该进来），两者都别写在这份文件里。

     自检一句：这条 lint / 编译器 / 类型检查器能不能查？能查的删掉。 -->

## Go

### 错误、panic、API 契约

- 返回的 error 被忽略、覆盖或转成成功/默认值 → 失败被掩盖（有文档说明的 best-effort 除外）
- 用 %v 包错导致 `errors.Is` 与 `errors.As` 失效；包装 nil；返回误导性哨兵；公开边界泄露内部或敏感细节
- 请求、worker、库或清理路径上 panic、`log.Fatal`、`os.Exit`，而本可 recover（不可能的内部不变量、有文档的程序员契约不报）
- defer 清理覆盖主错误；`Close`、`Commit`、`Rollback` 的错误被丢弃；清理失败后仍返回成功

### Nil、接口、值语义

- typed nil（指针、map、slice、func、chan、error）装进非 nil 接口后被当成不存在
- 写 nil map；收发 nil channel（永久阻塞）；解引用 nil 指针（只在输入或构造器真能产生时报）
- 含 `sync.Mutex`、`sync.RWMutex`、`sync.Once`、`sync.Pool` 或 atomic 状态的值在用过之后被拷贝（值接收者、赋值、返回、append、map value、序列化）
- 值接收者只改副本，调用方以为共享（有意的不可变值对象不报）
- `sync.Once` 用于必须重试的失败：panic 也让 Do 视为完成，闭包里的 error 不会触发重试

### Context、goroutine、取消

- 请求作用域的工作用 `context.Background()` 或 `context.TODO()`，丢掉调用方的 deadline、取消、值
- context 存进 struct，或用自定义接口替代首参（外部接口固定签名、生命周期明确时除外）
- `context.WithCancel`、`context.WithTimeout`、`context.WithDeadline` 的 cancel 未调用（所有权转移且最终会取消时除外）
- 阻塞 I/O、等待、重试、select、循环缺取消或 deadline，且能活过调用方
- goroutine 活过 owner：永久等 channel、锁、I/O、无界重试、无关闭、错误无法观测
- fire-and-forget goroutine 捕获请求局部可变数据、handler 返回后写响应、进程边界 panic 无 recover（独立后台工作不要求 join）
- 闭包捕获循环变量或外层可变变量：按 go 指令判断，1.22 前后语义不同

### Channel、锁、共享状态

- map、slice、指针、计数器、缓存无同步并发读写；check-then-act 序列可交错（只在能证明状态可达并发时报）
- 持锁跨阻塞 I/O、channel 操作、回调、网络或 DB 调用、长 CPU 工作
- RLock 下改数据；同伴用锁保护的字段被无锁写；同一状态 atomic 与非 atomic 混用
- 发送或接收可能永久阻塞：对端会停、缓冲会满、shutdown 未 select
- 多个可能的 closer、向已关闭 channel 发送、重复 close
- select 的 default 忙等、丢必要工作、绕过取消；无界重试无退避
- `sync.WaitGroup` 的 Add 与 Wait 竞争、漏 Done、拷贝、计数无法归零

### Timer、Ticker、资源生命周期

- timer 或 ticker 工作结束后仍存活：会触发、保留状态、拖住关联工作（不要单凭「没 Stop」判 GC 泄漏，1.23+ 语义不同）
- 循环里的 `time.After`：只在有成本证据时报（版本、频率、分配路径、持有者）
- Reset、Stop 假设跨版本一致；AfterFunc 的 reset/stop 不等待已启动回调，回调可重叠
- `http.Response.Body`、`sql.Rows`、文件、socket、压缩流、事务、锁未在所有可达路径关闭（交给调用方或框架关闭的不报）
- 循环里的 defer 把关闭推迟到函数返回（小而有界的循环、每次迭代返回的 helper 不报）
- `sql.Rows` 迭代后漏 `rows.Err()`；提前退出不 Close
- 出站 HTTP 缺 body 清理、context 或 timeout；Begin 后有 return 但缺 rollback/commit

### 集合、切片、字节、数值边界

- 返回、缓存、传递的 slice、map 或 buffer 底层存储被复用，改变别人观察到的数据（所有权需先确认）
- append 到别名底层数组且改动逃逸；保留巨大 buffer 的一小片
- 可达的越界索引、切片、长度运算或容量假设（空输入、边界输入）
- 整数转换、窄化、有无符号比较、大小计算、偏移运算：溢出、截断、回绕、负数变巨大（注意 int 宽度随架构）
- 可变 buffer、encoder、decoder、scanner 被并发复用，或超出返回值依赖的生命周期

### 安全边界

- SQL、shell、URL、path、header、template、regex、序列化数据由不可信输入拼接，缺参数化、校验、转义、白名单或协议限制（os/exec 用参数数组比 shell 安全，但参数仍需校验）
- 路径穿越、跟随符号链接、不安全解压、不安全临时文件、暴露或覆盖文件的权限假设
- html/template 换成 text/template；可信模板类型由不可信内容构造；上下文错配转义（非 HTML 输出用 text/template 不默认报）
- SSRF 或凭据外泄：目标不可信、缺 allowlist、重定向到内网、跨主机转发敏感 header
- 密钥、token、授权头、私钥、PII 进日志、错误、源码或配置
- 安全用途用 math/rand（key、token、session、nonce、salt），应改用 crypto/rand 或经审计的密码学构造（模拟、采样、负载均衡、测试不报）
- reflect、unsafe、cgo、unsafe.Pointer、手工内存布局、自造密码学缺窄不变量与边界检查（普通反射不单独报）

### 测试与范围

- 默认只审生产代码，`*_test.go` 默认被路径过滤器排除
- 只为具体的正确性、并发、错误、边界失败模式建议测试；不要 flaky 的计时竞态测试
- 不把 gofmt、go vet、Staticcheck、编译器已强制的格式、导入顺序、命名、简化当阻塞项

## Python

### 拼写

- 声明处命名拼错（引用处不报）；日志或异常消息里的拼写影响可读性

### 死代码

- 不可达分支；return、raise、break、continue 之后的代码
- 声明后从不读的变量、导入、参数
- 大段无保留意图的注释代码
- `.pyi` 里的未用导入和参数不报（stub 只声明接口，不执行）

### 可变默认值、共享状态

- `def f(x=[])`、`def f(x={})`：默认值只创建一次并被所有调用共享 → 默认 None，在函数体内构造
- 类级可变属性被实例共享，而本意是每实例一份
- 模块级可变全局跨请求或线程累积
- 闭包按引用捕获循环变量，全部看到最终值
- 函数从不改参数、或有文档的缓存/哨兵不报

### 边界与异常输入

- 空输入上直接 `xs[0]`、max、min、切片
- off-by-one、首尾元素越界
- 上游可真返回 None 却被当成有值（先确认数据源）
- float 用 == 比较（应 math.isclose 或显式容差）
- `//` 意外截断、除数为零
- 集合元素类型不齐，代码却假设同质
- `d[k]` 不处理缺键，或 set/dict 操作假设键存在
- 调用方契约或上游校验已排除的输入不报

### 异常处理

- 裸 `except:` 吞掉 KeyboardInterrupt 和 SystemExit
- `except Exception` 比实际失败更宽
- 捕获后 `pass`，无日志、无重抛
- 重抛丢原始 traceback（应 `raise ... from err`）
- try 包住远超失败点的代码，掩盖错误来源
- 用 assert 校验外部输入（`python -O` 下被剥离）

### 身份与相等

- 用 is / is not 比较字符串、数字、元组字面量（依赖 interning，应按值比较）
- 用 == 与 True/False 比较（1 或非空容器会不等；应直接用真值）
- is 只用于单例和哨兵
- 与 None 用 == 只是风格问题，按轻微报

### 资源管理

- 文件、socket、锁、数据库连接不用 with，提前返回或异常时泄漏
- 有上下文管理器却手动 open / close
- try 的 finally 清理缺失或错误路径不完整
- 迭代器、生成器长期持有资源
- 短脚本、外层 with 或框架托管的不报

### 性能

- 循环里用 += 拼串（应收集进 list 再 join 或用 f-string）
- list 上重复成员测试（应 set 或 dict）
- 该用生成器却建全量 list
- 循环内重算不变量（编译 regex、热路径属性查找）
- logging 传 f-string，破坏惰性格式化
- 先确认数据规模和热路径，再报

### 并发、async

- GIL 下用 threading 跑 CPU 密集（I/O 密集才适合线程）
- 共享状态 check-then-act 无 Lock，或把复合更新当原子
- async def 里同步阻塞（同步 I/O、time.sleep、requests、CPU 密集）
- asyncio task 创建后不 await，异常被吞、可能提前被 GC
- 跨线程或任务共享可变状态无同步
- 局部变量、只读共享、无并发证据的不报

### 安全

- eval、exec、compile 处理不可信输入
- subprocess 用 shell=True 且拼接未净化输入
- pickle、marshal、yaml.load（无 SafeLoader）处理不可信数据
- SQL 用拼接或 f-string 而非参数化查询
- 密钥、token、密码、PII 进日志或提交进源码
- 弱或误用密码学：hashlib.md5 或 sha1 存密码、random 生成安全 token
- 未校验的路径拼接导致穿越
- 先确认输入真受攻击者控制，再报

## 其他语言

按同一格式补：`## <语言>` → 分组 → 「触发条件 → 后果（何时不报）」。只写确定性工具判不出的条目，并在「来源」里补上版本。
