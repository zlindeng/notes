## 前提：http 无状态

http 每个请求都是独立的，协议本身不记得「上一次是谁」。认证要解决的就是这件事：让服务端能把这次请求和某个身份对上号。

两种方案的差别只有一个——状态存在哪一边：

- session：状态在服务端（内存 / redis / 数据库），客户端只拿一个指针（session id）
- jwt（JSON Web Token，把身份信息签名后放进令牌里）：状态写在 token 自己身上，客户端带着走，服务端只验签、不存副本

所以「jwt 是无状态认证」要理解成「服务端不存会话状态」，而不是「服务端什么都不存」——签名密钥还是得存。

## session 的工作机制

登录成功后服务端生成一个 session id，在存储里写一条 `session_id -> {user_id, 权限, 过期时间}`，然后把 id 放进 cookie：

```
Set-Cookie: sid=8f3c...; HttpOnly; Secure; SameSite=Lax; Path=/
```

之后浏览器每个同域请求自动带上它，服务端取出来查存储，查不到或过期就 401。注销就是删掉这个 key，下一个请求立刻失效。

容易漏的几点：

- session id 必须是密码学安全的随机串，至少 128 bit。用递增 id 或用户 id 派生，等于把会话交给攻击者猜
- `HttpOnly` 挡住 js 读 cookie，`Secure` 只走 https，`SameSite` 挡 csrf（跨站请求伪造：借用用户已登录的 cookie 冒充他发请求；`Lax` 通常够用，`None` 必须配 `Secure`）
- 过期别只靠存储的 ttl（过期时间）：登录时、写操作时刷新，用滑动过期，活跃用户才不会中途掉线
- 存储选型：单机内存最简单，但重启全丢、多实例不共享；redis 是主流，ttl 天然做超时，读写都是 o(1)（常数复杂度，和数据量无关）

### 多实例怎么共享

- 粘性会话（sticky session，按 ip hash 或 cookie 把用户钉到某个实例）：不用改存储，但实例挂掉这批用户直接掉线；扩容后分布不均；滚动发布重启一轮等于全员重登。本质上把已经无状态的实例又变回有状态
- redis 共享：任何实例都能查，实例可随意增减，这是正经做法。代价是每请求多一次 redis 读取（同机房零点几毫秒），以及 redis 成了登录态的单点——它挂了是全站 401，不是「慢一点」。缓解靠主从 + 本地短缓存
- 把 session 数据加密后塞进 cookie：服务端零存储，但这就已经是 jwt 那套思路了，只是用了对称加密而不是签名

## jwt 的工作机制

三段 base64url 用 `.` 拼起来：

```
eyJhbGciOiJIUzI1NiJ9 . eyJzdWIiOiIxMDAxIiwiZXhwIjoxNzM1Njg5NjAwfQ . dBjftJeZ4CVP...
└─ header ───────┘   └───────── payload ──────────────────┘   └─ signature ─┘
```

- header：`{"alg":"HS256","typ":"JWT"}`，声明用什么算法签
- payload：一组 claim。`sub`（用户 id）、`exp`、`iat`、`iss`、`aud` 是标准字段，业务字段随便加
- signature：对 `base64url(header) + "." + base64url(payload)` 这个字符串，用密钥按 header 声明的算法算出来的摘要

最重要的一句：**签名不是加密**。payload 只是 base64url 编码，没有任何保密性，谁拿到都能直接解出明文。jwt 保证的只有「没被改过」，不保证「看不见」。

验签流程：

```
parts = token.split(".")
if parts.length != 3: reject

header = json(base64url_decode(parts[0]))
alg    = header.alg                       // 只能用来查表，不能决定验签方式
if alg not in {HS256, RS256}: reject      // 服务端白名单，堵死 alg:none 和算法混淆
key    = keys[header.kid or alg]          // kid 指定用哪把密钥（密钥轮换时新旧共存）

expect = sign(alg, key, parts[0] + "." + parts[1])
if not constant_time_equal(expect, parts[2]): reject

claims = json(base64url_decode(parts[1]))
if now > claims.exp + leeway: reject
if claims.iss != "my-issuer": reject
return claims.sub                          // 后续用它当用户 id
```

验签是纯计算，不碰任何存储，所以任意实例都能独立完成——这才是 jwt 适合横向扩展的根本原因，跟「token 里有什么」无关。

## 对比

| 维度 | session | jwt |
| --- | --- | --- |
| 状态位置 | 服务端存储（内存 / redis） | token 自身，服务端不存 |
| 横向扩展 | 要共享存储或粘性会话 | 加机器就行，实例之间无需通信 |
| 跨域与多端 | cookie 受同源策略约束，跨域要 cors（浏览器的跨域请求规则）+ `credentials` + `SameSite=None`，app、小程序没有 cookie 概念 | 放 `Authorization: Bearer` 头里，任何端都能带 |
| 注销 / 踢人 / 改权限 | 删或改存储，下一请求立即生效 | 签发后无法撤回，只能等过期 |
| 每请求开销 | 一次存储查询（redis rtt：一次网络往返的耗时） | 一次签名校验（对称签名几十微秒，rsa 验签百微秒级），高并发下 cpu 才是瓶颈 |
| token 体积 | 几十字节随机串 | 几百字节到几 k，claims 越多越大，每请求都带 |
| 服务端能否统计在线 | 能，存储里就是全部活跃会话 | 不能，除非额外记一笔，那就又变成有状态了 |
| 故障影响面 | 存储挂了全站 401 | 密钥泄露等于可伪造任意身份，且无法收回 |

## jwt 的坑

- 签发后无法撤销：标准做法是短有效期 access token（5-15 分钟）+ refresh token。refresh 是 opaque（不透明令牌，内容解不开，只能拿去服务端换信息）的、存在服务端、可撤销，撤销能力就集中在那 5% 的刷新请求上
- 黑名单：把要作废的 token（或 jti）存到它的 `exp` 为止，等于把有状态又拉回来，只适合「封禁少数用户」，不适合常规注销
- 版本号：用户表存一个 `token_version`，签进 payload；改密码、踢人时 +1。问题是每个请求都得查一次用户版本（通常带缓存），效果和 session 差不多，只是把 redis 换成了用户表
- 别把敏感信息放 payload：手机号、身份证、内部标识、完整权限列表都不行。只放最小必要（用户 id、租户、粗粒度角色）
- `alg: none`：早期库允许 header 写 `"alg":"none"` 且跳过验签，攻击者自己造 token 直接过。必须服务端白名单
- 算法混淆：RS256 用公钥验签，攻击者把 `alg` 改成 HS256，再拿**公开的公钥**当 hmac 密钥算签名，服务端若按 header 走就会验过。根因还是「让客户端决定算法」
- 密钥强度：HS256 的密钥至少 256 bit 随机，别用 `secret`、别用配置文件里的弱口令。密钥泄露 = 可以冒充任何人
- 时钟偏移：`exp` / `nbf` 是拿两边的时钟比，机器没同步就误判。留一点 leeway（60s 之类），并保证 ntp 正常
- token 变长：claims 塞得越多 header 越大，几 k 的 token 会撞上部分网关 8k 的 header 上限，也白吃带宽
- 密钥轮换：直接换密钥会让已签发的 token 全部失效。做法是 header 里带 `kid`，服务端同时持有新旧密钥，旧的只验不签，等超过最长有效期再删

## 网关里怎么落

- 验签只在网关做一次，下游不再重复验。否则 n 个服务每个请求都验一遍，cpu 白烧，密钥还散落各处
- 验完把身份放进转发 header，比如 `X-User-Id`、`X-Tenant-Id`，下游直接读，不用再碰 token
- 关键一步：**下游必须只信任来自网关的请求**。网关和下游之间走内网 / mtls（双向 tls，两端都要出示证书），或者网关额外加一个内部签名头（`X-Internal-Sig`），下游校验它。如果下游端口能被客户端直连，`X-User-Id` 就是个可伪造的身份头，整套认证形同虚设
- 白名单路径：登录、注册、健康检查、静态资源不验签，按路径前缀放行；这些路径对应的下游接口绝不能读 `X-User-Id`
- 验签失败统一返回 401，不区分「过期」和「签名错」，少泄漏信息
- 踢人生效：网关只验签是不知道用户已被封的，要即时生效就得在网关查一次黑名单或版本号（redis）——很多团队最后接受了这个代价

## 选型建议

- 选 session：单体或实例很少；浏览器为主、同域；身份控制要求强一致（后台管理系统、金融、随时封号改权限）；「在线人数」「强制下线」是产品需求
- 选 jwt：微服务 + 网关统一认证；跨域、多端（web + app + 开放 api）；下游服务多、每请求验一遍签成本太高；需要跨区域部署
- 选 opaque token + 内省接口（oauth2 的 `/introspect`）：token 是一串不透明随机值，资源服务拿它向认证服务换回用户信息。既能撤销、客户端又解不出任何内容，代价是每请求一次网络调用，用几十秒的本地缓存把成本压下去。对外开放 api 常用这套
- 现实的组合：网关 + 短有效期 jwt + refresh token（opaque、存 redis、可撤销）+ 敏感操作二次鉴权。这是绝大多数团队的实际答案，纯 jwt 或纯 session 的极端都少见

## 常被追问

- 「jwt 能被解密吗」：不用解密，payload 本来就是明文，`base64url -d` 一下就能读。这正是「别放敏感信息」的唯一原因，跟加密强度无关
- 「jwt 怎么实现注销」：短有效期先把窗口缩小到业务能接受；要立即生效就只能加黑名单（存到 exp 为止）或版本号（每请求查一次）。所以「无状态」和「可即时撤销」在原理上互斥，只能按业务对窗口的容忍度取舍
- 「网关验签后下游怎么相信那个请求头」：靠网络隔离（内网 / mtls / 下游不暴露公网）+ 内部签名。这条不成立，前面的验签等于白做
