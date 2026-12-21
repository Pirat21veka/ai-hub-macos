import Foundation

enum AnthropicAdapter {
    static let apiVersion = "2023-06-01"

    private struct WireMessage: Encodable {
        let role: String
        var content: String
    }

    private struct ChatBody: Encodable {
        let model: String
        let maxTokens: Int
        let stream: Bool
        let system: String?
        let messages: [WireMessage]

        enum CodingKeys: String, CodingKey {
            case model
            case maxTokens = "max_tokens"
            case stream
            case system
            case messages
        }
    }

    private struct ModelsResponse: Decodable {
        struct Item: Decodable {
            let id: String
        }

        let data: [Item]?
    }

    static func makeChatRequest(
        config: ProviderConfig,
        apiKey: String,
        model: String,
        messages: [ChatMessage]
    ) throws -> URLRequest {
        let prepared = try prepareMessages(messages)
        let url = try APIEndpoint.append(
            baseURL: config.baseURL,
            pathComponents: APIEndpoint.anthropicPath(baseURL: config.baseURL, ["messages"])
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        if !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        }
        request.httpBody = try JSONEncoder().encode(
            ChatBody(
                model: model,
                maxTokens: 4096,
                stream: true,
                system: prepared.system,
                messages: prepared.messages
            )
        )
        HTTPHeaders.applyExtras(config.extraHeaders, apiKey: apiKey, to: &request)
        return request
    }

    static func makeModelsRequest(config: ProviderConfig, apiKey: String) throws -> URLRequest {
        let url = try APIEndpoint.append(
            baseURL: config.baseURL,
            pathComponents: APIEndpoint.anthropicPath(baseURL: config.baseURL, ["models"]),
            queryItems: [URLQueryItem(name: "limit", value: "1000")]
        )
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        if !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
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
        guard let items = response.data else {
            throw ProviderAPIError.decoding("в ответе нет поля data со списком моделей.")
        }

        var seen = Set<String>()
        return items.compactMap { item in
            let id = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, seen.insert(id).inserted else { return nil }
            return id
        }
    }

    /// Anthropic принимает system отдельным полем, а соседние сообщения одной роли объединяет.
    private static func prepareMessages(
        _ messages: [ChatMessage]
    ) throws -> (system: String?, messages: [WireMessage]) {
        var systemParts: [String] = []
        var wire: [WireMessage] = []

        for message in messages {
            let text = message.content
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            if message.role == .system {
                systemParts.append(text)
                continue
            }

            let role = message.role == .assistant ? "assistant" : "user"
            if let last = wire.last, last.role == role {
                wire[wire.count - 1].content += "\n\n" + text
            } else {
                wire.append(WireMessage(role: role, content: text))
            }
        }

        guard !wire.isEmpty else {
            throw ProviderAPIError.invalidRequest("в диалоге нет сообщений пользователя или ассистента.")
        }
        if wire.first?.role == "assistant" {
            throw ProviderAPIError.invalidRequest("диалог должен начинаться с сообщения пользователя.")
        }

        let system = systemParts.isEmpty ? nil : systemParts.joined(separator: "\n\n")
        return (system, wire)
    }
}
