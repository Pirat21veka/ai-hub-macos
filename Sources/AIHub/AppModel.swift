import Foundation
import Observation
import AIHubCore

enum WorkspaceMode: String {
    case chats
    case projects
}

typealias ChatStreamFactory = (
    ProviderConfig,
    String,
    String,
    [ChatMessage]
) -> AsyncThrowingStream<ChatStreamEvent, Error>

private struct StreamAccountingContext {
    let providerID: UUID
    let providerName: String
    let modelID: String
    let projectID: UUID?
    let projectName: String?
    let taskID: UUID?
    let conversationID: UUID
}

@MainActor
@Observable
final class AppModel {
    var providers: [ProviderConfig] = []
    var conversations: [Conversation] = []
    var projects: [AIProject] = []
    var usageRecords: [TokenUsageRecord] = []
    var selectedConversationID: UUID?
    var selectedProjectID: UUID?
    var workspaceMode: WorkspaceMode = .chats
    var isProviderManagerPresented = false
    var isNewProjectSheetPresented = false
    var isUsageDashboardPresented = false
    var streamingConversationID: UUID?
    var alertMessage: String?

    @ObservationIgnored private let storage: AppStorage
    @ObservationIgnored private let keychain: KeychainStore
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored private var streamRunID: UUID?
    @ObservationIgnored private var activeProjectRunID: UUID?
    @ObservationIgnored private let streamFactory: ChatStreamFactory
    @ObservationIgnored private var streamUsage: TokenUsage?
    @ObservationIgnored private var streamAccountingContext: StreamAccountingContext?

    init(
        storage: AppStorage = AppStorage(),
        keychain: KeychainStore = KeychainStore(),
        streamFactory: @escaping ChatStreamFactory = { config, apiKey, modelID, messages in
            ProviderClient.stream(
                config: config,
                apiKey: apiKey,
                model: modelID,
                messages: messages
            )
        }
    ) {
        self.storage = storage
        self.keychain = keychain
        self.streamFactory = streamFactory

        let loaded = storage.loadWithRecovery()
        self.providers = loaded.state.providers
        self.conversations = loaded.state.conversations
        self.projects = loaded.state.projects
        self.usageRecords = loaded.state.usageRecords
        self.alertMessage = loaded.warning

        if conversations.isEmpty {
            let conversation = Conversation()
            conversations = [conversation]
        }

        sanitizeLoadedState()
        sanitizeLoadedProjects()
        selectedConversationID = sortedConversations.first?.id
        selectedProjectID = sortedProjects.first?.id
        isProviderManagerPresented = providers.isEmpty && loaded.warning == nil
    }

    // MARK: - Производные данные

    var sortedConversations: [Conversation] {
        conversations.sorted { lhs, rhs in
            if lhs.updatedAt == rhs.updatedAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    var sortedProjects: [AIProject] {
        projects.sorted { lhs, rhs in
            if lhs.updatedAt == rhs.updatedAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    func conversation(id: UUID) -> Conversation? {
        conversations.first { $0.id == id }
    }

    func provider(id: UUID) -> ProviderConfig? {
        providers.first { $0.id == id }
    }

    func project(id: UUID) -> AIProject? {
        projects.first { $0.id == id }
    }

    var selectedProject: AIProject? {
        guard let selectedProjectID else { return nil }
        return project(id: selectedProjectID)
    }

    func section(projectID: UUID, sectionID: UUID) -> ProjectSection? {
        project(id: projectID)?.section(id: sectionID)
    }

    func task(projectID: UUID, taskID: UUID) -> ProjectTask? {
        project(id: projectID)?.tasks.first { $0.id == taskID }
    }

    var selectedConversation: Conversation? {
        guard let selectedConversationID else { return nil }
        return conversation(id: selectedConversationID)
    }

    var hasModels: Bool {
        providers.contains { !$0.models.isEmpty }
    }

    // MARK: - Рабочие пространства

    func selectWorkspace(_ mode: WorkspaceMode) {
        workspaceMode = mode
        if mode == .projects {
            if let selectedProjectID, project(id: selectedProjectID) != nil {
                return
            } else {
                selectedProjectID = sortedProjects.first?.id
            }
        }
    }

    func selectProject(_ id: UUID) {
        guard projects.contains(where: { $0.id == id }) else { return }
        selectedProjectID = id
        workspaceMode = .projects
    }

    // MARK: - Диалоги

    func selectConversation(_ id: UUID) {
        guard conversations.contains(where: { $0.id == id }) else { return }
        selectedConversationID = id
        workspaceMode = .chats
    }

    func newConversation() {
        workspaceMode = .chats
        if let empty = sortedConversations.first(where: { $0.messages.isEmpty }) {
            selectedConversationID = empty.id
            return
        }

        var conversation = Conversation()
        if let preferred = preferredModel() {
            conversation.providerID = preferred.providerID
            conversation.modelID = preferred.modelID
        }
        conversations.append(conversation)
        selectedConversationID = conversation.id
        persist()
    }

    func deleteConversation(_ id: UUID) {
        if streamingConversationID == id {
            cancelStreaming()
        }
        conversations.removeAll { $0.id == id }

        if conversations.isEmpty {
            var conversation = Conversation()
            if let preferred = preferredModel() {
                conversation.providerID = preferred.providerID
                conversation.modelID = preferred.modelID
            }
            conversations.append(conversation)
        }

        if selectedConversationID == id || selectedConversationID == nil {
            selectedConversationID = sortedConversations.first?.id
        }
        persist()
    }

    func selectModel(conversationID: UUID, providerID: UUID, modelID: String) {
        guard let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }),
              let provider = provider(id: providerID),
              provider.models.contains(modelID) else { return }

        if streamingConversationID == conversationID { return }
        conversations[conversationIndex].providerID = providerID
        conversations[conversationIndex].modelID = modelID
        persist()
    }

    // MARK: - Провайдеры

    @discardableResult
    func addProvider(preset: ProviderPreset) -> UUID {
        addProvider(name: preset.name, kind: preset.kind, baseURL: preset.baseURL)
    }

    @discardableResult
    func addProvider(name: String, kind: ProviderKind, baseURL: String) -> UUID {
        var provider = ProviderConfig(
            name: uniqueProviderName(from: name),
            kind: kind,
            baseURL: baseURL
        )
        if kind == .gigachat, provider.gigachatScope == nil {
            provider.gigachatScope = .personal
        }
        providers.append(provider)
        normalizeSelections()
        persist()
        return provider.id
    }

    func updateProvider(_ provider: ProviderConfig) {
        guard let index = providers.firstIndex(where: { $0.id == provider.id }) else { return }
        providers[index] = provider
        normalizeSelections()
        persist()
    }

    func setModels(_ models: [String], for providerID: UUID) {
        guard let index = providers.firstIndex(where: { $0.id == providerID }) else { return }
        var seen = Set<String>()
        let cleaned = models.compactMap { raw -> String? in
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value).inserted else { return nil }
            return value
        }
        providers[index].models = cleaned
        normalizeSelections()
        persist()
    }

    func setExtraHeaders(_ headers: [String: String], for providerID: UUID) {
        guard let index = providers.firstIndex(where: { $0.id == providerID }) else { return }
        providers[index].extraHeaders = headers
        persist()
    }

    func deleteProvider(_ id: UUID) {
        if let streamingID = streamingConversationID,
           conversation(id: streamingID)?.providerID == id {
            cancelStreaming()
        }

        do {
            try keychain.deleteAPIKey(for: id)
        } catch {
            alertMessage = error.localizedDescription
        }

        providers.removeAll { $0.id == id }
        Task {
            await GigaChatAuth.shared.invalidate(providerID: id)
        }
        for index in conversations.indices where conversations[index].providerID == id {
            conversations[index].providerID = nil
            conversations[index].modelID = nil
        }
        normalizeSelections()
        persist()
    }

    func loadAPIKey(for providerID: UUID) -> String {
        do {
            return try keychain.apiKey(for: providerID) ?? ""
        } catch {
            alertMessage = error.localizedDescription
            return ""
        }
    }

    @discardableResult
    func saveAPIKey(_ value: String, for providerID: UUID) -> Bool {
        do {
            try keychain.setAPIKey(value, for: providerID)
            return true
        } catch {
            alertMessage = error.localizedDescription
            return false
        }
    }

    // MARK: - Проекты, паспорта и задачи

    @discardableResult
    func createProject(
        name: String,
        goal: String,
        passport: String = ProjectTemplates.rootPassport
    ) -> UUID {
        let now = Date()
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = AIProject(
            name: cleanName.isEmpty ? "Новый проект" : cleanName,
            goal: goal.trimmingCharacters(in: .whitespacesAndNewlines),
            passport: passport,
            sections: [
                ProjectSection(title: "Главная", createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        )
        projects.append(project)
        selectedProjectID = project.id
        workspaceMode = .projects
        isNewProjectSheetPresented = false
        persist()
        return project.id
    }

    func deleteProject(_ id: UUID) {
        if let activeConversationID = streamingConversationID,
           conversation(id: activeConversationID)?.projectID == id {
            cancelStreaming()
        }
        projects.removeAll { $0.id == id }
        for index in conversations.indices where conversations[index].projectID == id {
            conversations[index].projectID = nil
            conversations[index].taskID = nil
        }
        if selectedProjectID == id {
            selectedProjectID = sortedProjects.first?.id
        }
        persist()
    }

    func mutateProject(_ id: UUID, _ mutate: (inout AIProject) -> Void) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        mutate(&projects[index])
        projects[index].updatedAt = Date()
        persist()
    }

    @discardableResult
    func addSection(projectID: UUID, parentID: UUID? = nil, title: String = "Новый раздел") -> UUID? {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }) else { return nil }
        if let parentID, !projects[projectIndex].sections.contains(where: { $0.id == parentID }) {
            return nil
        }
        let now = Date()
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let section = ProjectSection(
            parentID: parentID,
            title: cleanTitle.isEmpty ? "Новый раздел" : cleanTitle,
            createdAt: now,
            updatedAt: now
        )
        projects[projectIndex].sections.append(section)
        projects[projectIndex].updatedAt = now
        persist()
        return section.id
    }

    func mutateSection(
        projectID: UUID,
        sectionID: UUID,
        _ mutate: (inout ProjectSection) -> Void
    ) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              let sectionIndex = projects[projectIndex].sections.firstIndex(where: { $0.id == sectionID }) else {
            return
        }
        mutate(&projects[projectIndex].sections[sectionIndex])
        projects[projectIndex].sections[sectionIndex].updatedAt = Date()
        projects[projectIndex].updatedAt = Date()
        persist()
    }

    func deleteSection(projectID: UUID, sectionID: UUID) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              projects[projectIndex].sections.contains(where: { $0.id == sectionID }) else {
            return
        }

        var toRemove = Set<UUID>()
        var queue = [sectionID]
        while let current = queue.popLast() {
            guard toRemove.insert(current).inserted else { continue }
            queue.append(contentsOf: projects[projectIndex].sections
                .filter { $0.parentID == current }
                .map(\.id))
        }

        projects[projectIndex].sections.removeAll { toRemove.contains($0.id) }
        for taskIndex in projects[projectIndex].tasks.indices {
            if let sectionID = projects[projectIndex].tasks[taskIndex].sectionID,
               toRemove.contains(sectionID) {
                projects[projectIndex].tasks[taskIndex].sectionID = nil
                projects[projectIndex].tasks[taskIndex].updatedAt = Date()
            }
        }
        projects[projectIndex].updatedAt = Date()
        persist()
    }

    @discardableResult
    func addDocument(
        projectID: UUID,
        sectionID: UUID,
        title: String,
        body: String
    ) -> UUID? {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              let sectionIndex = projects[projectIndex].sections.firstIndex(where: { $0.id == sectionID }) else {
            return nil
        }
        let now = Date()
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let document = ProjectDocument(
            title: cleanTitle.isEmpty ? "Новый документ" : cleanTitle,
            body: body,
            updatedAt: now
        )
        projects[projectIndex].sections[sectionIndex].documents.append(document)
        projects[projectIndex].sections[sectionIndex].updatedAt = now
        projects[projectIndex].updatedAt = now
        persist()
        return document.id
    }

    func updateDocument(
        projectID: UUID,
        sectionID: UUID,
        documentID: UUID,
        title: String,
        body: String
    ) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              let sectionIndex = projects[projectIndex].sections.firstIndex(where: { $0.id == sectionID }),
              let documentIndex = projects[projectIndex].sections[sectionIndex].documents
                .firstIndex(where: { $0.id == documentID }) else { return }
        let now = Date()
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        projects[projectIndex].sections[sectionIndex].documents[documentIndex].title =
            cleanTitle.isEmpty ? "Без названия" : cleanTitle
        projects[projectIndex].sections[sectionIndex].documents[documentIndex].body = body
        projects[projectIndex].sections[sectionIndex].documents[documentIndex].updatedAt = now
        projects[projectIndex].sections[sectionIndex].updatedAt = now
        projects[projectIndex].updatedAt = now
        persist()
    }

    func deleteDocument(projectID: UUID, sectionID: UUID, documentID: UUID) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              let sectionIndex = projects[projectIndex].sections.firstIndex(where: { $0.id == sectionID }) else {
            return
        }
        projects[projectIndex].sections[sectionIndex].documents.removeAll { $0.id == documentID }
        projects[projectIndex].sections[sectionIndex].updatedAt = Date()
        projects[projectIndex].updatedAt = Date()
        persist()
    }

    func nextTaskCode(projectID: UUID) -> String {
        let numbers = project(id: projectID)?.tasks.compactMap { task -> Int? in
            guard task.code.hasPrefix("T-") else { return nil }
            return Int(task.code.dropFirst(2))
        } ?? []
        return String(format: "T-%03d", (numbers.max() ?? 0) + 1)
    }

    func newTaskDraft(projectID: UUID) -> ProjectTask? {
        guard project(id: projectID) != nil else { return nil }
        return ProjectTask(code: nextTaskCode(projectID: projectID), title: "")
    }

    func upsertTask(_ task: ProjectTask, projectID: UUID) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }) else { return }
        var task = task
        task.updatedAt = Date()
        if let taskIndex = projects[projectIndex].tasks.firstIndex(where: { $0.id == task.id }) {
            projects[projectIndex].tasks[taskIndex] = task
        } else {
            if task.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                task.code = nextTaskCode(projectID: projectID)
            }
            projects[projectIndex].tasks.append(task)
        }
        projects[projectIndex].updatedAt = Date()
        persist()
    }

    func deleteTask(projectID: UUID, taskID: UUID) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }) else { return }
        projects[projectIndex].tasks.removeAll { $0.id == taskID }
        projects[projectIndex].updatedAt = Date()
        persist()
    }

    func setTaskStatus(projectID: UUID, taskID: UUID, status: ProjectTaskStatus) {
        guard let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              let taskIndex = projects[projectIndex].tasks.firstIndex(where: { $0.id == taskID }),
              projects[projectIndex].tasks[taskIndex].status != status else { return }
        projects[projectIndex].tasks[taskIndex].status = status
        projects[projectIndex].tasks[taskIndex].updatedAt = Date()
        projects[projectIndex].updatedAt = Date()
        persist()
    }

    /// Создаёт чат, привязанный к проектной задаче, и сразу запускает выполнение
    /// с контекстом, собранным по паспортам.
    @discardableResult
    func runTask(
        projectID: UUID,
        taskID: UUID,
        providerID: UUID,
        modelID: String,
        extraInstruction: String = ""
    ) -> UUID? {
        guard streamingConversationID == nil else {
            alertMessage = "Дождитесь завершения текущего ответа или остановите его."
            return nil
        }
        guard let project = project(id: projectID),
              let task = project.tasks.first(where: { $0.id == taskID }),
              let provider = provider(id: providerID),
              provider.models.contains(modelID) else {
            alertMessage = "Выберите доступную модель и добавьте её в настройках API."
            return nil
        }

        let prompt = ProjectContextBuilder.taskPrompt(
            project: project,
            task: task,
            extraInstruction: extraInstruction
        )
        let titleSource = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var conversation = Conversation(
            title: makeTitle(from: titleSource.isEmpty ? "Задача \(task.code)" : titleSource),
            providerID: providerID,
            modelID: modelID,
            projectID: projectID,
            taskID: taskID
        )
        conversations.append(conversation)
        conversation = conversations[conversations.count - 1]
        let previousConversationID = selectedConversationID
        let previousMode = workspaceMode
        selectedConversationID = conversation.id
        workspaceMode = .chats

        if !sendMessage(in: conversation.id, text: prompt) {
            conversations.removeAll { $0.id == conversation.id }
            selectedConversationID = previousConversationID
            workspaceMode = previousMode
            return nil
        }
        return conversation.id
    }

    // MARK: - Отправка и потоковый ответ

    @discardableResult
    func sendMessage(in conversationID: UUID, text: String) -> Bool {
        guard streamingConversationID == nil else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return false
        }
        guard let providerID = conversations[conversationIndex].providerID,
              let modelID = conversations[conversationIndex].modelID,
              let provider = provider(id: providerID),
              provider.models.contains(modelID) else {
            alertMessage = "Сначала выберите провайдера и модель в верхней части окна."
            return false
        }

        let apiKey: String
        do {
            apiKey = try keychain.apiKey(for: providerID) ?? ""
        } catch {
            alertMessage = error.localizedDescription
            return false
        }

        startStream(
            in: conversationID,
            text: trimmed,
            provider: provider,
            modelID: modelID,
            apiKey: apiKey
        )
        return true
    }

    /// Начинает запрос, когда сообщение уже проверено, а API-ключ прочитан.
    private func startStream(
        in conversationID: UUID,
        text: String,
        provider: ProviderConfig,
        modelID: String,
        apiKey: String
    ) {
        guard let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return
        }

        let conversationSnapshot = conversations[conversationIndex]
        streamUsage = nil
        streamAccountingContext = StreamAccountingContext(
            providerID: provider.id,
            providerName: provider.name,
            modelID: modelID,
            projectID: conversationSnapshot.projectID,
            projectName: conversationSnapshot.projectID.flatMap { project(id: $0)?.name },
            taskID: conversationSnapshot.taskID,
            conversationID: conversationID
        )
        let contextPack = projectContext(for: conversationSnapshot)
        activeProjectRunID = beginProjectRun(
            for: conversationSnapshot,
            context: contextPack,
            provider: provider,
            modelID: modelID,
            prompt: text
        )

        let isFirstUserMessage = !conversations[conversationIndex].messages.contains {
            $0.role == .user
        }
        conversations[conversationIndex].messages.append(
            ChatMessage(role: .user, content: text)
        )
        var history: [ChatMessage] = []
        if let contextPack {
            history.append(ChatMessage(role: .system, content: contextPack.prompt))
        }
        history.append(contentsOf: conversations[conversationIndex].messages)
        let assistant = ChatMessage(role: .assistant, content: "")
        conversations[conversationIndex].messages.append(assistant)
        if isFirstUserMessage, conversations[conversationIndex].title == "Новый чат" {
            conversations[conversationIndex].title = makeTitle(from: text)
        }
        conversations[conversationIndex].updatedAt = Date()

        let runID = UUID()
        streamingConversationID = conversationID
        streamRunID = runID
        persist()

        let stream = streamFactory(provider, apiKey, modelID, history)

        streamTask = Task { [weak self] in
            var failure: Error?
            var cancelled = false
            do {
                for try await event in stream {
                    guard let self, self.streamRunID == runID else { return }
                    self.apply(event, in: conversationID, to: assistant.id)
                }
            } catch is CancellationError {
                cancelled = true
            } catch {
                if Task.isCancelled {
                    cancelled = true
                } else {
                    failure = error
                }
            }

            guard let self, self.streamRunID == runID else { return }
            self.finishStream(
                conversationID: conversationID,
                assistantID: assistant.id,
                runID: runID,
                failure: failure,
                cancelled: cancelled
            )
        }
    }

    func cancelStreaming() {
        guard let conversationID = streamingConversationID else { return }
        let projectRunID = activeProjectRunID
        let usage = streamUsage
        let accounting = streamAccountingContext
        streamTask?.cancel()
        streamTask = nil
        streamRunID = nil
        streamingConversationID = nil

        var partialResponse: String?
        if let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }),
           let last = conversations[conversationIndex].messages.last,
           last.role == .assistant,
           last.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           (last.reasoning ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           last.error == nil {
            conversations[conversationIndex].messages.removeLast()
        } else if let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }),
                  let last = conversations[conversationIndex].messages.last,
                  last.role == .assistant {
            partialResponse = last.content
        }
        finalizeProjectRun(
            runID: projectRunID,
            status: .cancelled,
            responseText: partialResponse,
            errorText: nil,
            usage: usage
        )
        recordTokenUsage(usage, context: accounting, runID: projectRunID)
        streamUsage = nil
        streamAccountingContext = nil
        persist()
    }

    /// Повторяет последний неудачный запрос, не создавая дубликат сообщения пользователя.
    func retryLastMessage(in conversationID: UUID) {
        guard streamingConversationID == nil,
              let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }),
              let lastMessage = conversations[conversationIndex].messages.last,
              lastMessage.role == .assistant,
              lastMessage.error != nil,
              let userIndex = conversations[conversationIndex].messages.lastIndex(where: {
                  $0.role == .user && !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }) else { return }

        let conversation = conversations[conversationIndex]
        guard let providerID = conversation.providerID,
              let modelID = conversation.modelID,
              let provider = provider(id: providerID),
              provider.models.contains(modelID) else {
            alertMessage = "Сначала выберите провайдера и модель в верхней части окна."
            return
        }

        let apiKey: String
        do {
            apiKey = try keychain.apiKey(for: providerID) ?? ""
        } catch {
            alertMessage = error.localizedDescription
            return
        }

        let text = conversation.messages[userIndex].content
        conversations[conversationIndex].messages.removeSubrange(userIndex...)
        startStream(
            in: conversationID,
            text: text,
            provider: provider,
            modelID: modelID,
            apiKey: apiKey
        )
    }

    private func apply(_ event: ChatStreamEvent, in conversationID: UUID, to messageID: UUID) {
        if case .usage(let usage) = event {
            streamUsage = usage
            return
        }
        guard let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }),
              let messageIndex = conversations[conversationIndex].messages.firstIndex(where: {
                  $0.id == messageID
              }) else { return }

        switch event {
        case .text(let chunk):
            conversations[conversationIndex].messages[messageIndex].content += chunk
        case .reasoning(let chunk):
            let existing = conversations[conversationIndex].messages[messageIndex].reasoning ?? ""
            conversations[conversationIndex].messages[messageIndex].reasoning = existing + chunk
        case .usage:
            break
        }
    }

    private func finishStream(
        conversationID: UUID,
        assistantID: UUID,
        runID: UUID,
        failure: Error?,
        cancelled: Bool
    ) {
        guard streamRunID == runID else { return }
        let projectRunID = activeProjectRunID
        let usage = streamUsage
        let accounting = streamAccountingContext
        streamTask = nil
        streamRunID = nil
        streamingConversationID = nil

        var runError: String?
        var finalResponse: String?
        if let conversationIndex = conversations.firstIndex(where: { $0.id == conversationID }),
           let messageIndex = conversations[conversationIndex].messages.firstIndex(where: {
               $0.id == assistantID
           }) {
            if cancelled {
                let message = conversations[conversationIndex].messages[messageIndex]
                if message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    (message.reasoning ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    conversations[conversationIndex].messages.remove(at: messageIndex)
                } else {
                    finalResponse = message.content
                }
            } else if let failure {
                let message = friendlyMessage(for: failure)
                conversations[conversationIndex].messages[messageIndex].error = message
                runError = message
                conversations[conversationIndex].updatedAt = Date()
            } else if conversations[conversationIndex].messages[messageIndex]
                .content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let message = "Модель не вернула финальный текст. Возможно, она вернула только рассуждения или вызов инструмента."
                conversations[conversationIndex].messages[messageIndex].error = message
                runError = message
                conversations[conversationIndex].updatedAt = Date()
            } else {
                finalResponse = conversations[conversationIndex].messages[messageIndex].content
                conversations[conversationIndex].updatedAt = Date()
            }
        } else if !cancelled {
            runError = failure.map(friendlyMessage) ?? "Чат был удалён до завершения ответа."
        }
        finalizeProjectRun(
            runID: projectRunID,
            status: cancelled ? .cancelled : (runError == nil ? .completed : .failed),
            responseText: finalResponse,
            errorText: runError,
            usage: usage
        )
        recordTokenUsage(usage, context: accounting, runID: projectRunID)
        streamUsage = nil
        streamAccountingContext = nil
        persist()
    }

    // MARK: - Контекст и журнал проектных запусков

    private func projectContext(for conversation: Conversation) -> ProjectContextPack? {
        guard let projectID = conversation.projectID,
              let project = project(id: projectID) else { return nil }
        let sectionID = conversation.taskID.flatMap { taskID in
            project.tasks.first(where: { $0.id == taskID })?.sectionID
        }
        return ProjectContextBuilder.build(project: project, targetSectionID: sectionID)
    }

    private func beginProjectRun(
        for conversation: Conversation,
        context: ProjectContextPack?,
        provider: ProviderConfig,
        modelID: String,
        prompt: String
    ) -> UUID? {
        guard let projectID = conversation.projectID,
              let projectIndex = projects.firstIndex(where: { $0.id == projectID }),
              let context else { return nil }

        let now = Date()
        let taskIndex = conversation.taskID.flatMap { taskID in
            projects[projectIndex].tasks.firstIndex(where: { $0.id == taskID })
        }
        var taskSnapshot: ProjectTask?
        if let taskIndex {
            taskSnapshot = projects[projectIndex].tasks[taskIndex]
            if projects[projectIndex].tasks[taskIndex].status != .inProgress {
                projects[projectIndex].tasks[taskIndex].status = .inProgress
                projects[projectIndex].tasks[taskIndex].updatedAt = now
            }
        }

        let run = ProjectRun(
            taskID: taskSnapshot?.id,
            taskCode: taskSnapshot?.code,
            taskTitle: taskSnapshot?.title,
            sectionID: taskSnapshot?.sectionID,
            conversationID: conversation.id,
            providerID: provider.id,
            providerName: provider.name,
            modelID: modelID,
            startedAt: now,
            status: .running,
            contextRoute: context.route,
            contextTokenEstimate: context.estimatedTokens,
            fullProjectTokenEstimate: context.fullProjectEstimatedTokens,
            promptPreview: compactPreview(prompt, limit: 220)
        )
        projects[projectIndex].runs.append(run)
        projects[projectIndex].updatedAt = now
        return run.id
    }

    private func finalizeProjectRun(
        runID: UUID?,
        status: ProjectRunStatus,
        responseText: String?,
        errorText: String?,
        usage: TokenUsage? = nil
    ) {
        activeProjectRunID = nil
        guard let runID,
              let projectIndex = projects.firstIndex(where: { $0.runs.contains(where: { $0.id == runID }) }),
              let runIndex = projects[projectIndex].runs.firstIndex(where: { $0.id == runID }) else {
            return
        }

        let now = Date()
        projects[projectIndex].runs[runIndex].status = status
        projects[projectIndex].runs[runIndex].finishedAt = now
        let response = (responseText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        projects[projectIndex].runs[runIndex].responsePreview =
            response.isEmpty ? nil : compactPreview(response, limit: 320)
        projects[projectIndex].runs[runIndex].errorMessage = errorText
        projects[projectIndex].runs[runIndex].usage = usage

        if let taskID = projects[projectIndex].runs[runIndex].taskID,
           let taskIndex = projects[projectIndex].tasks.firstIndex(where: { $0.id == taskID }),
           projects[projectIndex].tasks[taskIndex].status == .inProgress {
            let nextStatus: ProjectTaskStatus
            switch status {
            case .completed: nextStatus = .review
            case .failed: nextStatus = .blocked
            case .cancelled: nextStatus = .ready
            case .running: nextStatus = .inProgress
            }
            projects[projectIndex].tasks[taskIndex].status = nextStatus
            projects[projectIndex].tasks[taskIndex].updatedAt = now
        }
        projects[projectIndex].updatedAt = now
    }

    /// Сохраняет фактический usage в общий журнал по API/проектам и привязывает его к run.
    private func recordTokenUsage(
        _ usage: TokenUsage?,
        context: StreamAccountingContext?,
        runID: UUID?
    ) {
        guard let usage, let context else { return }
        usageRecords.append(
            TokenUsageRecord(
                providerID: context.providerID,
                providerName: context.providerName,
                modelID: context.modelID,
                projectID: context.projectID,
                projectName: context.projectName,
                taskID: context.taskID,
                conversationID: context.conversationID,
                runID: runID,
                usage: usage
            )
        )
    }

    // MARK: - Сервисные методы

    private func sanitizeLoadedState() {
        for index in conversations.indices {
            if let last = conversations[index].messages.last,
               last.role == .assistant,
               last.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               (last.reasoning ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               last.error == nil {
                conversations[index].messages.removeLast()
            }
        }
        normalizeSelections()
    }

    /// После перезапуска незавершённые запуски и задачи нельзя оставлять «висящими».
    private func sanitizeLoadedProjects() {
        let now = Date()
        for projectIndex in projects.indices {
            for taskIndex in projects[projectIndex].tasks.indices
            where projects[projectIndex].tasks[taskIndex].status == .inProgress {
                projects[projectIndex].tasks[taskIndex].status = .ready
                projects[projectIndex].tasks[taskIndex].updatedAt = now
            }
            for runIndex in projects[projectIndex].runs.indices
            where projects[projectIndex].runs[runIndex].status == .running {
                projects[projectIndex].runs[runIndex].status = .cancelled
                projects[projectIndex].runs[runIndex].finishedAt =
                    projects[projectIndex].runs[runIndex].finishedAt ?? now
                projects[projectIndex].runs[runIndex].errorMessage =
                    projects[projectIndex].runs[runIndex].errorMessage
                    ?? "Запуск прерван: приложение было закрыто."
            }
        }
    }

    private func normalizeSelections() {
        for index in conversations.indices {
            if let providerID = conversations[index].providerID {
                let provider = provider(id: providerID)
                let modelID = conversations[index].modelID
                if let provider, let modelID, provider.models.contains(modelID) {
                    continue
                }
                conversations[index].providerID = nil
                conversations[index].modelID = nil
            } else if conversations[index].modelID != nil {
                conversations[index].modelID = nil
            }

            if conversations[index].providerID == nil,
               conversations[index].messages.isEmpty,
               let preferred = preferredModel() {
                conversations[index].providerID = preferred.providerID
                conversations[index].modelID = preferred.modelID
            }
        }
    }

    private func preferredModel() -> (providerID: UUID, modelID: String)? {
        for provider in providers {
            if let model = provider.models.first {
                return (provider.id, model)
            }
        }
        return nil
    }

    private func uniqueProviderName(from rawName: String) -> String {
        let clean = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = clean.isEmpty ? "Мой API" : clean
        let existing = Set(providers.map { $0.name })
        if !existing.contains(base) { return base }

        var suffix = 2
        while existing.contains("\(base) \(suffix)") {
            suffix += 1
        }
        return "\(base) \(suffix)"
    }

    private func makeTitle(from text: String) -> String {
        let oneLine = text
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        if oneLine.isEmpty { return "Новый чат" }
        let limit = 48
        if oneLine.count <= limit { return oneLine }
        return String(oneLine.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }

    private func compactPreview(_ text: String, limit: Int) -> String {
        let oneLine = text
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        guard oneLine.count > limit else { return oneLine }
        return String(oneLine.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }

    private func friendlyMessage(for error: Error) -> String {
        let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "Не удалось получить ответ." : message
    }

    private func persist() {
        do {
            try storage.save(PersistedState(
                providers: providers,
                conversations: conversations,
                projects: projects,
                usageRecords: usageRecords
            ))
        } catch {
            alertMessage = "Не удалось сохранить данные: \(error.localizedDescription)"
        }
    }
}
