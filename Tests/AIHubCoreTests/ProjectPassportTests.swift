import XCTest
@testable import AIHubCore

final class ProjectPassportTests: XCTestCase {
    private func sampleProject() -> (AIProject, analytics: ProjectSection, reports: ProjectSection, export: ProjectSection, dashboards: ProjectSection) {
        let filler = String(repeating: "аналитические данные ", count: 45)
        let analytics = ProjectSection(
            title: "Аналитика",
            summary: "Метрики и исследования",
            passport: "SECTION_ANALYTICS_PASSPORT",
            documents: [ProjectDocument(title: "Методика", body: "ANALYTICS_DOC_BODY " + filler)]
        )
        let reports = ProjectSection(
            parentID: analytics.id,
            title: "Отчёты",
            summary: "Регулярные отчёты",
            passport: "SUBSECTION_REPORTS_PASSPORT",
            documents: [ProjectDocument(title: "Схема отчёта", body: "REPORT_DOC_BODY " + filler)]
        )
        let export = ProjectSection(
            parentID: reports.id,
            title: "Экспорт",
            summary: "Выгрузка в CSV и PDF",
            passport: "SUBSUBSECTION_EXPORT_PASSPORT",
            documents: [ProjectDocument(title: "Правила экспорта", body: "EXPORT_DOC_BODY " + filler)]
        )
        let dashboards = ProjectSection(
            parentID: analytics.id,
            title: "Дашборды",
            summary: "Визуализация",
            passport: "SIBLING_PASSPORT_SECRET",
            documents: [ProjectDocument(title: "Дашборд", body: "SIBLING_SECRET_BODY " + filler)]
        )
        let project = AIProject(
            name: "Аналитический сайт",
            goal: "Показывать живую аналитику",
            passport: "ROOT_RULE_XYZ",
            sections: [analytics, reports, export, dashboards]
        )
        return (project, analytics, reports, export, dashboards)
    }

    func testSectionPathAndOutline() throws {
        let (project, analytics, reports, export, dashboards) = sampleProject()

        XCTAssertEqual(
            project.sectionPath(to: export.id).map(\.title),
            ["Аналитика", "Отчёты", "Экспорт"]
        )
        XCTAssertEqual(
            project.headingPath(for: export.id),
            "Аналитика → Отчёты → Экспорт"
        )
        let outline = project.sectionOutline()
        XCTAssertEqual(outline.map(\.section.id), [analytics.id, reports.id, export.id, dashboards.id])
        XCTAssertEqual(outline.map(\.depth), [0, 1, 2, 1])
        XCTAssertEqual(outline.last?.path, ["Аналитика", "Дашборды"])
    }

    func testContextBuilderIncludesOnlyTheChosenBranch() {
        let (project, _, _, export, _) = sampleProject()
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: export.id)

        XCTAssertTrue(pack.prompt.contains("ROOT_RULE_XYZ"))
        XCTAssertTrue(pack.prompt.contains("SECTION_ANALYTICS_PASSPORT"))
        XCTAssertTrue(pack.prompt.contains("ANALYTICS_DOC_BODY"))
        XCTAssertTrue(pack.prompt.contains("SUBSECTION_REPORTS_PASSPORT"))
        XCTAssertTrue(pack.prompt.contains("REPORT_DOC_BODY"))
        XCTAssertTrue(pack.prompt.contains("SUBSUBSECTION_EXPORT_PASSPORT"))
        XCTAssertTrue(pack.prompt.contains("EXPORT_DOC_BODY"))

        XCTAssertFalse(pack.prompt.contains("SIBLING_PASSPORT_SECRET"))
        XCTAssertFalse(pack.prompt.contains("SIBLING_SECRET_BODY"))

        XCTAssertEqual(pack.route.first, "Паспорт проекта")
        XCTAssertTrue(pack.route.contains("Аналитика"))
        XCTAssertTrue(pack.route.contains("Отчёты"))
        XCTAssertTrue(pack.route.contains("Экспорт"))
        XCTAssertFalse(pack.route.contains("Дашборды"))
        XCTAssertEqual(pack.documentTitles, ["Методика", "Схема отчёта", "Правила экспорта"])
        XCTAssertEqual(pack.sectionIDs, project.sectionPath(to: export.id).map(\.id))
        XCTAssertGreaterThan(pack.estimatedTokens, 0)
        XCTAssertGreaterThan(pack.fullProjectEstimatedTokens, pack.estimatedTokens)
        XCTAssertGreaterThan(pack.estimatedSavingsPercent ?? 0, 0)
    }

    func testRootOnlyContextDoesNotLoadSectionDetails() {
        let (project, _, _, _, dashboards) = sampleProject()
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: nil)

        XCTAssertTrue(pack.prompt.contains("ROOT_RULE_XYZ"))
        XCTAssertTrue(pack.prompt.contains("Аналитика — Метрики и исследования"))
        XCTAssertTrue(pack.prompt.contains("Дашборды — Визуализация"))
        XCTAssertFalse(pack.prompt.contains("SECTION_ANALYTICS_PASSPORT"))
        XCTAssertFalse(pack.prompt.contains("SIBLING_SECRET_BODY"))
        XCTAssertEqual(pack.route, ["Паспорт проекта"])
        XCTAssertTrue(pack.documentTitles.isEmpty)
        XCTAssertTrue(pack.sectionIDs.isEmpty)
        // Карта содержит только краткие описания разделов, а не их паспорта.
        XCTAssertFalse(pack.prompt.contains(dashboards.passport))
    }

    func testTaskPromptContainsGoalCriteriaAndSectionPath() {
        let (project, _, reports, _, _) = sampleProject()
        let task = ProjectTask(
            code: "T-042",
            title: "Собрать недельный отчёт",
            goal: "Отчёт по ключевым метрикам",
            acceptanceCriteria: "PDF и CSV, проверенные цифры",
            sectionID: reports.id,
            status: .ready
        )
        let prompt = ProjectContextBuilder.taskPrompt(
            project: project,
            task: task,
            extraInstruction: "Сначала покажи план."
        )
        XCTAssertTrue(prompt.contains("T-042"))
        XCTAssertTrue(prompt.contains("Собрать недельный отчёт"))
        XCTAssertTrue(prompt.contains("Отчёт по ключевым метрикам"))
        XCTAssertTrue(prompt.contains("PDF и CSV, проверенные цифры"))
        XCTAssertTrue(prompt.contains("Аналитика → Отчёты"))
        XCTAssertTrue(prompt.contains("Сначала покажи план."))
        // Паспорт не дублируется в пользовательском сообщении — он идёт системным контекстом.
        XCTAssertFalse(prompt.contains("ROOT_RULE_XYZ"))
    }

    func testValidatorFindsBrokenHierarchyAndIncompleteReadyTasks() {
        let (baseProject, _, _, _, _) = sampleProject()
        let missingParent = UUID()
        let broken = ProjectSection(
            parentID: missingParent,
            title: "Оторванный раздел",
            passport: "ok"
        )
        let badSection = UUID()
        let firstTask = ProjectTask(
            code: "T-001",
            title: "Готовая задача без цели",
            sectionID: badSection,
            status: .ready
        )
        let duplicateTask = ProjectTask(
            code: "T-001",
            title: "Дубль",
            status: .idea
        )
        let run = ProjectRun(
            providerName: "Test",
            modelID: "test-model",
            status: .running
        )
        var project = baseProject
        project.passport = ""
        project.sections.append(broken)
        project.tasks = [firstTask, duplicateTask]
        project.runs = [run]

        let issues = ProjectValidator.issues(for: project)
        let ids = Set(issues.map(\.id))

        XCTAssertTrue(ids.contains("project-passport"))
        XCTAssertTrue(ids.contains("section-\(broken.id)-parent"))
        XCTAssertTrue(ids.contains("section-\(broken.id)-orphan"))
        XCTAssertTrue(ids.contains("task-\(firstTask.id)-section"))
        XCTAssertTrue(ids.contains("task-\(firstTask.id)-goal"))
        XCTAssertTrue(ids.contains("task-\(firstTask.id)-criteria"))
        XCTAssertTrue(ids.contains("task-\(firstTask.id)-duplicate-code"))
        XCTAssertTrue(ids.contains("run-\(run.id)-stale"))
        XCTAssertEqual(issues.first?.severity, .error)
    }

    func testValidatorAcceptsFilledMinimalProject() {
        let section = ProjectSection(
            title: "Аналитика",
            summary: "Метрики",
            passport: "Описание раздела",
            documents: [ProjectDocument(title: "Методика", body: "Текст методики")]
        )
        let project = AIProject(
            name: "Проект",
            goal: "Цель",
            passport: "Фундаментальные правила",
            sections: [section]
        )
        XCTAssertTrue(ProjectValidator.issues(for: project).isEmpty)
    }
}
