---
tags:
  - dev/mq
  - dev/kafka
---

# Kafka 工作原理简述

Kafka 是一个分布式消息队列/流处理平台，核心设计是**发布-订阅模型 + 顺序日志存储**。

## 核心概念

- **Producer（生产者）**：向 Kafka 写入消息
- **Consumer（消费者）**：从 Kafka 读取消息
- **Broker**：Kafka 服务节点，多个 Broker 组成集群
- **Topic**：消息的逻辑分类，比如"订单事件"
- **Partition（分区）**：Topic 被切分成多个分区，是 Kafka 并行处理和水平扩展的关键单位

## 存储原理

每个 Partition 本质上是一个**只追加写（append-only）的日志文件**：

- 消息写入时按顺序追加到文件末尾，顺序写磁盘性能接近内存
- 每条消息有一个递增的 **offset**（偏移量），作为该消息在分区内的唯一标识
- 消息不是消费后即删除，而是按配置的保留策略（时间或大小）自动清理，所以同一批消息可以被多个消费者重复消费

## 消费模型

- 消费者属于某个 **Consumer Group**
- 同一 Group 内的消费者共同消费一个 Topic 的所有 Partition，每个 Partition 同一时刻只能被组内一个消费者消费（这就是并行度上限=分区数的原因）
- 不同 Group 之间互不影响，各自维护自己的 offset 进度，因此天然支持"广播"给多个下游系统

## 高可用

- 每个 Partition 有多个副本（Replica），一个 Leader + 若干 Follower
- 所有读写都走 Leader，Follower 异步/同步拉取数据做冗余
- Leader 挂掉后从 Follower 中选举新 Leader（早期依赖 ZooKeeper，新版本用内置的 KRaft 协议替代了 ZooKeeper）

## 为什么快

1. 顺序磁盘写入（远快于随机写）
2. 零拷贝（sendfile）减少内核态/用户态数据拷贝
3. 批量发送 + 压缩减少网络开销
4. Partition 并行读写

## 消费消息的处理流程

拉取消息 --> 处理业务 --> 处理成功后手动 commit offset