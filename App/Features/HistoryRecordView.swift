import SwiftUI

/// Одна диктовка целиком: текст, звук, если он хранится, и сведения.
struct HistoryRecordView: View {
    let record: TranscriptionRecord
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        CardScroll {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                HStack {
                    Text(L("history.record.text"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: DS.Spacing.s)
                    CopyButton(text: record.text)
                }
                Text(record.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Spacing.cardPadding)
            .glassSurface()

            if let url = record.audioURL {
                PlayerBar(url: url, recordID: record.id, fallbackDuration: record.duration)
                    .glassSurface()
            }

            Card(header: L("history.inspector.title")) {
                ForEach(Array(details.enumerated()), id: \.offset) { index, detail in
                    if index > 0 { CardDivider() }
                    DetailRow(title: detail.title, value: detail.value)
                }
            }
        }
        .navigationTitle(record.date.formatted(.dateTime.day().month(.wide).hour().minute()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ShareLink(item: record.text) }
            ToolbarItem(placement: .topBarTrailing) {
                Button { confirmDelete = true } label: { Image(systemName: "trash") }
                    .accessibilityLabel(L("history.delete"))
            }
        }
        .confirmationDialog(L("history.deleteOne.message"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("history.delete"), role: .destructive) {
                Haptics.play(.warning)
                dismiss()
                HistoryStore.shared.delete(record)
            }
        }
        .onDisappear { RecordingPlayer.shared.stopIfCurrent(record.id) }
    }

    private var details: [(title: String, value: String)] {
        let language = TranscriptionLanguage.all.first { $0.id == record.language }?.title ?? record.language
        let engine = record.provider.flatMap { tag in SpeechEngineID.allCases.first { $0.rawValue.lowercased() == tag.lowercased() }?.title }
        var rows = [
            (L("history.inspector.duration"), formatStatDuration(record.duration)),
            (L("history.inspector.words"), record.text.dokaWordCount.formatted()),
            (L("history.inspector.language"), language)
        ]
        if let microphone = record.microphone { rows.append((L("history.inspector.microphone"), microphone)) }
        if let engine = engine ?? record.provider { rows.append((L("history.inspector.provider"), engine)) }
        if let model = record.model { rows.append((L("history.inspector.model"), model)) }
        if let time = record.transcriptionTime {
            let seconds = time.formatted(.number.precision(.fractionLength(2)))
            rows.append((L("history.inspector.time"), L("history.seconds", seconds)))
        }
        return rows
    }
}
