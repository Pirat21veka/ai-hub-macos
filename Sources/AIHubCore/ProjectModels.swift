import Foundation

public enum ProjectTaskStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case idea
    case ready
    case inProgress
    case review
    case done
    case blocked

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .idea: return "Идеи"
        case .ready: return "Очередь"
        case .inProgress: return "В работе"
        case .review: return "На проверке"
        case .done: return "Готово"
        case .blocked: return "Блок"
        }
    }

    public static let boardOrder: [ProjectTaskStatus] = [
        .idea, .ready, .inProgress, .review, .done, .blocked
    ]
}

public enum ProjectTaskPriority: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case normal
    case high
    case critical

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .low: return "Низкий"
        case .normal: return "Обычный"
        case .high: return "Высокий"
        case .critical: return "Критический"
        }
    }

    /// Для сортировки задач внутри колонки: важные выше.
    public var sortOrder: Int {
        switch self {
        case .critical: return 0
        case .high: return 1
        case .normal: return 2
        case .low: return 3
        }
    }
}

public struct ProjectDocument: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        body: String = "",
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.updatedAt = updatedAt
    }
}

public struct ProjectSection: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var parentID: UUID?
    public var title: String
    public var summary: String
    public var passport: String
    public var documents: [ProjectDocument]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        parentID: UUID? = nil,
        title: String,
        summary: String = "",
        passport: String = "",
        documents: [ProjectDocument] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.parentID = parentID
        self.title = title
        self.summary = summary
        self.passport = passport
        self.documents = documents
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct ProjectTask: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var code: String
    public var title: String
    public var goal: String
    public var acceptanceCriteria: String
    public var sectionID: UUID?
    public var status: ProjectTaskStatus
    public var priority: ProjectTaskPriority
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        code: String,
        title: String,
        goal: String = "",
        acceptanceCriteria: String = "",
        sectionID: UUID? = nil,
        status: ProjectTaskStatus = .idea,
        priority: ProjectTaskPriority = .normal,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.code = code
        self.title = title
        self.goal = goal
        self.acceptanceCriteria = acceptanceCriteria
        self.sectionID = sectionID
        self.status = status
        self.priority = priority
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum ProjectRunStatus: String, Codable, Sendable {
    case running
    case completed
    case failed
    case cancelled

    public var title: String {
        switch self {
        case .running: return "Выполняется"
        case .completed: return "Завершён"
        case .failed: return "Ошибка"
        case .cancelled: return "Остановлен"
        }
    }
}

/// Запись одного фактического запуска AI по задаче или в чате проекта.
public struct ProjectRun: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var taskID: UUID?
    public var taskCode: String?
    public var taskTitle: String?
    public var sectionID: UUID?
    public var conversationID: UUID?
    public var providerID: UUID?
    public var providerName: String
    public var modelID: String
    public var startedAt: Date
    public var finishedAt: Date?
    public var status: ProjectRunStatus
    public var contextRoute: [String]
    public var contextTokenEstimate: Int
    public var fullProjectTokenEstimate: Int
    public var promptPreview: String
    public var responsePreview: String?
    public var errorMessage: String?
    public var usage: TokenUsage?

    public init(
        id: UUID = UUID(),
        taskID: UUID? = nil,
        taskCode: String? = nil,
        taskTitle: String? = nil,
        sectionID: UUID? = nil,
        conversationID: UUID? = nil,
        providerID: UUID? = nil,
        providerName: String,
        modelID: String,
        startedAt: Date = Date(),
        finishedAt: Date? = nil,
        status: ProjectRunStatus = .running,
        contextRoute: [String] = [],
        contextTokenEstimate: Int = 0,
        fullProjectTokenEstimate: Int = 0,
        promptPreview: String = "",
        responsePreview: String? = nil,
        errorMessage: String? = nil,
        usage: TokenUsage? = nil
    ) {
        self.id = id
        self.taskID = taskID
        self.taskCode = taskCode
        self.taskTitle = taskTitle
        self.sectionID = sectionID
        self.conversationID = conversationID
        self.providerID = providerID
        self.providerName = providerName
        self.modelID = modelID
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.status = status
        self.contextRoute = contextRoute
        self.contextTokenEstimate = contextTokenEstimate
        self.fullProjectTokenEstimate = fullProjectTokenEstimate
        self.promptPreview = promptPreview
        self.responsePreview = responsePreview
        self.errorMessage = errorMessage
        self.usage = usage
    }

    public var estimatedContextSharePercent: Int? {
        guard fullProjectTokenEstimate > 0 else { return nil }
        let share = Double(contextTokenEstimate) / Double(fullProjectTokenEstimate) * 100
        return max(0, min(100, Int(share.rounded())))
    }
}

public struct AIProject: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var goal: String
    public var passport: String
    public var sections: [ProjectSection]
    public var tasks: [ProjectTask]
    public var runs: [ProjectRun]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        goal: String = "",
        passport: String = "",
        sections: [ProjectSection] = [],
        tasks: [ProjectTask] = [],
        runs: [ProjectRun] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.goal = goal
        self.passport = passport
        self.sections = sections
        self.tasks = tasks
        self.runs = runs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct ProjectSectionNode: Identifiable, Equatable, Sendable {
    public let section: ProjectSection
    public let depth: Int
    public let path: [String]

    public var id: UUID { section.id }

    public init(section: ProjectSection, depth: Int, path: [String]) {
        self.section = section
        self.depth = depth
        self.path = path
    }
}

public extension AIProject {
    func section(id: UUID?) -> ProjectSection? {
        guard let id else { return nil }
        return sections.first { $0.id == id }
    }

    func children(of parentID: UUID?) -> [ProjectSection] {
        sections.filter { $0.parentID == parentID }
    }

    /// Возвращает цепочку паспортов от корня до выбранного раздела включительно.
    func sectionPath(to id: UUID?) -> [ProjectSection] {
        guard let id else { return [] }
        var chain: [ProjectSection] = []
        var current = section(id: id)
        var visited = Set<UUID>()
        while let node = current, visited.insert(node.id).inserted {
            chain.append(node)
            current = node.parentID.flatMap { section(id: $0) }
        }
        return chain.reversed()
    }

    /// Плоское дерево для боковой навигации: раздел, глубина и путь заголовков.
    func sectionOutline() -> [ProjectSectionNode] {
        var result: [ProjectSectionNode] = []
        var visited = Set<UUID>()

        func walk(_ parentID: UUID?, depth: Int, path: [String]) {
            for node in children(of: parentID) {
                guard visited.insert(node.id).inserted else { continue }
                let title = node.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Без названия"
                    : node.title
                let nextPath = path + [title]
                result.append(ProjectSectionNode(section: node, depth: depth, path: nextPath))
                walk(node.id, depth: depth + 1, path: nextPath)
            }
        }

        walk(nil, depth: 0, path: [])
        return result
    }

    func headingPath(for id: UUID?) -> String {
        sectionPath(to: id)
            .map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " → ")
    }
}

public enum ProjectTemplates {
    public static let rootPassport = """
    ## Фундаментальные правила
    - Единый источник истины — паспорта и канонические документы этого проекта.
    - Не читай соседние разделы без необходимости и не выдумывай отсутствующие факты.

    ## Дизайн и стиль
    - Опишите здесь общие стили, цвета, типографику и компоненты для всех задач.

    ## Правила работы AI
    - Сначала определи нужный раздел по паспорту, затем читай только его паспорт и документы.
    - После задачи кратко зафиксируй результат, решения и то, какие документы или паспорта нужно обновить.
    """
}
