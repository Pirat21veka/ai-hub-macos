import Foundation

enum YandexAdapter {
    static func makeChatRequest(
        config: ProviderConfig,
        apiKey: String,
        model: String,
        messages: [ChatMessage],
        includeUsage: Bool = true
    ) throws -> URLRequest {
        let key = try normalizedAPIKey(apiKey)
        let folderID = try normalizedFolderID(config.folderID)
        let modelURI = try modelURI(from: model, folderID: folderID)

        var compatible = config
        compatible.kind = .openAICompatible
        compatible.extraHeaders = [:]
        var request = try OpenAIAdapter.makeChatRequest(
            config: compatible,
            apiKey: "",
            model: modelURI,
            messages: messages,
            includeUsage: includeUsage
        )

        request.setValue("Api-Key \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(folderID, forHTTPHeaderField: "OpenAI-Project")
        HTTPHeaders.applyExtras(config.extraHeaders, apiKey: key, to: &request)
        return request
    }

    static func makeModelsRequest(
        config: ProviderConfig,
        apiKey: String
    ) throws -> URLRequest {
        let key = try normalizedAPIKey(apiKey)
        let folderID = try normalizedFolderID(config.folderID)

        var compatible = config
        compatible.kind = .openAICompatible
        compatible.extraHeaders = [:]
        var request = try OpenAIAdapter.makeModelsRequest(
            config: compatible,
            apiKey: ""
        )

        request.setValue("Api-Key \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(folderID, forHTTPHeaderField: "OpenAI-Project")
        HTTPHeaders.applyExtras(config.extraHeaders, apiKey: key, to: &request)
        return request
    }

    static func parseModelIDs(from data: Data) throws -> [String] {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw ProviderAPIError.decoding(error.localizedDescription)
        }

        let rawIDs: [String]
        if let dictionary = object as? [String: Any] {
            if let items = dictionary["data"] as? [[String: Any]] {
                rawIDs = items.compactMap { ($0["id"] as? String) ?? ($0["name"] as? String) }
            } else if let items = dictionary["models"] as? [[String: Any]] {
                rawIDs = items.compactMap { ($0["id"] as? String) ?? ($0["name"] as? String) }
            } else if let items = dictionary["data"] as? [String] {
                rawIDs = items
            } else {
                throw ProviderAPIError.decoding("в ответе Yandex нет списка моделей data или models.")
            }
        } else if let items = object as? [[String: Any]] {
            rawIDs = items.compactMap { ($0["id"] as? String) ?? ($0["name"] as? String) }
        } else {
            throw ProviderAPIError.decoding("неожиданный формат списка моделей Yandex.")
        }

        var seen = Set<String>()
        return rawIDs.compactMap { raw in
            var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.hasPrefix("models/") {
                value.removeFirst("models/".count)
            }
            guard !value.isEmpty, seen.insert(value).inserted else { return nil }
            return value
        }
    }

    /// Превращает короткий ID из `/v1/models` в `gpt://<folder>/<model>`, не меняя полный URI.
    static func modelURI(from rawModel: String, folderID: String) throws -> String {
        var value = rawModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            throw ProviderAPIError.invalidRequest("не указан ID модели Yandex.")
        }
        if value.lowercased().hasPrefix("gpt://") {
            return value
        }
        if value.hasPrefix("models/") {
            value.removeFirst("models/".count)
        }
        if value.hasPrefix("/") {
            value.removeFirst()
        }
        guard !value.isEmpty else {
            throw ProviderAPIError.invalidRequest("не указан ID модели Yandex.")
        }
        return "gpt://\(folderID)/\(value)"
    }

    static func normalizedFolderID(_ rawFolderID: String?) throws -> String {
        let value = (rawFolderID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            throw ProviderAPIError.invalidRequest("укажите Folder ID (идентификатор каталога) Yandex Cloud в настройках провайдера.")
        }
        return value
    }

    private static func normalizedAPIKey(_ rawKey: String) throws -> String {
        var value = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("api-key ") {
            value = String(value.dropFirst("api-key ".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if value.lowercased().hasPrefix("bearer ") {
            value = String(value.dropFirst("bearer ".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !value.isEmpty else {
            throw ProviderAPIError.invalidRequest("вставьте API-ключ Yandex Cloud в настройках провайдера.")
        }
        return value
    }
}
