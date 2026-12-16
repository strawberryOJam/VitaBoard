import AppKit
import CoreGraphics
import CoreText
import Metal

public struct LabelTextureEntry {
    public let texture: MTLTexture
    public let logicalSize: CGSize
}

private struct RasterizedIconPayload: Sendable {
    let appID: String
    let bytes: [UInt8]
    let size: Int
}

private struct RasterizedLabelPayload: Sendable {
    let appID: String
    let bytes: [UInt8]
    let pixelW: Int
    let pixelH: Int
    let logicalW: CGFloat
    let logicalH: CGFloat
}

/// Manages mipmapped GPU textures for macOS app icons and Retina SF Pro labels with parallel
/// background pre-warming, single-pass icon rasterization, and batched mipmap generation so
/// live 120Hz frames never stall on disk I/O or CoreText rendering.
@MainActor
public final class IconTextureCache {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let placeholderTexture: MTLTexture

    private var iconTextures: [String: MTLTexture] = [:]
    private var labelTextures: [String: LabelTextureEntry] = [:]
    private var inFlightIconIDs: Set<String> = []
    private var inFlightLabelIDs: Set<String> = []
    private var prewarmOwnedIconIDs: Set<String> = []
    private var prewarmOwnedLabelIDs: Set<String> = []
    private var prewarmIconTask: Task<Void, Never>?
    private var prewarmLabelTask: Task<Void, Never>?

    private var cachedAutoBackdrop: Bool = true
    private var cachedFontSize: CGFloat = 0
    private var cachedShadowStrength: CGFloat = 0
    private var cachedBackingScale: CGFloat = 2.0

    public init(device: MTLDevice, commandQueue: MTLCommandQueue) {
        self.device = device
        self.commandQueue = commandQueue
        self.placeholderTexture = Self.makePlaceholderTexture(device: device)
    }

    private static func makePlaceholderTexture(device: MTLDevice) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: 4,
            height: 4,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        let tex = device.makeTexture(descriptor: desc)!
        var pixels = [UInt8](repeating: 0, count: 4 * 4 * 4)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            pixels[i] = 225
            pixels[i + 1] = 234
            pixels[i + 2] = 244
            pixels[i + 3] = 255
        }
        pixels.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                tex.replace(region: MTLRegionMake2D(0, 0, 4, 4), mipmapLevel: 0, withBytes: base, bytesPerRow: 16)
            }
        }
        return tex
    }

    public func invalidateIconsIfNeeded(autoBackdrop: Bool) {
        if autoBackdrop != cachedAutoBackdrop {
            cachedAutoBackdrop = autoBackdrop
            prewarmIconTask?.cancel()
            prewarmOwnedIconIDs.removeAll()
            iconTextures.removeAll()
            inFlightIconIDs.removeAll()
        }
    }

    public func invalidateLabelsIfNeeded(fontSize: CGFloat, shadowStrength: CGFloat, backingScale: CGFloat) {
        if abs(fontSize - cachedFontSize) > 0.1
            || abs(shadowStrength - cachedShadowStrength) > 0.02
            || abs(backingScale - cachedBackingScale) > 0.05 {
            cachedFontSize = fontSize
            cachedShadowStrength = shadowStrength
            cachedBackingScale = backingScale
            prewarmLabelTask?.cancel()
            prewarmOwnedLabelIDs.removeAll()
            labelTextures.removeAll()
            inFlightLabelIDs.removeAll()
        }
    }

    /// Pre-warms icon textures in parallel across CPU cores (Page 0 first, then remaining pages in
    /// small batches) and generates mipmaps in shared GPU command buffers. Zero main-thread hitch!
    public func prewarmIcons(
        apps: [AppEntry],
        priorityCount: Int = 22,
        autoBackdrop: Bool
    ) {
        invalidateIconsIfNeeded(autoBackdrop: autoBackdrop)
        prewarmIconTask?.cancel()
        // Release any IDs owned by the cancelled prewarm task so they can NEVER be orphaned as white placeholders!
        inFlightIconIDs.subtract(prewarmOwnedIconIDs)
        prewarmOwnedIconIDs.removeAll()

        let missing = apps.filter { iconTextures[$0.id] == nil && !inFlightIconIDs.contains($0.id) }
        guard !missing.isEmpty else { return }

        let wave1 = Array(missing.prefix(priorityCount))
        let rest = Array(missing.dropFirst(priorityCount))

        for app in wave1 {
            inFlightIconIDs.insert(app.id)
            prewarmOwnedIconIDs.insert(app.id)
        }

        prewarmIconTask = Task { [weak self] in
            guard let self else { return }

            // Wave 1: decode Page 0 in parallel at userInitiated priority (~2-5ms from LZ4 cache!)
            let wave1Payloads = await Self.rasterizeBatchOffMain(
                apps: wave1,
                autoBackdrop: autoBackdrop,
                priority: .userInitiated,
                maxConcurrency: 8
            )
            // Always release inFlight IDs (even if cancelled or if an app failed to rasterize)
            for app in wave1 {
                self.inFlightIconIDs.remove(app.id)
                self.prewarmOwnedIconIDs.remove(app.id)
            }
            // Still upload any icons that already finished decoding if autoBackdrop hasn't changed!
            if autoBackdrop == self.cachedAutoBackdrop {
                self.uploadBatch(wave1Payloads)
            }
            guard !Task.isCancelled else { return }

            // Wait for the 120Hz entrance zoom-in animation to settle before warming offscreen pages
            // so GPU & CPU stay 100% dedicated to buttery frame pacing during open.
            guard !rest.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(450))

            // Wave 2: lazily warm remaining pages in gentle batches so scrolling is 100% 120fps zero-hitch
            var offset = 0
            while offset < rest.count {
                guard !Task.isCancelled else { return }
                let end = min(rest.count, offset + 10)
                let slice = Array(rest[offset..<end]).filter { self.iconTextures[$0.id] == nil }
                offset = end
                guard !slice.isEmpty else { continue }
                for app in slice {
                    self.inFlightIconIDs.insert(app.id)
                    self.prewarmOwnedIconIDs.insert(app.id)
                }
                let batch = await Self.rasterizeBatchOffMain(
                    apps: slice,
                    autoBackdrop: autoBackdrop,
                    priority: .utility,
                    maxConcurrency: 3
                )
                for app in slice {
                    self.inFlightIconIDs.remove(app.id)
                    self.prewarmOwnedIconIDs.remove(app.id)
                }
                if autoBackdrop == self.cachedAutoBackdrop {
                    self.uploadBatch(batch)
                }
                guard !Task.isCancelled else { return }
            }
        }
    }

    /// Returns cached icon texture immediately. In live mode (`synchronous: false`), never blocks
    /// the main thread on a cache miss — kicks off async decode and returns a smooth orb placeholder.
    public func iconTexture(for app: AppEntry, autoBackdrop: Bool, synchronous: Bool = false) -> MTLTexture? {
        invalidateIconsIfNeeded(autoBackdrop: autoBackdrop)
        if let existing = iconTextures[app.id] {
            return existing
        }

        if synchronous {
            if let payload = Self.rasterizeIconPixels(appID: app.id, bundlePath: app.bundlePath, autoBackdrop: autoBackdrop) {
                uploadBatch([payload])
                return iconTextures[app.id]
            }
            return placeholderTexture
        }

        // Live 120Hz frame: trigger async background decode if not already in flight
        if inFlightIconIDs.insert(app.id).inserted {
            let id = app.id
            let path = app.bundlePath
            Task { [weak self] in
                let payload = await Task.detached(priority: .userInitiated) {
                    Self.rasterizeIconPixels(appID: id, bundlePath: path, autoBackdrop: autoBackdrop)
                }.value
                guard let self else { return }
                self.inFlightIconIDs.remove(id)
                if let payload, autoBackdrop == self.cachedAutoBackdrop {
                    self.uploadBatch([payload])
                }
            }
        }
        return placeholderTexture
    }

    public func labelTexture(
        for app: AppEntry,
        fontSize: CGFloat,
        shadowStrength: CGFloat,
        backingScale: CGFloat,
        maxWidth: CGFloat,
        synchronous: Bool = false
    ) -> LabelTextureEntry? {
        invalidateLabelsIfNeeded(fontSize: fontSize, shadowStrength: shadowStrength, backingScale: backingScale)
        if let existing = labelTextures[app.id] {
            return existing
        }

        if synchronous {
            if let payload = Self.rasterizeLabelPixels(
                appID: app.id,
                text: app.name,
                fontSize: fontSize,
                shadowStrength: shadowStrength,
                backingScale: backingScale,
                maxWidth: maxWidth
            ) {
                uploadLabelBatch([payload])
                return labelTextures[app.id]
            }
            return nil
        }

        // Live 120Hz frame: rasterize CoreText off main thread so draw(in:) never hitches!
        if inFlightLabelIDs.insert(app.id).inserted {
            let id = app.id
            let name = app.name
            Task { [weak self] in
                let payload = await Task.detached(priority: .userInitiated) {
                    Self.rasterizeLabelPixels(
                        appID: id,
                        text: name,
                        fontSize: fontSize,
                        shadowStrength: shadowStrength,
                        backingScale: backingScale,
                        maxWidth: maxWidth
                    )
                }.value
                guard let self else { return }
                self.inFlightLabelIDs.remove(id)
                if let payload,
                   abs(fontSize - self.cachedFontSize) <= 0.1,
                   abs(shadowStrength - self.cachedShadowStrength) <= 0.02,
                   abs(backingScale - self.cachedBackingScale) <= 0.05 {
                    self.uploadLabelBatch([payload])
                }
            }
        }
        return nil
    }

    /// Pre-warms Page 0 (then remaining pages) Retina labels in parallel off the main thread.
    public func prewarmLabels(
        apps: [AppEntry],
        priorityCount: Int = 22,
        fontSize: CGFloat,
        shadowStrength: CGFloat,
        backingScale: CGFloat,
        maxWidth: CGFloat
    ) {
        invalidateLabelsIfNeeded(fontSize: fontSize, shadowStrength: shadowStrength, backingScale: backingScale)
        prewarmLabelTask?.cancel()
        inFlightLabelIDs.subtract(prewarmOwnedLabelIDs)
        prewarmOwnedLabelIDs.removeAll()

        let missing = apps.filter { labelTextures[$0.id] == nil && !inFlightLabelIDs.contains($0.id) }
        guard !missing.isEmpty else { return }

        let wave1 = Array(missing.prefix(priorityCount))
        let rest = Array(missing.dropFirst(priorityCount))
        for app in wave1 {
            inFlightLabelIDs.insert(app.id)
            prewarmOwnedLabelIDs.insert(app.id)
        }

        prewarmLabelTask = Task { [weak self] in
            guard let self else { return }

            let wave1Payloads = await Self.rasterizeLabelBatchOffMain(
                apps: wave1,
                fontSize: fontSize,
                shadowStrength: shadowStrength,
                backingScale: backingScale,
                maxWidth: maxWidth,
                priority: .userInitiated,
                maxConcurrency: 8
            )
            for app in wave1 {
                self.inFlightLabelIDs.remove(app.id)
                self.prewarmOwnedLabelIDs.remove(app.id)
            }
            if abs(fontSize - self.cachedFontSize) <= 0.1,
               abs(shadowStrength - self.cachedShadowStrength) <= 0.02,
               abs(backingScale - self.cachedBackingScale) <= 0.05 {
                self.uploadLabelBatch(wave1Payloads)
            }
            guard !Task.isCancelled else { return }

            guard !rest.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(450))

            var offset = 0
            while offset < rest.count {
                guard !Task.isCancelled else { return }
                let end = min(rest.count, offset + 16)
                let slice = Array(rest[offset..<end]).filter { self.labelTextures[$0.id] == nil }
                offset = end
                guard !slice.isEmpty else { continue }
                for app in slice {
                    self.inFlightLabelIDs.insert(app.id)
                    self.prewarmOwnedLabelIDs.insert(app.id)
                }
                let batch = await Self.rasterizeLabelBatchOffMain(
                    apps: slice,
                    fontSize: fontSize,
                    shadowStrength: shadowStrength,
                    backingScale: backingScale,
                    maxWidth: maxWidth,
                    priority: .utility,
                    maxConcurrency: 3
                )
                for app in slice {
                    self.inFlightLabelIDs.remove(app.id)
                    self.prewarmOwnedLabelIDs.remove(app.id)
                }
                if abs(fontSize - self.cachedFontSize) <= 0.1,
                   abs(shadowStrength - self.cachedShadowStrength) <= 0.02,
                   abs(backingScale - self.cachedBackingScale) <= 0.05 {
                    self.uploadLabelBatch(batch)
                }
                guard !Task.isCancelled else { return }
            }
        }
    }

    // MARK: - Parallel Batch Rasterization & Single-CommandBuffer GPU Upload

    private nonisolated static func rasterizeBatchOffMain(
        apps: [AppEntry],
        autoBackdrop: Bool,
        priority: TaskPriority,
        maxConcurrency: Int
    ) async -> [RasterizedIconPayload] {
        await Task.detached(priority: priority) {
            await withTaskGroup(of: RasterizedIconPayload?.self) { group in
                let concurrency = min(maxConcurrency, max(2, ProcessInfo.processInfo.activeProcessorCount))
                var index = 0
                var results: [RasterizedIconPayload] = []
                results.reserveCapacity(apps.count)

                while index < min(concurrency, apps.count) {
                    let app = apps[index]
                    index += 1
                    group.addTask {
                        Self.rasterizeIconPixels(appID: app.id, bundlePath: app.bundlePath, autoBackdrop: autoBackdrop)
                    }
                }

                for await item in group {
                    if let item {
                        results.append(item)
                    }
                    if index < apps.count {
                        let nextApp = apps[index]
                        index += 1
                        group.addTask {
                            Self.rasterizeIconPixels(appID: nextApp.id, bundlePath: nextApp.bundlePath, autoBackdrop: autoBackdrop)
                        }
                    }
                }
                return results
            }
        }.value
    }

    private func uploadBatch(_ payloads: [RasterizedIconPayload]) {
        guard !payloads.isEmpty else { return }

        var texturesToMipmap: [MTLTexture] = []
        texturesToMipmap.reserveCapacity(payloads.count)

        for payload in payloads {
            inFlightIconIDs.remove(payload.appID)
            let size = payload.size
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: size,
                height: size,
                mipmapped: true
            )
            desc.usage = [.shaderRead]
            guard let texture = device.makeTexture(descriptor: desc) else { continue }

            payload.bytes.withUnsafeBytes { raw in
                if let base = raw.baseAddress {
                    texture.replace(
                        region: MTLRegionMake2D(0, 0, size, size),
                        mipmapLevel: 0,
                        withBytes: base,
                        bytesPerRow: size * 4
                    )
                }
            }
            iconTextures[payload.appID] = texture
            texturesToMipmap.append(texture)
        }

        // Batch ALL mipmap generation into ONE single GPU command buffer!
        if !texturesToMipmap.isEmpty,
           let cmd = commandQueue.makeCommandBuffer(),
           let blit = cmd.makeBlitCommandEncoder() {
            for tex in texturesToMipmap {
                blit.generateMipmaps(for: tex)
            }
            blit.endEncoding()
            cmd.commit()
        }
    }

    // MARK: - LZ4 Disk Icon Cache + Fast Single-Pass macOS Icon Extraction

    private nonisolated static let diskCacheMagic: [UInt8] = [0x56, 0x49, 0x54, 0x41, 0x49, 0x43, 0x4F, 0x31] // "VITAICO1"

    private nonisolated static func iconDiskCacheDirectory() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("VitaBoard/icons_v1", isDirectory: true)
    }

    private nonisolated static func fnv1a64Hex(_ string: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for b in string.utf8 {
            hash ^= UInt64(b)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }

    private nonisolated static func bundleModTimestamp(at path: String) -> Int64 {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let date = attrs[.modificationDate] as? Date else {
            return 0
        }
        return Int64(date.timeIntervalSince1970)
    }

    private nonisolated static func cacheFileURL(appID: String, bundlePath: String, autoBackdrop: Bool) -> URL? {
        guard let dir = iconDiskCacheDirectory() else { return nil }
        let key = fnv1a64Hex("\(appID)|\(bundlePath)|\(autoBackdrop ? 1 : 0)")
        return dir.appendingPathComponent("\(key).vicon")
    }

    private nonisolated static func loadCachedIconPixels(
        appID: String,
        bundlePath: String,
        autoBackdrop: Bool,
        expectedMTime: Int64
    ) -> RasterizedIconPayload? {
        guard let url = cacheFileURL(appID: appID, bundlePath: bundlePath, autoBackdrop: autoBackdrop),
              let rawData = try? Data(contentsOf: url),
              rawData.count > 20 else {
            return nil
        }

        // Validate 8-byte magic header
        for i in 0..<8 {
            if rawData[i] != diskCacheMagic[i] { return nil }
        }

        // Read little-endian Int64 mtime & UInt32 size safely byte-by-byte
        var storedMTime: UInt64 = 0
        for i in 0..<8 {
            storedMTime |= UInt64(rawData[8 + i]) << (UInt64(i) * 8)
        }
        if Int64(bitPattern: storedMTime) != expectedMTime {
            return nil
        }

        var storedSize: UInt32 = 0
        for i in 0..<4 {
            storedSize |= UInt32(rawData[16 + i]) << (UInt32(i) * 8)
        }
        let size = Int(storedSize)
        guard size == 256 else { return nil }

        let compressed = rawData.subdata(in: 20..<rawData.count)
        guard let decompressed = try? (compressed as NSData).decompressed(using: .lz4) as Data,
              decompressed.count == size * size * 4 else {
            return nil
        }
        return RasterizedIconPayload(appID: appID, bytes: [UInt8](decompressed), size: size)
    }

    private nonisolated static func saveCachedIconPixels(
        payload: RasterizedIconPayload,
        bundlePath: String,
        autoBackdrop: Bool,
        mtime: Int64
    ) {
        guard let url = cacheFileURL(appID: payload.appID, bundlePath: bundlePath, autoBackdrop: autoBackdrop) else {
            return
        }
        let rawNS = NSData(bytes: payload.bytes, length: payload.bytes.count)
        guard let compressed = try? rawNS.compressed(using: .lz4) as Data else { return }

        var out = Data(capacity: 20 + compressed.count)
        out.append(contentsOf: diskCacheMagic)
        var leMTime = UInt64(bitPattern: mtime).littleEndian
        withUnsafeBytes(of: &leMTime) { out.append(contentsOf: $0) }
        var leSize = UInt32(payload.size).littleEndian
        withUnsafeBytes(of: &leSize) { out.append(contentsOf: $0) }
        out.append(compressed)

        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? out.write(to: url, options: .atomic)
    }

    private nonisolated static func rasterizeIconPixels(
        appID: String,
        bundlePath: String,
        autoBackdrop: Bool
    ) -> RasterizedIconPayload? {
        let mtime = bundleModTimestamp(at: bundlePath)
        if let cached = loadCachedIconPixels(
            appID: appID,
            bundlePath: bundlePath,
            autoBackdrop: autoBackdrop,
            expectedMTime: mtime
        ) {
            return cached
        }

        let size = 256
        let bytesPerRow = size * 4
        let nsImage = NSWorkspace.shared.icon(forFile: bundlePath)

        var pixels = [UInt8](repeating: 0, count: bytesPerRow * size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: &pixels,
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
        var proposedRect = CGRect(x: 0, y: 0, width: size, height: size)
        let cgIcon = nsImage.cgImage(
            forProposedRect: &proposedRect,
            context: nil,
            hints: [.interpolation: NSImageInterpolation.high]
        )
        if let cgIcon {
            ctx.draw(cgIcon, in: CGRect(x: 0, y: 0, width: size, height: size))
        } else {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            nsImage.draw(in: CGRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .sourceOver, fraction: 1.0)
            NSGraphicsContext.restoreGraphicsState()
        }

        // Measure opaque alpha coverage along inscribed circle at r = 0.365
        let center = Double(size) * 0.5
        let sampleRadius = Double(size) * 0.365
        let probeSamples = 24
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
                let a = pixels[offset + 3]
                if a > 220 {
                    opaqueHits += 1
                    avgR += Double(pixels[offset]) / 255.0
                    avgG += Double(pixels[offset + 1]) / 255.0
                    avgB += Double(pixels[offset + 2]) / 255.0
                    colorCount += 1.0
                }
            }
        }

        let isFullSquircle = Double(opaqueHits) / Double(probeSamples) >= 0.85

        if !autoBackdrop {
            let payload = RasterizedIconPayload(appID: appID, bytes: pixels, size: size)
            saveCachedIconPixels(payload: payload, bundlePath: bundlePath, autoBackdrop: autoBackdrop, mtime: mtime)
            return payload
        }

        if isFullSquircle {
            // Fast single-pass in-place background fill behind any corner alpha pixels (avoids second NSImage draw!)
            let bgR = UInt8(min(255, max(0, Int((colorCount > 0 ? avgR / colorCount : 0.88) * 255.0))))
            let bgG = UInt8(min(255, max(0, Int((colorCount > 0 ? avgG / colorCount : 0.90) * 255.0))))
            let bgB = UInt8(min(255, max(0, Int((colorCount > 0 ? avgB / colorCount : 0.93) * 255.0))))
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let a = pixels[i + 3]
                if a < 255 {
                    let invA = 255 - Int(a)
                    pixels[i] = UInt8(min(255, Int(pixels[i]) + (Int(bgR) * invA) / 255))
                    pixels[i + 1] = UInt8(min(255, Int(pixels[i + 1]) + (Int(bgG) * invA) / 255))
                    pixels[i + 2] = UInt8(min(255, Int(pixels[i + 2]) + (Int(bgB) * invA) / 255))
                    pixels[i + 3] = 255
                }
            }
            let payload = RasterizedIconPayload(appID: appID, bytes: pixels, size: size)
            saveCachedIconPixels(payload: payload, bundlePath: bundlePath, autoBackdrop: autoBackdrop, mtime: mtime)
            return payload
        }

        // Irregular/non-squircle icon: composite cleanly inset over a classic pearlescent Vita orb backdrop
        var finalBytes = [UInt8](repeating: 0, count: bytesPerRow * size)
        guard let ctx2 = CGContext(
            data: &finalBytes,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return RasterizedIconPayload(appID: appID, bytes: pixels, size: size)
        }

        ctx2.interpolationQuality = .high
        let topCol = CGColor(colorSpace: colorSpace, components: [0.95, 0.96, 0.98, 1])!
        let botCol = CGColor(colorSpace: colorSpace, components: [0.80, 0.83, 0.88, 1])!
        if let grad = CGGradient(colorsSpace: colorSpace, colors: [topCol, botCol] as CFArray, locations: [0.0, 1.0]) {
            ctx2.drawLinearGradient(grad, start: CGPoint(x: size / 2, y: size), end: CGPoint(x: size / 2, y: 0), options: [])
        }
        let inset = CGFloat(size) * 0.145
        let drawRect = CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2)
        if let cgIcon {
            ctx2.draw(cgIcon, in: drawRect)
        } else {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx2, flipped: false)
            nsImage.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            NSGraphicsContext.restoreGraphicsState()
        }

        let payload = RasterizedIconPayload(appID: appID, bytes: finalBytes, size: size)
        saveCachedIconPixels(payload: payload, bundlePath: bundlePath, autoBackdrop: autoBackdrop, mtime: mtime)
        return payload
    }

    // MARK: - Parallel Off-Main CoreText Retina App Label Rasterization

    private nonisolated static func rasterizeLabelBatchOffMain(
        apps: [AppEntry],
        fontSize: CGFloat,
        shadowStrength: CGFloat,
        backingScale: CGFloat,
        maxWidth: CGFloat,
        priority: TaskPriority,
        maxConcurrency: Int
    ) async -> [RasterizedLabelPayload] {
        await Task.detached(priority: priority) {
            await withTaskGroup(of: RasterizedLabelPayload?.self) { group in
                let concurrency = min(maxConcurrency, max(2, ProcessInfo.processInfo.activeProcessorCount))
                var index = 0
                var results: [RasterizedLabelPayload] = []
                results.reserveCapacity(apps.count)

                while index < min(concurrency, apps.count) {
                    let app = apps[index]
                    index += 1
                    group.addTask {
                        Self.rasterizeLabelPixels(
                            appID: app.id,
                            text: app.name,
                            fontSize: fontSize,
                            shadowStrength: shadowStrength,
                            backingScale: backingScale,
                            maxWidth: maxWidth
                        )
                    }
                }

                for await item in group {
                    if let item { results.append(item) }
                    if index < apps.count {
                        let nextApp = apps[index]
                        index += 1
                        group.addTask {
                            Self.rasterizeLabelPixels(
                                appID: nextApp.id,
                                text: nextApp.name,
                                fontSize: fontSize,
                                shadowStrength: shadowStrength,
                                backingScale: backingScale,
                                maxWidth: maxWidth
                            )
                        }
                    }
                }
                return results
            }
        }.value
    }

    private func uploadLabelBatch(_ payloads: [RasterizedLabelPayload]) {
        for payload in payloads {
            inFlightLabelIDs.remove(payload.appID)
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: payload.pixelW,
                height: payload.pixelH,
                mipmapped: false
            )
            desc.usage = [.shaderRead]
            guard let texture = device.makeTexture(descriptor: desc) else { continue }
            payload.bytes.withUnsafeBytes { raw in
                if let base = raw.baseAddress {
                    texture.replace(
                        region: MTLRegionMake2D(0, 0, payload.pixelW, payload.pixelH),
                        mipmapLevel: 0,
                        withBytes: base,
                        bytesPerRow: payload.pixelW * 4
                    )
                }
            }
            labelTextures[payload.appID] = LabelTextureEntry(
                texture: texture,
                logicalSize: CGSize(width: payload.logicalW, height: payload.logicalH)
            )
        }
    }

    private nonisolated static func rasterizeLabelPixels(
        appID: String,
        text: String,
        fontSize: CGFloat,
        shadowStrength: CGFloat,
        backingScale: CGFloat,
        maxWidth: CGFloat
    ) -> RasterizedLabelPayload? {
        let scale = max(1.0, backingScale)

        let baseFont = CTFontCreateUIFontForLanguage(.system, fontSize, nil)
            ?? CTFontCreateWithName("HelveticaNeue" as CFString, fontSize, nil)
        let weightTraits = [kCTFontWeightTrait: NSFont.Weight.medium.rawValue] as CFDictionary
        let mediumDesc = CTFontDescriptorCreateWithAttributes([kCTFontTraitsAttribute: weightTraits] as CFDictionary)
        let font = CTFontCreateCopyWithAttributes(baseFont, fontSize, nil, mediumDesc)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let whiteCG = CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: whiteCG
        ]

        guard let cfStr = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary) else {
            return nil
        }
        let rawLine = CTLineCreateWithAttributedString(cfStr)
        let rawWidth = CGFloat(CTLineGetTypographicBounds(rawLine, nil, nil, nil))

        let finalLine: CTLine
        if rawWidth > maxWidth,
           let ellStr = CFAttributedStringCreate(nil, "…" as CFString, attrs as CFDictionary) {
            let truncToken = CTLineCreateWithAttributedString(ellStr)
            finalLine = CTLineCreateTruncatedLine(rawLine, Double(maxWidth), .end, truncToken) ?? rawLine
        } else {
            finalLine = rawLine
        }

        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let textW = CGFloat(CTLineGetTypographicBounds(finalLine, &ascent, &descent, &leading))
        let textH = max(fontSize, ascent + descent)

        let padX: CGFloat = 10.0
        let padY: CGFloat = 6.0
        let logicalW = ceil(min(maxWidth, textW) + padX * 2)
        let logicalH = ceil(textH + padY * 2)

        let pixelW = max(4, Int(ceil(logicalW * scale)))
        let pixelH = max(4, Int(ceil(logicalH * scale)))
        let bytesPerRow = pixelW * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * pixelH)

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
        ctx.textMatrix = .identity

        let drawX = (logicalW - textW) * 0.5
        let baselineY = padY + descent

        // Pass 1: crisp tight dark halo behind glyphs for bright Vita wave legibility
        if shadowStrength > 0.05 {
            ctx.saveGState()
            let tightShadow = CGColor(
                colorSpace: colorSpace,
                components: [0, 0, 0, min(0.85, 0.52 * shadowStrength)]
            )!
            ctx.setShadow(offset: CGSize(width: 0, height: -0.6), blur: 1.6, color: tightShadow)
            ctx.textPosition = CGPoint(x: drawX, y: baselineY)
            CTLineDraw(finalLine, ctx)
            ctx.restoreGState()
        }

        // Pass 2: primary crisp white text with soft drop shadow
        ctx.saveGState()
        let mainShadow = CGColor(
            colorSpace: colorSpace,
            components: [0, 0, 0, min(1.0, 0.72 * shadowStrength)]
        )!
        ctx.setShadow(offset: CGSize(width: 0, height: -1.0), blur: 3.2 * max(0.3, shadowStrength), color: mainShadow)
        ctx.textPosition = CGPoint(x: drawX, y: baselineY)
        CTLineDraw(finalLine, ctx)
        ctx.restoreGState()

        return RasterizedLabelPayload(
            appID: appID,
            bytes: bytes,
            pixelW: pixelW,
            pixelH: pixelH,
            logicalW: logicalW,
            logicalH: logicalH
        )
    }
}
