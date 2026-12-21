import Foundation

public struct ProjectExportResult: Sendable {
    public let directoryURL: URL
    public let files: [URL]
}

public enum ProjectExportError: LocalizedError, Sendable {
    case invalidFolderName

    public var errorDescription: String? {
        switch self {
        case .invalidFolderName:
            return "Недопустимое имя папки экспорта."
        }
    }
}

/// Экспортирует проект в переносимую Markdown-папку: паспорта, документы,
/// дорожную карту, карточки задач, журнал запусков и пилотный отчёт.
public enum ProjectExporter {
    private struct Manifest: Encodable {
        let formatVersion: Int
        let exportedAt: Date
        let project: AIProject
    }

    public static func export(
        _ project: AIProject,
        to parentDirectory: URL,
        folderName: String? = nil,
        date: Date = Date()
    ) throws -> ProjectExportResult {
        let fileManager = FileManager.default
        let requestedName: String
        if let folderName {
            let cleaned = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty, !cleaned.contains("/"), !cleaned.contains("..") else {
                throw ProjectExportError.invalidFolderName
            }
            requestedName = cleaned
        } else {
            requestedName = "\(slug(project.name, fallback: "project"))-\(fileTimestamp(date))"
        }

        let root = uniqueDirectory(in: parentDirectory, baseName: requestedName)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        var files: [URL] = []
        func write(_ relativePath: String, _ content: String) throws {
            let url = path(root: root, relative: relativePath)
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(content.utf8).write(to: url, options: .atomic)
            files.append(url)
        }

        let folders = sectionFolderMap(project)
        let taskFiles = taskFileNames(project)

        try write("README.md", readme(project: project, date: date))
        try write("project.passport.md", projectPassport(project, folders: folders))
        try write("roadmap.md", roadmap(project, taskFiles: taskFiles))
        try write("journal.md", journal(project))
        try write("pilot-report.md", pilotReport(for: project, generatedAt: date))

        for node in project.sectionOutline() {
            guard let folder = folders[node.section.id] else { continue }
            try write("\(folder)/passport.md", sectionPassport(node.section, project: project))
            for (index, document) in node.section.documents.enumerated() {
                let filename = String(format: "%02d", index + 1)
                    + "-" + slug(document.title, fallback: "document") + ".md"
                try write(
                    "\(folder)/documents/\(filename)",
                    "# \(document.title.isEmpty ? "Без названия" : document.title)\n\n"
                        + (document.body.isEmpty ? "_Документ пока пуст._" : document.body) + "\n"
                )
            }
        }

        for task in project.tasks {
            let filename = taskFiles[task.id] ?? "\(task.code).md"
            try write("tasks/\(filename)", taskMarkdown(task, project: project))
        }
        try write("tasks/README.md", taskIndex(project, taskFiles: taskFiles))

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let manifest = Manifest(formatVersion: 1, exportedAt: date, project: project)
        let manifestData = try encoder.encode(manifest)
        let manifestURL = path(root: root, relative: "manifest.json")
        try manifestData.write(to: manifestURL, options: .atomic)
        files.append(manifestURL)

        return ProjectExportResult(directoryURL: root, files: files)
    }

    // MARK: - Представление проекта

    private static func readme(project: AIProject, date: Date) -> String {
        """
        # \(project.name) — экспорт AI Hub

        Сформировано: \(isoDate(date))

        Это снимок проекта из AI Hub. Файлы можно читать, версионировать в Git и передавать команде.
        Обратная синхронизация из этих файлов в приложение пока не выполняется.

        ## Состав

        - `project.passport.md` — фундаментальные правила и карта проекта;
        - `roadmap.md` — задачи по статусам;
        - `tasks/` — карточки задач с целью и критериями приёмки;
        - `sections/` — иерархия разделов: `passport.md` и `documents/`;
        - `journal.md` — история запусков;
        - `pilot-report.md` — сводка по проекту: маршрут, оценка токенов, статусы задач;
        - `manifest.json` — структурированный снимок проекта для автоматизации.

        Оценка токенов приблизительная: она сравнивает объём собранного маршрута с полным текстом проекта.
        """
    }

    private static func projectPassport(_ project: AIProject, folders: [UUID: String]) -> String {
        var lines: [String] = []
        lines.append("# \(project.name.isEmpty ? "Без названия" : project.name) — паспорт проекта")
        lines.append("")
        lines.append("- ID проекта: `\(project.id.uuidString.lowercased())`")
        if !project.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("- Цель: \(project.goal.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        lines.append("")
        lines.append("## Паспорт проекта")
        lines.append("")
        lines.append(project.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "_Паспорт проекта пока не заполнен._"
                     : project.passport.trimmingCharacters(in: .whitespacesAndNewlines))
        lines.append("")
        lines.append("## Карта разделов")
        lines.append("")
        let outline = project.sectionOutline()
        if outline.isEmpty {
            lines.append("_Разделы пока не описаны._")
        } else {
            for node in outline {
                let title = node.section.title.isEmpty ? "Без названия" : node.section.title
                let indent = String(repeating: "  ", count: node.depth)
                let link = folders[node.section.id].map { "[\(title)](\($0)/passport.md)" } ?? title
                let summary = node.section.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                lines.append("\(indent)- \(link)\(summary.isEmpty ? "" : " — \(summary)")")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func sectionPassport(_ section: ProjectSection, project: AIProject) -> String {
        var lines: [String] = []
        lines.append("# \(section.title.isEmpty ? "Без названия" : section.title) — паспорт раздела")
        lines.append("")
        lines.append("- ID раздела: `\(section.id.uuidString.lowercased())`")
        let path = project.headingPath(for: section.id)
        if !path.isEmpty {
            lines.append("- Путь: \(path)")
        }
        if let parentID = section.parentID, let parent = project.section(id: parentID) {
            lines.append("- Родительский раздел: \(parent.title)")
        }
        lines.append("")
        if !section.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("## Краткое описание")
            lines.append("")
            lines.append(section.summary.trimmingCharacters(in: .whitespacesAndNewlines))
            lines.append("")
        }
        lines.append("## Паспорт раздела")
        lines.append("")
        lines.append(section.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "_Паспорт раздела пока не заполнен._"
                     : section.passport.trimmingCharacters(in: .whitespacesAndNewlines))
        lines.append("")
        lines.append("## Документы")
        lines.append("")
        if section.documents.isEmpty {
            lines.append("_Документов пока нет._")
        } else {
            for (index, document) in section.documents.enumerated() {
                let filename = String(format: "%02d", index + 1)
                    + "-" + slug(document.title, fallback: "document") + ".md"
                let title = document.title.isEmpty ? "Без названия" : document.title
                lines.append("- [\(title)](documents/\(filename))")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func roadmap(_ project: AIProject, taskFiles: [UUID: String]) -> String {
        var lines: [String] = ["# Дорожная карта — \(project.name)", ""]
        for status in ProjectTaskStatus.boardOrder {
            let tasks = project.tasks.filter { $0.status == status }
            lines.append("## \(status.title) (\(tasks.count))")
            lines.append("")
            if tasks.isEmpty {
                lines.append("_Нет задач._")
                lines.append("")
                continue
            }
            for task in tasks {
                let code = task.code.isEmpty ? "Без номера" : task.code
                let link = taskFiles[task.id].map { "[\(code)](tasks/\($0))" } ?? code
                let checkbox = status == .done ? "[x]" : "[ ]"
                let section = project.headingPath(for: task.sectionID)
                let suffix = section.isEmpty ? "" : " · \(section)"
                lines.append("- \(checkbox) \(link) — \(task.title)\(suffix)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private static func taskMarkdown(_ task: ProjectTask, project: AIProject) -> String {
        var lines: [String] = []
        lines.append("# \(task.code.isEmpty ? "Без номера" : task.code) — \(task.title.isEmpty ? "Без названия" : task.title)")
        lines.append("")
        lines.append("- Статус: \(task.status.title)")
        lines.append("- Приоритет: \(task.priority.title)")
        let path = project.headingPath(for: task.sectionID)
        lines.append("- Раздел: \(path.isEmpty ? "Без раздела" : path)")
        lines.append("- Создана: \(isoDate(task.createdAt))")
        lines.append("- Обновлена: \(isoDate(task.updatedAt))")
        lines.append("")
        lines.append("## Цель")
        lines.append("")
        lines.append(task.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "_Цель пока не заполнена._"
                     : task.goal.trimmingCharacters(in: .whitespacesAndNewlines))
        lines.append("")
        lines.append("## Критерии приёмки")
        lines.append("")
        lines.append(task.acceptanceCriteria.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "_Критерии пока не заполнены._"
                     : task.acceptanceCriteria.trimmingCharacters(in: .whitespacesAndNewlines))
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func taskIndex(_ project: AIProject, taskFiles: [UUID: String]) -> String {
        if project.tasks.isEmpty { return "# Задачи\n\n_Задач пока нет._\n" }
        var lines = ["# Задачи", ""]
        for task in project.tasks {
            let filename = taskFiles[task.id] ?? "\(task.code).md"
            lines.append("- [\(task.code.isEmpty ? "Без номера" : task.code) — \(task.title)](\(filename)) · \(task.status.title)")
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func journal(_ project: AIProject) -> String {
        var lines = ["# Журнал запусков — \(project.name)", ""]
        let runs = project.runs.sorted { $0.startedAt < $1.startedAt }
        if runs.isEmpty {
            lines.append("_Запусков пока не было._")
            lines.append("")
            return lines.joined(separator: "\n")
        }
        for run in runs {
            let title = run.taskTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("## \(run.taskCode ?? "—") — \(title?.isEmpty == false ? title! : "Запуск из чата")")
            lines.append("")
            lines.append("- Статус: \(run.status.title)")
            lines.append("- Начало: \(isoDate(run.startedAt))")
            if let finishedAt = run.finishedAt { lines.append("- Конец: \(isoDate(finishedAt))") }
            lines.append("- Модель: \(run.providerName) · \(run.modelID)")
            lines.append("- Оценка контекста: ≈ \(run.contextTokenEstimate) токенов")
            if let usage = run.usage {
                var usageLine = "- Фактический расход: \(usage.totalTokens) токенов (вход \(usage.inputTokens), выход \(usage.outputTokens))"
                if let cached = usage.cachedInputTokens, cached > 0 {
                    usageLine += ", кэш \(cached)"
                }
                if let reasoning = usage.reasoningTokens, reasoning > 0 {
                    usageLine += ", размышления \(reasoning)"
                }
                lines.append(usageLine)
            }
            if !run.contextRoute.isEmpty {
                lines.append("- Маршрут: \(run.contextRoute.joined(separator: " → "))")
            }
            if !run.promptPreview.isEmpty { lines.append("- Запрос: \(run.promptPreview)") }
            if let response = run.responsePreview, !response.isEmpty {
                lines.append("")
                lines.append("**Фрагмент ответа:** \(response)")
            }
            if let error = run.errorMessage, !error.isEmpty {
                lines.append("- Ошибка: \(error)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Пилотный отчёт

    /// Человекочитаемая сводка по проекту. Оценки токенов приблизительные.
    public static func pilotReport(for project: AIProject, generatedAt: Date = Date()) -> String {
        let runs = project.runs.sorted { $0.startedAt < $1.startedAt }
        let completed = runs.filter { $0.status == .completed }
        let failed = runs.filter { $0.status == .failed }
        let cancelled = runs.filter { $0.status == .cancelled }
        let shares = runs.compactMap { run -> Double? in
            guard run.fullProjectTokenEstimate > 0 else { return nil }
            return Double(run.contextTokenEstimate) / Double(run.fullProjectTokenEstimate) * 100
        }
        let averageShare = shares.isEmpty ? nil : shares.reduce(0, +) / Double(shares.count)
        let latest = runs.last

        var lines = ["# Пилотный отчёт AI Hub", "", "- Проект: \(project.name)", "- Сформирован: \(isoDate(generatedAt))", ""]
        lines.append("## Итоги")
        lines.append("")
        lines.append("- Запусков: \(runs.count)")
        lines.append("- Завершено: \(completed.count) · ошибок: \(failed.count) · остановлено: \(cancelled.count)")
        if let latest {
            lines.append("- Последняя модель: \(latest.providerName) · \(latest.modelID)")
            lines.append("- Оценка контекста последнего запуска: ≈ \(latest.contextTokenEstimate) токенов")
            lines.append("- Оценка полного текста проекта: ≈ \(latest.fullProjectTokenEstimate) токенов")
            if let share = latest.estimatedContextSharePercent {
                lines.append("- Доля контекста: \(share)% от полного проекта")
            }
        }
        if let averageShare {
            lines.append("- Средняя доля контекста по запускам: \(String(format: "%.1f", averageShare))%")
            lines.append("- Оценочное сокращение контекста: \(String(format: "%.1f", max(0, 100 - averageShare)))%")
        }
        let usageRuns = runs.filter { $0.usage != nil }
        if !usageRuns.isEmpty {
            let totals = TokenUsageTotals(usages: usageRuns.compactMap(\.usage))
            lines.append("")
            lines.append("## Фактический расход по запускам")
            lines.append("")
            lines.append("- Ответов с usage: \(usageRuns.count) из \(runs.count)")
            lines.append("- Всего токенов: \(totals.totalTokens) (вход \(totals.inputTokens), выход \(totals.outputTokens))")
            if totals.cachedInputTokens > 0 {
                lines.append("- Кэш во входе: \(totals.cachedInputTokens)")
            }
            if totals.reasoningTokens > 0 {
                lines.append("- Размышления в выходе: \(totals.reasoningTokens)")
            }
            var byModel: [String: TokenUsageTotals] = [:]
            for run in usageRuns {
                guard let usage = run.usage else { continue }
                let key = "\(run.providerName) · \(run.modelID)"
                var modelTotals = byModel[key] ?? TokenUsageTotals()
                modelTotals.add(usage)
                byModel[key] = modelTotals
            }
            for (model, modelTotals) in byModel.sorted(by: {
                $0.value.totalTokens > $1.value.totalTokens
            }) {
                lines.append("- \(model): \(modelTotals.totalTokens) токенов, запросов: \(modelTotals.requests)")
            }
        }
        lines.append("")
        lines.append("## Задачи")
        lines.append("")
        for status in ProjectTaskStatus.boardOrder {
            let count = project.tasks.filter { $0.status == status }.count
            lines.append("- \(status.title): \(count)")
        }
        lines.append("")
        lines.append("## Маршрут последнего запуска")
        lines.append("")
        if let route = latest?.contextRoute, !route.isEmpty {
            lines.append(route.joined(separator: " → "))
        } else {
            lines.append("_Маршрут пока не записан._")
        }
        lines.append("")
        lines.append("## Как читать отчёт")
        lines.append("")
        lines.append("Оценка токенов приблизительная: она сравнивает объем маршрута с полным текстом проекта и не заменяет фактический usage-учёт провайдера. Для сравнения до и после зафиксируйте исходные и итоговые показатели процесса, а также ручную оценку качества ответов.")
        lines.append("")
        return lines.joined(separator: "\n")
    }

    // MARK: - Вспомогательные функции

    public static func slug(_ raw: String, fallback: String = "item") -> String {
        let transliteration: [Character: String] = [
            "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "e",
            "ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
            "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
            "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch",
            "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya",
            "і": "i", "ї": "yi", "є": "ye", "ґ": "g"
        ]
        let lowered = raw.precomposedStringWithCanonicalMapping
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var result = ""
        var previousWasDash = false
        for character in lowered {
            let piece: String?
            if let transliterated = transliteration[character] {
                piece = transliterated
            } else if character.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) {
                piece = String(character)
            } else {
                piece = nil
            }

            if let piece, !piece.isEmpty {
                result += piece
                previousWasDash = false
            } else if !previousWasDash {
                result.append("-")
                previousWasDash = true
            }
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if result.count > 64 {
            result = String(result.prefix(64)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        }
        return result.isEmpty ? fallback : result
    }

    private static func sectionFolderMap(_ project: AIProject) -> [UUID: String] {
        var result: [UUID: String] = [:]
        func walk(parentID: UUID?, prefix: String) {
            for (index, section) in project.children(of: parentID).enumerated() {
                let folder = String(format: "%02d", index + 1) + "-" + slug(section.title, fallback: "section")
                let path = prefix.isEmpty ? folder : prefix + "/" + folder
                result[section.id] = path
                walk(parentID: section.id, prefix: path)
            }
        }
        walk(parentID: nil, prefix: "sections")
        return result
    }

    private static func taskFileNames(_ project: AIProject) -> [UUID: String] {
        var names: [UUID: String] = [:]
        for (index, task) in project.tasks.enumerated() {
            let prefix = String(format: "%02d", index + 1)
            let code = task.code.isEmpty ? "task" : task.code
            names[task.id] = prefix + "-" + slug(code + " " + task.title, fallback: "task") + ".md"
        }
        return names
    }

    private static func uniqueDirectory(in parent: URL, baseName: String) -> URL {
        let fileManager = FileManager.default
        var candidate = parent.appendingPathComponent(baseName, isDirectory: true)
        var suffix = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = parent.appendingPathComponent("\(baseName)-\(suffix)", isDirectory: true)
            suffix += 1
        }
        return candidate
    }

    private static func path(root: URL, relative: String) -> URL {
        relative.split(separator: "/").reduce(root) { partial, component in
            partial.appendingPathComponent(String(component))
        }
    }

    private static func fileTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }

    private static func isoDate(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
