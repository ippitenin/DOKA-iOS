import SwiftUI

/// Анализ скорости по выбранным записям: во сколько раз распознавание быстрее
/// самой речи. По образцу `PerformanceAnalysisView` из DOKA-macOS.
struct PerformanceView: View {
    let records: [TranscriptionRecord]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let metrics = PerformanceMetrics(records: records)
        let system = SystemInfo.current()
        NavigationStack {
            CardScroll {
                HStack(spacing: DS.Spacing.stack) {
                    StatCard(symbol: "doc.text", value: metrics.totalTranscripts.formatted(), caption: L("perf.tile.total"))
                    StatCard(symbol: "text.word.spacing", value: metrics.totalWords.formatted(), caption: L("perf.tile.words"))
                }
                if metrics.byModel.isEmpty {
                    EmptyState(symbol: "gauge.with.dots.needle.33percent", text: L("perf.empty"))
                        .padding(.vertical, DS.Spacing.xl)
                }
                ForEach(metrics.byModel) { group in ModelCard(group: group) }
                Card(header: L("perf.system.title")) {
                    DetailRow(title: L("perf.system.device"), value: system.device)
                    CardDivider()
                    DetailRow(title: L("perf.system.version"), value: system.system)
                    CardDivider()
                    DetailRow(title: L("perf.system.memory"), value: system.memory)
                }
            }
            .navigationTitle(L("perf.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L("common.done")) { dismiss() }.fontWeight(.semibold) }
            }
        }
    }
}

private struct ModelCard: View {
    let group: PerformanceMetrics.Group

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack {
                Text(group.name).font(.headline)
                Spacer(minLength: DS.Spacing.s)
                Text(L("perf.group.transcripts", group.count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                Text("\(group.fasterThanRealtime.formatted(.number.precision(.fractionLength(0))))×")
                    .font(.largeTitle.bold().monospacedDigit())
                    .fadesUnderTitle()
                    .foregroundStyle(DS.accentText)
                Text(L("perf.group.faster"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: DS.Spacing.xl) {
                stat(L("perf.group.avgAudio"), formatStatDuration(group.avgAudio))
                stat(L("perf.group.avgProcess"),
                     L("history.seconds", group.avgProcess.formatted(.number.precision(.fractionLength(2)))))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.cardPadding)
        .glassSurface()
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.callout.weight(.medium)).monospacedDigit()
            Text(title).font(.footnote).foregroundStyle(.secondary)
        }
    }
}
