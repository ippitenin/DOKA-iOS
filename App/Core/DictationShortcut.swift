import Foundation

/// Быстрая команда «Диктовка DOKA»: «Диктовать», потом «Скопировать в буфер
/// обмена». Своими силами DOKA из фона буфер не достаёт. Файл собирает и
/// подписывает `scripts/make-shortcut.sh`, у каждой сборки он свой: внутри
/// записан идентификатор приложения.
enum DictationShortcut {
    /// nil: в этой сборке файла нет, команду собирают руками.
    static let file = Bundle.main.url(forResource: L("guide.shortcutFile"), withExtension: "shortcut",
                                      subdirectory: "Shortcuts/\(Bundle.main.bundleIdentifier ?? "")")
}
