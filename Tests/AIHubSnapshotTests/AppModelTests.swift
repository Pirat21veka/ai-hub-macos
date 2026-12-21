import XCTest
@testable import AIHub
@testable import AIHubCore

@MainActor
final class AppModelTests: XCTestCase {
    private func makeModel(streamFactory: ChatStreamFactory? = nil) -> (AppModel, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AIHubAppModelTests-\(UUID().uuidString)", isDirectory: true)
        let storage = AppStorage(directoryURL: directory)
        let keychain = KeychainStore(service: "local.aihub.tests.\(UUID().uuidString)")
        let model: AppModel
        if let streamFactory {
            model = AppModel(storage: storage, keychain: keychain, streamFactory: streamFactory)
        } else {
            model = AppModel(storage: storage, keychain: keychain)
        }
        return (model, directory)
    }

    func testModelsNormalizeSelectionAndDeletingProviderClearsIt() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        XCTAssertTrue(model.isProviderManagerPresented)
        let conversationID = try XCTUnwrap(model.selectedConversationID)
        let providerID = model.addProvider(preset: .openAI)

        XCTAssertNil(model.conversation(id: conversationID)?.modelID)
        model.setModels(["gpt-a", " gpt-a ", "", "gpt-b"], for: providerID)

        XCTAssertEqual(model.provider(id: providerID)?.models, ["gpt-a", "gpt-b"])
        XCTAssertEqual(model.conversation(id: conversationID)?.providerID, providerID)
        XCTAssertEqual(model.conversation(id: conversationID)?.modelID, "gpt-a")

        model.selectModel(
            conversationID: conversationID,
            providerID: providerID,
            modelID: "gpt-b"
        )
        XCTAssertEqual(model.conversation(id: conversationID)?.modelID, "gpt-b")

        // Несуществующий ID игнорируется и не ломает текущий выбор.
        model.selectModel(
            conversationID: conversationID,
            providerID: providerID,
            modelID: "gpt-does-not-exist"
        )
        XCTAssertEqual(model.conversation(id: conversationID)?.modelID, "gpt-b")

        model.deleteProvider(providerID)
        XCTAssertTrue(model.providers.isEmpty)
        XCTAssertNil(model.conversation(id: conversationID)?.providerID)
        XCTAssertNil(model.conversation(id: conversationID)?.modelID)
    }

    func testPersistedProvidersAndHistorySurviveReload() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        let providerID = model.addProvider(preset: .anthropic)
        model.setModels(["claude-a"], for: providerID)
        let conversationID = try XCTUnwrap(model.selectedConversationID)
        model.conversations[0].messages = [
            ChatMessage(role: .user, content: "Привет"),
            ChatMessage(role: .assistant, content: "Здравствуйте")
        ]
        model.conversations[0].title = "Привет"
        // В приложении сохранение запускают публичные операции, например отправка
        // сообщения или выбор модели. Здесь воспроизводим это явным выбором.
        model.selectModel(
            conversationID: conversationID,
            providerID: providerID,
            modelID: "claude-a"
        )

        let reloaded = AppModel(
            storage: AppStorage(directoryURL: directory),
            keychain: KeychainStore(service: "local.aihub.tests.\(UUID().uuidString)")
        )

        XCTAssertFalse(reloaded.isProviderManagerPresented)
        XCTAssertEqual(reloaded.providers.first?.id, providerID)
        XCTAssertEqual(reloaded.provider(id: providerID)?.models, ["claude-a"])
        XCTAssertEqual(reloaded.selectedConversationID, conversationID)
        XCTAssertEqual(reloaded.conversation(id: conversationID)?.messages.count, 2)
        XCTAssertEqual(reloaded.conversation(id: conversationID)?.modelID, "claude-a")
    }

    func testNewConversationReusesEmptyOneAndPicksPreferredModel() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        let providerID = model.addProvider(preset: .gemini)
        model.setModels(["gemini-a", "gemini-b"], for: providerID)
        let firstID = try XCTUnwrap(model.selectedConversationID)

        model.newConversation()
        XCTAssertEqual(model.selectedConversationID, firstID, "Пустой чат переиспользуется")

        model.conversations[0].messages = [
            ChatMessage(role: .user, content: "Привет"),
            ChatMessage(role: .assistant, content: "Ответ")
        ]
        model.newConversation()

        let secondID = try XCTUnwrap(model.selectedConversationID)
        XCTAssertNotEqual(secondID, firstID)
        XCTAssertEqual(model.conversation(id: secondID)?.providerID, providerID)
        XCTAssertEqual(model.conversation(id: secondID)?.modelID, "gemini-a")
    }

    func testRetryWithoutValidModelDoesNotDropMessages() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        let conversationID = try XCTUnwrap(model.selectedConversationID)
        model.conversations[0].messages = [
            ChatMessage(role: .user, content: "Привет"),
            ChatMessage(role: .assistant, content: "", error: "Нет связи")
        ]
        model.conversations[0].providerID = nil
        model.conversations[0].modelID = nil

        model.retryLastMessage(in: conversationID)

        XCTAssertEqual(model.conversations[0].messages.count, 2)
        XCTAssertEqual(model.conversations[0].messages.last?.error, "Нет связи")
        XCTAssertNotNil(model.alertMessage)
    }

    func testGigaChatAndYandexPresetsCreateCorrectDefaults() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        let gigachatID = model.addProvider(preset: .gigachat)
        let gigachat = try XCTUnwrap(model.provider(id: gigachatID))
        XCTAssertEqual(gigachat.kind, .gigachat)
        XCTAssertEqual(gigachat.baseURL, "https://api.giga.chat/v1")
        XCTAssertEqual(gigachat.gigachatScope, .personal)

        let yandexID = model.addProvider(preset: .yandex)
        let yandex = try XCTUnwrap(model.provider(id: yandexID))
        XCTAssertEqual(yandex.kind, .yandex)
        XCTAssertEqual(yandex.baseURL, "https://ai.api.cloud.yandex.net/v1")
        XCTAssertNil(yandex.folderID)

        var changedGigaChat = gigachat
        changedGigaChat.gigachatScope = .businessPackage
        model.updateProvider(changedGigaChat)

        var changedYandex = yandex
        changedYandex.folderID = "b1gFolder"
        model.updateProvider(changedYandex)

        let reloaded = AppModel(
            storage: AppStorage(directoryURL: directory),
            keychain: KeychainStore(service: "local.aihub.tests.\(UUID().uuidString)")
        )
        XCTAssertEqual(reloaded.provider(id: yandexID)?.folderID, "b1gFolder")
        XCTAssertEqual(reloaded.provider(id: gigachatID)?.gigachatScope, .businessPackage)
    }

    func testProjectHierarchyDocumentsTasksAndPersistence() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        let projectID = model.createProject(
            name: "Аналитический сайт",
            goal: "Показывать аналитику",
            passport: "Фундаментальные правила"
        )
        XCTAssertEqual(model.workspaceMode, .projects)
        XCTAssertEqual(model.selectedProjectID, projectID)
        let project = try XCTUnwrap(model.project(id: projectID))
        XCTAssertEqual(project.sections.map(\.title), ["Главная"])
        let rootID = try XCTUnwrap(project.sections.first?.id)

        let reportsID = try XCTUnwrap(model.addSection(
            projectID: projectID,
            parentID: rootID,
            title: "Отчёты"
        ))
        let exportID = try XCTUnwrap(model.addSection(
            projectID: projectID,
            parentID: reportsID,
            title: "Экспорт"
        ))
        let documentID = try XCTUnwrap(model.addDocument(
            projectID: projectID,
            sectionID: reportsID,
            title: "Схема отчёта",
            body: "REPORT_DOC_BODY"
        ))

        var draft = try XCTUnwrap(model.newTaskDraft(projectID: projectID))
        XCTAssertEqual(draft.code, "T-001")
        draft.title = "Собрать недельный отчёт"
        draft.goal = "PDF и CSV"
        draft.acceptanceCriteria = "Цифры совпадают с источником"
        draft.sectionID = reportsID
        draft.status = .ready
        model.upsertTask(draft, projectID: projectID)

        let saved = try XCTUnwrap(model.project(id: projectID))
        XCTAssertEqual(saved.sections.count, 3)
        XCTAssertEqual(saved.tasks.count, 1)
        XCTAssertEqual(saved.sections.first { $0.id == reportsID }?.documents.first?.id, documentID)
        XCTAssertEqual(model.nextTaskCode(projectID: projectID), "T-002")
        XCTAssertEqual(saved.sectionPath(to: exportID).map(\.title), ["Главная", "Отчёты", "Экспорт"])

        let reloaded = AppModel(
            storage: AppStorage(directoryURL: directory),
            keychain: KeychainStore(service: "local.aihub.tests.\(UUID().uuidString)")
        )
        XCTAssertEqual(reloaded.projects.first?.id, projectID)
        XCTAssertEqual(reloaded.projects.first?.tasks.first?.title, "Собрать недельный отчёт")
        XCTAssertEqual(reloaded.projects.first?.tasks.first?.status, .ready)
        XCTAssertEqual(reloaded.projects.first?.tasks.first?.sectionID, reportsID)

        model.deleteSection(projectID: projectID, sectionID: reportsID)
        let afterDelete = try XCTUnwrap(model.project(id: projectID))
        XCTAssertEqual(afterDelete.sections.count, 1)
        XCTAssertNil(afterDelete.tasks.first?.sectionID)
        XCTAssertTrue(afterDelete.tasks.first?.title == "Собрать недельный отчёт")
    }

    func testRunTaskWithoutAvailableModelDoesNotCreateConversation() throws {
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }

        let projectID = model.createProject(
            name: "Тест",
            goal: "Проверка",
            passport: "Правила"
        )
        let task = try XCTUnwrap(model.newTaskDraft(projectID: projectID))
        model.upsertTask(task, projectID: projectID)
        let conversationCount = model.conversations.count
        let result = model.runTask(
            projectID: projectID,
            taskID: task.id,
            providerID: UUID(),
            modelID: "missing-model"
        )

        XCTAssertNil(result)
        XCTAssertEqual(model.conversations.count, conversationCount)
        XCTAssertNotNil(model.alertMessage)
    }

    func testRunTaskInjectsPassportContextAndUpdatesTaskAndJournal() async throws {
        var capturedMessages: [[ChatMessage]] = []
        let (model, directory) = makeModel { _, _, _, messages in
            capturedMessages.append(messages)
            return AsyncThrowingStream { continuation in
                continuation.yield(.text("Готовый результат"))
                continuation.finish()
            }
        }
        defer { try? FileManager.default.removeItem(at: directory) }

        let providerID = model.addProvider(preset: .openAI)
        model.setModels(["gpt-5"], for: providerID)

        let projectID = model.createProject(
            name: "Аналитический сайт",
            goal: "Показывать аналитику",
            passport: "ROOT_RULE_ALWAYS"
        )
        let rootSectionID = try XCTUnwrap(model.project(id: projectID)?.sections.first?.id)
        model.mutateSection(projectID: projectID, sectionID: rootSectionID) { section in
            section.title = "Аналитика"
            section.summary = "Метрики"
            section.passport = "ANALYTICS_PASSPORT"
        }
        let reportsID = try XCTUnwrap(model.addSection(
            projectID: projectID, parentID: rootSectionID, title: "Отчёты"
        ))
        model.mutateSection(projectID: projectID, sectionID: reportsID) { section in
            section.summary = "Регулярные отчёты"
            section.passport = "REPORTS_PASSPORT"
        }
        let siblingID = try XCTUnwrap(model.addSection(
            projectID: projectID, parentID: rootSectionID, title: "Дашборды"
        ))
        model.mutateSection(projectID: projectID, sectionID: siblingID) { section in
            section.passport = "SIBLING_SECRET_PASSPORT"
        }
        model.addDocument(
            projectID: projectID,
            sectionID: rootSectionID,
            title: "Методика",
            body: "ANALYTICS_DOC_BODY"
        )
        model.addDocument(
            projectID: projectID,
            sectionID: reportsID,
            title: "Схема отчёта",
            body: "REPORT_DOC_BODY"
        )
        model.addDocument(
            projectID: projectID,
            sectionID: siblingID,
            title: "Дашборд",
            body: "SIBLING_SECRET_BODY"
        )

        var task = try XCTUnwrap(model.newTaskDraft(projectID: projectID))
        task.title = "Собрать отчёт"
        task.goal = "Подготовить недельный отчёт"
        task.acceptanceCriteria = "PDF и CSV"
        task.sectionID = reportsID
        task.status = .ready
        model.upsertTask(task, projectID: projectID)

        let conversationID = model.runTask(
            projectID: projectID,
            taskID: task.id,
            providerID: providerID,
            modelID: "gpt-5"
        )
        XCTAssertNotNil(conversationID)
        for _ in 0..<100 where model.streamingConversationID != nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertEqual(model.streamingConversationID, nil)
        let sentMessages = try XCTUnwrap(capturedMessages.first)
        let systemContext = try XCTUnwrap(sentMessages.first)
        XCTAssertEqual(systemContext.role, .system)
        XCTAssertTrue(systemContext.content.contains("ROOT_RULE_ALWAYS"))
        XCTAssertTrue(systemContext.content.contains("ANALYTICS_PASSPORT"))
        XCTAssertTrue(systemContext.content.contains("REPORTS_PASSPORT"))
        XCTAssertTrue(systemContext.content.contains("ANALYTICS_DOC_BODY"))
        XCTAssertTrue(systemContext.content.contains("REPORT_DOC_BODY"))
        XCTAssertFalse(systemContext.content.contains("SIBLING_SECRET_PASSPORT"))
        XCTAssertFalse(systemContext.content.contains("SIBLING_SECRET_BODY"))
        XCTAssertEqual(sentMessages.last?.role, .user)
        XCTAssertTrue(sentMessages.last?.content.contains("Задача \(task.code)") == true)

        let finalProject = try XCTUnwrap(model.project(id: projectID))
        XCTAssertEqual(finalProject.tasks.first?.status, .review)
        XCTAssertEqual(finalProject.runs.last?.status, .completed)
        XCTAssertEqual(finalProject.runs.last?.taskID, task.id)
        XCTAssertEqual(finalProject.runs.last?.responsePreview, "Готовый результат")
        XCTAssertEqual(finalProject.runs.last?.contextTokenEstimate,
                       ProjectContextBuilder.build(project: finalProject, targetSectionID: reportsID).estimatedTokens)
        XCTAssertEqual(model.conversation(id: try XCTUnwrap(conversationID))?.taskID, task.id)
        XCTAssertEqual(model.streamingConversationID, nil)
        XCTAssertTrue(model.usageRecords.isEmpty)
    }

    func testActualUsageIsRecordedPerProviderProjectAndChat() async throws {
        let usage = TokenUsage(
            inputTokens: 321,
            outputTokens: 42,
            cachedInputTokens: 111,
            reasoningTokens: 7
        )
        let (model, directory) = makeModel { _, _, _, _ in
            AsyncThrowingStream { continuation in
                continuation.yield(.text("Ответ"))
                continuation.yield(.usage(usage))
                continuation.finish()
            }
        }
        defer { try? FileManager.default.removeItem(at: directory) }

        let providerID = model.addProvider(preset: .openAI)
        model.setModels(["gpt-5"], for: providerID)
        let providerName = try XCTUnwrap(model.provider(id: providerID)?.name)
        let chatID = try XCTUnwrap(model.selectedConversationID)

        let projectID = model.createProject(
            name: "План отчётности",
            goal: "Проверить учёт токенов",
            passport: "Правила"
        )
        var task = try XCTUnwrap(model.newTaskDraft(projectID: projectID))
        task.title = "Посчитать токены"
        task.goal = "Получить ответ API"
        task.acceptanceCriteria = "Фактический usage записан"
        task.status = .ready
        model.upsertTask(task, projectID: projectID)

        let taskChatID = try XCTUnwrap(model.runTask(
            projectID: projectID,
            taskID: task.id,
            providerID: providerID,
            modelID: "gpt-5"
        ))
        for _ in 0..<100 where model.streamingConversationID != nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        let project = try XCTUnwrap(model.project(id: projectID))
        let run = try XCTUnwrap(project.runs.last)
        XCTAssertEqual(run.usage, usage)
        XCTAssertEqual(run.status, .completed)
        XCTAssertEqual(model.usageRecords.count, 1)
        let projectRecord = try XCTUnwrap(model.usageRecords.first)
        XCTAssertEqual(projectRecord.usage, usage)
        XCTAssertEqual(projectRecord.providerID, providerID)
        XCTAssertEqual(projectRecord.providerName, providerName)
        XCTAssertEqual(projectRecord.modelID, "gpt-5")
        XCTAssertEqual(projectRecord.projectID, projectID)
        XCTAssertEqual(projectRecord.projectName, "План отчётности")
        XCTAssertEqual(projectRecord.taskID, task.id)
        XCTAssertEqual(projectRecord.conversationID, taskChatID)
        XCTAssertEqual(projectRecord.runID, run.id)

        // Обычный чат вне проекта тоже учитывается в общем расходе API.
        model.conversations[0].providerID = providerID
        model.conversations[0].modelID = "gpt-5"
        XCTAssertTrue(model.sendMessage(in: chatID, text: "Привет"))
        for _ in 0..<100 where model.streamingConversationID != nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(model.usageRecords.count, 2)
        let chatRecord = try XCTUnwrap(model.usageRecords.last)
        XCTAssertNil(chatRecord.projectID)
        XCTAssertEqual(chatRecord.conversationID, chatID)
        XCTAssertNil(chatRecord.runID)
        XCTAssertEqual(TokenUsageAggregator.totals(model.usageRecords).totalTokens, usage.totalTokens * 2)

        let reloaded = AppModel(
            storage: AppStorage(directoryURL: directory),
            keychain: KeychainStore(service: "local.aihub.tests.\(UUID().uuidString)")
        )
        XCTAssertEqual(reloaded.usageRecords.count, 2)
        XCTAssertEqual(reloaded.usageRecords.map(\.usage), model.usageRecords.map(\.usage))
        XCTAssertEqual(reloaded.usageRecords.first?.projectID, projectID)
        XCTAssertEqual(reloaded.usageRecords.last?.projectID, nil)
        XCTAssertEqual(reloaded.project(id: projectID)?.runs.last?.usage, usage)
    }
}
