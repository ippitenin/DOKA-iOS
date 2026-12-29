import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Диктовка на острове и на экране блокировки. Места у частей постоянные:
/// слева лепестки, справа время или знак, снизу кнопки или текст.
///
/// Анимаций у острова почти нет: система рисует его снимками, а частые
/// обновления запрещает. Живая волна остаётся в приложении и клавиатуре.
struct DictationIsland: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DictationActivity.self) { context in
            IslandCard(look: Look(phase: context.state, isStale: context.isStale))
                .padding(DS.Spacing.l)
                .activityBackgroundTint(DS.Aurora.cosmic[1].opacity(0.88))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let look = Look(phase: context.state, isStale: context.isStale)
            return DynamicIsland {
                // Рядом с камерой русской подписи тесно, камера срезала бы её
                // конец. Поэтому всё содержимое стоит под ней одной карточкой.
                DynamicIslandExpandedRegion(.bottom) {
                    IslandCard(look: look).padding(.horizontal, DS.Spacing.xs)
                }
            } compactLeading: {
                DokaLogoMark(size: 17, tint: look.markTint).padding(.leading, 2)
            } compactTrailing: {
                CompactTrailing(look: look)
            } minimal: {
                DokaLogoMark(size: 15, tint: look.markTint)
            }
            .keylineTint(DS.accent)
        }
    }
}

/// Раскрытый остров и экран блокировки: подпись, время и под ними дело.
private struct IslandCard: View {
    let look: Look

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(spacing: DS.Spacing.s) {
                DokaLogoMark(size: 20, tint: look.markTint)
                Text(look.title).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: DS.Spacing.s)
                Trailing(look: look)
            }
            .font(.headline)
            Bottom(look: look)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Состояние глазами острова.
struct Look {
    let phase: DictationActivity.Phase
    /// Приложения уже нет, и показанному верить нельзя.
    let isStale: Bool

    var title: String {
        if isStale { return L("island.asleep") }
        switch phase {
        case .standby: return L("island.standby")
        case .recording: return L("island.recording")
        case .transcribing: return L("island.transcribing")
        case .done(_, let copied): return copied ? L("island.copied") : L("island.done")
        case .failed: return L("island.failed")
        }
    }

    /// nil: обычный персиковый.
    var markTint: Color? {
        if isStale { return .gray }
        if case .failed = phase { return DS.Tone.warning }
        return phase == .transcribing ? DS.Tone.transcribing : nil
    }

    var symbol: (name: String, tint: Color)? {
        if isStale { return ("moon.zzz.fill", .gray) }
        switch phase {
        case .transcribing: return ("waveform", DS.Tone.transcribing)
        case .done: return ("checkmark.circle.fill", DS.Tone.ready)
        case .failed: return ("exclamationmark.triangle.fill", DS.Tone.warning)
        case .standby, .recording: return nil
        }
    }
}

/// Справа от подписи: время записи, конец дежурства или знак.
private struct Trailing: View {
    let look: Look

    var body: some View {
        if let symbol = look.symbol {
            Image(systemName: symbol.name).foregroundStyle(symbol.tint).accessibilityHidden(true)
        } else if case .recording(let since) = look.phase {
            Clock(since: since).frame(width: 64)
        } else if case .standby(let until) = look.phase {
            Text(L("island.until", until.formatted(date: .omitted, time: .shortened)))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// На свёрнутом острове часов нет: рядом с системными «17:40» читалось бы как
/// текущее время.
private struct CompactTrailing: View {
    let look: Look

    var body: some View {
        if let symbol = look.symbol {
            Image(systemName: symbol.name).font(.footnote).foregroundStyle(symbol.tint)
        } else if case .recording(let since) = look.phase {
            Clock(since: since).font(.footnote.weight(.semibold)).frame(width: 40)
        } else {
            Circle().fill(DS.Tone.ready).frame(width: 7, height: 7).padding(.trailing, 2)
        }
    }
}

/// Время записи. Система тикает сама, приложение для этого не нужно.
private struct Clock: View {
    let since: Date

    var body: some View {
        // У системного таймера ширина под часы, поэтому место задаём сами.
        Text(timerInterval: since...since.addingTimeInterval(3600), countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .foregroundStyle(DS.accent)
    }
}

private struct Bottom: View {
    let look: Look

    var body: some View {
        Group {
            if look.isStale {
                note(L("island.asleep.note"))
            } else {
                switch look.phase {
                case .standby:
                    HStack(spacing: DS.Spacing.s) {
                        IslandButton(title: L("island.turnOff"), intent: EndStandbyIntent())
                        IslandButton(title: L("intent.dictate.title"), symbol: "mic.fill", isMain: true, intent: ToggleDictationIntent())
                    }
                case .recording:
                    HStack(spacing: DS.Spacing.s) {
                        IslandButton(title: L("intent.cancel.title"), intent: CancelDictationIntent())
                        IslandButton(title: L("intent.stop.title"), symbol: "checkmark", isMain: true, intent: StopDictationIntent())
                    }
                case .transcribing: note(L("island.transcribing.note"))
                case .done(let text, _): note(text)
                case .failed(let message): note(message)
                }
            }
        }
        // Одна высота у всех состояний: остров не прыгает под пальцем.
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.72))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct IslandButton<Intent: AppIntent>: View {
    let title: String
    var symbol: String?
    var isMain = false
    let intent: Intent

    var body: some View {
        Button(intent: intent) {
            HStack(spacing: DS.Spacing.xs) {
                if let symbol { Image(systemName: symbol).font(.footnote.weight(.bold)) }
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isMain ? AnyShapeStyle(LinearGradient(colors: [DS.accent, DS.coral], startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(.white.opacity(0.16)), in: Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
