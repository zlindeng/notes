---
tags:
  - dev/rust
  - dev/csharp
---

# Rust ADT（代数数据类型）思维训练

## 1. 什么是 ADT？

ADT（Algebraic Data Type，代数数据类型）是一种通过组合类型描述业务模型的方法。

Rust 中主要有两种：

### Product Type（积类型）

表示 **同时拥有多个属性**。

对应 Rust：

```rust
struct User {
    id: u64,
    name: String,
}
```

含义：

```
User = id + name
```

---

### Sum Type（和类型）

表示 **多个可能状态中的一种**。

对应 Rust：

```rust
enum AppError {
    Generic(String),
    NotImplemented(String),
}
```

含义：

```
AppError =
    Generic
    或
    NotImplemented
```

---

# 2. Rust enum ≠ C# enum

C#：

```csharp
enum Status
{
    Pending,
    Paid
}
```

只是常量集合。

Rust：

```rust
enum Order {

    Pending,

    Paid {
        payment_id:String
    },

    Cancelled {
        reason:String
    }

}
```

enum 可以携带数据，并且表达完整状态。

---

# 3. 核心思想：让非法状态无法表示

传统 C#：

```csharp
class Order
{
    Status Status;

    DateTime? PaidTime;

    string? CancelReason;
}
```

存在非法情况：

```
Status=Pending
PaidTime 有值
```

---

Rust：

```rust
enum Order {

    Pending,

    Paid {
        paid_time: DateTime
    },

    Cancelled {
        reason:String
    }

}
```

状态和数据绑定：

```
Pending
    无支付时间

Paid
    必须有支付时间

Cancelled
    必须有取消原因
```

编译器帮助保证正确性。

---

# 4. 从面向对象到 ADT 思维转换

## 传统 OO 思维

关注：

```
对象是什么类型？
有哪些字段？
有哪些方法？
```

例如：

```
Order class
    |
    + Status
    + PaidTime
    + CancelReason
```

---

## Rust ADT 思维

关注：

```
这个业务有哪些合法状态？
每个状态需要什么数据？
状态如何转换？
```

例如：

```
Order

Pending

Paid(payment_id)

Cancelled(reason)
```

---

# 5. 训练方法

## 练习1：DTO 转 ADT

看到：

```csharp
class Payment
{
    string Status;
    string? TransactionId;
}
```

不要直接翻译。

先分析：

支付有哪些状态？

转换：

```rust
enum Payment {

    Pending,

    Success {
        transaction_id:String
    },

    Failed {
        reason:String
    }

}
```

---

## 练习2：消灭 if-else

C#：

```csharp
if(status=="Paid")
{

}
else if(status=="Cancelled")
{

}
```

Rust：

```rust
match order {

    Order::Paid {} => {}

    Order::Cancelled {} => {}

}
```

---

## 练习3：设计状态机

例如订单：

```
Created
   |
Paid
   |
Shipped
   |
Completed
```

用 enum 描述：

```rust
enum OrderState {

    Created,

    Paid,

    Shipped,

    Completed

}
```

然后限制状态转换。

---

# 6. 日常训练流程（30分钟）

每天：

1. 找一个业务模型（订单、支付、审批）
2. 列出所有状态
3. 用 enum + struct 重构
4. 用 match 处理所有情况
5. 编写状态转换规则

---

# 7. 最终目标

从：

```
设计 Class
    ↓
添加字段
    ↓
增加 if 判断
```

转变为：

```
分析业务状态
    ↓
设计 ADT
    ↓
利用类型约束业务
    ↓
实现逻辑
```

Rust 的核心价值不是语法，而是训练：

> 用类型表达业务规则，让错误在编译阶段暴露。