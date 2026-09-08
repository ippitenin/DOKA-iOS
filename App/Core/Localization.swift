import Foundation

/// Локализованная строка из главного бандла
/// (Resources/<язык>.lproj/Localizable.strings).
///
/// В macOS-версии здесь `bundle: .module`, потому что там код собран
/// SPM-таргетом. Тут ядро лежит прямо в приложении, и строки берутся из main.
func L(_ key: String) -> String {
    NSLocalizedString(key, bundle: .main, comment: "")
}

/// Локализованная строка с printf-подстановками.
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}
