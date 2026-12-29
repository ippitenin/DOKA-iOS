import Combine
import SwiftUI
import UIKit

/// Страница записи: текст фрагментами, спикеры, плеер внизу. Нажатие на
/// фрагмент включает звук с его начала.
struct TranscriptView: View {
    let id: UUID

    @ObservedObject private var store = TranscriptHistoryStore.shared
    @StateObject private var follower = SegmentFollower()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var stored: StoredTranscript?
    @State private var isMissing = false
    @State private var detail: TimestampDetail = .medium
    @State private var segments: [TranscriptSegment] = []
    @State private var exports: [TranscriptExport: URL] = [:]
    @State private var follows = true
    @State private var tapped: Int?
    @State private var bottomInset: CGFloat = 0
    @State private var renaming: FileTranscriptRecord?
    @State private var deleting: FileTranscriptRecord?
    @State private var speaker: String?

    private var record: FileTranscriptRecord? { store.record(id) }
    private var audioURL: URL? { store.audioURL(id) }

    var body: some View {
        ZStack {
            if let record {
                if let problem = problem(record) {
                    EmptyState(symbol: "exclamationmark.triangle", text: problem)
                } else {
                    content(record)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dsScreen()
        .navigationTitle(L("library.record"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if let record { toolbar(record) } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let record, let audioURL {
                TranscriptPlayer(url: audioURL, id: id, duration: record.duration ?? 0)
            }
        }
        .task(id: record?.status) { await load() }
        .task(id: exportKey) { await prepareExports() }
        .onDisappear { RecordingPlayer.shared.stopIfCurrent(id) }
        .transcriptRenaming($renaming)
        .transcriptDeleting($deleting) { dismiss() }
        .modifier(NameAlert(item: $speaker, title: L("transcribe.speaker.rename"),
                            placeholder: L("transcribe.speaker.namePlaceholder"),
                            name: { record?.speakerName($0) ?? $0 }) { store.renameSpeaker($0, in: id, to: $1) })
    }

    private func problem(_ record: FileTranscriptRecord) -> String? {
        if isMissing { return L("transcribe.recordMissing") }
        return record.status == .done ? nil : record.meta
    }

    // MARK: - Содержимое

    private func content(_ record: FileTranscriptRecord) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header(record)
                    if let speakers = record.speakers { speakersCard(speakers, record) }
                    controls
                    ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                        SegmentRow(segment: segment, speaker: speakerLabel(segment, record),
                                   isActive: follower.index == index, canPlay: audioURL != nil) { play(segment, index) }
                            .id(index)
                    }
                }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.vertical, DS.Spacing.s)
            }
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
            .mask { fade }
            .onScrollPhaseChange { _, phase in if phase == .interacting { follows = false } }
            .onChange(of: follower.index) { _, index in
                // Нажатый фрагмент из-под пальца не уезжает, а следующий
                // показываем, только если его не видно.
                defer { tapped = nil }
                guard follows, let index, index != tapped, RecordingPlayer.shared.isPlaying else { return }
                withAnimation(reduceMotion ? nil : DS.Anim.section) { proxy.scrollTo(index) }
            }
        }
    }

    /// Текст растворяется над плеером, иначе из-под стекла торчат обрывки строк.
    private var fade: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: DS.Spacing.xxl)
            Color.clear.frame(height: audioURL == nil ? 0 : max(0, bottomInset - DS.Spacing.l))
        }
        .ignoresSafeArea()
    }

    private func header(_ record: FileTranscriptRecord) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(record.displayTitle)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(record.meta)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, DS.Spacing.l)
        .accessibilityIdentifier("transcript.header")
    }

    private func speakersCard(_ speakers: [String], _ record: FileTranscriptRecord) -> some View {
        Card(header: L("transcribe.speakers.title")) {
            ForEach(Array(speakers.enumerated()), id: \.element) { index, raw in
                if index > 0 { CardDivider() }
                Button { speaker = raw } label: {
                    HStack(spacing: DS.Spacing.m) {
                        SpeakerDot(index: index)
                        Text(record.speakerName(raw)).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "pencil").foregroundStyle(DS.accentText)
                    }
                    .padding(.horizontal, DS.Spacing.cardPadding)
                    .frame(minHeight: DS.touch)
                }
                .dsPressable()
                .accessibilityHint(L("transcribe.speaker.rename"))
                .accessibilityIdentifier("transcript.speaker")
            }
        }
        .padding(.bottom, DS.Spacing.l)
    }

    /// Детализация и «Скопировать» над текстом.
    private var controls: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            // При крупном шрифте кнопка встаёт под заголовком.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.s) {
                    textTitle
                    Spacer(minLength: 0)
                    CopyButton(text: plainText)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    textTitle
                    CopyButton(text: plainText)
                }
            }
            Picker(L("transcribe.detail"), selection: $detail) {
                Text(L("files.detail.coarse")).tag(TimestampDetail.coarse)
                Text(L("files.detail.medium")).tag(TimestampDetail.medium)
                Text(L("files.detail.fine")).tag(TimestampDetail.fine)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("transcript.detail")
            .onChange(of: detail) { _, _ in
                Haptics.play(.selection)
                resplit()
            }
        }
        .padding(.bottom, DS.Spacing.s)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("transcript.controls")
    }

    private var textTitle: some View {
        Text(L("transcribe.result.title")).font(.title3.bold()).fixedSize().accessibilityAddTraits(.isHeader)
    }

    private var plainText: String {
        guard let stored else { return "" }
        return TranscriptExport.text.content(stored, detail: detail, names: record?.speakerNames ?? [:])
    }

    private func speakerLabel(_ segment: TranscriptSegment, _ record: FileTranscriptRecord) -> (name: String, index: Int)? {
        guard let raw = segment.speaker else { return nil }
        return (record.speakerName(raw), record.speakers?.firstIndex(of: raw) ?? 0)
    }

    // MARK: - Меню

    @ToolbarContentBuilder
    private func toolbar(_ record: FileTranscriptRecord) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if record.status == .done {
                Menu {
                    ForEach(TranscriptExport.allCases) { format in
                        if let url = exports[format] { ShareLink(item: url) { Text(format.title) } }
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(exports.isEmpty)
                .accessibilityLabel(L("common.share"))
                .accessibilityIdentifier("transcript.share")
            }
            Menu {
                Button { renaming = record } label: { Label(L("library.rename"), systemImage: "pencil") }
                Button(role: .destructive) { deleting = record } label: { Label(L("library.delete"), systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel(L("library.more"))
            .accessibilityIdentifier("transcript.more")
        }
    }

    // MARK: - Работа

    private func load() async {
        guard record?.status == .done, stored == nil else { return }
        stored = await store.transcript(id)
        isMissing = stored == nil
        resplit()
    }

    private func resplit() {
        guard let stored else { return }
        segments = stored.toResult(detail: detail).segments
        if segments.isEmpty { segments = [TranscriptSegment(speaker: nil, start: 0, end: 0, text: stored.fullText)] }
        follower.follow(id, starts: segments.map(\.start))
    }

    private func play(_ segment: TranscriptSegment, _ index: Int) {
        guard let audioURL else { return }
        if follower.index != index { tapped = index }
        follows = true
        RecordingPlayer.shared.play(url: audioURL, recordID: id, from: segment.start)
    }

    /// Файлы для «Поделиться» переписываются вслед за именами и детализацией.
    private struct ExportKey: Equatable {
        let isLoaded: Bool
        let detail: TimestampDetail
        let title: String?
        let names: [String: String]?
    }

    private var exportKey: ExportKey {
        ExportKey(isLoaded: stored != nil, detail: detail, title: record?.title, names: record?.speakerNames)
    }

    private func prepareExports() async {
        guard let stored, let record else { return }
        let detail = detail
        let urls = await Task.detached { TranscriptExport.write(stored, record: record, detail: detail) }.value
        if !Task.isCancelled { exports = urls }
    }
}

/// Фрагмент: время, кто говорит, текст. Звучащий подсвечен, место под
/// подсветку есть у всех.
private struct SegmentRow: View {
    let segment: TranscriptSegment
    let speaker: (name: String, index: Int)?
    let isActive: Bool
    let canPlay: Bool
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                HStack(spacing: DS.Spacing.s) {
                    Text(TranscriptFormatter.clock(segment.start))
                        .foregroundStyle(canPlay ? AnyShapeStyle(DS.accentText) : AnyShapeStyle(.secondary))
                    if let speaker {
                        SpeakerDot(index: speaker.index)
                        Text(speaker.name).foregroundStyle(.secondary)
                    }
                }
                .font(.footnote.weight(.semibold).monospacedDigit())
                Text(segment.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hyphenated")
            }
            .padding(DS.Spacing.m)
            .frame(maxWidth: .infinity, minHeight: DS.touch, alignment: .leading)
            .background(DS.accent.opacity(isActive ? 0.16 : 0), in: RoundedRectangle(cornerRadius: DS.Radius.tile, style: .continuous))
            // Текст стоит на одной линии с заголовком, подсветка выходит в поле.
            .padding(.horizontal, -DS.Spacing.m)
        }
        .dsPressable()
        .disabled(!canPlay)
        .contextMenu {
            Button {
                UIPasteboard.general.string = segment.text
                Haptics.play(.success)
            } label: { Label(L("transcribe.segment.copy"), systemImage: "doc.on.doc") }
        }
        .accessibilityHint(canPlay ? L("library.segment.play") : "")
        .accessibilityIdentifier("transcript.segment")
    }
}

/// Точка цвета спикера: сам текст остаётся обычным, чтобы читался на любом фоне.
private struct SpeakerDot: View {
    let index: Int
    private static let colors = [DS.accent, DS.Tile.dashboard, DS.Tile.service, DS.Tile.keyboard, DS.Tile.history, DS.Tile.sound]

    var body: some View {
        Circle().fill(Self.colors[index % Self.colors.count])
            .frame(width: DS.Spacing.s, height: DS.Spacing.s)
            .accessibilityHidden(true)
    }
}

/// Плеер и скорость на стеклянной карточке у нижнего края.
private struct TranscriptPlayer: View {
    let url: URL
    let id: UUID
    let duration: TimeInterval
    @ObservedObject private var player = RecordingPlayer.shared

    private var rate: Binding<Float> {
        Binding(get: { player.currentRecordID == id ? player.rate : 1 }, set: { rate in
            guard player.ensureLoaded(url: url, recordID: id) else { return }
            player.rate = rate
            Haptics.play(.selection)
        })
    }

    var body: some View {
        HStack(spacing: 0) {
            PlayerBar(url: url, recordID: id, fallbackDuration: duration)
            Menu {
                Picker(L("library.player.speed"), selection: rate) {
                    ForEach([Float(1), 1.25, 1.5, 2], id: \.self) { Text(Self.title($0)).tag($0) }
                }
            } label: {
                // Место занято под самую длинную подпись.
                Text(Self.title(1.25)).hidden()
                    .overlay { Text(Self.title(rate.wrappedValue)) }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(DS.accentText)
                    .frame(minWidth: DS.touch, minHeight: DS.touch)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L("library.player.speed"))
            .accessibilityValue(Self.title(rate.wrappedValue))
            .padding(.trailing, DS.Spacing.s)
        }
        .glassSurface()
        .padding(.horizontal, DS.Spacing.screen)
        .padding(.bottom, DS.Spacing.s)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("transcript.player")
    }

    private static func title(_ rate: Float) -> String { "\(Double(rate).formatted())×" }
}

/// Фрагмент под позицией плеера. Время тикает 20 раз в секунду, страница
/// узнаёт только о смене фрагмента.
@MainActor
private final class SegmentFollower: ObservableObject {
    @Published private(set) var index: Int?
    private var subscription: AnyCancellable?

    func follow(_ id: UUID, starts: [Double]) {
        let player = RecordingPlayer.shared
        subscription = player.$currentTime.combineLatest(player.$currentRecordID).sink { [weak self] time, current in
            let index = current == id ? SegmentTimeline.activeIndex(starts: starts, time: time) : nil
            if self?.index != index { self?.index = index }
        }
    }
}
