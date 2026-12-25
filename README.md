# Prism Studio · 动态星光主题 & Gemini 互动像素桌宠

一套 **100% 遵循 Antigravity 官方扩展规范** 的纯源码插件包：无任何二进制可执行文件、无 CDP 调试注入、无未公开接口探测。

## 核心亮点（v0.3.0）

### 1. 五套高审美动态特效主题（外观预设一键切换）
启用插件后，5 套带动态 SVG 极光/星芒壁纸的主题直接注册到 **Settings → Appearance → Preset**：
- **Gemini Starlight（星光猫耳 · Dark）**：深空紫黑 `#090714` + 熏衣草紫 `#A855F7` + 异色瞳粉金双点缀 + 闪烁星芒与缓动星云壁纸
- **Prism Aurora（极光呼吸 · Dark）**：午夜蓝 `#060B14` + 极光青 `#2DD4BF` + 动态极光涟漪壁纸
- **Solaris Ember（熔金余晖 · Dark）**：火山炭黑 `#11090C` + 珊瑚红 `#F43F5E` + 呼吸日冕壁纸
- **Sakura Prism（樱岚星彩 · Light）**：珍珠浅粉 `#FDF7FA` + 樱花品红 `#DB2777` + 柔光流动壁纸
- **Glacier Neon（冰川流光 · Light）**：冰川浅蓝 `#F0F7FF` + 霓虹天蓝 `#0284C7` + 极地流光壁纸

### 2. 「Gemini 星宠」互动像素桌宠（侧边栏 / 独立页）
- **紫发猫耳异色瞳像素小人**：支持 **「暗中观察」**、**「>w< 元气」**、**「打盹充电」** 三种可点击互动形态。
- **鼠标悬停即显用量 HUD**（也可点图钉常驻展开）：
  - **支持按对话实时切换上下文占用**：自动追踪当前正在运行的对话，或手动点选任意历史对话，每 3 秒自动刷新真实上下文体积估算。
  - **5h 额度 & 周额度**：若安装官方 `agy` CLI 自动走 `agy usage --json`，纯桌面环境下支持行内轻量微调校准并持久倒计时。

---

## 安装方式
```powershell
git clone https://github.com/joseph44-rm/prism-studio.git "$env:USERPROFILE\.gemini\config\plugins\prism-studio"
```
重启或刷新 Antigravity 后：
1. 在 **Plugins** 启用 **Prism Studio**；
2. 在 **Settings → Appearance → Preset** 直接一键切换 5 套动态主题；
3. 在右侧栏 `+` 菜单或左侧栏打开 **Gemini 星宠**。

## 协议
MIT License
