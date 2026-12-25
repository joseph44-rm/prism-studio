# Prism Studio · Antigravity 官方合规主题与环形仪表盘插件

一套 **100% 遵循 Antigravity 官方扩展规范** 的纯源码插件包：无任何二进制可执行文件、无 CDP 调试端口注入、无未公开接口探测，安全可审计。

## 核心功能

### 1. 两套高审美光学主题（`themes/`）
- **Prism Obsidian（深空光学暗色）**：灵感源自 ChatGPT 深色质感（`#0B0D11` 主背景 + `#10A37F` 翡翠绿主色 + 高可读代码高亮 + 极细光学圆环 SVG 壁纸）。
- **Prism Alabaster（温润杂志浅色）**：博物馆纸张质感（`#F7F6F2` 暖白 + `#0A45D6` 钴蓝主色 + 极简日间光学壁纸）。

### 2. ChatGPT 风格环形额度 & 上下文仪表盘（MCP App）
- **5 小时额度环**：实时显示剩余百分比、已用百分比与重置倒计时。
- **每周额度环**：实时显示剩余 / 已用比例与周重置倒计时。
- **上下文占用环**：支持 `128K / 200K / 1M` 窗口切换，展示占用估算与剩余空间。
- **数据源透明**：
  - 若系统已安装官方 `agy` CLI，自动调用 `agy usage --json` 同步真实配额；
  - 若为纯桌面端环境（未安装 `agy`），进入**「手动校准 + 本地日志估算」**模式，对照客户端「Settings → Models & Usage」拖动滑块校准后本地持久化保存。

---

## 安装方式（适用于他人从 GitHub 安装）

### Windows（开箱即用，零依赖）
```powershell
git clone https://github.com/joseph44-rm/prism-studio.git "$env:USERPROFILE\.gemini\config\plugins\prism-studio"
```
重启或刷新 Antigravity 后：
1. 在 **Plugins** 页面启用 **Prism Studio**；
2. 在 **Settings → Appearance → Preset**（或插件详情页 Themes）中点击应用 **Prism Obsidian** 或 **Prism Alabaster**；
3. 在对话侧边栏 `+` 菜单或左侧栏打开 **Prism Rings** 即可查看环形仪表盘。

> 注：本版 MCP 后端默认使用 Windows 原生 `powershell`（零 Node/Python 依赖），如需在 macOS / Linux 运行，可按同协议替换为 Python/Node stdio 脚本。

## 协议
MIT License
