## 一句话

epoll 是 linux 的 io 多路复用（用一个机制同时等多个连接）：一个线程同时盯住上万个 socket（套接字，一条连接在内核里的句柄），而且不用逐个去问「你好了没」。它把「注册关注」和「等待就绪」拆成两个系统调用，内核替应用长期记着这份关注列表。

## 为什么 select / poll 不够

- select：每次调用都要把 fd（文件描述符，内核给每个打开的 socket 分配的编号）集合整份从用户态拷进内核，内核线性扫一遍；fd 上限 1024；返回的集合还得应用自己再扫一遍才知道谁就绪
- poll：去掉了 1024 上限，但仍然每次拷全量、每次线性扫
- 共同毛病：开销是 o(关注的总数)。事件循环盯 1 万个连接、一次只 3 个就绪时，99.97% 的扫描都是白做，而且每轮都得重新交代一遍要关注谁

## 三个系统调用

| 调用 | 作用 | 什么时候调 |
| --- | --- | --- |
| `epoll_create1` | 建一个 epoll 实例，返回一个 fd | 进程生命周期内一次 |
| `epoll_ctl(ADD/MOD/DEL)` | 往实例里增删改关注的 fd | 连接建立、关闭、关注事件变化时 |
| `epoll_wait` | 睡到有事件就绪，返回就绪事件的数组 | 事件循环每一轮 |

关键是「注册」和「等待」分开了：关注列表在内核里一直存着，`epoll_wait` 只做「等 + 取就绪」，不再重复传全量集合。

## 内核里有什么

一个 epoll 实例对应内核里的 `struct eventpoll`，核心是三个结构：

- 红黑树 `rbr`：所有被关注的 fd 都在这里，每个节点是一个 `epitem`；增删改是 o(log n)（对数复杂度：数据量翻倍，只多一次比较的量级），内存按需分配，不用预先把容量占死
- 就绪链表 `rdllist`：已经就绪的 `epitem` 被挂到这里，`epoll_wait` 只从这里取
- 等待队列 `wq`：所有在 `epoll_wait` 上睡着的进程 / 线程

```mermaid
flowchart TB
    subgraph U["用户态"]
        C1["epoll_ctl ADD"]
        C2["epoll_wait"]
        C3["处理就绪事件"]
    end
    subgraph K["内核 struct eventpoll"]
        RB["红黑树 rbr：所有关注的 fd"]
        RD["就绪链表 rdllist"]
        WQ["等待队列 wq：睡着的进程"]
    end
    CB["socket 上的 poll 回调"]
    C1 -->|"插入 o(log n)"| RB
    RB -->|"登记回调"| CB
    CB -->|"数据到达就挂进来"| RD
    RD -->|"唤醒"| WQ
    WQ -->|"只拷就绪的那几个"| C2
    C2 --> C3
    C3 --> C1
```

## 数据到达之后发生了什么

这是 epoll 和「轮询」最本质的差别：**就绪是被动通知的，不是主动扫出来的**。注册 `epoll_ctl` 的时候，内核把回调 `ep_poll_callback` 挂到了目标 socket 自己的等待队列上；数据进来时，协议栈唤醒 socket，回调就把对应的 `epitem` 挂进 `rdllist` 并唤醒 `wq`。

```mermaid
sequenceDiagram
    participant App as 应用线程
    participant E as eventpoll 实例
    participant S as socket
    participant D as 网卡与协议栈
    App->>E: epoll_wait(timeout)
    E->>E: 就绪链表为空，把自己挂进等待队列并睡眠
    D->>S: 收到数据，写进接收缓冲区
    S->>E: poll 回调把 epitem 挂进就绪链表
    E->>App: 唤醒，epoll_wait 返回就绪事件
    App->>S: read 直到 EAGAIN（ET 模式必须读干净）
```

## 两种触发模式

```mermaid
flowchart TD
    A["socket 缓冲区里有数据"] --> B{"触发模式"}
    B -->|"LT 水平触发（默认）"| C["只要还有数据，每轮 epoll_wait 都返回它"]
    C --> D["不读也不会漏，但可能反复通知"]
    B -->|"ET 边缘触发"| E["只在状态变化那一刻通知一次"]
    E --> F["必须循环 read 到 EAGAIN，否则剩下数据没人通知"]
```

| | LT（水平触发） | ET（边缘触发） |
| --- | --- | --- |
| 通知时机 | 只要条件成立就一直通知 | 只在状态变化时通知一次 |
| 会不会漏 | 不会，没读完下轮还会来 | 会，不读干净就丢事件 |
| socket 要求 | 阻塞/非阻塞都行 | 必须非阻塞 + 循环读到 EAGAIN |
| 通知次数 | 多，同一 fd 可能反复进就绪链表 | 少，只有状态真正变化才进 |
| 适合 | 默认选它，代码简单不易错 | 高频短连接、想减少系统调用次数 |

## 为什么快

- 不重复传集合：`epoll_ctl` 只在连接变化时调，`epoll_wait` 每次都不带全量 fd
- 不做扫描：就绪由回调直接挂链，`epoll_wait` 的代价只和就绪数有关，和关注总数无关
- 索引结构选得对：[[红黑树]]让增删改是 o(log n)，内存随实际数量增长，不像 select 那样受固定位图尺寸限制

## 使用要点和坑

- ET 必须配非阻塞 fd：最后一次 `read` 没有数据时，只有非阻塞才能立刻返回 EAGAIN；否则在这个 fd 上睡死，整个事件循环停住
- ET 下必须循环读到 EAGAIN：只 `read` 一次等于把剩下的数据留在缓冲区里，而不会再有任何通知
- 多线程处理同一个 fd 用 `EPOLLONESHOT`：事件只通知一次，处理完再 `MOD` 重新关注，否则一个 socket 会被两个线程同时 read
- 一个 fd 只注册一次：改变关注的事件用 `MOD`，不要 `DEL` 再 `ADD`，后者会把该 fd 在红黑树里整个摘下来重建
- 普通文件不要交给 epoll：文件总是「就绪」，`epoll_wait` 立即返回，退化成忙等；只对 socket、pipe、eventfd、timerfd 这类有意义
- 惊群：多个进程 `epoll_wait` 同一个 listen fd，新连接到达时全部被唤醒、只有一个 `accept` 成功。用 `EPOLLEXCLUSIVE`（4.5+）只唤醒一个，或 `SO_REUSEPORT` 让每个进程各自 listen
- 一个实例能被多个线程同时 `epoll_wait`，但 LT 下同一 fd 的事件可能被两个线程先后拿到 —— 要么 `EPOLLONESHOT`，要么按连接分片。真想让一个事件循环吃满多核，靠的是多实例 + `SO_REUSEPORT`

## 和 nginx 的关系

一个 worker 就是一个 epoll 事件循环：`epoll_wait` 拿到一批就绪连接，处理完再进下一轮；master 不管连接，worker 之间用 `accept_mutex` 或 `SO_REUSEPORT` 分摊新连接。所谓「一个 worker 盯上万个连接」，住的就是这个红黑树加就绪链表。细节见 [[nginx 的高并发原理]]。

## 面试常追问

- 为什么用红黑树不用哈希表：关注的 fd 数量事先不知道，红黑树按需分配、增删 o(log n)、不需要预估容量和扩容；哈希表要么提前定尺寸，要么在扩容时卡一下，内存也吃得更凶
- 就绪事件是不是通过 mmap 和用户态共享：这个说法流传很广，但当前内核实现里 `epoll_wait` 是把就绪事件拷到应用传入的数组，拷贝量只和就绪数成正比。结论（o(就绪数)）不变，机制别记错
- LT 为什么不会漏事件：事件没被取走之前，该 fd 会一直留在就绪链表里（或下次重新入链），所以下一轮还会返回
- 既然 epoll 这么快，为什么还要 io_uring：epoll 省掉的是「等就绪」的开销，数据本身的 `read`/`write` 仍然是系统调用；io_uring 连发起和完成都批量化、无系统调用，适合每连接吞吐极高的场景
