import AppIntents
import SwiftUI
import WidgetKit

@main
struct DOKAWidgets: WidgetBundle {
    var body: some Widget {
        DictationIsland()
        DictateControl()
    }
}

/// Кнопка «Диктовать» для Пункта управления, экрана блокировки и кнопки
/// действия. Работает та же команда, что в Ярлыках.
struct DictateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.pitenin.doka.dictate") {
            ControlWidgetButton(action: ToggleDictationIntent()) {
                Label(L("intent.dictate.title"), systemImage: "mic.fill")
            }
            .tint(DS.accent)
        }
        .displayName(LocalizedStringResource("intent.dictate.title"))
        .description(LocalizedStringResource("intent.dictate.description"))
    }
}

/// Строка из бандла виджетов: ядро приложения расширению недоступно.
func L(_ key: String, _ args: CVarArg...) -> String {
    let text = NSLocalizedString(key, comment: "")
    return args.isEmpty ? text : String(format: text, arguments: args)
}
