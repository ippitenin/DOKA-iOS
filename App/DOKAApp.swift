import AVFoundation
import SwiftUI

@main
struct DOKAApp: App {
    @StateObject private var settings = SettingsStore.shared
    @StateObject private var dictation = DictationController()
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                NavigationStack { DictationView() }
                    .tag(0)
                    .tabItem { Label(L("tab.dictation"), systemImage: "mic") }
                NavigationStack { HistoryView() }
                    .tag(1)
                    .tabItem { Label(L("tab.history"), systemImage: "clock") }
                NavigationStack { FilesView() }
                    .tag(2)
                    .tabItem { Label(L("tab.files"), systemImage: "waveform") }
                NavigationStack { DashboardView() }
                    .tag(3)
                    .tabItem { Label(L("tab.dashboard"), systemImage: "chart.bar") }
                NavigationStack { SettingsView() }
                    .tag(4)
                    .tabItem { Label(L("tab.settings"), systemImage: "gearshape") }
            }
            .environmentObject(settings)
            .environmentObject(dictation)
            .environmentObject(dictation.standby)
            .task {
                await requestMicrophoneIfNeeded()
                resumeStandbyIfWanted()
                await dictation.prepareActiveEngine()
            }
            .onChange(of: settings.engineID) { _, _ in
                Task { await dictation.prepareActiveEngine() }
            }
            .onOpenURL { url in handle(url) }
            #if DEBUG
            // Переключение вкладок из отладочной утилиты: тапать по симулятору
            // из скрипта нечем, а посмотреть каждый экран надо.
            .task {
                for index in 0..<5 {
                    KeyboardChannel.observe("com.pitenin.doka.debug.tab\(index)") {
                        tab = index
                    }
                }
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            DebugLog.write("экран: \(phase), дежурство в настройках: \(settings.keepAlive)")
            switch phase {
            case .active:
                resumeStandbyIfWanted()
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
    /// `doka://stop` — только заканчивает. Пригодно для «Ярлыков» и кнопки
    /// действия, а в отладочной сборке — ещё и для проверки из скрипта.
    private func handle(_ url: URL) {
        switch url.host {
        case "dictate":
            dictation.toggle()
        case "stop":
            dictation.stopIfRecording()
        #if DEBUG
        case "selftest":
            let phrase = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "text" })?.value
                ?? "Проверка связи, раз два три"
            Task {
                let result = await SelfTest.run(engineID: settings.engineID, phrase: phrase)
                NSLog("[DOKA.selftest] %@", result)
                dictation.reportSelfTest(result)
            }
        case "bench":
            Task { dictation.reportSelfTest(await SelfTest.bench(engineID: settings.engineID)) }
        #endif
        default:
            break
        }
    }

    private func requestMicrophoneIfNeeded() async {
        guard AVAudioApplication.shared.recordPermission == .undetermined else { return }
        _ = await AVAudioApplication.requestRecordPermission()
    }
}
