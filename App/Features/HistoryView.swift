import SwiftUI
import UniformTypeIdentifiers

/// История диктовок: карточки по дням, поиск, свайпы и выбор нескольких.
struct HistoryView: View {
    @ObservedObject private var history = HistoryStore.shared
    @State private var query = ""
    @State private var selection: Set<UUID> = []
    @State private var editMode: EditMode = .inactive
    @State private var confirmDelete = false
    @State private var showPerformance = false
    /// Запись, которую только что скопировали свайпом.
    @State private var copiedID: UUID?

    private var filtered: [TranscriptionRecord] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return history.records }
        return history.records.filter { $0.text.localizedCaseInsensitiveContains(text) }
    }

    private var selected: [TranscriptionRecord] { history.records.filter { selection.contains($0.id) } }
    private var isSelecting: Bool { editMode.isEditing }

    var body: some View {
        let records = filtered
        // ЛОВУШКА: открытую по ссылке строку список запоминает как выбранную, и
        // первое нажатие в режиме выбора лишь снимало бы эту отметку. Поэтому
        // выбор появляется у списка вместе с режимом.
        List(selection: isSelecting ? $selection : nil) {
            ForEach(HistoryDay.group(records)) { day in
                Section {
                    ForEach(day.records) { record in row(record) }
                } header: {
                    Text(day.title)
                        .font(.subheadline.weight(.semibold))
                        // Шапка списка и так приглушена, `.secondary` сделал бы её бледной.
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                        .textCase(nil)
                }
                .listSectionSeparator(.hidden)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .environment(\.editMode, $editMode)
        // Всегда на виду: появляясь, поле сдвигало бы список.
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("history.search"))
        .overlay {
            if history.records.isEmpty {
                EmptyState(symbol: "waveform", text: L("history.empty"))
            } else if records.isEmpty {
                EmptyState(symbol: "magnifyingglass", text: L("history.notFound"))
            }
        }
        .dsScreen()
        .navigationTitle(L("tab.history"))
        .navigationDestination(for: TranscriptionRecord.self) { HistoryRecordView(record: $0) }
        .toolbar { toolbar(visible: records) }
        .toolbarVisibility(isSelecting ? .hidden : .automatic, for: .tabBar)
        .confirmationDialog(L("history.multi.deleteConfirm.message", selection.count), isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button(L("history.delete"), role: .destructive) { deleteSelected() }
        }
        .sheet(isPresented: $showPerformance) { PerformanceView(records: selected) }
        .onChange(of: selection) { old, new in
            if isSelecting, old != new { Haptics.play(.selection) }
        }
        .task(id: copiedID) {
            guard copiedID != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            copiedID = nil
        }
    }

    private func row(_ record: TranscriptionRecord) -> some View {
        NavigationLink(value: record) { HistoryCard(record: record, isCopied: copiedID == record.id) }
            .navigationLinkIndicatorVisibility(.hidden)
            .dsCardRow()
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { delete(record) } label: {
                    Label(L("history.delete"), systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading) {
                Button { copy(record) } label: { Label(L("common.copy"), systemImage: "doc.on.doc") }
                    .tint(DS.accent)
            }
            .contextMenu {
                Button { copy(record) } label: { Label(L("common.copy"), systemImage: "doc.on.doc") }
                ShareLink(item: record.text) { Label(L("common.share"), systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { delete(record) } label: { Label(L("history.delete"), systemImage: "trash") }
            }
            .tag(record.id)
    }

    // MARK: - Панели

    @ToolbarContentBuilder
    private func toolbar(visible records: [TranscriptionRecord]) -> some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                let all = Set(records.map(\.id))
                Button(selection == all ? L("history.multi.deselectAll") : L("history.multi.selectAll")) {
                    selection = selection == all ? [] : all
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("common.done")) { finishSelecting() }.fontWeight(.semibold)
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Menu {
                    ShareLink(item: HistoryCSV(records: selected), preview: SharePreview(HistoryCSV.fileName)) {
                        Label(L("history.export.csv"), systemImage: "tablecells")
                    }
                    ShareLink(item: HistoryText(records: selected), preview: SharePreview(HistoryText.fileName)) {
                        Label(L("history.export.txt"), systemImage: "doc.text")
                    }
                } label: {
                    Label(L("history.multi.export"), systemImage: "square.and.arrow.up")
                }
                .disabled(selection.isEmpty)
                Spacer()
                // Место под подпись занято всегда, иначе кнопки ездили бы.
                Text(L("history.multi.count", selection.count))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Spacer()
                Button { showPerformance = true } label: {
                    Label(L("history.multi.analyze"), systemImage: "gauge.with.dots.needle.67percent")
                }
                .disabled(selection.isEmpty)
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(L("history.delete"), systemImage: "trash")
                }
                .disabled(selection.isEmpty)
            }
        } else if !history.records.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("history.select")) { withAnimation { editMode = .active } }
                    .accessibilityIdentifier("history.select")
            }
        }
    }

    // MARK: - Действия

    private func finishSelecting() {
        withAnimation { editMode = .inactive }
        selection = []
    }

    private func copy(_ record: TranscriptionRecord) {
        UIPasteboard.general.string = record.text
        Haptics.play(.success)
        copiedID = record.id
    }

    private func delete(_ record: TranscriptionRecord) {
        Haptics.play(.warning)
        RecordingPlayer.shared.stopIfCurrent(record.id)
        withAnimation { history.delete(record) }
    }

    private func deleteSelected() {
        Haptics.play(.warning)
        selection.forEach(RecordingPlayer.shared.stopIfCurrent)
        withAnimation { history.delete(selection) }
        finishSelecting()
    }
}

/// Записи одного дня.
struct HistoryDay: Identifiable {
    let date: Date
    let records: [TranscriptionRecord]
    var id: Date { date }

    /// «Сегодня», «Вчера», дальше дата, у прошлых лет с годом.
    var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return L("history.today") }
        if calendar.isDateInYesterday(date) { return L("history.yesterday") }
        let sameYear = calendar.isDate(date, equalTo: Date(), toGranularity: .year)
        return date.formatted(sameYear ? .dateTime.day().month(.wide) : .dateTime.day().month(.wide).year())
    }

    /// Порядок записей сохраняется: новые сверху.
    static func group(_ records: [TranscriptionRecord], calendar: Calendar = .current) -> [HistoryDay] {
        var days: [HistoryDay] = []
        for record in records {
            let date = calendar.startOfDay(for: record.date)
            if let last = days.last, last.date == date {
                days[days.count - 1] = HistoryDay(date: date, records: last.records + [record])
            } else {
                days.append(HistoryDay(date: date, records: [record]))
            }
        }
        return days
    }
}

private struct HistoryCard: View {
    let record: TranscriptionRecord
    let isCopied: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(record.text)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("excerpt")
            HStack(spacing: DS.Spacing.s) {
                Text(record.date.formatted(date: .omitted, time: .shortened))
                Text("·")
                Text(formatStatDuration(record.duration))
                Spacer(minLength: 0)
                Image(systemName: isCopied ? "checkmark" : "play.circle")
                    .foregroundStyle(isCopied ? AnyShapeStyle(DS.Tone.readyText) : AnyShapeStyle(.secondary))
                    .opacity(isCopied || record.audioURL != nil ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .font(.footnote.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.cardPadding)
        .glassSurface()
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
    }
}

// MARK: - Выгрузка

/// Файл появляется, только когда его правда отправляют.
private struct HistoryCSV: Transferable {
    static let fileName = "DOKA-history.csv"
    let records: [TranscriptionRecord]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data(HistoryExport.csv($0.records).utf8) }
            .suggestedFileName(fileName)
    }
}

private struct HistoryText: Transferable {
    static let fileName = "DOKA-history.txt"
    let records: [TranscriptionRecord]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data(HistoryExport.combinedPlainText($0.records).utf8) }
            .suggestedFileName(fileName)
    }
}
