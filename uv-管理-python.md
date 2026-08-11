---
tags:
  - dev/python
  - dev/tools
---

# uv 管理 Python

## 常用安装命令

- **安装最新版本**：运行 `uv python install`
- **安装指定版本**：运行 `uv python install 3.12` 或同时安装多个版本 `uv python install 3.11 3.12`
- **查看已安装与可用版本**：运行 `uv python list`
- **指定项目使用的 Python 版本**：在项目目录下运行 `uv python pin 3.12`

## 常用卸载命令

- **卸载指定版本**：运行 `uv python uninstall 3.11`
- **卸载特定小版本**：运行 `uv python uninstall 3.11.4`
- **卸载所有通过 uv 安装的版本**：运行 `uv python uninstall --all`

## 修改安装路径

- 在执行安装命令时，使用 `--install-dir` 参数直接指定你想要的存放目录
- 永久设置
  - windows: 设置环境变量 `UV_PYTHON_INSTALL_DIR`，例如 `D:\Software\uv\python`
  - mac: `export UV_PYTHON_INSTALL_DIR="$HOME/my-custom-python-path"`
  - 验证安装路径： `uv python dir`