import AVFoundation

/// Звук клавиш: записи настоящих переключателей (kbsim, MIT) и три синтезированных.
enum SoundProfile: String, CaseIterable {
    case holypanda, mxbrown, topre
    case mxblue, boxnavy, bluealps, buckling
    case mxblack, cream, alpaca, blackink, redink, turquoise
    case thock, click, pop

    enum Group: CaseIterable {
        case tactile, clicky, linear, synth
        var title: String {
            switch self {
            case .tactile: return L("Тактильные", "Tactile")
            case .clicky: return L("Щёлкающие", "Clicky")
            case .linear: return L("Линейные", "Linear")
            case .synth: return L("Синтезированные", "Synthesized")
            }
        }
        var profiles: [SoundProfile] { SoundProfile.allCases.filter { $0.group == self } }
    }

    var group: Group {
        switch self {
        case .holypanda, .mxbrown, .topre: return .tactile
        case .mxblue, .boxnavy, .bluealps, .buckling: return .clicky
        case .thock, .click, .pop: return .synth
        default: return .linear
        }
    }

    var title: String {
        switch self {
        case .holypanda: return "Holy Panda"
        case .mxbrown: return "Cherry MX Brown"
        case .topre: return "Topre"
        case .mxblue: return "Cherry MX Blue"
        case .boxnavy: return "Kailh Box Navy"
        case .bluealps: return "Blue Alps"
        case .buckling: return "Buckling Spring"
        case .mxblack: return "Cherry MX Black"
        case .cream: return "NovelKeys Cream"
        case .alpaca: return "Alpaca"
        case .blackink: return "Gateron Black Ink"
        case .redink: return "Gateron Red Ink"
        case .turquoise: return "Turquoise Tealios"
        case .thock: return L("Глухой", "Thock")
        case .click: return L("Щелчок", "Click")
        case .pop: return L("Пузырёк", "Pop")
        }
    }
}

/// Готовые к воспроизведению звуки одного переключателя.
struct SoundBank {
    static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    var press: [String: AVAudioPCMBuffer] = [:]
    var release: [String: AVAudioPCMBuffer] = [:]

    init(_ p: SoundProfile) {
        if p.group == .synth {
            for r in 0..<5 { press["GENERIC_R\(r)"] = Self.buffer(Sounds.synth(p, variant: r)) }
            return
        }
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("Sounds/\(p.rawValue)") else { return }
        func load(_ dir: String) -> [String: [Float]] {
            let files = (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(dir), includingPropertiesForKeys: nil)) ?? []
            return Dictionary(uniqueKeysWithValues: files.filter { $0.pathExtension == "mp3" }.compactMap { u in
                Self.read(u).map { (u.deletingPathExtension().lastPathComponent, $0) }
            })
        }
        let down = load("press"), up = load("release")
        // Наборы записаны с разной громкостью: самое громкое нажатие приводим к 0.7,
        // а тихие клавиши подтягиваем наполовину, чтобы разница осталась естественной.
        func top(_ s: [Float]) -> Float { max(s.map(abs).max() ?? 0, 0.001) }
        let peak = down.values.map(top).max() ?? 1
        func leveled(_ s: [Float], _ scale: Float) -> AVAudioPCMBuffer {
            let own = top(s), gain = 0.7 * scale * min(1, (own / peak).squareRoot()) / own
            return Self.buffer(s.map { $0 * gain })
        }
        press = down.mapValues { leveled($0, 1) }
        release = up.mapValues { leveled($0, 0.7) }
    }

    func pick(_ code: Int, down: Bool) -> AVAudioPCMBuffer? {
        let bank = down ? press : release
        let name: String
        switch KeyKind(code) {
        case .enter: name = "ENTER"
        case .delete: name = "BACKSPACE"
        case .space: name = "SPACE"
        case .normal: name = ""
        }
        return bank[name] ?? bank[down ? "GENERIC_R\(KeyMap.row[code] ?? 4)" : "GENERIC"]
    }

    /// Читает файл и срезает тишину в начале, иначе звук отстаёт от пальца.
    private static func read(_ url: URL) -> [Float]? {
        guard let f = try? AVAudioFile(forReading: url), f.processingFormat.sampleRate == format.sampleRate,
              let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)),
              (try? f.read(into: b)) != nil, let c = b.floatChannelData?[0] else { return nil }
        let s = Array(UnsafeBufferPointer(start: c, count: Int(b.frameLength)))
        let top = s.map(abs).max() ?? 0
        guard top > 0, let first = s.firstIndex(where: { abs($0) > top * 0.05 }) else { return nil }
        return Array(s[max(0, first - 40)...])
    }

    static func buffer(_ s: [Float]) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = b.frameCapacity
        b.floatChannelData![0].update(from: s, count: s.count)
        return b
    }
}

final class Sounds {
    private var engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var retryAt = Date.distantPast
    private var bank: (profile: SoundProfile, sounds: SoundBank)?
    private var turn = 0, uses = 0
    var isRunning: Bool { engine.isRunning }

    init() { _ = catching { build() } }

    private func build() {
        engine = AVAudioEngine()
        players = []
        for _ in 0..<16 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: SoundBank.format)
            players.append(p)
        }
    }

    /// Загружает набор заранее, чтобы первое нажатие не запаздывало.
    func prepare(_ profile: SoundProfile) {
        if bank?.profile != profile { bank = (profile, SoundBank(profile)) }
    }

    func play(_ profile: SoundProfile, code: Int, down: Bool, volume: Double) {
        prepare(profile)
        guard let b = bank?.sounds.pick(code, down: down) else { return }
        guard Date() > retryAt else { return }
        var started = true
        let ok = catching {
            if !engine.isRunning { started = (try? engine.start()) != nil }
            guard started, !players.isEmpty else { started = false; return }
            turn = (turn + 1) % players.count
            let p = players[turn]
            p.stop()
            p.volume = Float(min(1, max(0, volume)))
            p.pan = Float((KeyMap.x[code] ?? 0.5) * 1.2 - 0.6)
            p.scheduleBuffer(b)
            p.play()
        }
        if !ok || !started {
            // Звуковое устройство пропало или сменилось: собираем движок заново и ждём секунду.
            retryAt = Date().addingTimeInterval(1)
            _ = catching { build() }
            return
        }
        // Не держим звуковое устройство занятым, когда не печатают.
        uses += 1
        let u = uses
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            if self?.uses == u { self?.engine.pause() }
        }
    }

    /// Короткий пример: несколько клавиш, пробел и Enter.
    func preview(_ profile: SoundProfile, volume: Double) {
        for (i, c) in [40, 14, 16, 49, 13, 0, 9, 14, 36].enumerated() {
            let t = Double(i) * 0.13
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in self?.play(profile, code: c, down: true, volume: volume) }
            DispatchQueue.main.asyncAfter(deadline: .now() + t + 0.08) { [weak self] in self?.play(profile, code: c, down: false, volume: volume) }
        }
    }

    static func synth(_ profile: SoundProfile, variant: Int) -> [Float] {
        let rate = 44100.0, pitch = 1 + (Double(variant) - 2) * 0.03
        var low = 0.0
        var out = (0..<Int(rate * 0.11)).map { i -> Double in
            let t = Double(i) / rate, noise = Double.random(in: -1...1)
            func tone(_ f: Double, _ decay: Double) -> Double { sin(2 * .pi * f * pitch * t) * exp(-t / decay) }
            switch profile {
            case .click:
                let t2 = t - 0.013
                let second = t2 > 0 ? noise * exp(-t2 / 0.0015) * 0.8 : 0
                return noise * exp(-t / 0.002) + 0.35 * tone(3100, 0.006) + second + 0.25 * tone(240, 0.012)
            case .pop:
                return sin(2 * .pi * (380 * t + 2600 * t * t) * pitch) * exp(-t / 0.018)
            default:
                low += 0.18 * (noise - low)
                return tone(175, 0.022) + 0.5 * tone(430, 0.010) + 1.6 * low * exp(-t / 0.005)
            }
        }
        let peak = out.map(abs).max() ?? 1
        for i in out.indices {
            let tail = min(1, Double(out.count - i) / 400), attack = min(1, Double(i) / 20)
            out[i] *= 0.6 / peak * tail * attack
        }
        return out.map(Float.init)
    }
}
