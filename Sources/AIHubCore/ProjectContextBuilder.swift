import Foundation

public struct ProjectContextPack: Equatable, Sendable {
    public let prompt: String
    public let route: [String]
    public let sectionIDs: [UUID]
    public let documentTitles: [String]
    public let estimatedTokens: Int
    public let fullProjectEstimatedTokens: Int

    public init(
        prompt: String,
        route: [String],
        sectionIDs: [UUID],
        documentTitles: [String],
        estimatedTokens: Int,
        fullProjectEstimatedTokens: Int
    ) {
        self.prompt = prompt
        self.route = route
        self.sectionIDs = sectionIDs
        self.documentTitles = documentTitles
        self.estimatedTokens = estimatedTokens
        self.fullProjectEstimatedTokens = fullProjectEstimatedTokens
    }

    /// Доля полного контекста проекта, которую занял бы этот маршрут (оценка).
    public var estimatedContextSharePercent: Int? {
        guard fullProjectEstimatedTokens > 0 else { return nil }
        let share = Double(estimatedTokens) / Double(fullProjectEstimatedTokens) * 100
        return max(0, min(100, Int(share.rounded())))
    }

    public var estimatedSavingsPercent: Int? {
        guard let share = estimatedContextSharePercent else { return nil }
        return max(0, 100 - share)
    }
}

/// Собирает компактный контекст по иерархии паспортов:
/// корневой паспорт → паспорта разделов по пути → документы только этой ветки.
public enum ProjectContextBuilder {
    /// Грубая, но стабильная оценка для интерфейса. Точный токенизатор зависит от модели.
    public static func estimateTokens(_ text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        return max(1, Int((Double(trimmed.count) / 3.2).rounded(.up)))
    }

    public static func build(project: AIProject, targetSectionID: UUID?) -> ProjectContextPack {
        let path = project.sectionPath(to: targetSectionID)
        let documents = path.flatMap(\.documents)
        let fullEstimate = fullProjectEstimate(for: project)

        var lines: [String] = []
        lines.append("Ты работаешь внутри AI Hub в режиме проекта. Ниже — контекст, собранный по паспортам проекта.")
        lines.append("")
        lines.append("# Проект «\(clean(project.name, fallback: "Без названия"))»")
        if !project.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("Цель проекта: \(project.goal.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        lines.append("")
        lines.append("## Паспорт проекта")
        lines.append(bodyText(project.passport, fallback: "Паспорт проекта пока не заполнен."))
        lines.append("")
        lines.append("## Карта разделов проекта")
        appendOutlineMap(project.sectionOutline(), to: &lines)
        lines.append("")
        lines.append("## Маршрут выбранного раздела")

        if path.isEmpty {
            lines.append("Раздел не выбран. Работай только с паспортом проекта; если задача относится к разделу — уточни, к какому.")
        } else {
            for (index, section) in path.enumerated() {
                lines.append("### \(index == 0 ? "Раздел" : "Подраздел"): \(clean(section.title, fallback: "Без названия"))")
                if !section.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    lines.append("Назначение: \(section.summary.trimmingCharacters(in: .whitespacesAndNewlines))")
                }
                lines.append(bodyText(section.passport, fallback: "Паспорт раздела пока не заполнен."))
                let childSections = project.children(of: section.id)
                if !childSections.isEmpty {
                    lines.append("Дочерние разделы (не читать без необходимости):")
                    appendSectionMap(childSections, to: &lines, bullet: "  - ")
                }
                lines.append("")
            }
        }

        lines.append("## Документы выбранной ветки")
        if documents.isEmpty {
            lines.append("Канонические документы для этого раздела не заданы.")
        } else {
            for document in documents {
                lines.append("### Документ: \(clean(document.title, fallback: "Без названия"))")
                lines.append(bodyText(document.body, fallback: "Документ пока пуст."))
                lines.append("")
            }
        }

        lines.append("## Правила работы")
        lines.append("- Используй только этот контекст и сообщение пользователя. Не выдумывай отсутствующие факты.")
        lines.append("- Если данных не хватает, сначала перечисли, каких документов или разделов не хватает.")
        lines.append("- Не читай и не смешивай другие разделы проекта без отдельного указания.")
        lines.append("- В конце задачи кратко перечисли: результат, что изменено и какие документы или паспорта нужно обновить.")

        let prompt = lines.joined(separator: "\n")
        let route = ["Паспорт проекта"]
            + path.map { clean($0.title, fallback: "Без названия") }
            + documents.map { "Документ: \(clean($0.title, fallback: "Без названия"))" }

        return ProjectContextPack(
            prompt: prompt,
            route: route,
            sectionIDs: path.map(\.id),
            documentTitles: documents.map(\.title),
            estimatedTokens: estimateTokens(prompt),
            fullProjectEstimatedTokens: fullEstimate
        )
    }

    public static func fullProjectEstimate(for project: AIProject) -> Int {
        estimateTokens(fullProjectPrompt(for: project))
    }

    public static func taskPrompt(
        project: AIProject,
        task: ProjectTask,
        extraInstruction: String = ""
    ) -> String {
        var lines: [String] = []
        lines.append("Задача \(clean(task.code, fallback: "без номера")): \(clean(task.title, fallback: "Без названия"))")

        let goal = task.goal.trimmingCharacters(in: .whitespacesAndNewlines)
        if !goal.isEmpty {
            lines.append("")
            lines.append("Цель:")
            lines.append(goal)
        }

        let criteria = task.acceptanceCriteria.trimmingCharacters(in: .whitespacesAndNewlines)
        if !criteria.isEmpty {
            lines.append("")
            lines.append("Критерии приёмки:")
            lines.append(criteria)
        }

        let path = project.headingPath(for: task.sectionID)
        if !path.isEmpty {
            lines.append("")
            lines.append("Раздел проекта: \(path)")
        }

        let extra = extraInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty {
            lines.append("")
            lines.append("Дополнительные указания:")
            lines.append(extra)
        }

        lines.append("")
        lines.append("Выполни задачу, опираясь на паспорт проекта и контекст выбранного раздела. В конце дай краткий итог для журнала и список документов или паспортов, которые следует обновить.")
        return lines.joined(separator: "\n")
    }

    private static func appendSectionMap(
        _ sections: [ProjectSection],
        to lines: inout [String],
        bullet: String = "- "
    ) {
        guard !sections.isEmpty else {
            lines.append("Разделы пока не описаны.")
            return
        }
        for section in sections {
            let title = clean(section.title, fallback: "Без названия")
            let summary = section.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("\(bullet)\(title)\(summary.isEmpty ? "" : " — \(summary)")")
        }
    }

    private static func appendOutlineMap(
        _ outline: [ProjectSectionNode],
        to lines: inout [String]
    ) {
        guard !outline.isEmpty else {
            lines.append("Разделы пока не описаны.")
            return
        }
        for node in outline {
            let title = clean(node.section.title, fallback: "Без названия")
            let summary = node.section.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            let indent = String(repeating: "  ", count: node.depth)
            lines.append("\(indent)- \(title)\(summary.isEmpty ? "" : " — \(summary)")")
        }
    }

    /// Гипотетический контекст «прочитать весь проект» — база для оценки экономии.
    private static func fullProjectPrompt(for project: AIProject) -> String {
        var lines: [String] = []
        lines.append("Ты работаешь внутри AI Hub в режиме проекта.")
        lines.append("")
        lines.append("# Проект «\(clean(project.name, fallback: "Без названия"))»")
        if !project.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("Цель проекта: \(project.goal.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        lines.append("")
        lines.append("## Паспорт проекта")
        lines.append(bodyText(project.passport, fallback: "Паспорт проекта пока не заполнен."))
        lines.append("")
        lines.append("## Карта разделов проекта")
        appendOutlineMap(project.sectionOutline(), to: &lines)
        lines.append("")
        lines.append("## Все паспорта и документы проекта")

        for node in project.sectionOutline() {
            lines.append("### \(node.path.joined(separator: " → "))")
            if !node.section.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("Назначение: \(node.section.summary.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            lines.append(bodyText(node.section.passport, fallback: "Паспорт раздела пока не заполнен."))
            for document in node.section.documents {
                lines.append("#### Документ: \(clean(document.title, fallback: "Без названия"))")
                lines.append(bodyText(document.body, fallback: "Документ пока пуст."))
            }
            lines.append("")
        }

        lines.append("## Правила работы")
        lines.append("- Используй только этот контекст и сообщение пользователя. Не выдумывай отсутствующие факты.")
        lines.append("- Если данных не хватает, сначала перечисли, каких документов или разделов не хватает.")
        lines.append("- Не читай и не смешивай другие разделы проекта без отдельного указания.")
        lines.append("- В конце задачи кратко перечисли: результат, что изменено и какие документы или паспорта нужно обновить.")
        return lines.joined(separator: "\n")
    }

    private static func bodyText(_ text: String, fallback: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private static func clean(_ text: String, fallback: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}

public enum ProjectValidationSeverity: String, Sendable {
    case error
    case warning
}

public struct ProjectValidationIssue: Identifiable, Equatable, Sendable {
    public let id: String
    public let severity: ProjectValidationSeverity
    public let message: String
    public let sectionID: UUID?
    public let taskID: UUID?

    public init(
        id: String,
        severity: ProjectValidationSeverity,
        message: String,
        sectionID: UUID? = nil,
        taskID: UUID? = nil
    ) {
        self.id = id
        self.severity = severity
        self.message = message
        self.sectionID = sectionID
        self.taskID = taskID
    }
}

public enum ProjectValidator {
    /// Проверяет то, что чаще всего ломает иерархический контекст: ссылки, сирот и пустые задачи.
    public static func issues(for project: AIProject) -> [ProjectValidationIssue] {
        var issues: [ProjectValidationIssue] = []
        let sections = project.sections
        let sectionIDs = Set(sections.map(\.id))
        let outlineIDs = Set(project.sectionOutline().map(\.section.id))

        if project.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ProjectValidationIssue(
                id: "project-name",
                severity: .error,
                message: "У проекта не заполнено название."
            ))
        }
        if project.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ProjectValidationIssue(
                id: "project-passport",
                severity: .warning,
                message: "Паспорт проекта пуст — AI не получит фундаментальные правила и карту контекста."
            ))
        }

        if sections.isEmpty {
            issues.append(ProjectValidationIssue(
                id: "no-sections",
                severity: .warning,
                message: "В проекте нет разделов: задачи смогут опираться только на паспорт проекта."
            ))
        }

        for section in sections {
            let name = section.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Без названия"
                : section.title
            if section.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                issues.append(ProjectValidationIssue(
                    id: "section-\(section.id)-title",
                    severity: .warning,
                    message: "У одного из разделов не заполнено название.",
                    sectionID: section.id
                ))
            }
            if let parentID = section.parentID, !sectionIDs.contains(parentID) {
                issues.append(ProjectValidationIssue(
                    id: "section-\(section.id)-parent",
                    severity: .error,
                    message: "Раздел «\(name)» ссылается на несуществующий родительский раздел.",
                    sectionID: section.id
                ))
            }
            if !outlineIDs.contains(section.id) {
                issues.append(ProjectValidationIssue(
                    id: "section-\(section.id)-orphan",
                    severity: .error,
                    message: "Раздел «\(name)» не включён в дерево: проверьте родителя или цикл ссылок.",
                    sectionID: section.id
                ))
            }
            if section.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                issues.append(ProjectValidationIssue(
                    id: "section-\(section.id)-passport",
                    severity: .warning,
                    message: "Паспорт раздела «\(name)» пуст.",
                    sectionID: section.id
                ))
            }
            for document in section.documents {
                if document.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    issues.append(ProjectValidationIssue(
                        id: "document-\(document.id)-title",
                        severity: .warning,
                        message: "У документа в разделе «\(name)» не заполнен заголовок.",
                        sectionID: section.id
                    ))
                }
                if document.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    issues.append(ProjectValidationIssue(
                        id: "document-\(document.id)-body",
                        severity: .warning,
                        message: "Документ «\(document.title.isEmpty ? document.id.uuidString : document.title)» пуст.",
                        sectionID: section.id
                    ))
                }
            }
        }

        var codeCounts: [String: Int] = [:]
        for task in project.tasks {
            codeCounts[task.code, default: 0] += 1
        }

        for task in project.tasks {
            let label = task.code.isEmpty ? "Без номера" : task.code
            if task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                issues.append(ProjectValidationIssue(
                    id: "task-\(task.id)-title",
                    severity: .warning,
                    message: "У задачи \(label) не заполнено название.",
                    taskID: task.id
                ))
            }
            if let sectionID = task.sectionID, !sectionIDs.contains(sectionID) {
                issues.append(ProjectValidationIssue(
                    id: "task-\(task.id)-section",
                    severity: .warning,
                    message: "Задача \(label) ссылается на несуществующий раздел.",
                    taskID: task.id
                ))
            }
            if task.status == .ready || task.status == .inProgress {
                if task.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    issues.append(ProjectValidationIssue(
                        id: "task-\(task.id)-goal",
                        severity: .warning,
                        message: "У задачи \(label) нет цели — AI придётся догадываться о результате.",
                        taskID: task.id
                    ))
                }
                if task.acceptanceCriteria.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    issues.append(ProjectValidationIssue(
                        id: "task-\(task.id)-criteria",
                        severity: .warning,
                        message: "У задачи \(label) нет критериев приёмки.",
                        taskID: task.id
                    ))
                }
            }
            if let count = codeCounts[task.code], count > 1, !task.code.isEmpty {
                issues.append(ProjectValidationIssue(
                    id: "task-\(task.id)-duplicate-code",
                    severity: .warning,
                    message: "Код задачи \(task.code) используется несколько раз.",
                    taskID: task.id
                ))
            }
        }

        for run in project.runs where run.status == .running {
            issues.append(ProjectValidationIssue(
                id: "run-\(run.id)-stale",
                severity: .warning,
                message: "В журнале есть запуск в состоянии «выполняется». После перезапуска приложения он должен быть помечен как остановленный."
            ))
        }

        // Ошибки — первыми, чтобы их было видно сразу.
        return issues.sorted { lhs, rhs in
            if lhs.severity == rhs.severity {
                return lhs.id < rhs.id
            }
            return lhs.severity == .error
        }
    }
}
