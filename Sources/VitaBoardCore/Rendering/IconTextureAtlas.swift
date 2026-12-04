import AppKit
import CoreGraphics
import CoreText
import Metal

public struct LabelTextureEntry {
    public let texture: MTLTexture
    public let logicalSize: CGSize
}

/// Manages mipmapped GPU textures for macOS app icons (with smart squircle edge fill & pearlescent
/// orb backdrop for non-squircle icons) and Retina SF Pro app labels with crisp drop shadows.
@MainActor
public final class IconTextureCache {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private var iconTextures: [String: MTLTexture] = [:]
    private var labelTextures: [String: LabelTextureEntry] = [:]
    private var cachedAutoBackdrop: Bool = true
    private var cachedFontSize: CGFloat = 0
    private var cachedShadowStrength: CGFloat = 0
    private var cachedBackingScale: CGFloat = 2.0

    public init(device: MTLDevice, commandQueue: MTLCommandQueue) {
        self.device = device
        self.commandQueue = commandQueue
    }

    public func invalidateIconsIfNeeded(autoBackdrop: Bool) {
        if autoBackdrop != cachedAutoBackdrop {
            cachedAutoBackdrop = autoBackdrop
            iconTextures.removeAll()
        }
    }

    public func invalidateLabelsIfNeeded(fontSize: CGFloat, shadowStrength: CGFloat, backingScale: CGFloat) {
        if abs(fontSize - cachedFontSize) > 0.1
            || abs(shadowStrength - cachedShadowStrength) > 0.02
            || abs(backingScale - cachedBackingScale) > 0.05 {
            cachedFontSize = fontSize
            cachedShadowStrength = shadowStrength
            cachedBackingScale = backingScale
            labelTextures.removeAll()
        }
    }

    public func iconTexture(for app: AppEntry, autoBackdrop: Bool) -> MTLTexture? {
        invalidateIconsIfNeeded(autoBackdrop: autoBackdrop)
        if let existing = iconTextures[app.id] {
            return existing
        }
        guard let tex = buildIconTexture(for: app, autoBackdrop: autoBackdrop) else {
            return nil
        }
        iconTextures[app.id] = tex
        return tex
    }

    public func labelTexture(
        for app: AppEntry,
        fontSize: CGFloat,
        shadowStrength: CGFloat,
        backingScale: CGFloat,
        maxWidth: CGFloat
    ) -> LabelTextureEntry? {
        invalidateLabelsIfNeeded(fontSize: fontSize, shadowStrength: shadowStrength, backingScale: backingScale)
        if let existing = labelTextures[app.id] {
            return existing
        }
        guard let entry = buildLabelTexture(
            text: app.name,
            fontSize: fontSize,
            shadowStrength: shadowStrength,
            backingScale: backingScale,
            maxWidth: maxWidth
        ) else {
            return nil
        }
        labelTextures[app.id] = entry
        return entry
    }

    // MARK: - Smart macOS Icon Extraction + Pearlescent Orb Backdrop

    private func buildIconTexture(for app: AppEntry, autoBackdrop: Bool) -> MTLTexture? {
        let size = 256
        let nsImage = NSWorkspace.shared.icon(forFile: app.bundlePath)

        // Render raw icon into an RGBA8 probe buffer so we can inspect its edge coverage
        guard let rawPixels = renderNSImage(nsImage, size: size, drawRect: CGRect(x: 0, y: 0, width: size, height: size)) else {
            return nil
        }

        // Measure opaque alpha coverage along the inscribed circle at r = 0.365 (inside standard macOS squircle)
        let center = Double(size) * 0.5
        let sampleRadius = Double(size) * 0.365
        let probeSamples = 32
        var opaqueHits = 0
        var avgR: Double = 0
        var avgG: Double = 0
        var avgB: Double = 0
        var colorCount: Double = 0

        for i in 0..<probeSamples {
            let angle = (Double(i) / Double(probeSamples)) * Double.pi * 2.0
            let px = Int(center + cos(angle) * sampleRadius)
            let py = Int(center + sin(angle) * sampleRadius)
            if px >= 0 && px < size && py >= 0 && py < size {
                let offset = (py * size + px) * 4
                let a = rawPixels[offset + 3]
                if a > 220 {
                    opaqueHits += 1
                    avgR += Double(rawPixels[offset]) / 255.0
                    avgG += Double(rawPixels[offset + 1]) / 255.0
                    avgB += Double(rawPixels[offset + 2]) / 255.0
                    colorCount += 1.0
                }
            }
        }

        let edgeCoverage = Double(opaqueHits) / Double(probeSamples)
        let isFullSquircle = edgeCoverage >= 0.85

        // Build final composed icon bitmap
        let bytesPerRow = size * 4
        var finalBytes = [UInt8](repeating: 0, count: bytesPerRow * size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: &finalBytes,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.interpolationQuality = .high

        if autoBackdrop {
            // Paint a clean orb backdrop so transparent icon corners or irregular icons
            // (like Android Studio, Godot, System Information, etc.) sit inside a lush Vita glass sphere.
            let topCol: CGColor
            let botCol: CGColor
            if isFullSquircle && colorCount > 0 {
                let r = CGFloat(avgR / colorCount)
                let g = CGFloat(avgG / colorCount)
                let b = CGFloat(avgB / colorCount)
                topCol = CGColor(colorSpace: colorSpace, components: [min(1, r * 1.1), min(1, g * 1.1), min(1, b * 1.1), 1])!
                botCol = CGColor(colorSpace: colorSpace, components: [r * 0.85, g * 0.85, b * 0.85, 1])!
            } else {
                // Classic PS Vita pearlescent white-silver orb backdrop for non-squircle icons
                topCol = CGColor(colorSpace: colorSpace, components: [0.95, 0.96, 0.98, 1])!
                botCol = CGColor(colorSpace: colorSpace, components: [0.80, 0.83, 0.88, 1])!
            }
            if let grad = CGGradient(colorsSpace: colorSpace, colors: [topCol, botCol] as CFArray, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: size / 2, y: size),
                    end: CGPoint(x: size / 2, y: 0),
                    options: []
                )
            }
        }

        // For non-squircle irregular icons, inset slightly so their whole silhouette fits cleanly inside the glass sphere!
        let drawRect: CGRect
        if isFullSquircle {
            drawRect = CGRect(x: 0, y: 0, width: size, height: size)
        } else {
            let inset = CGFloat(size) * 0.145
            drawRect = CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2)
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        nsImage.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()

        // Upload to mipmapped Metal texture
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: size,
            height: size,
            mipmapped: true
        )
        desc.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: desc) else { return nil }

        finalBytes.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                texture.replace(
                    region: MTLRegionMake2D(0, 0, size, size),
                    mipmapLevel: 0,
                    withBytes: base,
                    bytesPerRow: bytesPerRow
                )
            }
        }

        // Generate crisp mipmaps on GPU so icons never shimmer during scale/zoom
        if let cmd = commandQueue.makeCommandBuffer(),
           let blit = cmd.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            cmd.commit()
        }

        return texture
    }

    private func renderNSImage(_ image: NSImage, size: Int, drawRect: CGRect) -> [UInt8]? {
        let bytesPerRow = size * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &bytes,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        return bytes
    }

    // MARK: - Crisp Retina App Label Rasterization

    private func buildLabelTexture(
        text: String,
        fontSize: CGFloat,
        shadowStrength: CGFloat,
        backingScale: CGFloat,
        maxWidth: CGFloat
    ) -> LabelTextureEntry? {
        let scale = max(1.0, backingScale)
        let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(min(1.0, 0.72 * shadowStrength))
        shadow.shadowOffset = NSSize(width: 0, height: -1.0)
        shadow.shadowBlurRadius = 3.2 * max(0.3, shadowStrength)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
            .shadow: shadow
        ]

        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let measured = attrStr.boundingRect(
            with: NSSize(width: maxWidth, height: fontSize * 1.8),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )

        let padX: CGFloat = 10.0
        let padY: CGFloat = 6.0
        let logicalW = ceil(min(maxWidth, measured.width) + padX * 2)
        let logicalH = ceil(measured.height + padY * 2)

        let pixelW = max(4, Int(ceil(logicalW * scale)))
        let pixelH = max(4, Int(ceil(logicalH * scale)))
        let bytesPerRow = pixelW * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * pixelH)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &bytes,
            width: pixelW,
            height: pixelH,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setAllowsFontSmoothing(true)
        ctx.setShouldSmoothFonts(true)

        NSGraphicsContext.saveGraphicsState()
        // Flipped context for crisp NSAttributedString drawing
        let flippedCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.current = flippedCtx
        ctx.translateBy(x: 0, y: logicalH)
        ctx.scaleBy(x: 1, y: -1)

        // Draw subtle secondary crisp dark outline shadow for ultra-high readability over bright silk wave crests
        if shadowStrength > 0.05 {
            let crispShadow = NSShadow()
            crispShadow.shadowColor = NSColor.black.withAlphaComponent(min(0.85, 0.52 * shadowStrength))
            crispShadow.shadowOffset = NSSize(width: 0, height: -0.6)
            crispShadow.shadowBlurRadius = 1.4
            let pass1Attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.white.withAlphaComponent(0.01),
                .paragraphStyle: paragraph,
                .shadow: crispShadow
            ]
            NSAttributedString(string: text, attributes: pass1Attrs).draw(
                in: CGRect(x: padX, y: padY, width: logicalW - padX * 2, height: logicalH - padY * 2)
            )
        }

        attrStr.draw(
            in: CGRect(x: padX, y: padY, width: logicalW - padX * 2, height: logicalH - padY * 2)
        )
        NSGraphicsContext.restoreGraphicsState()

        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: pixelW,
            height: pixelH,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: desc) else { return nil }

        bytes.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                texture.replace(
                    region: MTLRegionMake2D(0, 0, pixelW, pixelH),
                    mipmapLevel: 0,
                    withBytes: base,
                    bytesPerRow: bytesPerRow
                )
            }
        }

        return LabelTextureEntry(
            texture: texture,
            logicalSize: CGSize(width: logicalW, height: logicalH)
        )
    }
}
