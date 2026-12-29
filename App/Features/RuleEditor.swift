import SwiftUI

/// Правило, которое сейчас правят. У нового свой номер, и пока его не
/// сохранили, в словаре его нет.
struct RuleDraft: Identifiable {
    var rule: ReplacementRule
    let isNew: Bool
    var id: UUID { rule.id }

    init() {
        rule = ReplacementRule(from: "", to: "")
        isNew = true
    }

    init(rule: ReplacementRule) {
        self.rule = rule
        isNew = false
    }
}

/// Лист правила: что заменить, на что и живая проверка на своём примере.
struct RuleEditor: View {
    @State private var draft: RuleDraft
    @State private var sample = ""
    /// Все правила списка, чтобы заметить повтор.
    let taken: [ReplacementRule]
    let onSave: (ReplacementRule) -> Void
    let onDelete: (ReplacementRule) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focus: Field?

    private enum Field { case from, to, sample }

    init(draft: RuleDraft, taken: [ReplacementRule], onSave: @escaping (ReplacementRule) -> Void,
         onDelete: @escaping (ReplacementRule) -> Void) {
        _draft = State(initialValue: draft)
        self.taken = taken
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var trimmed: ReplacementRule {
        var rule = draft.rule
        rule.from = rule.from.trimmingCharacters(in: .whitespacesAndNewlines)
        rule.to = rule.to.trimmingCharacters(in: .whitespacesAndNewlines)
        return rule
    }

    private var isDuplicate: Bool {
        taken.contains { $0.id != draft.id && SystemDictionary.key($0.from) == SystemDictionary.key(trimmed.from) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field(L("dictionary.from"), text: $draft.rule.from, prompt: L("dictionary.from.example"), id: .from)
                    field(L("dictionary.to"), text: $draft.rule.to, prompt: L("dictionary.to.example"), id: .to)
                } footer: {
                    // Обе подписи в две строки, лист от их смены не дёргается. На
                    // самом крупном шрифте важнее дочитать до конца.
                    Text(isDuplicate ? L("dictionary.duplicate") : L("dictionary.to.hint"))
                        .foregroundStyle(isDuplicate ? DS.accentText : Color(uiColor: .secondaryLabel))
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 2, reservesSpace: true)
                }
                .dsListRow()

                Section {
                    option(L("dictionary.wordForms"), help: L("dictionary.wordForms.help"), isOn: $draft.rule.matchWordForms)
                    option(L("dictionary.insideWords"), help: L("dictionary.insideWords.help"), isOn: $draft.rule.matchInsideWords)
                    Toggle(L("dictionary.enabled"), isOn: $draft.rule.enabled).tint(DS.accent)
                }
                .dsListRow()

                Section {
                    TextField(L("dictionary.check.placeholder"), text: $sample, axis: .vertical)
                        .focused($focus, equals: .sample)
                    Text(result)
                        .foregroundStyle(sample.isEmpty ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } header: {
                    Text(L("dictionary.check"))
                }
                .dsListRow()

                if !draft.isNew {
                    Section {
                        Button(L("dictionary.delete"), role: .destructive) {
                            dismiss()
                            onDelete(draft.rule)
                        }
                        .foregroundStyle(DS.Tone.dangerText)
                        .frame(maxWidth: .infinity)
                    }
                    .dsListRow()
                }
            }
            .dsScreen()
            .navigationTitle(draft.isNew ? L("dictionary.new") : L("dictionary.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Знаками, как принято в iOS 26: со словами заголовок не помещался.
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L("common.cancel"))
                        .accessibilityIdentifier("rule.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Image(systemName: "checkmark") }
                        .buttonStyle(.glassProminent)
                        .tint(DS.accent)
                        .disabled(trimmed.from.isEmpty)
                        .accessibilityLabel(L("common.save"))
                        .accessibilityIdentifier("rule.save")
                }
            }
        }
        .onAppear { if draft.isNew { focus = .from } }
    }

    private var result: String {
        guard !sample.isEmpty else { return L("dictionary.check.empty") }
        var rule = trimmed
        rule.enabled = true
        return rule.from.isEmpty ? sample : ReplacementEngine.apply(sample, rules: [rule])
    }

    private func field(_ title: String, text: Binding<String>, prompt: String, id: Field) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            TextField(title, text: text, prompt: Text(prompt))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($focus, equals: id)
                .submitLabel(id == .from ? .next : .done)
                .onSubmit { focus = id == .from ? .to : nil }
                .accessibilityIdentifier(id == .from ? "rule.from" : "rule.to")
        }
        .contentShape(Rectangle())
        .onTapGesture { focus = id }
    }

    private func option(_ title: String, help: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: DS.Spacing.s) {
                Text(title)
                HelpBubble(text: help)
            }
        }
        .tint(DS.accent)
    }

    private func save() {
        Haptics.play(.success)
        onSave(trimmed)
        dismiss()
    }
}
