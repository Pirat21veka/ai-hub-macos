import SwiftUI
import AIHubCore

private struct ProjectModelChoice: Hashable {
    let providerID: UUID
    let modelID: String
}

struct ProjectBoardView: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    let onEditTask: (ProjectTask, Bool) -> Void
    let onRunTask: (ProjectTask) -> Void

    private var project: AIProject? {
        model.project(id: projectID)
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            if let project, project.tasks.isEmpty {
                emptyState
            } else if let project {
                board(project)
            } else {
                Spacer()
            }
        }
    }

    private var toolbar: some View {
        let all = project?.tasks ?? []
        let queue = all.filter { $0.status == .ready }.count
        let inProgress = all.filter { $0.status == .inProgress }.count
        let review = all.filter { $0.status == .review }.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Доска задач")
                    .font(.headline)
                Text("Идея → очередь → работа → проверка. Запуск собирает контекст по паспортам.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            HStack(spacing: 6) {
                countChip("Очередь", queue, tint: ProjectTaskStatus.ready.tint)
                countChip("В работе", inProgress, tint: ProjectTaskStatus.inProgress.tint)
                countChip("Проверка", review, tint: ProjectTaskStatus.review.tint)
            }
            Button {
                addTask()
            } label: {
                Label("Задача", systemImage: "plus")
                    .font(.callout.weight(.medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func countChip(_ title: String, _ count: Int, tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text("\(title): \(count)")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.04), in: Capsule())
    }

    private var emptyState: some View {
        VStack(spacing: 13) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Brand.gradient.opacity(0.11))
                    .frame(width: 86, height: 86)
                Image(systemName: "checklist")
                    .font(.system(size: 31, weight: .medium))
                    .foregroundStyle(Brand.gradient)
            }
            Text("Задач пока нет")
                .font(.title3.weight(.semibold))
            Text("Опишите цель и критерии приёмки. Готовую задачу переведите в «Очередь» и запустите — AI получит только нужный маршрут по паспортам.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 480)
            Button {
                addTask()
            } label: {
                Label("Добавить задачу", systemImage: "plus")
                    .font(.callout.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .controlSize(.large)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func board(_ project: AIProject) -> some View {
        GeometryReader { geometry in
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(ProjectTaskStatus.boardOrder) { status in
                        taskColumn(status, project: project)
                            .frame(width: 236, height: max(190, geometry.size.height - 28))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
        }
    }

    private func taskColumn(_ status: ProjectTaskStatus, project: AIProject) -> some View {
        let tasks = project.tasks
            .filter { $0.status == status }
            .sorted { lhs, rhs in
                if lhs.priority.sortOrder != rhs.priority.sortOrder {
                    return lhs.priority.sortOrder < rhs.priority.sortOrder
                }
                return lhs.updatedAt > rhs.updatedAt
            }

        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle()
                    .fill(status.tint)
                    .frame(width: 7, height: 7)
                Text(status.title)
                    .font(.callout.weight(.semibold))
                Spacer()
                Text("\(tasks.count)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.primary.opacity(0.055), in: Capsule())
            }
            .padding(.horizontal, 11)
            .padding(.top, 10)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 8) {
                    if tasks.isEmpty {
                        Text("Нет задач")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 16)
                    }
                    ForEach(tasks) { task in
                        ProjectTaskCard(
                            projectID: projectID,
                            task: task,
                            onEdit: { onEditTask(task, false) },
                            onRun: { onRunTask(task) }
                        )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 9)
            }
        }
        .background(Color.primary.opacity(0.027), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private func addTask() {
        if let draft = model.newTaskDraft(projectID: projectID) {
            onEditTask(draft, true)
        }
    }
}

private struct ProjectTaskCard: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    let task: ProjectTask
    let onEdit: () -> Void
    let onRun: () -> Void

    private var sectionPath: String {
        model.project(id: projectID)?.headingPath(for: task.sectionID) ?? ""
    }

    private var linkedConversation: Conversation? {
        model.sortedConversations.first { $0.taskID == task.id }
    }

    private var needsEnrichment: Bool {
        task.status == .ready && (
            task.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || task.acceptanceCriteria.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(task.code.isEmpty ? "—" : task.code)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle()
                        .fill(task.priority.tint)
                        .frame(width: 6, height: 6)
                    Text(task.priority.title)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(task.priority == .normal ? Color.secondary : task.priority.tint)
                }
                Button {
                    onEdit()
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Редактировать задачу")
            }

            Text(task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                 ? "Без названия"
                 : task.title)
                .font(.callout.weight(.medium))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            Label(sectionPath.isEmpty ? "Без раздела" : sectionPath, systemImage: "folder")
                .font(.caption2)
                .foregroundStyle(sectionPath.isEmpty ? Color.orange : Color.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            if needsEnrichment {
                Label("Нужны цель и критерии приёмки", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                Spacer(minLength: 0)
                actionButton
            }
        }
        .padding(10)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.035), radius: 4, x: 0, y: 2)
        .contextMenu {
            ForEach(ProjectTaskStatus.boardOrder) { status in
                Button("Переместить: \(status.title)") {
                    model.setTaskStatus(projectID: projectID, taskID: task.id, status: status)
                }
            }
            Divider()
            Button("Редактировать") { onEdit() }
            if let linkedConversation {
                Button("Открыть чат") { model.selectConversation(linkedConversation.id) }
            }
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch task.status {
        case .idea:
            Button("В очередь") {
                model.setTaskStatus(projectID: projectID, taskID: task.id, status: .ready)
            }
            .font(.caption.weight(.medium))
            .buttonStyle(.plain)
            .foregroundStyle(Brand.accent)
            .contentShape(Rectangle())
        case .ready:
            Button {
                onRun()
            } label: {
                Label("Запустить", systemImage: "play.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .controlSize(.small)
        case .inProgress:
            if let linkedConversation {
                Button("Открыть чат") {
                    model.selectConversation(linkedConversation.id)
                }
                .font(.caption.weight(.medium))
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        case .review:
            HStack(spacing: 5) {
                if let linkedConversation {
                    Button("Чат") { model.selectConversation(linkedConversation.id) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .font(.caption)
                }
                Button("Принять") {
                    model.setTaskStatus(projectID: projectID, taskID: task.id, status: .done)
                }
                .buttonStyle(.borderedProminent)
                .tint(ProjectTaskStatus.done.tint)
                .controlSize(.small)
                .font(.caption.weight(.semibold))
            }
        case .done:
            Label("Готово", systemImage: "checkmark.circle.fill")
                .font(.caption2.weight(.medium))
                .foregroundStyle(ProjectTaskStatus.done.tint)
        case .blocked:
            Button("Повторить") { onRun() }
                .font(.caption.weight(.medium))
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
    }
}

struct TaskEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID
    let isNew: Bool

    @State private var draft: ProjectTask
    @State private var showDeleteAlert = false
    @FocusState private var titleFocused: Bool

    init(projectID: UUID, task: ProjectTask, isNew: Bool) {
        self.projectID = projectID
        self.isNew = isNew
        _draft = State(initialValue: task)
    }

    private var project: AIProject? {
        model.project(id: projectID)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isNew ? "Новая задача" : "Задача \(draft.code)")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Цель и критерии приёмки — то, что AI получит вместе с паспортами.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Закрыть") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .bottom, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Код")
                                .font(.callout.weight(.medium))
                            TextField("T-001", text: $draft.code)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                                .frame(width: 110)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Название")
                                .font(.callout.weight(.medium))
                            TextField("Например, Собрать структуру главной страницы", text: $draft.title)
                                .textFieldStyle(.roundedBorder)
                                .focused($titleFocused)
                        }
                    }

                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Статус")
                                .font(.callout.weight(.medium))
                            Picker("Статус", selection: $draft.status) {
                                ForEach(ProjectTaskStatus.allCases) { status in
                                    Text(status.title).tag(status)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Приоритет")
                                .font(.callout.weight(.medium))
                            Picker("Приоритет", selection: $draft.priority) {
                                ForEach(ProjectTaskPriority.allCases) { priority in
                                    Text(priority.title).tag(priority)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Раздел")
                                .font(.callout.weight(.medium))
                            Picker("Раздел", selection: $draft.sectionID) {
                                Text("Без раздела").tag(UUID?.none)
                                ForEach(project?.sectionOutline() ?? []) { node in
                                    Text(String(repeating: "   ", count: node.depth) + node.path.joined(separator: " / "))
                                        .tag(Optional(node.section.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Цель задачи")
                            .font(.callout.weight(.medium))
                        ProseTextEditor(
                            text: $draft.goal,
                            placeholder: "Что должно получиться? Какой результат считается правильным?",
                            height: 104
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Критерии приёмки")
                            .font(.callout.weight(.medium))
                        ProseTextEditor(
                            text: $draft.acceptanceCriteria,
                            placeholder: "Как проверить результат? Что обязательно должно быть сделано?",
                            height: 104
                        )
                    }
                }
                .padding(18)
            }

            Divider()

            HStack {
                if !isNew {
                    Button("Удалить задачу", role: .destructive) {
                        showDeleteAlert = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                }
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Сохранить") {
                    var task = draft
                    task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    task.code = task.code.trimmingCharacters(in: .whitespacesAndNewlines)
                    if task.code.isEmpty {
                        task.code = model.nextTaskCode(projectID: projectID)
                    }
                    model.upsertTask(task, projectID: projectID)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .keyboardShortcut(.defaultAction)
                .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 680, height: 610)
        .onAppear {
            if let sectionID = draft.sectionID, project?.section(id: sectionID) == nil {
                draft.sectionID = nil
            }
            titleFocused = true
        }
        .alert("Удалить задачу?", isPresented: $showDeleteAlert) {
            Button("Удалить", role: .destructive) {
                model.deleteTask(projectID: projectID, taskID: draft.id)
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Задача \(draft.code) будет удалена. Записи журнала запусков останутся как история.")
        }
    }
}

struct TaskRunSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID
    let taskID: UUID

    @State private var selectedProviderID: UUID?
    @State private var selectedModelID: String?
    @State private var extraInstruction = ""
    @State private var showPrompt = false

    private var project: AIProject? {
        model.project(id: projectID)
    }

    private var task: ProjectTask? {
        model.task(projectID: projectID, taskID: taskID)
    }

    private var selectedProvider: ProviderConfig? {
        guard let selectedProviderID else { return nil }
        return model.provider(id: selectedProviderID)
    }

    private var canStart: Bool {
        guard selectedModelID != nil,
              let provider = selectedProvider,
              let selectedModelID,
              provider.models.contains(selectedModelID) else { return false }
        return model.streamingConversationID == nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let project, let task {
                content(project: project, task: task)
            } else {
                missingContent
            }
        }
        .frame(width: 720, height: 660)
        .onAppear {
            initializeSelectionIfNeeded()
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Запуск задачи")
                    .font(.system(size: 18, weight: .semibold))
                Text("Проверьте маршрут контекста — AI получит только паспорта по пути и документы выбранного раздела.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Закрыть") { dismiss() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
        }
        .padding(18)
    }

    private var missingContent: some View {
        VStack(spacing: 10) {
            Spacer()
            Text("Задача не найдена")
                .font(.headline)
            Text("Возможно, её уже удалили.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func content(project: AIProject, task: ProjectTask) -> some View {
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: task.sectionID)
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    taskSummary(task, project: project)
                    modelSection

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Контекст, который получит AI")
                                .font(.callout.weight(.semibold))
                            Spacer()
                            if let savings = pack.estimatedSavingsPercent, savings > 0 {
                                Text("−\(savings)% к полному тексту проекта")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Brand.accent)
                            }
                        }

                        HStack(spacing: 8) {
                            contextMetric(value: "≈ \(pack.estimatedTokens)", label: "токенов контекста")
                            contextMetric(value: "≈ \(pack.fullProjectEstimatedTokens)", label: "весь проект")
                            contextMetric(value: "\(pack.documentTitles.count)", label: "документов")
                        }

                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.caption)
                                .foregroundStyle(Brand.accent)
                                .padding(.top, 1)
                            Text(pack.route.joined(separator: " → "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }

                        DisclosureGroup(isExpanded: $showPrompt) {
                            ScrollView {
                                Text(pack.prompt)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                            }
                            .frame(height: 185)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                            }
                            .padding(.top, 8)
                        } label: {
                            Text("Показать собранный контекст")
                                .font(.caption.weight(.medium))
                        }
                        .tint(Brand.accent)
                    }
                    .padding(13)
                    .background(Brand.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Brand.accent.opacity(0.11), lineWidth: 1)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Дополнительное указание (необязательно)")
                            .font(.callout.weight(.medium))
                        ProseTextEditor(
                            text: $extraInstruction,
                            placeholder: "Например: сначала предложи план, затем выполни…",
                            height: 68
                        )
                    }

                    if selectedModelID != nil, !isSelectionValid {
                        Label("Выбранная модель больше недоступна — выберите другую.", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    if model.streamingConversationID != nil {
                        Label("Сейчас выполняется другой ответ. Дождитесь его завершения или остановите его.", systemImage: "hourglass")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(18)
            }

            Divider()

            HStack(spacing: 10) {
                Text("После запуска задача станет «В работе», откроется чат с контекстом. После ответа она попадёт «На проверку».")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer()
                Button("Отмена") { dismiss() }
                Button {
                    guard let selectedProviderID, let selectedModelID else { return }
                    if model.runTask(
                        projectID: projectID,
                        taskID: taskID,
                        providerID: selectedProviderID,
                        modelID: selectedModelID,
                        extraInstruction: extraInstruction
                    ) != nil {
                        dismiss()
                    }
                } label: {
                    Label("Запустить задачу", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .disabled(!canStart)
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
    }

    private func taskSummary(_ task: ProjectTask, project: AIProject) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Text(task.code)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(task.priority.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(task.priority == .normal ? Color.secondary : task.priority.tint)
                Spacer()
                Text(task.status.title)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(task.status.tint.opacity(0.12), in: Capsule())
                    .foregroundStyle(task.status.tint)
            }
            Text(task.title.isEmpty ? "Без названия" : task.title)
                .font(.system(size: 17, weight: .semibold))
            let path = project.headingPath(for: task.sectionID)
            Label(path.isEmpty ? "Раздел не выбран — будет только паспорт проекта" : path,
                  systemImage: "folder")
                .font(.caption)
                .foregroundStyle(path.isEmpty ? Color.orange : Color.secondary)
                .lineLimit(2)
            if task.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label("Цель не заполнена — AI придётся догадываться о результате.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private var isSelectionValid: Bool {
        guard let selectedProvider, let selectedModelID else { return false }
        return selectedProvider.models.contains(selectedModelID)
    }

    private var selectedChoice: ProjectModelChoice? {
        guard let selectedProviderID, let selectedModelID else { return nil }
        return ProjectModelChoice(providerID: selectedProviderID, modelID: selectedModelID)
    }

    private var modelChoiceBinding: Binding<ProjectModelChoice?> {
        Binding(
            get: { selectedChoice },
            set: { choice in
                selectedProviderID = choice?.providerID
                selectedModelID = choice?.modelID
            }
        )
    }

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Модель")
                .font(.callout.weight(.medium))
            if model.providers.allSatisfy({ $0.models.isEmpty }) {
                Label("Сначала добавьте модели в разделе «API и модели».", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            } else {
                Picker("Модель", selection: modelChoiceBinding) {
                    Text("Выберите модель").tag(ProjectModelChoice?.none)
                    ForEach(model.providers.filter { !$0.models.isEmpty }) { provider in
                        Section(provider.name) {
                            ForEach(provider.models, id: \.self) { modelID in
                                Text("\(provider.name) — \(modelID)")
                                    .tag(Optional(ProjectModelChoice(
                                        providerID: provider.id,
                                        modelID: modelID
                                    )))
                            }
                        }
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 430, alignment: .leading)
            }
        }
    }

    private func contextMetric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 15, weight: .semibold))
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func initializeSelectionIfNeeded() {
        guard selectedProviderID == nil || !isSelectionValid else { return }
        if let provider = model.providers.first(where: { !$0.models.isEmpty }),
           let modelID = provider.models.first {
            selectedProviderID = provider.id
            selectedModelID = modelID
        }
    }
}
