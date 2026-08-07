---
type: Note
---
# win11: 右键菜单管理

## 删除文件打开方式

注册表位置：

HKEY\_CURRENT\_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\[FileExts.xxx](http://FileExts.xxx)\\OpenWithList

xxx 代表文件后缀

## 删除桌面空白右键

路径：

HKEY\_CLASSES\_ROOT\\Directory\\Background\\shell

以及：

HKEY\_CLASSES\_ROOT\\Directory\\Background\\shellex\\ContextMenuHandlers
