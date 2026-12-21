import Foundation

enum GeminiAdapter {
    private struct Part: Encodable {
        let text: String
    }

    private struct Content: Encodable {
        let role: String?
        let parts: [Part]
    }

    private struct ChatBody: Encodable {
        let contents: [Content]
        let systemInstruction: Content?
    }

    private struct ModelsResponse: Decodable {
        struct Model: Decodable {
            let name: String
            let supportedGenerationMethods: [String]?
        }

        let models: [Model]?
    }

    static func makeChatRequest(
        config: ProviderConfig,
        apiKey: String,
        model: String,
        messages: [ChatMessage]
    ) throws -> URLRequest {
        let prepared = try prepareMessages(messages)
        let cleanModel = cleanedModelName(model)
        let path = APIEndpoint.geminiPath(
            baseURL: config.baseURL,
            ["models", "\(cleanModel):streamGenerateContent"]
        )
        let url = try APIEndpoint.append(
            baseURL: config.baseURL,
            pathComponents: path,
            queryItems: [URLQueryItem(name: "alt", value: "sse")]
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        }
        request.httpBody = try JSONEncoder().encode(
            ChatBody(contents: prepared.contents, systemInstruction: prepared.system)
        )
        HTTPHeaders.applyExtras(config.extraHeaders, apiKey: apiKey, to: &request)
        return request
    }

    static func makeModelsRequest(config: ProviderConfig, apiKey: String) throws -> URLRequest {
        let path = APIEndpoint.geminiPath(baseURL: config.baseURL, ["models"])
        let url = try APIEndpoint.append(
            baseURL: config.baseURL,
            pathComponents: path,
            queryItems: [URLQueryItem(name: "pageSize", value: "1000")]
        )
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        }
        HTTPHeaders.applyExtras(config.extraHeaders, apiKey: apiKey, to: &request)
        return request
    }

    static func parseModelIDs(from data: Data) throws -> [String] {
        let response: ModelsResponse
        do {
            response = try JSONDecoder().decode(ModelsResponse.self, from: data)
        } catch {
            throw ProviderAPIError.decoding(error.localizedDescription)
        }
        guard let models = response.models else {
            throw ProviderAPIError.decoding("в ответе нет поля models со списком моделей.")
        }

        var seen = Set<String>()
        return models.compactMap { model in
            if let methods = model.supportedGenerationMethods,
               !methods.contains("generateContent") {
                return nil
            }
            let id = cleanedModelName(model.name).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, seen.insert(id).inserted else { return nil }
            return id
        }
    }

    private static func cleanedModelName(_ name: String) -> String {
        var result = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("models/") {
            result.removeFirst("models/".count)
        }
        return result
    }

    private static func prepareMessages(
        _ messages: [ChatMessage]
    ) throws -> (contents: [Content], system: Content?) {
        var systemParts: [String] = []
        var contents: [Content] = []

        for message in messages {
            let text = message.content
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            if message.role == .system {
                systemParts.append(text)
                continue
            }

            let role = message.role == .assistant ? "model" : "user"
            if let last = contents.last, last.role == role {
                contents[contents.count - 1] = Content(
                    role: role,
                    parts: last.parts + [Part(text: text)]
                )
            } else {
                contents.append(Content(role: role, parts: [Part(text: text)]))
            }
        }

        guard !contents.isEmpty else {
            throw ProviderAPIError.invalidRequest("в диалоге нет сообщений пользователя или ассистента.")
        }
        if contents.first?.role == "model" {
            throw ProviderAPIError.invalidRequest("диалог должен начинаться с сообщения пользователя.")
        }

        let system = systemParts.isEmpty
            ? nil
            : Content(role: nil, parts: [Part(text: systemParts.joined(separator: "\n\n"))])
        return (contents, system)
    }
}
