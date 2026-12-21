import SwiftUI
import AIHubCore

struct ProjectPassportView: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    @Binding var selectedSectionID: UUID?
    @Binding var documentEditor: DocumentEditorRequest?

    private var project: AIProject? {
        model.project(id: projectID)
    }

    private var outline: [ProjectSectionNode] {
        project?.sectionOutline() ?? []
    }

    var body: some View {
        HSplitView {
            structureColumn
                .frame(minWidth: 238, idealWidth: 264, maxWidth: 310)
            inspector
                .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var structureColumn: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Структура")
                    .font(.headline)
                Spacer()
                Button {
                    if let id = model.addSection(projectID: projectID, parentID: nil) {
                        selectedSectionID = id
                    }
                } label: {
                    Label("Раздел", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Добавить раздел верхнего уровня")
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)

            Divider()
                .padding(.horizontal, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    rootRow
                    if !outline.isEmpty {
                        Divider()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 6)
                    }
                    ForEach(outline) { node in
                        sectionRow(node)
                    }
                    if outline.isEmpty {
                        Text("Разделов пока нет. Добавьте первый — он станет отдельной веткой контекста.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }

            Divider()

            VStack(alignment: .leading, spacing: 3) {
                Text("Маршрут контекста")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(routeSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var routeSummary: String {
        guard let project else { return "—" }
        guard let selectedSectionID,
              let section = project.section(id: selectedSectionID) else {
            return "Паспорт проекта"
        }
        let pathTitles = project.sectionPath(to: section.id).map { node in
            node.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Без названия"
                : node.title
        }
        return "Паспорт проекта → \(pathTitles.joined(separator: " → "))"
    }

    private var rootRow: some View {
        let selected = selectedSectionID == nil
        return Button {
            selectedSectionID = nil
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Brand.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Паспорт проекта")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text("Правила и карта контекста")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? Brand.accent.opacity(0.12) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sectionRow(_ node: ProjectSectionNode) -> some View {
        let selected = selectedSectionID == node.section.id
        let emptyPassport = node.section.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button {
            selectedSectionID = node.section.id
        } label: {
            HStack(spacing: 7) {
                Spacer()
                    .frame(width: CGFloat(node.depth) * 14)
                Image(systemName: node.section.documents.isEmpty ? "doc.text" : "doc.text.fill")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(emptyPassport ? Color.orange : Brand.accent)
                Text(node.section.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "Без названия"
                     : node.section.title)
                    .font(.callout)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if !node.section.documents.isEmpty {
                    Text("\(node.section.documents.count)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                        .help("Канонических документов: \(node.section.documents.count)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? Brand.accent.opacity(0.12) : Color.clear,
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var inspector: some View {
        if let project,
           let selectedSectionID,
           project.section(id: selectedSectionID) != nil {
            ProjectSectionInspector(
                projectID: projectID,
                sectionID: selectedSectionID,
                selectedSectionID: $selectedSectionID,
                documentEditor: $documentEditor
            )
            .id(selectedSectionID)
        } else {
            ProjectRootInspector(projectID: projectID)
        }
    }
}

private struct ProjectRootInspector: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    @State private var showDeleteAlert = false

    private var project: AIProject? {
        model.project(id: projectID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Паспорт проекта")
                        .font(.system(size: 19, weight: .semibold))
                    Text("Фундаментальные правила читаются при каждой задаче. Детали по разделам держите в паспортах разделов, а не здесь.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                field("Название проекта") {
                    TextField("Например, Аналитический сайт", text: nameBinding)
                        .textFieldStyle(.roundedBorder)
                }

                field("Цель проекта") {
                    TextField("Коротко: что должно получиться", text: goalBinding)
                        .textFieldStyle(.roundedBorder)
                }

                HStack {
                    Text("Фундаментальные правила и стиль")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("≈ \(ProjectContextBuilder.estimateTokens(project?.passport ?? "")) токенов")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                PassportTextEditor(
                    text: passportBinding,
                    placeholder: "Опишите правила, дизайн-стиль и принципы работы AI…",
                    height: 330
                )
                Text("Этот текст получает каждая задача. Если правило относится только к одному разделу — перенесите его туда.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let project {
                    contextSummary(project)
                }

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Удалить проект")
                            .font(.callout.weight(.medium))
                        Text("Паспорта, задачи и журнал запусков будут удалены. Связанные чаты останутся в разделе «Чаты», но потеряют привязку к проекту.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Удалить", role: .destructive) {
                        showDeleteAlert = true
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            }
            .padding(24)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .alert("Удалить проект?", isPresented: $showDeleteAlert) {
            Button("Удалить", role: .destructive) {
                model.deleteProject(projectID)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Паспорта, задачи и журнал запусков будут удалены. Связанные чаты останутся, но потеряют привязку к проекту.")
        }
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { project?.name ?? "" },
            set: { value in model.mutateProject(projectID) { $0.name = value } }
        )
    }

    private var goalBinding: Binding<String> {
        Binding(
            get: { project?.goal ?? "" },
            set: { value in model.mutateProject(projectID) { $0.goal = value } }
        )
    }

    private var passportBinding: Binding<String> {
        Binding(
            get: { project?.passport ?? "" },
            set: { value in model.mutateProject(projectID) { $0.passport = value } }
        )
    }

    private func contextSummary(_ project: AIProject) -> some View {
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: nil)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Базовый контекст без выбранного раздела")
                    .font(.caption.weight(.medium))
                Text("≈ \(pack.estimatedTokens) токенов. Полный текст проекта — ≈ \(pack.fullProjectEstimatedTokens).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let savings = pack.estimatedSavingsPercent, savings > 0 {
                Text("−\(savings)%")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Brand.accent)
                    .help("Оценка экономии относительно полного текста проекта")
            }
        }
        .padding(12)
        .background(Brand.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Brand.accent.opacity(0.11), lineWidth: 1)
        }
    }

    @ViewBuilder
    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.callout.weight(.medium))
            content()
        }
    }
}

private struct ProjectSectionInspector: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    let sectionID: UUID
    @Binding var selectedSectionID: UUID?
    @Binding var documentEditor: DocumentEditorRequest?
    @State private var showDeleteAlert = false

    private var project: AIProject? {
        model.project(id: projectID)
    }

    private var section: ProjectSection? {
        model.section(projectID: projectID, sectionID: sectionID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Паспорт раздела")
                            .font(.system(size: 19, weight: .semibold))
                        Text(project?.headingPath(for: sectionID) ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button {
                        if let id = model.addSection(projectID: projectID, parentID: sectionID) {
                            selectedSectionID = id
                        }
                    } label: {
                        Label("Подраздел", systemImage: "plus")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Добавить дочерний раздел")
                }

                field("Название раздела") {
                    TextField("Например, Аналитика", text: titleBinding)
                        .textFieldStyle(.roundedBorder)
                }

                field("Краткое описание для карты") {
                    TextField("Что входит в этот раздел — одной строкой", text: summaryBinding)
                        .textFieldStyle(.roundedBorder)
                }
                Text("Эта строка попадает в карту родителя и помогает понять, к какому разделу относится задача.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Text("Паспорт раздела")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("≈ \(ProjectContextBuilder.estimateTokens(section?.passport ?? "")) токенов")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                PassportTextEditor(
                    text: passportBinding,
                    placeholder: "Назначение, границы, локальные правила и ссылки на документы…",
                    height: 225
                )

                documentsSection

                if let project {
                    contextSummary(project)
                }

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Удалить раздел")
                            .font(.callout.weight(.medium))
                        Text("Подразделы тоже удалятся. Задачи останутся, но потеряют привязку к разделу.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Удалить", role: .destructive) {
                        showDeleteAlert = true
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            }
            .padding(24)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .alert("Удалить раздел?", isPresented: $showDeleteAlert) {
            Button("Удалить", role: .destructive) {
                model.deleteSection(projectID: projectID, sectionID: sectionID)
                selectedSectionID = nil
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Дочерние разделы и их документы будут удалены. Задачи сохранятся без привязки к разделу.")
        }
    }

    private var documentsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Документы раздела")
                    .font(.callout.weight(.medium))
                Spacer()
                Button {
                    documentEditor = DocumentEditorRequest(sectionID: sectionID, documentID: nil)
                } label: {
                    Label("Документ", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if let section, section.documents.isEmpty {
                Text("Документов пока нет. Добавьте сюда подробные материалы, которые AI должен читать для задач этого раздела.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.primary.opacity(0.11), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
            } else if let section {
                VStack(spacing: 0) {
                    ForEach(section.documents) { document in
                        Button {
                            documentEditor = DocumentEditorRequest(sectionID: sectionID, documentID: document.id)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.richtext")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(document.title)
                                    .font(.callout)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text("≈ \(ProjectContextBuilder.estimateTokens(document.body)) ток.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Image(systemName: "pencil")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if document.id != section.documents.last?.id {
                            Divider().opacity(0.45).padding(.leading, 32)
                        }
                    }
                }
                .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.09), lineWidth: 1)
                }
            }
        }
    }

    @ViewBuilder
    private func contextSummary(_ project: AIProject) -> some View {
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: sectionID)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Контекст задачи в этом разделе")
                        .font(.caption.weight(.medium))
                    Text("≈ \(pack.estimatedTokens) токенов · документов: \(pack.documentTitles.count) · всего по проекту: ≈ \(pack.fullProjectEstimatedTokens)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let savings = pack.estimatedSavingsPercent, savings > 0 {
                    Text("−\(savings)%")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Brand.accent)
                }
            }
            Text(pack.route.joined(separator: " → "))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Brand.accent.opacity(0.11), lineWidth: 1)
        }
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { section?.title ?? "" },
            set: { value in model.mutateSection(projectID: projectID, sectionID: sectionID) { $0.title = value } }
        )
    }

    private var summaryBinding: Binding<String> {
        Binding(
            get: { section?.summary ?? "" },
            set: { value in model.mutateSection(projectID: projectID, sectionID: sectionID) { $0.summary = value } }
        )
    }

    private var passportBinding: Binding<String> {
        Binding(
            get: { section?.passport ?? "" },
            set: { value in model.mutateSection(projectID: projectID, sectionID: sectionID) { $0.passport = value } }
        )
    }

    @ViewBuilder
    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.callout.weight(.medium))
            content()
        }
    }
}

struct PassportTextEditor: View {
    @Binding var text: String
    let placeholder: String
    var height: CGFloat = 240

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $text)
                .font(.system(.callout, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(7)
                .frame(height: height)
        }
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
        }
    }
}
