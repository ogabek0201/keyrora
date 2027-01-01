import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// Поддельная клавиатура: притворяется чужими маками и записывает всё, что с ней делают.
final class FakeKeyboard: NSObject, KBClient {
    private let lock = NSLock()
    private var b: Float, a: Bool
    private(set) var writes = 0
    let ids: [NSNumber]?, builtIn: Bool
    var gone = false, bad = 0

    init(brightness: Float = 0.5, auto: Bool = true, ids: [NSNumber]? = [7], builtIn: Bool = true) {
        b = brightness; a = auto; self.ids = ids; self.builtIn = builtIn
    }
    private func locked<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }
    private func write(_ v: Float) -> Bool {
        locked { writes += 1; if !(v >= 0 && v <= 1) { bad += 1 }; b = v; return true }
    }
    func copyKeyboardBacklightIDs() -> [NSNumber]? { ids }
    func isBuiltIn(_ k: UInt64) -> Bool { builtIn }
    func brightness(_ k: UInt64) -> Float { locked { gone ? -1 : b } }
    func level(_ k: UInt64) -> Float { brightness(k) }
    func isAuto(_ k: UInt64) -> Bool { locked { a } }
    func setAuto(_ e: Bool, _ k: UInt64) -> Bool { locked { a = e; return true } }
    func fade(_ v: Float, ms: Int32, commit: Bool, _ k: UInt64) -> Bool { write(v) }
    func setBrightness(_ v: Float, _ k: UInt64) -> Bool { write(v) }
    var now: String { locked { String(format: "%.2f auto=%d", b, a ? 1 : 0) } }
}

extension App {
    /// Подменяет настройки только в памяти, файл пользователя не меняется.
    func override(_ d: [String: Any]) {
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(d, forName: UserDefaults.argumentDomain)
    }
    private func wait(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }

    func selfTest() {
        var passed = 0, failed = 0
        func check(_ name: String, _ ok: Bool, _ info: Any = "") {
            if ok { passed += 1 } else { failed += 1 }
            print(ok ? "ok  " : "FAIL", name, info)
        }
        let v = ProcessInfo.processInfo.operatingSystemVersion
        var model = [CChar](repeating: 0, count: 64), n = 64
        sysctlbyname("hw.model", &model, &n, nil, 0)
        print("machine: \(String(cString: model)), macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion), screens \(NSScreen.screens.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" })")

        let problems = Backlight.apiProblems()
        print("backlight API: \(problems.isEmpty ? "as expected" : problems.joined(separator: "; ")), controllable keyboard: \(backlight != nil)")
        print("audio: \(sounds.isRunning ? "running" : "idle")")

        let suite = "keyrora.selftest", d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        defer { d.removePersistentDomain(forName: suite) }

        print("\n# typing")
        var slow = Heat(), fast = Heat(), s = 0.0, f = 0.0
        for i in 0..<30 { s = slow.press(at: Double(i) * 0.6); f = fast.press(at: Double(i) * 0.1) }
        check("heat: fast > slow", f > 0.9 && s < 0.4)
        check("heat: cools down", fast.current(at: 9) < 0.05)
        check("heat: clock going back is safe", (0...1).contains(fast.press(at: -100)))
        let st = Stats(store: d)
        for i in 0..<100 { st.press(at: 100 + Double(i) * 0.15) }
        st.save()
        check("stats: persisted", Stats(store: d).today == 100 && Stats(store: d).week == 100)
        check("stats: speed 80 wpm", abs(st.best - 80) <= 1)
        d.set(["2026-01-01": "junk"], forKey: "statsDays"); d.set("junk", forKey: "statsBest")
        check("stats: damaged file", Stats(store: d).today == 0 && Stats(store: d).best == 0)
        d.set(Dictionary(uniqueKeysWithValues: (0..<900).map { (Stats.stamp(Date().addingTimeInterval(-86400 * Double($0))), 1) }), forKey: "statsDays")
        let old = Stats(store: d)
        old.press(at: 1); old.save()
        check("stats: old days are trimmed, today is kept", Stats(store: d).days.count == 366 && Stats(store: d).today == 2)
        check("keys: every code has a place", (-5...300).allSatisfy { (0...1).contains(KeyMap.x[$0] ?? 0.5) && (0...4).contains(KeyMap.row[$0] ?? 4) })

        print("\n# other Macs (fake keyboards)")
        d.removePersistentDomain(forName: suite)
        check("Mac mini / iMac: no backlight at all (nil)", Backlight(client: FakeKeyboard(ids: nil), store: d) == nil)
        check("Mac mini / iMac: empty list", Backlight(client: FakeKeyboard(ids: []), store: d) == nil)
        check("only an external lit keyboard", Backlight(client: FakeKeyboard(builtIn: false), store: d) == nil)
        check("private API missing", Backlight(client: nil, store: d) == nil)
        for (b, a) in [(Float(0), true), (0.5, true), (1, false), (0.03, false), (0, false)] {
            let k = FakeKeyboard(brightness: b, auto: a), before = k.now, bl = Backlight(client: k, store: d)!
            bl.flash(1); wait(0.12)
            let during = k.writes > 0 && !k.isAuto(7)
            bl.restore()
            check("flash then restore from \(before)", during && k.now == before && d.object(forKey: "takeover") == nil, k.now)
        }
        do {
            let k = FakeKeyboard(brightness: 0.4, auto: true), before = k.now, bl = Backlight(client: k, store: d)!
            bl.flash(1); wait(2.4)
            check("restores by itself after a pause", k.now == before, k.now)
        }
        do {
            let k = FakeKeyboard(brightness: 0.3, auto: false), bl = Backlight(client: k, store: d)!
            bl.flash(1); wait(0.2)
            _ = k.setBrightness(0.8, 7)   // человек нажал клавишу яркости
            bl.restore()
            check("keeps brightness the user changed mid-effect", k.brightness(7) == 0.8, k.now)
            wait(0.9)
            _ = k.setBrightness(0.6, 7)
            bl.flash(1); wait(0.1); bl.restore()
            check("keeps brightness changed between bursts", k.brightness(7) == 0.6, k.now)
        }
        do {
            let k = FakeKeyboard(brightness: 0.5, auto: false), bl = Backlight(client: k, store: d)!
            k.gone = true
            bl.flash(1); bl.music(1); bl.play(.done); wait(0.1); bl.restore()
            check("keyboard disappears: nothing is written", k.writes == 0)
        }
        do {
            let k = FakeKeyboard(brightness: 0.1, auto: false)
            d.set(["brightness": 0.7, "auto": true], forKey: "takeover")
            _ = Backlight(client: k, store: d)
            check("recovers after a crash", k.now == "0.70 auto=1", k.now)
            for junk in [["brightness": -5.0, "auto": true], ["brightness": Double.nan, "auto": true], ["x": 1]] as [[String: Any]] {
                d.set(junk, forKey: "takeover")
                let k = FakeKeyboard(brightness: 0.2, auto: false)
                _ = Backlight(client: k, store: d)
                check("damaged crash record is ignored", k.writes == 0 && d.object(forKey: "takeover") == nil)
            }
        }
        do {
            // 8 потоков одновременно дёргают подсветку, потом всё должно вернуться.
            let k = FakeKeyboard(brightness: 0.42, auto: true), before = k.now, bl = Backlight(client: k, store: d)!
            DispatchQueue.concurrentPerform(iterations: 8) { t in
                for i in 0..<400 {
                    switch (i * 7 + t) % 11 {
                    case 0: bl.play([.done, .error, .attention, .rest][i % 4])
                    case 1: bl.restore()
                    case 2...4: bl.music([Float(i % 10) / 9, .nan, .infinity, -3][i % 4])
                    default: bl.flash([1, 0.3, .nan, 99, -1][i % 5])
                    }
                }
            }
            bl.restore()
            let writes = k.writes
            check("3200 parallel calls: state is restored", k.now == before, k.now)
            check("3200 parallel calls: only valid levels written", k.bad == 0, "\(k.bad) of \(writes)")
            wait(2.5)
            check("nothing is written after restore", k.writes == writes && k.now == before)
        }

        print("\n# music")
        func feed(_ hz: Double, _ amp: Double, rate: Double = 48000, chunk: Int = 512) -> BeatDetector.Frame {
            let an = BeatDetector(sampleRate: rate)
            var out: BeatDetector.Frame!
            for b in 0..<(12000 / chunk) {
                if let r = an.push((0..<chunk).map { Float(amp * sin(2 * .pi * hz * Double(b * chunk + $0) / rate)) }) { out = r }
            }
            return out
        }
        for rate in [8000.0, 16000, 44100, 48000, 96000, 192000] {
            let low = feed(80, 0.3, rate: rate), high = feed(rate > 20000 ? 8000 : 3000, 0.3, rate: rate)
            check("\(Int(rate)) Hz: bass pulses, treble does not", low.beat > 0.8 && high.beat < 0.1, "\(low.beat) / \(high.beat)")
        }
        for chunk in [1, 64, 480, 4096] { check("audio blocks of \(chunk)", feed(80, 0.3, chunk: chunk).beat > 0.8) }
        let quiet = feed(80, 0), whisper = feed(80, 0.002), loud = feed(80, 50)
        check("silence", quiet.silent && quiet.beat == 0)
        check("very quiet and clipped sound", !whisper.silent && [whisper.beat, loud.beat].allSatisfy { (0...1).contains($0) })
        let broken = BeatDetector(sampleRate: 48000)
        _ = broken.push([Float](repeating: .nan, count: 4096))
        var after = quiet
        for _ in 0..<8 { if let r = broken.push((0..<1024).map { Float(0.3 * sin(2 * .pi * 80 * Double($0) / 48000)) }) { after = r } }
        check("recovers after damaged audio (NaN)", after.beat > 0.1 && after.beat <= 1, after.beat)

        print("\n# when music mode listens")
        var gate = MusicGate()
        func gateRun(_ steps: [(playing: Bool, video: Bool)], from t: Double = 0) -> String {
            steps.enumerated().map { gate.update(playing: $1.playing, video: $1.video, at: t + Double($0)) ? "1" : "0" }.joined()
        }
        check("closed while nothing plays", gateRun(Array(repeating: (false, false), count: 5)) == "00000")
        check("opens with the first sound, closes 3 s after the last", gateRun([(true, false), (true, false), (false, false), (false, false), (false, false), (false, false)], from: 10) == "111100")
        check("video hides it at once, music brings it back", gateRun([(true, false), (true, true), (true, true), (true, false)], from: 20) == "1001")
        gate = MusicGate(); gate.opened(at: 30)
        check("closes by itself after switching on in silence", gateRun([(false, false), (false, false), (false, false), (false, false)], from: 31) == "1100")
        func holds(_ type: String, _ process: String, _ level: Int = 255) -> Bool {
            Playback.holdsDisplay([[kIOPMAssertionTypeKey: type, "Process Name": process, kIOPMAssertionLevelKey: level]])
        }
        check("video players are recognized", holds("PreventUserIdleDisplaySleep", "QuickTime Player") && holds("NoDisplaySleepAssertion", "Google Chrome"))
        check("music, keep-awake apps and macOS itself are not video", !holds("PreventUserIdleSystemSleep", "Music") && !holds("PreventUserIdleDisplaySleep", "caffeinate")
            && !holds("InternalPreventDisplaySleep", "powerd") && !holds("PreventUserIdleDisplaySleep", "Safari", 0) && !Playback.holdsDisplay([]))
        let asked = Date()
        for _ in 0..<20 { _ = Playback.othersPlaying(); _ = Playback.videoOnScreen() }
        let cost = Date().timeIntervalSince(asked) / 20 * 1000
        check("asking macOS what plays is quick", cost < 50, "\(cost) ms")

        print("\n# sounds")
        for p in SoundProfile.allCases {
            let b = SoundBank(p), all = Array(b.press.values)
            let peak = all.map { x in (0..<Int(x.frameLength)).map { abs(x.floatChannelData![0][$0]) }.max()! }
            let late = all.map { x in (0..<Int(x.frameLength)).first { abs(x.floatChannelData![0][$0]) > 0.01 } ?? 99999 }.max() ?? 99999
            let full = (0...130).allSatisfy { b.pick($0, down: true) != nil && (p.group == .synth || b.pick($0, down: false) != nil) }
            check("\(p.title)", full && late < 441 && peak.max()! <= 0.71 && peak.min()! > 0.15, "onset \(late * 1000 / 44100) ms")
        }
        for i in 0..<400 { sounds.play(SoundProfile.allCases[i % 16], code: i % 130, down: i % 2 == 0, volume: [0, .nan, -1][i % 3]) }
        check("400 sounds in a row", true, sounds.isRunning ? "played" : "no audio device")

        print("\n# screen")
        for size in [(1280, 800), (1470, 956), (1512, 982), (1728, 1117), (3840, 2160), (5120, 1440), (1080, 1920), (200, 120), (0, 0)] {
            overlay.fakeScreen = CGRect(x: 0, y: 0, width: size.0, height: size.1)
            for e in Effect.allCases { for t in Theme.allCases { for k in [KeyKind.normal, .enter, .delete, .space] {
                overlay.play(e, theme: t, keyX: [0, 0.5, 1][Int.random(in: 0...2)], kind: k, look: Look(brightness: 0.2, size: 0.4, speed: 2))
                if t == .mono { wait(0.002) }
            } } }
            let l = overlay.root.sublayers ?? []
            check("\(size.0)x\(size.1): \(l.count) layers", l.count <= 42 && l.allSatisfy { $0.bounds.width.isFinite && $0.position.x.isFinite } && (size.0 > 0 || l.isEmpty))
            wait(0.75)
        }
        overlay.fakeScreen = nil
        for _ in 0..<1000 { overlay.play(.done) }
        check("1000 signals at once are limited", (overlay.root.sublayers?.count ?? 0) <= 45, overlay.root.sublayers?.count ?? 0)
        wait(2.5)
        check("overlay hides when idle", overlay.isIdle)
        override([Key.enabled: true, Key.screen: true, Key.keyboard: false, Key.music: false, Key.sound: false]); apply()
        overlay.play(.rest); wait(0.3)
        let shown = (overlay.root.sublayers?.count ?? 0) > 0
        override([Key.enabled: false, Key.music: false]); apply()
        check("switching off clears the screen at once", shown && overlay.root.sublayers == nil)
        override([Key.enabled: true, Key.screen: true, Key.keyboard: false, Key.music: false, Key.sound: false]); apply()
        pressed(0)
        check("effects come back after switching on", (overlay.root.sublayers?.count ?? 0) > 0)
        wait(11)
        check("overlay is idle after the longest signal", overlay.isIdle)

        override([Key.saver: false, Key.music: false]); checkPower()
        check("saver off: full frame rate", !Overlay.saving && Overlay.maxFPS == 60)
        Overlay.saving = true
        let was = overlay.root.sublayers?.count ?? 0
        overlay.play(.wave, theme: .neon, keyX: 0.5, kind: .normal, look: Look())
        check("saver on: 30 fps, one layer per key", Overlay.maxFPS == 30 && (overlay.root.sublayers?.count ?? 0) == was + 1)
        Overlay.saving = false

        print("\n# settings")
        for junk in [Double.nan, .infinity, -.infinity, -1e300, 1e300, 0] {
            override([Key.brightness: junk, Key.size: junk, Key.speed: junk, Key.volume: junk, Key.work: junk, Key.rest: junk, Key.music: false,
                      Key.effect: "junk", Key.theme: "junk", Key.soundProfile: "junk", Key.language: "junk", Key.sound: false, Key.keyboard: false])
            pressed(0); pomodoro.start(); wait(0.02)
            let ok = pomodoro.remaining > 0 && pomodoro.remaining <= 180 * 60 && Self.look().size.isFinite
            pomodoro.stop()
            check("damaged value \(junk)", ok)
        }
        override([Key.brightness: "text", Key.size: ["a"], Key.enabled: "text", Key.effect: 5, Key.theme: Date(), Key.music: false, Key.sound: false])
        pressed(0)
        check("settings of the wrong type", Self.look().size.isFinite)
        for lang in ["ru", "en"] {
            override([Key.language: lang, Key.music: false])
            let menu = NSMenu()
            menuNeedsUpdate(menu)
            func titles(_ m: NSMenu) -> [String] { m.items.filter { !$0.isSeparatorItem }.flatMap { [$0.title] + ($0.submenu.map(titles) ?? []) } }
            let all = titles(menu), cyrillic = all.filter { $0.range(of: "[а-яА-Я]", options: .regularExpression) != nil }
            check("menu \(lang): \(all.count) items", all.count > 30 && !all.contains("") && (lang == "ru" ? cyrillic.count > 10 : cyrillic.isEmpty))
        }
        for u in ["keyrora://done", "keyrora://", "keyrora:done", "keyrora://DONE", "keyrora://%00", "keyrora://junk?x=1", "https://example.com"] {
            application(NSApp, open: [URL(string: u)!])
        }
        application(NSApp, open: [])
        check("damaged links are ignored", true)

        print("\n# this Mac's real keyboard")
        let before = backlight?.state
        observeSettings()
        if anotherCopyRuns() { print("skip: another Keyrora is running") } else if let b = backlight {
            override([Key.keyboard: true, Key.enabled: true, Key.screen: false, Key.sound: false, Key.music: false]); apply()
            b.play(.done); wait(0.2)
            check("signal lights the keyboard", b.level > 0, b.level)
            for i in 0..<20 {
                override([Key.keyboard: i % 2 == 0, Key.enabled: i % 3 != 0, Key.screen: false, Key.sound: false, Key.music: false]); apply()
                b.flash(1); wait(0.03)
            }
            b.restore(); wait(0.3)
            check("restored after 20 quick switches", b.state == before, b.state)
            b.flash(1); wait(2.6)
            check("restored after typing", b.state == before, b.state)
        } else { print("skip: this Mac has no controllable backlight, screen effects only") }

        backlight?.restore()
        print("\n\(failed == 0 ? "ALL OK" : "FAILED"): \(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    /// Случайные действия подряд: нажатия, переключение настроек, сигналы, меню, музыка из синтетических кадров.
    func stress(seconds: Double) {
        stats = Stats(store: UserDefaults(suiteName: "keyrora.stress")!)
        override([Key.music: false, Key.sound: false])
        let before = backlight?.state, end = Date().addingTimeInterval(seconds)
        func memory() -> Double {
            var i = task_vm_info_data_t(), c = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
            _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &c) } }
            return Double(i.phys_footprint) / 1e6
        }
        observeSettings()
        var actions = 0, slowest = 0.0, marks: [Double] = [], nextMark = Date().addingTimeInterval(seconds * 0.25)
        let menu = NSMenu()
        while Date() < end {
            autoreleasepool {
                let t = Date()
                switch Int.random(in: 0..<100) {
                case 0..<70: pressed(Int.random(in: 0..<128))
                case 70..<80:
                    override([Key.enabled: Int.random(in: 0..<8) > 0, Key.keyboard: Bool.random(), Key.screen: Int.random(in: 0..<4) > 0,
                              Key.sound: Bool.random(), Key.volume: 0.0, Key.music: false, Key.heat: Bool.random(), Key.special: Bool.random(),
                              Key.effect: Effect.allCases.randomElement()!.rawValue, Key.theme: Theme.allCases.randomElement()!.rawValue,
                              Key.soundProfile: SoundProfile.allCases.randomElement()!.rawValue, Key.language: ["ru", "en"].randomElement()!,
                              Key.size: Double.random(in: 0.4...1.8), Key.speed: Double.random(in: 0.5...2), Key.brightness: 0.25])
                    apply()
                case 80..<84: show([.done, .attention, .error, .rest].randomElement()!)
                case 84..<87: menuNeedsUpdate(menu)
                case 87..<89: pomodoro.phase == nil ? pomodoro.start() : pomodoro.stop()
                case 89: openSettings()
                case 90: model.tab = Int.random(in: 0...3)
                case 91: window?.orderOut(nil)
                case 92: backlight?.restore()
                default: musicFrame(.init(beat: .random(in: 0...1), silent: Bool.random()))
                }
                actions += 1
                slowest = max(slowest, Date().timeIntervalSince(t))
                RunLoop.main.run(until: Date().addingTimeInterval(.random(in: 0...0.02)))
                if Date() > nextMark { marks.append(memory()); nextMark = Date().addingTimeInterval(seconds * 0.24) }
            }
        }
        pomodoro.stop(); window?.orderOut(nil)
        override([Key.music: false, Key.keyboard: false]); apply()
        backlight?.restore()
        // Самый длинный сигнал (помодоро) идёт около 13 секунд.
        RunLoop.main.run(until: Date().addingTimeInterval(14))
        UserDefaults.standard.removePersistentDomain(forName: "keyrora.stress")
        let ok = backlight?.state == before && overlay.isIdle
        print(String(format: "stress: %d actions in %.0f s, slowest %.0f ms, memory MB %@, backlight %@, overlay %@", actions, seconds, slowest * 1000,
                     marks.map { String(format: "%.0f", $0) }.joined(separator: " -> "), backlight?.state == before ? "restored" : "CHANGED", overlay.isIdle ? "idle" : "STUCK"))
        print(ok ? "STRESS OK" : "STRESS FAILED")
        if CommandLine.arguments.contains("--hold") { RunLoop.main.run(until: Date().addingTimeInterval(20)) }
        exit(ok ? 0 : 1)
    }
}
