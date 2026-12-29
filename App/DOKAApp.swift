import SwiftUI

@main
struct DOKAApp: App {
    @StateObject private var settings = SettingsStore.shared
    @StateObject private var dictation = DictationController.shared
    @StateObject private var engine = ActiveEngine.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Команда может запустить DOKA без экрана, и ждать первого кадра нельзя.
        _ = DictationController.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(dictation)
                .environmentObject(engine)
                .environmentObject(dictation.standby)
                .tint(DS.accentText)
                .task {
                    resumeStandbyIfWanted()
                    TranscriptHistoryStore.shared.resumePendingJobs()
                }
                .onChange(of: settings.engineID) { _, _ in Task { await engine.prepare() } }
                .onOpenURL { url in handle(url) }
        }
        .onChange(of: scenePhase) { _, phase in
            DebugLog.write("экран: \(phase), дежурство в настройках: \(settings.keepAlive)")
            switch phase {
            case .active:
                SetupStatus.shared.refresh()
                TextDelivery.retryCopy()
                if let days = settings.audioRetention.days { HistoryStore.shared.pruneAudio(olderThan: days) }
                resumeStandbyIfWanted()
                // В фоне движок могли отпустить, без подготовки первая
                // диктовка после возвращения сорвалась бы.
                Task { await engine.prepare() }
            case .background where !dictation.standby.isActive:
                // Уход в фон без дежурства — отпускаем движки: на телефоне
                // память отбирают жёстче, чем на Mac.
                SpeechEngineFactory.releaseAll()
            default:
                break
            }
        }
    }

    /// Открыть приложение достаточно, чтобы дежурство началось заново.
    private func resumeStandbyIfWanted() {
        guard settings.keepAlive else { return }
        dictation.standby.resume()
    }

    /// Внешнее управление: `doka://dictate` начинает или заканчивает диктовку,
    /// `doka://stop` только заканчивает, `doka://standby` включает дежурство, его
    /// зовёт клавиатура. В отладочной сборке есть ещё проверки из скрипта.
    private func handle(_ url: URL) {
        switch url.host {
        case "dictate":
            dictation.toggle()
        case "stop":
            dictation.stopIfRecording()
        case KeyboardChannel.wakeURL.host:
            dictation.wakeForKeyboard()
        #if DEBUG
        case "selftest":
            let phrase = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "text" })?.value
            Task { await dictation.selfTest(phrase: phrase ?? SelfTest.phrase) }
        case "bench":
            Task { await dictation.bench() }
        #endif
        default:
            break
        }
    }
}
