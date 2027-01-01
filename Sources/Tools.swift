import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// Служебные режимы командной строки: проверка, кадры для README, автозапуск.
extension App {
    func runTool() -> Bool {
        setvbuf(stdout, nil, _IONBF, 0)
        let a = CommandLine.arguments
        if a.contains("--selftest") { selfTest(); return true }
        if let v = value("--stress") { stress(seconds: Double(v) ?? 30); return true }
        if let v = value("--login") { model.setLogin(v == "on"); print("login:", model.login, model.loginError ?? ""); exit(0) }
        if let v = value("--menu-icon") {
            // Крупный снимок значков строки меню для проверки.
            let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 360, pixelsHigh: 180, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
            App.iconOn.draw(in: NSRect(x: 0, y: 0, width: 180, height: 180))
            App.iconOff.draw(in: NSRect(x: 180, y: 0, width: 180, height: 180))
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: v))
            exit(0)
        }
        if let v = value("--gif") { recordGif(v); return true }
        if let v = value("--music-test") { musicTest(v); return true }
        if let v = value("--settings-shot") { settingsShot(v); return true }
        return false
    }

    func value(_ flag: String) -> String? {
        let a = CommandLine.arguments
        return a.firstIndex(of: flag).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil }
    }
    func after(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }

    /// Проверка захвата системного звука. Пишет только счётчики.
    private func musicTest(_ path: String) {
        var frames = 0, loud = 0, peak: Float = 0
        music.onFrame = { f in DispatchQueue.main.async { frames += 1; if !f.silent { loud += 1 }; peak = max(peak, f.beat) } }
        var status = "waiting for permission"
        music.start { status = $0 ?? "started" }
        // Разрешение ждём до минуты, после старта слушаем 6 секунд.
        let began = Date()
        var startedAt: Date?
        timers.append(.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [self] _ in
            if status != "waiting for permission", startedAt == nil { startedAt = Date() }
            guard Date().timeIntervalSince(began) > 60 || startedAt.map({ Date().timeIntervalSince($0) > 6 }) == true else { return }
            timers.forEach { $0.invalidate() }
            func finish(_ stopped: Bool) {
                try? "status=\(status) callbacks=\(music.callbacks) frames=\(frames) loud=\(loud) beatPeak=\(peak) stopped=\(stopped)\n".write(toFile: path, atomically: true, encoding: .utf8)
                exit(stopped ? 0 : 1)
            }
            // Остановка во время звука раньше зависала.
            after(3) { finish(false) }
            music.stop { finish(true) }
        })
    }

    /// Замер нагрузки по режимам. Настройки подменяются только в памяти, статистика пишется отдельно.
    func bench() {
        let path = value("--bench") ?? "/dev/stdout", seconds = Double(value("--seconds") ?? "") ?? 10
        let passes = Int(value("--passes") ?? "") ?? 2
        if let f = value("--fps").flatMap(Float.init) { Overlay.fullFPS = f }
        stats = Stats(store: UserDefaults(suiteName: "keyrora.bench")!)
        func mine() -> Double {
            var u = rusage()
            getrusage(RUSAGE_SELF, &u)
            return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
        }
        func system(_ name: String) -> Double {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/bin/ps")
            p.arguments = ["-axo", "time=,comm="]
            p.standardOutput = out
            try? p.run()
            let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let line = text.split(separator: "\n").first { $0.hasSuffix("/" + name) } ?? ""
            return line.split(separator: " ").first.map { $0.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) } } ?? 0
        }
        let off: [String: Any] = [Key.enabled: true, Key.keyboard: false, Key.screen: false, Key.sound: false, Key.music: false,
                                  Key.effect: "wave", Key.heat: true, Key.special: true, Key.volume: 0.05, Key.size: 1.0, Key.speed: 1.0]
        typealias Mode = (name: String, set: [String: Any], typing: Bool, window: Bool)
        let wave: [String: Any] = [Key.screen: true]
        let modes: [Mode] = CommandLine.arguments.contains("--frames") ? [
            ("idle", [:], false, false),
            ("floor: one dot 60 fps", ["benchDot": true], false, false),
            ("floor: one dot, saving", ["benchDot": true, "benchSave": true], false, false),
            ("wave", wave, true, false),
            ("wave, saving", wave.merging(["benchSave": true]) { $1 }, true, false),
        ] : [
            ("idle", [:], false, false),
            ("typing: keyboard flash", [Key.keyboard: true], true, false),
            ("typing: key sound", [Key.sound: true], true, false),
            ("typing: wave", [Key.screen: true], true, false),
            ("typing: sparks", [Key.screen: true, Key.effect: "sparks"], true, false),
            ("typing: glow", [Key.screen: true, Key.effect: "glow"], true, false),
            ("typing: flash+wave+sound", [Key.keyboard: true, Key.screen: true, Key.sound: true], true, false),
            ("music: keyboard pulse", [Key.music: true, Key.keyboard: true], false, false),
            ("music + typing, all on", [Key.music: true, Key.keyboard: true, Key.screen: true, Key.sound: true], true, false),
            ("settings window open, idle", [:], false, true),
            ("settings window + typing all", [Key.keyboard: true, Key.screen: true, Key.sound: true], true, true),
        ]
        var lines = [String(format: "startup: %.2f s of CPU time in the first 5 s", 0.0)]
        let word = [40, 14, 16, 13, 0, 9, 14, 49, 1, 31, 45, 2, 36, 51]
        var typer: Timer?
        // С --quiet 13 отрезок засчитывается, только если до и после него WindowServer брал меньше 13%.
        let quiet = Double(value("--quiet") ?? "") ?? .infinity, deadline = Date().addingTimeInterval(Double(value("--limit") ?? "") ?? 3600)
        var thrown = 0
        func calm(_ done: @escaping (Bool) -> Void) {
            guard quiet.isFinite else { return done(true) }
            typer?.invalidate()
            overlay.clear()
            after(0.4) {
                let a = system("WindowServer"), t = Date()
                self.after(1.2) { done((system("WindowServer") - a) / Date().timeIntervalSince(t) * 100 < quiet) }
            }
        }
        func run(_ i: Int) {
            calm { [self] ok in
                if ok || Date() > deadline { measure(i) } else { thrown += 1; after(2) { run(i) } }
            }
        }
        func measure(_ i: Int) {
            guard i < modes.count * passes, Date() < deadline else {
                lines.append("rejected \(thrown), finished \(i) of \(modes.count * passes)")
                try? (lines.joined(separator: "\n") + "\n").write(toFile: path, atomically: true, encoding: .utf8)
                UserDefaults.standard.removePersistentDomain(forName: "keyrora.bench")
                return NSApp.terminate(nil)
            }
            let m = modes[i % modes.count]
            // Без удаления повторная установка домена роняет программу.
            UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            UserDefaults.standard.setVolatileDomain(off.merging(m.set) { $1 }, forName: UserDefaults.argumentDomain)
            apply()
            Overlay.saving = m.set["benchSave"] != nil
            overlay.clear()
            overlay.dot(m.set["benchDot"] != nil)
            if m.window { openSettings() } else { window?.orderOut(nil) }
            var n = 0
            typer?.invalidate()
            if m.typing {
                // 7 нажатий в секунду, около 84 слов в минуту.
                typer = Timer(timeInterval: 1 / 7.0, repeats: true) { [self] _ in
                    let c = word[n % word.count]
                    n += 1
                    pressed(c)
                    if Prefs.on(Key.sound) { after(0.07) { self.sounds.play(Prefs.soundProfile, code: c, down: false, volume: 0.05) } }
                }
                RunLoop.main.add(typer!, forMode: .common)
            }
            // Две секунды на переход между режимами в замер не входят.
            after(2) { [self] in
                let ws = system("WindowServer"), ca = system("coreaudiod"), cb = system("corebrightnessd"), t = Date(), f = musicFrames, q = quietFrames, c = mine()
                after(seconds) { [self] in
                    let own = mine() - c, dt = Date().timeIntervalSince(t)
                    let line = String(format: "%d | %@ | app %.2f%% | WindowServer %.1f%% | coreaudiod %.1f%% | corebrightnessd %.1f%% | frames %d quiet %d",
                                      i / modes.count + 1, m.name, own / dt * 100, (system("WindowServer") - ws) / dt * 100,
                                      (system("coreaudiod") - ca) / dt * 100, (system("corebrightnessd") - cb) / dt * 100, musicFrames - f, quietFrames - q)
                    calm { ok in
                        guard ok || Date() > deadline else { thrown += 1; self.after(2) { run(i) }; return }
                        lines.append(line)
                        try? lines.joined(separator: "\n").write(toFile: path + ".progress", atomically: true, encoding: .utf8)
                        run(i + 1)
                    }
                }
            }
        }
        after(5) { lines[0] = String(format: "startup: %.2f s of CPU time in the first 5 s", mine()); run(0) }
    }

    private func recordGif(_ path: String) {
        let word: [Int] = [40, 14, 16, 13, 0, 9, 14, 49, 1, 31, 45, 2, 36]
        var frames: [CGImage] = []
        for (n, e) in Effect.allCases.enumerated() {
            for (i, c) in word.enumerated() {
                after(0.2 + Double(n) * 2.9 + Double(i) * 0.15) { [self] in
                    overlay.play(e, theme: [.neon, .sunset, .ocean][n], keyX: KeyMap.x[c]!, kind: KeyKind(c), look: Look())
                }
            }
        }
        let t = Timer(timeInterval: 1 / 16.0, repeats: true) { [self] _ in
            if let f = overlay.frame(width: 640) { frames.append(f) }
        }
        RunLoop.main.add(t, forMode: .common)
        after(9.2) {
            t.invalidate()
            let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.gif.identifier as CFString, frames.count, nil)!
            CGImageDestinationSetProperties(out, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for f in frames { CGImageDestinationAddImage(out, f, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / 16.0]] as CFDictionary) }
            print("gif:", CGImageDestinationFinalize(out), frames.count, "frames")
            exit(0)
        }
    }

    /// Снимок собственного окна настроек.
    private func settingsShot(_ path: String) {
        model.tab = Int(value("--tab") ?? "") ?? 0
        model.hasBacklight = backlight != nil
        model.listening = !CommandLine.arguments.contains("--no-access")
        let v = NSHostingView(rootView: SettingsView(model: model))
        let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
        w.contentView = v
        w.center()
        w.orderFrontRegardless()
        after(1) {
            func find(_ x: NSView) -> NSSegmentedControl? { x as? NSSegmentedControl ?? x.subviews.lazy.compactMap(find).first }
            if let c = find(v) { print("tabs:", (0..<c.segmentCount).map { c.label(forSegment: $0) ?? "-" }, c.convert(c.bounds, to: nil)) } else { print("tabs: not found") }
            let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            exit(0)
        }
    }
}
