import SwiftUI
import UniformTypeIdentifiers

/// Транскрибация готового файла — отдельная утилита, намеренно изолированная
/// от диктовки: не пишет в историю, не применяет словарь замен, не трогает
/// буфер обмена. Работает только через сетевой сервис: локальные движки
/// подключим, когда будут проверены на устройстве.
@MainActor
final class FileTranscriptionModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case picked(URL)
        case running
        case done(TranscriptResult)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published var diarize = false
    @Published var detail: TimestampDetail = .medium

    private var task: Task<Void, Never>?
    private let client = FileTranscriptionClient()

    var pickedName: String? {
        if case .picked(let url) = phase { return url.lastPathComponent }
        return nil
    }

    func accept(_ url: URL) {
        guard !isRunning else { return }
        phase = .picked(url)
    }

    var isRunning: Bool { phase == .running }

    func start() {
        guard case .picked(let url) = phase else { return }
        let settings = SettingsStore.shared
        guard let key = settings.apiKey, let config = settings.providerConfig else {
            phase = .failed(L("error.noAPIKey"))
            return
        }
        phase = .running
        task = Task {
            // Файл из «Файлов» лежит вне песочницы — доступ надо открыть явно.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let options = FileTranscriptionOptions(
                    language: settings.requestLanguage,
                    diarize: diarize,
                    timestampDetail: detail
                )
                let result = try await client.transcribeRich(
                    fileURL: url, options: options, apiKey: key, config: config
                )
                guard !Task.isCancelled else { return }
                phase = .done(result)
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        phase = .idle
    }

    /// Смена детализации — локальная перенарезка, без нового запроса.
    func applyDetail(_ newDetail: TimestampDetail) {
        detail = newDetail
        if case .done(let result) = phase {
            phase = .done(result.withDetail(newDetail))
        }
    }
}

struct FilesView: View {
    @StateObject private var model = FileTranscriptionModel()
    @State private var showImporter = false

    var body: some View {
        Form {
            Section {
                Button {
                    showImporter = true
                } label: {
                    Label(model.pickedName ?? L("files.choose"), systemImage: "doc.badge.plus")
                }
                .disabled(model.isRunning)

                Toggle(L("files.diarize"), isOn: $model.diarize)
                    .disabled(model.isRunning)

                Picker(L("files.detail"), selection: Binding(
                    get: { model.detail },
                    set: { model.applyDetail($0) }
                )) {
                    ForEach(TimestampDetail.allCases) { detail in
                        Text(detail.title).tag(detail)
                    }
                }
            } footer: {
                Text(L("files.help"))
            }

            Section {
                switch model.phase {
                case .picked:
                    Button(L("files.start")) { model.start() }
                case .running:
                    HStack {
                        ProgressView()
                        Text(L("files.running"))
                        Spacer()
                        Button(L("common.cancel"), role: .cancel) { model.cancel() }
                    }
                case .failed(let message):
                    Label(message, systemImage: "xmark.octagon").foregroundStyle(.red)
                case .done(let result):
                    ResultSection(result: result)
                case .idle:
                    EmptyView()
                }
            }
        }
        .dsScreen()
        .navigationTitle(L("tab.files"))
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.audio, .movie, .mpeg4Movie, .mp3, .wav]) { result in
            if case .success(let url) = result { model.accept(url) }
        }
    }
}

private struct ResultSection: View {
    let result: TranscriptResult

    var body: some View {
        Group {
            HStack {
                Button {
                    UIPasteboard.general.string = TranscriptFormatter.plainText(result)
                } label: {
                    Label(L("common.copy"), systemImage: "doc.on.doc")
                }
                Spacer()
                ShareLink(item: TranscriptFormatter.textWithTimestamps(result))
            }
            ForEach(Array(result.segments.enumerated()), id: \.offset) { _, segment in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(clockMMSS(segment.start))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if let speaker = segment.speaker {
                            Text(SpeakerName.displayName(for: speaker))
                                .font(.caption.bold())
                                .foregroundStyle(.tint)
                        }
                    }
                    Text(segment.text)
                }
                .padding(.vertical, 2)
            }
        }
    }
}
