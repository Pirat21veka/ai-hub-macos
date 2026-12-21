import Foundation

/// Кэш access-token'ов GigaChat. Токен живёт 30 минут и хранится только в памяти процесса.
public actor GigaChatAuth {
    public static let shared = GigaChatAuth()

    private struct CacheEntry {
        let authorizationKey: String
        let scope: String
        let accessToken: String
        let expiresAt: Date
    }

    private var cache: [UUID: CacheEntry] = [:]

    public init() {}

    public func accessToken(
        for config: ProviderConfig,
        authorizationKey rawKey: String,
        session: URLSession = ProviderClient.session
    ) async throws -> String {
        let authorizationKey = GigaChatAdapter.normalizedAuthorizationKey(rawKey)
        guard !authorizationKey.isEmpty else {
            throw ProviderAPIError.invalidRequest("вставьте ключ авторизации GigaChat в настройках провайдера.")
        }

        let scope = (config.gigachatScope ?? .personal).rawValue
        if let cached = cache[config.id],
           cached.authorizationKey == authorizationKey,
           cached.scope == scope,
           cached.expiresAt.timeIntervalSinceNow > 60 {
            return cached.accessToken
        }

        let request = GigaChatAdapter.makeTokenRequest(
            authorizationKey: authorizationKey,
            scope: scope
        )
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ProviderAPIError.server(message: "OAuth GigaChat не вернул HTTP-ответ.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ProviderAPIError.http(
                status: http.statusCode,
                message: HTTPErrorParser.message(from: data)
            )
        }

        let token = try GigaChatAdapter.parseTokenResponse(data)
        cache[config.id] = CacheEntry(
            authorizationKey: authorizationKey,
            scope: scope,
            accessToken: token.accessToken,
            expiresAt: token.expiresAt
        )
        return token.accessToken
    }

    public func invalidate(providerID: UUID) {
        cache.removeValue(forKey: providerID)
    }
}

enum GigaChatAdapter {
    struct TokenResponse {
        let accessToken: String
        let expiresAt: Date
    }

    private struct ModelsResponse: Decodable {
        struct Item: Decodable {
            let id: String
            let type: String?
        }

        let data: [Item]?
    }

    static let oauthURL = URL(string: "https://ngw.devices.sberbank.ru:9443/api/v2/oauth")!

    static func normalizedAuthorizationKey(_ rawKey: String) -> String {
        var value = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("basic ") {
            value = String(value.dropFirst("basic ".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return value
    }

    static func makeTokenRequest(authorizationKey: String, scope: String) -> URLRequest {
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "scope", value: scope)]
        let formBody = components.percentEncodedQuery ?? "scope=\(scope)"

        var request = URLRequest(url: oauthURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "RqUID")
        request.setValue("Basic \(authorizationKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = Data(formBody.utf8)
        return request
    }

    static func parseTokenResponse(_ data: Data, now: Date = Date()) throws -> TokenResponse {
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any],
              let accessToken = object["access_token"] as? String,
              !accessToken.isEmpty else {
            throw ProviderAPIError.decoding("OAuth GigaChat не вернул access_token.")
        }

        // Документация GigaChat отдаёт expires_at в миллисекундах, но старые примеры — в секундах.
        var expiresAt = now.addingTimeInterval(25 * 60)
        if let number = object["expires_at"] as? NSNumber {
            let raw = number.doubleValue
            if raw > 0 {
                let seconds = raw > 10_000_000_000 ? raw / 1000 : raw
                expiresAt = Date(timeIntervalSince1970: seconds)
            }
        }
        return TokenResponse(accessToken: accessToken, expiresAt: expiresAt)
    }

    static func makeChatRequest(
        config: ProviderConfig,
        accessToken: String,
        model: String,
        messages: [ChatMessage]
    ) throws -> URLRequest {
        var compatible = config
        compatible.kind = .openAICompatible
        return try OpenAIAdapter.makeChatRequest(
            config: compatible,
            apiKey: accessToken,
            model: model,
            messages: messages,
            includeUsage: false
        )
    }

    static func makeModelsRequest(
        config: ProviderConfig,
        accessToken: String
    ) throws -> URLRequest {
        var compatible = config
        compatible.kind = .openAICompatible
        return try OpenAIAdapter.makeModelsRequest(
            config: compatible,
            apiKey: accessToken
        )
    }

    static func parseModelIDs(from data: Data) throws -> [String] {
        let response: ModelsResponse
        do {
            response = try JSONDecoder().decode(ModelsResponse.self, from: data)
        } catch {
            throw ProviderAPIError.decoding(error.localizedDescription)
        }
        guard let items = response.data else {
            throw ProviderAPIError.decoding("в ответе GigaChat нет поля data со списком моделей.")
        }

        var seen = Set<String>()
        return items.compactMap { item in
            if let type = item.type, type != "chat" { return nil }
            let id = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, seen.insert(id).inserted else { return nil }
            return id
        }
    }
}
