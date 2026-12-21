import Foundation

public struct StorageLoadResult: Sendable {
    public let state: PersistedState
    public let warning: String?
}

public final class AppStorage {
    public let fileURL: URL

    public init(directoryURL: URL? = nil) {
        let directory: URL
        if let directoryURL {
            directory = directoryURL
        } else {
            let applicationSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            directory = applicationSupport.appendingPathComponent("AIHub", isDirectory: true)
        }
        self.fileURL = directory.appendingPathComponent("state.json")
    }

    /// Читает состояние. Повреждённый файл не удаляется: рядом создаётся резервная копия.
    public func loadWithRecovery() -> StorageLoadResult {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return StorageLoadResult(state: PersistedState(), warning: nil)
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let state = try Self.decoder.decode(PersistedState.self, from: data)
            return StorageLoadResult(state: state, warning: nil)
        } catch {
            let backupURL = recoverCorruptedFile()
            let backupNote = backupURL.map { " Резервная копия: \($0.path)" } ?? ""
            let warning = "Не удалось прочитать сохранённые данные (\(error.localizedDescription)). Начинаю с чистого состояния.\(backupNote)"
            return StorageLoadResult(state: PersistedState(), warning: warning)
        }
    }

    public func save(_ state: PersistedState) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(state)
        try data.write(to: fileURL, options: .atomic)
    }

    private func recoverCorruptedFile() -> URL? {
        let fileManager = FileManager.default
        let directory = fileURL.deletingLastPathComponent()
        let stamp = Int(Date().timeIntervalSince1970)
        let backupURL = directory.appendingPathComponent("state.corrupt-\(stamp).json")
        do {
            if fileManager.fileExists(atPath: backupURL.path) {
                try fileManager.removeItem(at: backupURL)
            }
            try fileManager.copyItem(at: fileURL, to: backupURL)
            return backupURL
        } catch {
            return nil
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
