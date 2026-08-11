---
tags:
  - dev/git
  - dev/tools
---

# git command

## 分支管理

### 本地分支推到远程 git push -u origin HEAD

> -u: --set-upstream 设置上游分支
> HEAD: 如果当前就在这个分支上，用这个，避免把分支名称写错
> git branch --show-current 显示当前分支

### 删除、清理分支

```shellscript
git branch -d feat1 # 删除本地分支
git push origin --delete feat1 # 删除远程分支
git fetch --prune # 删除本地保存的远程分支缓存，不会删除服务器分支
```

## lazygit 快捷键

- `p`: pull
- `P`: push
- `M`: merge