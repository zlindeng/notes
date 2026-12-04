## 架构总览

```mermaid
flowchart TB
    subgraph M["master 进程：不处理请求"]
        M1["解析配置、拉起与回收 worker"]
        M2["共享内存：缓存、限流计数、upstream 状态"]
    end
    subgraph W["worker 进程 × n（n ≈ cpu 核数）"]
        W1["事件循环 epoll"]
        W2["连接池、缓冲区、模块链"]
    end
    CL["客户端"] --> LS["监听 socket"]
    LS --> W1
    W1 -.-> W2
    M1 -. 信号与配置 .-> W
    M2 -. mmap 共享 .-> W
    W1 --> UP["上游：后端服务集群"]
```

- master 只做管理：解析配置、bind 监听端口、把 worker 拉起和回收，自己一个请求也不处理
- worker 是干活单元，每个进程一个事件循环，进程数一般等于 cpu 核数（cpu 密集的模块可以配少一点，io 型的可以多配）
- 监听 socket（套接字，内核里代表一个监听端口）两种分法：所有 worker 共享同一个（新连接靠 `accept_mutex` 或内核 `EPOLLEXCLUSIVE` 只唤醒一个），或者每个 worker 各自 listen（`SO_REUSEPORT`，内核按四元组哈希分发）
- worker 之间几乎不共享状态，需要跨进程的数据（缓存、限流计数、upstream 健康状态）放在共享内存里，用锁或原子操作保护

## 核心思路

瓶颈不在「cpu 不够快」，而在「每个连接都占用一份进程/线程资源」。nginx 的做法是把连接状态从进程里抽出来，塞进一个事件循环，于是一个 worker 能用很少的内存盯住上万个连接。

三个前提缺一不可：

- socket 是非阻塞的：读不到数据就立刻返回，而不是等在那里
- 事件循环能知道哪个 socket 可读了：这就是 epoll 的作用（原理和内核结构见 [[epoll 的工作原理]]）
- 每连接的数据结构足够小：否则连接数上去后内存先爆

## master / worker 进程模型

```
master
  ├── worker 0  （单线程事件循环）
  ├── worker 1
  └── worker n   n 一般 = cpu 核数
```

- master 不处理请求，只负责解析配置、监听端口、拉起和回收 worker
- 每个 worker 是一个独立进程，地址空间独立，一个 worker 崩了不影响其他
- worker 之间抢监听 socket 上的新连接，所以 nginx 能利用多核，但不需要多线程锁（除共享内存、upstream 健康检查等少数区域）

## epoll 为什么快

对比一下三种多路复用：

| 方式 | 每次等待的开销 | 局限 |
| --- | --- | --- |
| select | O(n)（耗时和 fd 数量成正比），还要把 fd（文件描述符）集合拷进拷出，且 fd 数量上限 1024 | fd 多就崩 |
| poll | O(n)，不再限制 1024，但还是要遍历全部 fd | 连接多了空转 |
| epoll | O(就绪数)，注册的 fd 存在内核红黑树里，就绪的挂到就绪链表，`epoll_wait` 只拿链表 | 依赖 linux |

关键是「注册」和「等待」分开了：`epoll_ctl` 只在连接建立/关闭时调一次，`epoll_wait` 每次只返回就绪的那几个。所以 1 万个连接里只有 10 个活跃时，每次事件循环只处理 10 个。

## 怎么保证事件循环不被阻塞

「非阻塞」不是一句口号，每一个可能耗时的环节都得安排：

- 连接读写：socket 设 `O_NONBLOCK`，读不满就等下一次 `EPOLLIN`，绝不阻塞 worker
- 转发上游：连接上游、发请求、收响应全走异步事件，不同步等待
- 磁盘 io：读文件要先把数据从磁盘读进页缓存，这一步会阻塞，nginx 用线程池（1.7.11+ 的 `aio threads`）把它挪出 worker 线程；数据已在页缓存时用 `sendfile` 直接零拷贝发出去
- dns 解析：默认阻塞式 `getaddrinfo` 会卡住 worker，所以 upstream 里推荐 `resolver` 或预先解析到 ip

反例：编译进去的第三方同步模块（或者 lua（OpenResty 的脚本扩展）里调了阻塞库）会让 worker 卡住，高并发能力立刻降到单连接级别。这也是 nginx 模块大多要求异步回调风格的原因。

## 单连接的内存成本

- 连接建立时从 `connection_pool_size` 预分配的连接池里拿一个 `ngx_connection_t`，断开时回收复用，不是每次 malloc
- 读缓冲区按需分配（`client_header_buffer_size`、`large_client_header_buffers`），默认几 k
- 对比 apache prefork：每个连接一个进程，进程里还带着 php/perl 解析器和一整套内存，动辄几十 m；而且进程数受 `MaxRequestWorkers` 硬性约束，超了就排队

所以 nginx 的并发上限主要是内存和 fd 数（`worker_connections` + `worker_rlimit_nofile`），不是 cpu。

## 几个工程细节

- 惊群（thundering herd）：多个 worker 同时 `epoll_wait` 同一个 listen fd，新连接来了全被唤醒但只有一个能 `accept`。nginx 用 `accept_mutex`（串行化 accept）、新内核的 `EPOLLEXCLUSIVE`，或者 `reuseport`（每个 worker 自己的监听 socket，由内核按哈希分发）来缓解
- sendfile 零拷贝：文件数据直接从页缓存进 socket 发送缓冲区，不经过用户态；配合 `tcp_nopush` 攒满一个包再发
- 平滑 reload：`nginx -s reload` 给 master 发 `HUP`，master 读新配置起一批新 worker，老 worker 停止 accept、处理完存量连接后自己退出，全程不丢连接
- 热升级：新旧 master 通过监听 socket 的 fd 传递交接，二进制替换时服务不中断

## 一句话收束

nginx 的高并发不是靠「技术魔法」，而是把一个连接的完整生命周期压缩成一个事件循环里的一次回调，并对每个可能阻塞的环节单独安排出路。
