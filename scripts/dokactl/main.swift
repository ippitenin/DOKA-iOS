import Foundation

// Утилита для отладки: шлёт Darwin-уведомления ИЗНУТРИ симулятора.
// Нужна потому, что снаружи такие сигналы не проходят, а открытие по URL
// упирается в системный диалог подтверждения, который скриптом не нажать.
// Собирается под симулятор и запускается через `xcrun simctl spawn booted`.
let names = [
    "dictate": "com.pitenin.doka.dictation.request",
    "stop": "com.pitenin.doka.dictation.stop",
    "selftest": "com.pitenin.doka.debug.selftest",
    "bench": "com.pitenin.doka.debug.bench",
    "tab0": "com.pitenin.doka.debug.tab0",
    "tab1": "com.pitenin.doka.debug.tab1",
    "tab2": "com.pitenin.doka.debug.tab2",
    "tab3": "com.pitenin.doka.debug.tab3",
    "tab4": "com.pitenin.doka.debug.tab4"
]

guard CommandLine.arguments.count > 1, let name = names[CommandLine.arguments[1]] else {
    print("использование: dokactl dictate|stop|selftest|bench|tab0…tab4")
    exit(1)
}

CFNotificationCenterPostNotification(
    CFNotificationCenterGetDarwinNotifyCenter(),
    CFNotificationName(name as CFString),
    nil, nil, true
)
print("послано: \(name)")
