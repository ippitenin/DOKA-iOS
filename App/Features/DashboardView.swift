import SwiftUI

/// Дашборд: насколько голос быстрее печати, шесть показателей и слова по дням.
/// Числа считает `DashboardMetrics`, общий с Mac-версией.
struct DashboardView: View {
    @ObservedObject private var stats = StatsStore.shared
    @EnvironmentObject private var settings: SettingsStore
    @State private var showTest = false

    private var metrics: DashboardMetrics {
        DashboardMetrics(snapshot: stats.snapshot, typingSpeedWPM: settings.typingSpeedWPM)
    }

    var body: some View {
        let metrics = metrics
        CardScroll {
            if metrics.hasData {
                hero(metrics)
                grid(metrics)
                TrendCard(days: stats.recentDays(30))
                if metrics.hasTypingTest { retake }
            }
        }
        .overlay {
            if !metrics.hasData { EmptyState(symbol: "chart.bar.xaxis", text: L("dashboard.empty")) }
        }
        .navigationTitle(L("tab.dashboard"))
        .sheet(isPresented: $showTest) { TypingTestView() }
    }

    // MARK: - Главное

    @ViewBuilder
    private func hero(_ metrics: DashboardMetrics) -> some View {
        if let multiplier = metrics.speedMultiplier, let saved = metrics.timeSaved {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(L("dashboard.hero.faster", multiplier.formatted(.number.precision(.fractionLength(1)))))
                    .font(.title.bold())
                    .fadesUnderTitle()
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("dashboard.hero.saved", formatStatDuration(saved)))
                    .font(.title3)
                    .foregroundStyle(DS.accentText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.l)
            .glassSurface()
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Label(L("dashboard.hero.callout.title"), systemImage: "timer")
                    .font(.headline)
                    .labelStyle(TintedIconLabelStyle())
                Text(L("dashboard.hero.callout.subtitle"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button { showTest = true } label: { Text(L("dashboard.test.run")).frame(maxWidth: .infinity) }
                    .dsProminentButton()
                    .accessibilityIdentifier("dashboard.test")
            }
            .padding(DS.Spacing.l)
            .glassSurface()
        }
    }

    // MARK: - Показатели

    private func grid(_ metrics: DashboardMetrics) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.stack), count: 2),
                  spacing: DS.Spacing.stack) {
            StatCard(symbol: "text.word.spacing", value: metrics.totalWords.formatted(), caption: L("dashboard.metric.words"))
            StatCard(symbol: "waveform", value: metrics.totalSessions.formatted(), caption: L("dashboard.metric.sessions"))
            StatCard(symbol: "gauge.with.dots.needle.67percent", value: speed(metrics.speechWPM),
                     caption: L("dashboard.metric.speechWPM"))
            StatCard(symbol: "text.alignleft", value: Int(metrics.avgWordsPerSession.rounded()).formatted(),
                     caption: L("dashboard.metric.avgWords"))
            StatCard(symbol: "clock", value: formatStatDuration(metrics.totalDuration), caption: L("dashboard.metric.totalTime"))
            if let typing = metrics.typingTimeSeconds {
                StatCard(symbol: "keyboard", value: formatStatDuration(typing), caption: L("dashboard.metric.typingTime"))
            } else {
                Button { showTest = true } label: {
                    StatCard(symbol: "lock.fill", value: "—", caption: L("dashboard.metric.typingTime"), interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("dashboard.test.run"))
            }
        }
    }

    private func speed(_ wpm: Double) -> String { "\(Int(wpm.rounded())) \(L("dashboard.unit.wpm"))" }

    private var retake: some View {
        Button { showTest = true } label: {
            CardLink(title: L("dashboard.test.retake"), value: speed(settings.typingSpeedWPM))
                .glassSurface(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard.test")
    }
}

private struct TintedIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DS.Spacing.s) {
            configuration.icon.foregroundStyle(DS.accentText)
            configuration.title
        }
    }
}

/// Один показатель: символ, крупное число, подпись. Все карточки одной высоты.
struct StatCard: View {
    let symbol: String
    let value: String
    let caption: String
    var interactive = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.accentText)
                .frame(height: 20)
                .padding(.bottom, DS.Spacing.xs)
                .accessibilityHidden(true)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(DS.Spacing.cardPadding)
        .glassSurface(interactive: interactive)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stat")
    }
}

/// Слова по дням за 30 дней. Ведёшь пальцем, и в шапке карточки появляется
/// выбранный день: место под него занято заранее, ничего не всплывает поверх.
private struct TrendCard: View {
    let days: [(date: Date, bucket: StatsDayBucket)]
    @State private var selected: Int?

    private static let height: CGFloat = 120
    private var peak: Int { max(days.map(\.bucket.words).max() ?? 0, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("dashboard.trend.title")).font(.headline)
                Text(caption)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(selected == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(DS.accentText))
            }
            chart
            HStack {
                Text(L("dashboard.trend.start"))
                Spacer()
                Text(L("dashboard.trend.today"))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.cardPadding)
        .glassSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("dashboard.trend.title"))
        .accessibilityValue(L("dashboard.trend.best", peak.formatted()))
        .accessibilityIdentifier("dashboard.trend")
    }

    private var caption: String {
        guard let selected, days.indices.contains(selected) else { return L("dashboard.trend.best", peak.formatted()) }
        let day = days[selected]
        return "\(day.date.formatted(.dateTime.day().month(.wide))), \(L("dashboard.trend.words", day.bucket.words))"
    }

    private var chart: some View {
        Canvas { context, size in
            let slot = size.width / CGFloat(max(days.count, 1))
            let width = min(8, slot * 0.62)
            for (index, day) in days.enumerated() {
                let isEmpty = day.bucket.words == 0
                // Пустой день остаётся низкой меткой, иначе график из одного
                // дня выглядел бы случайной палкой.
                let height = isEmpty ? 3 : max(width, CGFloat(day.bucket.words) / CGFloat(peak) * size.height)
                let rect = CGRect(x: slot * (CGFloat(index) + 0.5) - width / 2, y: size.height - height,
                                  width: width, height: height)
                context.opacity = selected == nil || selected == index ? 1 : 0.35
                let shading: GraphicsContext.Shading = isEmpty
                    ? .color(.primary.opacity(0.16))
                    : .linearGradient(Gradient(colors: [DS.accent, DS.accent.opacity(0.55)]),
                                      startPoint: CGPoint(x: rect.midX, y: rect.minY),
                                      endPoint: CGPoint(x: rect.midX, y: rect.maxY))
                context.fill(Path(roundedRect: rect, cornerRadius: min(width, height) / 2, style: .continuous), with: shading)
            }
        }
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .gesture(ScrubGesture(onMove: { fraction in
            let index = min(days.count - 1, max(0, Int(fraction * CGFloat(days.count))))
            guard index != selected else { return }
            selected = index
            Haptics.play(.selection)
        }, onEnd: { selected = nil }))
    }
}

/// Палец по графику. Ведёт только горизонтальное движение, вертикальное
/// остаётся прокрутке страницы.
private struct ScrubGesture: UIGestureRecognizerRepresentable {
    /// Доля ширины под пальцем, 0…1.
    let onMove: (CGFloat) -> Void
    let onEnd: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed:
            guard let view = pan.view, view.bounds.width > 0 else { return }
            onMove(context.converter.localLocation.x / max(context.coordinator.width(of: view), 1))
        default:
            onEnd()
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func width(of view: UIView) -> CGFloat { view.bounds.width }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
    }
}
