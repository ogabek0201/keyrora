import Accelerate
import AppKit
import CoreAudio
import IOKit.pwr_mgt

/// Выделяет в музыке удары баса.
final class BeatDetector {
    struct Frame { var beat: Float; var silent: Bool }

    static let size = 2048, hop = 1024
    private let setup = vDSP_create_fftsetup(11, FFTRadix(kFFTRadix2))!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
    private let bass: Range<Int>
    private var pending: [Float] = []
    private var bassPeak: Float = 1e-3, beat: Float = 0

    init(sampleRate: Double) {
        let hz = sampleRate / Double(Self.size), half = Self.size / 2
        func bin(_ f: Double) -> Int { min(half - 1, max(1, Int(f / hz))) }
        bass = bin(40)..<bin(150) + 1
    }
    deinit { vDSP_destroy_fftsetup(setup) }

    func push(_ samples: [Float]) -> Frame? {
        pending += samples
        guard pending.count >= Self.size else { return nil }
        let block = Array(pending.suffix(Self.size))
        pending = Array(pending.suffix(Self.size - Self.hop))
        return analyze(block)
    }

    private func analyze(_ block: [Float]) -> Frame {
        let half = Self.size / 2, silent = vDSP.rootMeanSquare(block) < 1e-4
        let x = vDSP.multiply(block, window)
        var re = [Float](repeating: 0, count: half), im = re, mag = re
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                var z = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                x.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &z, 1, vDSP_Length(half)) }
                vDSP_fft_zrip(setup, &z, 1, 11, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&z, 1, &mag, 1, vDSP_Length(half))
            }
        }
        // Подстраиваемся под громкость: тихая музыка тоже должна пульсировать.
        let b = mag[bass].reduce(0, +) / Float(bass.count * Self.size)
        bassPeak = max(b, bassPeak * 0.997, 1e-4)
        let hit = silent ? 0 : pow(b / bassPeak, 2)
        beat = max(hit, beat * 0.72)
        return Frame(beat: beat, silent: silent)
    }
}

/// Решает, когда слушать звук. Открытый tap не даёт маку уснуть, поэтому держим его,
/// только пока кто-то играет, а во время видео молчим, чтобы клавиатура не мигала под фильм.
struct MusicGate {
    static let grace = 3.0
    private(set) var isOpen = false
    private var lastSound = -Double.infinity

    /// Tap открыли вручную: при включении режима, чтобы macOS сразу спросила разрешение.
    mutating func opened(at now: Double) { isOpen = true; lastSound = now }
    mutating func closed() { isOpen = false }

    /// Вызывается раз в секунду, возвращает, должен ли tap быть открыт.
    mutating func update(playing: Bool, video: Bool, at now: Double) -> Bool {
        if playing { lastSound = now }
        // Пауза между песнями не повод закрываться, а видео прячем сразу.
        isOpen = !video && (playing || (isOpen && now - lastSound < Self.grace))
        return isOpen
    }
}

/// Что сейчас происходит на маке. Читаются только признаки «выводит звук» и «не даёт погаснуть экрану».
enum Playback {
    /// Выводит ли звук какая-нибудь программа, кроме нас.
    static func othersPlaying() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = address(kAudioHardwarePropertyProcessObjectList), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr, n > 0 else { return false }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &n, &ids) == noErr else { return false }
        return ids.prefix(Int(n) / MemoryLayout<AudioObjectID>.size).contains {
            read($0, kAudioProcessPropertyIsRunningOutput, UInt32(0)) != 0 && read($0, kAudioProcessPropertyPID, pid_t(0)) != getpid()
        }
    }

    /// Плееры и браузеры не дают экрану погаснуть, пока видео видно. Под музыку экран гаснет как обычно.
    static func videoOnScreen() -> Bool {
        var d: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&d) == kIOReturnSuccess, let all = d?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        return holdsDisplay(all.values.flatMap { $0 })
    }

    static func holdsDisplay(_ assertions: [[String: Any]]) -> Bool {
        assertions.contains { a in
            guard let type = a[kIOPMAssertionTypeKey] as? String, type == kIOPMAssertPreventUserIdleDisplaySleep || type == kIOPMAssertionTypeNoDisplaySleep,
                  (a[kIOPMAssertionLevelKey] as? Int ?? 255) != 0 else { return false }
            let name = (a["Process Name"] as? String ?? "").lowercased()
            return !keepAwake.contains { name.hasPrefix($0) }
        }
    }
    /// Эти программы держат экран включённым просто так, видео тут ни при чём.
    private static let keepAwake = ["caffeinate", "amphetamine", "keepingyouawake", "lungo", "caffeine", "theine", "jolt of caffeine", "keyrora"]

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    private static func read<T: FixedWidthInteger>(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ fallback: T) -> T {
        var a = address(s), n = UInt32(MemoryLayout<T>.size), v = fallback
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : fallback
    }
}

/// Читает звук, который играет на маке (Core Audio process tap). Микрофон не используется,
/// звук не сохраняется: из него берутся только уровни.
final class MusicListener {
    var onFrame: ((BeatDetector.Frame) -> Void)?
    var pauseOnVideo: () -> Bool = { true }
    private var gate = MusicGate()
    private var ticker: DispatchSourceTimer?
    private(set) var callbacks = 0
    private let q = DispatchQueue(label: "keyrora.music", qos: .utility)
    /// Отдельно от q: AudioDeviceStop ждёт, пока закончится текущий блок звука. На одной очереди
    /// они ждали друг друга, и звук после музыки не отпускался.
    private let audioQ = DispatchQueue(label: "keyrora.music.audio", qos: .userInteractive)
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var wanted = false
    private var watching = false

    func start(_ done: ((String?) -> Void)? = nil) {
        q.async { [self] in
            guard !wanted else { return }
            wanted = true
            watchOutput()
            let error = open()
            if error != nil { close(); wanted = false } else { gate.opened(at: Self.now); startTicking() }
            DispatchQueue.main.async { done?(error) }
        }
    }
    func stop(_ done: (() -> Void)? = nil) {
        q.async { [self] in
            wanted = false
            ticker?.cancel(); ticker = nil
            gate.closed()
            close()
            DispatchQueue.main.async { done?() }
        }
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    private func startTicking() {
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        ticker = t
    }

    private func tick() {
        guard wanted else { return }
        let video = pauseOnVideo() && Playback.videoOnScreen(), was = gate.isOpen
        let open = gate.update(playing: !video && Playback.othersPlaying(), video: video, at: Self.now)
        if open, !was {
            // Не вышло: закрываемся и пробуем снова через секунду.
            if self.open() != nil { close(); gate.closed() }
        } else if !open, was {
            close()
        }
    }

    /// Подключили наушники или сменили выход: частота звука могла измениться, открываемся заново.
    private func watchOutput() {
        guard !watching else { return }
        watching = true
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, q) { [weak self] _, _ in
            guard let self, wanted, gate.isOpen else { return }
            close()
            if open() != nil { close(); gate.closed() }
        }
    }

    private func open() -> String? {
        let d = CATapDescription(monoGlobalTapButExcludeProcesses: ownProcess())
        d.name = "Keyrora"
        d.isPrivate = true
        d.muteBehavior = .unmuted
        var s = AudioHardwareCreateProcessTap(d, &tap)
        guard s == noErr else { return "tap \(s)" }

        var fmt = AudioStreamBasicDescription(), n = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var a = Self.address(kAudioTapPropertyFormat)
        s = AudioObjectGetPropertyData(tap, &a, 0, nil, &n, &fmt)
        guard s == noErr, fmt.mSampleRate > 0, fmt.mFormatFlags & kAudioFormatFlagIsFloat != 0, fmt.mBitsPerChannel == 32
        else { return "format \(s)" }

        // В устройстве только сам tap: микрофоны и гарнитуры не затрагиваются.
        let desc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Keyrora", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        s = AudioHardwareCreateAggregateDevice(desc as CFDictionary, &device)
        guard s == noErr else { return "device \(s)" }

        let analyzer = BeatDetector(sampleRate: fmt.mSampleRate)
        s = AudioDeviceCreateIOProcIDWithBlock(&proc, device, audioQ) { [weak self] _, input, _, _, _ in
            guard let self else { return }
            callbacks += 1
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let b = list.first, let p = b.mData?.assumingMemoryBound(to: Float.self) else { return }
            let ch = max(1, Int(b.mNumberChannels)), count = Int(b.mDataByteSize) / 4
            if let f = analyzer.push(stride(from: 0, to: count, by: ch).map { p[$0] }) { onFrame?(f) }
        }
        guard s == noErr else { return "proc \(s)" }
        s = AudioDeviceStart(device, proc)
        return s == noErr ? nil : "start \(s)"
    }

    private func close() {
        if device != kAudioObjectUnknown {
            if let p = proc { AudioDeviceStop(device, p); AudioDeviceDestroyIOProcID(device, p) }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    /// Свои щелчки клавиш в анализ не берём.
    private func ownProcess() -> [AudioObjectID] {
        var pid = getpid(), id = AudioObjectID(kAudioObjectUnknown), n = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = Self.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        let s = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, UInt32(MemoryLayout<pid_t>.size), &pid, &n, &id)
        return s == noErr && id != kAudioObjectUnknown ? [id] : []
    }
    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
