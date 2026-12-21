import Foundation

/// Нормализованный фактический расход одного ответа API.
///
/// `inputTokens` включает кэшированные входные токены, `outputTokens` —
/// весь сгенерированный вывод, включая reasoning. Это позволяет сравнивать
/// провайдеров без двойного учёта; детализация хранится отдельно.
public struct TokenUsage: Codable, Equatable, Sendable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var cachedInputTokens: Int?
    public var cacheCreationInputTokens: Int?
    public var reasoningTokens: Int?

    public init(
        inputTokens: Int,
        outputTokens: Int,
        cachedInputTokens: Int? = nil,
        cacheCreationInputTokens: Int? = nil,
        reasoningTokens: Int? = nil
    ) {
        self.inputTokens = max(0, inputTokens)
        self.outputTokens = max(0, outputTokens)
        self.cachedInputTokens = cachedInputTokens.map { max(0, $0) }
        self.cacheCreationInputTokens = cacheCreationInputTokens.map { max(0, $0) }
        self.reasoningTokens = reasoningTokens.map { max(0, $0) }
    }

    public var totalTokens: Int {
        inputTokens + outputTokens
    }
}

/// Одна фактически завершённая строка учёта. Создаётся только тогда,
/// когда провайдер вернул usage; оценки контекста сюда не попадают.
public struct TokenUsageRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var providerID: UUID
    public var providerName: String
    public var modelID: String
    public var projectID: UUID?
    public var projectName: String?
    public var taskID: UUID?
    public var conversationID: UUID?
    public var runID: UUID?
    public var usage: TokenUsage

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        providerID: UUID,
        providerName: String,
        modelID: String,
        projectID: UUID? = nil,
        projectName: String? = nil,
        taskID: UUID? = nil,
        conversationID: UUID? = nil,
        runID: UUID? = nil,
        usage: TokenUsage
    ) {
        self.id = id
        self.createdAt = createdAt
        self.providerID = providerID
        self.providerName = providerName
        self.modelID = modelID
        self.projectID = projectID
        self.projectName = projectName
        self.taskID = taskID
        self.conversationID = conversationID
        self.runID = runID
        self.usage = usage
    }
}

public struct TokenUsageTotals: Equatable, Sendable {
    public var requests: Int
    public var inputTokens: Int
    public var outputTokens: Int
    public var cachedInputTokens: Int
    public var cacheCreationInputTokens: Int
    public var reasoningTokens: Int

    public init(
        requests: Int = 0,
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        cachedInputTokens: Int = 0,
        cacheCreationInputTokens: Int = 0,
        reasoningTokens: Int = 0
    ) {
        self.requests = requests
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheCreationInputTokens = cacheCreationInputTokens
        self.reasoningTokens = reasoningTokens
    }

    public var totalTokens: Int {
        inputTokens + outputTokens
    }

    public var cachedInputSharePercent: Int? {
        guard inputTokens > 0, cachedInputTokens > 0 else { return nil }
        let share = Double(cachedInputTokens) / Double(inputTokens) * 100
        return max(0, min(100, Int(share.rounded())))
    }

    public init(usages: [TokenUsage]) {
        self.init()
        for usage in usages {
            add(usage)
        }
    }

    public mutating func add(_ usage: TokenUsage) {
        requests += 1
        inputTokens += usage.inputTokens
        outputTokens += usage.outputTokens
        cachedInputTokens += usage.cachedInputTokens ?? 0
        cacheCreationInputTokens += usage.cacheCreationInputTokens ?? 0
        reasoningTokens += usage.reasoningTokens ?? 0
    }
}

public struct TokenUsageBucket: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let totals: TokenUsageTotals
    public let lastUsedAt: Date?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        totals: TokenUsageTotals,
        lastUsedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.totals = totals
        self.lastUsedAt = lastUsedAt
    }
}

/// Агрегация фактического usage по API, проектам и моделям.
public enum TokenUsageAggregator {
    public static func totals(_ records: [TokenUsageRecord]) -> TokenUsageTotals {
        var totals = TokenUsageTotals()
        for record in records {
            totals.add(record.usage)
        }
        return totals
    }

    public static func byProvider(
        records: [TokenUsageRecord],
        providers: [ProviderConfig]
    ) -> [TokenUsageBucket] {
        struct Group {
            var name: String
            var totals = TokenUsageTotals()
            var lastUsedAt: Date?
        }
        var groups: [UUID: Group] = [:]
        for provider in providers {
            groups[provider.id] = Group(name: provider.name)
        }
        for record in records {
            var group = groups[record.providerID]
                ?? Group(name: record.providerName.isEmpty ? "Без названия" : record.providerName)
            group.totals.add(record.usage)
            group.lastUsedAt = max(group.lastUsedAt ?? .distantPast, record.createdAt)
            groups[record.providerID] = group
        }
        let currentNames = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, $0.name) })
        return groups.map { id, group in
            TokenUsageBucket(
                id: id.uuidString,
                title: currentNames[id] ?? group.name,
                subtitle: "API",
                totals: group.totals,
                lastUsedAt: group.lastUsedAt
            )
        }
        .sorted(by: sortBuckets)
    }

    public static func byProject(
        records: [TokenUsageRecord],
        projects: [AIProject]
    ) -> [TokenUsageBucket] {
        struct Group {
            var name: String
            var totals = TokenUsageTotals()
            var lastUsedAt: Date?
        }
        var groups: [UUID: Group] = [:]
        for project in projects {
            groups[project.id] = Group(name: project.name)
        }
        var unassigned = Group(name: "Вне проектов")
        for record in records {
            if let projectID = record.projectID {
                var group = groups[projectID]
                    ?? Group(name: record.projectName ?? "Удалённый проект")
                group.totals.add(record.usage)
                group.lastUsedAt = max(group.lastUsedAt ?? .distantPast, record.createdAt)
                groups[projectID] = group
            } else {
                unassigned.totals.add(record.usage)
                unassigned.lastUsedAt = max(unassigned.lastUsedAt ?? .distantPast, record.createdAt)
            }
        }

        let currentNames = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.name) })
        var buckets = groups.map { id, group in
            TokenUsageBucket(
                id: id.uuidString,
                title: currentNames[id] ?? group.name,
                subtitle: "Проект",
                totals: group.totals,
                lastUsedAt: group.lastUsedAt
            )
        }
        if unassigned.totals.requests > 0 {
            buckets.append(TokenUsageBucket(
                id: "unassigned",
                title: unassigned.name,
                subtitle: "Чаты без проекта",
                totals: unassigned.totals,
                lastUsedAt: unassigned.lastUsedAt
            ))
        }
        return buckets.sorted(by: sortBuckets)
    }

    public static func byModel(
        records: [TokenUsageRecord],
        providers: [ProviderConfig]
    ) -> [TokenUsageBucket] {
        struct Group {
            var name: String
            var totals = TokenUsageTotals()
            var lastUsedAt: Date?
        }
        var groups: [String: Group] = [:]
        for record in records {
            let key = "\(record.providerID.uuidString)|\(record.modelID)"
            let providerName = providers.first(where: { $0.id == record.providerID })?.name
                ?? record.providerName
            var group = groups[key]
                ?? Group(name: "\(providerName) · \(record.modelID)")
            group.totals.add(record.usage)
            group.lastUsedAt = max(group.lastUsedAt ?? .distantPast, record.createdAt)
            groups[key] = group
        }
        return groups.map { key, group in
            TokenUsageBucket(
                id: key,
                title: group.name,
                subtitle: "Модель",
                totals: group.totals,
                lastUsedAt: group.lastUsedAt
            )
        }
        .sorted(by: sortBuckets)
    }

    private static func sortBuckets(_ lhs: TokenUsageBucket, _ rhs: TokenUsageBucket) -> Bool {
        if lhs.totals.totalTokens != rhs.totals.totalTokens {
            return lhs.totals.totalTokens > rhs.totals.totalTokens
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }
}
