## 一句话

一条 http（超文本传输协议：浏览器和服务器之间怎么要数据、怎么回数据的一套约定）请求不是「一次调用」，而是若干段独立传输 + 若干次排队串起来的接力。每一跳的本质都一样：**字节先写进某块缓冲区，内核或事件循环把它搬走，对面某个进程被唤醒**。

## 全景

先看组件地图，再看它怎么动：从上往下依次穿过客户端、两端内核、nginx、上游应用，最后到数据库；每个方框都是一个「数据会停在里面」的地方。

```mermaid
flowchart TB
    subgraph CLI["客户端侧"]
        B["浏览器 写请求字节"]
        CTCP["tcp / tls 状态机"]
        CNIC["网卡"]
    end
    subgraph SK["服务端内核"]
        SNIC["网卡"]
        SACC["accept 队列"]
        SRCV["socket 接收缓冲区"]
    end
    subgraph NG["nginx worker 用户态"]
        NEP["epoll 事件循环"]
        NPARSE["解析 选 server 选 location"]
        NLOCAL["静态文件 / 301"]
        NPOOL["upstream 连接池"]
    end
    subgraph APP["上游应用用户态"]
        AEXEC["框架 线程池 / goroutine"]
        ABIZ["中间件链 路由 handler"]
        APOOL["数据库连接池"]
    end
    subgraph DB["数据库进程"]
        DSTORE["执行计划 缓冲池或磁盘"]
    end
    B --> CTCP --> CNIC --> SNIC --> SACC --> SRCV --> NEP
    NEP --> NPARSE --> NLOCAL
    NPARSE --> NPOOL --> AEXEC --> ABIZ --> APOOL --> DSTORE
```

## 第一跳：客户端把自己变成「已连接」

- dns 解析（把域名翻译成 ip）：先查浏览器缓存、系统缓存、hosts，最后才问 dns 服务器；解析结果有 ttl，过期才重查
- [[tcp 三次握手]]（syn → syn+ack → ack，双方各确认一次收和一次发，证明双向通道可用）
- https 时再叠一层 tls 握手（在已建好的 tcp 上协商密钥、验证证书；tls 1.2 要两个往返，1.3 只要一个）
- 以上都完成，浏览器才把请求行、header、body 拼成字节，`write` 进内核的 socket 发送缓冲区

关键点：这三步只发生在**新连接**上。有 keep-alive（一条 tcp 连接处理完一个请求后不关闭，留给下一个请求复用）时，第二个请求直接从「写字节」开始。

## 第二跳：内核网络栈把字节交给 nginx

1. 网卡收到包，用 dma（直接内存访问：网卡不经 cpu 直接写内存）写进自己的环形缓冲区，发一个硬中断
2. 硬中断里只做最少的事（关中断、标记），真正的协议处理丢给软中断（内核延后执行的那半段），避免丢包
3. 协议栈逐层剥开以太网头、ip 头、tcp 头，用四元组（源 ip、源端口、目的 ip、目的端口）在哈希表里找到对应的 socket（内核里代表一条连接的对象）
4. 数据追加到该 socket 的接收缓冲区，然后唤醒在这个 socket 的等待队列上睡着的进程
5. nginx 是被 epoll（linux 的 io 多路复用机制：一个线程同时盯住上万个 socket）唤醒的，具体链路见 [[epoll 的工作原理]]

### listen socket 的两个队列

新连接进来时，先落到 listen socket 上，那里有两个队列：

| 队列 | 放什么 | 满了会怎样 |
| --- | --- | --- |
| 半连接队列 | 收到 syn、还没等到最后一个 ack 的连接 | 开启 syncookies 时靠无状态 cookie 顶住 |
| accept 队列 | 三次握手已完成、等应用 `accept` 取走的连接 | linux 默认丢掉最后一个 ack，客户端以为连上了、重发、最后超时 |

两个队列的长度由 backlog（队列上限参数，nginx 里是 `listen ... backlog=`，应用里是 `listen(fd, n)`）决定。**「服务没挂、cpu 不高、带宽也够，但连接偶发失败或超时」，最常见的原因就是 accept 队列满**：应用 accept 得不够快（线程池打满、gc（垃圾回收，回收时业务线程会停顿）卡住），新连接就只能在队列外排队，排不下就丢。

## 第三跳：nginx 读、解析、做决定

worker 事件循环 `epoll_wait` 返回这个连接的读事件，随后：

- `read` 到用户态缓冲区，按 http 报文结构解析请求行、header、body（body 大时先写临时文件，或者边收边往上游转）
- 按 host 选 server、按 path 选 location（最长前缀优先，正则按书写顺序）
- 依次过阶段链：post read 拿真实 ip、server rewrite、access（访问控制、限流，超了就返回 429 或 503）、content
- 最后分岔：**自己返回**（静态文件走 sendfile 直接从页缓存发出去，或者返回 301、403）还是**转发上游**

整段都是内存里的状态机和字符串处理，微秒到毫秒级。worker 为什么能同时做这么多事，见 [[nginx 的高并发原理]]。

## 第四跳：nginx 变成客户端

一旦决定转发，角色就切换了：nginx 对上游来说就是一个普通客户端。

- upstream keep-alive 连接池里取一条空闲连接；一条都没有就新建（又要一次 tcp 握手，跨机房就是几十毫秒）
- 请求字节写进那条连接的发送缓冲区，之后 **worker 立刻回到 `epoll_wait`**，不再守着这个请求
- 回包是可读事件，等到了一起处理（可能先压缩、加 header、写缓存，再转给客户端）

为什么一个 worker 能同时挂住几百个上游连接：等待期间它不占线程、不占栈，只占一个 epoll 注册项和几十 k 的读写缓冲区。这和 [[nginx 的高并发原理]] 里「每连接成本足够小」是同一条理由，不是两个技巧。

## 第五跳：上游应用

内核把新连接放进 listen socket 的 accept 队列，框架（tomcat、netty、go net/http 这类）accept 出来、读请求、拼出 http 报文，然后：

- 交给执行单元：tomcat 从线程池借一个线程，go 直接起一个 goroutine（go 运行时管理的轻量执行单元，初始栈只有几 k）
- 跑中间件链：日志、鉴权、限流，顺序像洋葱，先过的后出
- 路由到 handler，进入业务代码

这里的排队点是线程池和 accept 队列。**「nginx 的 upstream_response_time 高、但应用日志里 handler 只花了几毫秒」，差值就是在框架里排队**，这类现象在高并发下很典型。

## 第六跳：业务摸到数据库

- 业务代码经 orm（对象关系映射：把表里的一行映射成语言里的对象）或手写 sql，向连接池要一条数据库连接
- 连接池（进程启动时预建好的一批数据库连接，用完还回去）里借不到就排队，此时 sql 还没发出去
- 数据库进程解析 sql、生成执行计划（选哪个索引、要不要全表扫）
- 存储引擎先去缓冲池（内存里缓存的页）找，命中直接返回，没命中去磁盘读页
- 结果集打包回应用，应用组装、序列化成 json

一个高频坑：在事务里调外部接口，等于长时间占着连接和行锁，连接池被拖干，故障从「某个接口慢」扩散成「全站 5xx」。

## 第七跳：沿路返回

应用 `write` 进 socket 发送缓冲区 → 内核按 mss 分段（mss：一个 tcp 段能带的最大数据量）、拥塞控制决定发多快 → 网卡 → 网络 → nginx 收进自己的缓冲区（可能边收边转）→ 可能 gzip 压缩、写缓存、补 header（x-request-id、缓存控制）→ 写回客户端 socket → 客户端内核收到 → 浏览器解析 html，再按需请求 css、js、图片、渲染。

注意「首字节时间」和「完整加载时间」是两件事：前者是链路 + 应用，后者还要加上响应体大小和前端渲染。

## 每一层都可能排队

| 段 | 缓冲区 / 上限 | 满了的表现 |
| --- | --- | --- |
| 客户端 → nginx | listen backlog | 连接超时、偶发失败 |
| nginx → 上游 | upstream keepalive 连接数、proxy 超时 | 上游侧 time_wait 堆积、建连慢 |
| 上游应用 | accept 队列、线程池 | ttfb（首字节时间）高但 handler 很快 |
| 应用 → 数据库 | 连接池上限 | 卡在「拿连接」，日志停在 sql 前 |
| 数据库 | 缓冲池命中率、行锁 | 查询变慢、锁等待、连接堆积 |

```mermaid
sequenceDiagram
    participant C as 客户端
    participant CK as 客户端内核
    participant SK as 服务端内核
    participant N as nginx worker
    participant U as 上游应用
    participant DB as 数据库
    C->>CK: dns 解析 tcp 握手 tls 握手
    Note over C,CK: 这里在等：首次几十到几百毫秒
    CK->>SK: 请求字节走网络
    SK->>N: 进接收缓冲区 epoll 唤醒
    Note over SK,N: 这里在等：accept 队列满就丢连接
    N->>N: 读缓冲区 解析 选 server 选 location
    N->>N: 从连接池取一条 upstream 连接
    SK->>U: 请求进 accept 队列
    Note over SK,U: 这里在等：队列和连接池
    U->>U: 线程池排到 跑中间件和 handler
    Note over U: 这里在等：线程池排队
    U->>DB: 借连接 发 sql
    Note over U,DB: 这里在等：连接池和慢查询
    DB->>DB: 执行计划 缓冲池或磁盘
    DB-->>U: 结果集
    U-->>N: 序列化成 json 写 socket
    Note over N: 这里在等：上游回包
    N->>N: 压缩 缓存 补 header
    N-->>SK: 写回客户端 socket
    SK-->>CK: 网络传输
    CK-->>C: 浏览器解析渲染
```

排查「慢」的方法只有一个方向：**先把耗时摊到这几段上，再往下看组件**。access log 里 `request_time` 减 `upstream_response_time`，差大说明卡在 nginx 到网络这一段；差小说明卡在上游，再进应用看 handler、连接池等待、sql 耗时。

## 所以慢在哪里

| 环节 | 量级 | 什么时候发生 |
| --- | --- | --- |
| dns 解析 | 几毫秒到几十毫秒 | 只在新域名或缓存过期时 |
| tcp + tls 握手 | 同机房 1-3 个 rtt，跨地域几十到几百毫秒 | 只在新连接；keep-alive 复用后为零 |
| 排队 | 抖动极大，0 到超时 | 高峰期队列满 |
| 应用处理 | 几毫秒到几十毫秒 | 每次 |
| 数据库查询 | 命中索引个位数毫秒，慢查询上百毫秒到秒 | 慢 sql、锁等待、缓冲池没命中 |
| 大响应传输 | 由带宽决定：10mbps 的带宽下，1mb 响应约 1 秒 | 大 json、图片、没压缩 |

由此得出排查顺序：

1. 先分「每次慢」还是「偶发慢」。每次慢往应用和 sql 找，偶发慢几乎都是排队
2. 看是不是新连接多（握手占大头），能不能开 keep-alive、调大连接池
3. 看各段队列指标：accept 队列溢出计数、线程池活跃数、连接池等待时间
4. 最后才看单次处理，profile 里找 cpu 热点

稳态下的耗时大头通常在应用 + 数据库；而 p99（把请求耗时排序后第 99 百分位的值，用来衡量长尾）突然升高，大头通常是排队和握手。

## 收束

回到最开始那个问题：一个请求经过框架、底层系统的哪些组件，拿到数据后又怎么返回。答案不是一张组件清单，而是一条接力路线——**一条请求不是「一次调用」，而是若干段独立传输 + 若干次排队串起来的接力**；你只要记住每一跳都是「写进缓冲区 → 被搬走 → 唤醒下一个」，返程就是把这条路线倒着走一遍。
