import Foundation

/// Язык из настроек, а если не выбран, то язык системы.
var isRussian: Bool {
    switch UserDefaults.standard.string(forKey: Key.language) {
    case "ru": return true
    case "en": return false
    default: return Locale.preferredLanguages.first?.hasPrefix("ru") ?? false
    }
}
func L(_ ru: String, _ en: String) -> String { isRussian ? ru : en }

enum Key {
    static let enabled = "enabled", keyboard = "keyboard", screen = "screen"
    static let effect = "effect", theme = "theme"
    static let brightness = "brightness", size = "size", speed = "speed"
    static let heat = "heat", special = "special"
    static let sound = "sound", soundProfile = "soundProfile", release = "releaseSound", volume = "volume"
    static let music = "music", musicPause = "musicPauseForVideo", signals = "signals"
    static let work = "workMinutes", rest = "restMinutes"
    static let welcomed = "welcomed", language = "language", saver = "batterySaver"
}

enum Prefs {
    static let store = UserDefaults.standard

    static func registerDefaults() {
        store.register(defaults: [
            Key.enabled: true, Key.keyboard: true, Key.screen: true,
            Key.effect: Effect.wave.rawValue, Key.theme: Theme.neon.rawValue,
            Key.brightness: 1.0, Key.size: 1.0, Key.speed: 1.0,
            Key.heat: true, Key.special: true, Key.saver: true,
            Key.sound: false, Key.soundProfile: SoundProfile.holypanda.rawValue, Key.release: true, Key.volume: 0.5,
            Key.music: false, Key.musicPause: true, Key.signals: true, Key.work: 25, Key.rest: 5,
        ])
    }

    static func on(_ k: String) -> Bool { store.bool(forKey: k) }
    /// Границы нужны не только ползункам: испорченный файл настроек не должен ронять программу.
    static let limits: [String: ClosedRange<Double>] = [
        Key.brightness: 0.2...1, Key.size: 0.4...1.8, Key.speed: 0.5...2, Key.volume: 0...1, Key.work: 1...180, Key.rest: 1...60,
    ]
    static func number(_ k: String) -> Double {
        let v = store.double(forKey: k), r = limits[k] ?? 0...1
        return v.isFinite ? min(r.upperBound, max(r.lowerBound, v)) : 1
    }
    static var effect: Effect { Effect(rawValue: store.string(forKey: Key.effect) ?? "") ?? .wave }
    static var theme: Theme { Theme(rawValue: store.string(forKey: Key.theme) ?? "") ?? .neon }
    static var soundProfile: SoundProfile { SoundProfile(rawValue: store.string(forKey: Key.soundProfile) ?? "") ?? .holypanda }
}

/// Короткие сигналы: от других программ (keyrora://done) и от таймера.
enum Signal: String {
    case done, attention, error, rest

    /// Шаги подсветки: яркость, затухание в мс, пауза в секундах.
    var steps: [(level: Float, fade: Int32, hold: Double)] {
        switch self {
        case .done: return Array(repeating: [(1, 250, 0.35), (0, 350, 0.4)], count: 2).flatMap { $0 }
        case .attention: return Array(repeating: [(1, 0, 0.15), (0, 80, 0.2)], count: 3).flatMap { $0 }
        case .error: return [(1, 0, 0.6), (0, 100, 0.25), (1, 0, 0.6), (0, 300, 0.4)]
        case .rest: return Array(repeating: [(1, 1400, 1.5), (0.05, 1800, 1.9)], count: 3).flatMap { $0 }
        }
    }
}
