import XCTest
@testable import AIHubCore

final class IntegrationTests: XCTestCase {
    private final class MockURLProtocol: URLProtocol {
        struct Stub {
            let status: Int
            let headers: [String: String]
            let chunks: [Data]
        }

        static var handler: ((URLRequest) throws -> Stub)?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let handler = Self.handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            do {
                let stub = try handler(request)
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: stub.status,
                    httpVersion: "HTTP/1.1",
                    headerFields: stub.headers
                )!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                for chunk in stub.chunks {
                    client?.urlProtocol(self, didLoad: chunk)
                }
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    private final class RequestRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [URLRequest] = []

        func append(_ request: URLRequest) {
            lock.lock()
            defer { lock.unlock() }
            storage.append(request)
        }

        var requests: [URLRequest] {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
    }

    override func tearDown() {
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func collect(
        _ stream: AsyncThrowingStream<ChatStreamEvent, Error>
    ) async throws -> [ChatStreamEvent] {
        var events: [ChatStreamEvent] = []
        for try await event in stream {
            events.append(event)
        }
        return events
    }

    private func sse(_ text: String, chunkSize: Int = 11) -> [Data] {
        let data = Data(text.utf8)
        var chunks: [Data] = []
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            chunks.append(data.subdata(in: offset..<end))
            offset = end
        }
        return chunks
    }

    /// URLSession может передать тело streaming-запроса через httpBodyStream.
    private func bodyData(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 {
                data.append(buffer, count: count)
            } else {
                break
            }
        }
        return data
    }

    func testOpenAIStreamAndModelFetchThroughURLSession() async throws {
        let recorder = RequestRecorder()
        let streamText = [
            "data: {\"choices\":[{\"delta\":{\"reasoning_content\":\"Думаю\"}}]}",
            "",
            "data: {\"choices\":[{\"delta\":{\"content\":\"Привет, \"}}]}",
            "",
            "data: {\"choices\":[{\"delta\":{\"content\":\"мир!\"}}]}",
            "",
            "data: [DONE]",
            "",
            ""
        ].joined(separator: "\n")

        MockURLProtocol.handler = { request in
            recorder.append(request)
            if request.url?.path.hasSuffix("/chat/completions") == true {
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "text/event-stream"],
                    chunks: self.sse(streamText, chunkSize: 13)
                )
            }
            if request.url?.path.hasSuffix("/models") == true {
                let json = "{\"data\":[{\"id\":\"gpt-a\"},{\"id\":\"gpt-b\"}]}"
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "application/json"],
                    chunks: [Data(json.utf8)]
                )
            }
            return MockURLProtocol.Stub(status: 404, headers: [:], chunks: [])
        }

        let session = makeSession()
        let config = ProviderConfig(
            name: "Mock",
            kind: .openAICompatible,
            baseURL: "https://mock.local/v1"
        )
        let stream = ProviderClient.stream(
            config: config,
            apiKey: "test-key",
            model: "gpt-x",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: session
        )
        let events = try await collect(stream)
        XCTAssertEqual(events, [.reasoning("Думаю"), .text("Привет, "), .text("мир!")])

        let models = try await ProviderClient.fetchModels(
            config: config,
            apiKey: "test-key",
            session: session
        )
        XCTAssertEqual(models, ["gpt-a", "gpt-b"])

        XCTAssertEqual(recorder.requests.count, 2)
        XCTAssertEqual(recorder.requests[0].url?.path, "/v1/chat/completions")
        XCTAssertEqual(recorder.requests[0].value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
        XCTAssertEqual(recorder.requests[1].url?.path, "/v1/models")
    }

    func testHTTPErrorBodyIsSurfacedByStream() async throws {
        MockURLProtocol.handler = { _ in
            let body = "{\"error\":{\"message\":\"Invalid API key\"}}"
            return MockURLProtocol.Stub(
                status: 401,
                headers: ["Content-Type": "application/json"],
                chunks: [Data(body.utf8)]
            )
        }

        let config = ProviderConfig(
            name: "Mock",
            kind: .openAICompatible,
            baseURL: "https://mock.local/v1"
        )
        let stream = ProviderClient.stream(
            config: config,
            apiKey: "wrong",
            model: "gpt-x",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: makeSession()
        )

        do {
            _ = try await collect(stream)
            XCTFail("Ожидалась ошибка HTTP 401")
        } catch {
            XCTAssertEqual(
                error as? ProviderAPIError,
                .http(status: 401, message: "Invalid API key")
            )
        }
    }

    func testAnthropicAndGeminiStreamsThroughURLSession() async throws {
        var responses: [String: [Data]] = [:]
        responses["/v1/messages"] = sse("""
        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Хм"}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Claude"}}

        event: message_stop
        data: {"type":"message_stop"}

        """)
        responses["/v1beta/models/gemini-x:streamGenerateContent"] = sse("""
        data: {"candidates":[{"content":{"role":"model","parts":[{"text":"Рассуждение","thought":true},{"text":"Gemini"}]}}]}

        data: {"candidates":[{"content":{"role":"model","parts":[{"text":" готов"}]}}]}

        """)

        MockURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            return MockURLProtocol.Stub(
                status: responses[path] == nil ? 404 : 200,
                headers: ["Content-Type": "text/event-stream"],
                chunks: responses[path] ?? []
            )
        }

        let session = makeSession()
        let anthropic = ProviderConfig(
            name: "Claude",
            kind: .anthropic,
            baseURL: "https://mock.local"
        )
        let anthropicStream = ProviderClient.stream(
            config: anthropic,
            apiKey: "key",
            model: "claude-x",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: session
        )
        let anthropicEvents = try await collect(anthropicStream)
        XCTAssertEqual(anthropicEvents, [.reasoning("Хм"), .text("Claude")])

        let gemini = ProviderConfig(
            name: "Gemini",
            kind: .gemini,
            baseURL: "https://mock.local"
        )
        let geminiStream = ProviderClient.stream(
            config: gemini,
            apiKey: "key",
            model: "gemini-x",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: session
        )
        let geminiEvents = try await collect(geminiStream)
        XCTAssertEqual(geminiEvents, [.reasoning("Рассуждение"), .text("Gemini"), .text(" готов")])
    }

    func testGigaChatOAuthCacheStreamAndModelsThroughURLSession() async throws {
        let recorder = RequestRecorder()
        let expiryMilliseconds = Int(Date().timeIntervalSince1970 * 1000) + 30 * 60 * 1000
        let tokenJSON = "{\"access_token\":\"gc-access-token\",\"expires_at\":\(expiryMilliseconds)}"
        let modelsJSON = """
        {"data":[
          {"id":"GigaChat:2.0.28.2","object":"model","type":"chat"},
          {"id":"Embeddings","object":"model","type":"embedder"}
        ]}
        """
        let streamText = [
            "data: {\"choices\":[{\"delta\":{\"content\":\"Привет\"}}]}",
            "",
            "data: {\"choices\":[{\"delta\":{\"content\":\" от GigaChat\"}}]}",
            "",
            "data: [DONE]",
            "",
            ""
        ].joined(separator: "\n")

        MockURLProtocol.handler = { request in
            recorder.append(request)
            switch (request.url?.host, request.url?.path) {
            case ("ngw.devices.sberbank.ru", "/api/v2/oauth"):
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "application/json"],
                    chunks: [Data(tokenJSON.utf8)]
                )
            case ("api.giga.chat", "/v1/chat/completions"):
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "text/event-stream"],
                    chunks: self.sse(streamText, chunkSize: 17)
                )
            case ("api.giga.chat", "/v1/models"):
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "application/json"],
                    chunks: [Data(modelsJSON.utf8)]
                )
            default:
                return MockURLProtocol.Stub(status: 404, headers: [:], chunks: [])
            }
        }

        let session = makeSession()
        let auth = GigaChatAuth()
        let config = ProviderConfig(
            name: "GigaChat",
            kind: .gigachat,
            baseURL: "https://api.giga.chat/v1"
        )
        let messages = [ChatMessage(role: .user, content: "Привет")]

        for _ in 0..<2 {
            let stream = ProviderClient.stream(
                config: config,
                apiKey: "auth-key-base64",
                model: "GigaChat",
                messages: messages,
                session: session,
                gigachatAuth: auth
            )
            let events = try await collect(stream)
            XCTAssertEqual(events, [.text("Привет"), .text(" от GigaChat")])
        }

        let models = try await ProviderClient.fetchModels(
            config: config,
            apiKey: "auth-key-base64",
            session: session,
            gigachatAuth: auth
        )
        XCTAssertEqual(models, ["GigaChat:2.0.28.2"])

        let oauthRequests = recorder.requests.filter { $0.url?.host == "ngw.devices.sberbank.ru" }
        XCTAssertEqual(oauthRequests.count, 1, "Access token должен кэшироваться")
        XCTAssertEqual(
            oauthRequests.first?.value(forHTTPHeaderField: "Authorization"),
            "Basic auth-key-base64"
        )
        let rquid = try XCTUnwrap(oauthRequests.first?.value(forHTTPHeaderField: "RqUID"))
        XCTAssertNotNil(UUID(uuidString: rquid))

        let chatRequests = recorder.requests.filter { $0.url?.path == "/v1/chat/completions" }
        XCTAssertEqual(chatRequests.count, 2)
        for request in chatRequests {
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Authorization"),
                "Bearer gc-access-token"
            )
        }

        let modelRequests = recorder.requests.filter { $0.url?.path == "/v1/models" }
        XCTAssertEqual(modelRequests.count, 1)
        XCTAssertEqual(
            modelRequests.first?.value(forHTTPHeaderField: "Authorization"),
            "Bearer gc-access-token"
        )
    }

    func testYandexStreamAndModelsThroughURLSession() async throws {
        let recorder = RequestRecorder()
        let streamText = [
            "data: {\"choices\":[{\"delta\":{\"reasoning_content\":\"Думаю\"}}]}",
            "",
            "data: {\"choices\":[{\"delta\":{\"content\":\"Ответ Yandex\"}}]}",
            "",
            "data: [DONE]",
            "",
            ""
        ].joined(separator: "\n")
        let modelsJSON = """
        {"object":"list","data":[
          {"id":"yandexgpt/latest"},
          {"id":"gpt://b1gFolder/yandexgpt-lite/latest"}
        ]}
        """

        MockURLProtocol.handler = { request in
            recorder.append(request)
            if request.url?.path == "/v1/chat/completions" {
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "text/event-stream"],
                    chunks: self.sse(streamText)
                )
            }
            if request.url?.path == "/v1/models" {
                return MockURLProtocol.Stub(
                    status: 200,
                    headers: ["Content-Type": "application/json"],
                    chunks: [Data(modelsJSON.utf8)]
                )
            }
            return MockURLProtocol.Stub(status: 404, headers: [:], chunks: [])
        }

        let session = makeSession()
        let config = ProviderConfig(
            name: "Yandex",
            kind: .yandex,
            baseURL: "https://ai.api.cloud.yandex.net/v1",
            folderID: "b1gFolder"
        )
        let stream = ProviderClient.stream(
            config: config,
            apiKey: "AQVN-test-key",
            model: "yandexgpt",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: session
        )
        let events = try await collect(stream)
        XCTAssertEqual(events, [.reasoning("Думаю"), .text("Ответ Yandex")])

        let models = try await ProviderClient.fetchModels(
            config: config,
            apiKey: "AQVN-test-key",
            session: session
        )
        XCTAssertEqual(
            models,
            ["yandexgpt/latest", "gpt://b1gFolder/yandexgpt-lite/latest"]
        )

        XCTAssertEqual(recorder.requests.count, 2)
        let chatRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/v1/chat/completions" })
        )
        XCTAssertEqual(chatRequest.url?.host, "ai.api.cloud.yandex.net")
        XCTAssertEqual(chatRequest.value(forHTTPHeaderField: "Authorization"), "Api-Key AQVN-test-key")
        XCTAssertEqual(chatRequest.value(forHTTPHeaderField: "OpenAI-Project"), "b1gFolder")

        let modelsRequest = try XCTUnwrap(
            recorder.requests.first(where: { $0.url?.path == "/v1/models" })
        )
        XCTAssertEqual(modelsRequest.value(forHTTPHeaderField: "Authorization"), "Api-Key AQVN-test-key")
        XCTAssertEqual(modelsRequest.value(forHTTPHeaderField: "OpenAI-Project"), "b1gFolder")
    }

    func testOpenAIStreamEmitsUsageFromFinalEmptyChoicesChunk() async throws {
        let recorder = RequestRecorder()
        let streamText = [
            "data: {\"choices\":[{\"delta\":{\"content\":\"Ответ\"}}]}",
            "",
            "data: {\"choices\":[],\"usage\":{\"prompt_tokens\":12,\"completion_tokens\":5,\"total_tokens\":17,\"prompt_tokens_details\":{\"cached_tokens\":3}}}",
            "",
            "data: [DONE]",
            "",
            ""
        ].joined(separator: "\n")
        MockURLProtocol.handler = { request in
            recorder.append(request)
            return MockURLProtocol.Stub(
                status: 200,
                headers: ["Content-Type": "text/event-stream"],
                chunks: self.sse(streamText, chunkSize: 17)
            )
        }
        let config = ProviderConfig(
            name: "Mock",
            kind: .openAICompatible,
            baseURL: "https://mock.local/v1"
        )
        let events = try await collect(ProviderClient.stream(
            config: config,
            apiKey: "key",
            model: "gpt-x",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: makeSession()
        ))
        XCTAssertEqual(events, [
            .text("Ответ"),
            .usage(TokenUsage(inputTokens: 12, outputTokens: 5, cachedInputTokens: 3))
        ])
        let request = try XCTUnwrap(recorder.requests.first)
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bodyData(of: request)) as? [String: Any]
        )
        XCTAssertEqual((body["stream_options"] as? [String: Any])?["include_usage"] as? Bool, true)
    }

    func testStreamRetriesWithoutStreamOptionsWhenEndpointRejectsIt() async throws {
        let recorder = RequestRecorder()
        let streamText = [
            "data: {\"choices\":[{\"delta\":{\"content\":\"Работает\"}}]}",
            "",
            "data: [DONE]",
            "",
            ""
        ].joined(separator: "\n")
        MockURLProtocol.handler = { request in
            recorder.append(request)
            let body = try JSONSerialization.jsonObject(with: self.bodyData(of: request)) as? [String: Any]
            if body?["stream_options"] != nil {
                return MockURLProtocol.Stub(
                    status: 400,
                    headers: ["Content-Type": "application/json"],
                    chunks: [Data("{\"error\":{\"message\":\"Unknown parameter: stream_options\"}}".utf8)]
                )
            }
            return MockURLProtocol.Stub(
                status: 200,
                headers: ["Content-Type": "text/event-stream"],
                chunks: self.sse(streamText, chunkSize: 19)
            )
        }
        let config = ProviderConfig(
            name: "Legacy compatible",
            kind: .openAICompatible,
            baseURL: "https://mock.local/v1"
        )
        let events = try await collect(ProviderClient.stream(
            config: config,
            apiKey: "key",
            model: "gpt-x",
            messages: [ChatMessage(role: .user, content: "Привет")],
            session: makeSession()
        ))

        XCTAssertEqual(events, [.text("Работает")])
        XCTAssertEqual(recorder.requests.count, 2)
        let first = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bodyData(of: recorder.requests[0])) as? [String: Any]
        )
        let second = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bodyData(of: recorder.requests[1])) as? [String: Any]
        )
        XCTAssertNotNil(first["stream_options"])
        XCTAssertNil(second["stream_options"])
    }
}
