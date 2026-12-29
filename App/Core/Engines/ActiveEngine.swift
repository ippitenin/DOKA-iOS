import Foundation

/// Движок, выбранный в настройках: готов ли он и что для этого нужно.
@MainActor
final class ActiveEngine: ObservableObject {
    static let shared = ActiveEngine(settings: .shared)

    /// Обновляется по событию, а не из тела вью: у сетевого движка внутри чтение
    /// Keychain, на каждый кадр это дорого.
    @Published private(set) var readiness: EngineReadiness

    private let settings: SettingsStore
    private let engines: @MainActor (SpeechEngineID) -> any SpeechEngine
    /// Идущие подготовки. Второй вызов присоединяется к первой, иначе модель
    /// грузилась бы дважды.
    private var preparations: [SpeechEngineID: Task<Void, Never>] = [:]

    init(settings: SettingsStore,
         engines: @escaping @MainActor (SpeechEngineID) -> any SpeechEngine = SpeechEngineFactory.engine(for:)) {
        self.settings = settings
        self.engines = engines
        // Сразу, до первого кадра: иначе при запуске мигала «Подготовка…».
        readiness = engines(settings.engineID).readiness
    }

    var current: any SpeechEngine { engines(settings.engineID) }

    func refresh() {
        let fresh = current.readiness
        if fresh != readiness { readiness = fresh }
    }

    /// Качает языковые ассеты или модель, прогревает. Зовётся при выходе на
    /// экран и при смене движка: без этого Apple-движок навсегда остаётся в
    /// состоянии «проверяю». Большую модель качает только по кнопке
    /// (`download`).
    func prepare(download: Bool = false) async {
        replaceUnsupported()
        refresh()
        let engine = current
        if case .ready = readiness { return }
        if engine.needsConsentToDownload, !download { return }

        let preparation = preparation(of: engine)
        // Ход загрузки движок сам не публикует, поэтому спрашиваем его. Всегда
        // выбранный: пока один готовится, человек мог перейти на другой.
        let progress = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                refresh()
            }
        }
        await preparation.value
        progress.cancel()
        refresh()
    }

    /// Загрузить модель, пока человек говорит: у готового движка она может ещё
    /// лежать на диске.
    func warmUp() { _ = preparation(of: current) }

    private func preparation(of engine: any SpeechEngine) -> Task<Void, Never> {
        if let running = preparations[engine.id] { return running }
        let task = Task {
            try? await engine.prepare()
            preparations[engine.id] = nil
            refresh()
        }
        preparations[engine.id] = task
        return task
    }

    /// Движок может быть недоступен на этом устройстве: системного нет в
    /// симуляторе, локальные модели CoreML там тоже не читает. Переезжаем на
    /// первый работающий, иначе приложение встречает нерабочей кнопкой.
    private func replaceUnsupported() {
        guard case .unsupported = current.readiness else { return }
        for candidate in SpeechEngineID.allCases where candidate != settings.engineID {
            if case .unsupported = engines(candidate).readiness { continue }
            settings.engineID = candidate
            return
        }
    }
}
