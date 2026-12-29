import SwiftUI

/// Словарь автозамен: правило «из чего» → «во что», применяется к готовому
/// тексту движком `ReplacementEngine` (перенесён из macOS-версии без правок).
/// Под личными правилами работает встроенный системный словарь.
struct DictionaryView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var newFrom = ""
    @State private var newTo = ""

    var body: some View {
        List {
            Section {
                Toggle(L("systemDictionary.title"), isOn: $settings.systemDictionaryEnabled)
            } footer: {
                Text(L("systemDictionary.help") + " " + String(format: L("systemDictionary.summary"),
                                                               settings.systemReplacements.count))
            }

            Section(L("dictionary.new")) {
                TextField(L("dictionary.from"), text: $newFrom)
                    .autocorrectionDisabled()
                TextField(L("dictionary.to"), text: $newTo)
                    .autocorrectionDisabled()
                Button(L("dictionary.add")) { add() }
                    .disabled(newFrom.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section {
                ForEach($settings.replacements) { $rule in
                    HStack {
                        Toggle("", isOn: $rule.enabled).labelsHidden()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.from)
                            Text(rule.to.isEmpty ? L("dictionary.emptyTo") : rule.to)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { settings.replacements.remove(atOffsets: $0) }
            } header: {
                Text(L("dictionary.rules"))
            } footer: {
                Text(L("dictionary.help"))
            }
        }
        .dsScreen()
        .navigationTitle(L("tab.dictionary"))
    }

    private func add() {
        let from = newFrom.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !from.isEmpty else { return }
        settings.replacements.append(
            ReplacementRule(from: from, to: newTo.trimmingCharacters(in: .whitespacesAndNewlines))
        )
        newFrom = ""
        newTo = ""
    }
}
