import XCTest
@testable import AIHubCore

final class GigaChatYandexTests: XCTestCase {
    private let messages = [ChatMessage(role: .user, content: "Привет")]

    // MARK: - GigaChat

    func testGigaChatTokenRequestShape() throws {
        let request = GigaChatAdapter.makeTokenRequest(
            authorizationKey: "base64-authorization-key",
            scope: GigaChatScope.businessPayAsYouGo.rawValue
        )

        XCTAssertEqual(request.url, GigaChatAdapter.oauthURL)
        XCTAssertEqual(request.url?.absoluteString, "https://ngw.devices.sberbank.ru:9443/api/v2/oauth")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic base64-authorization-key")
        let rquid = try XCTUnwrap(request.value(forHTTPHeaderField: "RqUID"))
        XCTAssertNotNil(UUID(uuidString: rquid), "RqUID должен быть UUID")

        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        let components = URLComponents(string: "https://example.invalid/?\(body)")
        XCTAssertEqual(
            components?.queryItems?.first(where: { $0.name == "scope" })?.value,
            "GIGACHAT_API_CORP"
        )
    }

    func testGigaChatAuthorizationKeyNormalization() {
        XCTAssertEqual(
            GigaChatAdapter.normalizedAuthorizationKey("  Basic abc== \n"),
            "abc=="
        )
        XCTAssertEqual(GigaChatAdapter.normalizedAuthorizationKey(" abc== "), "abc==")
    }

    func testGigaChatTokenParserSupportsMillisecondsAndSeconds() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let milliseconds = Data("""
        {"access_token":"token-ms","expires_at":1700001800000}
        """.utf8)
        let parsedMS = try GigaChatAdapter.parseTokenResponse(milliseconds, now: now)
        XCTAssertEqual(parsedMS.accessToken, "token-ms")
        XCTAssertEqual(
            parsedMS.expiresAt.timeIntervalSince1970,
            now.timeIntervalSince1970 + 1800,
            accuracy: 0.1
        )

        let seconds = Data("""
        {"access_token":"token-s","expires_at":1700001800}
        """.utf8)
        let parsedS = try GigaChatAdapter.parseTokenResponse(seconds, now: now)
        XCTAssertEqual(parsedS.accessToken, "token-s")
        XCTAssertEqual(
            parsedS.expiresAt.timeIntervalSince1970,
            now.timeIntervalSince1970 + 1800,
            accuracy: 0.1
        )

        XCTAssertThrowsError(try GigaChatAdapter.parseTokenResponse(Data("{}".utf8), now: now))
    }

    func testGigaChatChatRequestUsesAccessTokenAndOpenAIWireFormat() throws {
        let config = ProviderConfig(
            name: "GigaChat",
            kind: .gigachat,
            baseURL: "https://api.giga.chat/v1"
        )
        let request = try GigaChatAdapter.makeChatRequest(
            config: config,
            accessToken: "access-token-123",
            model: "GigaChat",
            messages: messages
        )

        XCTAssertEqual(request.url?.absoluteString, "https://api.giga.chat/v1/chat/completions")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer access-token-123")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "text/event-stream")

        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        XCTAssertEqual(body["model"] as? String, "GigaChat")
        XCTAssertEqual(body["stream"] as? Bool, true)
        let wireMessages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(wireMessages.first?["role"], "user")
        XCTAssertEqual(wireMessages.first?["content"], "Привет")
    }

    func testGigaChatModelsParserKeepsOnlyChatModels() throws {
        let data = Data("""
        {"data":[
          {"id":"GigaChat:2.0.28.2","object":"model","type":"chat"},
          {"id":"GigaChat-2-Max","object":"model","type":"chat"},
          {"id":"Embeddings","object":"model","type":"embedder"},
          {"id":"GigaChat:2.0.28.2","object":"model","type":"chat"},
          {"id":"","object":"model","type":"chat"}
        ]}
        """.utf8)
        XCTAssertEqual(
            try GigaChatAdapter.parseModelIDs(from: data),
            ["GigaChat:2.0.28.2", "GigaChat-2-Max"]
        )
    }

    // MARK: - Yandex AI Studio

    private func yandexConfig(folderID: String? = "b1gFolder") -> ProviderConfig {
        ProviderConfig(
            name: "Yandex",
            kind: .yandex,
            baseURL: "https://ai.api.cloud.yandex.net/v1",
            extraHeaders: ["X-Custom": "{{API_KEY}}", "X-Title": "AI Hub"],
            folderID: folderID
        )
    }

    func testYandexChatRequestUsesApiKeyProjectHeaderAndModelURI() throws {
        let request = try YandexAdapter.makeChatRequest(
            config: yandexConfig(),
            apiKey: "AQVN-test-key",
            model: "yandexgpt/latest",
            messages: messages
        )

        XCTAssertEqual(request.url?.absoluteString, "https://ai.api.cloud.yandex.net/v1/chat/completions")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Api-Key AQVN-test-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "OpenAI-Project"), "b1gFolder")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Custom"), "AQVN-test-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Title"), "AI Hub")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "text/event-stream")

        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        XCTAssertEqual(body["model"] as? String, "gpt://b1gFolder/yandexgpt/latest")
        XCTAssertEqual(body["stream"] as? Bool, true)
    }

    func testYandexModelsRequestUsesProjectHeader() throws {
        let request = try YandexAdapter.makeModelsRequest(
            config: yandexConfig(),
            apiKey: "AQVN-test-key"
        )
        XCTAssertEqual(request.url?.absoluteString, "https://ai.api.cloud.yandex.net/v1/models")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Api-Key AQVN-test-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "OpenAI-Project"), "b1gFolder")
    }

    func testYandexModelURIKeepsFullURIsAndPrefixesShortIDs() throws {
        XCTAssertEqual(
            try YandexAdapter.modelURI(from: "yandexgpt/latest", folderID: "b1gFolder"),
            "gpt://b1gFolder/yandexgpt/latest"
        )
        XCTAssertEqual(
            try YandexAdapter.modelURI(from: "yandexgpt", folderID: "b1gFolder"),
            "gpt://b1gFolder/yandexgpt"
        )
        XCTAssertEqual(
            try YandexAdapter.modelURI(from: "models/yandexgpt-lite/latest", folderID: "b1gFolder"),
            "gpt://b1gFolder/yandexgpt-lite/latest"
        )
        XCTAssertEqual(
            try YandexAdapter.modelURI(
                from: "gpt://other-folder/yandexgpt/latest",
                folderID: "b1gFolder"
            ),
            "gpt://other-folder/yandexgpt/latest"
        )
    }

    func testYandexRequiresFolderIDAndAPIKey() throws {
        XCTAssertThrowsError(try YandexAdapter.makeChatRequest(
            config: yandexConfig(folderID: nil),
            apiKey: "key",
            model: "yandexgpt/latest",
            messages: messages
        )) { error in
            guard case .invalidRequest = error as? ProviderAPIError else {
                return XCTFail("Ожидалась ошибка invalidRequest, получено: \(error)")
            }
        }

        XCTAssertThrowsError(try YandexAdapter.makeChatRequest(
            config: yandexConfig(),
            apiKey: "   ",
            model: "yandexgpt/latest",
            messages: messages
        )) { error in
            guard case .invalidRequest = error as? ProviderAPIError else {
                return XCTFail("Ожидалась ошибка invalidRequest, получено: \(error)")
            }
        }
    }

    func testYandexModelsParserAcceptsOpenAIShape() throws {
        let data = Data("""
        {"object":"list","data":[
          {"id":"gpt://b1gFolder/yandexgpt/latest"},
          {"id":"yandexgpt-lite/latest"},
          {"id":"models/yandexgpt-pro/latest"},
          {"name":"yandexgpt-5.1/latest"},
          {"id":"gpt://b1gFolder/yandexgpt/latest"},
          {"id":""}
        ]}
        """.utf8)
        XCTAssertEqual(
            try YandexAdapter.parseModelIDs(from: data),
            [
                "gpt://b1gFolder/yandexgpt/latest",
                "yandexgpt-lite/latest",
                "yandexgpt-pro/latest",
                "yandexgpt-5.1/latest"
            ]
        )
    }
}
