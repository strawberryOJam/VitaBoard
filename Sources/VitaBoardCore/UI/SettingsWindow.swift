import AppKit
import SwiftUI

@MainActor
private final class SettingsWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
public final class SettingsWindowController {
    private let window: SettingsWindow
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
        hosting.safeAreaRegions = []
        hosting.frame = CGRect(x: 0, y: 0, width: 676, height: 596)

        let window = SettingsWindow(
            contentRect: CGRect(x: 0, y: 0, width: 676, height: 596),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = settings.l10n.settingsWindowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.level = .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = hosting
        window.center()
        self.window = window
    }

    public var isVisible: Bool {
        window.isVisible
    }

    internal var underlyingWindow: NSWindow {
        window
    }

    public func refreshLocalizedTitle() {
        window.title = settings.l10n.settingsWindowTitle
    }

    public func setFloatingAboveLaunchpad(_ aboveLaunchpad: Bool) {
        window.level = aboveLaunchpad
            ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
            : .normal
    }

    public func show(aboveLaunchpad: Bool = false) {
        refreshLocalizedTitle()
        setFloatingAboveLaunchpad(aboveLaunchpad)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    public func close() {
        window.close()
    }

    public func toggle(aboveLaunchpad: Bool = false) {
        if window.isVisible {
            window.orderOut(nil)
        } else {
            show(aboveLaunchpad: aboveLaunchpad)
        }
    }
}

// MARK: - Navigation Models

internal enum SettingsSection: String, Identifiable, Hashable {
    case appearance
    case experience
    case general
    case developer

    var id: String { rawValue }
}

internal enum DeveloperCategory: String, CaseIterable, Identifiable {
    case layout
    case wave
    case motion
    case physics
    case optics

    var id: String { rawValue }
}

// MARK: - Native macOS Split-Pane Settings View

public struct VitaBoardSettingsView: View {
    @Bindable var settings: VitaSettings
    @State private var selectedSection: SettingsSection
    @State private var selectedDevCategory: DeveloperCategory

    let onRescanApps: () -> Void
    let onSortAppsAZ: () -> Void
    let onResetAppOrder: () -> Void
    let onQuit: () -> Void

    private var t: L10n { settings.l10n }

    public init(
        settings: VitaSettings,
        onRescanApps: @escaping () -> Void,
        onSortAppsAZ: @escaping () -> Void,
        onResetAppOrder: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.settings = settings
        self._selectedSection = State(initialValue: .appearance)
        self._selectedDevCategory = State(initialValue: .physics)
        self.onRescanApps = onRescanApps
        self.onSortAppsAZ = onSortAppsAZ
        self.onResetAppOrder = onResetAppOrder
        self.onQuit = onQuit
    }

    internal init(
        settings: VitaSettings,
        initialSection: SettingsSection,
        initialDevCategory: DeveloperCategory = .physics,
        onRescanApps: @escaping () -> Void,
        onSortAppsAZ: @escaping () -> Void,
        onResetAppOrder: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.settings = settings
        self._selectedSection = State(initialValue: initialSection)
        self._selectedDevCategory = State(initialValue: initialDevCategory)
        self.onRescanApps = onRescanApps
        self.onSortAppsAZ = onSortAppsAZ
        self.onResetAppOrder = onResetAppOrder
        self.onQuit = onQuit
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 192)
                .background(VisualEffectView(material: .sidebar, blendingMode: .behindWindow))

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(width: 1)

            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(VisualEffectView(material: .windowBackground, blendingMode: .behindWindow))
        }
        .frame(width: 676, height: 596)
        .ignoresSafeArea(.all, edges: .top)
        .onChange(of: settings.data.developerModeEnabled) { _, enabled in
            if !enabled && selectedSection == .developer {
                withAnimation(.easeInOut(duration: 0.18)) {
                    selectedSection = .general
                }
            }
        }
    }

    // MARK: - Left Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand Header below macOS traffic lights
            HStack(spacing: 9) {
                VitaMiniOrbIcon()
                    .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text("VitaBoard")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("v1.0.1")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 38)
            .padding(.bottom, 18)

            // Primary everyday sections
            VStack(spacing: 3) {
                SidebarNavRow(
                    title: t.sidebarAppearance,
                    symbol: "paintpalette.fill",
                    badgeColors: [Color(red: 0.12, green: 0.56, blue: 0.98), Color(red: 0.08, green: 0.36, blue: 0.85)],
                    isSelected: selectedSection == .appearance
                ) {
                    selectedSection = .appearance
                }

                SidebarNavRow(
                    title: t.sidebarExperience,
                    symbol: "sparkles",
                    badgeColors: [Color(red: 0.52, green: 0.38, blue: 0.96), Color(red: 0.34, green: 0.22, blue: 0.80)],
                    isSelected: selectedSection == .experience
                ) {
                    selectedSection = .experience
                }

                SidebarNavRow(
                    title: t.sidebarGeneral,
                    symbol: "gearshape.fill",
                    badgeColors: [Color(red: 0.48, green: 0.52, blue: 0.58), Color(red: 0.32, green: 0.36, blue: 0.42)],
                    isSelected: selectedSection == .general
                ) {
                    selectedSection = .general
                }
            }
            .padding(.horizontal, 10)

            // Conditional Developer Section (hidden for normal users unless explicitly enabled)
            if settings.data.developerModeEnabled {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                        .padding(.horizontal, 14)
                        .padding(.top, 14)
                        .padding(.bottom, 4)

                    Text(t.sidebarAdvancedHeader)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 16)

                    SidebarNavRow(
                        title: t.sidebarDeveloper,
                        symbol: "wrench.and.screwdriver.fill",
                        badgeColors: [Color(red: 0.96, green: 0.55, blue: 0.14), Color(red: 0.84, green: 0.36, blue: 0.08)],
                        isSelected: selectedSection == .developer
                    ) {
                        selectedSection = .developer
                    }
                    .padding(.horizontal, 10)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Spacer()

            // Quiet Reset action at bottom of sidebar
            Divider()
                .padding(.horizontal, 12)
            Button {
                settings.resetAll(preserveDeveloperMode: true)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11.5, weight: .medium))
                    Text(t.resetDefaults)
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Right Detail Pane

    private var detailPane: some View {
        VStack(spacing: 0) {
            // Sticky Section Header
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(headerTitle)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(headerSubtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if selectedSection == .developer {
                    HStack(spacing: 6) {
                        Button(t.resetSection) {
                            resetSelectedDeveloperCategory()
                        }
                        .controlSize(.small)

                        Button {
                            settings.resetDeveloperParameters()
                        } label: {
                            Label(t.resetDeveloperParams, systemImage: "arrow.counterclockwise")
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedSection {
                    case .appearance:
                        appearanceContent
                    case .experience:
                        experienceContent
                    case .general:
                        generalContent
                    case .developer:
                        developerContent
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
        }
    }

    private var headerTitle: String {
        switch selectedSection {
        case .appearance: t.sidebarAppearance
        case .experience: t.sidebarExperience
        case .general: t.sidebarGeneral
        case .developer: t.sidebarDeveloper
        }
    }

    private var headerSubtitle: String {
        switch selectedSection {
        case .appearance: t.appearanceSubtitle
        case .experience: t.experienceSubtitle
        case .general: t.generalSubtitle
        case .developer: t.developerSubtitle
        }
    }

    // MARK: - 1. Appearance (Everyday Users)

    private var appearanceContent: some View {
        Group {
            SettingsSectionBlock(title: t.sectionWaveTheme) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                    spacing: 10
                ) {
                    ForEach(WaveTheme.allCases) { theme in
                        SilkWaveThemeCard(
                            theme: theme,
                            title: t.themeName(theme),
                            isSelected: settings.data.waveTheme == theme
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                settings.data.waveTheme = theme
                                settings.data.hueShift = 0.0
                            }
                        }
                    }
                }
            }

            SettingsSectionBlock(title: t.sectionGridLayout) {
                HStack(spacing: 10) {
                    GridDensityCard(
                        pattern: .vitaClassic10,
                        title: t.gridShortTitleClassic10,
                        subtitle: t.gridShortSubClassic10,
                        isSelected: settings.data.gridPattern == .vitaClassic10
                    ) {
                        settings.data.gridPattern = .vitaClassic10
                    }

                    GridDensityCard(
                        pattern: .vita22,
                        title: t.gridShortTitleVita22,
                        subtitle: t.gridShortSubVita22,
                        isSelected: settings.data.gridPattern == .vita22
                    ) {
                        settings.data.gridPattern = .vita22
                    }

                    GridDensityCard(
                        pattern: .dense27,
                        title: t.gridShortTitleDense27,
                        subtitle: t.gridShortSubDense27,
                        isSelected: settings.data.gridPattern == .dense27
                    ) {
                        settings.data.gridPattern = .dense27
                    }
                }
            }

            SettingsSectionBlock(title: t.sectionDisplayOptions) {
                SettingsGroupCard {
                    ToggleRow(title: t.showAppLabels, isOn: $settings.data.showLabels)
                    CardDivider()
                    ToggleRow(title: t.autoPearlescentBackdrop, isOn: $settings.data.autoBackdropFill)
                    CardDivider()
                    ToggleRow(title: t.shiftHuePerPage, isOn: $settings.data.perPageHueShift)
                }
            }
        }
    }

    // MARK: - 2. Feel & Sound (Everyday Users)

    private var experienceContent: some View {
        Group {
            SettingsSectionBlock(
                title: t.sectionMotionFeel,
                trailingBadge: settings.activeMotionFeelPreset == nil ? t.motionFeelCustomBadge : nil
            ) {
                HStack(spacing: 10) {
                    ForEach(MotionFeelPreset.allCases) { preset in
                        MotionFeelCard(
                            preset: preset,
                            title: t.motionFeelTitle(preset),
                            description: t.motionFeelDescription(preset),
                            isSelected: settings.activeMotionFeelPreset == preset
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                settings.applyMotionFeelPreset(preset)
                            }
                        }
                    }
                }
            }

            SettingsSectionBlock(title: t.sectionSoundEffects) {
                SettingsGroupCard {
                    ToggleRow(title: t.vitaSoundEffects, isOn: $settings.data.soundEffectsEnabled)
                    if settings.data.soundEffectsEnabled {
                        CardDivider()
                        HStack(spacing: 12) {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(width: 16)
                            Text(t.soundVolume)
                                .font(.system(size: 13))
                            Slider(value: $settings.data.soundEffectsVolume, in: 0.0...1.0)
                                .controlSize(.small)
                            Text(String(format: "%.0f%%", settings.data.soundEffectsVolume * 100))
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }

            SettingsSectionBlock(title: t.sectionShortcuts) {
                SettingsGroupCard {
                    ShortcutInfoRow(label: t.shortcutToggleLabel, keys: "⌥ Space / F4")
                    CardDivider()
                    ShortcutInfoRow(label: t.shortcutPageLabel, keys: t.shortcutPageKeys)
                    CardDivider()
                    ShortcutInfoRow(label: t.shortcutReorderLabel, keys: t.shortcutReorderKeys)
                    CardDivider()
                    ShortcutInfoRow(label: t.shortcutDismissLabel, keys: t.shortcutDismissKeys)
                }
            }
        }
    }

    // MARK: - 3. General (Everyday Users + Developer Menu Switch)

    private var generalContent: some View {
        Group {
            SettingsSectionBlock(title: t.sectionLanguage) {
                SettingsGroupCard {
                    HStack {
                        Text(t.languageLabel)
                            .font(.system(size: 13))
                        Spacer()
                        Picker("", selection: $settings.data.language) {
                            ForEach(AppLanguage.allCases) { option in
                                Text(option.displayName(in: t.lang)).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 248)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                }
            }

            SettingsSectionBlock(title: t.sectionAppLibrary) {
                SettingsGroupCard {
                    ActionLinkRow(title: t.menuRescanApps, symbol: "arrow.clockwise", action: onRescanApps)
                    CardDivider()
                    ActionLinkRow(title: t.menuSortAZ, symbol: "textformat.abc", action: onSortAppsAZ)
                    CardDivider()
                    ActionLinkRow(title: t.menuResetLayoutOrder, symbol: "arrow.uturn.backward", action: onResetAppOrder)
                }
            }

            SettingsSectionBlock(title: t.sectionDeveloperAccess) {
                SettingsGroupCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t.developerModeToggleTitle)
                                    .font(.system(size: 13, weight: .medium))
                                Text(t.developerModeToggleDescription)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 14)
                            Toggle("", isOn: $settings.data.developerModeEnabled.animation(.easeInOut(duration: 0.18)))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }

                        if settings.data.developerModeEnabled {
                            Divider()
                                .padding(.top, 2)
                            HStack {
                                Spacer()
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        selectedSection = .developer
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(t.openDeveloperMenu)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10.5, weight: .semibold))
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            }

            HStack {
                Button(t.resetDefaults) {
                    settings.resetAll(preserveDeveloperMode: true)
                }
                Spacer()
                Button(t.menuQuit, role: .destructive) {
                    onQuit()
                }
            }
            .padding(.top, 4)
        }
    }

    // MARK: - 4. Developer Menu (All Parametric Controls)

    private var developerContent: some View {
        Group {
            Picker("", selection: $selectedDevCategory) {
                Text(t.devCatLayout).tag(DeveloperCategory.layout)
                Text(t.devCatWave).tag(DeveloperCategory.wave)
                Text(t.devCatMotion).tag(DeveloperCategory.motion)
                Text(t.devCatPhysics).tag(DeveloperCategory.physics)
                Text(t.devCatOptics).tag(DeveloperCategory.optics)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch selectedDevCategory {
            case .layout:
                devLayoutControls
            case .wave:
                devWaveControls
            case .motion:
                devMotionControls
            case .physics:
                devPhysicsControls
            case .optics:
                devOpticsControls
            }
        }
    }

    private func resetSelectedDeveloperCategory() {
        switch selectedDevCategory {
        case .layout:
            settings.resetTab(.layout)
        case .wave:
            settings.resetTab(.background)
        case .motion:
            settings.resetTab(.motion)
        case .physics:
            settings.resetTab(.inertia)
        case .optics:
            settings.resetTab(.glass)
            settings.resetTab(.icons)
            settings.resetTab(.shadow)
        }
    }

    private var devLayoutControls: some View {
        SettingsGroupCard {
            ParamSliderRow(
                title: t.bubbleSize,
                value: $settings.data.bubbleSizeScale,
                range: 0.70...1.40,
                formatted: String(format: "%.2fx", settings.data.bubbleSizeScale)
            )
            CardDivider()
            ParamSliderRow(
                title: t.horizontalSpacing,
                value: $settings.data.horizontalSpread,
                range: 0.75...1.25,
                formatted: String(format: "%.2fx", settings.data.horizontalSpread)
            )
            CardDivider()
            ParamSliderRow(
                title: t.verticalSpacing,
                value: $settings.data.verticalSpread,
                range: 0.75...1.25,
                formatted: String(format: "%.2fx", settings.data.verticalSpread)
            )
            CardDivider()
            ParamSliderRow(
                title: t.gridVerticalOffset,
                value: $settings.data.verticalOffset,
                range: -0.10...0.10,
                formatted: String(format: "%+.2f", settings.data.verticalOffset)
            )
            CardDivider()
            ParamSliderRow(
                title: t.labelFontSize,
                value: $settings.data.labelFontSize,
                range: 10.0...18.0,
                formatted: String(format: "%.1f pt", settings.data.labelFontSize)
            )
            CardDivider()
            ParamSliderRow(
                title: t.labelGap,
                value: $settings.data.labelGap,
                range: 4.0...24.0,
                formatted: String(format: "%.0f pt", settings.data.labelGap)
            )
        }
    }

    private var devWaveControls: some View {
        SettingsGroupCard {
            ParamSliderRow(
                title: t.hueShift,
                value: $settings.data.hueShift,
                range: -180.0...180.0,
                formatted: String(format: "%+.0f°", settings.data.hueShift)
            )
            CardDivider()
            ParamSliderRow(
                title: t.saturation,
                value: $settings.data.waveSaturation,
                range: 0.30...1.60,
                formatted: String(format: "%.2fx", settings.data.waveSaturation)
            )
            CardDivider()
            ParamSliderRow(
                title: t.brightness,
                value: $settings.data.waveBrightness,
                range: 0.50...1.40,
                formatted: String(format: "%.2fx", settings.data.waveBrightness)
            )
            CardDivider()
            ParamSliderRow(
                title: t.waveSpeed,
                value: $settings.data.waveSpeed,
                range: 0.00...2.50,
                formatted: String(format: "%.2fx", settings.data.waveSpeed)
            )
            CardDivider()
            ParamSliderRow(
                title: t.waveAmplitude,
                value: $settings.data.waveAmplitude,
                range: 0.30...2.00,
                formatted: String(format: "%.2fx", settings.data.waveAmplitude)
            )
            CardDivider()
            ParamSliderRow(
                title: t.silkGlowIntensity,
                value: $settings.data.waveGlowIntensity,
                range: 0.30...1.80,
                formatted: String(format: "%.2fx", settings.data.waveGlowIntensity)
            )
            CardDivider()
            ParamSliderRow(
                title: t.scrollParallax,
                value: $settings.data.waveScrollParallax,
                range: 0.00...1.00,
                formatted: String(format: "%.2f", settings.data.waveScrollParallax)
            )
            CardDivider()
            ParamSliderRow(
                title: t.floatingLightMotes,
                value: $settings.data.floatingMotesIntensity,
                range: 0.00...1.60,
                formatted: String(format: "%.2fx", settings.data.floatingMotesIntensity)
            )
            CardDivider()
            ParamSliderRow(
                title: t.gyroParallaxShimmer,
                value: $settings.data.gyroParallaxStrength,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.gyroParallaxStrength)
            )
        }
    }

    private var devMotionControls: some View {
        SettingsGroupCard {
            ParamSliderRow(
                title: t.enterSpeed,
                value: $settings.data.enterSpeed,
                range: 0.25...3.00,
                formatted: String(format: "%.2fx", settings.data.enterSpeed)
            )
            CardDivider()
            ParamSliderRow(
                title: t.enterSpringStiffness,
                value: $settings.data.enterSpringStiffness,
                range: 40.0...400.0,
                formatted: String(format: "%.0f", settings.data.enterSpringStiffness)
            )
            CardDivider()
            ParamSliderRow(
                title: t.enterOvershootDamping,
                value: $settings.data.enterOvershootDamping,
                range: 0.20...1.20,
                formatted: String(format: "%.2f", settings.data.enterOvershootDamping)
            )
            CardDivider()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(t.openSpins)
                        .font(.system(size: 12.5))
                    Spacer()
                    Text(t.spinsFormatted(settings.data.openSpins))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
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
                    .controlSize(.small)
                    Stepper("", value: $settings.data.openSpins, in: 0...6)
                        .labelsHidden()
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            CardDivider()
            ParamSliderRow(
                title: t.popHeightAndScale,
                value: $settings.data.popHeightAndScale,
                range: 1.00...2.50,
                formatted: String(format: "%.2fx", settings.data.popHeightAndScale)
            )
            CardDivider()
            ParamSliderRow(
                title: t.openSpeed,
                value: $settings.data.openSpeed,
                range: 0.20...3.00,
                formatted: String(format: "%.2fx", settings.data.openSpeed)
            )
            CardDivider()
            ParamSliderRow(
                title: t.flyOutZoom,
                value: $settings.data.flyOutZoom,
                range: 2.0...16.0,
                formatted: String(format: "%.1fx", settings.data.flyOutZoom)
            )
            CardDivider()
            ParamSliderRow(
                title: t.windUpBeforeFlyOut,
                value: $settings.data.windUpBeforeFlyOut,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.windUpBeforeFlyOut)
            )
            CardDivider()
            ParamSliderRow(
                title: t.flyOutFadeStart,
                value: $settings.data.flyOutFadeStart,
                range: 0.10...0.95,
                formatted: String(format: "%.2f", settings.data.flyOutFadeStart)
            )
            CardDivider()
            ParamSliderRow(
                title: t.backgroundFadeDuration,
                value: $settings.data.backgroundFadeDuration,
                range: 0.10...1.50,
                formatted: String(format: "%.2fs", settings.data.backgroundFadeDuration)
            )
        }
    }

    private var devPhysicsControls: some View {
        SettingsGroupCard {
            ParamSliderRow(
                title: t.tiltAngleStrength,
                value: $settings.data.tiltAngleStrength,
                range: 0.00...2.00,
                formatted: String(format: "%.2fx", settings.data.tiltAngleStrength)
            )
            CardDivider()
            ParamSliderRow(
                title: t.pendulumWobbleDamping,
                value: $settings.data.wobbleDamping,
                range: 0.10...0.85,
                formatted: String(format: "%.2f", settings.data.wobbleDamping)
            )
            CardDivider()
            ParamSliderRow(
                title: t.hoverWobbleTilt,
                value: $settings.data.hoverWobbleStrength,
                range: 0.00...2.00,
                formatted: String(format: "%.2fx", settings.data.hoverWobbleStrength)
            )
            CardDivider()
            ParamSliderRow(
                title: t.hoverMagneticPull,
                value: $settings.data.hoverMagneticStrength,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.hoverMagneticStrength)
            )
            CardDivider()
            ParamSliderRow(
                title: t.ambientBubbleFloat,
                value: $settings.data.ambientFloatAmount,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.ambientFloatAmount)
            )
            CardDivider()
            ParamSliderRow(
                title: t.jellySquashStretch,
                value: $settings.data.jellySquashStrength,
                range: 0.00...1.60,
                formatted: String(format: "%.2fx", settings.data.jellySquashStrength)
            )
            CardDivider()
            ParamSliderRow(
                title: t.scrollInertiaStrength,
                value: $settings.data.scrollInertiaStrength,
                range: 0.00...2.00,
                formatted: String(format: "%.2fx", settings.data.scrollInertiaStrength)
            )
            CardDivider()
            ParamSliderRow(
                title: t.bubbleFollowStiffness,
                value: $settings.data.bubbleFollowStiffness,
                range: 60.0...400.0,
                formatted: String(format: "%.0f", settings.data.bubbleFollowStiffness)
            )
            CardDivider()
            ParamSliderRow(
                title: t.bubbleFollowDamping,
                value: $settings.data.bubbleFollowDamping,
                range: 0.30...1.15,
                formatted: String(format: "%.2f", settings.data.bubbleFollowDamping)
            )
            CardDivider()
            ParamSliderRow(
                title: t.pageSnapStiffness,
                value: $settings.data.pageSnapStiffness,
                range: 80.0...420.0,
                formatted: String(format: "%.0f", settings.data.pageSnapStiffness)
            )
            CardDivider()
            ParamSliderRow(
                title: t.neighborRipplePush,
                value: $settings.data.neighborRipplePush,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.neighborRipplePush)
            )
            CardDivider()
            ParamSliderRow(
                title: t.rowCascadeWave,
                value: $settings.data.rowCascadeLag,
                range: 0.00...1.50,
                formatted: String(format: "%.2fx", settings.data.rowCascadeLag)
            )
        }
    }

    private var devOpticsControls: some View {
        Group {
            SettingsSectionBlock(title: t.devSubGlass) {
                SettingsGroupCard {
                    ParamSliderRow(
                        title: t.lensDomeRefraction,
                        value: $settings.data.lensRefraction,
                        range: 0.00...1.00,
                        formatted: String(format: "%.2f", settings.data.lensRefraction)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.topSpecularGloss,
                        value: $settings.data.specularIntensity,
                        range: 0.00...1.50,
                        formatted: String(format: "%.2f", settings.data.specularIntensity)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.specularHighlightSize,
                        value: $settings.data.specularSize,
                        range: 0.40...1.80,
                        formatted: String(format: "%.2fx", settings.data.specularSize)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.rimFresnelGlow,
                        value: $settings.data.rimFresnelGlow,
                        range: 0.00...1.50,
                        formatted: String(format: "%.2f", settings.data.rimFresnelGlow)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.bottomCausticBounce,
                        value: $settings.data.bottomBounceGlow,
                        range: 0.00...1.50,
                        formatted: String(format: "%.2f", settings.data.bottomBounceGlow)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.coinThickness3D,
                        value: $settings.data.coinThickness,
                        range: 0.05...0.35,
                        formatted: String(format: "%.2f", settings.data.coinThickness)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.backFaceFrostOpacity,
                        value: $settings.data.backFrostOpacity,
                        range: 0.20...0.95,
                        formatted: String(format: "%.2f", settings.data.backFrostOpacity)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.flyOutMotionBlur,
                        value: $settings.data.motionBlurIntensity,
                        range: 0.00...1.80,
                        formatted: String(format: "%.2fx", settings.data.motionBlurIntensity)
                    )
                }
            }

            SettingsSectionBlock(title: t.devSubIcons) {
                SettingsGroupCard {
                    ParamSliderRow(
                        title: t.iconCropZoom,
                        value: $settings.data.iconCropZoom,
                        range: 0.90...1.55,
                        formatted: String(format: "%.2fx", settings.data.iconCropZoom)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.iconVibrancy,
                        value: $settings.data.iconVibrancy,
                        range: 0.70...1.40,
                        formatted: String(format: "%.2fx", settings.data.iconVibrancy)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.labelShadowStrength,
                        value: $settings.data.labelShadowStrength,
                        range: 0.00...1.50,
                        formatted: String(format: "%.2f", settings.data.labelShadowStrength)
                    )
                }
            }

            SettingsSectionBlock(title: t.devSubShadow) {
                SettingsGroupCard {
                    ParamSliderRow(
                        title: t.shadowOpacity,
                        value: $settings.data.shadowOpacity,
                        range: 0.00...0.90,
                        formatted: String(format: "%.2f", settings.data.shadowOpacity)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.shadowSoftness,
                        value: $settings.data.shadowSoftness,
                        range: 0.40...2.00,
                        formatted: String(format: "%.2fx", settings.data.shadowSoftness)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.shadowVerticalOffset,
                        value: $settings.data.shadowOffsetY,
                        range: 0.0...30.0,
                        formatted: String(format: "%.0f pt", settings.data.shadowOffsetY)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.shadowRadiusScale,
                        value: $settings.data.shadowScale,
                        range: 0.85...1.45,
                        formatted: String(format: "%.2fx", settings.data.shadowScale)
                    )
                    CardDivider()
                    ParamSliderRow(
                        title: t.dragLiftShadowBoost,
                        value: $settings.data.dragShadowBoost,
                        range: 1.00...2.40,
                        formatted: String(format: "%.2fx", settings.data.dragShadowBoost)
                    )
                }
            }
        }
    }
}

// MARK: - Refined Reusable Components

private struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

private struct VitaMiniOrbIcon: View {
    var body: some View {
        if let appIcon = Bundle.main.image(forResource: "AppIcon") {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .scaleEffect(1.16)
        } else {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.04, green: 0.25, blue: 0.68),
                                Color(red: 0.14, green: 0.62, blue: 0.96),
                                Color(red: 0.44, green: 0.86, blue: 1.00)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Ellipse()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.68), Color.white.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 16, height: 9)
                    .offset(y: -5)
                Image(systemName: "circle.hexagongrid.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                Circle()
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.75)
            }
            .shadow(color: Color(red: 0.08, green: 0.46, blue: 0.90).opacity(0.35), radius: 4, y: 2)
        }
    }
}

private struct SidebarNavRow: View {
    let title: String
    let symbol: String
    let badgeColors: [Color]
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: badgeColors,
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 22, height: 22)

                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.85))
                    .lineLimit(1)

                Spacer()
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.18)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.28) : Color.clear, lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SettingsSectionBlock<Content: View>: View {
    let title: String
    var trailingBadge: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let badge = trailingBadge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                }
            }
            .padding(.horizontal, 2)

            content
        }
    }
}

private struct SettingsGroupCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }
}

private struct CardDivider: View {
    var body: some View {
        Divider()
            .opacity(0.6)
            .padding(.leading, 14)
    }
}

private struct ToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct ShortcutInfoRow: View {
    let label: String
    let keys: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary.opacity(0.9))
            Spacer()
            Text(keys)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.065))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }
}

private struct ActionLinkRow: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(isHovered ? Color.primary.opacity(0.04) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ParamSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let formatted: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5))
                Spacer()
                Text(formatted)
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            Slider(value: $value, in: range)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct SilkWaveThemeCard: View {
    let theme: WaveTheme
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let p = theme.palette
        let top = Color(red: Double(p.topColor.x), green: Double(p.topColor.y), blue: Double(p.topColor.z))
        let mid = Color(red: Double(p.midColor.x), green: Double(p.midColor.y), blue: Double(p.midColor.z))
        let glow = Color(red: Double(p.glowColor.x), green: Double(p.glowColor.y), blue: Double(p.glowColor.z))
        let bottom = Color(red: Double(p.bottomColor.x), green: Double(p.bottomColor.y), blue: Double(p.bottomColor.z))
        let ribbon = Color(red: Double(p.ribbonTint.x), green: Double(p.ribbonTint.y), blue: Double(p.ribbonTint.z))

        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    LinearGradient(
                        colors: [top, mid, glow, bottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Stylized PS Vita silk wave ribbon preview
                    GeometryReader { geo in
                        let w = geo.size.width
                        let h = geo.size.height
                        Path { path in
                            path.move(to: CGPoint(x: -4, y: h * 0.68))
                            path.addCurve(
                                to: CGPoint(x: w + 4, y: h * 0.44),
                                control1: CGPoint(x: w * 0.34, y: h * 0.34),
                                control2: CGPoint(x: w * 0.68, y: h * 0.84)
                            )
                            path.addLine(to: CGPoint(x: w + 4, y: h + 4))
                            path.addLine(to: CGPoint(x: -4, y: h + 4))
                            path.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [ribbon.opacity(0.42), ribbon.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        Path { path in
                            path.move(to: CGPoint(x: -4, y: h * 0.68))
                            path.addCurve(
                                to: CGPoint(x: w + 4, y: h * 0.44),
                                control1: CGPoint(x: w * 0.34, y: h * 0.34),
                                control2: CGPoint(x: w * 0.68, y: h * 0.84)
                            )
                        }
                        .stroke(ribbon.opacity(0.68), lineWidth: 1.3)
                    }

                    // Mini translucent glass bubble preview dot
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.75), Color.white.opacity(0.16)],
                                center: .topLeading,
                                startRadius: 1,
                                endRadius: 10
                            )
                        )
                        .frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 0.6))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(7)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white, Color.accentColor)
                            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(5)
                    }
                }
                .frame(height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.25 : 0.12),
                            lineWidth: isSelected ? 2.2 : 0.85
                        )
                )
                .shadow(color: isSelected ? mid.opacity(0.35) : .clear, radius: 6, y: 2)

                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct GridDensityCard: View {
    let pattern: GridPattern
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                // Miniature staggered honeycomb preview
                VStack(spacing: pattern == .vitaClassic10 ? 4.5 : 3) {
                    ForEach(Array(pattern.rowCounts.enumerated()), id: \.offset) { _, cols in
                        HStack(spacing: pattern == .vitaClassic10 ? 5.5 : 3.5) {
                            ForEach(0..<cols, id: \.self) { _ in
                                Circle()
                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.38))
                                    .frame(
                                        width: pattern == .vitaClassic10 ? 6.5 : (pattern == .vita22 ? 5.0 : 4.2),
                                        height: pattern == .vitaClassic10 ? 6.5 : (pattern == .vita22 ? 5.0 : 4.2)
                                    )
                            }
                        }
                    }
                }
                .frame(height: 36)

                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.13)
                            : Color.primary.opacity(isHovered ? 0.065 : 0.045)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.6 : 0.75
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct MotionFeelCard: View {
    let preset: MotionFeelPreset
    let title: String
    let description: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    private var iconName: String {
        switch preset {
        case .calm: "leaf.fill"
        case .classic: "circle.hexagongrid.fill"
        case .lively: "sparkles"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Image(systemName: iconName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.13)
                            : Color.primary.opacity(isHovered ? 0.065 : 0.045)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.6 : 0.75
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
