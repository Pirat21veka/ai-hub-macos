import SwiftUI
import AIHubCore

struct NewProjectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var goal = ""
    @State private var passport = ProjectTemplates.rootPassport
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AppMark(size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Новый проект")
                        .font(.system(size: 19, weight: .semibold))
                    Text("Паспорт проекта и стартовый раздел «Главная» можно изменить позже.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Закрыть") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    field("Название") {
                        TextField("Например, Аналитический сайт", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .focused($nameFocused)
                    }

                    field("Цель проекта") {
                        TextField("Коротко: что должно получиться", text: $goal, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(1...3)
                    }

                    HStack {
                        Text("Паспорт проекта")
                            .font(.callout.weight(.medium))
                        Spacer()
                        Text("≈ \(ProjectContextBuilder.estimateTokens(passport)) токенов")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Фундаментальные правила и дизайн-стиль: они попадают в контекст каждой задачи. Подробности по разделам храните отдельно.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    TextEditor(text: $passport)
                        .font(.system(.callout, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 285)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                        }
                }
                .padding(20)
            }

            Divider()

            HStack {
                Text("Будет создан паспорт проекта и стартовый раздел «Главная».")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Создать проект") {
                    model.createProject(name: name, goal: goal, passport: passport)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 720, height: 650)
        .onAppear { nameFocused = true }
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

struct ProjectsEmptyView: View {
    @Environment(AppModel.self) private var model

    private let steps = [
        ("1", "Паспорт проекта", "Фундаментальные правила, стиль и карта разделов."),
        ("2", "Паспорта разделов", "Каждый раздел ссылается только на свои документы и дочерние разделы."),
        ("3", "Задача", "AI получает контекст по маршруту, а не весь проект целиком.")
    ]

    var body: some View {
        ZStack {
            Color(nsColor: .textBackgroundColor)
            VStack(spacing: 17) {
                ZStack {
                    Circle()
                        .fill(Brand.gradient.opacity(0.12))
                        .frame(width: 92, height: 92)
                    Image(systemName: "folder.fill")
                        .font(.system(size: 33, weight: .medium))
                        .foregroundStyle(Brand.gradient)
                }

                Text("Проекты и паспорта")
                    .font(.system(size: 24, weight: .semibold))
                Text("Храните не только чаты, но и структуру проекта. При запуске задачи AI получает только паспорт проекта, паспорта нужного раздела и его документы — без чтения всего проекта.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 540)

                HStack(alignment: .top, spacing: 10) {
                    ForEach(steps, id: \.0) { step in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(step.0)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Brand.accent)
                                .frame(width: 22, height: 22)
                                .background(Brand.accent.opacity(0.11), in: Circle())
                            Text(step.1)
                                .font(.callout.weight(.semibold))
                            Text(step.2)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                        }
                    }
                }
                .frame(maxWidth: 650)

                Button {
                    model.isNewProjectSheetPresented = true
                } label: {
                    Label("Создать первый проект", systemImage: "plus")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 17)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .controlSize(.large)
                .padding(.top, 2)
            }
            .padding(34)
        }
        .ignoresSafeArea()
    }
}

struct DocumentEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let projectID: UUID
    let sectionID: UUID
    let documentID: UUID?

    @State private var title = ""
    @State private var bodyText = ""
    @State private var showDeleteAlert = false
    @FocusState private var titleFocused: Bool

    private var existingDocument: ProjectDocument? {
        guard let documentID else { return nil }
        return model.section(projectID: projectID, sectionID: sectionID)?
            .documents.first { $0.id == documentID }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(documentID == nil ? "Новый документ" : "Документ")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Канонический документ раздела. Он попадёт в контекст задач этого раздела и его подразделов.")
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

            VStack(alignment: .leading, spacing: 12) {
                Text("Название")
                    .font(.callout.weight(.medium))
                TextField("Например, Структура данных отчётов", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .focused($titleFocused)

                HStack {
                    Text("Содержимое")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("≈ \(ProjectContextBuilder.estimateTokens(bodyText)) токенов")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                TextEditor(text: $bodyText)
                    .font(.system(.callout, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                    }
            }
            .padding(18)

            Divider()

            HStack {
                if documentID != nil {
                    Button("Удалить документ", role: .destructive) {
                        showDeleteAlert = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                }
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Сохранить") { save() }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 670, height: 580)
        .onAppear {
            if let existingDocument {
                title = existingDocument.title
                bodyText = existingDocument.body
            }
            titleFocused = true
        }
        .alert("Удалить документ?", isPresented: $showDeleteAlert) {
            Button("Удалить", role: .destructive) {
                if let documentID {
                    model.deleteDocument(
                        projectID: projectID,
                        sectionID: sectionID,
                        documentID: documentID
                    )
                }
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Документ будет исключён из контекста задач выбранного раздела.")
        }
    }

    private func save() {
        if let documentID {
            model.updateDocument(
                projectID: projectID,
                sectionID: sectionID,
                documentID: documentID,
                title: title,
                body: bodyText
            )
        } else {
            model.addDocument(
                projectID: projectID,
                sectionID: sectionID,
                title: title,
                body: bodyText
            )
        }
        dismiss()
    }
}

struct ProjectValidationSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID

    private var issues: [ProjectValidationIssue] {
        guard let project = model.project(id: projectID) else { return [] }
        return ProjectValidator.issues(for: project)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Проверка структуры")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Ссылки, пустые паспорта, задачи без критериев и другие узкие места.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Закрыть") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .padding(18)
            Divider()

            if issues.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(.green)
                    Text("Структура в порядке")
                        .font(.headline)
                    Text("Ссылки и паспорта заполнены, готовых задач без критериев нет.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(issues) { issue in
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: issue.severity == .error
                                      ? "xmark.octagon.fill"
                                      : "exclamationmark.triangle.fill")
                                    .foregroundStyle(issue.severity == .error ? .red : .orange)
                                    .font(.callout)
                                    .padding(.top, 1)
                                Text(issue.message)
                                    .font(.callout)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                                Spacer(minLength: 4)
                            }
                            .padding(10)
                            .background(
                                (issue.severity == .error ? Color.red : Color.orange).opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                        }
                    }
                    .padding(18)
                }
            }
        }
        .frame(width: 620, height: 520)
    }
}

struct ProseTextEditor: View {
    @Binding var text: String
    let placeholder: String
    var height: CGFloat = 100

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.body)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(4)
                .frame(height: height)
        }
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
        }
    }
}
