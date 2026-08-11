---
tags:
  - os/windows
---

# win11: 右键菜单管理

## 删除文件打开方式

注册表位置：

`HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts.xxx\OpenWithList`

xxx 代表文件后缀

## 删除桌面空白右键

路径：

`HKEY_CLASSES_ROOT\Directory\Background\shell`

以及：

`HKEY_CLASSES_ROOT\Directory\Background\shellex\ContextMenuHandlers`