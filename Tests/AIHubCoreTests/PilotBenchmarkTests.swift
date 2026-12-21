import XCTest
@testable import AIHubCore

final class PilotBenchmarkTests: XCTestCase {
    /// Воспроизводимый синтетический пример: пять веток проекта,
    /// но задача в «Аналитика → Отчёты → Экспорт» читает только свою ветку.
    func testContextRouteReducesEstimatedContextOnMultiBranchProject() {
        func document(_ title: String, _ marker: String) -> ProjectDocument {
            let body = marker + "\n\n" + String(
                repeating: "Подробное описание процесса, правила расчёта, примеры и ограничения. ",
                count: 130
            )
            return ProjectDocument(title: title, body: body)
        }

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let analytics = ProjectSection(
            title: "Аналитика",
            summary: "Метрики, методики и исследования",
            passport: "Паспорт аналитики. " + String(repeating: "Правила работы с метриками. ", count: 14),
            documents: [document("Методика метрик", "ANALYTICS_DOC")],
            createdAt: now,
            updatedAt: now
        )
        let reports = ProjectSection(
            parentID: analytics.id,
            title: "Отчёты",
            summary: "Регулярные отчёты",
            passport: "Паспорт отчётов. " + String(repeating: "Требования к отчётам. ", count: 12),
            documents: [document("Схема отчёта", "REPORT_DOC")],
            createdAt: now,
            updatedAt: now
        )
        let export = ProjectSection(
            parentID: reports.id,
            title: "Экспорт",
            summary: "PDF и CSV",
            passport: "Паспорт экспорта. " + String(repeating: "Правила экспорта. ", count: 10),
            documents: [
                document("Правила экспорта PDF", "EXPORT_PDF_DOC"),
                document("Правила экспорта CSV", "EXPORT_CSV_DOC")
            ],
            createdAt: now,
            updatedAt: now
        )

        var sections = [analytics, reports, export]
        for (index, title) in ["Маркетинг", "Продажи", "Поддержка", "Юридические вопросы"].enumerated() {
            let section = ProjectSection(
                title: title,
                summary: "Соседняя ветка проекта",
                passport: String(repeating: "Паспорт соседнего раздела. ", count: 20),
                documents: [
                    document("Документ 1", "SIBLING_\(index)_DOC_1"),
                    document("Документ 2", "SIBLING_\(index)_DOC_2"),
                    document("Документ 3", "SIBLING_\(index)_DOC_3")
                ],
                createdAt: now,
                updatedAt: now
            )
            sections.append(section)
        }

        let project = AIProject(
            name: "Аналитическая платформа",
            goal: "Показывать метрики и готовить отчёты",
            passport: "Фундаментальные правила проекта. " + String(repeating: "Общий стандарт качества. ", count: 20),
            sections: sections,
            createdAt: now,
            updatedAt: now
        )
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: export.id)
        let full = pack.fullProjectEstimatedTokens
        let share = Double(pack.estimatedTokens) / Double(full) * 100
        let savings = 100 - share

        XCTAssertTrue(pack.prompt.contains("EXPORT_PDF_DOC"))
        XCTAssertFalse(pack.prompt.contains("SIBLING_0_DOC_1"))
        XCTAssertLessThan(pack.estimatedTokens, full / 2)
        XCTAssertGreaterThan(savings, 50)
        print("PILOT_BENCHMARK context_tokens=\(pack.estimatedTokens) full_tokens=\(full) share_percent=\(String(format: "%.1f", share)) savings_percent=\(String(format: "%.1f", savings)) documents_in_route=\(pack.documentTitles.count) total_sections=\(sections.count)")
    }
}
