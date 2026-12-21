import XCTest
@testable import AIHubCore

final class ProjectExporterTests: XCTestCase {
    private func makeProject() -> AIProject {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let analytics = ProjectSection(
            title: "Аналитика / Метрики",
            summary: "Метрики продукта",
            passport: "ANALYTICS_PASSPORT",
            documents: [
                ProjectDocument(title: "Методика расчёта", body: "DOC_ONE_BODY", updatedAt: timestamp)
            ],
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let reports = ProjectSection(
            parentID: analytics.id,
            title: "Отчёты 2026",
            summary: "Регулярные отчёты",
            passport: "REPORTS_PASSPORT",
            documents: [
                ProjectDocument(title: "Схема отчёта", body: "DOC_TWO_BODY", updatedAt: timestamp)
            ],
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let dashboards = ProjectSection(
            title: "Дашборды",
            summary: "Визуализация",
            passport: "DASHBOARDS_PASSPORT",
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let firstTask = ProjectTask(
            id: UUID(),
            code: "T-001",
            title: "Собрать недельный отчёт",
            goal: "Собрать и проверить отчёт",
            acceptanceCriteria: "PDF и CSV совпадают с источником",
            sectionID: reports.id,
            status: .ready,
            priority: .high,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let secondTask = ProjectTask(
            id: UUID(),
            code: "T-002",
            title: "Обновить дашборд",
            goal: "Добавить фильтр",
            acceptanceCriteria: "Фильтр работает",
            sectionID: dashboards.id,
            status: .done,
            priority: .normal,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let run = ProjectRun(
            id: UUID(),
            taskID: firstTask.id,
            taskCode: "T-001",
            taskTitle: "Собрать недельный отчёт",
            sectionID: reports.id,
            providerName: "OpenAI",
            modelID: "gpt-5",
            startedAt: timestamp,
            finishedAt: timestamp.addingTimeInterval(25),
            status: .completed,
            contextRoute: ["Паспорт проекта", "Аналитика / Метрики", "Отчёты 2026", "Документ: Схема отчёта"],
            contextTokenEstimate: 100,
            fullProjectTokenEstimate: 500,
            promptPreview: "Задача T-001",
            responsePreview: "Отчёт готов",
            usage: TokenUsage(
                inputTokens: 140,
                outputTokens: 35,
                cachedInputTokens: 20,
                reasoningTokens: 5
            )
        )
        return AIProject(
            id: UUID(),
            name: "Аналитический сайт",
            goal: "Показывать аналитику",
            passport: "PROJECT_PASSPORT_TEXT",
            sections: [analytics, reports, dashboards],
            tasks: [firstTask, secondTask],
            runs: [run],
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    func testExportCreatesPortableMarkdownTreeAndManifest() throws {
        let project = makeProject()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AIHubExportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let exportedAt = Date(timeIntervalSince1970: 1_700_001_000)
        let result = try ProjectExporter.export(
            project,
            to: directory,
            folderName: "pilot",
            date: exportedAt
        )
        let root = result.directoryURL
        XCTAssertEqual(root.lastPathComponent, "pilot")

        let fileManager = FileManager.default
        for relative in [
            "README.md", "project.passport.md", "roadmap.md", "journal.md",
            "pilot-report.md", "manifest.json", "tasks/README.md",
            "sections/01-analitika-metriki/passport.md",
            "sections/01-analitika-metriki/documents/01-metodika-rascheta.md",
            "sections/01-analitika-metriki/01-otchety-2026/passport.md",
            "sections/01-analitika-metriki/01-otchety-2026/documents/01-skhema-otcheta.md",
            "sections/02-dashbordy/passport.md"
        ] {
            XCTAssertTrue(
                fileManager.fileExists(atPath: root.appendingPathComponent(relative).path),
                "Ожидался экспортированный файл \(relative)"
            )
        }

        let projectPassport = try String(contentsOf: root.appendingPathComponent("project.passport.md"), encoding: .utf8)
        XCTAssertTrue(projectPassport.contains("PROJECT_PASSPORT_TEXT"))
        XCTAssertTrue(projectPassport.contains("sections/01-analitika-metriki/passport.md"))
        XCTAssertTrue(projectPassport.contains("sections/01-analitika-metriki/01-otchety-2026/passport.md"))
        XCTAssertTrue(projectPassport.contains("ANALYTICS_PASSPORT") == false, "Паспорт раздела не должен дублироваться в корневом файле")

        let sectionPassport = try String(
            contentsOf: root.appendingPathComponent("sections/01-analitika-metriki/01-otchety-2026/passport.md"),
            encoding: .utf8
        )
        XCTAssertTrue(sectionPassport.contains("REPORTS_PASSPORT"))
        XCTAssertTrue(sectionPassport.contains("documents/01-skhema-otcheta.md"))
        XCTAssertTrue(sectionPassport.contains("Родительский раздел: Аналитика / Метрики"))

        let document = try String(
            contentsOf: root.appendingPathComponent("sections/01-analitika-metriki/01-otchety-2026/documents/01-skhema-otcheta.md"),
            encoding: .utf8
        )
        XCTAssertTrue(document.contains("DOC_TWO_BODY"))

        let roadmap = try String(contentsOf: root.appendingPathComponent("roadmap.md"), encoding: .utf8)
        XCTAssertTrue(roadmap.contains("- [ ] [T-001](tasks/"))
        XCTAssertTrue(roadmap.contains("- [x] [T-002](tasks/"))
        XCTAssertTrue(roadmap.contains("Собрать недельный отчёт"))

        let report = try String(contentsOf: root.appendingPathComponent("pilot-report.md"), encoding: .utf8)
        XCTAssertTrue(report.contains("Запусков: 1"))
        XCTAssertTrue(report.contains("Завершено: 1"))
        XCTAssertTrue(report.contains("≈ 100 токенов"))
        XCTAssertTrue(report.contains("≈ 500 токенов"))
        XCTAssertTrue(report.contains("20%"))
        XCTAssertTrue(report.contains("80.0%"))
        XCTAssertTrue(report.contains("Паспорт проекта → Аналитика / Метрики"))
        XCTAssertTrue(report.contains("## Фактический расход по запускам"))
        XCTAssertTrue(report.contains("Всего токенов: 175"))
        XCTAssertTrue(report.contains("OpenAI · gpt-5: 175 токенов, запросов: 1"))

        let journal = try String(contentsOf: root.appendingPathComponent("journal.md"), encoding: .utf8)
        XCTAssertTrue(journal.contains("OpenAI · gpt-5"))
        XCTAssertTrue(journal.contains("Отчёт готов"))
        XCTAssertTrue(journal.contains("Фактический расход: 175 токенов"))

        struct ManifestShape: Decodable {
            let formatVersion: Int
            let exportedAt: Date
            let project: AIProject
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(
            ManifestShape.self,
            from: Data(contentsOf: root.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(manifest.formatVersion, 1)
        XCTAssertEqual(manifest.project, project)
        XCTAssertEqual(manifest.exportedAt, exportedAt)
        XCTAssertGreaterThan(result.files.count, 10)
    }

    func testExportUsesUniqueFolderWhenNameAlreadyExists() throws {
        let project = makeProject()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AIHubExportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = try ProjectExporter.export(project, to: directory, folderName: "pilot")
        let second = try ProjectExporter.export(project, to: directory, folderName: "pilot")
        XCTAssertEqual(first.directoryURL.lastPathComponent, "pilot")
        XCTAssertEqual(second.directoryURL.lastPathComponent, "pilot-2")
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.directoryURL.appendingPathComponent("pilot-report.md").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.directoryURL.appendingPathComponent("pilot-report.md").path))
    }

    func testSlugSanitizesPathLikeNames() {
        XCTAssertEqual(ProjectExporter.slug("Отчёты / 2026: тест!"), "otchety-2026-test")
        XCTAssertEqual(ProjectExporter.slug("   ...   ", fallback: "project"), "project")
        XCTAssertFalse(ProjectExporter.slug("../secret").contains(".."))
        XCTAssertFalse(ProjectExporter.slug("a/b\\c").contains("/"))
    }
}
