import SwiftUI
import AppKit
import AIHubCore

enum ProjectTab: String, CaseIterable, Identifiable {
    case passport
    case structure
    case tasks
    case journal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .passport: return "Паспорт"
        case .structure: return "Схема"
        case .tasks: return "Задачи"
        case .journal: return "Журнал"
        }
    }

    var symbolName: String {
        switch self {
        case .passport: return "book.closed"
        case .structure: return "point.topleft.down.to.point.bottomright.curvepath"
        case .tasks: return "rectangle.3.group"
        case .journal: return "list.bullet.rectangle"
        }
    }
}

struct TaskEditorRequest: Identifiable {
    let id = UUID()
    let task: ProjectTask
    let isNew: Bool
}

struct TaskRunRequest: Identifiable {
    let id = UUID()
    let taskID: UUID
}

struct DocumentEditorRequest: Identifiable {
    let id = UUID()
    let sectionID: UUID
    let documentID: UUID?
}

struct ProjectView: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID

    @State private var tab: ProjectTab = .passport
    @State private var selectedSectionID: UUID?
    @State private var taskEditor: TaskEditorRequest?
    @State private var taskRun: TaskRunRequest?
    @State private var documentEditor: DocumentEditorRequest?
    @State private var showValidation = false
    @State private var showExportResult = false
    @State private var exportMessage: String?
    @State private var exportedDirectory: URL?

    init(projectID: UUID, initialTab: ProjectTab = .passport, initialSelectedSectionID: UUID? = nil) {
        self.projectID = projectID
        _tab = State(initialValue: initialTab)
        _selectedSectionID = State(initialValue: initialSelectedSectionID)
    }

    private var project: AIProject? {
        model.project(id: projectID)
    }

    private var validationIssues: [ProjectValidationIssue] {
        guard let project else { return [] }
        return ProjectValidator.issues(for: project)
    }

    var body: some View {
        Group {
            if let project {
                projectContent(project)
            } else {
                ZStack {
                    Color(nsColor: .textBackgroundColor)
                    ProgressView()
                }
            }
        }
        .sheet(item: $taskEditor) { request in
            TaskEditorSheet(projectID: projectID, task: request.task, isNew: request.isNew)
                .environment(model)
        }
        .sheet(item: $taskRun) { request in
            TaskRunSheet(projectID: projectID, taskID: request.taskID)
                .environment(model)
        }
        .sheet(item: $documentEditor) { request in
            DocumentEditorSheet(
                projectID: projectID,
                sectionID: request.sectionID,
                documentID: request.documentID
            )
            .environment(model)
        }
        .sheet(isPresented: $showValidation) {
            ProjectValidationSheet(projectID: projectID)
                .environment(model)
        }
        .alert("Экспорт проекта", isPresented: $showExportResult) {
            if let exportedDirectory,
               FileManager.default.fileExists(atPath: exportedDirectory.path) {
                Button("Показать в Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([exportedDirectory])
                }
            }
            Button("Готово", role: .cancel) {}
        } message: {
            Text(exportMessage ?? "")
        }
        .onChange(of: project?.sections.map(\.id) ?? []) { _, ids in
            if let selectedSectionID, !ids.contains(selectedSectionID) {
                self.selectedSectionID = nil
            }
        }
    }

    private func projectContent(_ project: AIProject) -> some View {
        VStack(spacing: 0) {
            projectHeader(project)
            tabBar(project)
            Divider()

            Group {
                switch tab {
                case .passport:
                    ProjectPassportView(
                        projectID: projectID,
                        selectedSectionID: $selectedSectionID,
                        documentEditor: $documentEditor
                    )
                case .structure:
                    ProjectStructureView(
                        projectID: projectID,
                        selectedSectionID: $selectedSectionID,
                        onOpenPassport: { tab = .passport }
                    )
                case .tasks:
                    ProjectBoardView(
                        projectID: projectID,
                        onEditTask: { task, isNew in
                            taskEditor = TaskEditorRequest(task: task, isNew: isNew)
                        },
                        onRunTask: { task in
                            taskRun = TaskRunRequest(taskID: task.id)
                        }
                    )
                case .journal:
                    ProjectJournalView(projectID: projectID)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func projectHeader(_ project: AIProject) -> some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Brand.accent.opacity(0.12))
                Image(systemName: "folder.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Brand.accent)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(project.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "Без названия"
                     : project.name)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                Text(project.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "Паспорт проекта · разделов: \(project.sections.count) · задач: \(project.tasks.count)"
                     : project.goal.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            HStack(spacing: 5) {
                Image(systemName: "text.word.spacing")
                    .font(.caption)
                Text("весь контекст ≈ \(ProjectContextBuilder.fullProjectEstimate(for: project)) токенов")
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.045), in: Capsule())
            .help("Оценка полного текста проекта без задач. Контекст задачи обычно намного меньше.")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 11)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func tabBar(_ project: AIProject) -> some View {
        HStack(spacing: 4) {
            ForEach(ProjectTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.symbolName)
                            .font(.system(size: 11, weight: .medium))
                        Text(item.title)
                            .font(.callout.weight(.medium))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .foregroundStyle(tab == item ? Brand.accent : Color.secondary)
                    .background(
                        tab == item ? Brand.accent.opacity(0.11) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button {
                showValidation = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: validationIssues.isEmpty
                          ? "checkmark.circle.fill"
                          : "exclamationmark.triangle.fill")
                        .foregroundStyle(validationIssues.isEmpty ? Color.green : Color.orange)
                    Text(validationIssues.isEmpty
                         ? "Структура в порядке"
                         : "Проверка структуры · \(validationIssues.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Проверить ссылки, паспорта и готовность задач")

            Button {
                exportProject()
            } label: {
                Label("Экспорт", systemImage: "square.and.arrow.up")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Экспортировать паспорта, задачи, журнал и пилотный отчёт в Markdown-папку")
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func exportProject() {
        guard let project else { return }
        let panel = NSOpenPanel()
        panel.title = "Куда экспортировать проект"
        panel.message = "Выберите папку — внутри будет создана папка проекта с паспортами, задачами, журналом и пилотным отчётом."
        panel.prompt = "Экспортировать"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let chosenDirectory = panel.url else { return }
        do {
            let result = try ProjectExporter.export(project, to: chosenDirectory)
            exportedDirectory = result.directoryURL
            exportMessage = "Проект экспортирован:\n\(result.directoryURL.path)\n\nФайлов: \(result.files.count). Внутри — паспорта, документы, задачи, журнал и pilot-report.md."
        } catch {
            exportedDirectory = nil
            exportMessage = "Не удалось экспортировать проект: \(error.localizedDescription)"
        }
        showExportResult = true
    }
}
