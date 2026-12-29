import AppIntents

/// Команда сама появляется в Ярлыках, в поиске и у кнопки действия. Фразы для
/// Siri переведены в `AppShortcuts.strings`.
struct DokaShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .orange

    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: DictateIntent(),
                    phrases: ["Диктовать в \(.applicationName)", "Диктовка \(.applicationName)"],
                    shortTitle: LocalizedStringResource("intent.dictate.title"),
                    systemImageName: "mic.fill")
    }
}
