import AppKit
import CoreGraphics
import ImageIO
import Metal
import MetalKit
import UniformTypeIdentifiers
import simd

// MARK: - Swift-side Uniform Mirrors (matching Shaders.metal memory layout 1:1)

private struct WaveUniformsGPU {
    var viewportSize: SIMD2<Float>
    var time: Float
    var scrollOffset: Float
    var bgAlpha: Float
    var hueShiftRad: Float
    var saturation: Float
    var brightness: Float
    var waveSpeed: Float
    var waveAmplitude: Float
    var waveGlow: Float
    var scrollParallax: Float
    var gyroOffset: SIMD2<Float>
    var motesIntensity: Float
    var gyroStrength: Float
    var topColor: SIMD4<Float>
    var midColor: SIMD4<Float>
    var glowColor: SIMD4<Float>
    var bottomColor: SIMD4<Float>
    var ribbonTint: SIMD4<Float>
}

private struct ShadowUniformsGPU {
    var viewportSize: SIMD2<Float>
    var centerPx: SIMD2<Float>
    var radiusPx: Float
    var opacity: Float
    var softness: Float
    var _pad0: Float = 0
}

private struct BubbleUniformsGPU {
    var viewportSize: SIMD2<Float>
    var centerPx: SIMD2<Float>
    var squashXY: SIMD2<Float>
    var gyroOffset: SIMD2<Float>
    var radiusPx: Float
    var scale: Float
    var alpha: Float
    var hoverGlow: Float
    var rotX: Float
    var rotY: Float
    var rotZ: Float
    var gyroStrength: Float
    var coinThickness: Float
    var lensRefraction: Float
    var specularIntensity: Float
    var specularSize: Float
    var rimFresnelGlow: Float
    var bottomBounceGlow: Float
    var backFrostOpacity: Float
    var iconCropZoom: Float
    var iconVibrancy: Float
    var zSliceBase: Float
    var zSliceWidth: Float
    var isEchoShell: Float
}

private struct QuadUniformsGPU {
    var viewportSize: SIMD2<Float>
    var rectPx: SIMD4<Float>
    var alpha: Float
    var param0: Float
    var param1: Float = 0
    var param2: Float = 0
}

@MainActor
public final class VitaMetalRenderer: NSObject, MTKViewDelegate {
    public let device: MTLDevice
    public let commandQueue: MTLCommandQueue
    public let physics: VitaPhysicsEngine
    public let settings: VitaSettings
    public let textureCache: IconTextureCache

    private let bubbleMesh: BubbleMesh
    private let wavePipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let bubblePipeline: MTLRenderPipelineState
    private let labelPipeline: MTLRenderPipelineState
    private let dotPipeline: MTLRenderPipelineState
    private let ripplePipeline: MTLRenderPipelineState
    private let depthStateBubble: MTLDepthStencilState
    private let depthStateDisabled: MTLDepthStencilState
    private let iconSampler: MTLSamplerState
    private let linearSampler: MTLSamplerState

    private let sampleCount = 4
    private var lastFrameTimestamp: CFTimeInterval = 0
    public var currentViewportPoints: CGSize = CGSize(width: 1440, height: 900)
    public var currentBackingScale: CGFloat = 2.0

    public init?(physics: VitaPhysicsEngine, settings: VitaSettings) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let mesh = BubbleMesh(device: device) else {
            return nil
        }

        self.device = device
        self.commandQueue = queue
        self.physics = physics
        self.settings = settings
        self.bubbleMesh = mesh
        self.textureCache = IconTextureCache(device: device, commandQueue: queue)

        guard let library = Self.loadShaderLibrary(device: device) else {
            return nil
        }

        let colorFormat: MTLPixelFormat = .bgra8Unorm
        let depthFormat: MTLPixelFormat = .depth32Float

        do {
            self.wavePipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "waveVertex",
                fragment: "waveFragment",
                colorFormat: colorFormat,
                depthFormat: depthFormat,
                sampleCount: 4,
                vertexDescriptor: nil,
                premultipliedAlpha: true
            )
            self.shadowPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "shadowVertex",
                fragment: "shadowFragment",
                colorFormat: colorFormat,
                depthFormat: depthFormat,
                sampleCount: 4,
                vertexDescriptor: nil,
                premultipliedAlpha: true
            )
            self.bubblePipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "bubbleVertex",
                fragment: "bubbleFragment",
                colorFormat: colorFormat,
                depthFormat: depthFormat,
                sampleCount: 4,
                vertexDescriptor: BubbleMesh.vertexDescriptor(),
                premultipliedAlpha: true
            )
            self.labelPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "quadVertex",
                fragment: "labelFragment",
                colorFormat: colorFormat,
                depthFormat: depthFormat,
                sampleCount: 4,
                vertexDescriptor: nil,
                premultipliedAlpha: true
            )
            self.dotPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "quadVertex",
                fragment: "pageDotFragment",
                colorFormat: colorFormat,
                depthFormat: depthFormat,
                sampleCount: 4,
                vertexDescriptor: nil,
                premultipliedAlpha: true
            )
            self.ripplePipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "quadVertex",
                fragment: "rippleFragment",
                colorFormat: colorFormat,
                depthFormat: depthFormat,
                sampleCount: 4,
                vertexDescriptor: nil,
                premultipliedAlpha: true
            )
        } catch {
            NSLog("VitaBoard Metal pipeline creation failed: %@", String(describing: error))
            return nil
        }

        let dsBubble = MTLDepthStencilDescriptor()
        dsBubble.depthCompareFunction = .lessEqual
        dsBubble.isDepthWriteEnabled = true
        guard let d1 = device.makeDepthStencilState(descriptor: dsBubble) else { return nil }
        self.depthStateBubble = d1

        let dsOff = MTLDepthStencilDescriptor()
        dsOff.depthCompareFunction = .always
        dsOff.isDepthWriteEnabled = false
        guard let d2 = device.makeDepthStencilState(descriptor: dsOff) else { return nil }
        self.depthStateDisabled = d2

        let iconSampDesc = MTLSamplerDescriptor()
        iconSampDesc.minFilter = .linear
        iconSampDesc.magFilter = .linear
        iconSampDesc.mipFilter = .linear
        iconSampDesc.sAddressMode = .clampToEdge
        iconSampDesc.tAddressMode = .clampToEdge
        iconSampDesc.maxAnisotropy = 8
        guard let s1 = device.makeSamplerState(descriptor: iconSampDesc) else { return nil }
        self.iconSampler = s1

        let linSampDesc = MTLSamplerDescriptor()
        linSampDesc.minFilter = .linear
        linSampDesc.magFilter = .linear
        linSampDesc.mipFilter = .notMipmapped
        linSampDesc.sAddressMode = .clampToEdge
        linSampDesc.tAddressMode = .clampToEdge
        guard let s2 = device.makeSamplerState(descriptor: linSampDesc) else { return nil }
        self.linearSampler = s2

        super.init()
    }

    private static func loadShaderLibrary(device: MTLDevice) -> MTLLibrary? {
        if let url = Bundle.main.url(forResource: "default", withExtension: "metallib"),
           let lib = try? device.makeLibrary(URL: url) {
            return lib
        }
        // Check Bundle.main FIRST so standalone .app bundles never trigger SwiftPM's Bundle.module fatalError.
        if let mainURL = Bundle.main.url(forResource: "Shaders", withExtension: "metal"),
           let lib = compileShaderLibrary(from: mainURL, device: device) {
            return lib
        }
        if let modURL = Bundle.module.url(forResource: "Shaders", withExtension: "metal"),
           let lib = compileShaderLibrary(from: modURL, device: device) {
            return lib
        }
        return nil
    }

    private static func compileShaderLibrary(from url: URL, device: MTLDevice) -> MTLLibrary? {
        guard let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let opts = MTLCompileOptions()
        if #available(macOS 15.0, *) {
            opts.mathMode = .fast
        }
        return try? device.makeLibrary(source: source, options: opts)
    }

    private static func makePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        vertex: String,
        fragment: String,
        colorFormat: MTLPixelFormat,
        depthFormat: MTLPixelFormat,
        sampleCount: Int,
        vertexDescriptor: MTLVertexDescriptor?,
        premultipliedAlpha: Bool
    ) throws -> MTLRenderPipelineState {
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: vertex)
        desc.fragmentFunction = library.makeFunction(name: fragment)
        desc.rasterSampleCount = sampleCount
        desc.vertexDescriptor = vertexDescriptor
        desc.depthAttachmentPixelFormat = depthFormat

        let att = desc.colorAttachments[0]!
        att.pixelFormat = colorFormat
        att.isBlendingEnabled = true
        att.rgbBlendOperation = .add
        att.alphaBlendOperation = .add
        if premultipliedAlpha {
            att.sourceRGBBlendFactor = .one
            att.destinationRGBBlendFactor = .oneMinusSourceAlpha
            att.sourceAlphaBlendFactor = .one
            att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        } else {
            att.sourceRGBBlendFactor = .sourceAlpha
            att.destinationRGBBlendFactor = .oneMinusSourceAlpha
            att.sourceAlphaBlendFactor = .one
            att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        return try device.makeRenderPipelineState(descriptor: desc)
    }

    public func configure(view: MTKView) {
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.sampleCount = sampleCount
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.clearDepth = 1.0
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = 120
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.delegate = self
    }

    public func prewarmVisiblePage(apps: [AppEntry], viewportPoints: CGSize, backingScale: CGFloat) {
        let snap = settings.data
        let metrics = VitaGridMetrics(viewportSize: viewportPoints, settings: snap)
        let pageCount = metrics.pattern.itemsPerPage
        textureCache.prewarmIcons(
            apps: apps,
            priorityCount: pageCount,
            autoBackdrop: snap.autoBackdropFill
        )
        if snap.showLabels {
            let maxLabelW = max(120, metrics.colPitch * 0.92)
            textureCache.prewarmLabels(
                apps: apps,
                priorityCount: pageCount,
                fontSize: metrics.labelFontSize,
                shadowStrength: CGFloat(snap.labelShadowStrength),
                backingScale: backingScale,
                maxWidth: maxLabelW
            )
        }
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        currentBackingScale = scale
        currentViewportPoints = CGSize(width: max(1, size.width / scale), height: max(1, size.height / scale))
    }

    public func resetClock() {
        lastFrameTimestamp = 0
    }

    public func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = lastFrameTimestamp == 0 ? (1.0 / 120.0) : (now - lastFrameTimestamp)
        lastFrameTimestamp = now

        let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        currentBackingScale = scale
        let drawableSize = view.drawableSize
        guard drawableSize.width >= 2, drawableSize.height >= 2 else { return }

        let viewportPts = CGSize(width: drawableSize.width / scale, height: drawableSize.height / scale)
        currentViewportPoints = viewportPts

        let snap = settings.data
        physics.step(dt: dt, viewportSize: viewportPts, settings: snap)

        // If this step just completed hiding the board, skip presenting a post-dismiss drawable.
        if physics.isHidden {
            return
        }

        guard let passDesc = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let cmd = commandQueue.makeCommandBuffer() else {
            return
        }

        renderScene(
            commandBuffer: cmd,
            renderPassDescriptor: passDesc,
            viewportPoints: viewportPts,
            backingScale: scale,
            settings: snap,
            synchronousTextures: false
        )

        cmd.present(drawable)
        cmd.commit()
    }

    public func renderOffscreenSnapshot(
        to outputURL: URL,
        viewportPoints: CGSize,
        backingScale: CGFloat = 1.0,
        settings snap: VitaSettingsSnapshot
    ) -> Bool {
        let pixelW = Int(round(viewportPoints.width * backingScale))
        let pixelH = Int(round(viewportPoints.height * backingScale))

        let msaaDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: pixelW,
            height: pixelH,
            mipmapped: false
        )
        msaaDesc.textureType = .type2DMultisample
        msaaDesc.sampleCount = sampleCount
        msaaDesc.storageMode = .private
        msaaDesc.usage = [.renderTarget]

        let resolveDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: pixelW,
            height: pixelH,
            mipmapped: false
        )
        resolveDesc.storageMode = .shared
        resolveDesc.usage = [.renderTarget, .shaderRead]

        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float,
            width: pixelW,
            height: pixelH,
            mipmapped: false
        )
        depthDesc.textureType = .type2DMultisample
        depthDesc.sampleCount = sampleCount
        depthDesc.storageMode = .private
        depthDesc.usage = [.renderTarget]

        guard let msaaTex = device.makeTexture(descriptor: msaaDesc),
              let resolveTex = device.makeTexture(descriptor: resolveDesc),
              let depthTex = device.makeTexture(descriptor: depthDesc),
              let cmd = commandQueue.makeCommandBuffer() else {
            return false
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = msaaTex
        pass.colorAttachments[0].resolveTexture = resolveTex
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = depthTex
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1.0

        renderScene(
            commandBuffer: cmd,
            renderPassDescriptor: pass,
            viewportPoints: viewportPoints,
            backingScale: backingScale,
            settings: snap,
            synchronousTextures: true
        )

        cmd.commit()
        cmd.waitUntilCompleted()

        let bytesPerRow = pixelW * 4
        var bgra = [UInt8](repeating: 0, count: bytesPerRow * pixelH)
        resolveTex.getBytes(&bgra, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, pixelW, pixelH), mipmapLevel: 0)

        var rgba = [UInt8](repeating: 0, count: bytesPerRow * pixelH)
        for i in stride(from: 0, to: bgra.count, by: 4) {
            rgba[i] = bgra[i + 2]
            rgba[i + 1] = bgra[i + 1]
            rgba[i + 2] = bgra[i]
            rgba[i + 3] = bgra[i + 3]
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cgImage = CGImage(
                width: pixelW,
                height: pixelH,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ),
              let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }

        CGImageDestinationAddImage(dest, cgImage, nil)
        return CGImageDestinationFinalize(dest)
    }

    // MARK: - Core Multi-Pass GPU Render Pipeline

    private func renderScene(
        commandBuffer: MTLCommandBuffer,
        renderPassDescriptor: MTLRenderPassDescriptor,
        viewportPoints: CGSize,
        backingScale: CGFloat,
        settings snap: VitaSettingsSnapshot,
        synchronousTextures: Bool
    ) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }

        let vpFloat = SIMD2<Float>(Float(viewportPoints.width), Float(viewportPoints.height))
        let metrics = VitaGridMetrics(viewportSize: viewportPoints, settings: snap)
        let palette = snap.waveTheme.palette
        let gyro = physics.gyroOffset

        let extraPageHue = snap.perPageHueShift ? (physics.scrollOffset * 28.0) : 0.0
        let totalHueRad = Float((snap.hueShift + extraPageHue) * Double.pi / 180.0)

        // PASS 1: Sony PS Vita LiveArea Silk Wave Background + Floating Bokeh Motes
        var waveU = WaveUniformsGPU(
            viewportSize: vpFloat,
            time: Float(physics.elapsedTime),
            scrollOffset: Float(physics.scrollOffset),
            bgAlpha: physics.backgroundAlpha,
            hueShiftRad: totalHueRad,
            saturation: Float(snap.waveSaturation),
            brightness: Float(snap.waveBrightness),
            waveSpeed: Float(snap.waveSpeed),
            waveAmplitude: Float(snap.waveAmplitude),
            waveGlow: Float(snap.waveGlowIntensity),
            scrollParallax: Float(snap.waveScrollParallax),
            gyroOffset: gyro,
            motesIntensity: Float(snap.floatingMotesIntensity),
            gyroStrength: Float(snap.gyroParallaxStrength),
            topColor: SIMD4<Float>(palette.topColor, 1),
            midColor: SIMD4<Float>(palette.midColor, 1),
            glowColor: SIMD4<Float>(palette.glowColor, 1),
            bottomColor: SIMD4<Float>(palette.bottomColor, 1),
            ribbonTint: SIMD4<Float>(palette.ribbonTint, 1)
        )

        encoder.setRenderPipelineState(wavePipeline)
        encoder.setDepthStencilState(depthStateDisabled)
        encoder.setFragmentBytes(&waveU, length: MemoryLayout<WaveUniformsGPU>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // PASS 1.5: Expanding Water-Drop Tap / Launch / Drop Ripple Rings
        let activeRipples = physics.activeRipples()
        if !activeRipples.isEmpty && physics.backgroundAlpha > 0.01 {
            encoder.setRenderPipelineState(ripplePipeline)
            encoder.setDepthStencilState(depthStateDisabled)

            for ripple in activeRipples {
                let easedP = 1.0 - pow(1.0 - ripple.progress, 2.4)
                let radius = ripple.startRadius + (ripple.endRadius - ripple.startRadius) * CGFloat(easedP)
                let diam = radius * 2.0
                var rU = QuadUniformsGPU(
                    viewportSize: vpFloat,
                    rectPx: SIMD4<Float>(
                        Float(ripple.center.x - radius),
                        Float(ripple.center.y - radius),
                        Float(diam),
                        Float(diam)
                    ),
                    alpha: physics.backgroundAlpha,
                    param0: ripple.progress,
                    param1: ripple.intensity
                )
                encoder.setVertexBytes(&rU, length: MemoryLayout<QuadUniformsGPU>.stride, index: 0)
                encoder.setFragmentBytes(&rU, length: MemoryLayout<QuadUniformsGPU>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }

        let renderStates = physics.buildRenderStates(viewportSize: viewportPoints, settings: snap)
        let appsByID = Dictionary(uniqueKeysWithValues: physics.apps.map { ($0.id, $0) })

        // PASS 2: Grounded Analytical Drop Shadows (with holographic virtual-gyro depth parallax!)
        if snap.shadowOpacity > 0.005 {
            encoder.setRenderPipelineState(shadowPipeline)
            encoder.setDepthStencilState(depthStateDisabled)

            let gyroShadowX = CGFloat(gyro.x) * 7.5 * CGFloat(snap.gyroParallaxStrength)
            let gyroShadowY = CGFloat(gyro.y) * 5.0 * CGFloat(snap.gyroParallaxStrength)

            for state in renderStates {
                let effectiveOpacity = Float(snap.shadowOpacity) * state.alpha * min(1.35, max(0.0, state.shadowBoost))
                guard effectiveOpacity > 0.005 && state.zoomBlurAmount < 0.35 else { continue }
                let yOffset = CGFloat(snap.shadowOffsetY) * CGFloat(state.scale) * CGFloat(0.65 + 0.35 * state.shadowBoost)
                let shRadius = state.radius * CGFloat(state.scale) * CGFloat(snap.shadowScale) * CGFloat(0.88 + 0.14 * state.shadowBoost)
                var shU = ShadowUniformsGPU(
                    viewportSize: vpFloat,
                    centerPx: SIMD2<Float>(
                        Float(state.screenCenter.x + gyroShadowX),
                        Float(state.screenCenter.y + yOffset + gyroShadowY)
                    ),
                    radiusPx: Float(shRadius),
                    opacity: effectiveOpacity * (1.0 - state.zoomBlurAmount * 2.5),
                    softness: Float(snap.shadowSoftness) * (0.85 + 0.15 * state.shadowBoost)
                )
                encoder.setVertexBytes(&shU, length: MemoryLayout<ShadowUniformsGPU>.stride, index: 0)
                encoder.setFragmentBytes(&shU, length: MemoryLayout<ShadowUniformsGPU>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }

        // PASS 3: True 3D Beveled Lenticular Glass Bubbles (Jelly Squash + Gyro Specular + 15-Shell Motion Blur!)
        encoder.setRenderPipelineState(bubblePipeline)
        encoder.setDepthStencilState(depthStateBubble)
        encoder.setCullMode(.none)
        encoder.setVertexBuffer(bubbleMesh.vertexBuffer, offset: 0, index: 0)
        encoder.setFragmentSamplerState(iconSampler, index: 0)

        let totalBubbles = max(1, renderStates.count)
        let sliceSpan: Float = 0.86 / Float(totalBubbles)

        for (drawIdx, state) in renderStates.enumerated() {
            guard let app = appsByID[state.appID],
                  let iconTex = textureCache.iconTexture(
                    for: app,
                    autoBackdrop: snap.autoBackdropFill,
                    synchronous: synchronousTextures
                  ) else {
                continue
            }

            encoder.setFragmentTexture(iconTex, index: 0)

            let zBase = 0.90 - Float(drawIdx + 1) * sliceSpan
            let zWidth = sliceSpan * 0.82

            if state.zoomBlurAmount > 0.02 {
                encoder.setDepthStencilState(depthStateDisabled)
                let echoCount = 15
                let spread = 0.21 * state.zoomBlurAmount
                var totalWeight: Float = 0
                var weights: [Float] = []
                for e in 0..<echoCount {
                    let frac = Float(e) / Float(echoCount - 1)
                    let distFromCenter = abs(frac - 0.58)
                    let w = exp(-distFromCenter * distFromCenter * 4.8)
                    weights.append(w)
                    totalWeight += w
                }

                for e in 0..<echoCount {
                    let frac = Float(e) / Float(echoCount - 1)
                    let shellScaleMul = 1.0 + (frac - 0.58) * spread * 1.95
                    let shellAlpha = state.alpha * (weights[e] / max(0.001, totalWeight)) * 1.55
                    var bU = makeBubbleUniforms(
                        vpFloat: vpFloat,
                        state: state,
                        gyro: gyro,
                        scaleOverride: state.scale * shellScaleMul,
                        alphaOverride: min(1.0, shellAlpha),
                        zBase: zBase,
                        zWidth: zWidth,
                        isEcho: 1.0,
                        snap: snap
                    )
                    encoder.setVertexBytes(&bU, length: MemoryLayout<BubbleUniformsGPU>.stride, index: 1)
                    encoder.setFragmentBytes(&bU, length: MemoryLayout<BubbleUniformsGPU>.stride, index: 1)
                    encoder.drawIndexedPrimitives(
                        type: .triangle,
                        indexCount: bubbleMesh.indexCount,
                        indexType: .uint32,
                        indexBuffer: bubbleMesh.indexBuffer,
                        indexBufferOffset: 0
                    )
                }
                encoder.setDepthStencilState(depthStateBubble)
            } else {
                var bU = makeBubbleUniforms(
                    vpFloat: vpFloat,
                    state: state,
                    gyro: gyro,
                    scaleOverride: state.scale,
                    alphaOverride: state.alpha,
                    zBase: zBase,
                    zWidth: zWidth,
                    isEcho: 0.0,
                    snap: snap
                )
                encoder.setVertexBytes(&bU, length: MemoryLayout<BubbleUniformsGPU>.stride, index: 1)
                encoder.setFragmentBytes(&bU, length: MemoryLayout<BubbleUniformsGPU>.stride, index: 1)
                encoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: bubbleMesh.indexCount,
                    indexType: .uint32,
                    indexBuffer: bubbleMesh.indexBuffer,
                    indexBufferOffset: 0
                )
            }
        }

        // PASS 4: Crisp Shadow-Backed App Labels
        if snap.showLabels {
            encoder.setRenderPipelineState(labelPipeline)
            encoder.setDepthStencilState(depthStateDisabled)
            encoder.setFragmentSamplerState(linearSampler, index: 0)

            let maxLabelW = max(120, metrics.colPitch * 0.92)
            for state in renderStates where state.labelAlpha > 0.01 {
                guard let app = appsByID[state.appID],
                      let entry = textureCache.labelTexture(
                        for: app,
                        fontSize: metrics.labelFontSize,
                        shadowStrength: CGFloat(snap.labelShadowStrength),
                        backingScale: backingScale,
                        maxWidth: maxLabelW,
                        synchronous: synchronousTextures
                      ) else {
                    continue
                }

                let labelW = entry.logicalSize.width
                let labelH = entry.logicalSize.height
                let x = state.screenCenter.x - labelW * 0.5
                let y = state.screenCenter.y + state.radius * CGFloat(state.scale * state.squashY) + metrics.labelGap

                var qU = QuadUniformsGPU(
                    viewportSize: vpFloat,
                    rectPx: SIMD4<Float>(Float(x), Float(y), Float(labelW), Float(labelH)),
                    alpha: state.labelAlpha,
                    param0: 0
                )
                encoder.setFragmentTexture(entry.texture, index: 0)
                encoder.setVertexBytes(&qU, length: MemoryLayout<QuadUniformsGPU>.stride, index: 0)
                encoder.setFragmentBytes(&qU, length: MemoryLayout<QuadUniformsGPU>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }

        // PASS 5: Left-Edge PS Vita Glowing Page Indicator Dots
        let totalPages = metrics.pageCount(for: physics.apps.count)
        if totalPages > 1 && physics.uiChromeAlpha > 0.01 {
            encoder.setRenderPipelineState(dotPipeline)
            encoder.setDepthStencilState(depthStateDisabled)

            let quadSize = metrics.dotRadius * 6.2
            for p in 0..<totalPages {
                let center = metrics.dotCenter(pageIndex: p, totalPages: totalPages)
                let dist = abs(Float(physics.scrollOffset) - Float(p))
                let activeWeight = max(0.0, 1.0 - dist)

                var qU = QuadUniformsGPU(
                    viewportSize: vpFloat,
                    rectPx: SIMD4<Float>(
                        Float(center.x - quadSize * 0.5),
                        Float(center.y - quadSize * 0.5),
                        Float(quadSize),
                        Float(quadSize)
                    ),
                    alpha: physics.uiChromeAlpha,
                    param0: activeWeight
                )
                encoder.setVertexBytes(&qU, length: MemoryLayout<QuadUniformsGPU>.stride, index: 0)
                encoder.setFragmentBytes(&qU, length: MemoryLayout<QuadUniformsGPU>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }

        encoder.endEncoding()
    }

    private func makeBubbleUniforms(
        vpFloat: SIMD2<Float>,
        state: BubbleRenderState,
        gyro: SIMD2<Float>,
        scaleOverride: Float,
        alphaOverride: Float,
        zBase: Float,
        zWidth: Float,
        isEcho: Float,
        snap: VitaSettingsSnapshot
    ) -> BubbleUniformsGPU {
        BubbleUniformsGPU(
            viewportSize: vpFloat,
            centerPx: SIMD2<Float>(Float(state.screenCenter.x), Float(state.screenCenter.y)),
            squashXY: SIMD2<Float>(state.squashX, state.squashY),
            gyroOffset: gyro,
            radiusPx: Float(state.radius),
            scale: scaleOverride,
            alpha: alphaOverride,
            hoverGlow: state.hoverGlow,
            rotX: state.rotX,
            rotY: state.rotY,
            rotZ: state.rotZ,
            gyroStrength: Float(snap.gyroParallaxStrength),
            coinThickness: Float(snap.coinThickness),
            lensRefraction: Float(snap.lensRefraction),
            specularIntensity: Float(snap.specularIntensity),
            specularSize: Float(snap.specularSize),
            rimFresnelGlow: Float(snap.rimFresnelGlow),
            bottomBounceGlow: Float(snap.bottomBounceGlow),
            backFrostOpacity: Float(snap.backFrostOpacity),
            iconCropZoom: Float(snap.iconCropZoom),
            iconVibrancy: Float(snap.iconVibrancy),
            zSliceBase: zBase,
            zSliceWidth: zWidth,
            isEchoShell: isEcho
        )
    }
}
