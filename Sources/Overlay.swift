import AppKit

enum Effect: String, CaseIterable {
    case wave, sparks, glow
    var title: String {
        switch self {
        case .wave: return L("Волна", "Wave")
        case .sparks: return L("Искры", "Sparks")
        case .glow: return L("Сияние", "Glow")
        }
    }
}

enum Theme: String, CaseIterable {
    case neon, ocean, sunset, mono
    var title: String {
        switch self {
        case .neon: return L("Неон", "Neon")
        case .ocean: return L("Океан", "Ocean")
        case .sunset: return L("Закат", "Sunset")
        case .mono: return L("Белый", "White")
        }
    }

    /// Цвет зависит от места клавиши, поэтому клавиатура читается как градиент.
    func color(_ x: CGFloat) -> NSColor {
        switch self {
        case .neon: return NSColor(hue: x * 0.88, saturation: 0.85, brightness: 1, alpha: 1)
        case .ocean: return NSColor(hue: 0.45 + x * 0.2, saturation: 0.8, brightness: 1, alpha: 1)
        case .sunset: return NSColor(hue: (0.86 + x * 0.26).truncatingRemainder(dividingBy: 1),
                                     saturation: 0.8, brightness: 1, alpha: 1)
        case .mono: return NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        }
    }
}

struct Look {
    var brightness: CGFloat = 1, size: CGFloat = 1, speed: Double = 1
}

/// Прозрачное окно поверх всего: клики проходят насквозь, фокус не забирает.
final class Overlay {
    private let panel: NSPanel
    private var live = 0
    private let maxLive = 40
    /// Предел частоты кадров: на экранах 120 Гц без него WindowServer делает вдвое больше работы.
    /// Замер: даже одна точка стоит WindowServer 19-25% ядра на 60 кадрах и 12-15% на 30.
    /// Площадь и способ рисования почти не влияют, важны частота кадров и число слоёв.
    static var maxFPS: Float { saving ? 30 : fullFPS }
    static var fullFPS: Float = 60
    /// Экономный режим: 30 кадров и один слой на нажатие вместо двух.
    static var saving = false
    private static func limit(_ a: CAAnimation) {
        a.preferredFrameRateRange = CAFrameRateRange(minimum: min(30, maxFPS), maximum: maxFPS, preferred: maxFPS)
        (a as? CAAnimationGroup)?.animations?.forEach(limit)
    }
    var root: CALayer { panel.contentView!.layer! }
    var isIdle: Bool { live == 0 && !panel.isVisible }

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSView()
        panel.contentView!.wantsLayer = true
    }

    /// Для тестов: размер экрана, которого у этого мака нет.
    var fakeScreen: CGRect?

    private func prepare() -> CGSize? {
        guard let frame = fakeScreen ?? NSScreen.main?.frame, frame.width > 0, frame.height > 0 else { return nil }
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        if !panel.isVisible { panel.orderFrontRegardless() }
        return frame.size
    }

    // MARK: нажатия

    func play(_ effect: Effect, theme: Theme, keyX: CGFloat, kind: KeyKind, look: Look) {
        guard live < maxLive, let size = prepare() else { return }
        // Клавиатура чуть уже экрана, поэтому отступаем от краёв.
        let p = CGPoint(x: size.width * (0.06 + 0.88 * keyX), y: 0)
        let c = theme.color(keyX), w = size.width * look.size

        switch kind {
        case .enter:
            let mid = CGPoint(x: size.width / 2, y: 0)
            ring(at: mid, c, radius: w * 0.75, time: 1.3, look)
            glow(at: mid, c, radius: w * 0.35, time: 0.8, opacity: 0.6, look)
            return
        case .delete:
            glow(at: p, .systemRed, radius: w * 0.13, time: 0.45, opacity: 0.9, look)
            return
        case .space:
            glow(at: CGPoint(x: size.width / 2, y: 0), c, radius: w * 0.42, time: 0.7, opacity: 0.8, look, flat: 0.22)
            return
        case .normal: break
        }
        switch effect {
        case .wave:
            if !Self.saving { glow(at: p, c, radius: w * 0.10, time: 0.5, opacity: 0.55, look) }
            ring(at: p, c, radius: w * 0.34, time: 0.95, look)
        case .sparks:
            glow(at: p, c, radius: w * 0.07, time: 0.4, opacity: 0.6, look)
            sparks(at: p, c, height: size.height * 0.38 * look.size, look)
        case .glow:
            glow(at: p, c, radius: w * 0.20, time: 0.9, opacity: 0.7, look)
        }
    }

    func play(_ signal: Signal) {
        guard live < maxLive, let size = prepare() else { return }
        let c: NSColor
        switch signal {
        case .done: c = .systemGreen
        case .attention: c = .systemOrange
        case .error: c = .systemRed
        case .rest: c = .systemTeal
        }
        var t = 0.0
        for s in signal.steps {
            if s.level > 0.5 {
                glow(at: CGPoint(x: size.width / 2, y: 0), c, radius: size.width * 0.62,
                     time: max(0.6, s.hold * 1.8), opacity: 0.9, Look(), flat: 0.35, delay: t, pulse: true)
            }
            t += s.hold
        }
    }

    // MARK: слои

    /// Самая дешёвая анимация: точка 20x20. Показывает нижний предел нагрузки.
    func dot(_ on: Bool) {
        root.sublayers?.filter { $0.name == "dot" }.forEach { $0.removeFromSuperlayer() }
        guard on, prepare() != nil else { return }
        let l = CALayer()
        l.name = "dot"
        l.backgroundColor = NSColor.systemTeal.cgColor
        l.frame = CGRect(x: 300, y: 20, width: 20, height: 20)
        let a = anim("position.x", 300, 900)
        a.duration = 2; a.autoreverses = true; a.repeatCount = .infinity
        Self.limit(a)
        l.add(a, forKey: nil)
        root.addSublayer(l)
    }

    private func radial(at p: CGPoint, radius: CGFloat, flat: CGFloat = 1, _ stops: [(CGFloat, CGColor)]) -> CAGradientLayer {
        let l = CAGradientLayer()
        l.type = .radial
        l.startPoint = CGPoint(x: 0.5, y: 0.5)
        l.endPoint = CGPoint(x: 1, y: 1)
        l.locations = stops.map { NSNumber(value: Double($0.0)) }
        l.colors = stops.map(\.1)
        l.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2 * flat)
        l.position = p
        return l
    }

    private func ring(at p: CGPoint, _ c: NSColor, radius: CGFloat, time: Double, _ look: Look) {
        func a(_ v: CGFloat) -> CGColor { c.withAlphaComponent(v).cgColor }
        let l = radial(at: p, radius: radius,
                       [(0, a(0)), (0.62, a(0)), (0.84, a(0.22)), (0.93, a(0.85)), (1, a(0))])
        run(l, time / look.speed, [anim("transform.scale", 0.04, 1), anim("opacity", 0.95 * look.brightness, 0)])
    }

    private func glow(at p: CGPoint, _ c: NSColor, radius: CGFloat, time: Double, opacity: CGFloat, _ look: Look,
                      flat: CGFloat = 1, delay: Double = 0, pulse: Bool = false) {
        func a(_ v: CGFloat) -> CGColor { c.withAlphaComponent(v).cgColor }
        let l = radial(at: p, radius: radius, flat: flat, [(0, a(1)), (0.35, a(0.45)), (1, a(0))])
        let o = opacity * look.brightness
        let fade: CAAnimation
        if pulse {
            let k = CAKeyframeAnimation(keyPath: "opacity")
            k.values = [0, o, 0]
            k.keyTimes = [0, 0.3, 1]
            fade = k
        } else { fade = anim("opacity", o, 0) }
        run(l, time / look.speed, [anim("transform.scale", pulse ? 0.9 : 0.6, 1), fade], delay: delay)
    }

    private func sparks(at p: CGPoint, _ c: NSColor, height: CGFloat, _ look: Look) {
        let box = CALayer()
        box.opacity = Float(look.brightness)
        for _ in 0..<18 {
            let s = CALayer(), d = CGFloat.random(in: 6...13)
            s.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            s.cornerRadius = d / 2
            s.backgroundColor = (c.blended(withFraction: .random(in: 0...0.5), of: .white) ?? c).cgColor
            s.opacity = 0
            let dx = CGFloat.random(in: -150...150) * look.size, top = height * .random(in: 0.35...1)
            let path = CGMutablePath()
            path.move(to: p)
            path.addQuadCurve(to: CGPoint(x: p.x + dx, y: top * 0.55), control: CGPoint(x: p.x + dx * 0.6, y: top * 1.4))
            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.55, 1]
            let g = CAAnimationGroup()
            g.animations = [move, fade, anim("transform.scale", 1, 0.3)]
            g.duration = .random(in: 0.55...0.95) / look.speed
            g.timingFunction = CAMediaTimingFunction(name: .easeOut)
            Self.limit(g)
            s.add(g, forKey: nil)
            box.addSublayer(s)
        }
        run(box, 1 / look.speed, [])
    }

    private func anim(_ key: String, _ from: CGFloat, _ to: CGFloat) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = to
        return a
    }

    /// Показать слой, проиграть анимации, убрать.
    private func run(_ l: CALayer, _ time: Double, _ anims: [CAAnimation], delay: Double = 0) {
        live += 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if !anims.isEmpty {
            l.opacity = 0
            let g = CAAnimationGroup()
            g.animations = anims
            g.duration = time
            g.beginTime = delay > 0 ? CACurrentMediaTime() + delay : 0
            g.timingFunction = CAMediaTimingFunction(name: .easeOut)
            Self.limit(g)
            l.add(g, forKey: nil)
        }
        root.addSublayer(l)
        CATransaction.commit()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + time) { [weak self] in
            l.removeFromSuperlayer()
            self?.live -= 1
            self?.hideIfIdle()
        }
    }

    /// Эффекты выключили: убираем всё сразу, не дожидаясь конца анимаций.
    func clear() {
        root.sublayers = nil
        panel.orderOut(nil)
    }

    /// Когда рисовать нечего, прячем окно, чтобы не грузить GPU.
    private func hideIfIdle() {
        if live == 0 { panel.orderOut(nil) }
    }

    /// Кадр только нашего слоя на тёмном фоне. Экран пользователя не захватывается.
    func frame(width: Int) -> CGImage? {
        let l = root.presentation() ?? root, s = l.bounds.size
        guard s.width > 0 else { return nil }
        let k = CGFloat(width) / s.width
        guard let ctx = CGContext(data: nil, width: width, height: Int(s.height * k), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(srgbRed: 0.055, green: 0.06, blue: 0.09, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: Int(s.height * k)))
        ctx.scaleBy(x: k, y: k)
        l.render(in: ctx)
        return ctx.makeImage()
    }
}
