import SwiftUI

/// Дашборд диктовки. Все вычисления — в перенесённом `DashboardMetrics`,
/// экран только рисует. График — на Canvas, как в macOS-версии.
struct DashboardView: View {
    @ObservedObject private var stats = StatsStore.shared

    private var metrics: DashboardMetrics {
        DashboardMetrics(snapshot: stats.snapshot, typingSpeedWPM: 0)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if metrics.hasData {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        Tile(title: L("dashboard.words"), value: "\(metrics.totalWords)")
                        Tile(title: L("dashboard.sessions"), value: "\(metrics.totalSessions)")
                        Tile(title: L("dashboard.duration"),
                             value: formatStatDuration(metrics.totalDuration))
                        Tile(title: L("dashboard.pace"),
                             value: "\(Int(metrics.speechWPM.rounded())) \(L("dashboard.wpm"))")
                    }
                    DailyWordsChart(days: stats.recentDays(30))
                        .frame(height: 160)
                } else {
                    ContentUnavailableView(L("dashboard.empty"), systemImage: "chart.bar")
                        .padding(.top, 60)
                }
            }
            .padding()
        }
        .dsScreen()
        .navigationTitle(L("tab.dashboard"))
    }
}

private struct Tile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Слова по дням. Swift Charts намеренно не берём — как и в macOS-версии,
/// столбики рисуются вручную, это дешевле и полностью управляемо.
private struct DailyWordsChart: View {
    let days: [(date: Date, bucket: StatsDayBucket)]

    var body: some View {
        Canvas { context, size in
            let maxWords = max(days.map { $0.bucket.words }.max() ?? 0, 1)
            let step = size.width / CGFloat(max(days.count, 1))
            let barWidth = max(step * 0.6, 1)
            for (index, day) in days.enumerated() {
                let height = size.height * CGFloat(day.bucket.words) / CGFloat(maxWords)
                let rect = CGRect(x: CGFloat(index) * step + (step - barWidth) / 2,
                                  y: size.height - height,
                                  width: barWidth,
                                  height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2),
                             with: .style(.tint))
            }
        }
    }
}
