import XCTest
import SwiftUI
import AppKit
@testable import AIHub
@testable import AIHubCore

final class SnapshotTests: XCTestCase {
    @MainActor
    func testRenderSnapshots() throws {
        guard let snapshotDirectory = ProcessInfo.processInfo.environment["AIHUB_SNAPSHOT_DIR"],
              !snapshotDirectory.isEmpty else {
            throw XCTSkip("AIHUB_SNAPSHOT_DIR не задан")
        }

        let directory = URL(fileURLWithPath: snapshotDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storageDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AIHubSnapshot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storageDirectory) }

        let model = AppModel(
            storage: AppStorage(directoryURL: storageDirectory),
            keychain: KeychainStore(service: "local.aihub.snapshot.\(UUID().uuidString)")
        )
        model.isProviderManagerPresented = false

        let providerID = model.addProvider(preset: .openAI)
        model.setModels(["gpt-5-mini", "gpt-5"], for: providerID)
        let anthropicID = model.addProvider(preset: .anthropic)
        model.setModels(["claude-sonnet-4-5", "claude-opus-4-1"], for: anthropicID)
        let geminiID = model.addProvider(preset: .gemini)
        model.setModels(["gemini-2.5-flash", "gemini-2.5-pro"], for: geminiID)
        let gigachatID = model.addProvider(preset: .gigachat)
        model.setModels(["GigaChat", "GigaChat-2-Max"], for: gigachatID)
        if var provider = model.provider(id: gigachatID) {
            provider.gigachatScope = .businessPayAsYouGo
            model.updateProvider(provider)
        }
        let yandexID = model.addProvider(preset: .yandex)
        model.setModels(["yandexgpt/latest", "yandexgpt-lite/latest"], for: yandexID)
        if var provider = model.provider(id: yandexID) {
            provider.folderID = "b1gFolder"
            model.updateProvider(provider)
        }

        let conversationID = try XCTUnwrap(model.selectedConversationID)
        model.selectModel(conversationID: conversationID, providerID: providerID, modelID: "gpt-5")
        if var provider = model.provider(id: providerID) {
            provider.extraHeaders = ["X-Title": "AI Hub"]
            model.updateProvider(provider)
        }

        // This method just exercises a state that looks like a real answer.
        try saveSnapshot(
            AnyView(ChatView(conversationID: conversationID).environment(model)),
            size: CGSize(width: 880, height: 720),
            to: directory.appendingPathComponent("chat-empty.png")
        )

        try saveSnapshot(
            AnyView(ProviderManagerView().environment(model)),
            size: CGSize(width: 1010, height: 680),
            to: directory.appendingPathComponent("providers.png")
        )

        let chatWithMessages = AppModel(
            storage: AppStorage(directoryURL: storageDirectory.appendingPathComponent("second")),
            keychain: KeychainStore(service: "local.aihub.snapshot.second.\(UUID().uuidString)")
        )
        chatWithMessages.isProviderManagerPresented = false
        let id = chatWithMessages.addProvider(preset: .openAI)
        chatWithMessages.setModels(["gpt-5"], for: id)
        var conversation = Conversation(
            title: "Объясни, как работает SSE",
            providerID: id,
            modelID: "gpt-5",
            messages: [
                ChatMessage(role: .user, content: "Объясни кратко, как работает Server-Sent Events. Приведи пример."),
                ChatMessage(
                    role: .assistant,
                    content: "**SSE** — это способ получать поток событий от сервера по обычному HTTP.\n\nСервер отвечает с `Content-Type: text/event-stream` и присылает события:\n\n```swift\nlet stream = ProviderClient.stream(...)\nfor try await event in stream {\n    print(event)\n}\n```\n\nКаждое событие отделяется пустой строкой, а JSON приходит в поле `data:`. Это удобно для ответов ИИ по мере генерации.",
                    reasoning: "Нужно объяснить коротко, дать пример кода и отметить разделитель событий."
                )
            ]
        )
        chatWithMessages.conversations = [conversation]
        chatWithMessages.selectedConversationID = conversation.id
        conversation = chatWithMessages.conversations[0]
        try saveSnapshot(
            AnyView(
                ChatView(conversationID: conversation.id)
                    .environment(chatWithMessages)
                    .frame(width: 880, height: 720)
            ),
            size: CGSize(width: 880, height: 720),
            to: directory.appendingPathComponent("chat-messages.png")
        )
        try saveSnapshot(
            AnyView(
                SidebarView()
                    .environment(chatWithMessages)
                    .background(Color(nsColor: .windowBackgroundColor))
            ),
            size: CGSize(width: 280, height: 720),
            to: directory.appendingPathComponent("sidebar.png")
        )
        try saveSnapshot(
            AnyView(
                ChatView(conversationID: conversation.id)
                    .environment(chatWithMessages)
                    .frame(width: 880, height: 720)
            ),
            size: CGSize(width: 880, height: 720),
            to: directory.appendingPathComponent("chat-messages-dark.png"),
            dark: true
        )
        try saveSnapshot(
            AnyView(ModelPickerPopover(conversationID: conversationID).environment(model)),
            size: CGSize(width: 390, height: 440),
            to: directory.appendingPathComponent("model-picker.png")
        )
        try saveSnapshot(
            AnyView(
                AddProviderPopover { _ in }
                    .environment(model)
            ),
            size: CGSize(width: 390, height: 590),
            to: directory.appendingPathComponent("add-provider.png")
        )
        try saveSnapshot(
            AnyView(
                ModelSelectionSheet(
                    providerName: "OpenAI",
                    models: [
                        "gpt-5", "gpt-5-mini", "gpt-5-nano", "gpt-4.1", "gpt-4.1-mini",
                        "gpt-4o", "gpt-4o-mini", "o3", "o3-mini", "o4-mini"
                    ],
                    initiallySelected: ["gpt-5", "gpt-4.1"]
                ) { _ in }
            ),
            size: CGSize(width: 530, height: 610),
            to: directory.appendingPathComponent("model-selection.png")
        )
        try saveSnapshot(
            AnyView(
                ProviderEditorView(providerID: providerID)
                    .environment(model)
            ),
            size: CGSize(width: 720, height: 1180),
            to: directory.appendingPathComponent("provider-editor-full.png")
        )
        try saveSnapshot(
            AnyView(
                ProviderEditorView(providerID: gigachatID)
                    .environment(model)
            ),
            size: CGSize(width: 720, height: 1240),
            to: directory.appendingPathComponent("provider-gigachat.png")
        )
        try saveSnapshot(
            AnyView(
                ProviderEditorView(providerID: yandexID)
                    .environment(model)
            ),
            size: CGSize(width: 720, height: 1240),
            to: directory.appendingPathComponent("provider-yandex.png")
        )

        // MARK: - Проекты и паспорта

        let projectModel = AppModel(
            storage: AppStorage(directoryURL: storageDirectory.appendingPathComponent("project")),
            keychain: KeychainStore(service: "local.aihub.snapshot.project.\(UUID().uuidString)")
        )
        projectModel.isProviderManagerPresented = false
        let projectProviderID = projectModel.addProvider(preset: .openAI)
        projectModel.setModels(["gpt-5", "gpt-5-mini"], for: projectProviderID)
        let projectID = projectModel.createProject(
            name: "Аналитический сайт",
            goal: "Показывать живую продуктовую аналитику и отчёты",
            passport: """
            ## Фундаментальные правила
            - Источник истины — паспорта и документы проекта.
            - Не выдумывать цифры и не читать соседние разделы.

            ## Дизайн и стиль
            - Светлая тема, акцент #5A4CF0, скругления 12 px, шрифт SF Pro.
            - Графики — спокойные, без 3D и лишних теней.

            ## Правила работы AI
            - Сначала паспорт проекта, потом паспорт раздела.
            - В конце задачи перечислить, какие документы нужно обновить.
            """
        )
        let analyticsID = try XCTUnwrap(projectModel.project(id: projectID)?.sections.first?.id)
        projectModel.mutateSection(projectID: projectID, sectionID: analyticsID) { section in
            section.title = "Аналитика"
            section.summary = "Метрики, методики и исследования"
            section.passport = """
            ## Назначение
            Раздел отвечает за продуктовые метрики и правила их расчёта.

            ## Границы
            - Входит: методики, определения метрик, сверка цифр.
            - Не входит: дизайн дашбордов и техническая выгрузка.
            """
        }
        let reportsID = try XCTUnwrap(projectModel.addSection(
            projectID: projectID, parentID: analyticsID, title: "Отчёты"
        ))
        projectModel.mutateSection(projectID: projectID, sectionID: reportsID) { section in
            section.summary = "Регулярные недельные и месячные отчёты"
            section.passport = """
            ## Назначение
            Сборка и проверка регулярных отчётов по метрикам.

            ## Критерии качества
            - Цифры сходятся с источником.
            - В отчёте есть период, валюта и пояснение аномалий.
            """
        }
        let exportID = try XCTUnwrap(projectModel.addSection(
            projectID: projectID, parentID: reportsID, title: "Экспорт"
        ))
        projectModel.mutateSection(projectID: projectID, sectionID: exportID) { section in
            section.summary = "Выгрузка отчётов в PDF и CSV"
            section.passport = "Правила формирования PDF и CSV, имена файлов и проверка полноты выгрузки."
        }
        let dashboardsID = try XCTUnwrap(projectModel.addSection(
            projectID: projectID, parentID: analyticsID, title: "Дашборды"
        ))
        projectModel.mutateSection(projectID: projectID, sectionID: dashboardsID) { section in
            section.summary = "Визуализация метрик и фильтры"
            section.passport = "Состав дашбордов, фильтры, периоды и требования к визуализации."
        }

        projectModel.addDocument(
            projectID: projectID,
            sectionID: analyticsID,
            title: "Методика расчёта метрик",
            body: "Определения DAU, WAU, retention и правила исключения тестовых аккаунтов."
        )
        projectModel.addDocument(
            projectID: projectID,
            sectionID: reportsID,
            title: "Схема недельного отчёта",
            body: "Разделы отчёта: выручка, новые пользователи, возвраты, воронка и комментарии аналитика. Для каждого показателя указан период и источник."
        )
        projectModel.addDocument(
            projectID: projectID,
            sectionID: exportID,
            title: "Правила экспорта PDF",
            body: "Формат A4, поля 16 мм, имя файла weekly-report-YYYY-WW.pdf, обязательный блок с датой выгрузки."
        )
        projectModel.addDocument(
            projectID: projectID,
            sectionID: dashboardsID,
            title: "Реестр дашбордов",
            body: "Главный дашборд — ключевые метрики, воронка — пошаговые конверсии, когорты — удержание по неделям."
        )

        func addTask(
            _ title: String,
            goal: String = "",
            criteria: String = "",
            sectionID: UUID?,
            status: ProjectTaskStatus,
            priority: ProjectTaskPriority = .normal
        ) throws -> ProjectTask {
            var task = try XCTUnwrap(projectModel.newTaskDraft(projectID: projectID))
            task.title = title
            task.goal = goal
            task.acceptanceCriteria = criteria
            task.sectionID = sectionID
            task.status = status
            task.priority = priority
            projectModel.upsertTask(task, projectID: projectID)
            return task
        }

        let reportTask = try addTask(
            "Собрать недельный отчёт по метрикам",
            goal: "Подготовить отчёт за 48-ю неделю с выручкой, DAU и возвратами.",
            criteria: "PDF и CSV совпадают с источником, есть комментарий по отклонениям.",
            sectionID: reportsID,
            status: .ready,
            priority: .high
        )
        _ = try addTask(
            "Добавить карту воронки на дашборд",
            sectionID: dashboardsID,
            status: .idea
        )
        _ = try addTask(
            "Пересчитать когорты за ноябрь",
            goal: "Обновить retention-когорты после изменения методики.",
            criteria: "Новые значения сверены с прошлой версией.",
            sectionID: analyticsID,
            status: .inProgress,
            priority: .normal
        )
        _ = try addTask(
            "Проверить экспорт PDF",
            goal: "Убедиться, что новый шаблон PDF правильно переносит таблицы.",
            criteria: "Три тестовых отчёта выгружены без обрезки таблиц.",
            sectionID: exportID,
            status: .review,
            priority: .normal
        )
        _ = try addTask(
            "Обновить структуру главной",
            goal: "Утвердить финальный состав блоков главной страницы.",
            criteria: "Структура согласована и описана в паспорте раздела.",
            sectionID: analyticsID,
            status: .done,
            priority: .low
        )
        _ = try addTask(
            "Подключить источник событий",
            goal: "Настроить поступление событий из продукта.",
            criteria: "Тестовые события появились в хранилище.",
            sectionID: analyticsID,
            status: .blocked,
            priority: .critical
        )

        let reportRunID = UUID()
        let reportRunUsage = TokenUsage(
            inputTokens: 1_248,
            outputTokens: 286,
            cachedInputTokens: 420,
            reasoningTokens: 72
        )
        let secondProviderID = projectModel.addProvider(preset: .anthropic)
        projectModel.setModels(["claude-sonnet-4-5"], for: secondProviderID)

        if let project = projectModel.project(id: projectID) {
            let pack = ProjectContextBuilder.build(project: project, targetSectionID: reportsID)
            projectModel.mutateProject(projectID) { project in
                project.runs = [
                    ProjectRun(
                        id: reportRunID,
                        taskID: reportTask.id,
                        taskCode: reportTask.code,
                        taskTitle: reportTask.title,
                        sectionID: reportsID,
                        providerID: projectProviderID,
                        providerName: "OpenAI",
                        modelID: "gpt-5",
                        startedAt: Date().addingTimeInterval(-3600),
                        finishedAt: Date().addingTimeInterval(-3540),
                        status: .completed,
                        contextRoute: pack.route,
                        contextTokenEstimate: pack.estimatedTokens,
                        fullProjectTokenEstimate: pack.fullProjectEstimatedTokens,
                        promptPreview: "Задача \(reportTask.code): собрать недельный отчёт",
                        responsePreview: "Отчёт за 48-ю неделю готов: выручка выросла на 6,4%, DAU — 18 420. Ниже — таблица и комментарий по возвратам.",
                        usage: reportRunUsage
                    ),
                    ProjectRun(
                        taskCode: "T-004",
                        taskTitle: "Проверить экспорт PDF",
                        sectionID: exportID,
                        providerID: projectProviderID,
                        providerName: "OpenAI",
                        modelID: "gpt-5-mini",
                        startedAt: Date().addingTimeInterval(-1800),
                        finishedAt: Date().addingTimeInterval(-1798),
                        status: .failed,
                        contextRoute: pack.route,
                        contextTokenEstimate: pack.estimatedTokens,
                        fullProjectTokenEstimate: pack.fullProjectEstimatedTokens,
                        promptPreview: "Проверить экспорт PDF",
                        errorMessage: "API вернул ошибку 429: rate limit exceeded"
                    )
                ]
            }
            let now = Date()
            projectModel.usageRecords = [
                TokenUsageRecord(
                    createdAt: now.addingTimeInterval(-3000),
                    providerID: projectProviderID,
                    providerName: "OpenAI",
                    modelID: "gpt-5",
                    projectID: projectID,
                    projectName: "Аналитический сайт",
                    taskID: reportTask.id,
                    conversationID: UUID(),
                    runID: reportRunID,
                    usage: reportRunUsage
                ),
                TokenUsageRecord(
                    createdAt: now.addingTimeInterval(-2000),
                    providerID: projectProviderID,
                    providerName: "OpenAI",
                    modelID: "gpt-5",
                    projectID: projectID,
                    projectName: "Аналитический сайт",
                    usage: TokenUsage(
                        inputTokens: 486,
                        outputTokens: 94,
                        cachedInputTokens: 128,
                        reasoningTokens: 18
                    )
                ),
                TokenUsageRecord(
                    createdAt: now.addingTimeInterval(-1000),
                    providerID: secondProviderID,
                    providerName: "Anthropic",
                    modelID: "claude-sonnet-4-5",
                    projectID: projectID,
                    projectName: "Аналитический сайт",
                    usage: TokenUsage(
                        inputTokens: 920,
                        outputTokens: 172,
                        cachedInputTokens: 240
                    )
                ),
                TokenUsageRecord(
                    createdAt: now.addingTimeInterval(-500),
                    providerID: projectProviderID,
                    providerName: "OpenAI",
                    modelID: "gpt-5",
                    usage: TokenUsage(inputTokens: 310, outputTokens: 48)
                )
            ]
        }

        try saveSnapshot(
            AnyView(ProjectView(projectID: projectID).environment(projectModel)),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-passport-root.png")
        )
        try saveSnapshot(
            AnyView(ProjectView(projectID: projectID, initialTab: .structure).environment(projectModel)),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-structure.png")
        )
        try saveSnapshot(
            AnyView(
                ProjectView(
                    projectID: projectID,
                    initialTab: .structure,
                    initialSelectedSectionID: reportsID
                )
                .environment(projectModel)
            ),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-structure-selected.png")
        )
        try saveSnapshot(
            AnyView(
                ProjectView(
                    projectID: projectID,
                    initialTab: .passport,
                    initialSelectedSectionID: reportsID
                )
                .environment(projectModel)
            ),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-passport-section.png")
        )
        try saveSnapshot(
            AnyView(ProjectView(projectID: projectID, initialTab: .tasks).environment(projectModel)),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-tasks.png")
        )
        try saveSnapshot(
            AnyView(ProjectView(projectID: projectID, initialTab: .journal).environment(projectModel)),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-journal.png")
        )
        try saveSnapshot(
            AnyView(UsageDashboardView().environment(projectModel)),
            size: CGSize(width: 860, height: 680),
            to: directory.appendingPathComponent("usage-dashboard-api.png")
        )
        try saveSnapshot(
            AnyView(UsageDashboardView(initialDimension: .projects).environment(projectModel)),
            size: CGSize(width: 860, height: 680),
            to: directory.appendingPathComponent("usage-dashboard-projects.png")
        )
        try saveSnapshot(
            AnyView(ProjectView(projectID: projectID, initialTab: .tasks).environment(projectModel)),
            size: CGSize(width: 920, height: 760),
            to: directory.appendingPathComponent("project-tasks-dark.png"),
            dark: true
        )
        try saveSnapshot(
            AnyView(
                SidebarView()
                    .environment(projectModel)
                    .background(Color(nsColor: .windowBackgroundColor))
            ),
            size: CGSize(width: 280, height: 720),
            to: directory.appendingPathComponent("sidebar-projects.png")
        )
        try saveSnapshot(
            AnyView(NewProjectSheet().environment(projectModel)),
            size: CGSize(width: 720, height: 650),
            to: directory.appendingPathComponent("project-new-sheet.png")
        )
        try saveSnapshot(
            AnyView(TaskRunSheet(projectID: projectID, taskID: reportTask.id).environment(projectModel)),
            size: CGSize(width: 720, height: 660),
            to: directory.appendingPathComponent("project-run-sheet.png")
        )
        try saveSnapshot(
            AnyView(TaskEditorSheet(projectID: projectID, task: reportTask, isNew: false).environment(projectModel)),
            size: CGSize(width: 680, height: 610),
            to: directory.appendingPathComponent("project-task-editor.png")
        )

        let emptyModel = AppModel(
            storage: AppStorage(directoryURL: storageDirectory.appendingPathComponent("empty")),
            keychain: KeychainStore(service: "local.aihub.snapshot.empty.\(UUID().uuidString)")
        )
        emptyModel.isProviderManagerPresented = false
        try saveSnapshot(
            AnyView(ProviderManagerView().environment(emptyModel)),
            size: CGSize(width: 1010, height: 680),
            to: directory.appendingPathComponent("providers-empty.png")
        )
    }

    @MainActor
    private func saveSnapshot(_ view: AnyView, size: CGSize, to url: URL, dark: Bool = false) throws {
        _ = NSApplication.shared
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        hosting.appearance = appearance

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        hosting.needsLayout = true
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        hosting.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            XCTFail("Не удалось отрисовать снимок")
            return
        }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            XCTFail("Не удалось закодировать снимок в PNG")
            return
        }
        try png.write(to: url)
        window.close()
    }
}
