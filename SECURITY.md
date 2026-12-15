# 安全策略

## 支持的版本

当前仅维护最新发布的版本（以仓库 Releases / `main` 分支为准）。提交问题前，请先确认在最新版本仍可复现。

## 如何报告漏洞

**请不要在公开 Issue 中披露安全漏洞。**

请通过 GitHub 仓库页面的 **Security → Report a vulnerability** 提交私密报告，写明：

- 影响的版本号与运行方式（Node 桌面端 / Electron 桌面端 / 浏览器预览）
- 复现步骤与潜在影响
- 如涉及 AI 史官接口，请使用伪造的占位 Key，**切勿附上真实 API Key**

## 关心的问题范围

- 本地 HTTP 宿主（`desktop/server.mjs`）的未授权访问、跨站请求或静态资源路径穿越
- Electron 主进程 / 预加载桥接（`electron/main.ts`、`electron/preload.ts`）的上下文隔离绕过或非受信来源 IPC 调用
- 存档槽位命名校验绕过导致的任意文件读写（`SAVE_SLOT_PATTERN`）
- 外部 AI 接口异常响应或提示词注入引发的异常渲染或本地接口越权
- 构建产物或发布包中意外包含本机私钥、真实存档或敏感配置文件

## 现有防护机制（便于评估影响）

- **Node 桌面宿主**：HTTP 服务仅绑定 `127.0.0.1` 随机端口；每次启动生成随机 24 字节 `SESSION_TOKEN`，所有 `/api/*` 调用校验 `x-iron-lord-token` 请求头；静态文件解析校验路径前缀防止目录穿越；存档槽位强制匹配 `/^[a-zA-Z0-9_-]{1,32}$/`，并限制请求体不超过 5 MB。
- **Electron 桌面宿主**：窗口启用 `contextIsolation: true`、`nodeIntegration: false`、`sandbox: true`，禁止新开窗口并拦截非应用来源导航；所有 `ipcMain.handle` 均校验 `assertTrustedSender`。
- **AI 代理与响应**：仅允许 `http://` / `https://` 协议的接口地址，设 35 秒超时；返回文本在 React 层按纯文本渲染，不执行 HTML 或脚本；异常或格式无法解析时自动回退离线模板。
- **CI 供应链**：GitHub Actions 第三方 Action 统一钉死在完整 commit SHA 上，权限收紧为最小只读。
