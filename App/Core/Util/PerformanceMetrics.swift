import Foundation

/// Сведения о телефоне для экрана анализа скорости.
struct SystemInfo {
    /// Код модели, «iPhone16,1»: торгового названия система не отдаёт.
    let device: String
    let system: String
    let memory: String

    static func current() -> SystemInfo {
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return SystemInfo(
            device: machine,
            system: "iOS \(version.majorVersion).\(version.minorVersion)"
                + (version.patchVersion > 0 ? ".\(version.patchVersion)" : ""),
            memory: ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory),
                                              countStyle: .memory)
        )
    }
}

/// Агрегаты производительности по выборке записей (экран Analyze).
/// Чистый value-type — тестопригоден (как `DashboardMetrics`).
struct PerformanceMetrics {
    let records: [TranscriptionRecord]

    init(records: [TranscriptionRecord]) { self.records = records }

    var totalTranscripts: Int { records.count }
    var totalWords: Int { records.reduce(0) { $0 + $1.text.dokaWordCount } }

    /// «Анализируемые» — есть и время распознавания, и длительность.
    /// Старые записи без latency сюда не попадают.
    var analyzable: [TranscriptionRecord] {
        records.filter { ($0.transcriptionTime ?? 0) > 0 && $0.duration > 0 }
    }
    var analyzableCount: Int { analyzable.count }

    var byModel: [Group] { grouped { $0.model ?? "—" } }
    var byProvider: [Group] { grouped { $0.provider ?? "—" } }

    private func grouped(by key: (TranscriptionRecord) -> String) -> [Group] {
        var buckets: [String: [TranscriptionRecord]] = [:]
        for r in analyzable { buckets[key(r), default: []].append(r) }
        return buckets
            .map { name, recs in
                Group(
                    name: name,
                    count: recs.count,
                    totalAudio: recs.reduce(0) { $0 + $1.duration },
                    totalProcess: recs.reduce(0) { $0 + ($1.transcriptionTime ?? 0) },
                    words: recs.reduce(0) { $0 + $1.text.dokaWordCount }
                )
            }
            .sorted { $0.count > $1.count }
    }

    /// Группа по модели/провайдеру.
    struct Group: Identifiable {
        var id: String { name }
        let name: String
        let count: Int
        let totalAudio: TimeInterval
        let totalProcess: TimeInterval
        let words: Int

        /// «X× быстрее реального времени» = суммарное аудио / суммарное время распознавания.
        var fasterThanRealtime: Double { totalProcess > 0 ? totalAudio / totalProcess : 0 }
        var avgAudio: TimeInterval { count > 0 ? totalAudio / Double(count) : 0 }
        var avgProcess: TimeInterval { count > 0 ? totalProcess / Double(count) : 0 }
    }
}
