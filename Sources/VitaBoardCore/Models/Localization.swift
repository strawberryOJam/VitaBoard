import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    public var id: String { rawValue }

    /// Resolves `.system` against the user's current macOS preferred language list.
    public var resolved: ResolvedLanguage {
        switch self {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh") ? .zhHans : .en
        }
    }

    public func displayName(in resolvedLang: ResolvedLanguage) -> String {
        switch self {
        case .system:
            return resolvedLang == .zhHans ? "跟随系统" : "System"
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }
}

public enum ResolvedLanguage: Equatable, Sendable {
    case zhHans
    case en
}

/// Centralized, type-safe Simplified Chinese & English string catalog with zero restart required.
public struct L10n: Sendable {
    public let lang: ResolvedLanguage

    public init(_ appLanguage: AppLanguage) {
        self.lang = appLanguage.resolved
    }

    public init(resolved: ResolvedLanguage) {
        self.lang = resolved
    }

    private func t(_ zh: String, _ en: String) -> String {
        lang == .zhHans ? zh : en
    }

    // MARK: - App & Window Chrome
    public var settingsWindowTitle: String { t("VitaBoard 设置", "VitaBoard Settings") }
    public var menuShowVitaBoard: String { t("显示 VitaBoard", "Show VitaBoard") }
    public var menuHideVitaBoard: String { t("隐藏 VitaBoard", "Hide VitaBoard") }
    public var menuShortcutHint: String { t("快捷键：⌥Space 或 F4", "Shortcut: ⌥Space or F4") }
    public var menuSettings: String { t("VitaBoard 设置...", "VitaBoard Settings...") }
    public var menuRescanApps: String { t("重新扫描应用", "Rescan Applications") }
    public var menuSortAZ: String { t("按名称 A–Z 排序", "Sort Apps A–Z") }
    public var menuResetLayoutOrder: String { t("重置已保存排序", "Reset Saved Layout Order") }
    public var menuLanguage: String { t("语言 / Language", "Language / 语言") }
    public var menuCloseLaunchpad: String { t("关闭 VitaBoard", "Close VitaBoard") }
    public var menuQuit: String { t("退出 VitaBoard", "Quit VitaBoard") }
    public var statusTooltip: String { t("VitaBoard 启动台 (Option + Space)", "VitaBoard (Option + Space)") }

    // MARK: - Settings Sidebar & Section Headers
    public var sidebarAppearance: String { t("外观", "Appearance") }
    public var sidebarExperience: String { t("交互与音效", "Feel & Sound") }
    public var sidebarGeneral: String { t("通用", "General") }
    public var sidebarDeveloper: String { t("开发者", "Developer") }
    public var sidebarAdvancedHeader: String { t("高级调试", "ADVANCED") }

    public var appearanceSubtitle: String { t("自定义波浪主题、网格密度与图标显示", "Customize wave themes, grid layout, and icon labels") }
    public var experienceSubtitle: String { t("调整气泡动态手感、玻璃音效与快捷操作", "Tune bubble motion feel, sound effects, and shortcuts") }
    public var generalSubtitle: String { t("语言、应用库整理与开发者参数入口", "Language, app library tools, and developer options") }
    public var developerSubtitle: String { t("所有着色器、光学与物理弹簧参数实时生效", "Fine-tune shaders, glass optics, springs, and launch curves live") }

    public var sectionWaveTheme: String { t("丝绸波浪主题", "Silk Wave Theme") }
    public var sectionGridLayout: String { t("网格布局", "Grid Layout") }
    public var sectionDisplayOptions: String { t("显示选项", "Display Options") }
    public var sectionMotionFeel: String { t("气泡动态手感", "Bubble Motion Feel") }
    public var sectionSoundEffects: String { t("声音反馈", "Audio Feedback") }
    public var sectionShortcuts: String { t("快捷操作", "Shortcuts") }
    public var sectionLanguage: String { t("界面语言", "Interface Language") }
    public var sectionAppLibrary: String { t("应用库管理", "App Library") }
    public var sectionDeveloperAccess: String { t("开发者菜单", "Developer Menu") }

    public var gridShortTitleVita22: String { t("经典 22 宫格", "Classic 22") }
    public var gridShortSubVita22: String { t("4-5-4-5-4 交错蜂巢", "4-5-4-5-4 honeycomb") }
    public var gridShortTitleClassic10: String { t("舒展 10 宫格", "Spacious 10") }
    public var gridShortSubClassic10: String { t("3-4-3 掌机经典", "3-4-3 classic") }
    public var gridShortTitleDense27: String { t("紧凑 27 宫格", "Compact 27") }
    public var gridShortSubDense27: String { t("5-6-5-6-5 高密视图", "5-6-5-6-5 dense") }

    public func motionFeelTitle(_ preset: MotionFeelPreset) -> String {
        switch preset {
        case .calm: t("沉稳", "Calm")
        case .classic: t("经典", "Classic")
        case .lively: t("灵动", "Lively")
        }
    }

    public func motionFeelDescription(_ preset: MotionFeelPreset) -> String {
        switch preset {
        case .calm: t("轻微倾角，克制利落", "Gentle tilt, quick settle")
        case .classic: t("均衡弹性，自然立体", "Balanced 3D glass feel")
        case .lively: t("饱满摇晃，活泼弹跳", "Bouncier swing & float")
        }
    }

    public var motionFeelCustomBadge: String { t("已在开发者菜单中自定义", "Customized in Developer Menu") }

    public var shortcutToggleLabel: String { t("唤起 / 关闭启动台", "Toggle Launchpad") }
    public var shortcutPageLabel: String { t("上下翻页", "Switch Pages") }
    public var shortcutPageKeys: String { t("滚轮 / ↑ ↓ / 空格", "Scroll / ↑ ↓ / Space") }
    public var shortcutReorderLabel: String { t("拖拽排序图标", "Reorder Icons") }
    public var shortcutReorderKeys: String { t("长按并拖动气泡", "Click & Drag Bubble") }
    public var shortcutDismissLabel: String { t("快速退出", "Dismiss") }
    public var shortcutDismissKeys: String { t("Esc / 点击空白处", "Esc / Click Empty Area") }

    public var developerModeToggleTitle: String { t("显示开发者菜单", "Show Developer Menu") }
    public var developerModeToggleDescription: String {
        t("开启后在左侧边栏显示「开发者」菜单，可精调着色器、玻璃光学、物理弹簧与启动动画参数。",
          "Reveals the Developer menu in the sidebar to fine-tune shaders, glass optics, springs, and animations.")
    }
    public var openDeveloperMenu: String { t("前往开发者菜单", "Open Developer Menu") }

    public var devCatLayout: String { t("布局", "Layout") }
    public var devCatWave: String { t("波浪", "Wave") }
    public var devCatMotion: String { t("动画", "Motion") }
    public var devCatPhysics: String { t("物理", "Physics") }
    public var devCatOptics: String { t("光学与投影", "Optics") }

    public var devSubGlass: String { t("3D 玻璃质感", "3D Glass Surface") }
    public var devSubIcons: String { t("图标与标签渲染", "Icons & Labels") }
    public var devSubShadow: String { t("投影参数", "Drop Shadows") }

    public var resetSection: String { t("重置本项", "Reset Section") }
    public var resetDeveloperParams: String { t("重置全部参数", "Reset Parameters") }
    public var resetDefaults: String { t("恢复默认设置", "Reset to Defaults") }

    // MARK: - Settings Footer
    public var resetTab: String { t("重置本页", "Reset Tab") }
    public var resetAll: String { t("全部重置", "Reset All") }
    public var more: String { t("更多", "More") }

    // MARK: - Tabs
    public func tabTitle(_ tab: SettingsTab) -> String {
        switch tab {
        case .layout: t("布局", "Layout")
        case .background: t("背景", "Background")
        case .motion: t("动效", "Motion")
        case .inertia: t("惯性", "Inertia")
        case .glass: t("玻璃", "Glass")
        case .icons: t("图标", "Icons")
        case .shadow: t("阴影", "Shadow")
        }
    }

    // MARK: - Grid Patterns
    public func gridPatternName(_ pattern: GridPattern) -> String {
        switch pattern {
        case .vita22: t("4-5-4-5-4（22个）", "4-5-4-5-4 (22)")
        case .vitaClassic10: t("3-4-3（10个）", "3-4-3 (10)")
        case .dense27: t("5-6-5-6-5（27个）", "5-6-5-6-5 (27)")
        }
    }

    // MARK: - Wave Themes
    public func themeName(_ theme: WaveTheme) -> String {
        switch theme {
        case .classicBlue: t("经典蓝", "Vita Blue")
        case .emeraldGreen: t("翡翠绿", "Emerald Green")
        case .aquaCyan: t("碧海青", "Aqua Cyan")
        case .royalPurple: t("皇家紫", "Royal Purple")
        case .sakuraPink: t("樱花粉", "Sakura Pink")
        case .sunsetOrange: t("落日橙", "Sunset Orange")
        case .crimsonRed: t("绯红", "Crimson Red")
        case .graphite: t("深空灰", "Graphite")
        }
    }

    // MARK: - Tab 1: Layout
    public var languageLabel: String { t("界面语言", "Language") }
    public var gridPattern: String { t("网格排布", "Grid pattern") }
    public var bubbleSize: String { t("气泡大小", "Bubble size") }
    public var horizontalSpacing: String { t("水平间距", "Horizontal spacing") }
    public var verticalSpacing: String { t("垂直间距", "Vertical spacing") }
    public var gridVerticalOffset: String { t("网格纵向偏移", "Grid vertical offset") }
    public var labelFontSize: String { t("标签字号", "Label font size") }
    public var labelGap: String { t("标签间距", "Label gap") }

    // MARK: - Tab 2: Background
    public var waveTheme: String { t("波浪主题", "Wave theme") }
    public var hueShift: String { t("色相偏移", "Hue shift") }
    public var saturation: String { t("饱和度", "Saturation") }
    public var brightness: String { t("亮度", "Brightness") }
    public var waveSpeed: String { t("波浪流动速度", "Wave speed") }
    public var waveAmplitude: String { t("波浪振幅", "Wave amplitude") }
    public var silkGlowIntensity: String { t("丝绸光晕强度", "Silk glow intensity") }
    public var scrollParallax: String { t("翻页视差", "Scroll parallax") }
    public var floatingLightMotes: String { t("漂浮微光尘粒", "Floating light motes") }
    public var gyroParallaxShimmer: String { t("陀螺仪视差与反光联动", "Gyro parallax & glass shimmer") }
    public var shiftHuePerPage: String { t("随页码切换波浪色相", "Shift wave hue per page") }

    // MARK: - Tab 3: Motion
    public var enterSpeed: String { t("入场速度", "Enter speed") }
    public var enterSpringStiffness: String { t("入场弹簧刚度", "Enter spring stiffness") }
    public var enterOvershootDamping: String { t("入场回弹阻尼", "Enter overshoot damping") }
    public var openSpins: String { t("启动旋转圈数 (n)", "Open spins (n)") }
    public var popHeightAndScale: String { t("弹出高度与缩放", "Pop height & scale") }
    public var openSpeed: String { t("启动动画速度", "Open speed") }
    public var flyOutZoom: String { t("飞出放大倍率", "Fly-out zoom") }
    public var windUpBeforeFlyOut: String { t("飞出前蓄力回缩（0 = 原型）", "Wind-up before fly-out (0 = prototype)") }
    public var flyOutFadeStart: String { t("飞出淡出起点", "Fly-out fade start") }
    public var backgroundFadeDuration: String { t("背景淡出时长", "Background fade duration") }

    public func spinsFormatted(_ n: Int) -> String {
        if lang == .zhHans {
            return "\(n) 圈"
        }
        return n == 1 ? "1 turn" : "\(n) turns"
    }

    // MARK: - Tab 4: Inertia
    public var scrollInertiaStrength: String { t("翻页惯性强度", "Scroll inertia strength") }
    public var bubbleFollowStiffness: String { t("气泡跟随刚度", "Bubble follow stiffness") }
    public var bubbleFollowDamping: String { t("气泡跟随阻尼", "Bubble follow damping") }
    public var pageSnapStiffness: String { t("页面吸附刚度", "Page snap stiffness") }
    public var tiltAngleStrength: String { t("3D 摇晃倾角强度", "3D tilt angle strength") }
    public var pendulumWobbleDamping: String { t("钟摆摇晃阻尼", "Pendulum wobble damping") }
    public var hoverWobbleTilt: String { t("悬停拨动晃动幅度", "Hover wobble & balance tilt") }
    public var hoverMagneticPull: String { t("悬停磁吸与浮起", "Hover magnetic pull & lift") }
    public var ambientBubbleFloat: String { t("静止气泡漂浮感", "Ambient bubble float") }
    public var jellySquashStretch: String { t("果冻挤压与拉伸", "Jelly squash & stretch") }
    public var neighborRipplePush: String { t("邻近气泡水波推开", "Neighbor ripple push") }
    public var rowCascadeWave: String { t("逐行波浪延迟", "Row cascade wave") }
    public var vitaSoundEffects: String { t("PS Vita 水滴玻璃音效", "PS Vita water-drop sound effects") }
    public var soundVolume: String { t("音效音量", "Sound effects volume") }

    // MARK: - Tab 5: Glass
    public var lensDomeRefraction: String { t("凸面玻璃折射", "Lens dome refraction") }
    public var topSpecularGloss: String { t("顶部高光强度", "Top specular gloss") }
    public var specularHighlightSize: String { t("高光光斑大小", "Specular highlight size") }
    public var rimFresnelGlow: String { t("边缘菲涅尔光晕", "Rim Fresnel glow") }
    public var bottomCausticBounce: String { t("底部焦散反光", "Bottom caustic bounce") }
    public var coinThickness3D: String { t("3D 玻璃厚度", "3D coin thickness") }
    public var backFaceFrostOpacity: String { t("背面磨砂不透明度", "Back-face frost opacity") }
    public var flyOutMotionBlur: String { t("飞出径向动态模糊", "Fly-out zoom motion blur") }

    // MARK: - Tab 6: Icons
    public var iconCropZoom: String { t("图标裁切放大", "Icon crop & zoom") }
    public var iconVibrancy: String { t("图标色彩鲜艳度", "Icon vibrancy") }
    public var autoPearlescentBackdrop: String { t("异形图标自动珠光球底", "Auto pearlescent backdrop for irregular icons") }
    public var showAppLabels: String { t("显示应用名称", "Show application labels") }
    public var labelShadowStrength: String { t("文字阴影强度", "Label shadow strength") }

    // MARK: - Tab 7: Shadow
    public var shadowOpacity: String { t("投影不透明度", "Shadow opacity") }
    public var shadowSoftness: String { t("投影柔和度", "Shadow softness") }
    public var shadowVerticalOffset: String { t("投影纵向偏移", "Shadow vertical offset") }
    public var shadowRadiusScale: String { t("投影范围缩放", "Shadow radius scale") }
    public var dragLiftShadowBoost: String { t("拖拽抬起投影增强", "Drag lift shadow boost") }
}
