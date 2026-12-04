
### 1. Claude Code —「多文件联邦」

`%USERPROFILE%\.claude\`，另有**一个逃逸到 home 根的文件**：`%USERPROFILE%\.claude.json`。

```
~/.claude/
├── CLAUDE.md                  # 全局指令，每次会话加载
├── settings.json              # 权限 / hooks / env / 模型默认值
├── settings.local.json        # 个人覆盖（本机有；官方表格把它列为项目级）
├── rules/*.md                 # 主题规则，可按路径门控
├── skills/<name>/SKILL.md     # 技能
├── commands/ · agents/ · workflows/ · output-styles/ · agent-memory/
├── plugins/                   # 市场、installed_plugins.json、synced/
├── projects/<proj>/memory/    # Auto Memory 跨会话笔记
├── keybindings.json · themes/
└── history.jsonl · sessions/ · file-history/ · cache/ · backups/ · session-env/ · daemon/
~/.claude.json                 # 应用状态、账户/OAuth、UI 开关、个人 MCP
```
可用 `CLAUDE_CONFIG_DIR` 整体改位置。优先级大致：系统 `managed-settings.json` > CLI 参数 > 环境变量 > 项目 `.claude/settings.local.json` > 项目 `settings.json` > 用户级 settings。**同名文件按「项目覆盖用户、local 覆盖同名」叠加**，不是替换。

### 2. Codex —「单文件总控」

`%USERPROFILE%\.codex\`，可由 `CODEX_HOME` 覆盖。

```
~/.codex/                      # CODEX_HOME
├── config.toml                # 唯一总控：模型 / provider / MCP / 沙箱 / 审批 / profiles / 项目信任
├── AGENTS.md                  # 全局指令（另有 AGENTS.override.md、旧版 instructions.md）
├── auth.json                  # ⚠ 凭证，也可能走系统钥匙串
├── skills/ · rules/ · plugins/ · vendor_imports/
├── history.jsonl
├── sessions/YYYY/MM/DD/rollout-*.jsonl   # 会话回放
├── session_index.jsonl        # 桌面端会话索引
├── *.sqlite                   # state_ / logs_ / memories_ / goals_ 等状态库
├── memories/ · .codex-global-state.json
└── log|logs/ · tmp/ · browser/ · computer-use/ · generated_images/
```
项目级是 `<repo>/.codex/config.toml`（加 `hooks/`、`rules/`）。**关键差别：项目级配置要仓库被 trust 才加载**——这是防投毒，陌生仓库不能靠塞一个 `config.toml` 就拿到高权限。另外 `*.sqlite` 的数字后缀随版本变（如 `state_5.sqlite`），别在脚本里写死。

### 3. GitHub Copilot —「双宿主」

Copilot 先有 IDE 后有 CLI，所以用户目录**分两处**：

```
~/.copilot/                    # Copilot CLI；COPILOT_HOME 或 --config-dir 可改
├── config.json                # 主配置（JSONC，可编辑；/model、/theme 写入）
├── settings.json              # 用户设置（你本机有）
├── mcp-config.json            # 用户级 MCP
├── permissions-config.json    # 按项目记住的授权决定（自动管理）
├── agents/*.agent.md · skills/<name>/SKILL.md · hooks/
├── logs/ · session-state/<id>/  # events.jsonl + plans/checkpoints，供 --resume
├── session-store.db           # SQLite 跨会话索引
└── installed-plugins/ · ide/ · chats/ · plans/ · plugin-data/ · telemetry/

%APPDATA%\Code\User\           # VS Code 扩展（Linux ~/.config/Code/User）
├── settings.json              # github.copilot.* 设置
├── mcp.json · prompts/*.prompt.md     # 用户级（你本机尚未生成）
├── globalStorage/github.copilot-chat/          # 跨工作区：memory-tool/memories/
└── workspaceStorage/<hash>/GitHub.copilot-chat/  # 按工作区：聊天记录、session/repo memory
```
`~/.copilot/` 还兼作跨平台共享层（`copilot-instructions.md`、`instructions/*.instructions.md`、`agents/`）；项目级则是 `.github/`（`copilot-instructions.md`、`instructions/`、`prompts/`、`agents/`、`skills/`、`hooks/`、`mcp.json`）+ `.mcp.json` / `AGENTS.md`。官方明确：**同名时项目级覆盖用户级**。
