import Foundation

public enum ProviderClient {
    /// Общая сессия с увеличенным таймаутом: reasoning-модели могут долго думать до первого токена.
    public static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 300
        configuration.timeoutIntervalForResource = 3600
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": "AIHub/1.0 (macOS)"]
        return URLSession(configuration: configuration)
    }()

    public static func stream(
        config: ProviderConfig,
        apiKey: String,
        model: String,
        messages: [ChatMessage],
        session: URLSession = ProviderClient.session,
        gigachatAuth: GigaChatAuth = .shared
    ) -> AsyncThrowingStream<ChatStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let accessToken: String?
                    if config.kind == .gigachat {
                        accessToken = try await gigachatAuth.accessToken(
                            for: config,
                            authorizationKey: apiKey,
                            session: session
                        )
                    } else {
                        accessToken = nil
                    }

                    var includeStreamUsage = config.kind == .openAICompatible
                        || config.kind == .yandex

                    func makeStreamRequest() throws -> URLRequest {
                        if config.kind == .gigachat {
                            guard let accessToken else {
                                throw ProviderAPIError.server(message: "Не получен токен доступа GigaChat.")
                            }
                            return try GigaChatAdapter.makeChatRequest(
                                config: config,
                                accessToken: accessToken,
                                model: model,
                                messages: messages
                            )
                        }
                        return try makeChatRequest(
                            config: config,
                            apiKey: apiKey,
                            model: model,
                            messages: messages,
                            includeUsage: includeStreamUsage
                        )
                    }

                    var request = try makeStreamRequest()
                    var (bytes, response) = try await session.bytes(for: request)
                    guard var http = response as? HTTPURLResponse else {
                        throw ProviderAPIError.server(message: "не получен HTTP-ответ.")
                    }
                    if !(200..<300).contains(http.statusCode) {
                        let body = await collectErrorBody(from: bytes)
                        // Некоторые OpenAI-совместимые API не знают stream_options.
                        // Один раз повторяем без него, чтобы не ломать обычный чат.
                        if includeStreamUsage, http.statusCode == 400 || http.statusCode == 422 {
                            includeStreamUsage = false
                            request = try makeStreamRequest()
                            (bytes, response) = try await session.bytes(for: request)
                            guard let retryHTTP = response as? HTTPURLResponse else {
                                throw ProviderAPIError.server(message: "не получен HTTP-ответ.")
                            }
                            http = retryHTTP
                            if !(200..<300).contains(http.statusCode) {
                                let retryBody = await collectErrorBody(from: bytes)
                                throw ProviderAPIError.http(
                                    status: http.statusCode,
                                    message: HTTPErrorParser.message(from: retryBody)
                                )
                            }
                        } else {
                            if config.kind == .gigachat, http.statusCode == 401 {
                                await gigachatAuth.invalidate(providerID: config.id)
                            }
                            throw ProviderAPIError.http(
                                status: http.statusCode,
                                message: HTTPErrorParser.message(from: body)
                            )
                        }
                    }

                    var sse = SSEByteParser()
                    var decoder = AIStreamDecoder(kind: config.kind)
                    var finished = false

                    scanLoop: for try await byte in bytes {
                        for payload in sse.feed(byte) {
                            for event in try decoder.consume(payload) {
                                continuation.yield(event)
                            }
                            if decoder.isFinished {
                                finished = true
                                break scanLoop
                            }
                        }
                    }

                    if !finished {
                        for payload in sse.finish() {
                            for event in try decoder.consume(payload) {
                                continuation.yield(event)
                            }
                        }
                    }

                    if let usage = decoder.usage {
                        continuation.yield(.usage(usage))
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    if Task.isCancelled {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: error)
                    }
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    public static func fetchModels(
        config: ProviderConfig,
        apiKey: String,
        session: URLSession = ProviderClient.session,
        gigachatAuth: GigaChatAuth = .shared
    ) async throws -> [String] {
        let request: URLRequest
        switch config.kind {
        case .gigachat:
            return try await fetchGigaChatModels(
                config: config,
                authorizationKey: apiKey,
                session: session,
                gigachatAuth: gigachatAuth
            )
        case .openAICompatible:
            request = try OpenAIAdapter.makeModelsRequest(config: config, apiKey: apiKey)
        case .anthropic:
            request = try AnthropicAdapter.makeModelsRequest(config: config, apiKey: apiKey)
        case .gemini:
            request = try GeminiAdapter.makeModelsRequest(config: config, apiKey: apiKey)
        case .yandex:
            request = try YandexAdapter.makeModelsRequest(config: config, apiKey: apiKey)
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ProviderAPIError.server(message: "не получен HTTP-ответ.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ProviderAPIError.http(
                status: http.statusCode,
                message: HTTPErrorParser.message(from: data)
            )
        }

        switch config.kind {
        case .openAICompatible, .gigachat:
            return try OpenAIAdapter.parseModelIDs(from: data)
        case .anthropic:
            return try AnthropicAdapter.parseModelIDs(from: data)
        case .gemini:
            return try GeminiAdapter.parseModelIDs(from: data)
        case .yandex:
            return try YandexAdapter.parseModelIDs(from: data)
        }
    }

    private static func fetchGigaChatModels(
        config: ProviderConfig,
        authorizationKey: String,
        session: URLSession,
        gigachatAuth: GigaChatAuth
    ) async throws -> [String] {
        let accessToken = try await gigachatAuth.accessToken(
            for: config,
            authorizationKey: authorizationKey,
            session: session
        )
        let request = try GigaChatAdapter.makeModelsRequest(
            config: config,
            accessToken: accessToken
        )
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ProviderAPIError.server(message: "не получен HTTP-ответ.")
        }
        if http.statusCode == 401 {
            await gigachatAuth.invalidate(providerID: config.id)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ProviderAPIError.http(
                status: http.statusCode,
                message: HTTPErrorParser.message(from: data)
            )
        }
        return try GigaChatAdapter.parseModelIDs(from: data)
    }

    static func makeChatRequest(
        config: ProviderConfig,
        apiKey: String,
        model: String,
        messages: [ChatMessage],
        includeUsage: Bool = true
    ) throws -> URLRequest {
        switch config.kind {
        case .openAICompatible:
            return try OpenAIAdapter.makeChatRequest(
                config: config,
                apiKey: apiKey,
                model: model,
                messages: messages,
                includeUsage: includeUsage
            )
        case .anthropic:
            return try AnthropicAdapter.makeChatRequest(
                config: config, apiKey: apiKey, model: model, messages: messages
            )
        case .gemini:
            return try GeminiAdapter.makeChatRequest(
                config: config, apiKey: apiKey, model: model, messages: messages
            )
        case .gigachat:
            // Здесь apiKey — уже полученный access token. Потоковый метод получает его сам.
            return try GigaChatAdapter.makeChatRequest(
                config: config, accessToken: apiKey, model: model, messages: messages
            )
        case .yandex:
            return try YandexAdapter.makeChatRequest(
                config: config,
                apiKey: apiKey,
                model: model,
                messages: messages,
                includeUsage: includeUsage
            )
        }
    }

    private static func collectErrorBody(from bytes: URLSession.AsyncBytes) async -> Data {
        var data = Data()
        let limit = 262_144
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count >= limit { break }
            }
        } catch {
            // Если чтение тела оборвалось, используем уже полученное.
        }
        return data
    }
}
