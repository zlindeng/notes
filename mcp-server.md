---
tags:
  - dev/tools
  - dev/mcp
---

# MCP Server 配置

## md-to-wechat

```typescript
"md": {
  "type": "stdio",
  "args": [
    "/c",
    "cd /d D:\\Personal\\BSI\\Documents\\RefCode\\md\\packages\\mcp-server && node.exe --import tsx/esm run.mjs"
  ],
  "command": "cmd.exe"
},
```