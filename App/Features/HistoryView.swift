import SwiftUI

/// История диктовок. Стор перенесён из macOS-версии как есть,
/// переписан только список: вместо ленты карточек в широком окне — List.
struct HistoryView: View {
    @ObservedObject private var history = HistoryStore.shared
    @State private var query = ""
    @State private var confirmClear = false

    private var filtered: [TranscriptionRecord] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return history.records }
        return history.records.filter { $0.text.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        List {
            ForEach(filtered) { record in
                HistoryRow(record: record)
            }
            .onDelete { offsets in
                offsets.map { filtered[$0] }.forEach(history.delete)
            }
        }
        .searchable(text: $query)
        .overlay {
            if history.records.isEmpty {
                ContentUnavailableView(L("history.empty"), systemImage: "clock")
            }
        }
        .dsScreen()
        .navigationTitle(L("tab.history"))
        .toolbar {
            if !history.records.isEmpty {
                Button(role: .destructive) { confirmClear = true } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .alert(L("history.clearConfirm"), isPresented: $confirmClear) {
            Button(L("common.cancel"), role: .cancel) {}
            Button(L("history.clear"), role: .destructive) { history.clear() }
        }
    }
}

private struct HistoryRow: View {
    let record: TranscriptionRecord
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(record.text)
                .lineLimit(4)
            HStack(spacing: 10) {
                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                Text(formatStatDuration(record.duration))
                if let model = record.model {
                    Text(model).lineLimit(1)
                }
                Spacer()
                Button {
                    UIPasteboard.general.string = record.text
                    copied = true
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderless)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
