import SwiftUI

/// Справка «Как пользоваться»: способы диктовать, каждый на своей странице.
/// Разовая настройка и ежедневные шаги везде стоят порознь.
struct GuideView: View {
    /// Внутри «Первых шагов» открывать их ещё раз незачем.
    var opensSetup = true

    var body: some View {
        CardScroll {
            Text(L("guide.intro"))
                .foregroundStyle(.secondary)
                .padding(.horizontal, DS.Spacing.cardPadding)
                .padding(.bottom, DS.Spacing.xs)
            card(L("guide.ways"), [.app, .keyboard, .actionButton, .control])
            card(L("guide.more"), [.files, .dictionary])
            card(nil, [.trouble])
        }
        .navigationTitle(L("guide.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ header: String?, _ topics: [GuideTopic]) -> some View {
        Card(header: header) {
            ForEach(topics, id: \.self) { topic in
                if topic != topics.first { CardDivider(leading: Card<EmptyView>.textEdge) }
                NavigationLink { GuideTopicView(topic: topic, opensSetup: opensSetup) } label: {
                    CardLink(title: topic.title, icon: topic.icon, subtitle: topic.subtitle)
                }
                .dsPressable()
                .accessibilityIdentifier("guide.\(topic)")
            }
        }
    }
}

enum GuideTopic {
    case app, keyboard, actionButton, control, files, dictionary, trouble

    var title: String {
        switch self {
        case .app: return L("guide.app.title")
        case .keyboard: return L("standby.title")
        case .actionButton: return L("guide.action.title")
        case .control: return L("guide.control.title")
        case .files: return L("tab.files")
        case .dictionary: return L("tab.dictionary")
        case .trouble: return L("guide.trouble.title")
        }
    }

    var subtitle: String {
        switch self {
        case .app: return L("guide.app.subtitle")
        case .keyboard: return L("guide.keyboard.subtitle")
        case .actionButton: return L("guide.action.subtitle")
        case .control: return L("guide.control.subtitle")
        case .files: return L("guide.files.subtitle")
        case .dictionary: return L("guide.dictionary.subtitle")
        case .trouble: return L("guide.trouble.subtitle")
        }
    }

    var icon: IconTile {
        switch self {
        case .app: return IconTile(symbol: "mic.fill", color: DS.accent)
        case .keyboard: return IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard)
        case .actionButton: return IconTile(symbol: "button.horizontal.top.press.fill", color: DS.Tile.dictionary)
        case .control: return IconTile(symbol: "switch.2", color: DS.Tile.dashboard)
        case .files: return IconTile(symbol: "waveform", color: DS.Tile.files)
        case .dictionary: return IconTile(symbol: "character.book.closed.fill", color: DS.Tile.history)
        case .trouble: return IconTile(symbol: "lifepreserver.fill", color: DS.Tile.general)
        }
    }
}

/// Страница одного способа: рисунок, разовая настройка, шаги на каждый день.
struct GuideTopicView: View {
    private static let shortcuts = URL(string: "shortcuts://")!

    let topic: GuideTopic
    var opensSetup = true
    @EnvironmentObject private var settings: SettingsStore
    @State private var showSetup = false

    var body: some View {
        CardScroll {
            GuidePicture(topic: topic)
            switch topic {
            case .app: app
            case .keyboard: keyboard
            case .actionButton: actionButton
            case .control: control
            case .files: files
            case .dictionary: dictionary
            case .trouble: trouble
            }
        }
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSetup) { SetupView() }
    }

    // MARK: - Страницы

    private var app: some View {
        steps(L("guide.always"), [L("guide.app.step1"), L("guide.app.step2"), L("guide.app.step3")], footer: L("guide.app.note"))
    }

    @ViewBuilder
    private var keyboard: some View {
        steps(L("guide.once"), [L("guide.keyboard.once1"), L("guide.keyboard.once2"), L("guide.keyboard.once3")]) {
            if opensSetup { setupButton }
        }
        steps(L("guide.always"), [L("guide.keyboard.step1"), L("guide.keyboard.step2"), L("guide.keyboard.step3")])
        answer(L("guide.keyboard.dot.title"), L("guide.keyboard.dot.text"))
    }

    @ViewBuilder
    private var actionButton: some View {
        if let file = DictationShortcut.file {
            steps(L("guide.once"), [L("guide.action.once1"), L("guide.action.once2"), L("guide.action.once3"), L("guide.action.once4")],
                  footer: L("guide.action.models")) {
                ShareLink(item: file) { Text(L("guide.action.add")).frame(maxWidth: .infinity) }
                    .dsProminentButton()
                    .accessibilityIdentifier("guide.add")
            }
        } else {
            steps(L("guide.once"), [L("guide.action.manual1"), L("guide.action.manual2"), L("guide.action.once2"),
                                    L("guide.action.once3"), L("guide.action.once4")],
                  footer: L("guide.action.models"))
        }
        ShortcutCheck()
        steps(L("guide.always"), [L("guide.action.step1"), L("guide.action.step2"), L("guide.action.step3")],
              footer: L("guide.action.note"))
        destinations
        Card(footer: L("guide.pause.note")) {
            CardToggle(title: L("guide.pause.title"), icon: IconTile(symbol: "stopwatch.fill", color: DS.Tile.sound),
                       isOn: $settings.stopsOnPause)
                .accessibilityIdentifier("guide.pause")
        }
    }

    /// Куда денется текст: от открытой клавиатуры зависит последний шаг.
    private var destinations: some View {
        Card(header: L("guide.where.title"), footer: L("guide.where.note")) {
            CardRow(title: L("guide.where.doka"), icon: IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard),
                    subtitle: L("guide.where.doka.note")) { EmptyView() }
                .accessibilityIdentifier("guide.where")
            CardDivider(leading: Card<EmptyView>.textEdge)
            CardRow(title: L("guide.where.other"), icon: IconTile(symbol: "globe", color: DS.Tile.history),
                    subtitle: L("guide.where.other.note")) { EmptyView() }
            CardDivider(leading: Card<EmptyView>.textEdge)
            CardRow(title: L("guide.where.none"), icon: IconTile(symbol: "doc.on.clipboard.fill", color: DS.Tile.service),
                    subtitle: L("guide.where.none.note")) { EmptyView() }
        }
    }

    @ViewBuilder
    private var control: some View {
        steps(L("guide.control.center"), [L("guide.control.step1"), L("guide.control.step2"), L("guide.control.step3")])
        steps(L("guide.control.lock"), [L("guide.lock.step1"), L("guide.lock.step2"), L("guide.control.step3")])
        Card(header: L("guide.control.siri"), footer: L("guide.control.siri.note")) {
            Link(destination: Self.shortcuts) {
                CardLink(title: L("guide.control.openShortcuts"), icon: IconTile(symbol: "waveform", color: DS.Tile.files))
            }
            .dsPressable()
        }
        answer(L("guide.where.title"), L("guide.control.where"))
    }

    private var files: some View {
        steps(L("guide.howTo"), [L("guide.files.step1"), L("guide.files.step2"), L("guide.files.step3")], footer: L("guide.files.note"))
    }

    private var dictionary: some View {
        steps(L("guide.howTo"), [L("guide.dictionary.step1"), L("guide.dictionary.step2"), L("guide.dictionary.step3")],
              footer: L("guide.dictionary.note"))
    }

    @ViewBuilder
    private var trouble: some View {
        answer(L("guide.trouble.lost"), L("guide.trouble.lost.text")) { if opensSetup { setupButton } }
        answer(L("guide.trouble.asleep"), L("guide.trouble.asleep.text"))
        answer(L("guide.trouble.noText"), L("guide.trouble.noText.text"))
        answer(L("guide.trouble.globe"), L("guide.trouble.globe.text"))
        answer(L("guide.trouble.button"), L("guide.trouble.button.text"))
        answer(L("guide.trouble.command"), L("guide.trouble.command.text"))
        answer(L("guide.trouble.island"), L("guide.trouble.island.text")) {
            Button { SystemSettings.open() } label: { Text(L("common.openSettings")).frame(maxWidth: .infinity) }
                .dsSecondaryButton()
        }
        answer(L("guide.trouble.words"), L("guide.trouble.words.text"))
    }

    // MARK: - Части

    private var setupButton: some View {
        Button { showSetup = true } label: { Text(L("settings.setup")).frame(maxWidth: .infinity) }
            .dsProminentButton()
            .accessibilityIdentifier("guide.setup")
    }

    private func steps<Actions: View>(_ header: String, _ steps: [String], footer: String? = nil,
                                      @ViewBuilder actions: () -> Actions = { EmptyView() }) -> some View {
        Card(header: header, footer: footer) {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                NumberedSteps(steps: steps, spacing: DS.Spacing.m, font: .body)
                actions()
            }
            .padding(.horizontal, DS.Spacing.cardPadding)
            .padding(.vertical, DS.Spacing.m)
        }
    }

    /// Вопрос и ответ целиком на виду: раскрываясь, они двигали бы соседей.
    private func answer<Actions: View>(_ question: String, _ text: String,
                                       @ViewBuilder actions: () -> Actions = { EmptyView() }) -> some View {
        Card {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Text(question).font(.headline).accessibilityAddTraits(.isHeader)
                Text(text).foregroundStyle(.secondary)
                actions().padding(.top, DS.Spacing.xs)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Spacing.cardPadding)
            .padding(.vertical, DS.Spacing.m)
        }
    }
}

/// Дошла ли до DOKA команда с кнопки. Кнопка вибрирует и тогда, когда на ней
/// старая команда или ей не дали разрешение, а здесь видно правду.
struct ShortcutCheck: View {
    @ObservedObject private var setup = SetupStatus.shared

    var body: some View {
        Card {
            // Место занято под оба ответа: отметка появляется, пока на неё смотрят.
            ZStack(alignment: .topLeading) {
                row(for: nil).hidden()
                row(for: .now).hidden()
                row(for: setup.shortcutRan)
            }
            .animation(DS.Anim.control, value: setup.shortcutRan)
        }
    }

    @ViewBuilder
    private func row(for date: Date?) -> some View {
        Group {
            if let date {
                CardRow(title: L("guide.check.done"), icon: IconTile(symbol: "checkmark", color: DS.Tone.ready),
                        subtitle: L("guide.check.done.note", date.formatted(date: .abbreviated, time: .shortened))) { EmptyView() }
            } else {
                CardRow(title: L("guide.check.waiting"), icon: IconTile(symbol: "hourglass", color: DS.Tile.service),
                        subtitle: L("guide.check.waiting.note")) { EmptyView() }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("guide.check")
    }
}
