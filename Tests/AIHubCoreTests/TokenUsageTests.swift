import XCTest
@testable import AIHubCore

final class TokenUsageTests: XCTestCase {
    func testOpenAIUsageNormalizesCachedAndReasoningTokens() throws {
        var decoder = OpenAIStreamDecoder()
        let payload = """
        {"choices":[],"usage":{"prompt_tokens":100,"completion_tokens":40,"total_tokens":140,"prompt_tokens_details":{"cached_tokens":20,"cache_write_tokens":10},"completion_tokens_details":{"reasoning_tokens":15}}}
        """
        XCTAssertEqual(try decoder.consume(payload), [])
        XCTAssertEqual(
            decoder.usage,
            TokenUsage(
                inputTokens: 100,
                outputTokens: 40,
                cachedInputTokens: 20,
                cacheCreationInputTokens: 10,
                reasoningTokens: 15
            )
        )
        XCTAssertEqual(decoder.usage?.totalTokens, 140)
    }

    func testGigaChatLegacyUsageAddsPrecachedTokensToInput() throws {
        var decoder = OpenAIStreamDecoder()
        let payload = """
        {"choices":[],"usage":{"prompt_tokens":7,"completion_tokens":3,"precached_prompt_tokens":5}}
        """
        XCTAssertEqual(try decoder.consume(payload), [])
        XCTAssertEqual(
            decoder.usage,
            TokenUsage(inputTokens: 12, outputTokens: 3, cachedInputTokens: 5)
        )
    }

    func testAnthropicUsageMergesMessageStartAndMessageDelta() throws {
        var decoder = AnthropicStreamDecoder()
        let start = """
        {"type":"message_start","message":{"id":"msg_1","usage":{"input_tokens":100,"cache_creation_input_tokens":20,"cache_read_input_tokens":30,"output_tokens":1}}}
        """
        XCTAssertEqual(try decoder.consume(start), [])
        XCTAssertEqual(
            decoder.usage,
            TokenUsage(
                inputTokens: 150,
                outputTokens: 1,
                cachedInputTokens: 30,
                cacheCreationInputTokens: 20
            )
        )

        let delta = """
        {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":40}}
        """
        XCTAssertEqual(try decoder.consume(delta), [])
        XCTAssertEqual(
            decoder.usage,
            TokenUsage(
                inputTokens: 150,
                outputTokens: 40,
                cachedInputTokens: 30,
                cacheCreationInputTokens: 20
            )
        )
    }

    func testGeminiUsageAddsThoughtsToOutputWithoutDoubleCounting() throws {
        var decoder = GeminiStreamDecoder()
        let payload = """
        {"candidates":[{"content":{"role":"model","parts":[{"text":"Ответ"}]}}],"usageMetadata":{"promptTokenCount":100,"candidatesTokenCount":20,"thoughtsTokenCount":15,"cachedContentTokenCount":30,"totalTokenCount":135}}
        """
        XCTAssertEqual(try decoder.consume(payload), [.text("Ответ")])
        XCTAssertEqual(
            decoder.usage,
            TokenUsage(
                inputTokens: 100,
                outputTokens: 35,
                cachedInputTokens: 30,
                reasoningTokens: 15
            )
        )
        XCTAssertEqual(decoder.usage?.totalTokens, 135)
    }

    func testOpenAICompatibleRequestAsksForStreamUsage() throws {
        let config = ProviderConfig(
            name: "Test",
            kind: .openAICompatible,
            baseURL: "https://example.com/v1"
        )
        let request = try ProviderClient.makeChatRequest(
            config: config,
            apiKey: "key",
            model: "model",
            messages: [ChatMessage(role: .user, content: "Привет")]
        )
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        let options = try XCTUnwrap(body["stream_options"] as? [String: Any])
        XCTAssertEqual(options["include_usage"] as? Bool, true)
    }

    func testGigaChatRequestUsesNativeStreamUsageWithoutStreamOptions() throws {
        let config = ProviderConfig(
            name: "GigaChat",
            kind: .gigachat,
            baseURL: "https://api.giga.chat/v1"
        )
        let request = try GigaChatAdapter.makeChatRequest(
            config: config,
            accessToken: "token",
            model: "GigaChat",
            messages: [ChatMessage(role: .user, content: "Привет")]
        )
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        )
        XCTAssertNil(body["stream_options"])
    }

    func testAggregatorSplitsUsageByProviderProjectAndModel() {
        let providerA = ProviderConfig(
            id: UUID(),
            name: "OpenAI",
            kind: .openAICompatible,
            baseURL: "https://example.com/v1"
        )
        let providerB = ProviderConfig(
            id: UUID(),
            name: "GigaChat",
            kind: .gigachat,
            baseURL: "https://api.giga.chat/v1"
        )
        let unusedProvider = ProviderConfig(
            id: UUID(),
            name: "Unused",
            kind: .anthropic,
            baseURL: "https://api.anthropic.com"
        )
        let projectA = AIProject(name: "Альфа")
        let projectB = AIProject(name: "Бета")
        let unusedProject = AIProject(name: "Без расхода")
        let now = Date()

        func record(
            provider: ProviderConfig,
            project: AIProject?,
            model: String,
            input: Int,
            output: Int,
            cached: Int? = nil,
            reasoning: Int? = nil
        ) -> TokenUsageRecord {
            TokenUsageRecord(
                createdAt: now,
                providerID: provider.id,
                providerName: provider.name,
                modelID: model,
                projectID: project?.id,
                projectName: project?.name,
                usage: TokenUsage(
                    inputTokens: input,
                    outputTokens: output,
                    cachedInputTokens: cached,
                    reasoningTokens: reasoning
                )
            )
        }
        let records = [
            record(provider: providerA, project: projectA, model: "gpt-a", input: 100, output: 20, cached: 30),
            record(provider: providerA, project: projectA, model: "gpt-a", input: 50, output: 10),
            record(provider: providerB, project: projectB, model: "GigaChat", input: 80, output: 5, reasoning: 2),
            record(provider: providerB, project: nil, model: "GigaChat", input: 40, output: 1)
        ]

        let total = TokenUsageAggregator.totals(records)
        XCTAssertEqual(total.requests, 4)
        XCTAssertEqual(total.totalTokens, 306)
        XCTAssertEqual(total.cachedInputTokens, 30)
        XCTAssertEqual(total.reasoningTokens, 2)
        XCTAssertEqual(total.cachedInputSharePercent, 11)

        let providers = TokenUsageAggregator.byProvider(
            records: records,
            providers: [providerA, providerB, unusedProvider]
        )
        XCTAssertEqual(providers.first?.id, providerA.id.uuidString)
        XCTAssertEqual(providers.first(where: { $0.id == providerA.id.uuidString })?.totals.totalTokens, 180)
        XCTAssertEqual(providers.first(where: { $0.id == providerB.id.uuidString })?.totals.totalTokens, 126)
        XCTAssertEqual(providers.first(where: { $0.id == unusedProvider.id.uuidString })?.totals.requests, 0)

        let projects = TokenUsageAggregator.byProject(
            records: records,
            projects: [projectA, projectB, unusedProject]
        )
        XCTAssertEqual(projects.first(where: { $0.id == projectA.id.uuidString })?.totals.totalTokens, 180)
        XCTAssertEqual(projects.first(where: { $0.id == projectB.id.uuidString })?.totals.totalTokens, 85)
        XCTAssertEqual(projects.first(where: { $0.id == "unassigned" })?.totals.totalTokens, 41)
        XCTAssertEqual(projects.first(where: { $0.id == unusedProject.id.uuidString })?.totals.requests, 0)

        let models = TokenUsageAggregator.byModel(records: records, providers: [providerA, providerB])
        XCTAssertEqual(models.first?.title, "OpenAI · gpt-a")
        XCTAssertEqual(models.first?.totals.totalTokens, 180)
        XCTAssertEqual(models.count, 2)
    }

    func testUsageRecordsPersistAndLegacyStateStillLoads() throws {
        let providerID = UUID()
        let projectID = UUID()
        let record = TokenUsageRecord(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            providerID: providerID,
            providerName: "OpenAI",
            modelID: "gpt-5",
            projectID: projectID,
            projectName: "Аналитический сайт",
            conversationID: UUID(),
            usage: TokenUsage(inputTokens: 120, outputTokens: 30, cachedInputTokens: 40, reasoningTokens: 10)
        )
        let state = PersistedState(usageRecords: [record])
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(PersistedState.self, from: data).usageRecords, [record])

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "usageRecords")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let legacy = try JSONDecoder().decode(PersistedState.self, from: legacyData)
        XCTAssertTrue(legacy.usageRecords.isEmpty)
        XCTAssertTrue(legacy.projects.isEmpty)
        XCTAssertTrue(legacy.conversations.isEmpty)
    }
}
