import AppKit

/// Слушает нажатия в режиме «только чтение»: ввод не меняет и не задерживает.
/// Код клавиши нужен лишь для места волны, он нигде не хранится.
final class KeyMonitor {
    var onKey: ((Int) -> Void)?
    var onKeyUp: ((Int) -> Void)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var hasAccess: Bool { CGPreflightListenEventAccess() }
    var isRunning: Bool { tap != nil }

    func requestAccess() { _ = CGRequestListenEventAccess() }

    @discardableResult
    func start() -> Bool {
        if let t = tap {
            if CGEvent.tapIsEnabled(tap: t) { return true }
            CGEvent.tapEnable(tap: t, enable: true)
            if CGEvent.tapIsEnabled(tap: t) { return true }
            stop()   // доступ отозвали во время работы
        }
        guard hasAccess else { return false }
        let callback: CGEventTapCallBack = { _, type, event, ctx in
            let me = Unmanaged<KeyMonitor>.fromOpaque(ctx!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let t = me.tap { CGEvent.tapEnable(tap: t, enable: true) }
            } else if type == .keyDown, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                me.onKey?(Int(event.getIntegerValueField(.keyboardEventKeycode)))
            } else if type == .keyUp {
                me.onKeyUp?(Int(event.getIntegerValueField(.keyboardEventKeycode)))
            }
            return Unmanaged.passUnretained(event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                        options: .listenOnly,
                                        eventsOfInterest: 1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue,
                                        callback: callback,
                                        userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    func stop() {
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        if let t = tap { CFMachPortInvalidate(t) }
        source = nil
        tap = nil
    }
}

enum KeyKind {
    case normal, enter, delete, space

    init(_ code: Int) {
        switch code {
        case 36, 76: self = .enter
        case 51, 117: self = .delete
        case 49: self = .space
        default: self = .normal
        }
    }
}

enum KeyMap {
    /// Ряд клавиши сверху вниз: у каждого ряда своё звучание.
    static let row: [Int: Int] = {
        let rows = [[53, 10, 50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24], [48, 12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42],
                    [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39], [6, 7, 8, 9, 11, 45, 46, 43, 47, 44]]
        return Dictionary(uniqueKeysWithValues: rows.enumerated().flatMap { r, codes in codes.map { ($0, r) } })
    }()

    /// Положение клавиши по горизонтали: 0 слева, 1 справа.
    static let x: [Int: CGFloat] = {
        var m: [Int: CGFloat] = [:]
        let width: CGFloat = 14.5
        func row(_ codes: [Int], from start: CGFloat) {
            for (i, c) in codes.enumerated() { m[c] = (start + CGFloat(i) + 0.5) / width }
        }
        row([53, 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111], from: 0.25)
        row([10, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24, 51], from: 0)
        row([12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42], from: 1.5)
        row([0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39], from: 1.75)
        row([6, 7, 8, 9, 11, 45, 46, 43, 47, 44], from: 2.25)
        m[50] = 0.04; m[48] = 0.05; m[36] = 0.94; m[76] = 0.94; m[117] = 0.96; m[49] = 0.45
        m[123] = 0.86; m[125] = 0.92; m[126] = 0.92; m[124] = 0.98
        return m
    }()
}
