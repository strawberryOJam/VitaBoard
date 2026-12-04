import AppKit
import SwiftUI

@MainActor
public final class SettingsWindowController {
    private let panel: NSPanel
    private let settings: VitaSettings

    public init(
        settings: VitaSettings,
        onRescanApps: @escaping () -> Void,
        onSortAppsAZ: @escaping () -> Void,
        onResetAppOrder: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.settings = settings

        let rootView = VitaBoardSettingsView(
            settings: settings,
            onRescanApps: onRescanApps,
            onSortAppsAZ: onSortAppsAZ,
            onResetAppOrder: onResetAppOrder,
            onQuit: onQuit
        )

        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = CGRect(x: 0, y: 0, width: 472, height: 628)

        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 472, height: 628),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = settings.l10n.settingsWindowTitle
        panel.titleVisibility = .visible
        panel.titlebarAppearsTransparent = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        // Float cleanly ABOVE the fullscreen VitaBoard Launchpad so every slider previews live!
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.center()
        self.panel = panel
    }

    public var isVisible: Bool {
        panel.isVisible
    }

    public func refreshLocalizedTitle() {
        panel.title = settings.l10n.settingsWindowTitle
    }

    public func show() {
        refreshLocalizedTitle()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    public func toggle() {
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            show()
        }
    }
}

// MARK: - SwiftUI Settings View (7-Tab Live Bilingual Controls)

public struct VitaBoardSettingsView: View {
    @Bindable var settings: VitaSettings
    @State private var selectedTab: SettingsTab = .motion

    let onRescanApps: () -> Void
    let onSortAppsAZ: () -> Void
    let onResetAppOrder: () -> Void
    let onQuit: () -> Void

    private var t: L10n { settings.l10n }

    public var body: some View {
        VStack(spacing: 0) {
            // Top 7-tab segmented bar
            Picker("", selection: $selectedTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(t.tabTitle(tab)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .layout:
                        layoutTab
                    case .background:
                        backgroundTab
                    case .motion:
                        motionTab
                    case .inertia:
                        inertiaTab
                    case .glass:
                        glassTab
                    case .icons:
                        iconsTab
                    case .shadow:
                        shadowTab
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            Divider()

            // Footer: [Reset Tab] [Reset All] ... [More v]
            HStack(spacing: 8) {
                Button(t.resetTab) {
                    settings.resetTab(selectedTab)
                }
                Button(t.resetAll) {
                    settings.resetAll()
                }
                Spacer()
                Menu(t.more) {
                    Menu(t.menuLanguage) {
                        ForEach(AppLanguage.allCases) { option in
                            Button {
                                settings.data.language = option
                            } label: {
                                if settings.data.language == option {
                                    Label(option.displayName(in: t.lang), systemImage: "checkmark")
                                } else {
                                    Text(option.displayName(in: t.lang))
                                }
                            }
                        }
                    }
                    Divider()
                    Button(t.menuRescanApps) { onRescanApps() }
                    Button(t.menuSortAZ) { onSortAppsAZ() }
                    Button(t.menuResetLayoutOrder) { onResetAppOrder() }
                    Divider()
                    Text(t.menuShortcutHint)
                    Divider()
                    Button(t.menuQuit, role: .destructive) { onQuit() }
                }
                .menuStyle(.borderedButton)
                .fixedSize()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.windowBackground)
        }
        .frame(width: 472, height: 628)
    }

    // MARK: - Tab 1: Layout

    private var layoutTab: some View {
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text(t.languageLabel)
                    .font(.system(size: 13))
                Picker("", selection: $settings.data.language) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(option.displayName(in: t.lang)).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(t.gridPattern)
                    .font(.system(size: 13))
                Picker("", selection: $settings.data.gridPattern) {
                    ForEach(GridPattern.allCases) { p in
                        Text(t.gridPatternName(p)).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            SliderRow(
                title: t.bubbleSize,
                value: $settings.data.bubbleSizeScale,
                range: 0.70...1.40,
                formatted: String(format: "%.2fx", settings.data.bubbleSizeScale)
            )
            SliderRow(
                title: t.horizontalSpacing,
                value: $settings.data.horizontalSpread,
                range: 0.75...1.25,
                formatted: String(format: "%.2fx", settings.data.horizontalSpread)
            )
            SliderRow(
                title: t.verticalSpacing,
                value: $settings.data.verticalSpread,
                range: 0.75...1.25,
                formatted: String(format: "%.2fx", settings.data.verticalSpread)
            )
            SliderRow(
                title: t.gridVerticalOffset,
                value: $settings.data.verticalOffset,
                range: -0.10...0.10,
                formatted: String(format: "%+.2f", settings.data.verticalOffset)
            )
            SliderRow(
                title: t.labelFontSize,
                value: $settings.data.labelFontSize,
                range: 10.0...18.0,
                formatted: String(format: "%.1f pt", settings.data.labelFontSize)
            )
            SliderRow(
                title: t.labelGap,
                value: $settings.data.labelGap,
                range: 4.0...24.0,
                formatted: String(format: "%.0f pt", settings.data.labelGap)
            )
        }
    }

    // MARK: - Tab 2: Background

    private var backgroundTab: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                Text(t.waveTheme)
                    .font(.system(size: 13))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 8)], spacing: 8) {
                    ForEach(WaveTheme.allCases) { theme in
                        ThemeSwatchButton(
                            theme: theme,
                            title: t.themeName(theme),
                            isSelected: settings.data.waveTheme == theme
                        ) {
                            settings.data.waveTheme = theme
                            settings.data.hueShift = 0.0
                        }
                    }
                }
            }

            SliderRow(
                title: t.hueShift,
                value: $settings.data.hueShift,
                range: -180.0...180.0,
                formatted: String(format: "%+.0f°", settings.data.hueShift)
            )
            SliderRow(
                title: t.saturation,
                value: $settings.data.waveSaturation,
                range: 0.30...1.60,
                formatted: String(format: "%.2fx", settings.data.waveSaturation)
            )
            SliderRow(
                title: t.brightness,
                value: $settings.data.waveBrightness,
                range: 0.50...1.40,
                formatted: String(format: "%.2fx", settings.data.waveBrightness)
            )
            SliderRow(
                title: t.waveSpeed,
                value: $settings.data.waveSpeed,
                range: 0.00...2.50,
                formatted: String(format: "%.2fx", settings.data.waveSpeed)
            )
            SliderRow(
                title: t.waveAmplitude,
                value: $settings.data.waveAmplitude,
                range: 0.30...2.00,
                formatted: String(format: "%.2fx", settings.data.waveAmplitude)
            )
            SliderRow(
                title: t.silkGlowIntensity,
                value: $settings.data.waveGlowIntensity,
                range: 0.30...1.80,
                formatted: String(format: "%.2fx", settings.data.waveGlowIntensity)
            )
            SliderRow(
                title: t.scrollParallax,
                value: $settings.data.waveScrollParallax,
                range: 0.00...1.00,
                formatted: String(format: "%.2f", settings.data.waveScrollParallax)
            )
            SliderRow(
                title: t.floatingLightMotes,
                value: $settings.data.floatingMotesIntensity,
                range: 0.00...1.60,
                formatted: String(format: "%.2fx", settings.data.floatingMotesIntensity)
            )
            SliderRow(
                title: t.gyroParallaxShimmer,
                value: $settings.data.gyroParallaxStrength,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.gyroParallaxStrength)
            )
            Toggle(t.shiftHuePerPage, isOn: $settings.data.perPageHueShift)
                .font(.system(size: 13))
        }
    }

    // MARK: - Tab 3: Motion

    private var motionTab: some View {
        Group {
            SliderRow(
                title: t.enterSpeed,
                value: $settings.data.enterSpeed,
                range: 0.25...3.00,
                formatted: String(format: "%.2fx", settings.data.enterSpeed)
            )
            SliderRow(
                title: t.enterSpringStiffness,
                value: $settings.data.enterSpringStiffness,
                range: 40.0...400.0,
                formatted: String(format: "%.0f", settings.data.enterSpringStiffness)
            )
            SliderRow(
                title: t.enterOvershootDamping,
                value: $settings.data.enterOvershootDamping,
                range: 0.20...1.20,
                formatted: String(format: "%.2f", settings.data.enterOvershootDamping)
            )

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(t.openSpins)
                        .font(.system(size: 13))
                    Spacer()
                    Text(t.spinsFormatted(settings.data.openSpins))
                        .font(.system(size: 12.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { Double(settings.data.openSpins) },
                            set: { settings.data.openSpins = Int($0.rounded()) }
                        ),
                        in: 0...6,
                        step: 1
                    )
                    Stepper("", value: $settings.data.openSpins, in: 0...6)
                        .labelsHidden()
                        .controlSize(.small)
                }
            }

            SliderRow(
                title: t.popHeightAndScale,
                value: $settings.data.popHeightAndScale,
                range: 1.00...2.50,
                formatted: String(format: "%.2fx", settings.data.popHeightAndScale)
            )
            SliderRow(
                title: t.openSpeed,
                value: $settings.data.openSpeed,
                range: 0.20...3.00,
                formatted: String(format: "%.2fx", settings.data.openSpeed)
            )
            SliderRow(
                title: t.flyOutZoom,
                value: $settings.data.flyOutZoom,
                range: 2.0...16.0,
                formatted: String(format: "%.1fx", settings.data.flyOutZoom)
            )
            SliderRow(
                title: t.windUpBeforeFlyOut,
                value: $settings.data.windUpBeforeFlyOut,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.windUpBeforeFlyOut)
            )
            SliderRow(
                title: t.flyOutFadeStart,
                value: $settings.data.flyOutFadeStart,
                range: 0.10...0.95,
                formatted: String(format: "%.2f", settings.data.flyOutFadeStart)
            )
            SliderRow(
                title: t.backgroundFadeDuration,
                value: $settings.data.backgroundFadeDuration,
                range: 0.10...1.50,
                formatted: String(format: "%.2fs", settings.data.backgroundFadeDuration)
            )
        }
    }

    // MARK: - Tab 4: Inertia

    private var inertiaTab: some View {
        Group {
            SliderRow(
                title: t.scrollInertiaStrength,
                value: $settings.data.scrollInertiaStrength,
                range: 0.00...2.00,
                formatted: String(format: "%.2fx", settings.data.scrollInertiaStrength)
            )
            SliderRow(
                title: t.bubbleFollowStiffness,
                value: $settings.data.bubbleFollowStiffness,
                range: 60.0...400.0,
                formatted: String(format: "%.0f", settings.data.bubbleFollowStiffness)
            )
            SliderRow(
                title: t.bubbleFollowDamping,
                value: $settings.data.bubbleFollowDamping,
                range: 0.30...1.15,
                formatted: String(format: "%.2f", settings.data.bubbleFollowDamping)
            )
            SliderRow(
                title: t.pageSnapStiffness,
                value: $settings.data.pageSnapStiffness,
                range: 80.0...420.0,
                formatted: String(format: "%.0f", settings.data.pageSnapStiffness)
            )
            SliderRow(
                title: t.tiltAngleStrength,
                value: $settings.data.tiltAngleStrength,
                range: 0.00...2.00,
                formatted: String(format: "%.2fx", settings.data.tiltAngleStrength)
            )
            SliderRow(
                title: t.pendulumWobbleDamping,
                value: $settings.data.wobbleDamping,
                range: 0.10...0.85,
                formatted: String(format: "%.2f", settings.data.wobbleDamping)
            )
            SliderRow(
                title: t.hoverWobbleTilt,
                value: $settings.data.hoverWobbleStrength,
                range: 0.00...2.00,
                formatted: String(format: "%.2fx", settings.data.hoverWobbleStrength)
            )
            SliderRow(
                title: t.hoverMagneticPull,
                value: $settings.data.hoverMagneticStrength,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.hoverMagneticStrength)
            )
            SliderRow(
                title: t.ambientBubbleFloat,
                value: $settings.data.ambientFloatAmount,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.ambientFloatAmount)
            )
            SliderRow(
                title: t.jellySquashStretch,
                value: $settings.data.jellySquashStrength,
                range: 0.00...1.60,
                formatted: String(format: "%.2fx", settings.data.jellySquashStrength)
            )
            SliderRow(
                title: t.neighborRipplePush,
                value: $settings.data.neighborRipplePush,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.neighborRipplePush)
            )
            SliderRow(
                title: t.rowCascadeWave,
                value: $settings.data.rowCascadeLag,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.rowCascadeLag)
            )
            Divider()
            Toggle(t.vitaSoundEffects, isOn: $settings.data.soundEffectsEnabled)
                .font(.system(size: 13))
            if settings.data.soundEffectsEnabled {
                SliderRow(
                    title: t.soundVolume,
                    value: $settings.data.soundEffectsVolume,
                    range: 0.00...1.00,
                    formatted: String(format: "%.0f%%", settings.data.soundEffectsVolume * 100)
                )
            }
        }
    }

    // MARK: - Tab 5: Glass

    private var glassTab: some View {
        Group {
            SliderRow(
                title: t.lensDomeRefraction,
                value: $settings.data.lensRefraction,
                range: 0.00...1.00,
                formatted: String(format: "%.2f", settings.data.lensRefraction)
            )
            SliderRow(
                title: t.topSpecularGloss,
                value: $settings.data.specularIntensity,
                range: 0.00...1.50,
                formatted: String(format: "%.2f", settings.data.specularIntensity)
            )
            SliderRow(
                title: t.specularHighlightSize,
                value: $settings.data.specularSize,
                range: 0.40...1.80,
                formatted: String(format: "%.2fx", settings.data.specularSize)
            )
            SliderRow(
                title: t.rimFresnelGlow,
                value: $settings.data.rimFresnelGlow,
                range: 0.00...1.50,
                formatted: String(format: "%.2f", settings.data.rimFresnelGlow)
            )
            SliderRow(
                title: t.bottomCausticBounce,
                value: $settings.data.bottomBounceGlow,
                range: 0.00...1.50,
                formatted: String(format: "%.2f", settings.data.bottomBounceGlow)
            )
            SliderRow(
                title: t.coinThickness3D,
                value: $settings.data.coinThickness,
                range: 0.05...0.35,
                formatted: String(format: "%.2f", settings.data.coinThickness)
            )
            SliderRow(
                title: t.backFaceFrostOpacity,
                value: $settings.data.backFrostOpacity,
                range: 0.20...0.95,
                formatted: String(format: "%.2f", settings.data.backFrostOpacity)
            )
            SliderRow(
                title: t.flyOutMotionBlur,
                value: $settings.data.motionBlurIntensity,
                range: 0.00...1.80,
                formatted: String(format: "%.2fx", settings.data.motionBlurIntensity)
            )
        }
    }

    // MARK: - Tab 6: Icons

    private var iconsTab: some View {
        Group {
            SliderRow(
                title: t.iconCropZoom,
                value: $settings.data.iconCropZoom,
                range: 0.90...1.55,
                formatted: String(format: "%.2fx", settings.data.iconCropZoom)
            )
            SliderRow(
                title: t.iconVibrancy,
                value: $settings.data.iconVibrancy,
                range: 0.70...1.40,
                formatted: String(format: "%.2fx", settings.data.iconVibrancy)
            )
            Toggle(t.autoPearlescentBackdrop, isOn: $settings.data.autoBackdropFill)
                .font(.system(size: 13))
            Toggle(t.showAppLabels, isOn: $settings.data.showLabels)
                .font(.system(size: 13))
            SliderRow(
                title: t.labelShadowStrength,
                value: $settings.data.labelShadowStrength,
                range: 0.00...1.50,
                formatted: String(format: "%.2f", settings.data.labelShadowStrength)
            )
        }
    }

    // MARK: - Tab 7: Shadow

    private var shadowTab: some View {
        Group {
            SliderRow(
                title: t.shadowOpacity,
                value: $settings.data.shadowOpacity,
                range: 0.00...0.90,
                formatted: String(format: "%.2f", settings.data.shadowOpacity)
            )
            SliderRow(
                title: t.shadowSoftness,
                value: $settings.data.shadowSoftness,
                range: 0.40...2.00,
                formatted: String(format: "%.2fx", settings.data.shadowSoftness)
            )
            SliderRow(
                title: t.shadowVerticalOffset,
                value: $settings.data.shadowOffsetY,
                range: 0.0...30.0,
                formatted: String(format: "%.0f pt", settings.data.shadowOffsetY)
            )
            SliderRow(
                title: t.shadowRadiusScale,
                value: $settings.data.shadowScale,
                range: 0.85...1.45,
                formatted: String(format: "%.2fx", settings.data.shadowScale)
            )
            SliderRow(
                title: t.dragLiftShadowBoost,
                value: $settings.data.dragShadowBoost,
                range: 1.00...2.40,
                formatted: String(format: "%.2fx", settings.data.dragShadowBoost)
            )
        }
    }
}

private struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let formatted: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 13))
                Spacer()
                Text(formatted)
                    .font(.system(size: 12.5).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range)
        }
    }
}

private struct ThemeSwatchButton: View {
    let theme: WaveTheme
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let p = theme.palette
        Button(action: action) {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: Double(p.topColor.x), green: Double(p.topColor.y), blue: Double(p.topColor.z)),
                                Color(red: Double(p.midColor.x), green: Double(p.midColor.y), blue: Double(p.midColor.z)),
                                Color(red: Double(p.glowColor.x), green: Double(p.glowColor.y), blue: Double(p.glowColor.z)),
                                Color(red: Double(p.bottomColor.x), green: Double(p.bottomColor.y), blue: Double(p.bottomColor.z))
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 28)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: isSelected ? 2.2 : 1)
                    )
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }
}
