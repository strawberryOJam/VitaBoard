@preconcurrency import AVFoundation
import Foundation

/// Procedurally synthesizes PS Vita LiveArea-inspired crystalline water-drop & glass chimes
/// completely off the main thread so audio HAL startup never stalls UI presentation.
public final class VitaSoundEngine: @unchecked Sendable {
    public enum Effect: CaseIterable, Sendable {
        case openBoard
        case hoverTick
        case pageTurn
        case bubblePick
        case bubbleDrop
        case bubbleLaunch
        case flyOutWhoosh
        case dismissBoard
    }

    private let audioQueue = DispatchQueue(label: "com.vitaboard.sound", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private var playerPool: [AVAudioPlayerNode] = []
    private var nextPlayerIndex = 0
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private let format: AVAudioFormat
    private var isInitialized = false
    private var isStarted = false
    private var lastHoverSoundTime: CFAbsoluteTime = 0

    public init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    }

    /// Pre-synthesizes PCM buffers and warms up CoreAudio asynchronously in the background.
    public func warmUpAsync(enabled: Bool) {
        guard enabled else { return }
        audioQueue.async { [weak self] in
            self?.ensureGraphAndBuffersReady()
            self?.ensureEngineStarted()
        }
    }

    public func play(_ effect: Effect, enabled: Bool, volume: Float, pitchVariance: Float = 0.0) {
        guard enabled && volume > 0.005 else { return }

        audioQueue.async { [weak self] in
            guard let self else { return }

            if effect == .hoverTick {
                let now = CFAbsoluteTimeGetCurrent()
                if now - self.lastHoverSoundTime < 0.055 { return }
                self.lastHoverSoundTime = now
            }

            self.ensureGraphAndBuffersReady()
            self.ensureEngineStarted()
            guard self.isStarted, let buffer = self.buffers[effect], !self.playerPool.isEmpty else { return }

            let player = self.playerPool[self.nextPlayerIndex]
            self.nextPlayerIndex = (self.nextPlayerIndex + 1) % self.playerPool.count

            let perEffectGain: Float = switch effect {
            case .hoverTick: 0.24
            case .pageTurn: 0.46
            case .bubblePick: 0.48
            case .bubbleDrop: 0.54
            case .bubbleLaunch: 0.72
            case .flyOutWhoosh: 0.52
            case .openBoard: 0.58
            case .dismissBoard: 0.42
            }

            player.volume = min(1.0, max(0.0, volume * perEffectGain * (1.0 + pitchVariance * 0.05)))
            if player.isPlaying {
                player.stop()
            }
            player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            player.play()
        }
    }

    private func ensureGraphAndBuffersReady() {
        guard !isInitialized else { return }
        isInitialized = true

        var nodes: [AVAudioPlayerNode] = []
        for _ in 0..<6 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            nodes.append(node)
        }
        playerPool = nodes
        prebuildBuffers()
    }

    private func ensureEngineStarted() {
        guard !isStarted else { return }
        do {
            engine.prepare()
            try engine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }

    private func prebuildBuffers() {
        buffers[.hoverTick] = synthesizeDroplet(
            duration: 0.075,
            startFreq: 1180,
            endFreq: 1620,
            overtoneRatio: 2.0,
            overtoneGain: 0.18,
            attack: 0.003,
            decay: 36.0
        )

        buffers[.bubblePick] = synthesizeDroplet(
            duration: 0.11,
            startFreq: 520,
            endFreq: 960,
            overtoneRatio: 2.45,
            overtoneGain: 0.22,
            attack: 0.004,
            decay: 24.0
        )

        buffers[.bubbleDrop] = synthesizeDroplet(
            duration: 0.125,
            startFreq: 860,
            endFreq: 480,
            overtoneRatio: 1.98,
            overtoneGain: 0.20,
            attack: 0.003,
            decay: 22.0
        )

        buffers[.pageTurn] = synthesizeSilkSwipe(duration: 0.20)

        buffers[.bubbleLaunch] = synthesizeCrystalChord(
            duration: 0.44,
            freqs: [659.25, 987.77, 1318.5, 1975.5],
            glideUp: 1.18,
            decay: 7.5
        )

        buffers[.flyOutWhoosh] = synthesizeAiryBurst(duration: 0.34)

        buffers[.openBoard] = synthesizeCrystalChord(
            duration: 0.42,
            freqs: [523.25, 659.25, 783.99, 1046.5],
            glideUp: 1.03,
            decay: 6.8
        )

        buffers[.dismissBoard] = synthesizeDroplet(
            duration: 0.16,
            startFreq: 740,
            endFreq: 390,
            overtoneRatio: 1.5,
            overtoneGain: 0.16,
            attack: 0.005,
            decay: 18.0
        )
    }

    private func makeBuffer(duration: Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(max(64, Int(format.sampleRate * duration)))
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        return buf
    }

    private func synthesizeDroplet(
        duration: Double,
        startFreq: Double,
        endFreq: Double,
        overtoneRatio: Double,
        overtoneGain: Double,
        attack: Double,
        decay: Double
    ) -> AVAudioPCMBuffer? {
        guard let buf = makeBuffer(duration: duration),
              let left = buf.floatChannelData?[0],
              let right = buf.floatChannelData?[1] else { return nil }

        let sr = format.sampleRate
        let count = Int(buf.frameLength)
        var phase1 = 0.0
        var phase2 = 0.0

        for i in 0..<count {
            let t = Double(i) / sr
            let frac = min(1.0, t / duration)
            let freq = startFreq + (endFreq - startFreq) * (1.0 - pow(1.0 - frac, 2.2))
            phase1 += (2.0 * Double.pi * freq) / sr
            phase2 += (2.0 * Double.pi * freq * overtoneRatio) / sr

            let envIn = min(1.0, t / max(0.001, attack))
            let envOut = exp(-t * decay)
            let tail = 1.0 - pow(frac, 6.0)
            let sample = (sin(phase1) + sin(phase2) * overtoneGain) * envIn * envOut * tail * 0.42

            left[i] = Float(sample)
            right[i] = Float(sample * 0.98)
        }
        return buf
    }

    private func synthesizeSilkSwipe(duration: Double) -> AVAudioPCMBuffer? {
        guard let buf = makeBuffer(duration: duration),
              let left = buf.floatChannelData?[0],
              let right = buf.floatChannelData?[1] else { return nil }

        let sr = format.sampleRate
        let count = Int(buf.frameLength)
        var phaseA = 0.0
        var phaseB = 0.0
        var noiseLP = 0.0
        var seed: UInt32 = 0x1357_9BDF

        for i in 0..<count {
            let t = Double(i) / sr
            let frac = t / duration
            let bell = sin(Double.pi * frac)

            seed = seed &* 1664525 &+ 1013904223
            let white = (Double(seed >> 16) / 32768.0) - 1.0
            noiseLP += (white - noiseLP) * 0.09

            let fA = 440.0 + 360.0 * frac
            let fB = 660.0 + 520.0 * frac
            phaseA += (2.0 * Double.pi * fA) / sr
            phaseB += (2.0 * Double.pi * fB) / sr

            let tone = (sin(phaseA) * 0.55 + sin(phaseB) * 0.30) * exp(-t * 14.0) * 0.25
            let silk = noiseLP * bell * bell * 0.16
            let val = tone + silk

            left[i] = Float(val * (1.0 - 0.18 * frac))
            right[i] = Float(val * (0.82 + 0.18 * frac))
        }
        return buf
    }

    private func synthesizeCrystalChord(
        duration: Double,
        freqs: [Double],
        glideUp: Double,
        decay: Double
    ) -> AVAudioPCMBuffer? {
        guard let buf = makeBuffer(duration: duration),
              let left = buf.floatChannelData?[0],
              let right = buf.floatChannelData?[1] else { return nil }

        let sr = format.sampleRate
        let count = Int(buf.frameLength)
        var phases = [Double](repeating: 0.0, count: freqs.count)

        for i in 0..<count {
            let t = Double(i) / sr
            var sumL = 0.0
            var sumR = 0.0

            for (idx, baseF) in freqs.enumerated() {
                let delay = Double(idx) * 0.022
                guard t >= delay else { continue }
                let localT = t - delay
                let glide = 1.0 + (glideUp - 1.0) * (1.0 - exp(-localT * 18.0))
                let f = baseF * glide
                phases[idx] += (2.0 * Double.pi * f) / sr

                let env = min(1.0, localT / 0.008) * exp(-localT * (decay + Double(idx) * 1.1))
                let s = (sin(phases[idx]) + 0.20 * sin(phases[idx] * 2.0)) * env * (0.20 / Double(1 + idx / 2))
                let pan = 0.5 + (Double(idx) - Double(freqs.count - 1) * 0.5) * 0.12
                sumL += s * (1.0 - pan * 0.35)
                sumR += s * (0.65 + pan * 0.35)
            }

            let fadeTail = 1.0 - pow(min(1.0, t / duration), 8.0)
            left[i] = Float(sumL * fadeTail)
            right[i] = Float(sumR * fadeTail)
        }
        return buf
    }

    private func synthesizeAiryBurst(duration: Double) -> AVAudioPCMBuffer? {
        guard let buf = makeBuffer(duration: duration),
              let left = buf.floatChannelData?[0],
              let right = buf.floatChannelData?[1] else { return nil }

        let sr = format.sampleRate
        let count = Int(buf.frameLength)
        var lp = 0.0
        var phase = 0.0
        var seed: UInt32 = 0x9E37_79B9

        for i in 0..<count {
            let t = Double(i) / sr
            let frac = min(1.0, t / duration)
            seed = seed &* 1664525 &+ 1013904223
            let white = (Double(seed >> 16) / 32768.0) - 1.0
            let cutoff = 0.04 + 0.24 * sin(Double.pi * frac)
            lp += (white - lp) * cutoff

            let f = 220.0 + 680.0 * pow(frac, 1.5)
            phase += (2.0 * Double.pi * f) / sr
            let env = pow(sin(Double.pi * frac), 1.4)
            let sample = (lp * 0.28 + sin(phase) * 0.12 * (1.0 - frac)) * env
            left[i] = Float(sample)
            right[i] = Float(sample)
        }
        return buf
    }
}
