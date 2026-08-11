---
tags:
  - dev/git
  - dev/tools
---
# git command

**branch**

```bash
# 查看分支
git branch

# 切换分支
git switch dev

# 创建新分支
git switch -c dev

# 从远程分支创建本地分支并建立跟踪
git switch -c dev origin/dev

# -u: --set-upstream 设置上游分支
# HEAD: 如果当前就在这个分支上，用这个，避免把分支名称写错
# git branch --show-current 显示当前分支
git push -u origin HEAD

# 删除本地分支
git branch -d feat1

# 删除远程分支
git push origin --delete feat1

# 删除本地保存的远程分支缓存，不会删除服务器分支
git fetch --prune 
```
