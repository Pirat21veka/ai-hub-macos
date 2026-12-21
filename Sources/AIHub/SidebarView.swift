import SwiftUI
import AIHubCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            brandHeader
            workspaceSwitcher

            switch model.workspaceMode {
            case .chats:
                chatsContent
            case .projects:
                projectsContent
            }

            Divider()
                .padding(.horizontal, 10)
            usageButton
            providerButton
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 10) {
            AppMark(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("AI Hub")
                    .font(.system(size: 15, weight: .semibold))
                Text("Один клиент — разные API")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var workspaceSwitcher: some View {
        HStack(spacing: 3) {
            workspaceTab(.chats, title: "Чаты", symbol: "bubble.left.and.bubble.right")
            workspaceTab(.projects, title: "Проекты", symbol: "folder.fill")
        }
        .padding(3)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }

    private func workspaceTab(_ mode: WorkspaceMode, title: String, symbol: String) -> some View {
        let isSelected = model.workspaceMode == mode
        return Button {
            model.selectWorkspace(mode)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(
                isSelected ? Color(nsColor: .controlBackgroundColor) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .shadow(color: isSelected ? .black.opacity(0.09) : .clear, radius: 2, x: 0, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Чаты

    private var chatsContent: some View {
        VStack(spacing: 0) {
            newChatButton
            Divider()
                .padding(.horizontal, 10)
                .padding(.bottom, 2)
            conversationList
        }
        .frame(maxHeight: .infinity)
    }

    private var newChatButton: some View {
        Button {
            model.newConversation()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                Text("Новый чат")
                Spacer()
                Text("⌘N")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.callout.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Brand.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .foregroundStyle(Brand.accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }

    private var conversationList: some View {
        List(
            selection: Binding<UUID?>(
                get: { model.selectedConversationID },
                set: { newValue in
                    if let newValue {
                        model.selectConversation(newValue)
                    }
                }
            )
        ) {
            ForEach(model.sortedConversations) { conversation in
                ConversationSidebarRow(
                    conversation: conversation,
                    isStreaming: model.streamingConversationID == conversation.id
                )
                .tag(conversation.id)
                .contextMenu {
                    Button(role: .destructive) {
                        model.deleteConversation(conversation.id)
                    } label: {
                        Label("Удалить чат", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    // MARK: - Проекты

    private var projectsContent: some View {
        VStack(spacing: 0) {
            newProjectButton
            Divider()
                .padding(.horizontal, 10)
                .padding(.bottom, 2)

            if model.projects.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text("Проектов пока нет")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("Создайте проект, опишите паспорт и разделы — AI будет получать только нужный контекст.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 205)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                projectList
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var newProjectButton: some View {
        Button {
            model.isNewProjectSheetPresented = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "folder.badge.plus")
                Text("Новый проект")
                Spacer()
                Text("⌘⇧N")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.callout.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Brand.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .foregroundStyle(Brand.accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }

    private var projectList: some View {
        List(
            selection: Binding<UUID?>(
                get: { model.selectedProjectID },
                set: { newValue in
                    if let newValue {
                        model.selectProject(newValue)
                    }
                }
            )
        ) {
            ForEach(model.sortedProjects) { project in
                ProjectSidebarRow(project: project)
                    .tag(project.id)
            }
        }
        .listStyle(.sidebar)
    }

    // MARK: - API

    private var usageButton: some View {
        Button {
            model.isUsageDashboardPresented = true
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 12, weight: .medium))
                }
                .frame(width: 29, height: 29)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Расход токенов")
                        .font(.callout.weight(.medium))
                    Text(usageSummary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(8)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .help("Фактический расход токенов по API и проектам")
    }

    private var usageSummary: String {
        let totals = TokenUsageAggregator.totals(model.usageRecords)
        if totals.requests == 0 {
            return "Пока нет фактических данных"
        }
        return "\(totals.requests) запр. · \(totals.totalTokens.formatted()) ток."
    }

    private var providerButton: some View {
        Button {
            model.isProviderManagerPresented = true
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                    Image(systemName: "key.horizontal")
                        .font(.system(size: 12, weight: .medium))
                }
                .frame(width: 29, height: 29)

                VStack(alignment: .leading, spacing: 1) {
                    Text("API и модели")
                        .font(.callout.weight(.medium))
                    Text(providerSummary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(8)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .help("Настроить провайдеров, API-ключи и модели")
    }

    private var providerSummary: String {
        if model.providers.isEmpty {
            return "Подключите первый API"
        }
        let totalModels = model.providers.reduce(0) { $0 + $1.models.count }
        return "Провайдеров: \(model.providers.count) · моделей: \(totalModels)"
    }
}

private struct ConversationSidebarRow: View {
    let conversation: Conversation
    let isStreaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(conversation.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isStreaming {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                }
            }
            Text(conversation.preview)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

private struct ProjectSidebarRow: View {
    let project: AIProject

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Brand.accent.opacity(0.12))
                Image(systemName: "folder.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Brand.accent)
            }
            .frame(width: 27, height: 27)

            VStack(alignment: .leading, spacing: 2) {
                Text(project.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text("Разделов: \(project.sections.count) · задач: \(project.tasks.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 2)
        }
        .padding(.vertical, 3)
    }
}
