import Foundation
import Observation
import simd

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case layout = "Layout"
    case background = "Background"
    case motion = "Motion"
    case inertia = "Inertia"
    case glass = "Glass"
    case icons = "Icons"
    case shadow = "Shadow"

    public var id: String { rawValue }
}

public enum GridPattern: String, CaseIterable, Identifiable, Codable, Sendable {
    case vita22 = "4-5-4-5-4 (22)"
    case vitaClassic10 = "3-4-3 (10)"
    case dense27 = "5-6-5-6-5 (27)"

    public var id: String { rawValue }

    public var rowCounts: [Int] {
        switch self {
        case .vita22: return [4, 5, 4, 5, 4]
        case .vitaClassic10: return [3, 4, 3]
        case .dense27: return [5, 6, 5, 6, 5]
        }
    }

    public var itemsPerPage: Int {
        rowCounts.reduce(0, +)
    }

    public var maxColumns: Int {
        rowCounts.max() ?? 5
    }
}

public enum WaveTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case classicBlue = "Vita Blue"
    case emeraldGreen = "Emerald Green"
    case aquaCyan = "Aqua Cyan"
    case royalPurple = "Royal Purple"
    case sakuraPink = "Sakura Pink"
    case sunsetOrange = "Sunset Orange"
    case crimsonRed = "Crimson Red"
    case graphite = "Graphite"

    public var id: String { rawValue }

    public struct Palette: Sendable {
        public var topColor: SIMD3<Float>
        public var midColor: SIMD3<Float>
        public var glowColor: SIMD3<Float>
        public var bottomColor: SIMD3<Float>
        public var ribbonTint: SIMD3<Float>
    }

    public var palette: Palette {
        switch self {
        case .classicBlue:
            return Palette(
                topColor: SIMD3<Float>(0.005, 0.068, 0.275),
                midColor: SIMD3<Float>(0.025, 0.245, 0.585),
                glowColor: SIMD3<Float>(0.640, 0.895, 0.985),
                bottomColor: SIMD3<Float>(0.075, 0.515, 0.825),
                ribbonTint: SIMD3<Float>(0.880, 0.975, 1.000)
            )
        case .emeraldGreen:
            return Palette(
                topColor: SIMD3<Float>(0.005, 0.135, 0.045),
                midColor: SIMD3<Float>(0.032, 0.415, 0.125),
                glowColor: SIMD3<Float>(0.665, 0.975, 0.725),
                bottomColor: SIMD3<Float>(0.055, 0.695, 0.215),
                ribbonTint: SIMD3<Float>(0.900, 1.000, 0.925)
            )
        case .aquaCyan:
            return Palette(
                topColor: SIMD3<Float>(0.006, 0.150, 0.250),
                midColor: SIMD3<Float>(0.030, 0.440, 0.580),
                glowColor: SIMD3<Float>(0.580, 0.940, 0.980),
                bottomColor: SIMD3<Float>(0.080, 0.680, 0.780),
                ribbonTint: SIMD3<Float>(0.860, 0.990, 1.000)
            )
        case .royalPurple:
            return Palette(
                topColor: SIMD3<Float>(0.095, 0.025, 0.245),
                midColor: SIMD3<Float>(0.295, 0.105, 0.575),
                glowColor: SIMD3<Float>(0.780, 0.660, 0.980),
                bottomColor: SIMD3<Float>(0.425, 0.200, 0.755),
                ribbonTint: SIMD3<Float>(0.930, 0.860, 1.000)
            )
        case .sakuraPink:
            return Palette(
                topColor: SIMD3<Float>(0.275, 0.035, 0.145),
                midColor: SIMD3<Float>(0.640, 0.165, 0.415),
                glowColor: SIMD3<Float>(0.990, 0.760, 0.870),
                bottomColor: SIMD3<Float>(0.835, 0.305, 0.555),
                ribbonTint: SIMD3<Float>(1.000, 0.900, 0.955)
            )
        case .sunsetOrange:
            return Palette(
                topColor: SIMD3<Float>(0.240, 0.055, 0.015),
                midColor: SIMD3<Float>(0.680, 0.235, 0.055),
                glowColor: SIMD3<Float>(1.000, 0.815, 0.560),
                bottomColor: SIMD3<Float>(0.875, 0.425, 0.105),
                ribbonTint: SIMD3<Float>(1.000, 0.930, 0.810)
            )
        case .crimsonRed:
            return Palette(
                topColor: SIMD3<Float>(0.230, 0.015, 0.030),
                midColor: SIMD3<Float>(0.600, 0.065, 0.110),
                glowColor: SIMD3<Float>(0.980, 0.625, 0.645),
                bottomColor: SIMD3<Float>(0.780, 0.145, 0.195),
                ribbonTint: SIMD3<Float>(1.000, 0.860, 0.875)
            )
        case .graphite:
            return Palette(
                topColor: SIMD3<Float>(0.050, 0.058, 0.072),
                midColor: SIMD3<Float>(0.185, 0.205, 0.235),
                glowColor: SIMD3<Float>(0.740, 0.785, 0.840),
                bottomColor: SIMD3<Float>(0.295, 0.325, 0.370),
                ribbonTint: SIMD3<Float>(0.910, 0.935, 0.970)
            )
        }
    }
}

public enum MotionFeelPreset: String, CaseIterable, Identifiable, Sendable {
    case calm
    case classic
    case lively

    public var id: String { rawValue }
}

public struct VitaSettingsSnapshot: Codable, Equatable, Sendable {
    // MARK: - General / Localization
    public var language: AppLanguage = .system
    public var developerModeEnabled: Bool = false

    // MARK: - Layout
    public var gridPattern: GridPattern = .vita22
    public var bubbleSizeScale: Double = 1.00          // Multiplier on responsive default diameter (~11.0% of height)
    public var horizontalSpread: Double = 1.00         // Multiplier on horizontal column pitch
    public var verticalSpread: Double = 1.00           // Multiplier on vertical row pitch
    public var verticalOffset: Double = 0.00           // Shift grid slightly up/down (-0.15...0.15 of screen H)
    public var labelFontSize: Double = 14.5            // Points at 1080p reference
    public var labelGap: Double = 11.0                 // Gap beneath bubble bottom

    // MARK: - Background
    public var waveTheme: WaveTheme = .classicBlue
    public var hueShift: Double = 0.0                  // Degrees (-180...180)
    public var waveSaturation: Double = 1.00           // 0.3...1.6
    public var waveBrightness: Double = 1.00           // 0.5...1.4
    public var waveSpeed: Double = 1.00                // 0.0...2.5
    public var waveAmplitude: Double = 1.00            // 0.3...2.0
    public var waveGlowIntensity: Double = 1.00        // 0.3...1.8
    public var waveScrollParallax: Double = 0.45       // 0.0...1.0
    public var floatingMotesIntensity: Double = 0.85   // 0.0...1.6 (PS Vita bokeh light dust)
    public var gyroParallaxStrength: Double = 0.85     // 0.0...1.5 (virtual-gyro depth & specular shimmer)
    public var perPageHueShift: Bool = false

    // MARK: - Motion
    public var enterSpeed: Double = 1.20               // 0.25...3.00x
    public var enterSpringStiffness: Double = 165.0    // 40...400
    public var enterOvershootDamping: Double = 0.60    // 0.20...1.20
    public var openSpins: Int = 2                      // 0...6 turns
    public var popHeightAndScale: Double = 1.60        // 1.00...2.50x
    public var openSpeed: Double = 1.40                // 0.20...3.00x
    public var flyOutZoom: Double = 12.0               // 2.0...16.0x
    public var windUpBeforeFlyOut: Double = 1.05       // 0.00...1.50x
    public var flyOutFadeStart: Double = 0.60          // 0.10...0.95
    public var backgroundFadeDuration: Double = 0.45   // 0.10...1.50s

    // MARK: - Inertia (refined, tactile PS Vita wobble without excessive thrashing)
    public var scrollInertiaStrength: Double = 0.92    // 0.0...2.0
    public var bubbleFollowStiffness: Double = 185.0   // 60...400
    public var bubbleFollowDamping: Double = 0.66      // 0.30...1.15
    public var pageSnapStiffness: Double = 205.0       // 80...420
    public var tiltAngleStrength: Double = 0.72        // 0.0...2.0 (refined ~20-30° 3D glass rim tilt)
    public var wobbleDamping: Double = 0.40            // 0.10...0.85 (crisp 1.5-2 cycle settle)
    public var hoverWobbleStrength: Double = 0.64      // 0.0...2.0 (subtle tactile hover rock)
    public var hoverMagneticStrength: Double = 0.75    // 0.0...1.5
    public var ambientFloatAmount: Double = 0.60       // 0.0...1.5
    public var jellySquashStrength: Double = 0.52      // 0.0...1.6
    public var neighborRipplePush: Double = 0.62       // 0.0...1.5
    public var rowCascadeLag: Double = 0.75            // 0.0...1.5
    public var soundEffectsEnabled: Bool = true
    public var soundEffectsVolume: Double = 0.45       // 0.0...1.0

    // MARK: - Glass
    public var lensRefraction: Double = 0.36           // 0.0...1.0
    public var specularIntensity: Double = 0.92        // 0.0...1.5
    public var specularSize: Double = 1.02             // 0.4...1.8
    public var rimFresnelGlow: Double = 0.76           // 0.0...1.5
    public var bottomBounceGlow: Double = 0.68         // 0.0...1.5
    public var coinThickness: Double = 0.21            // 0.05...0.35 (3D beveled glass rim thickness)
    public var backFrostOpacity: Double = 0.72         // 0.2...0.95
    public var motionBlurIntensity: Double = 1.00      // 0.0...1.8

    // MARK: - Icons
    public var iconCropZoom: Double = 1.24             // 0.90...1.55x (fills circle edge-to-edge on macOS squircles)
    public var iconVibrancy: Double = 1.06             // 0.70...1.40
    public var autoBackdropFill: Bool = true           // Pearlescent orb backdrop behind non-squircle icons
    public var showLabels: Bool = true
    public var labelShadowStrength: Double = 1.00      // 0.0...1.5

    // MARK: - Shadow
    public var shadowOpacity: Double = 0.44            // 0.0...0.9
    public var shadowSoftness: Double = 0.95           // 0.4...2.0
    public var shadowOffsetY: Double = 12.0            // 0...30 pt
    public var shadowScale: Double = 1.04              // 0.85...1.45
    public var dragShadowBoost: Double = 1.55          // 1.0...2.4

    public init() {}
}

@MainActor
@Observable
public final class VitaSettings {
    private static let storageKey = "com.vitaboard.settings.v5"
    private static let legacyStorageKeyV4 = "com.vitaboard.settings.v4"

    public var data: VitaSettingsSnapshot {
        didSet {
            guard !isLoading else { return }
            persist()
            if oldValue.language != data.language {
                onLanguageChanged?(data.language)
            }
        }
    }

    public var l10n: L10n {
        L10n(data.language)
    }

    @ObservationIgnored public var onLanguageChanged: ((AppLanguage) -> Void)?
    @ObservationIgnored private var isLoading = false

    public init(loadFromDefaults: Bool = true) {
        self.data = VitaSettingsSnapshot()
        if loadFromDefaults {
            load()
        }
    }

    public func resetTab(_ tab: SettingsTab) {
        let defaults = VitaSettingsSnapshot()
        switch tab {
        case .layout:
            data.gridPattern = defaults.gridPattern
            data.bubbleSizeScale = defaults.bubbleSizeScale
            data.horizontalSpread = defaults.horizontalSpread
            data.verticalSpread = defaults.verticalSpread
            data.verticalOffset = defaults.verticalOffset
            data.labelFontSize = defaults.labelFontSize
            data.labelGap = defaults.labelGap
        case .background:
            data.waveTheme = defaults.waveTheme
            data.hueShift = defaults.hueShift
            data.waveSaturation = defaults.waveSaturation
            data.waveBrightness = defaults.waveBrightness
            data.waveSpeed = defaults.waveSpeed
            data.waveAmplitude = defaults.waveAmplitude
            data.waveGlowIntensity = defaults.waveGlowIntensity
            data.waveScrollParallax = defaults.waveScrollParallax
            data.floatingMotesIntensity = defaults.floatingMotesIntensity
            data.gyroParallaxStrength = defaults.gyroParallaxStrength
            data.perPageHueShift = defaults.perPageHueShift
        case .motion:
            data.enterSpeed = defaults.enterSpeed
            data.enterSpringStiffness = defaults.enterSpringStiffness
            data.enterOvershootDamping = defaults.enterOvershootDamping
            data.openSpins = defaults.openSpins
            data.popHeightAndScale = defaults.popHeightAndScale
            data.openSpeed = defaults.openSpeed
            data.flyOutZoom = defaults.flyOutZoom
            data.windUpBeforeFlyOut = defaults.windUpBeforeFlyOut
            data.flyOutFadeStart = defaults.flyOutFadeStart
            data.backgroundFadeDuration = defaults.backgroundFadeDuration
        case .inertia:
            data.scrollInertiaStrength = defaults.scrollInertiaStrength
            data.bubbleFollowStiffness = defaults.bubbleFollowStiffness
            data.bubbleFollowDamping = defaults.bubbleFollowDamping
            data.pageSnapStiffness = defaults.pageSnapStiffness
            data.tiltAngleStrength = defaults.tiltAngleStrength
            data.wobbleDamping = defaults.wobbleDamping
            data.hoverWobbleStrength = defaults.hoverWobbleStrength
            data.hoverMagneticStrength = defaults.hoverMagneticStrength
            data.ambientFloatAmount = defaults.ambientFloatAmount
            data.jellySquashStrength = defaults.jellySquashStrength
            data.neighborRipplePush = defaults.neighborRipplePush
            data.rowCascadeLag = defaults.rowCascadeLag
            data.soundEffectsEnabled = defaults.soundEffectsEnabled
            data.soundEffectsVolume = defaults.soundEffectsVolume
        case .glass:
            data.lensRefraction = defaults.lensRefraction
            data.specularIntensity = defaults.specularIntensity
            data.specularSize = defaults.specularSize
            data.rimFresnelGlow = defaults.rimFresnelGlow
            data.bottomBounceGlow = defaults.bottomBounceGlow
            data.coinThickness = defaults.coinThickness
            data.backFrostOpacity = defaults.backFrostOpacity
            data.motionBlurIntensity = defaults.motionBlurIntensity
        case .icons:
            data.iconCropZoom = defaults.iconCropZoom
            data.iconVibrancy = defaults.iconVibrancy
            data.autoBackdropFill = defaults.autoBackdropFill
            data.showLabels = defaults.showLabels
            data.labelShadowStrength = defaults.labelShadowStrength
        case .shadow:
            data.shadowOpacity = defaults.shadowOpacity
            data.shadowSoftness = defaults.shadowSoftness
            data.shadowOffsetY = defaults.shadowOffsetY
            data.shadowScale = defaults.shadowScale
            data.dragShadowBoost = defaults.dragShadowBoost
        }
    }

    public var activeMotionFeelPreset: MotionFeelPreset? {
        for preset in MotionFeelPreset.allCases {
            let ref = Self.motionFeelValues(for: preset)
            if abs(data.tiltAngleStrength - ref.tilt) < 0.03
                && abs(data.wobbleDamping - ref.damping) < 0.03
                && abs(data.hoverWobbleStrength - ref.hover) < 0.03
                && abs(data.ambientFloatAmount - ref.float) < 0.03 {
                return preset
            }
        }
        return nil
    }

    public func applyMotionFeelPreset(_ preset: MotionFeelPreset) {
        let v = Self.motionFeelValues(for: preset)
        data.tiltAngleStrength = v.tilt
        data.wobbleDamping = v.damping
        data.hoverWobbleStrength = v.hover
        data.ambientFloatAmount = v.float
        data.jellySquashStrength = v.jelly
        data.scrollInertiaStrength = v.inertia
        data.neighborRipplePush = v.ripple
    }

    private static func motionFeelValues(for preset: MotionFeelPreset) -> (
        tilt: Double, damping: Double, hover: Double, float: Double, jelly: Double, inertia: Double, ripple: Double
    ) {
        switch preset {
        case .calm:
            return (tilt: 0.42, damping: 0.56, hover: 0.36, float: 0.32, jelly: 0.30, inertia: 0.65, ripple: 0.38)
        case .classic:
            let d = VitaSettingsSnapshot()
            return (
                tilt: d.tiltAngleStrength,
                damping: d.wobbleDamping,
                hover: d.hoverWobbleStrength,
                float: d.ambientFloatAmount,
                jelly: d.jellySquashStrength,
                inertia: d.scrollInertiaStrength,
                ripple: d.neighborRipplePush
            )
        case .lively:
            return (tilt: 1.05, damping: 0.28, hover: 0.95, float: 0.85, jelly: 0.78, inertia: 1.15, ripple: 0.82)
        }
    }

    public func resetAll(preserveDeveloperMode: Bool = false) {
        let currentLanguage = data.language
        let currentDevMode = data.developerModeEnabled
        var fresh = VitaSettingsSnapshot()
        fresh.language = currentLanguage
        if preserveDeveloperMode {
            fresh.developerModeEnabled = currentDevMode
        }
        data = fresh
    }

    public func resetDeveloperParameters() {
        let defaults = VitaSettingsSnapshot()
        // Preserve everyday preferences (language, theme, grid, sound, labels, dev toggle)
        let savedLanguage = data.language
        let savedDevMode = data.developerModeEnabled
        let savedTheme = data.waveTheme
        let savedGrid = data.gridPattern
        let savedShowLabels = data.showLabels
        let savedAutoBackdrop = data.autoBackdropFill
        let savedPerPageHue = data.perPageHueShift
        let savedSoundEnabled = data.soundEffectsEnabled
        let savedSoundVolume = data.soundEffectsVolume

        var next = defaults
        next.language = savedLanguage
        next.developerModeEnabled = savedDevMode
        next.waveTheme = savedTheme
        next.gridPattern = savedGrid
        next.showLabels = savedShowLabels
        next.autoBackdropFill = savedAutoBackdrop
        next.perPageHueShift = savedPerPageHue
        next.soundEffectsEnabled = savedSoundEnabled
        next.soundEffectsVolume = savedSoundVolume
        data = next
    }

    private func load() {
        if let raw = UserDefaults.standard.data(forKey: Self.storageKey) {
            isLoading = true
            defer { isLoading = false }
            if let decoded = try? JSONDecoder().decode(VitaSettingsSnapshot.self, from: raw) {
                data = decoded
            }
            return
        }

        // Smooth migration from v4: keep user's theme, language, grid & audio preferences
        // while adopting the newly refined, calmer default wobble physics!
        if let legacyRaw = UserDefaults.standard.data(forKey: Self.legacyStorageKeyV4),
           let legacyDict = try? JSONSerialization.jsonObject(with: legacyRaw) as? [String: Any] {
            var migrated = VitaSettingsSnapshot()
            if let langStr = legacyDict["language"] as? String, let lang = AppLanguage(rawValue: langStr) {
                migrated.language = lang
            }
            if let themeStr = legacyDict["waveTheme"] as? String, let theme = WaveTheme(rawValue: themeStr) {
                migrated.waveTheme = theme
            }
            if let gridStr = legacyDict["gridPattern"] as? String, let grid = GridPattern(rawValue: gridStr) {
                migrated.gridPattern = grid
            }
            if let showLabels = legacyDict["showLabels"] as? Bool {
                migrated.showLabels = showLabels
            }
            if let autoBackdrop = legacyDict["autoBackdropFill"] as? Bool {
                migrated.autoBackdropFill = autoBackdrop
            }
            if let perPage = legacyDict["perPageHueShift"] as? Bool {
                migrated.perPageHueShift = perPage
            }
            if let soundOn = legacyDict["soundEffectsEnabled"] as? Bool {
                migrated.soundEffectsEnabled = soundOn
            }
            if let soundVol = legacyDict["soundEffectsVolume"] as? Double {
                migrated.soundEffectsVolume = soundVol
            }
            isLoading = true
            data = migrated
            isLoading = false
            persist()
        }
    }

    private func persist() {
        if let encoded = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(encoded, forKey: Self.storageKey)
        }
    }
}
