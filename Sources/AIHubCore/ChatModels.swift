import Foundation

public enum ChatRole: String, Codable, Sendable {
    case user
    case assistant
    case system
}

public struct ChatMessage: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var role: ChatRole
    public var content: String
    public var reasoning: String?
    public var error: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        role: ChatRole,
        content: String,
        reasoning: String? = nil,
        error: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoning = reasoning
        self.error = error
        self.createdAt = createdAt
    }
}

public struct Conversation: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var providerID: UUID?
    public var modelID: String?
    /// Если чат запущен из проекта, здесь хранится его ID.
    public var projectID: UUID?
    /// Задача проекта, к которой относится этот чат (если есть).
    public var taskID: UUID?
    public var messages: [ChatMessage]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String = "Новый чат",
        providerID: UUID? = nil,
        modelID: String? = nil,
        projectID: UUID? = nil,
        taskID: UUID? = nil,
        messages: [ChatMessage] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.providerID = providerID
        self.modelID = modelID
        self.projectID = projectID
        self.taskID = taskID
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var preview: String {
        let latest = messages.last(where: { $0.role != .system })
        guard let latest else { return "Пока без сообщений" }
        let text = latest.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            if let error = latest.error, !error.isEmpty { return "Ошибка запроса" }
            return latest.role == .assistant ? "Печатает…" : "Пустое сообщение"
        }
        return Self.plainPreview(text).prefix(90).description
    }

    /// В боковой панели показываем читаемый текст без разметки Markdown и блоков кода.
    private static func plainPreview(_ source: String) -> String {
        var text = source
        text = text.replacingOccurrences(of: "```", with: " ")
        text = text.replacingOccurrences(of: "**", with: "")
        text = text.replacingOccurrences(of: "__", with: "")
        text = text.replacingOccurrences(of: "`", with: "")
        text = text.replacingOccurrences(
            of: #"!?\[([^\]]*)\]\([^)]*\)"#,
            with: "$1",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"(?m)^\s{0,3}#{1,6}\s+"#,
            with: "",
            options: .regularExpression
        )
        return text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}

public struct PersistedState: Codable, Equatable, Sendable {
    public var providers: [ProviderConfig]
    public var conversations: [Conversation]
    public var projects: [AIProject]
    public var usageRecords: [TokenUsageRecord]

    public init(
        providers: [ProviderConfig] = [],
        conversations: [Conversation] = [],
        projects: [AIProject] = [],
        usageRecords: [TokenUsageRecord] = []
    ) {
        self.providers = providers
        self.conversations = conversations
        self.projects = projects
        self.usageRecords = usageRecords
    }

    private enum CodingKeys: String, CodingKey {
        case providers
        case conversations
        case projects
        case usageRecords
    }

    /// Старые state.json без projects должны читаться без потери данных.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        providers = try container.decode([ProviderConfig].self, forKey: .providers)
        conversations = try container.decode([Conversation].self, forKey: .conversations)
        projects = try container.decodeIfPresent([AIProject].self, forKey: .projects) ?? []
        usageRecords = try container.decodeIfPresent([TokenUsageRecord].self, forKey: .usageRecords) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(providers, forKey: .providers)
        try container.encode(conversations, forKey: .conversations)
        try container.encode(projects, forKey: .projects)
        try container.encode(usageRecords, forKey: .usageRecords)
    }
}
