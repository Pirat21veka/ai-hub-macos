import SwiftUI
import AIHubCore

struct ChatView: View {
    @Environment(AppModel.self) private var model
    let conversationID: UUID

    @State private var draft = ""
    @State private var showModelPicker = false

    private var conversation: Conversation? {
        model.conversation(id: conversationID)
    }

    private var selectedProvider: ProviderConfig? {
        guard let providerID = conversation?.providerID else { return nil }
        return model.provider(id: providerID)
    }

    private var selectedModelID: String? {
        conversation?.modelID
    }

    private var linkedProject: AIProject? {
        guard let projectID = conversation?.projectID else { return nil }
        return model.project(id: projectID)
    }

    private var linkedTask: ProjectTask? {
        guard let taskID = conversation?.taskID, let linkedProject else { return nil }
        return linkedProject.tasks.first { $0.id == taskID }
    }

    private var hasValidSelection: Bool {
        guard let providerID = conversation?.providerID,
              let modelID = conversation?.modelID,
              let provider = model.provider(id: providerID) else { return false }
        return provider.models.contains(modelID)
    }

    private var isStreamingHere: Bool {
        model.streamingConversationID == conversationID
    }

    private var isBusyElsewhere: Bool {
        model.streamingConversationID != nil && !isStreamingHere
    }

    private var canSubmit: Bool {
        hasValidSelection
            && model.streamingConversationID == nil
            && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var placeholder: String {
        if model.providers.isEmpty {
            return "Сначала подключите API…"
        }
        if !hasValidSelection {
            return "Выберите модель вверху…"
        }
        if isBusyElsewhere {
            return "Идёт ответ в другом чате…"
        }
        if isStreamingHere {
            return "Можно подготовить следующий вопрос…"
        }
        return "Напишите сообщение…"
    }

    private var scrollSignature: String {
        let messages = conversation?.messages ?? []
        let last = messages.last
        return [
            conversationID.uuidString,
            String(messages.count),
            String(last?.content.count ?? 0),
            String(last?.reasoning?.count ?? 0),
            last?.error ?? ""
        ].joined(separator: "|")
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            messageList
            Divider()
                .opacity(0.6)
            ComposerView(
                text: $draft,
                canSubmit: canSubmit,
                isStreaming: isStreamingHere,
                isBusyElsewhere: isBusyElsewhere,
                placeholder: placeholder,
                onSend: sendDraft,
                onStop: { model.cancelStreaming() }
            )
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(conversation?.title ?? "Чат")
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    if let linkedProject {
                        HStack(spacing: 4) {
                            Image(systemName: "folder")
                                .font(.system(size: 9, weight: .semibold))
                            Text(linkedTask.map { "\($0.code) · \(linkedProject.name)" } ?? linkedProject.name)
                                .lineLimit(1)
                        }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                        .help("Чат связан с проектом. Контекст собирается по паспортам при каждом запросе.")
                    }
                }
                Text(headerSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            modelSelectorButton
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 11)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerSubtitle: String {
        if let selectedProvider, let selectedModelID, hasValidSelection {
            return "\(selectedProvider.name) · \(selectedModelID)"
        }
        if model.providers.isEmpty {
            return "Подключите API, чтобы начать"
        }
        if !model.hasModels {
            return "Добавьте модели в настройках API"
        }
        return "Модель не выбрана"
    }

    private var modelSelectorButton: some View {
        Button {
            showModelPicker.toggle()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "cpu")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Brand.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(selectedModelID ?? "Выберите модель")
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(selectedProvider?.name ?? "API и модели")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .frame(maxWidth: 310, alignment: .leading)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isStreamingHere)
        .help(selectedModelID ?? "Выбрать провайдера и модель")
        .popover(isPresented: $showModelPicker, arrowEdge: .bottom) {
            ModelPickerPopover(conversationID: conversationID)
                .environment(model)
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if let conversation {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if conversation.messages.isEmpty {
                            ChatWelcomeView(
                                conversationID: conversationID,
                                onChooseModel: { showModelPicker = true }
                            )
                            .padding(.top, 46)
                        }

                        ForEach(conversation.messages) { message in
                            let isLast = conversation.messages.last?.id == message.id
                            MessageRow(
                                message: message,
                                isActivelyStreaming: isStreamingHere && isLast,
                                canRetry: isLast
                                    && message.error != nil
                                    && model.streamingConversationID == nil,
                                onRetry: { model.retryLastMessage(in: conversationID) }
                            )
                        }

                        Color.clear
                            .frame(height: 1)
                            .id("chat-bottom")
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 22)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .onAppear {
                DispatchQueue.main.async {
                    proxy.scrollTo("chat-bottom", anchor: .bottom)
                }
            }
            .onChange(of: scrollSignature) { _, _ in
                proxy.scrollTo("chat-bottom", anchor: .bottom)
            }
        }
    }

    private func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSubmit, !text.isEmpty else { return }
        draft = ""
        model.sendMessage(in: conversationID, text: text)
    }
}

private struct ChatWelcomeView: View {
    @Environment(AppModel.self) private var model
    let conversationID: UUID
    let onChooseModel: () -> Void

    private var hasValidSelection: Bool {
        guard let conversation = model.conversation(id: conversationID),
              let providerID = conversation.providerID,
              let modelID = conversation.modelID,
              let provider = model.provider(id: providerID) else { return false }
        return provider.models.contains(modelID)
    }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Brand.gradient.opacity(0.13))
                    .frame(width: 94, height: 94)
                Circle()
                    .stroke(Brand.gradient.opacity(0.25), lineWidth: 1)
                    .frame(width: 72, height: 72)
                Image(systemName: symbolName)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Brand.gradient)
            }

            Text(title)
                .font(.system(size: 23, weight: .semibold))
                .multilineTextAlignment(.center)

            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 510)

            if let actionTitle {
                Button {
                    if model.providers.isEmpty || !model.hasModels {
                        model.isProviderManagerPresented = true
                    } else {
                        onChooseModel()
                    }
                } label: {
                    Label(actionTitle, systemImage: actionSymbol)
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Brand.gradient, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }

            if model.providers.isEmpty {
                HStack(spacing: 8) {
                    protocolBadge("OpenAI-совместимый", symbol: "bolt.fill")
                    protocolBadge("Anthropic", symbol: "asterisk")
                    protocolBadge("Gemini", symbol: "sparkle")
                }
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    private var title: String {
        if model.providers.isEmpty { return "Подключите свой API" }
        if !model.hasModels { return "Добавьте модели" }
        if !hasValidSelection { return "Выберите модель" }
        return "О чём поговорим?"
    }

    private var detail: String {
        if model.providers.isEmpty {
            return "AI Hub — один интерфейс для OpenAI, Anthropic, Gemini и любого OpenAI-совместимого сервиса. Добавьте API-ключ один раз — и переключайте модели в одном окне. Ключи хранятся в Связке ключей macOS."
        }
        if !model.hasModels {
            return "Провайдеры уже подключены, но у них пока нет моделей. Откройте настройки и загрузите список моделей с помощью API-ключа или добавьте ID модели вручную."
        }
        if !hasValidSelection {
            let modelName = model.conversation(id: conversationID)?.modelID
            return modelName.map { "Модель «\($0)» больше недоступна у провайдера. Выберите другую модель вверху окна." }
                ?? "Нажмите на селектор модели вверху и выберите провайдера и модель для этого чата."
        }
        return "Напишите сообщение ниже. История диалога сохраняется на этом Mac, а запросы уходят напрямую выбранному провайдеру."
    }

    private var symbolName: String {
        if model.providers.isEmpty { return "key.horizontal" }
        if !model.hasModels { return "square.stack.3d.up" }
        if !hasValidSelection { return "cpu" }
        return "bubble.left.and.bubble.right"
    }

    private var actionTitle: String? {
        if model.providers.isEmpty { return "Добавить API" }
        if !model.hasModels { return "Открыть API и модели" }
        if !hasValidSelection { return "Выбрать модель" }
        return nil
    }

    private var actionSymbol: String {
        if model.providers.isEmpty || !model.hasModels { return "plus" }
        return "cpu"
    }

    private func protocolBadge(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.045), in: Capsule())
            .overlay {
                Capsule().stroke(Color.primary.opacity(0.07), lineWidth: 1)
            }
    }
}
