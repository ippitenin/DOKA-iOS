import SwiftUI

/// Словарь: личные правила «что заменить → на что» и вход в системный словарь.
/// Правила применяет к готовому тексту `ReplacementEngine`.
struct DictionaryView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var editing: RuleDraft?

    var body: some View {
        List {
            Section {
                Toggle(isOn: $settings.systemDictionaryEnabled) {
                    HStack(spacing: DS.Spacing.m) {
                        IconTile(symbol: "character.book.closed.fill", color: DS.Tile.dictionary)
                        Text(L("systemDictionary.title"))
                    }
                }
                .tint(DS.accent)
                NavigationLink(value: DictionaryRoute.system) {
                    LabeledContent { Text(summary).monospacedDigit() } label: {
                        HStack(spacing: DS.Spacing.m) {
                            IconTile(symbol: "list.bullet", color: DS.Tile.general)
                            Text(L("systemDictionary.all"))
                        }
                    }
                }
                .accessibilityIdentifier("dictionary.system")
            } footer: {
                Text(L("systemDictionary.help")).accessibilityIdentifier("list.footer")
            }
            .dsListRow()

            Section {
                ForEach(settings.replacements) { rule in
                    RuleRow(rule: rule, onEdit: { editing = RuleDraft(rule: rule) }, onToggle: { toggle(rule) },
                            onDelete: { delete(rule) })
                }
                Button { editing = RuleDraft() } label: {
                    Label(L("dictionary.add"), systemImage: "plus.circle.fill")
                        .foregroundStyle(DS.accentText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("dictionary.addRow")
            } header: {
                Text(L("dictionary.rules"))
            } footer: {
                Text(settings.replacements.isEmpty ? L("dictionary.empty") : L("dictionary.help"))
                    .accessibilityIdentifier("list.footer")
            }
            .dsListRow()
        }
        .dsScreen()
        .navigationTitle(L("tab.dictionary"))
        .navigationDestination(for: DictionaryRoute.self) { _ in SystemDictionaryView() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = RuleDraft() } label: { Image(systemName: "plus") }
                    .accessibilityLabel(L("dictionary.add"))
                    .accessibilityIdentifier("dictionary.add")
            }
        }
        .sheet(item: $editing) { draft in
            RuleEditor(draft: draft, taken: settings.replacements) { rule in
                if let index = settings.replacements.firstIndex(where: { $0.id == rule.id }) {
                    settings.replacements[index] = rule
                } else {
                    withAnimation { settings.replacements.append(rule) }
                }
            } onDelete: { delete($0) }
        }
    }

    private var summary: String {
        let off = settings.systemReplacements.count { !$0.enabled }
        let total = settings.systemReplacements.count.formatted()
        return off == 0 ? total : L("systemDictionary.summaryWithOff", total, off.formatted())
    }

    private func toggle(_ rule: ReplacementRule) {
        guard let index = settings.replacements.firstIndex(where: { $0.id == rule.id }) else { return }
        settings.replacements[index].enabled.toggle()
        Haptics.play(.selection)
    }

    private func delete(_ rule: ReplacementRule) {
        Haptics.play(.warning)
        withAnimation { settings.replacements.removeAll { $0.id == rule.id } }
    }
}

enum DictionaryRoute: Hashable {
    case system
}

/// Системный словарь: рабочая копия пользователя, встроенный список не меняется.
struct SystemDictionaryView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var query = ""
    @State private var editing: RuleDraft?
    @State private var confirmReset = false

    private var rules: [ReplacementRule] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return settings.systemReplacements }
        return settings.systemReplacements.filter {
            $0.from.localizedCaseInsensitiveContains(text) || $0.to.localizedCaseInsensitiveContains(text)
        }
    }

    var body: some View {
        let rules = rules
        List {
            Section {
                ForEach(rules) { rule in
                    RuleRow(rule: rule, onEdit: { editing = RuleDraft(rule: rule) }, onToggle: { toggle(rule) },
                            onDelete: { delete(rule) })
                }
            } footer: {
                if !rules.isEmpty { Text(L("systemDictionary.subtitle")) }
            }
            .dsListRow()
        }
        // Своего заголовка у списка нет, и под поиском оставалась пустота.
        .contentMargins(.top, DS.Spacing.s, for: .scrollContent)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("systemDictionary.search"))
        .overlay {
            if rules.isEmpty { EmptyState(symbol: "magnifyingglass", text: L("systemDictionary.notFound")) }
        }
        .dsScreen()
        .navigationTitle(L("systemDictionary.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) { confirmReset = true } label: {
                        Label(L("systemDictionary.reset"), systemImage: "arrow.counterclockwise")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(L("common.more"))
            }
        }
        .confirmationDialog(L("systemDictionary.reset.message"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(L("systemDictionary.reset.confirm"), role: .destructive) {
                Haptics.play(.warning)
                withAnimation { settings.resetSystemDictionary() }
            }
        }
        .sheet(item: $editing) { draft in
            RuleEditor(draft: draft, taken: settings.systemReplacements) { rule in
                guard let index = settings.systemReplacements.firstIndex(where: { $0.id == rule.id }) else { return }
                settings.systemReplacements[index] = rule
            } onDelete: { delete($0) }
        }
    }

    private func toggle(_ rule: ReplacementRule) {
        guard let index = settings.systemReplacements.firstIndex(where: { $0.id == rule.id }) else { return }
        settings.systemReplacements[index].enabled.toggle()
        Haptics.play(.selection)
    }

    private func delete(_ rule: ReplacementRule) {
        Haptics.play(.warning)
        withAnimation { settings.removeSystemRules([rule.id]) }
    }
}

/// Правило строкой: нажатие открывает правку, свайпы выключают и удаляют.
private struct RuleRow: View {
    let rule: ReplacementRule
    let onEdit: () -> Void
    let onToggle: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: DS.Spacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.to.isEmpty ? L("dictionary.emptyTo") : rule.to)
                        .foregroundStyle(rule.to.isEmpty ? .secondary : .primary)
                    Text(rule.from)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(2)
                Spacer(minLength: DS.Spacing.s)
                if !rule.enabled {
                    Text(L("dictionary.off"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .opacity(rule.enabled ? 1 : 0.55)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("dictionary.rule.label", rule.from, rule.to.isEmpty ? L("dictionary.emptyTo") : rule.to))
        .accessibilityValue(rule.enabled ? "" : L("dictionary.off"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("dictionary.rule")
        .swipeActions(edge: .trailing) {
            Button(role: .destructive, action: onDelete) { Label(L("dictionary.delete"), systemImage: "trash") }
        }
        .swipeActions(edge: .leading) {
            Button(action: onToggle) {
                rule.enabled ? Label(L("dictionary.turnOff"), systemImage: "pause")
                    : Label(L("dictionary.turnOn"), systemImage: "play")
            }
            .tint(DS.Tile.general)
        }
    }
}
