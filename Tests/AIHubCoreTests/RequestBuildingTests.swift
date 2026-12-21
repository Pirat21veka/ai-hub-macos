import XCTest
@testable import AIHubCore

final class RequestBuildingTests: XCTestCase {
    private let systemMessage = ChatMessage(role: .system, content: "Будь кратким")
    private let userMessage = ChatMessage(role: .user, content: "Привет")
    private let assistantMessage = ChatMessage(role: .assistant, content: "Здравствуйте")

    func testOpenAIRequestUsesCompatibleEndpointBodyAndHeaders() throws {
        let config = ProviderConfig(
            name: "Test",
            kind: .openAICompatible,
            baseURL: "https://example.com/v1/",
            extraHeaders: ["X-Title": "AI Hub", "X-Key": "{{API_KEY}}"]
        )
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "secret",
            model: "gpt-x",
            messages: [systemMessage, userMessage]
        )

        XCTAssertEqual(request.url?.absoluteString, "https://example.com/v1/chat/completions")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "text/event-stream")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Key"), "secret")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Title"), "AI Hub")

        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        XCTAssertEqual(body["model"] as? String, "gpt-x")
        XCTAssertEqual(body["stream"] as? Bool, true)
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0]["role"], "system")
        XCTAssertEqual(messages[0]["content"], "Будь кратким")
        XCTAssertEqual(messages[1]["role"], "user")
        XCTAssertEqual(messages[1]["content"], "Привет")
        XCTAssertFalse(config.extraHeaders.values.contains("secret"))
    }

    func testOpenAIRequestSkipsEmptyMessagesAndOmitsBlankKey() throws {
        let config = ProviderConfig(
            name: "Local",
            kind: .openAICompatible,
            baseURL: "http://localhost:11434/v1"
        )
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "",
            model: "llama",
            messages: [
                ChatMessage(role: .assistant, content: "   "),
                userMessage
            ]
        )
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages.count, 1)
    }

    func testExtraHeadersSanitizeInvalidNamesAndValues() throws {
        let config = ProviderConfig(
            name: "Test",
            kind: .openAICompatible,
            baseURL: "https://example.com/v1",
            extraHeaders: [
                "X-Good": "value",
                "Bad Header": "ignored",
                "X-Newline": "one\ntwo"
            ]
        )
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "secret",
            model: "model",
            messages: [userMessage]
        )
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Good"), "value")
        XCTAssertNil(request.value(forHTTPHeaderField: "Bad Header"))
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Newline"))
    }

    func testAnthropicRequestMovesSystemAndMergesAdjacentRoles() throws {
        let config = ProviderConfig(
            name: "Claude",
            kind: .anthropic,
            baseURL: "https://api.anthropic.com/v1/"
        )
        let messages: [ChatMessage] = [
            systemMessage,
            userMessage,
            ChatMessage(role: .user, content: "Второе сообщение"),
            assistantMessage,
            ChatMessage(role: .system, content: "Ещё системная инструкция")
        ]
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "sk-ant-test",
            model: "claude-test",
            messages: messages
        )

        XCTAssertEqual(request.url?.path, "/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))

        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        XCTAssertEqual(body["model"] as? String, "claude-test")
        XCTAssertEqual(body["stream"] as? Bool, true)
        XCTAssertEqual(body["max_tokens"] as? Int, 4096)
        XCTAssertEqual(body["system"] as? String, "Будь кратким\n\nЕщё системная инструкция")

        let messagesJSON = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messagesJSON.count, 2)
        XCTAssertEqual(messagesJSON[0]["role"], "user")
        XCTAssertEqual(messagesJSON[0]["content"], "Привет\n\nВторое сообщение")
        XCTAssertEqual(messagesJSON[1]["role"], "assistant")
        XCTAssertEqual(messagesJSON[1]["content"], "Здравствуйте")
    }

    func testAnthropicRequestRejectsConversationStartingWithAssistant() {
        let config = ProviderConfig(
            name: "Claude",
            kind: .anthropic,
            baseURL: "https://api.anthropic.com"
        )
        XCTAssertThrowsError(try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "key",
            model: "claude-test",
            messages: [assistantMessage]
        )) { error in
            guard case .invalidRequest = error as? ProviderAPIError else {
                return XCTFail("Ожидалась ошибка invalidRequest, получено: \(error)")
            }
        }
    }

    func testGeminiRequestBuildsSSEURLAndNativeRoles() throws {
        let config = ProviderConfig(
            name: "Gemini",
            kind: .gemini,
            baseURL: "https://generativelanguage.googleapis.com/"
        )
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "AIza-test",
            model: "models/gemini-test",
            messages: [systemMessage, userMessage, assistantMessage]
        )

        let url = try XCTUnwrap(request.url)
        XCTAssertEqual(url.path, "/v1beta/models/gemini-test:streamGenerateContent")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.name, "alt")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "sse")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "AIza-test")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))

        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        let contents = try XCTUnwrap(body["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.count, 2)
        XCTAssertEqual(contents[0]["role"] as? String, "user")
        XCTAssertEqual(contents[1]["role"] as? String, "model")

        let systemInstruction = try XCTUnwrap(body["systemInstruction"] as? [String: Any])
        let systemParts = try XCTUnwrap(systemInstruction["parts"] as? [[String: String]])
        XCTAssertEqual(systemParts.first?["text"], "Будь кратким")
        XCTAssertNil(systemInstruction["role"])
    }

    func testGeminiRequestDoesNotDuplicateVersionWhenBaseAlreadyHasIt() throws {
        let config = ProviderConfig(
            name: "Gemini",
            kind: .gemini,
            baseURL: "https://proxy.example.com/v1beta"
        )
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "",
            model: "gemini-test",
            messages: [userMessage]
        )
        XCTAssertEqual(
            request.url?.path,
            "/v1beta/models/gemini-test:streamGenerateContent"
        )
    }

    func testInvalidBaseURLProducesHelpfulError() {
        let config = ProviderConfig(
            name: "Bad",
            kind: .openAICompatible,
            baseURL: "api.example.com"
        )
        XCTAssertThrowsError(try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "key",
            model: "model",
            messages: [userMessage]
        )) { error in
            guard case .invalidURL = error as? ProviderAPIError else {
                return XCTFail("Ожидалась ошибка invalidURL, получено: \(error)")
            }
        }
    }

    func testOpenAIModelListParsingDeduplicatesIDs() throws {
        let data = Data("""
        {"data":[{"id":"gpt-a"},{"id":" gpt-a "},{"id":"gpt-b"},{"id":""}]}
        """.utf8)
        XCTAssertEqual(try OpenAIAdapter.parseModelIDs(from: data), ["gpt-a", "gpt-b"])
    }

    func testAnthropicModelListParsing() throws {
        let data = Data("""
        {"data":[{"id":"claude-a","display_name":"Claude A"},{"id":"claude-b"}]}
        """.utf8)
        XCTAssertEqual(
            try AnthropicAdapter.parseModelIDs(from: data),
            ["claude-a", "claude-b"]
        )
    }

    func testGeminiModelListFiltersNonTextModelsAndStripsPrefix() throws {
        let data = Data("""
        {"models":[
          {"name":"models/gemini-a","supportedGenerationMethods":["generateContent"]},
          {"name":"models/text-embedding","supportedGenerationMethods":["embedContent"]},
          {"name":"models/gemini-b"}
        ]}
        """.utf8)
        XCTAssertEqual(try GeminiAdapter.parseModelIDs(from: data), ["gemini-a", "gemini-b"])
    }

    func testHTTPErrorParserUnderstandsCommonShapes() {
        XCTAssertEqual(
            HTTPErrorParser.message(from: Data("{\"error\":{\"message\":\"Нет доступа\"}}".utf8)),
            "Нет доступа"
        )
        XCTAssertEqual(
            HTTPErrorParser.message(from: Data("{\"message\":\"Bad request\"}".utf8)),
            "Bad request"
        )
        XCTAssertEqual(
            HTTPErrorParser.message(
                from: Data("{\"error\":\"invalid_client\",\"error_description\":\"Wrong key\"}".utf8)
            ),
            "invalid_client: Wrong key"
        )
        XCTAssertEqual(
            HTTPErrorParser.message(from: Data("plain   error\ntext".utf8)),
            "plain error text"
        )
    }
}
