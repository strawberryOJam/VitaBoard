<div align="center">
  <img src="docs/images/app-icon.png" alt="VitaBoard Icon" width="96" height="96" />
  <h1>VitaBoard</h1>
  <p>
    <strong>原生开源的 macOS 启动台（Launchpad）替代应用仿PSVita —— 3D 玻璃气泡图标、实时丝绸波浪背景、连贯启动动画与 120Hz 原生流畅体验。</strong>
  </p>
  <p>
    <b>简体中文</b> · <a href="README.en.md">English</a>
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
    <img src="https://img.shields.io/badge/Metal-4%C3%97%20MSAA-5E5CE6?style=flat-square&logo=apple&logoColor=white" alt="Metal 4x MSAA" />
    <img src="https://img.shields.io/badge/ProMotion-120%20Hz-30D158?style=flat-square" alt="120Hz ProMotion" />
    <img src="https://img.shields.io/badge/i18n-%E4%B8%AD%E6%96%87%20%2F%20English-FF9F0A?style=flat-square" alt="Bilingual UI" />
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-34C759?style=flat-square" alt="MIT License" /></a>
  </p>
</div>

<p align="center">
  <img src="docs/images/demo.gif" alt="VitaBoard 实机交互演示：零死区 3D 飞入、钟摆翻页、悬停拨动摇晃与连贯 3D 翻转启动" width="100%" />
</p>

> **零 Electron、零 WebView、零外部资源依赖** — 100% 纯原生 **Swift 6 + AppKit + SwiftUI + Metal** 驱动。内置 LZ4 图标磁盘缓存、多核并行纹理预热与秒级响应首帧渲染，灵感源自 PlayStation Vita LiveArea，支持中英双语实时热切换，采用 **MIT 开源协议**。

---

## 全动态实机展示

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/themes.gif" alt="8 套实时丝绸波浪主题动态轮播" width="100%" />
      <p align="center"><sub><b>8 套实时丝绸波浪主题（经典蓝 / 翡翠绿 / 碧海青 / 皇家紫 / 樱花粉 / 落日橙 / 绯红 / 深空灰 + 光尘视差）</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/scroll-wobble.gif" alt="翻页 3D 钟摆倾斜与悬停拨动摇晃" width="100%" />
      <p align="center"><sub><b>克制立体的 3D 钟摆翻页 & 悬停拨动摇晃（露出实体银白玻璃倒角侧壁，支持沉稳 / 经典 / 灵动三档手感）</b></sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/launch-seamless.gif" alt="冷启动应用居中持续旋转直至主窗口就绪再飞出" width="100%" />
      <p align="center"><sub><b>连贯应用启动过渡：冷启动应用未就绪时居中持续旋转 + 水波脉冲，主窗口就绪瞬间平滑回正 0° → 蓄力飞出直入应用</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/dismiss-smooth.gif" alt="镜像径向淡出退场与首帧秒开重入" width="100%" />
      <p align="center"><sub><b>镜像径向缩放淡出退场（零末帧闪现）与零死区首帧秒开重入，并支持中途打断反向丝滑衔接</b></sub></p>
    </td>
  </tr>
</table>

---

## 原生分栏设置面板 & 开发者菜单

全新设计的 macOS 原生分栏毛玻璃设置窗口支持 **跟随系统 / 简体中文 / English** 免重启实时切换；日常只向普通用户展示清爽的 **外观 / 交互与音效 / 通用** 三栏，所有 40+ 项底层着色器、光学与弹簧参数收纳在默认隐藏的 **开发者** 菜单中（可在「通用 → 显示开发者菜单」按需开启），并支持分项与一键全部重置：

<p align="center">
  <img src="docs/images/settings-showcase.gif" alt="VitaBoard 全新 macOS 分栏设置窗口与开发者参数菜单演示" width="88%" />
</p>

- **顶栏独立唤起**：从顶部菜单栏点击「VitaBoard 设置…」直接打开标准设置窗口，不会误拉起全屏启动台；在启动台内按 `Cmd + ,` 或右键打开设置时自动悬浮置顶，改动实时预览。
- **手感预设 + 进阶精调**：普通用户一键切换「沉稳 / 经典 / 灵动」三档物理手感；开发者菜单内可自由精调布局、波浪着色器、入场/启动曲线、弹簧阻尼、玻璃折射与投影参数，并提供 **重置本项** 与 **重置全部参数** 按钮。

---

## 核心特性

### 1. 真 3D 玻璃透镜气泡（Metal 4× MSAA）
- **程序化 3D 倒角圆片网格**：每个应用图标由「正面凸面玻璃穹顶 + 银白玻璃倒角侧壁 + 背面磨砂半透镜像」构成完整 3D 网格，支持桶形折射、光标联动顶部高光弯月、底部焦散反光与边缘菲涅尔光晕。
- **智能 macOS 图标适配**：标准圆角矩形图标自动裁切铺满球面，异形透明图标自动补全珠光球底，CoreText 双层阴影 Retina 标签在中英文下均锐利清晰。

### 2. 细腻克制的 3D 物理与连贯启动体验
- **成比例双轴 3D 钟摆弹簧**：翻页、拖拽与悬停时按真实速度平滑倾斜（默认约 `22°–28°` 翻页倾角与 `12°–19°` 悬停摇晃），不饱和、不夸张，1.5–2 次自然回正，支持体积守恒果冻微弹与邻近水波让位。
- **无缝衔接冷启动应用**：点击 ChatGPT、Xcode 等冷启动较慢的应用时，后台实时监测目标进程 `isFinishedLaunching` 与真实 `layer == 0` 可见主窗口（无需录屏权限）；应用尚在加载时玻璃球在屏幕中央持续流畅旋转，窗口一就绪即以角速度匹配的 C¹ 减速回正正面 `0°` → 蓄力回缩 → 15 层径向动态模糊高速飞出，直接落入已打开的应用界面，告别“转完回到空桌面干等 Dock 跳动”。
- **丝滑镜像退场与中途可打断**：按 `Esc` 或点击空白处时，标签 → 投影 → 玻璃球 → 丝绸波浪分层向前景镜头径向缩放淡出，末帧纯净清屏绝不闪帧；退场途中再次按快捷键可无跳变顺滑折返。

### 3. 零卡顿极速冷启 & 重开性能架构
- **毫秒级缓存体系**：应用列表 `apps_cache.json` 启动 `< 1ms` 直出，磁盘全量扫描移至后台静默更新；图标经单遍 CoreGraphics 光栅化并以 **LZ4 压缩缓存**（带 `mtime` 自动失效校验）存盘，重启后首页 22 颗图标数毫秒回传 GPU。
- **全异步零阻塞主线程**：多核并行解码图标与 CoreText 标签 + 单次 `MTLCommandBuffer` 批量生成 Mipmap；`AVAudioEngine` 程序化水滴音效全链路运行在独立后台队列；同屏重开复用 Metal 交换链且同步提交 Frame-0，做到呼出即见、隐藏空闲 `0.0%` CPU 占用。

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

### 运行单元测试与重导动画帧

```bash
# 运行全部 Swift Testing 单元测试（12 项核心几何、物理、缓存与窗口校验）
swift test

# 使用实机 Metal + SwiftUI 管线导出全部 README 动画帧序列
./build/VitaBoard.app/Contents/MacOS/VitaBoard --export-readme /tmp/vitaboard_frames
```

---

## 快捷键与操作指南

| 操作 | 触发方式 |
| --- | --- |
| **呼出 / 隐藏 VitaBoard** | `Option + Space`、`F4`、`Control + Option + L`，或点击顶部菜单栏图标 |
| **打开设置面板** | 菜单栏 → **VitaBoard 设置…**（直接打开窗口）；或在启动台内按 `Cmd + ,` / 右键空白处 |
| **开启开发者参数菜单** | 设置 → **通用** → 打开 **显示开发者菜单**，侧栏即出现「开发者」面板 |
| **切换中 / 英文界面** | 设置 → **通用**、菜单栏或右键菜单，即时生效免重启 |
| **上下翻页** | 触控板双指上下滑动、鼠标滚轮、`↑`/`↓`/`←`/`→`、`PageUp`/`PageDown`、`Space`，或点击左侧圆点 |
| **自定义图标排序** | 长按拖动任意气泡到目标槽位（拖至顶部/底部边缘自动跨页，自动持久化） |
| **退出启动台 / 取消等待** | 按 `Esc` 或点击空白背景 |
| **关闭设置窗口** | 点击左上角红叉、`Cmd + W` 或按 `Esc` |
| **重新扫描应用** | `Cmd + R` 或菜单栏 → **重新扫描应用** |

---

## 技术架构

```text
Sources/
├── VitaBoardApp/
│   └── main.swift                      # NSApplication 启动入口
└── VitaBoardCore/
    ├── AppDelegate.swift               # 菜单栏常驻、异步缓存启动、全局快捷键与窗口协同
    ├── Models/
    │   ├── VitaSettings.swift          # @Observable 设置模型、三档手感预设、v5 迁移与重置
    │   ├── Localization.swift          # 简体中文 / English 实时本地化词库
    │   └── AppEntry.swift              # 应用元数据、布局排序与 <1ms 启动列表缓存
    ├── Services/
    │   ├── AppScanner.swift            # 后台扫描系统与用户 .app 并提取本地化名称
    │   ├── GlobalHotkey.swift          # Carbon 全局热键（无需辅助功能权限）
    │   ├── AppLauncher.swift           # 启动目标应用并免权限检测主窗口真实就绪
    │   └── VitaSoundEngine.swift       # 独立后台队列 AVAudioEngine 水滴玻璃音效合成
    ├── Engine/
    │   ├── VitaGridLayout.swift        # 4-5-4-5-4 / 3-4-3 / 5-6-5-6-5 交错蜂巢网格数学
    │   └── VitaPhysicsEngine.swift     # 120Hz 弹簧、双轴 3D 钟摆、镜像退场与连贯等待启动状态机
    ├── Rendering/
    │   ├── Shaders.metal               # 6-Pass Metal 着色器（丝绸波浪/光尘/涟漪/投影/3D玻璃/标签/页码点）
    │   ├── BubbleMesh.swift            # 程序化 3D 凸面倒角玻璃硬币网格生成器
    │   ├── IconTextureAtlas.swift      # LZ4 磁盘图标缓存、多核并行预热、批量 Mipmap 与 CoreText 标签
    │   ├── VitaMetalRenderer.swift     # 120Hz 4× MSAA 渲染管线与离屏高帧导出
    │   └── ReadmeAssetExporter.swift   # 自动化 6 套演示 GIF 帧序列导出器
    └── UI/
        ├── LaunchpadWindow.swift       # 交换链复用与首帧即绘的全屏透明无边框窗口
        ├── LaunchpadView.swift         # 触控板/滚轮/悬停/拖拽/键盘与右键菜单交互层
        └── SettingsWindow.swift        # 原生 macOS 分栏毛玻璃设置窗口与开发者菜单
```

---

## 开源协议 & 致谢

- 本项目基于 **[MIT License](LICENSE)** 开源，欢迎自由使用、修改与分发。
- 致敬 **Sony PlayStation Vita LiveArea** 极具生命力的交互美学。
