import ServiceManagement
import SwiftUI

/// То, что окно настроек показывает, но не хранит само.
final class Model: ObservableObject {
    @Published var tab = 0   // не @State: его макрос есть только в полном Xcode
    @Published var listening = false
    @Published var hasBacklight = false
    @Published var musicError: String?
    @Published var today = 0
    @Published var week = 0
    @Published var best = 0
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    var requestAccess: () -> Void = {}
    var test: (Signal) -> Void = { _ in }
    var resetStats: () -> Void = {}
    var preview: () -> Void = {}

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        login = SMAppService.mainApp.status == .enabled
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model
    @AppStorage(Key.language) private var language = ""
    @AppStorage(Key.keyboard) private var keyboard = true
    @AppStorage(Key.screen) private var screen = true
    @AppStorage(Key.effect) private var effect = Effect.wave.rawValue
    @AppStorage(Key.theme) private var theme = Theme.neon.rawValue
    @AppStorage(Key.brightness) private var brightness = 1.0
    @AppStorage(Key.size) private var size = 1.0
    @AppStorage(Key.speed) private var speed = 1.0
    @AppStorage(Key.heat) private var heat = true
    @AppStorage(Key.saver) private var saver = true
    @AppStorage(Key.special) private var special = true
    @AppStorage(Key.sound) private var sound = false
    @AppStorage(Key.soundProfile) private var profile = SoundProfile.holypanda.rawValue
    @AppStorage(Key.release) private var release = true
    @AppStorage(Key.volume) private var volume = 0.5
    @AppStorage(Key.music) private var music = false
    @AppStorage(Key.musicPause) private var musicPause = true
    @AppStorage(Key.signals) private var signals = true
    @AppStorage(Key.work) private var work = 25
    @AppStorage(Key.rest) private var rest = 5

    var body: some View {
        VStack(spacing: 0) {
            if !model.listening { accessBanner }
            Picker("", selection: $model.tab) {
                Text(L("Печать", "Typing")).tag(0)
                Text(L("Звук", "Sound")).tag(1)
                Text(L("Работа", "Focus")).tag(2)
                Text(L("Общие", "General")).tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.top, 14)
            switch model.tab {
            case 1: soundAndMusic
            case 2: focus
            case 3: general
            default: typing
            }
        }
        .frame(width: 500, height: 560)
    }

    private var accessBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "hand.raised.fill").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Разреши Keyrora видеть нажатия", "Let Keyrora see key presses")).font(.headline)
                Text(L("Включи Keyrora в разделе «Мониторинг ввода». Текст не сохраняется и никуда не отправляется.",
                       "Turn on Keyrora under Input Monitoring. Your text is never saved or sent anywhere."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(L("Открыть настройки", "Open Settings")) { model.requestAccess() }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.orange.opacity(0.12))
    }

    private var typing: some View {
        Form {
            Section(L("Клавиатура", "Keyboard")) {
                Toggle(L("Вспышка подсветки", "Flash the backlight"), isOn: $keyboard).disabled(!model.hasBacklight)
                if !model.hasBacklight {
                    note(L("На этом маке подсветка недоступна, эффекты на экране работают.",
                           "Backlight control isn't available on this Mac. Screen effects still work."))
                }
            }
            Section(L("Экран", "Screen")) {
                Toggle(L("Эффект на экране", "Show effects on screen"), isOn: $screen)
                Picker(L("Вид", "Effect"), selection: $effect) {
                    ForEach(Effect.allCases, id: \.rawValue) { Text($0.title) }
                }
                Picker(L("Цвета", "Colors"), selection: $theme) {
                    ForEach(Theme.allCases, id: \.rawValue) { Text($0.title) }
                }
                slider(L("Яркость", "Brightness"), $brightness, 0.2...1)
                slider(L("Размер", "Size"), $size, 0.4...1.8)
                slider(L("Скорость", "Speed"), $speed, 0.5...2)
                Toggle(L("Экономить заряд при работе от батареи", "Save energy on battery"), isOn: $saver)
            }
            Section(L("Поведение", "Behavior")) {
                Toggle(L("Разогрев: быстрее печатаешь, ярче эффект", "Heat: type faster, glow brighter"), isOn: $heat)
                Toggle(L("Особые эффекты для Enter, пробела и Delete", "Special effects for Return, Space and Delete"), isOn: $special)
            }
        }
        .formStyle(.grouped)
    }

    private var soundAndMusic: some View {
        Form {
            Section(L("Звук клавиш", "Key sounds")) {
                Toggle(L("Звук при нажатии", "Play a sound on each key"), isOn: $sound)
                Picker(L("Переключатель", "Switch"), selection: $profile) {
                    ForEach(SoundProfile.Group.allCases, id: \.self) { g in
                        Section(g.title) { ForEach(g.profiles, id: \.rawValue) { Text($0.title) } }
                    }
                }
                .onChange(of: profile) { model.preview() }
                slider(L("Громкость", "Volume"), $volume, 0.05...1)
                Toggle(L("Звук отпускания клавиши", "Play a sound on key release"), isOn: $release)
                Button(L("Прослушать", "Preview")) { model.preview() }
            }
            Section(L("Музыка", "Music")) {
                Toggle(L("Клавиатура пульсирует в такт", "Pulse the keyboard to the beat"), isOn: $music)
                    .disabled(!keyboard || !model.hasBacklight)
                Toggle(L("Пауза во время видео", "Pause while you watch video"), isOn: $musicPause)
                    .disabled(!music || !keyboard || !model.hasBacklight)
                if let e = model.musicError {
                    Text(L("Не удалось подключиться к звуку (\(e)).", "Couldn't read system audio (\(e)).")).foregroundStyle(.red)
                }
                note(L("Нужно разрешение на запись системного звука. Микрофон не используется, звук не сохраняется. Если музыка играет, а реакции нет, проверь разрешение.",
                       "Needs permission to record system audio. The microphone isn't used and nothing is saved. If music plays but nothing moves, check the permission."))
                Button(L("Открыть разрешения звука", "Open audio permissions")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var focus: some View {
        Form {
            Section(L("Помодоро", "Pomodoro")) {
                Stepper(L("Работа: \(work) мин", "Work: \(work) min"), value: $work, in: 5...90, step: 5)
                Stepper(L("Отдых: \(rest) мин", "Break: \(rest) min"), value: $rest, in: 1...30)
                note(L("Запускается из меню Keyrora. В конце каждого отрезка клавиатура мягко «дышит».",
                       "Start it from the Keyrora menu. The keyboard breathes softly when each period ends."))
            }
            Section(L("Сигналы от других программ", "Signals from other apps")) {
                Toggle(L("Принимать сигналы", "Accept signals"), isOn: $signals)
                HStack {
                    Button(L("Готово", "Done")) { model.test(.done) }
                    Button(L("Внимание", "Attention")) { model.test(.attention) }
                    Button(L("Ошибка", "Error")) { model.test(.error) }
                }
                Text(verbatim: "open -g keyrora://done").font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                note(L("Вместо done можно attention или error. Подходит для Claude Code, сборок и скриптов.",
                       "Use attention or error instead of done. Works with Claude Code, builds and scripts."))
            }
        }
        .formStyle(.grouped)
    }

    private var general: some View {
        Form {
            Section {
                Toggle(L("Запускать при входе в систему", "Launch at login"),
                       isOn: Binding(get: { model.login }, set: { model.setLogin($0) }))
                if let e = model.loginError { Text(e).foregroundStyle(.red) }
                Picker(L("Язык", "Language"), selection: $language) {
                    Text(L("Как в системе", "System")).tag("")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Русский").tag("ru")
                }
            }
            Section(L("Статистика", "Stats")) {
                LabeledContent(L("Нажатий сегодня", "Keys today"), value: model.today.formatted())
                LabeledContent(L("За 7 дней", "Last 7 days"), value: model.week.formatted())
                LabeledContent(L("Рекорд, слов в минуту", "Best words per minute"), value: model.best.formatted())
                Button(L("Сбросить", "Reset")) { model.resetStats() }
            }
            Section(L("Приватность", "Privacy")) {
                note(L("Keyrora считает нажатия, но не записывает, какие это клавиши. Сетевого кода в программе нет.",
                       "Keyrora counts key presses but never records which keys. The app contains no networking code."))
            }
        }
        .formStyle(.grouped)
    }

    private func slider(_ title: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: v, in: r).labelsHidden()
                Text("\(Int((v.wrappedValue * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary)
                    .frame(width: 46, alignment: .trailing)
            }
        }
    }
    private func note(_ s: String) -> some View {
        Text(s).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
