import Foundation

/// Подсветка клавиатуры. Пока идут эффекты, яркостью управляем сами;
/// после паузы возвращаем всё, как было (включая автояркость).
/// Приоритет: сигналы, затем музыка, затем вспышки от нажатий.
final class Backlight {
    private struct Saved { var brightness: Float; var auto: Bool }

    private let q = DispatchQueue(label: "keyrora.backlight", qos: .userInteractive)
    private let client: KBClient
    private let id: UInt64
    private var saved: Saved?
    private var active = false
    private var generation = 0
    private var signalUntil = Date.distantPast
    private var musicUntil = Date.distantPast
    private var releasedAt = Date.distantPast
    private let store: UserDefaults
    private var lastSet: Float?

    /// API закрытый и может измениться в новой macOS, поэтому сверяем и имена методов, и их типы.
    static func apiProblems() -> [String] {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        let expected = ["copyKeyboardBacklightIDs": "@@:", "isKeyboardBuiltIn:": "B@:Q", "brightnessForKeyboard:": "f@:Q",
                        "isAutoBrightnessEnabledForKeyboard:": "B@:Q",
                        "enableAutoBrightness:forKeyboard:": "B@:BQ", "setBrightness:forKeyboard:": "B@:fQ",
                        "setBrightness:fadeSpeed:commit:forKeyboard:": "B@:fiBQ"]
        guard let cls = NSClassFromString("KeyboardBrightnessClient") else { return ["no KeyboardBrightnessClient class"] }
        return expected.sorted { $0.key < $1.key }.compactMap { name, types in
            guard let m = class_getInstanceMethod(cls, NSSelectorFromString(name)), let t = method_getTypeEncoding(m) else { return "missing \(name)" }
            let found = String(cString: t).filter { !$0.isNumber }
            return found == types ? nil : "\(name) is \(found), expected \(types)"
        }
    }

    static func systemClient() -> KBClient? {
        guard apiProblems().isEmpty, let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return unsafeBitCast(cls.init(), to: KBClient.self)
    }

    init?(client: KBClient? = Backlight.systemClient(), store: UserDefaults = .standard) {
        guard let c = client,
              let k = (c.copyKeyboardBacklightIDs() ?? []).map(\.uint64Value).first(where: { c.isBuiltIn($0) }) else { return nil }
        self.client = c
        self.store = store
        id = k
        // Прошлый запуск оборвался, не вернув настройки? Возвращаем сейчас.
        if let d = store.dictionary(forKey: "takeover"),
           let b = d["brightness"] as? Double, (0...1).contains(b), let a = d["auto"] as? Bool {
            saved = Saved(brightness: Float(b), auto: a)
            active = true
            release()
        }
        store.removeObject(forKey: "takeover")
    }

    /// Только для диагностики: этого метода на старых macOS может не быть.
    var level: Float {
        (client as AnyObject).responds(to: NSSelectorFromString("backlightLevelForKeyboard:")) ? client.level(id) : client.brightness(id)
    }
    var state: String { "brightness=\(client.brightness(id)) auto=\(client.isAuto(id))" }

    func flash(_ peak: Double) {
        q.async { [self] in
            guard Date() > signalUntil, Date() > musicUntil else { return }
            takeOver()
            guard active else { return }
            let g = next(), floor = (saved?.brightness ?? 0) * 0.2
            set(max(Float(peak), floor + 0.15), 0)
            q.asyncAfter(deadline: .now() + 0.07) { [self] in
                if g == generation, active { set(floor, 350) }
            }
            releaseLater(g)
        }
    }

    func music(_ level: Float) {
        q.async { [self] in
            guard Date() > signalUntil else { return }
            takeOver()
            guard active else { return }
            musicUntil = Date().addingTimeInterval(0.5)
            set(level, 30)
            releaseLater(next())
        }
    }

    func play(_ signal: Signal) {
        q.async { [self] in
            takeOver()
            guard active else { return }
            let g = next()
            var t = 0.0
            for s in signal.steps {
                q.asyncAfter(deadline: .now() + t) { [self] in
                    if g == generation, active { set(s.level, s.fade) }
                }
                t += s.hold
            }
            signalUntil = Date().addingTimeInterval(t)
            q.asyncAfter(deadline: .now() + t + 0.05) { [self] in if g == generation { release() } }
        }
    }

    /// Синхронно вернуть настройки: при выключении эффекта и выходе.
    func restore() { q.sync { _ = next(); signalUntil = .distantPast; musicUntil = .distantPast; release() } }

    private func next() -> Int { generation += 1; return generation }
    private func set(_ level: Float, _ ms: Int32) {
        let v = level.isFinite ? min(1, max(0, level)) : 0
        lastSet = v
        _ = client.fade(v, ms: ms, commit: false, id)
    }
    private func releaseLater(_ g: Int) {
        q.asyncAfter(deadline: .now() + 2) { [self] in if g == generation { release() } }
    }

    private func takeOver() {
        guard !active else { return }
        // Сразу после возврата автояркость ещё плывёт, поэтому какое-то время берём прежний снимок.
        if saved == nil || Date().timeIntervalSince(releasedAt) > (saved!.auto ? 6 : 0.7) {
            let b = client.brightness(id)
            guard b >= 0 else { return }   // клавиатура пропала
            saved = Saved(brightness: min(1, b), auto: client.isAuto(id))
        }
        store.set(["brightness": Double(saved!.brightness), "auto": saved!.auto], forKey: "takeover")
        if saved!.auto { _ = client.setAuto(false, id) }
        active = true
    }

    private func release() {
        guard active, let s = saved else { return }
        // Яркость не та, что ставили мы? Значит, её поменял человек, не затираем.
        let now = client.brightness(id)
        if let mine = lastSet, now >= 0, abs(now - mine) > 0.02 { saved!.brightness = now } else { _ = client.setBrightness(s.brightness, id) }
        lastSet = nil
        if s.auto { _ = client.setAuto(true, id) }
        active = false
        releasedAt = Date()
        store.removeObject(forKey: "takeover")
    }
}
