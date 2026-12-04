<div align="center">
  <img src="docs/images/app-icon.png" alt="VitaBoard Icon" width="96" height="96" />
  <h1>VitaBoard</h1>
  <p>
    <strong>把 PlayStation Vita LiveArea 的经典 3D 玻璃气泡与丝绸波浪，原生带回 macOS 启动台。</strong>
  </p>
  <p>
    <b>简体中文</b> · <a href="README.en.md">English</a>
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
    <img src="https://img.shields.io/badge/Metal-4%C3%97%20MSAA-5E5CE6?style=flat-square" alt="Metal 4x MSAA" />
    <img src="https://img.shields.io/badge/ProMotion-120%20Hz-30D158?style=flat-square" alt="120Hz ProMotion" />
    <img src="https://img.shields.io/badge/i18n-%E4%B8%AD%E6%96%87%20%2F%20English-FF9F0A?style=flat-square" alt="Bilingual UI" />
  </p>
</div>

<p align="center">
  <img src="docs/images/demo.gif" alt="VitaBoard 实机交互演示：前景 3D 飞入、大角度钟摆翻页、悬停拨动摇晃与 3D 翻转启动" width="100%" />
</p>

> **零 Electron、零 WebView、零外部资源依赖** — 纯原生 **Swift 6 + AppKit + SwiftUI + Metal** 驱动，120Hz ProMotion 丝滑渲染。打开即自动扫描本机全部已安装应用，支持中英双语实时热切换。

---

## 视觉展示

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/hero-blue.jpg" alt="经典 Vita 蓝主界面" />
      <p align="center"><sub><b>经典 Vita 蓝（LiveArea 丝绸波浪 + 4-5-4-5-4 蜂窝网格）</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/theme-green.jpg" alt="翡翠绿波浪主题" />
      <p align="center"><sub><b>翡翠绿主题（8 套经典 Vita 配色 + 漂浮散景微光尘粒）</b></sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/scroll-3d-rock.jpg" alt="翻页时 42 度 3D 钟摆倾斜" />
      <p align="center"><sub><b>翻页 3D 钟摆大角度摇晃（露出实体银白玻璃倒角侧壁）</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/launch-3d-spin.jpg" alt="启动时 3D 玻璃硬币翻转" />
      <p align="center"><sub><b>启动应用 3D 硬币翻转（背面磨砂半透镜像 + 倒角高光）</b></sub></p>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/images/launch-flyout-blur.jpg" alt="15 层径向动态模糊飞出" width="76%" />
      <p align="center"><sub><b>深度弹弓蓄力回缩 + 15 层径向缩放动态模糊飞出，无缝衔接后台已就绪的应用</b></sub></p>
    </td>
  </tr>
</table>

---

## 实时悬浮设置面板 & 中英双语切换

所有渲染与物理参数均支持**悬浮在全屏启动台之上实时预览、所见即所得**，并提供 **跟随系统 / 简体中文 / English** 三种语言即时免重启切换：

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/settings-zh.jpg" alt="VitaBoard 简体中文设置面板" />
      <p align="center"><sub><b>简体中文界面（经典蓝背景）</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/settings-en.jpg" alt="VitaBoard English Settings Panel" />
      <p align="center"><sub><b>English UI（翡翠绿背景）</b></sub></p>
    </td>
  </tr>
</table>

---

## 核心特性

### 1. 真 3D 玻璃透镜气泡（Metal 4× MSAA）
- **程序化 3D 倒角圆片网格**：每个应用图标并非平面圆形贴图，而是由「正面凸面玻璃穹顶 + 透明银白倒角侧边 + 背面磨砂玻璃」构成的完整 3D 网格。
- **光学级玻璃材质**：支持凸面桶形折射、随光标移动的顶部高光弯月、底部内部焦散反光、边缘菲涅尔光晕以及柔和解析式球体投影。
- **智能 macOS 图标适配**：自动对标准圆角矩形图标放大裁切铺满球面，对异形透明图标自动补全经典 PS Vita 珠光球底，中文 / 英文应用名称均清晰锐利。

### 2. 真机级 PS Vita 灵动物理手感
- **双轴欠阻尼 3D 钟摆弹簧**：上下翻页、拖拽及邻近让位时气泡可达 **±52°** 大角度 3D 倾斜，落位后如实心水晶圆片般往复轻晃 2–3 次。
- **悬停拨动晃动与跷跷板倾斜**：鼠标划入气泡瞬间注入真实角速度冲量触发立体晃动，光标停留在气泡上移动时随之倾斜并泛起边缘光晕。
- **水润果冻形变与水波推开**：体积守恒的果冻挤压拉伸 + 邻近气泡轻柔水波让位 + 点击/落槽/翻页水滴涟漪。
- **完整还原 PS Vita 经典入场与启动流程**：
  - 打开启动台：所有气泡从前景镜头处（`2.55×`）由中心向外径向飞入网格并弹性过冲落位；
  - 点击启动应用：后台立即拉起目标应用，前台其余气泡向左横扫退场，选中气泡居中做真 3D 旋转 → 深度回缩蓄力 → 15 层径向动态模糊高速飞出 → 波浪背景淡出无缝呈现已打开的应用。

### 3. 实时丝绸波浪背景与原生水滴音效
- **多层交织丝绸波浪着色器**：模拟 PS3 / PS Vita XMB 流动光幕，内置 **经典蓝、翡翠绿、碧海青、皇家紫、樱花粉、落日橙、绯红、深空灰** 8 套主题，支持色相/饱和度/亮度调节、随页码变色、漂浮微光尘粒与虚拟陀螺仪视差。
- **零依赖原生合成水滴音效**：基于 `AVAudioEngine` 实时程序化合成 PS Vita 风格晶莹水滴/玻璃音效（呼出、悬停轻滴、丝滑翻页、抓起/放下气泡、点击启动、飞出气浪），可在「惯性」设置页自由开关与调节音量。

---

## 快速开始

### 环境要求
- macOS 14.0（Sonoma）及以上
- Xcode 16+ / Swift 6 工具链（含 `xcrun metal` / `metallib`）

### 构建并运行 `.app`

```bash
# 1. 克隆仓库
git clone https://github.com/strawberryOJam/VitaBoard.git
cd VitaBoard

# 2. 一键构建原生 Release 应用包（含预编译 default.metallib 与应用图标）
./scripts/build_app.sh

# 3. 启动 VitaBoard
open build/VitaBoard.app
```

> 可直接将 `build/VitaBoard.app` 拖入 `/Applications` 文件夹常驻使用。

### 运行单元测试与截图导出

```bash
# 运行全部 Swift Testing 单元测试
swift test

# 使用实机 Metal 管线重新导出 README 截图与 GIF 帧
./build/VitaBoard.app/Contents/MacOS/VitaBoard --export-readme docs/images
```

---

## 快捷键与操作指南

| 操作 | 触发方式 |
| --- | --- |
| **呼出 / 隐藏 VitaBoard** | `Option + Space`、`F4`、`Control + Option + L`，或点击菜单栏图标 |
| **打开设置面板** | 启动台内按 `Cmd + ,`、右键空白处，或菜单栏 → **VitaBoard 设置...** |
| **切换中 / 英文界面** | 菜单栏 / 右键菜单 / 设置面板「布局」页或「更多」菜单 |
| **上下翻页** | 触控板双指上下滑动、鼠标滚轮、`↑`/`↓`/`←`/`→`、`PageUp`/`PageDown`，或点击左侧圆点 |
| **自定义图标排序** | 长按拖动任意气泡到目标槽位（拖至屏幕顶部/底部边缘自动跨页，自动保存到本地） |
| **退出启动台** | 按 `Esc` 或点击空白背景 |
| **重新扫描应用** | `Cmd + R` 或菜单栏 → **重新扫描应用** |

---

## 技术架构

```text
Sources/
├── VitaBoardApp/
│   └── main.swift                      # NSApplication 启动入口
└── VitaBoardCore/
    ├── AppDelegate.swift               # 菜单栏常驻、全局快捷键与窗口生命周期
    ├── Models/
    │   ├── VitaSettings.swift          # @Observable 全 7 页设置模型与持久化
    │   ├── Localization.swift          # 简体中文 / English 实时本地化词库
    │   └── AppEntry.swift              # 应用元数据与自定义布局持久化
    ├── Services/
    │   ├── AppScanner.swift            # 扫描系统与用户已安装 .app 并提取本地化名称
    │   ├── GlobalHotkey.swift          # Carbon 全局热键（无需辅助功能权限）
    │   ├── AppLauncher.swift           # 后台静默拉起应用并与启动动画衔接
    │   └── VitaSoundEngine.swift       # AVAudioEngine 程序化 PS Vita 水滴音效合成
    ├── Engine/
    │   ├── VitaGridLayout.swift        # 4-5-4-5-4 / 3-4-3 / 5-6-5-6-5 交错网格数学
    │   └── VitaPhysicsEngine.swift     # 120Hz 弹簧阻尼、双轴 3D 钟摆、果冻形变与 4 阶段启动状态机
    ├── Rendering/
    │   ├── Shaders.metal               # 6-Pass Metal 着色器（丝绸波浪/光尘/涟漪/投影/3D玻璃/标签/页码点）
    │   ├── BubbleMesh.swift            # 程序化 3D 凸面倒角玻璃硬币网格生成器
    │   ├── IconTextureAtlas.swift      # Mipmap 图标纹理裁切、珠光球底与 Retina CoreText 标签
    │   ├── VitaMetalRenderer.swift     # 120Hz 4× MSAA 渲染管线与离屏高帧率导出
    │   └── ReadmeAssetExporter.swift   # 自动化高分截图与演示帧导出工具
    └── UI/
        ├── LaunchpadWindow.swift       # 覆盖菜单栏与 Dock 的透明全屏无边框窗口
        ├── LaunchpadView.swift         # 触控板/滚轮/悬停/拖拽/键盘与右键菜单交互层
        └── SettingsWindow.swift        # 实时悬浮 7 标签页 SwiftUI 设置面板
```

---

## 致谢

- 致敬 **Sony PlayStation Vita LiveArea** 极具生命力的交互美学。
