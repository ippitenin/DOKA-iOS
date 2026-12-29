#if DEBUG
import Foundation

/// Нарисованная диктовка для снимков и тестов интерфейса и просьбы скриптов.
/// В релизной сборке этого файла нет.
extension DictationController {
    /// Просьбы от `dokactl` и `devicectl`, см. «Отладка на телефоне» в CLAUDE.md.
    func listenToScripts() {
        showDemoState(Demo.state)
        if let phase = Demo.island {
            // Показать остров можно, только когда приложение уже на экране.
            Task {
                try? await Task.sleep(for: .seconds(1))
                island.show(phase)
            }
        }
        // Прогон движка на синтезированной речи.
        KeyboardChannel.observe("com.pitenin.doka.debug.selftest") { [weak self] in
            Task { await self?.selfTest(phrase: SelfTest.phrase) }
        }
        // Та же диктовка, что просит клавиатура, но без ящика: для проверки
        // из скрипта и с Mac.
        KeyboardChannel.observe("com.pitenin.doka.debug.dictate") { [weak self] in
            DebugLog.write("пришла отладочная просьба начать")
            self?.startRecording(origin: .keyboard(request: nil))
        }
        // Замер на записях из Documents/bench.
        KeyboardChannel.observe("com.pitenin.doka.debug.bench") { [weak self] in
            Task { await self?.bench() }
        }
    }

    /// Результат самопроверки виден там же, где результат диктовки.
    func selfTest(phrase: String) async {
        let result = await SelfTest.run(engineID: settings.engineID, phrase: phrase)
        NSLog("[DOKA.selftest] %@", result)
        show(text: result, copied: false)
    }

    func bench() async { show(text: await SelfTest.bench(engineID: settings.engineID), copied: false) }

    // MARK: - Нарисованная диктовка

    /// Микрофон не включается, голос изображает синус.
    private func showDemoState(_ name: String?) {
        switch name {
        case "recording": transition(to: .recording(startedAt: Date().addingTimeInterval(-12)))
        case "transcribing": transition(to: .transcribing)
        case "error": transition(to: .error(message: L("error.emptyText")))
        default: return
        }
        drawDemoVoice()
    }

    func startDemoRecording() {
        transition(to: .recording(startedAt: Date()))
        drawDemoVoice()
    }

    /// Те же состояния и та же отдача, что у настоящей.
    func finishDemoRecording() {
        Haptics.play(.stop)
        transition(to: .transcribing)
        let gen = generation
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard generation == gen else { return }
            if Demo.fails { return fail(L("error.emptyText"), origin: .inApp) }
            show(text: Demo.text, copied: true)
            Haptics.play(.success)
            transition(to: .idle)
        }
    }

    private func drawDemoVoice() {
        Task { [weak self] in
            var time = 0.0
            while let self, self.state.isBusy {
                self.voice.value = Float(0.62 + 0.3 * sin(time * 5) * sin(time * 1.7))
                time += 1 / 30
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }
}
#endif
