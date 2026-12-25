# Prism Studio · 动态星光主题 & Gemini 互动像素桌宠

一套 **100% 遵循 Antigravity 官方扩展规范** 的纯源码插件包：无任何二进制可执行文件、无 CDP 调试注入、无未公开接口探测。

## 核心亮点（v0.4.0）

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
