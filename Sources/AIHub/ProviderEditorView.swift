import SwiftUI
import AppKit
import AIHubCore

private enum HeadersStatus: Equatable {
    case idle
    case success(String)
    case failure(String)
}

struct ProviderEditorView: View {
    @Environment(AppModel.self) private var model
    let providerID: UUID

    @State private var apiKey = ""
    @State private var savedAPIKey = ""
    @State private var revealKey = false
    @State private var manualModel = ""
    @State private var isFetching = false
    @State private var fetchError: String?
    @State private var fetchNotice: String?
    @State private var availableModels: [String] = []
    @State private var showModelPicker = false
    @State private var headersExpanded = false
    @State private var headersText = "{}"
    @State private var headersStatus: HeadersStatus = .idle
    @State private var showDeleteAlert = false

    private var provider: ProviderConfig? {
        model.provider(id: providerID)
    }

    var body: some View {
        Group {
            if let provider {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        editorHeader(provider)
                        connectionCard(provider)
                        apiKeyCard
                        modelsCard(provider)
                        headersCard(provider)
                        deleteSection
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 780, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color(nsColor: .textBackgroundColor))
            } else {
                Color(nsColor: .textBackgroundColor)
            }
        }
        .task(id: providerID) {
            let storedKey = model.loadAPIKey(for: providerID)
            apiKey = storedKey
            savedAPIKey = storedKey
            if let provider {
                headersText = encodeHeaders(provider.extraHeaders)
            }
        }
        .sheet(isPresented: $showModelPicker) {
            if let provider {
                ModelSelectionSheet(
                    providerName: provider.name,
                    models: availableModels,
                    initiallySelected: Set(provider.models).intersection(Set(availableModels))
                ) { selected in
                    applyModelSelection(selected)
                }
            }
        }
        .alert("Удалить провайдера?", isPresented: $showDeleteAlert) {
            Button("Удалить", role: .destructive) {
                model.deleteProvider(providerID)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("API-ключ будет удалён из Связки ключей. История сообщений сохранится, но чаты этого провайдера потеряют выбранную модель.")
        }
    }

    // MARK: - Карточки редактора

    private func editorHeader(_ provider: ProviderConfig) -> some View {
        HStack(spacing: 12) {
            ProviderIcon(kind: provider.kind, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(provider.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "Без названия"
                     : provider.name)
                    .font(.system(size: 18, weight: .semibold))
                    .lineLimit(1)
                Text(provider.kind.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 2)
    }

    private func connectionCard(_ provider: ProviderConfig) -> some View {
        card(title: "Подключение", systemImage: "network") {
            fieldLabel("Название")
            TextField("Например, OpenAI", text: nameBinding)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    if model.provider(id: providerID)?.name
                        .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
                        updateProvider { $0.name = "Мой API" }
                    }
                }

            fieldLabel("Протокол")
            Picker("Протокол", selection: kindBinding) {
                ForEach(ProviderKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 330, alignment: .leading)
            Text(provider.kind.protocolHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            fieldLabel("Base URL")
            TextField("https://api.example.com/v1", text: baseURLBinding)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled(true)
            Text(provider.kind.baseURLHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if provider.kind == .yandex {
                fieldLabel("Folder ID (каталог Yandex Cloud)")
                TextField("b1g…", text: folderIDBinding)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled(true)
                Text("Идентификатор каталога, в котором создан сервисный аккаунт и доступны модели. Он передаётся в заголовке OpenAI-Project и подставляется в короткие ID моделей.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if provider.kind == .gigachat {
                fieldLabel("Scope (тариф GigaChat)")
                Picker("Scope", selection: scopeBinding) {
                    ForEach(GigaChatScope.allCases) { scope in
                        Text(scope.title).tag(scope)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 430, alignment: .leading)
                Text("\((provider.gigachatScope ?? .personal).detail) Ключ авторизации должен быть выпущен для того же тарифа.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var apiKeyCard: some View {
        card(title: "API-ключ", systemImage: "lock") {
            HStack(spacing: 8) {
                Group {
                    if revealKey {
                        TextField(provider?.kind.keyPlaceholder ?? "Вставьте API-ключ", text: $apiKey)
                    } else {
                        SecureField(provider?.kind.keyPlaceholder ?? "Вставьте API-ключ", text: $apiKey)
                    }
                }
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled(true)
                .onSubmit {
                    saveCurrentKey()
                }

                Button {
                    revealKey.toggle()
                } label: {
                    Image(systemName: revealKey ? "eye.slash" : "eye")
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.bordered)
                .help(revealKey ? "Скрыть ключ" : "Показать ключ")

                Button("Сохранить") {
                    saveCurrentKey()
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .disabled(apiKey == savedAPIKey)
            }

            Label(keyStatusText, systemImage: keyStatusSymbol)
                .font(.caption)
                .foregroundStyle(keyStatusColor)

            Text(apiKeyHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if provider?.kind == .gigachat,
               let certificateURL = URL(string: "https://developers.sber.ru/docs/ru/gigachat/certificates") {
                Link("Инструкция по сертификату Минцифры", destination: certificateURL)
                    .font(.caption)
            }
        }
    }

    private func modelsCard(_ provider: ProviderConfig) -> some View {
        card(title: "Модели", systemImage: "cpu") {
            HStack(spacing: 10) {
                Button {
                    fetchModels()
                } label: {
                    HStack(spacing: 6) {
                        if isFetching {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.down.circle")
                        }
                        Text(isFetching ? "Загружаю…" : "Загрузить из API")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isFetching)

                Spacer()
                Text("В списке: \(provider.models.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let fetchError, !fetchError.isEmpty {
                Label(fetchError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else if let fetchNotice, !fetchNotice.isEmpty {
                Text(fetchNotice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if provider.models.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "tray")
                        .foregroundStyle(.secondary)
                    Text("Пока нет моделей. Нажмите «Загрузить из API» или добавьте ID вручную.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(
                            Color.primary.opacity(0.12),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                        )
                }
            } else {
                modelIDsList(provider.models)
            }

            HStack(spacing: 8) {
                TextField(provider.kind.modelIDPlaceholder, text: $manualModel)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled(true)
                    .onSubmit {
                        addManualModel()
                    }
                Button("Добавить") {
                    addManualModel()
                }
                .disabled(manualModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Text(provider.kind.modelsHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func modelIDsList(_ models: [String]) -> some View {
        let rowHeight: CGFloat = 29
        let visibleRows = min(models.count, 6)
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(models, id: \.self) { modelID in
                    HStack(spacing: 8) {
                        Image(systemName: "cpu")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                        Text(modelID)
                            .font(.system(.callout, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(modelID)
                        Spacer(minLength: 8)
                        Button {
                            removeModel(modelID)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Убрать модель из списка")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: rowHeight)

                    if modelID != models.last {
                        Divider()
                            .opacity(0.45)
                            .padding(.leading, 34)
                    }
                }
            }
        }
        .frame(height: CGFloat(visibleRows) * rowHeight)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.09), lineWidth: 1)
        }
    }

    private func headersCard(_ provider: ProviderConfig) -> some View {
        card(title: "Дополнительные HTTP-заголовки", systemImage: "slider.horizontal.3") {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    headersExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(headersExpanded
                         ? "Свернуть настройки заголовков"
                         : "Показать настройки заголовков")
                        .font(.callout)
                    if !provider.extraHeaders.isEmpty {
                        Text("\(provider.extraHeaders.count)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Brand.accent.opacity(0.12), in: Capsule())
                            .foregroundStyle(Brand.accent)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(headersExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if headersExpanded {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Нужны для нестандартной авторизации или обязательных заголовков (например, X-Title для OpenRouter). Формат — JSON-объект со строковыми значениями. Подстановка {{API_KEY}} берёт ключ из Связки ключей и не сохраняет его в тексте заголовка.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    TextEditor(text: $headersText)
                        .font(.system(.caption, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: 84)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                        }

                    HStack(spacing: 10) {
                        Button("Применить заголовки") {
                            applyHeaders()
                        }
                        .buttonStyle(.bordered)
                        headersStatusView
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private var headersStatusView: some View {
        switch headersStatus {
        case .idle:
            EmptyView()
        case .success(let message):
            Label(message, systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        case .failure(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private var deleteSection: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Удалить провайдера")
                    .font(.callout.weight(.medium))
                Text("API-ключ будет удалён из Связки ключей, история чатов сохранится.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Удалить") {
                showDeleteAlert = true
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
        .padding(.top, 2)
    }

    // MARK: - Привязки к данным

    private var nameBinding: Binding<String> {
        Binding(
            get: { model.provider(id: providerID)?.name ?? "" },
            set: { value in
                updateProvider { $0.name = value }
            }
        )
    }

    private var baseURLBinding: Binding<String> {
        Binding(
            get: { model.provider(id: providerID)?.baseURL ?? "" },
            set: { value in
                updateProvider { $0.baseURL = value }
            }
        )
    }

    private var folderIDBinding: Binding<String> {
        Binding(
            get: { model.provider(id: providerID)?.folderID ?? "" },
            set: { value in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                updateProvider { $0.folderID = trimmed.isEmpty ? nil : trimmed }
            }
        )
    }

    private var scopeBinding: Binding<GigaChatScope> {
        Binding(
            get: { model.provider(id: providerID)?.gigachatScope ?? .personal },
            set: { value in
                updateProvider { $0.gigachatScope = value }
            }
        )
    }

    private var kindBinding: Binding<ProviderKind> {
        Binding(
            get: { model.provider(id: providerID)?.kind ?? .openAICompatible },
            set: { newKind in
                updateProvider { provider in
                    let trimmed = provider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    let wasDefault = trimmed.isEmpty || trimmed == provider.kind.defaultBaseURL
                    provider.kind = newKind
                    if wasDefault {
                        provider.baseURL = newKind.defaultBaseURL
                    }
                }
            }
        )
    }

    private func updateProvider(_ mutate: (inout ProviderConfig) -> Void) {
        guard var current = model.provider(id: providerID) else { return }
        mutate(&current)
        model.updateProvider(current)
    }

    // MARK: - Ключ

    private var apiKeyHint: String {
        let kind = provider?.kind ?? .openAICompatible
        return kind.keyHint
            + " Ключ хранится только в Связке ключей macOS, не попадает в JSON настроек и не синхронизируется через iCloud."
    }

    private var keyStatusText: String {
        if apiKey == savedAPIKey {
            return savedAPIKey.isEmpty ? "Ключ не задан" : "Ключ сохранён в Связке ключей"
        }
        return "Есть несохранённые изменения ключа"
    }

    private var keyStatusSymbol: String {
        if apiKey == savedAPIKey {
            return savedAPIKey.isEmpty ? "minus.circle" : "checkmark.circle.fill"
        }
        return "exclamationmark.circle.fill"
    }

    private var keyStatusColor: Color {
        if apiKey == savedAPIKey {
            return savedAPIKey.isEmpty ? .secondary : .green
        }
        return .orange
    }

    private func saveCurrentKey() {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard model.saveAPIKey(trimmed, for: providerID) else { return }
        apiKey = trimmed
        savedAPIKey = trimmed
    }

    // MARK: - Модели

    private func addManualModel() {
        let value = manualModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, let provider else { return }
        fetchError = nil
        fetchNotice = nil
        if provider.models.contains(value) {
            manualModel = ""
            return
        }
        model.setModels(provider.models + [value], for: providerID)
        manualModel = ""
    }

    private func removeModel(_ modelID: String) {
        guard let provider else { return }
        fetchError = nil
        fetchNotice = nil
        model.setModels(provider.models.filter { $0 != modelID }, for: providerID)
    }

    private func fetchModels() {
        guard !isFetching, let provider else { return }
        isFetching = true
        fetchError = nil
        fetchNotice = nil
        let keyForRequest = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        Task { @MainActor in
            do {
                let fetched = try await ProviderClient.fetchModels(
                    config: provider,
                    apiKey: keyForRequest
                )
                isFetching = false

                let sorted = fetched.sorted {
                    $0.localizedStandardCompare($1) == .orderedAscending
                }
                guard !sorted.isEmpty else {
                    fetchNotice = "API вернул пустой список моделей. Добавьте ID вручную."
                    return
                }
                if apiKey != savedAPIKey {
                    saveCurrentKey()
                }
                availableModels = sorted
                showModelPicker = true
            } catch {
                isFetching = false
                fetchError = error.localizedDescription
            }
        }
    }

    private func applyModelSelection(_ selected: [String]) {
        guard let provider else { return }
        let availableSet = Set(availableModels)
        let preserved = provider.models.filter { !availableSet.contains($0) }
        let ordered = availableModels.filter { selected.contains($0) }
        model.setModels(ordered + preserved, for: providerID)
        fetchError = nil
        fetchNotice = "Выбрано моделей: \(ordered.count)."
    }

    // MARK: - Заголовки

    private func applyHeaders() {
        let trimmed = headersText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            headersText = "{}"
            model.setExtraHeaders([:], for: providerID)
            headersStatus = .success("Дополнительных заголовков нет.")
            return
        }

        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            headersStatus = .failure("Нужен корректный JSON-объект, например {\"X-Title\": \"AI Hub\"}.")
            return
        }
        guard let dictionary = object as? [String: Any] else {
            headersStatus = .failure("Верхний уровень JSON должен быть объектом { … }.")
            return
        }

        var result: [String: String] = [:]
        for (rawName, rawValue) in dictionary {
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isValidHeaderName(name) else {
                headersStatus = .failure("Недопустимое имя заголовка: «\(rawName)».")
                return
            }
            guard let value = rawValue as? String else {
                headersStatus = .failure("Значение заголовка «\(rawName)» должно быть строкой.")
                return
            }
            guard !value.contains("\n"), !value.contains("\r") else {
                headersStatus = .failure("Значение заголовка «\(rawName)» не должно содержать перевод строки.")
                return
            }
            result[name] = value
        }

        model.setExtraHeaders(result, for: providerID)
        headersText = encodeHeaders(result)
        headersStatus = .success(result.isEmpty
                                 ? "Дополнительных заголовков нет."
                                 : "Сохранено заголовков: \(result.count).")
    }

    private static let headerNameCharacters = CharacterSet.alphanumerics
        .union(CharacterSet(charactersIn: "!#$%&'*+-.^_`|~"))

    private static func isValidHeaderName(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return name.unicodeScalars.allSatisfy { headerNameCharacters.contains($0) }
    }

    private func encodeHeaders(_ headers: [String: String]) -> String {
        guard !headers.isEmpty else { return "{}" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(headers),
              let string = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return string
    }

    // MARK: - Компоненты

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.callout.weight(.medium))
    }

    private func card<Content: View>(
        title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 14, weight: .semibold))
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.primary.opacity(0.075), lineWidth: 1)
        }
    }
}
