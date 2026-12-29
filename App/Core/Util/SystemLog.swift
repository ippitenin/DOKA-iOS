import Foundation

/// Строка в системный журнал, его видно в «Консоли» на Mac. `NSLog` получает
/// текст готовым: знаки процента внутри него он принял бы за свой формат.
func systemLog(_ text: String) { NSLog("%@", "DOKA: " + text) }

/// Начало ответа сервера для журнала. В нём бывает чужая речь, поэтому в
/// выпускной сборке от ответа остаётся только размер.
func logPreview(_ data: Data) -> String {
    #if DEBUG
    return String(data: data, encoding: .utf8).map { String($0.prefix(300)) } ?? "<бинарные данные>"
    #else
    return "байт: \(data.count)"
    #endif
}
