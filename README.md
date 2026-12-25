# Prism Studio · Antigravity 官方合规多主题与紧凑环形胶囊插件

一套 **100% 遵循 Antigravity 官方扩展规范** 的纯源码插件包：无任何二进制可执行文件、无 CDP 调试端口注入、无未公开接口探测，安全可审计。

## 核心功能（v0.2.0）

### 1. 五套高审美光学 / 极光主题（直接走「外观预设」一键切换）
启用插件后，5 套主题会自动注册到 **Settings → Appearance → Preset** 下拉列表，无需反复打开插件页：
- **Prism Obsidian（深空黑曜 · Dark）**：`#0B0D11` 炭黑 + `#10A37F` 翡翠绿 + 底部地平线极光壁纸
- **Prism Basalt（暖炭玄岩 · Dark）**：`#121110` 暖玄岩 + `#D97706` 琥珀金 + 温润暗色调护眼代码高亮
- **Prism Aurora（极光动态 · Dark）**：`#070B14` 午夜蓝 + `#14B8A6` 极光青 + 支持减弱动态选项的呼吸极光 SVG 壁纸
- **Prism Crystal（白昼冷晶 · Light）**：`#F4F7FB` 冷晶白 + `#0284C7` 冰海蓝 + 轻光学折射壁纸
- **Prism Alabaster（暖白画册 · Light）**：`#F7F6F2` 博物馆暖白 + `#0A45D6` 钴蓝 + 极简日间纸感壁纸

### 2. 超紧凑单行环形胶囊条（MCP App: `Prism Rings`）
- 抛弃笨重大卡片，采用类似底栏胶囊的**单行极简状态条**：同屏展示 **5 小时额度环**、**周额度环**、**上下文占用环**。
- **数据源透明**：
  - 安装了官方 `agy` CLI 时自动走 `agy usage --json`；
  - 纯桌面环境下如实进入**「手动校准 + 本地日志估算」**模式，可点「校准」对照官方 `Models & Usage` 滑块同步并自动持久化倒计时。

---

## 安装方式
```powershell
git clone https://github.com/joseph44-rm/prism-studio.git "$env:USERPROFILE\.gemini\config\plugins\prism-studio"
```
重启或刷新 Antigravity 后：
1. 在 **Plugins** 启用 **Prism Studio**；
2. 在 **Settings → Appearance → Preset** 下拉框一键切换任意 5 套主题；
3. 在辅助面板 `+` 菜单或左侧栏打开 **Prism Rings**。

## 协议
MIT License
