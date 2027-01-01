import Foundation

/// «Разогрев»: растёт от частых нажатий, остывает в паузе. 0 холодно, 1 горячо.
struct Heat {
    private var value = 0.0
    private var last = 0.0

    mutating func press(at t: Double) -> Double {
        value = min(1, current(at: t) + 0.1)
        last = t
        return value
    }
    func current(at t: Double) -> Double { value * exp(-max(0, t - last) / 1.5) }
}

/// Только счётчики по дням. Какие клавиши нажаты, не записывается.
final class Stats {
    private(set) var days: [String: Int]
    private(set) var best: Int
    private var recent: [Double] = []
    private var dirty = false
    private let store: UserDefaults
    private var dayStamp = "", dayCheckedAt = -1000.0

    init(store: UserDefaults = .standard) {
        self.store = store
        days = store.dictionary(forKey: "statsDays") as? [String: Int] ?? [:]
        best = store.integer(forKey: "statsBest")
    }

    func press(at t: Double) {
        if t - dayCheckedAt > 5 { dayStamp = Self.stamp(Date()); dayCheckedAt = t }
        days[dayStamp, default: 0] += 1
        recent.append(t)
        recent.removeAll { t - $0 > 15 }
        best = max(best, wordsPerMinute(at: t))
        dirty = true
    }

    /// Скорость за последние 15 секунд, слово = 5 нажатий.
    func wordsPerMinute(at t: Double) -> Int {
        let n = recent.filter { t - $0 <= 15 }.count
        return n < 20 ? 0 : Int(Double(n) * 4 / 5)
    }

    var today: Int { days[Self.stamp(Date())] ?? 0 }
    var week: Int {
        (0..<7).reduce(0) { $0 + (days[Self.stamp(Calendar.current.date(byAdding: .day, value: -$1, to: Date())!)] ?? 0) }
    }

    func reset() { days = [:]; best = 0; recent = []; dirty = true; save() }

    func save() {
        guard dirty else { return }
        dirty = false
        if days.count > 366 { days = Dictionary(uniqueKeysWithValues: days.sorted { $0.key > $1.key }.prefix(366).map { ($0.key, $0.value) }) }
        store.set(days, forKey: "statsDays")
        store.set(best, forKey: "statsBest")
    }

    static func stamp(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}

/// Помодоро: работа и отдых чередуются, пока не остановишь.
final class Pomodoro {
    enum Phase { case work, rest }
    private(set) var phase: Phase?
    private var ends = Date()
    private var timer: Timer?
    var onTick: (() -> Void)?
    var onChange: ((Phase) -> Void)?

    var remaining: Int { phase == nil ? 0 : max(0, Int(ends.timeIntervalSinceNow.rounded(.up))) }
    var label: String { String(format: "%d:%02d", remaining / 60, remaining % 60) }

    func start() {
        begin(.work)
        timer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func stop() { timer?.invalidate(); timer = nil; phase = nil; onTick?() }

    private func begin(_ p: Phase) {
        phase = p
        ends = Date().addingTimeInterval(Prefs.number(p == .work ? Key.work : Key.rest) * 60)
        onTick?()
    }
    private func tick() {
        if remaining == 0, let p = phase {
            begin(p == .work ? .rest : .work)
            onChange?(phase!)
        } else { onTick?() }
    }
}
