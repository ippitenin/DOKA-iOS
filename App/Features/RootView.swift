import SwiftUI

/// Разделы приложения. Порядок как в сайдбаре Mac-версии, настройки открываются
/// шестерёнкой на главной.
enum AppSection: Int, Hashable {
    case home, history, files, dictionary, dashboard
}

struct RootView: View {
    @EnvironmentObject private var dictation: DictationController
    @State private var section: AppSection = .home
    @State private var homePath = NavigationPath()
    @State private var showSetup = false
    #if DEBUG
    @State private var showKeyboard = false
    #endif

    var body: some View {
        TabView(selection: $section) {
            Tab(value: AppSection.home) {
                NavigationStack(path: $homePath) {
                    HomeView(showSetup: $showSetup) { homePath.append(HomeRoute.settings) }
                        .navigationDestination(for: HomeRoute.self) { _ in SettingsView() }
                }
            } label: {
                Label("DOKA", image: "DokaMark")
            }
            Tab(L("tab.history"), systemImage: "clock.fill", value: AppSection.history) {
                NavigationStack { HistoryView() }
            }
            Tab(L("tab.files"), systemImage: "waveform", value: AppSection.files) {
                NavigationStack { FilesView() }
            }
            Tab(L("tab.dictionary"), systemImage: "character.book.closed.fill", value: AppSection.dictionary) {
                NavigationStack { DictionaryView() }
            }
            Tab(L("tab.dashboard"), systemImage: "chart.line.uptrend.xyaxis", value: AppSection.dashboard) {
                NavigationStack { DashboardView() }
            }
        }
        .recordingAccessory(isShown: dictation.state.isBusy && section != .home)
        .sheet(isPresented: $showSetup) { SetupView() }
        .onChange(of: dictation.wake) { _, wake in
            guard wake == .waiting else { return }
            homePath = NavigationPath()
            showSetup = false
            section = .home
        }
        .onAppear {
            // Чистая установка: про микрофон ещё не спрашивали.
            if SetupStatus.shared.microphone == .undetermined { showSetup = true }
        }
        #if DEBUG
        .task { observeDebugNavigation() }
        .fullScreenCover(isPresented: $showKeyboard) { KeyboardGallery() }
        .fullScreenCover(isPresented: .constant(Demo.state == "typing")) { TypingProbe() }
        #endif
    }

    #if DEBUG
    /// Переходы из отладочной утилиты: нажать на экран симулятора скрипту
    /// нечем, а посмотреть каждый раздел надо.
    private func observeDebugNavigation() {
        for index in 0..<5 {
            KeyboardChannel.observe("com.pitenin.doka.debug.tab\(index)") {
                homePath = NavigationPath()
                showSetup = false
                section = AppSection(rawValue: index) ?? .home
            }
        }
        KeyboardChannel.observe("com.pitenin.doka.debug.settings") {
            section = .home
            homePath = NavigationPath([HomeRoute.settings])
        }
        KeyboardChannel.observe("com.pitenin.doka.debug.setup") { showSetup = true }
        KeyboardChannel.observe("com.pitenin.doka.debug.keyboard") { showKeyboard = true }
    }
    #endif
}

/// Куда уходят с главной.
enum HomeRoute: Hashable {
    case settings
}

private extension View {
    /// Мини-капелька над панелью вкладок. В iOS 26.0 пустая плашка осталась бы
    /// на экране навсегда, поэтому там её нет.
    @ViewBuilder
    func recordingAccessory(isShown: Bool) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isShown) { MiniRecorder() }
        } else {
            self
        }
    }
}
