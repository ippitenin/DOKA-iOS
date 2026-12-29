import SwiftUI
import UniformTypeIdentifiers

/// «Файлы»: карточка файла, способ распознавания и библиотека расшифровок.
struct FilesView: View {
    @ObservedObject private var model = FileTranscriptionModel.shared
    @ObservedObject private var store = TranscriptHistoryStore.shared
    @State private var importing = false
    @State private var showOptions = false
    @State private var opened: UUID?
    @State private var renaming: FileTranscriptRecord?
    @State private var deleting: FileTranscriptRecord?

    private var records: [FileTranscriptRecord] { store.records.filter { $0.id != model.runningID } }

    var body: some View {
        // Список системный ради свайпов, карточки в нём свои.
        List {
            Group {
                FileCard(model: model, choose: choose) { opened = $0 }
                PlaceRow(model: model) { showOptions = true }
                Text(L("library.title"))
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, DS.Spacing.m)
                    .accessibilityIdentifier("library.title")
                if records.isEmpty {
                    EmptyState(symbol: "books.vertical", text: L("library.empty"))
                        .padding(.vertical, DS.Spacing.l)
                }
                ForEach(records) { record in
                    LibraryRow(record: record) { opened = record.id }
                        .swipeActions(allowsFullSwipe: false) {
                            // Без роли `destructive`: строка исчезла бы раньше ответа на вопрос.
                            Button { deleting = record } label: { Label(L("library.delete.confirm"), systemImage: "trash") }
                                .tint(DS.Tone.danger)
                            Button { renaming = record } label: { Label(L("library.rename"), systemImage: "pencil") }
                                .tint(DS.Tile.general)
                        }
                        .contextMenu {
                            Button { renaming = record } label: { Label(L("library.rename"), systemImage: "pencil") }
                            Button(role: .destructive) { deleting = record } label: { Label(L("library.delete.confirm"), systemImage: "trash") }
                        }
                }
            }
            .listRowInsets(EdgeInsets(top: DS.Spacing.stack / 2, leading: DS.Spacing.screen,
                                      bottom: DS.Spacing.stack / 2, trailing: DS.Spacing.screen))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollIndicators(.hidden)
        .animation(DS.Anim.section, value: records.map(\.id))
        .glassGroup()
        .dsScreen()
        .navigationTitle(L("tab.files"))
        .navigationDestination(item: $opened) { TranscriptView(id: $0) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .movie]) { result in
            if case .success(let url) = result { model.choose(url) }
        }
        .sheet(isPresented: $showOptions) { FileOptionsSheet(model: model) }
        .transcriptRenaming($renaming)
        .transcriptDeleting($deleting)
        #if DEBUG
        .task { if Demo.state == "record", let first = store.records.first { opened = first.id } }
        #endif
    }

    private func choose() {
        #if DEBUG
        if Demo.isOn { return model.choose(Demo.file) }
        #endif
        importing = true
    }
}

// MARK: - Файл

/// Одна карточка на все состояния. Строки у неё всегда одни и те же, меняется
/// только содержимое, поэтому высота постоянная.
private struct FileCard: View {
    @ObservedObject var model: FileTranscriptionModel
    let choose: () -> Void
    let open: (UUID) -> Void

    private var progress: Double? {
        if case .running(let share) = model.phase { return share }
        return nil
    }

    var body: some View {
        VStack(spacing: DS.Spacing.m) {
            icon.frame(height: DS.touch)
            VStack(spacing: DS.Spacing.xs) {
                Text(model.file?.name ?? L("files.title"))
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityIdentifier("excerpt")
                Text(detail)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .accessibilityIdentifier("files.detail")
            }
            .frame(maxWidth: .infinity)
            ProgressView(value: progress ?? 0)
                .tint(DS.accent)
                .opacity(progress == nil ? 0 : 1)
                .accessibilityHidden(progress == nil)
            button
        }
        .padding(DS.Spacing.cardPadding)
        .overlay(alignment: .topTrailing) { clearButton }
        .glassSurface()
        .animation(DS.Anim.control, value: progress)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("files.card")
    }

    @ViewBuilder
    private var icon: some View {
        if model.phase == .running(nil) {
            ProgressView().controlSize(.large).tint(DS.accent)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 34))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
        }
    }

    private var symbol: String {
        switch model.phase {
        case .idle: return "waveform.badge.plus"
        case .picked, .running: return FileTranscriptRecord.isVideo(model.file?.name ?? "") ? "film" : "waveform"
        case .done: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch model.phase {
        case .done: return DS.Tone.ready
        case .failed: return DS.Tone.warning
        default: return DS.accent
        }
    }

    private var detail: String {
        switch model.phase {
        case .idle: return L("files.formats")
        case .picked: return model.file?.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? " "
        case .running(let share?): return L("files.progress", Int(share * 100))
        case .running(nil): return L("files.progress.nexara")
        case .done: return L("files.done")
        case .failed(let message): return message
        }
    }

    /// Кнопка во всю ширину карточки: подписи разной длины её не двигают.
    @ViewBuilder
    private var button: some View {
        switch model.phase {
        case .idle: action(L("transcribe.choose"), choose).dsProminentButton()
        case .picked: action(L("transcribe.run"), model.start).dsProminentButton()
        case .running: action(L("transcribe.cancel"), model.cancel).dsSecondaryButton()
        case .done(let id): action(L("library.open")) { open(id) }.dsProminentButton()
        case .failed: action(L("library.retry"), model.start).dsProminentButton()
        }
    }

    private func action(_ title: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Text(title).lineLimit(1).frame(maxWidth: .infinity) }
            .accessibilityIdentifier("files.action")
    }

    @ViewBuilder
    private var clearButton: some View {
        if model.file != nil, !model.isRunning {
            Button(action: model.clear) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: DS.touch, height: DS.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("transcribe.remove"))
            .accessibilityIdentifier("files.clear")
        }
    }
}

// MARK: - Способ

/// Чем распознаём сейчас. Обычно выбор сделан раз и навсегда, поэтому на
/// странице одна строка, а сами настройки в листе.
private struct PlaceRow: View {
    @ObservedObject var model: FileTranscriptionModel
    let open: () -> Void

    private var onDevice: Bool { model.place == .onDevice }

    var body: some View {
        Button(action: open) {
            HStack(spacing: DS.Spacing.m) {
                IconTile(symbol: onDevice ? "iphone" : "cloud.fill", color: DS.Tile.service)
                ZStack(alignment: .leading) {
                    text(L("files.place.device"), L("files.place.device.short"), isShown: onDevice)
                    text("Nexara", L("files.place.nexara.short"), isShown: !onDevice)
                }
                Spacer(minLength: DS.Spacing.s)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DS.accentText)
            }
            .padding(.horizontal, DS.Spacing.cardPadding)
            .padding(.vertical, DS.Spacing.m)
            .frame(minHeight: 64)
            .glassSurface(interactive: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isRunning)
        .opacity(model.isRunning ? 0.5 : 1)
        .accessibilityLabel("\(L("files.place")), \(onDevice ? L("files.place.device") : "Nexara")")
        .accessibilityIdentifier("files.place")
    }

    private func text(_ title: String, _ subtitle: String, isShown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
        }
        .opacity(isShown ? 1 : 0)
    }
}

private struct FileOptionsSheet: View {
    @ObservedObject var model: FileTranscriptionModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CardScroll { FileOptionsCard(model: model) }
                .navigationTitle(L("files.place"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("common.done")) { dismiss() }.accessibilityIdentifier("files.options.done")
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Где распознавать, спикеры и язык. Строки на месте при любом выборе, лишняя
/// на iPhone строка спикеров гаснет и объясняет почему.
private struct FileOptionsCard: View {
    @ObservedObject var model: FileTranscriptionModel

    private var onDevice: Bool { model.place == .onDevice }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Picker(L("files.place"), selection: $model.place) {
                    Text(L("files.place.device")).tag(FileTranscriptionModel.Place.onDevice)
                    Text("Nexara").tag(FileTranscriptionModel.Place.nexara)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("files.place.picker")
                ZStack(alignment: .topLeading) {
                    note(L("files.place.device.note"), isShown: onDevice)
                    note(L("files.place.nexara.note"), isShown: !onDevice)
                }
            }
            .padding(DS.Spacing.cardPadding)
            CardDivider()
            CardRow(title: L("transcribe.diarize"), subtitle: L("files.diarize.nexaraOnly")) {
                Toggle(L("transcribe.diarize"), isOn: Binding(get: { !onDevice && model.diarize }, set: { model.diarize = $0 }))
                    .labelsHidden()
                    .tint(DS.accent)
            }
            .opacity(onDevice ? 0.5 : 1)
            .disabled(onDevice)
            CardDivider()
            CardRow(title: L("transcribe.language")) {
                // Своя подпись: системная обрезала «Автоопределение» при свободном месте.
                Menu {
                    Picker(L("transcribe.language"), selection: $model.language) {
                        ForEach(model.languages) { Text($0.title).tag($0.id) }
                    }
                } label: {
                    HStack(spacing: DS.Spacing.xs) {
                        Text(model.languages.first { $0.id == model.language }?.title ?? "")
                        Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(DS.accentText)
                    .frame(minHeight: DS.touch)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("files.language")
            }
        }
        .glassSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("files.options")
    }

    /// Место занято под самую длинную из двух подписей.
    private func note(_ text: String, isShown: Bool) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(isShown ? 1 : 0)
            .accessibilityHidden(!isShown)
    }
}

// MARK: - Библиотека

private struct LibraryRow: View {
    let record: FileTranscriptRecord
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: DS.Spacing.m) {
                IconTile(symbol: record.isVideo ? "film" : "waveform", color: DS.Tile.library)
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.displayTitle)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("excerpt")
                    Text(record.meta)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: DS.Spacing.s)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, DS.Spacing.cardPadding)
            .padding(.vertical, DS.Spacing.m)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .glassSurface(interactive: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library.row")
    }
}

extension FileTranscriptRecord {
    /// «Сегодня, 10:16, 4:43» или что случилось с записью.
    var meta: String {
        switch status {
        case .inProgress: return L("library.status.recovering")
        case .error(let message): return message
        case .cancelled: return L("library.cancelled.message")
        case .done: return ([dateText] + (duration.map { [TranscriptFormatter.clock($0)] } ?? [])).joined(separator: ", ")
        }
    }

    private var dateText: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

// MARK: - Переименование и удаление, общие для списка и записи

extension View {
    func transcriptRenaming(_ record: Binding<FileTranscriptRecord?>) -> some View {
        modifier(NameAlert(item: record, title: L("library.rename"), placeholder: L("library.rename.placeholder"),
                           name: \.displayTitle) { TranscriptHistoryStore.shared.rename($0.id, to: $1) })
    }

    func transcriptDeleting(_ record: Binding<FileTranscriptRecord?>, then: @escaping () -> Void = {}) -> some View {
        alert(L("library.delete.title"), isPresented: Binding(get: { record.wrappedValue != nil },
                                                             set: { if !$0 { record.wrappedValue = nil } }),
              presenting: record.wrappedValue) { item in
            Button(L("library.delete.confirm"), role: .destructive) {
                RecordingPlayer.shared.stopIfCurrent(item.id)
                FileTranscriptionModel.shared.forget(item.id)
                TranscriptHistoryStore.shared.delete(item.id)
                Haptics.play(.warning)
                then()
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { _ in Text(L("library.delete.message")) }
    }
}

/// Системное окно с одним полем для имени.
struct NameAlert<Item>: ViewModifier {
    @Binding var item: Item?
    let title: String
    let placeholder: String
    let name: (Item) -> String
    let save: (Item, String) -> Void
    @State private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }), presenting: item) { item in
                TextField(placeholder, text: $draft)
                Button(L("transcribe.edits.save")) { save(item, draft) }
                Button(L("common.cancel"), role: .cancel) {}
            }
            .onChange(of: item.map(name)) { _, name in if let name { draft = name } }
    }
}
