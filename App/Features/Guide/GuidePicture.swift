import SwiftUI

/// Рисунок к странице справки. Клавиатура и кнопка записи настоящие, поэтому
/// рисунок не устареет вместе с ними.
struct GuidePicture: View {
    let topic: GuideTopic

    var body: some View {
        switch topic {
        case .app: stage { recordButton }
        case .keyboard: keyboard
        case .actionButton: stage { SideButtonPhone() }
        case .control: stage { controls }
        case .files: stage { files }
        case .dictionary: stage { dictionary }
        case .trouble: EmptyView()
        }
    }

    private func stage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity)
            .frame(height: 148)
            .clipped()
            .glassSurface()
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private static let recordLabels = RecordButton.Labels(start: L("dictation.start"), stop: L("dictation.stop"),
                                                          cancel: L("common.cancel"), transcribing: L("dictation.transcribing"))

    private var recordButton: some View {
        RecordButton(phase: .idle, labels: Self.recordLabels, level: { 0 }, onStart: {}, onStop: {}, onCancel: {})
    }

    private var keyboard: some View {
        KeyboardPanel(phase: .idle, message: L("standby.on"), tone: .ready,
                      labels: .init(record: Self.recordLabels, last: "", undo: "", space: L("guide.keyboard.space"),
                                    newLine: "", delete: "", globe: ""),
                      hasLast: true, canUndo: false, showsGlobe: true, level: { 0 }, actions: .init())
            .padding(DS.Spacing.xs)
            .glassSurface()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Кнопка DOKA среди соседок, как в Пункте управления.
    private var controls: some View {
        HStack(spacing: DS.Spacing.l) {
            control("flashlight.off.fill")
            control("mic.fill", isDoka: true)
            control("camera.fill")
        }
    }

    private func control(_ symbol: String, isDoka: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: isDoka ? 30 : 24, weight: .medium))
            .foregroundStyle(isDoka ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            .frame(width: isDoka ? 80 : 64, height: isDoka ? 80 : 64)
            .background(isDoka ? AnyShapeStyle(DS.accent.gradient) : AnyShapeStyle(.primary.opacity(0.08)), in: Circle())
    }

    private var files: some View {
        HStack(spacing: DS.Spacing.l) {
            IconTile(symbol: "waveform", color: DS.Tile.files, size: 64)
            arrow
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                ForEach([96, 80, 104, 56], id: \.self) { width in
                    Capsule().fill(.primary.opacity(0.3)).frame(width: width, height: 8)
                }
            }
        }
    }

    private var dictionary: some View {
        HStack(spacing: DS.Spacing.m) {
            Text(L("dictionary.from.example")).foregroundStyle(.secondary).strikethrough()
            arrow
            Text(L("dictionary.to.example")).fontWeight(.semibold)
        }
        .font(.title2)
    }

    private var arrow: some View {
        Image(systemName: "arrow.forward").font(.title3.weight(.semibold)).foregroundStyle(DS.accentText)
    }
}

/// Верхний левый угол iPhone: рука показывает на кнопку действия, на острове
/// идёт запись.
private struct SideButtonPhone: View {
    private static let width: CGFloat = 190
    private static let corner: CGFloat = 40

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
        shape
            .fill(LinearGradient(colors: DS.Aurora.cosmic, startPoint: .top, endPoint: .bottom))
            .strokeBorder(.white.opacity(0.22), lineWidth: 2)
            .overlay(alignment: .top) { island.padding(.top, DS.Spacing.m) }
            .overlay(alignment: .topLeading) { button.offset(x: -5, y: 62) }
            .frame(width: Self.width, height: 320)
            // Середина у телефона с рукой вместе, низ уходит за край.
            .offset(x: 26, y: 96)
    }

    private var island: some View {
        HStack(spacing: 0) {
            DokaLogoMark(size: 15)
            Spacer()
            Text("0:07").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
        }
        .padding(.horizontal, DS.Spacing.s)
        .frame(width: 118, height: 28)
        .background(.black, in: Capsule())
    }

    private var button: some View {
        Capsule()
            .fill(DS.accent)
            .frame(width: 6, height: 34)
            .shadow(color: DS.accent.opacity(0.9), radius: 8)
            .overlay(alignment: .trailing) {
                Image(systemName: "hand.point.right.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(DS.accentText)
                    .fixedSize()
                    .offset(x: -14)
            }
    }
}
