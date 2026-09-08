import SwiftUI
import UIKit
import AVFoundation

@main
struct SpikeApp: App {
    @StateObject private var model = SpikeModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .onOpenURL { url in
                    model.log("📲 openURL: \(url.absoluteString)")
                    if url.host == "dictate" { model.deliverResult(trigger: "URL") }
                }
        }
    }
}

@MainActor
final class SpikeModel: ObservableObject {
    @Published var lines: [String] = ["Готов. Проверяем канал до клавиатуры."]
    @Published var sessionHeld = false

    private let engine = AVAudioEngine()

    init() {
        // H2: клавиатура сигналит живому в фоне приложению — переключения экрана нет вовсе.
        DarwinChannel.observe(DarwinChannel.keyboardRequest) { [weak self] in
            self?.log("📨 Darwin: запрос от клавиатуры")
            self?.deliverResult(trigger: "Darwin")
        }
    }

    func log(_ text: String) {
        let stamp = Date().formatted(date: .omitted, time: .standard)
        lines.append("[\(stamp)] \(text)")
    }

    /// Имитация готового результата распознавания.
    func deliverResult(trigger: String) {
        let text = "Проверка канала через \(trigger), \(Date().formatted(date: .omitted, time: .standard))"
        UIPasteboard.general.setItems(
            [[UTTypeUTF8PlainText: text]],
            options: [.expirationDate: Date().addingTimeInterval(120)]
        )
        log("📋 положил в буфер: «\(text)»")
        DarwinChannel.post(DarwinChannel.dictationDone)
        log("📤 послал Darwin «готово», changeCount = \(UIPasteboard.general.changeCount)")
    }

    /// H5: живёт ли приложение в фоне, пока держит аудиосессию.
    func toggleSession() {
        if sessionHeld { stopSession() } else { startSession() }
    }

    private func startSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.allowBluetoothHFP, .defaultToSpeaker, .duckOthers])
            try session.setActive(true)                     // строго ДО engine.start()
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            log("🎙 формат входа: \(Int(format.sampleRate)) Гц, \(format.channelCount) кан.")
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { _, _ in }
            try engine.start()
            sessionHeld = true
            log("🟢 аудиосессия поднята — приложение должно жить в фоне")
        } catch {
            log("🔴 сессия не поднялась: \(error.localizedDescription)")
        }
    }

    private func stopSession() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        sessionHeld = false
        log("⚪️ аудиосессия отпущена")
    }
}

private let UTTypeUTF8PlainText = "public.utf8-plain-text"

struct ContentView: View {
    @EnvironmentObject private var model: SpikeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("DOKA Spike").font(.largeTitle.bold())
            Text("Канал «клавиатура ↔ приложение» без App Group")
                .font(.subheadline).foregroundStyle(.secondary)

            Button {
                model.deliverResult(trigger: "кнопки")
            } label: {
                Label("Имитировать диктовку", systemImage: "mic.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                model.toggleSession()
            } label: {
                Label(model.sessionHeld ? "Отпустить аудиосессию" : "Держать аудиосессию",
                      systemImage: model.sessionHeld ? "stop.circle" : "waveform")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding()
    }
}
