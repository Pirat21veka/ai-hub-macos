import XCTest
@testable import AIHubCore

final class StorageTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AIHubStorageTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testMissingFileReturnsEmptyState() {
        let result = AppStorage(directoryURL: directory).loadWithRecovery()
        XCTAssertEqual(result.state, PersistedState())
        XCTAssertNil(result.warning)
    }

    func testStateRoundTripPreservesProvidersConversationsAndReasoning() throws {
        let storage = AppStorage(directoryURL: directory)
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let providerID = UUID()
        let provider = ProviderConfig(
            id: providerID,
            name: "Anthropic Claude",
            kind: .anthropic,
            baseURL: "https://api.anthropic.com",
            models: ["claude-a", "claude-b"],
            extraHeaders: ["X-Title": "AI Hub", "X-Key": "{{API_KEY}}"],
            createdAt: timestamp
        )
        let messages = [
            ChatMessage(role: .user, content: "Привет", createdAt: timestamp),
            ChatMessage(
                role: .assistant,
                content: "Ответ",
                reasoning: "Рассуждение",
                createdAt: timestamp.addingTimeInterval(1)
            )
        ]
        let conversation = Conversation(
            id: UUID(),
            title: "Привет",
            providerID: providerID,
            modelID: "claude-a",
            messages: messages,
            createdAt: timestamp,
            updatedAt: timestamp.addingTimeInterval(1)
        )
        let state = PersistedState(providers: [provider], conversations: [conversation])

        try storage.save(state)
        let loaded = storage.loadWithRecovery()

        XCTAssertNil(loaded.warning)
        XCTAssertEqual(loaded.state, state)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storage.fileURL.path))
    }

    func testCorruptFileIsBackedUpInsteadOfSilentlyDestroyed() throws {
        let storage = AppStorage(directoryURL: directory)
        try Data("{ definitely not json".utf8).write(to: storage.fileURL)

        let result = storage.loadWithRecovery()

        XCTAssertEqual(result.state, PersistedState())
        XCTAssertNotNil(result.warning)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("state.corrupt-") && $0.hasSuffix(".json") })
        XCTAssertTrue(FileManager.default.fileExists(atPath: storage.fileURL.path))
    }

    func testGigaChatScopeAndYandexFolderRoundTrip() throws {
        let storage = AppStorage(directoryURL: directory)
        let gigachat = ProviderConfig(
            name: "GigaChat",
            kind: .gigachat,
            baseURL: "https://api.giga.chat/v1",
            gigachatScope: .businessPayAsYouGo
        )
        let yandex = ProviderConfig(
            name: "Yandex",
            kind: .yandex,
            baseURL: "https://ai.api.cloud.yandex.net/v1",
            folderID: "b1gFolder"
        )
        let state = PersistedState(providers: [gigachat, yandex], conversations: [])

        try storage.save(state)
        let loaded = storage.loadWithRecovery()

        XCTAssertNil(loaded.warning)
        XCTAssertEqual(loaded.state.providers[0].gigachatScope, .businessPayAsYouGo)
        XCTAssertNil(loaded.state.providers[0].folderID)
        XCTAssertEqual(loaded.state.providers[1].folderID, "b1gFolder")
        XCTAssertNil(loaded.state.providers[1].gigachatScope)
    }

    func testLegacyStateWithoutNewOptionalFieldsStillLoads() throws {
        let storage = AppStorage(directoryURL: directory)
        let legacyJSON = """
        {
          "providers": [{
            "id": "11111111-1111-1111-1111-111111111111",
            "name": "Old OpenAI",
            "kind": "openAICompatible",
            "baseURL": "https://api.openai.com/v1",
            "models": ["gpt-4o"],
            "extraHeaders": {},
            "createdAt": "2023-11-14T22:13:20Z"
          }],
          "conversations": []
        }
        """
        try Data(legacyJSON.utf8).write(to: storage.fileURL)

        let loaded = storage.loadWithRecovery()

        XCTAssertNil(loaded.warning, "Старый state.json без folderID и gigachatScope должен читаться")
        XCTAssertEqual(loaded.state.providers.count, 1)
        XCTAssertEqual(loaded.state.providers[0].name, "Old OpenAI")
        XCTAssertNil(loaded.state.providers[0].folderID)
        XCTAssertNil(loaded.state.providers[0].gigachatScope)
    }

    func testProjectStateRoundTrip() throws {
        let storage = AppStorage(directoryURL: directory)
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let sectionID = UUID()
        let document = ProjectDocument(
            id: UUID(),
            title: "Методика",
            body: "Текст методики",
            updatedAt: timestamp
        )
        let section = ProjectSection(
            id: sectionID,
            title: "Аналитика",
            summary: "Метрики",
            passport: "Паспорт аналитики",
            documents: [document],
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let task = ProjectTask(
            id: UUID(),
            code: "T-001",
            title: "Первый отчёт",
            goal: "Собрать отчёт",
            acceptanceCriteria: "PDF и CSV",
            sectionID: sectionID,
            status: .ready,
            priority: .high,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let providerID = UUID()
        let runUsage = TokenUsage(
            inputTokens: 70,
            outputTokens: 9,
            cachedInputTokens: 5,
            reasoningTokens: 3
        )
        let run = ProjectRun(
            id: UUID(),
            taskID: task.id,
            taskCode: "T-001",
            taskTitle: "Первый отчёт",
            sectionID: sectionID,
            conversationID: UUID(),
            providerID: providerID,
            providerName: "Test",
            modelID: "test-model",
            startedAt: timestamp,
            finishedAt: timestamp.addingTimeInterval(30),
            status: .completed,
            contextRoute: ["Паспорт проекта", "Аналитика", "Документ: Методика"],
            contextTokenEstimate: 123,
            fullProjectTokenEstimate: 456,
            promptPreview: "Задача T-001",
            responsePreview: "Готово",
            usage: runUsage
        )
        let project = AIProject(
            id: UUID(),
            name: "Аналитический сайт",
            goal: "Показывать аналитику",
            passport: "Фундаментальные правила",
            sections: [section],
            tasks: [task],
            runs: [run],
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let conversation = Conversation(
            id: UUID(),
            title: "Первый отчёт",
            providerID: UUID(),
            modelID: "test-model",
            projectID: project.id,
            taskID: task.id,
            messages: [ChatMessage(role: .user, content: "Задача T-001", createdAt: timestamp)],
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let usageRecord = TokenUsageRecord(
            createdAt: timestamp,
            providerID: providerID,
            providerName: "Test",
            modelID: "test-model",
            projectID: project.id,
            projectName: project.name,
            taskID: task.id,
            conversationID: conversation.id,
            runID: run.id,
            usage: runUsage
        )
        let state = PersistedState(
            providers: [],
            conversations: [conversation],
            projects: [project],
            usageRecords: [usageRecord]
        )

        try storage.save(state)
        let loaded = storage.loadWithRecovery()

        XCTAssertNil(loaded.warning)
        XCTAssertEqual(loaded.state, state)
        XCTAssertEqual(loaded.state.projects.first?.sections.first?.documents.first?.title, "Методика")
        XCTAssertEqual(loaded.state.projects.first?.runs.first?.contextTokenEstimate, 123)
        XCTAssertEqual(loaded.state.projects.first?.runs.first?.usage, runUsage)
        XCTAssertEqual(loaded.state.usageRecords, [usageRecord])
    }
}
