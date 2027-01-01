import AppKit
import IOKit.ps
import SwiftUI

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let keys = KeyMonitor(), backlight = Backlight(), overlay = Overlay()
    let music = MusicListener(), pomodoro = Pomodoro(), model = Model()
    lazy var sounds = Sounds()
    var stats = Stats()
    let benching = CommandLine.arguments.contains("--bench")
    var musicFrames = 0, quietFrames = 0
    private var heat = Heat()
    private var item: NSStatusItem!
    var window: NSWindow?
    private var signals: [DispatchSourceSignal] = []
    var timers: [Timer] = []
    private var keyboardOn = false, screenOn = false, musicOn = false
    private var quietSince: Date?

    private var enabled: Bool { Prefs.on(Key.enabled) }

    func applicationDidFinishLaunching(_ n: Notification) {
        Prefs.registerDefaults()
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: s, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume()
            signals.append(src)
        }
        if runTool() { return }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        model.hasBacklight = backlight != nil
        model.requestAccess = { [weak self] in self?.openAccess() }
        model.test = { [weak self] in self?.show($0) }
        model.resetStats = { [weak self] in self?.stats.reset(); self?.refreshStats() }
        model.preview = { [weak self] in self?.sounds.preview(Prefs.soundProfile, volume: Prefs.number(Key.volume)) }
        pomodoro.onTick = { [weak self] in self?.updateIcon() }
        pomodoro.onChange = { [weak self] _ in
            self?.show(.rest)
            if self?.enabled == true { NSSound(named: "Glass")?.play() }
        }
        music.onFrame = { [weak self] f in DispatchQueue.main.async { self?.musicFrame(f) } }
        music.pauseOnVideo = { [weak self] in self?.benching != true && Prefs.on(Key.musicPause) }
        keys.onKey = { [weak self] in self?.pressed($0) }
        keys.onKeyUp = { [weak self] code in
            guard let self, enabled, Prefs.on(Key.sound), Prefs.on(Key.release) else { return }
            sounds.play(Prefs.soundProfile, code: code, down: false, volume: Prefs.number(Key.volume))
        }

        // Запрос добавляет Keyrora в список «Мониторинг ввода», иначе включать там нечего.
        if !benching, !keys.start() { keys.requestAccess() }
        timers.append(.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() })
        timers.append(.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.stats.save(); self?.checkPower() })
        observeSettings()
        poll()
        apply()
        if benching { bench(); return }
        if !Prefs.on(Key.welcomed) {
            Prefs.store.set(true, forKey: Key.welcomed)
            openSettings()
        }
    }

    func applicationWillTerminate(_ n: Notification) {
        backlight?.restore()
        stats.save()
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return false }

    /// keyrora://done, keyrora://attention, keyrora://error
    func application(_ a: NSApplication, open urls: [URL]) {
        guard Prefs.on(Key.signals), enabled else { return }
        if let s = urls.first?.host.flatMap(Signal.init(rawValue:)) { show(s) }
    }

    // MARK: события

    func pressed(_ code: Int) {
        let now = ProcessInfo.processInfo.systemUptime
        stats.press(at: now)
        guard enabled else { return }
        let h = Prefs.on(Key.heat) ? heat.press(at: now) : 0.6
        let x = KeyMap.x[code] ?? 0.5
        if Prefs.on(Key.keyboard) { backlight?.flash(Prefs.on(Key.heat) ? 0.35 + 0.65 * h : 1) }
        if Prefs.on(Key.screen) {
            var look = Self.look()
            look.size *= 0.7 + 0.5 * h
            look.brightness *= 0.7 + 0.3 * h
            overlay.play(Prefs.effect, theme: Prefs.theme, keyX: x, kind: Prefs.on(Key.special) ? KeyKind(code) : .normal, look: look)
        }
        if Prefs.on(Key.sound) { sounds.play(Prefs.soundProfile, code: code, down: true, volume: Prefs.number(Key.volume)) }
    }

    static func look() -> Look {
        Look(brightness: Prefs.number(Key.brightness), size: Prefs.number(Key.size), speed: max(0.25, Prefs.number(Key.speed)))
    }

    func show(_ s: Signal) {
        guard enabled else { return }
        if Prefs.on(Key.keyboard) { backlight?.play(s) }
        if Prefs.on(Key.screen) { overlay.play(s) }
    }

    func musicFrame(_ f: BeatDetector.Frame) {
        guard musicOn else { return }
        musicFrames += 1
        // В тишине отпускаем подсветку: через полсекунды вернётся обычная яркость.
        if f.silent { quietFrames += 1 } else { quietSince = nil }
        if f.silent, quietSince == nil { quietSince = Date() }
        if let q = quietSince, Date().timeIntervalSince(q) > 1 { return }
        backlight?.music(f.beat)
    }

    // MARK: состояние

    /// Только асинхронно: подсветка сама пишет в настройки со своей очереди, и синхронный
    /// ответ на это уведомление приводил к взаимной блокировке.
    func observeSettings() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { [weak self] _ in
            DispatchQueue.main.async { self?.apply() }
        }
    }

    /// От батареи и в режиме энергосбережения рисуем экономнее.
    func checkPower() {
        guard !benching else { return }
        let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue()
        let source = info.flatMap { IOPSGetProvidingPowerSourceType($0)?.takeUnretainedValue() as String? }
        Overlay.saving = Prefs.on(Key.saver) && (source == kIOPMBatteryPowerKey || ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    /// Приводит работу в соответствие с настройками. Можно вызывать сколько угодно раз.
    func apply() {
        let kb = enabled && Prefs.on(Key.keyboard)
        let turnedOff = keyboardOn && !kb
        keyboardOn = kb
        if turnedOff { backlight?.restore() }
        let screen = enabled && Prefs.on(Key.screen)
        if screenOn && !screen { overlay.clear() }
        screenOn = screen
        checkPower()
        if enabled, Prefs.on(Key.sound) { sounds.prepare(Prefs.soundProfile) }
        // Музыка видна только на подсветке: без неё слушать звук незачем.
        let m = kb && backlight != nil && Prefs.on(Key.music)
        if m != musicOn {
            musicOn = m
            model.musicError = nil
            if m {
                music.start { [weak self] error in
                    self?.model.musicError = error
                    if error != nil { Prefs.store.set(false, forKey: Key.music) }
                }
            } else {
                music.stop()
            }
        }
        updateIcon()
    }

    private func poll() {
        if !benching { keys.start() }
        if model.listening != keys.isRunning { model.listening = keys.isRunning; updateIcon() }
        if window?.isVisible == true { refreshStats() }
    }

    private func refreshStats() { model.today = stats.today; model.week = stats.week; model.best = stats.best }

    private func updateIcon() {
        guard let b = item?.button else { return }
        let on = enabled && keys.isRunning
        b.image = on ? Self.iconOn : Self.iconOff
        b.appearsDisabled = !on
        b.imagePosition = .imageLeading
        b.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        b.title = pomodoro.phase.map { " " + ($0 == .rest ? "☕︎ " : "") + pomodoro.label } ?? ""
    }

    /// Значок строки меню: клавиша K, как на логотипе. Включено: залита, выключено: контур.
    static let iconOn = keyIcon(filled: true), iconOff = keyIcon(filled: false)
    static func keyIcon(filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let key = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5), xRadius: 4, yRadius: 4)
            key.lineWidth = 1.3
            NSColor.black.set()
            key.stroke()
            if filled { key.fill() }
            let k = NSBezierPath()
            k.move(to: NSPoint(x: 6.6, y: 5.4)); k.line(to: NSPoint(x: 6.6, y: 12.6))
            k.move(to: NSPoint(x: 6.8, y: 8.0)); k.line(to: NSPoint(x: 11.6, y: 12.6))
            k.move(to: NSPoint(x: 8.5, y: 9.5)); k.line(to: NSPoint(x: 11.8, y: 5.4))
            k.lineWidth = 1.7
            k.lineCapStyle = .round
            if filled { NSGraphicsContext.current?.compositingOperation = .destinationOut }
            k.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Keyrora"
        return image
    }

    // MARK: меню

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ m: NSMenu, _ title: String, _ sel: Selector?, on: Bool = false, value: Any? = nil, key: String = "") {
            let i = m.addItem(withTitle: title, action: sel, keyEquivalent: key)
            i.target = self
            i.state = on ? .on : .off
            i.representedObject = value
        }
        func toggle(_ title: String, _ k: String) { add(menu, title, #selector(flip), on: Prefs.on(k), value: k) }
        if !keys.isRunning {
            add(menu, L("⚠️ Разрешить доступ к нажатиям…", "⚠️ Allow access to key presses…"), #selector(openAccess))
            menu.addItem(.separator())
        }
        toggle(L("Включено", "Enabled"), Key.enabled)
        menu.addItem(.separator())
        let effects = NSMenu(), themes = NSMenu()
        for e in Effect.allCases { add(effects, e.title, #selector(pick), on: e == Prefs.effect, value: [Key.effect, e.rawValue]) }
        for t in Theme.allCases { add(themes, t.title, #selector(pick), on: t == Prefs.theme, value: [Key.theme, t.rawValue]) }
        menu.addItem(withTitle: L("Вид", "Effect"), action: nil, keyEquivalent: "").submenu = effects
        menu.addItem(withTitle: L("Цвета", "Colors"), action: nil, keyEquivalent: "").submenu = themes
        if backlight != nil, Prefs.on(Key.keyboard) { toggle(L("Пульс под музыку", "Pulse to music"), Key.music) }
        let switches = NSMenu(), current = Prefs.on(Key.sound) ? Prefs.soundProfile.rawValue : ""
        add(switches, L("Выключен", "Off"), #selector(pickSound), on: current.isEmpty, value: "")
        for g in SoundProfile.Group.allCases {
            switches.addItem(.sectionHeader(title: g.title))
            for p in g.profiles { add(switches, p.title, #selector(pickSound), on: current == p.rawValue, value: p.rawValue) }
        }
        menu.addItem(withTitle: L("Звук клавиш", "Key sounds"), action: nil, keyEquivalent: "").submenu = switches
        menu.addItem(.separator())
        add(menu, pomodoro.phase == nil ? L("Начать помодоро", "Start Pomodoro") : L("Остановить помодоро", "Stop Pomodoro"), #selector(togglePomodoro))
        add(menu, L("Нажатий сегодня: \(stats.today.formatted())", "Keys today: \(stats.today.formatted())"), nil)
        menu.addItem(.separator())
        add(menu, L("Настройки…", "Settings…"), #selector(openSettings), key: ",")
        add(menu, L("Выйти", "Quit"), #selector(quit), key: "q")
    }

    @objc private func flip(_ i: NSMenuItem) {
        guard let k = i.representedObject as? String else { return }
        Prefs.store.set(!Prefs.on(k), forKey: k)
    }
    @objc private func pick(_ i: NSMenuItem) {
        guard let v = i.representedObject as? [String] else { return }
        Prefs.store.set(v[1], forKey: v[0])
    }
    @objc private func pickSound(_ i: NSMenuItem) {
        guard let v = i.representedObject as? String else { return }
        if !v.isEmpty { Prefs.store.set(v, forKey: Key.soundProfile) }
        Prefs.store.set(!v.isEmpty, forKey: Key.sound)
        if !v.isEmpty { model.preview() }
    }
    @objc private func togglePomodoro() { pomodoro.phase == nil ? pomodoro.start() : pomodoro.stop() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func openAccess() {
        keys.requestAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }
    @objc func openSettings() {
        refreshStats()
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "Keyrora"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
