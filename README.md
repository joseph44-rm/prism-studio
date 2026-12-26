# Prism Studio · 动态星光主题 & Gemini 互动像素桌宠

一套 **100% 遵循 Antigravity 官方扩展规范** 的纯源码插件包：无任何二进制可执行文件、无 CDP 调试注入、无未公开接口探测。

## 核心亮点（v0.4.4）

### 1. 五套高审美动态特效主题（外观预设一键切换）
启用插件后，5 套带动态 SVG 极光/星芒壁纸的主题直接注册到 **Settings → Appearance → Preset**：
- **Gemini Starlight（星光猫耳 · Dark）**：深空紫黑 `#090714` + 熏衣草紫 `#A855F7` + 异色瞳粉金双点缀 + 闪烁星芒与缓动星云壁纸
- **Prism Aurora（极光呼吸 · Dark）**：午夜蓝 `#060B14` + 极光青 `#2DD4BF` + 动态极光涟漪壁纸
- **Solaris Ember（熔金余晖 · Dark）**：火山炭黑 `#11090C` + 珊瑚红 `#F43F5E` + 呼吸日冕壁纸
- **Sakura Prism（樱岚星彩 · Light）**：珍珠浅粉 `#FDF7FA` + 樱花品红 `#DB2777` + 柔光流动壁纸
- **Glacier Neon（冰川流光 · Light）**：冰川浅蓝 `#F0F7FF` + 霓虹天蓝 `#0284C7` + 极地流光壁纸

### 2. 「Gemini 星宠」物理拖拽像素桌宠（侧边栏 + 对话内嵌小卡片）
- **双模式形态**：既可在侧边栏/独立页打开 **Gemini 星宠**，也可直接在对话中通过 `summon_starlight_pet` 召唤 **186px 超紧凑内嵌横条卡片**。
- **物理拖拽与跌落互动**（严格限制在面板框内）：
  - 按住拎起 → 切换「被拎起晃脚 >_<」像素动作并随拖速倾斜；
  - 空中松手 → 重力自由落体跌到底部星光栏，触发「啪叽压扁回弹 + 晕头转向 @ @」落地动画；
  - 轻戳点击 → 切换 **暗中观察 / >w< 元气 / 打盹** 三种表情。
- **悬停显示用量、互动时自动消失**：鼠标静静悬停在星宠身上即展开毛玻璃用量浮窗（5h 额度、周额度、**按对话实时切换的上下文占用**），**一旦开始拖拽、掉落或点击互动，浮窗立即自动隐藏**不挡视野。
- **真实侧边栏标题 & 精确 Token 遥测**：
  - 优先通过官方 `ConversationService/ListConversations` 读取侧边栏真实标题；当后台 MCP 子进程未继承 `ANTIGRAVITY_LS_ADDRESS` 时，自动实时读取本地 `annotations/*.pbtxt` 标题（显式 UTF-8 解码，支持新建/重命名即时同步，自动过滤归档与 `side_question_cascade_ids` 支线会话）；
  - 支持通过 `conversationTitles` 参数或下拉框旁的 `✎` 按钮持久化自定义标题映射；
  - 直接从对话 `transcript.jsonl` 最新 `PLANNER_RESPONSE` 提取精确 token 用量与缓存命中率；
  - 底部状态栏实时标出标题来源与后端版本（`侧边栏实时` / `标题缓存` · `v0.4.4`；若仍为旧进程会提示 `旧进程待重载`）。

---

## MCP 工具一览

| 工具名 | 作用 |
| :--- | :--- |
| `open_prism_dashboard` | 打开侧边栏 / 独立页 **Gemini 星宠**，支持传入 `conversationId` 与 `conversationTitles` |
| `summon_starlight_pet` | 在对话内渲染紧凑可拖拽星宠卡片，支持传入 `conversationId` 与 `conversationTitles` |
| `refresh_prism_telemetry` | 刷新当前对话上下文占用、缓存命中率、额度与侧边栏对话列表 |
| `save_prism_quota` | 保存 5h / 周额度、重置倒计时、上下文上限、当前对话选择与 `conversationTitles` |

## 更新日志

- **v0.4.4**：新增本地 `annotations/*.pbtxt` 实时标题读取（支持新建/改名对话 3s 内自动同步，无需 `ANTIGRAVITY_LS_ADDRESS`），并自动过滤已归档对话与 `side_question_cascade_ids` 支线会话。
- **v0.4.3**：`ListConversations` 成功时严格只保留侧边栏活跃对话；底部状态栏新增版本与标题来源指示（`侧边栏实时` / `标题缓存` / `旧进程待重载`）；同步对齐 `plugin.json` 与 `serverInfo.version`。
- **v0.4.2**：新增 `conversationTitles` 持久化同步与 `✎` 手动重命名按钮；修复 Windows PowerShell 5.1 读取中文标题的 UTF-8 乱码问题；增加单目录无权限容错；新增 `rules/AGENTS.md`（标题同步规则与每次修改自动提交推送规则）。
- **v0.4.1**：从 `transcript.jsonl` 提取精确 context token 与缓存命中率。
- **v0.4.0**：加入重力拖拽与掉落物理动画、互动自动隐藏 HUD、186px 对话内嵌极简模式。

---

## 安装与更新
```powershell
git clone https://github.com/joseph44-rm/prism-studio.git "$env:USERPROFILE\.gemini\config\plugins\prism-studio"
```
重启或刷新 Antigravity 后：
1. 在 **Plugins** 启用 **Prism Studio**；
2. 在 **Settings → Appearance → Preset** 直接一键切换 5 套动态主题；
3. 在右侧栏 `+` 菜单或左侧栏打开 **Gemini 星宠**。

> **更新后热重载**：拉取或修改 `server/prism_mcp.ps1` 后，请在 **Plugins → Prism Studio** 将插件**关闭再重新开启**，即可重启后台 MCP 进程加载新版本（无需重启客户端）。

## 目录结构
- `plugin.json` / `mcp_config.json`：插件清单与 MCP stdio 服务配置
- `server/prism_mcp.ps1`：PowerShell MCP 后端服务（遥测、对话列表与标题同步）
- `ui/dashboard.html`：星宠交互与用量浮窗界面（兼顾侧边栏与内嵌横条双模式）
- `themes/` & `assets/`：5 套动态主题配置与 SVG 壁纸/图标
- `rules/AGENTS.md`：插件内置规则（对话标题同步与 GitHub 提交推送约定）

## 协议
MIT License
