import Foundation

enum OpenAIAdapter {
    private struct WireMessage: Encodable {
        let role: String
        let content: String
    }

    private struct ChatBody: Encodable {
        struct StreamOptions: Encodable {
            let includeUsage: Bool

            enum CodingKeys: String, CodingKey {
                case includeUsage = "include_usage"
            }
        }

        let model: String
        let messages: [WireMessage]
        let stream: Bool
        let streamOptions: StreamOptions?

        enum CodingKeys: String, CodingKey {
            case model
            case messages
            case stream
            case streamOptions = "stream_options"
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
        messages: [ChatMessage],
        includeUsage: Bool = false
    ) throws -> URLRequest {
        let wireMessages = messages.compactMap { message -> WireMessage? in
            guard !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return WireMessage(role: message.role.rawValue, content: message.content)
        }
        guard !wireMessages.isEmpty else {
            throw ProviderAPIError.invalidRequest("в диалоге нет непустых сообщений.")
        }

        let url = try APIEndpoint.append(
            baseURL: config.baseURL,
            pathComponents: ["chat", "completions"]
        )
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try encode(
            ChatBody(
                model: model,
                messages: wireMessages,
                stream: true,
                streamOptions: includeUsage ? ChatBody.StreamOptions(includeUsage: true) : nil
            )
        )
        HTTPHeaders.applyExtras(config.extraHeaders, apiKey: apiKey, to: &request)
        return request
    }

    static func makeModelsRequest(config: ProviderConfig, apiKey: String) throws -> URLRequest {
        let url = try APIEndpoint.append(baseURL: config.baseURL, pathComponents: ["models"])
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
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

    private static func encode<T: Encodable>(_ value: T) throws -> Data {
        do {
            return try JSONEncoder().encode(value)
        } catch {
            throw ProviderAPIError.decoding("не удалось сформировать JSON-запрос: \(error.localizedDescription)")
        }
    }
}
