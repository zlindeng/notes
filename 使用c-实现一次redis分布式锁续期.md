---
tags:
  - dev/redis
  - dev/csharp
---

# 使用C#实现一次Redis分布式锁续期

## 为什么要对锁进行续期

业务执行时间可能超过了锁的初始过期时间，避免因为锁提前释放了导致的并发冲突

## 手动续期实现（自己写代码实现续期）

**原理**：客户端启动守护线程，定期执行Lua脚本延长锁的过期时间

#### **关键Lua脚本**

```lua
if redis.call("GET", KEYS[1]) == ARGV[1] then 
    return redis.call("PEXPIRE", KEYS[1], ARGV[2])
else 
    return 0 
end
```

**参数建议**：

- 续期间隔：初始TTL的1/3（如30秒TTL则每10秒续期）
- 续期时长：与初始TTL一致

#### **C#实现示例**

```csharp
private static async Task RenewImportLockAsync(
    string lockKey,
    string lockValue,
    TimeSpan lockTtl,
    TimeSpan renewInterval,
    CancellationToken cancellationToken)
{
    var cache = ExRedisHelper.Client.Db;
    try
    {
        while (true)
        {
            await Task.Delay(renewInterval, cancellationToken);

            var renewResult = await cache.ScriptEvaluateAsync(
                """
                if redis.call('GET', KEYS[1]) == ARGV[1] then
                    return redis.call('PEXPIRE', KEYS[1], ARGV[2])
                end
                return 0
                """,
                new RedisKey[] { lockKey },
                new RedisValue[] { lockValue, (long)lockTtl.TotalMilliseconds });

            if (!string.Equals(renewResult.ToString(), "1", StringComparison.Ordinal))
            {
                break;
            }
        }
    }
    catch (OperationCanceledException)
    {
    }
}
```