# Prism Studio · 渐变壁纸工坊 & Gemini 互动像素桌宠

一套 **100% 遵循 Antigravity 官方扩展规范** 的纯源码插件包：支持上传任意图片生成**自上而下渐变柔化 + 输入框雾感虚化**的桌面端壁纸主题（附带实时预览）、内置 **6 套**高审美预设主题（含杏花雾语 **Almond Blossom**），并自带 **Gemini 星宠** 互动像素桌宠与 `agy` 全自动额度监控。无任何二进制可执行文件、无 CDP 调试注入、无未公开接口探测。

## 核心亮点（v0.8.1）

### 1. 「壁纸工坊」自定义桌面背景（拖图即预览 · 默认渐变柔化）
打开 **Gemini 星宠** 侧边栏，切换到 **🖼 壁纸工坊** 标签页：
- **极简零繁琐操作**：点击或拖入任意 `PNG / JPG / WebP` 图片，无需调一堆参数；
- **默认「杏花雾语」渐变虚化 + 高可读阅读幕布**：`Home` 页保留上半部分清晰画作与自上而下渐变雾化；进入 `Chat` 页自动降低全屏壁纸透明度（`0.44–0.46`）并在官方 `wallpapers.chatColumn` 图层叠上**左右羽化的深色磨砂阅读幕布**，实现「两侧清晰露画、中间对话锐利不花眼」；
- **自动取色**：根据图片色调自动派生和谐的 `background` / `sidebar` / `card` / `primary` / `link` 配色；
- **桌面端实时预览**：内置模拟侧边栏 + 问候语 + 底部输入框预览框，所见即所得；
- **一键写入桌面主题**：自动压缩至 Antigravity 官方 `4 MiB` 限制内，保存为 `themes/custom-wallpaper.json`（支持随时点击「清除自定义」还原）。

### 2. 六套高审美预设主题（外观预设一键切换）
启用插件后，6 套主题直接注册到 **Settings → Appearance → Preset**：
- **Almond Blossom（杏花雾语 · Dark）**：原创青灰油画杏花壁纸 + 上下渐变雾感过渡 + 温柔奶油青配色
- **Gemini Starlight（星光猫耳 · Dark）**：深空紫黑 `#090714` + 熏衣草紫 `#A855F7` + 异色瞳粉金双点缀 + 闪烁星芒与缓动星云壁纸
- **Prism Aurora（极光呼吸 · Dark）**：午夜蓝 `#060B14` + 极光青 `#2DD4BF` + 动态极光涟漪壁纸
- **Solaris Ember（熔金余晖 · Dark）**：火山炭黑 `#11090C` + 珊瑚红 `#F43F5E` + 呼吸日冕壁纸
- **Sakura Prism（樱岚星彩 · Light）**：珍珠浅粉 `#FDF7FA` + 樱花品红 `#DB2777` + 柔光流动壁纸
- **Glacier Neon（冰川流光 · Light）**：冰川浅蓝 `#F0F7FF` + 霓虹天蓝 `#0284C7` + 极地流光壁纸

### 3. 「Gemini 星宠」物理拖拽像素桌宠（侧边栏 + 对话内嵌小卡片）
- **双模式形态**：既可在侧边栏/独立页打开 **Gemini 星宠**，也可直接在对话中通过 `summon_starlight_pet` 召唤 **186px 超紧凑内嵌横条卡片**。
- **物理拖拽与跌落互动**（严格限制在面板框内）：
  - 按住拎起 → 切换「被拎起晃脚 >_<」像素动作并随拖速倾斜；
  - 空中松手 → 重力自由落体跌到底部星光栏，触发「啪叽压扁回弹 + 晕头转向 @ @」落地动画；
  - 轻戳点击 → 切换 **暗中观察 / >w< 元气 / 打盹** 三种表情。
- **状态联动表情、漫步与彩蛋互动**：
  - 支持 **自动** 情绪模式（默认开启）：`LIVE` 生成中自动切换「敲代码」，上下文 `≥ 75%` 切换「汗颜提醒 `/compact`」，高缓存命中切换元气 `>w<`，静置超过 `45s` 自动打盹；
  - 闲置时沿星光着陆栏自主散步；**双击星宠**触发爱心/星芒粒子爆发；
  - 内置 **5 套主题联动配色皮肤**（`🎨` 一键切换星光/极光/熔金/樱岚/冰川，自动记忆）与 **可选 8-bit Web Audio 音效**（`🔇/🔊`，默认静音，零外部音频文件）。
- **悬停显示用量、互动时自动消失**：鼠标静静悬停在星宠身上即展开毛玻璃用量浮窗（5h 额度、周额度、**按对话实时切换的上下文占用**、模型名、本轮增幅 `Δ`、均缓存与**迷你趋势折线 sparkline**），**一旦开始拖拽、掉落或点击互动，浮窗立即自动隐藏**不挡视野。
- **真实侧边栏标题 & 精确 Token 遥测**：
  - 优先通过官方 `ConversationService/ListConversations` 读取侧边栏真实标题；当后台 MCP 子进程未继承 `ANTIGRAVITY_LS_ADDRESS` 时，自动实时读取本地 `annotations/*.pbtxt` 标题（显式 UTF-8 解码，支持新建/重命名即时同步，自动过滤归档与 `side_question_cascade_ids` 支线会话）；
  - **沙箱安全内联重命名（`✎`）**：替代 `window.prompt`，支持保存「📌 置顶别名」与一键「恢复侧栏」；旁附一键复制摘要按钮（`📋`）；
  - **官方 `agy usage --json` 全自动额度同步**：自动发现 `PATH` 或 `%LOCALAPPDATA%\agy\bin\agy.exe`，实时拉取 **Gemini 5h / 周额度及精确重置时间** 与 **Claude/GPT (3P) 余量**（内置 60s 节流缓存 + `↻ 立即同步` 按钮）；未安装 `agy` CLI 时自动无缝回退到手动校准栏；
  - 支持按对话独立设置上下文上限（`200K / 500K / 1M / 2M`），提供 `+1 / +5 / 0` 快捷校准与重置倒计时输入（已过重置点会高亮提示待校准）；
  - 后端按文件 `mtime + size` 内存缓存 `transcript.jsonl`，无 LS 环境变量时也可根据近 18 秒写入自动推断 `LIVE` 状态，并支持最多 20 个近期对话。
  - 底部状态栏实时标出标题来源与后端版本（`侧边栏实时` / `标题缓存` · `v0.5.2`；若仍为旧进程会提示 `旧进程待重载`）。

---

## MCP 工具一览

| 工具名 | 作用 |
| :--- | :--- |
| `open_prism_dashboard` | 打开侧边栏 / 独立页 **Gemini 星宠**，支持传入 `conversationId` 与 `conversationTitles` |
| `summon_starlight_pet` | 在对话内渲染紧凑可拖拽星宠卡片，支持传入 `conversationId` 与 `conversationTitles` |
| `refresh_prism_telemetry` | 刷新当前对话上下文占用、缓存命中率、额度与侧边栏对话列表 |
| `save_prism_quota` | 保存 5h / 周额度、重置倒计时、全局或单对话上下文上限、`conversationTitles`、`customAliases` 与 `clearCustomAlias` |
| `save_custom_wallpaper` | 保存处理后的壁纸图像（`≤ 4 MiB`）及自动配色，生成 `themes/custom-wallpaper.json` 桌面主题预设 |
| `clear_custom_wallpaper` | 移除自定义上传的壁纸主题并清理临时图片文件 |

## 更新日志

- **v0.8.1**：壁纸工坊预览框同步模拟 `chatColumn` 羽化阅读幕布与正文清晰度；加深自动派生底色并提亮正文/代码配色。
- **v0.8.0**：优化对话文字可读性：`Almond Blossom` 与自定义壁纸分离 `Home`（`0.94`）/ `Chat`（`0.44–0.46`）透明度，新增官方 `wallpapers.chatColumn` 左右羽化阅读幕布 SVG（`chat-column-veil-almond.svg` / 动态 `custom-chat-column.svg`）并强化 WCAG AA 配色对比度。
- **v0.7.2**：更新插件标题（`Prism Studio · 壁纸工坊与星宠`）、描述、`suggestedPrompts` 与完整 README 文档。
- **v0.7.1**：新增极简 **壁纸工坊** 标签页（拖入图片实时预览模拟桌面效果，默认自上而下渐变柔化与输入框雾感虚化，一键写入桌面主题 / 清除自定义）。
- **v0.7.0**：新增原创油画风 **Almond Blossom（杏花雾语）** 主题预设与 `save_custom_wallpaper` / `clear_custom_wallpaper` MCP 工具。
- **v0.6.0**：接入官方 **`agy usage --json` 全自动额度同步**（自动解析 `Gemini Models` 5h/周额度与重置时间 + `3P` 组余量，自动定位 `%LOCALAPPDATA%\agy\bin\agy.exe`，内置 60s 缓存与 `↻ 立即同步`）；同步成功后自动隐藏冗余手动输入框。
- **v0.5.2**：新增星宠 **自动** 状态联动（敲代码 / 汗颜提醒 / 元气 / 打盹）、着陆栏自主散步、双击爱心/星芒粒子爆发、5 套主题联动配色皮肤（`🎨`）与可选 8-bit 合成音效（`🔇/🔊`，默认静音）。
- **v0.5.1**：`✎` 改用沙箱安全内联重命名栏（支持置顶别名与恢复侧栏）；新增模型名徽章、`/compact` 预警脉冲、上下文趋势折线（sparkline）、本轮增幅 `Δ`、均缓存统计、一键复制摘要（`📋`）、过期重置提示、`+1/+5/0` 快捷校准与单对话上限设置。
- **v0.5.0**：新增 `tests/smoke.ps1` 自动化冒烟测试；后端加入 `transcript.jsonl` `mtime+size` 缓存、无 LS 环境变量时的 `LIVE` 推断、`customAliases`、`contextLimitsByConv`、token 历史与会话增幅统计，对话列表上限提升至 20。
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
- `themes/` & `assets/`：6 套预设主题（含杏花雾语 **Almond Blossom** 与 5 套动态星光/极光 SVG 主题）及图标/壁纸素材（自定义上传后生成 `custom-wallpaper.*`）
- `rules/AGENTS.md`：插件内置规则（对话标题同步与 GitHub 提交推送约定）
- `tests/smoke.ps1`：一键校验 BOM、PowerShell 语法、JSON 配置、UI 标记与无 LS 环境变量 MCP 端到端响应

## 运行测试
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\prism-studio\tests\smoke.ps1"
```

## 协议
MIT License
