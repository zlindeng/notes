## 问题描述

通过命令撤销当前之前的commit。

## 合并已提交，还没有推送

```
git reset --hard HEAD^1
```

**这里的关键说明**

- `HEAD`: 当前指针
- `HEAD^1`: 前一个


## 合并已经推送到远程

如果希望保留历史，应该使用：

```bash
git revert -m 1 HEAD
```

