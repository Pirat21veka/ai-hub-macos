import SwiftUI
import AIHubCore

struct ProviderManagerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var selectedProviderID: UUID?
    @State private var showAddPopover = false

    var body: some View {
        VStack(spacing: 0) {
            managerHeader
            Divider()
            HSplitView {
                sidebar
                    .frame(minWidth: 250, idealWidth: 275, maxWidth: 330)
                detail
                    .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 1010, height: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            ensureSelection()
        }
        .onChange(of: model.providers.map(\.id)) { _, _ in
            ensureSelection()
        }
    }

    private var managerHeader: some View {
        HStack(spacing: 12) {
            AppMark(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("API и модели")
                    .font(.system(size: 19, weight: .semibold))
                Text("Ключи хранятся в Связке ключей macOS и не записываются в файл настроек.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Готово") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .controlSize(.large)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            Button {
                showAddPopover = true
            } label: {
                Label("Добавить API", systemImage: "plus")
                    .font(.callout.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .controlSize(.large)
            .padding(12)
            .popover(isPresented: $showAddPopover, arrowEdge: .trailing) {
                AddProviderPopover { preset in
                    addProvider(preset)
                }
                .environment(model)
            }

            Divider()

            if model.providers.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "key.horizontal")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text("Подключений пока нет")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(
                    selection: Binding<UUID?>(
                        get: { selectedProviderID },
                        set: { selectedProviderID = $0 }
                    )
                ) {
                    Section("Подключения") {
                        ForEach(model.providers) { provider in
                            ProviderListRow(provider: provider)
                                .tag(provider.id)
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let providerID = selectedProviderID, model.provider(id: providerID) != nil {
            ProviderEditorView(providerID: providerID)
                .id(providerID)
        } else {
            ProviderOnboardingView {
                showAddPopover = true
            }
        }
    }

    private func ensureSelection() {
        if let selectedProviderID, model.provider(id: selectedProviderID) != nil {
            return
        }
        selectedProviderID = model.providers.first?.id
    }

    private func addProvider(_ preset: ProviderPreset?) {
        let id: UUID
        if let preset {
            id = model.addProvider(preset: preset)
        } else {
            id = model.addProvider(name: "Мой API", kind: .openAICompatible, baseURL: "")
        }
        selectedProviderID = id
        showAddPopover = false
    }
}

private struct ProviderListRow: View {
    let provider: ProviderConfig

    var body: some View {
        HStack(spacing: 10) {
            ProviderIcon(kind: provider.kind, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text("\(provider.kind.title) · моделей: \(provider.models.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 2)
        }
        .padding(.vertical, 3)
    }
}

private struct ProviderOnboardingView: View {
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Brand.gradient.opacity(0.12))
                    .frame(width: 98, height: 98)
                AppMark(size: 58)
            }
            Text("Подключите первый API")
                .font(.system(size: 23, weight: .semibold))
            Text("Выберите готовый шаблон — OpenAI, Anthropic, Gemini, OpenRouter и другие, — или добавьте свой OpenAI-совместимый сервис. После этого можно загрузить список моделей и начать чат.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 460)
            Button(action: onAdd) {
                Label("Выбрать провайдера", systemImage: "plus")
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .controlSize(.large)
            .padding(.top, 2)
            Text("API-ключ вводится на следующем шаге и хранится только в Связке ключей.")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer()
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AddProviderPopover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let onSelect: (ProviderPreset?) -> Void

    private let primary: [ProviderPreset] = ProviderPreset.primaryPresets
    private let russian: [ProviderPreset] = ProviderPreset.russianPresets
    private let cloud: [ProviderPreset] = ProviderPreset.otherCloudPresets
    private let local: [ProviderPreset] = [.ollama, .lmStudio]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Новый провайдер")
                    .font(.headline)
                Text("Шаблон уже содержит протокол и Base URL. Ключ и модели добавите на следующем шаге.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    presetGroup("Основные", presets: primary)
                    presetGroup("Российские API", presets: russian)
                    presetGroup("Другие облачные API", presets: cloud)
                    presetGroup("Локально на Mac", presets: local)

                    Divider()
                        .padding(.vertical, 7)

                    groupTitle("Свой вариант")
                    AddProviderRow(
                        title: "Свой OpenAI-совместимый API",
                        summary: "Любой сервис с эндпоинтами /chat/completions и /models",
                        symbol: "plus",
                        tint: .secondary,
                        isLocal: false
                    ) {
                        onSelect(nil)
                        dismiss()
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
        }
        .frame(width: 390, height: 590)
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 7)
            .padding(.top, 8)
            .padding(.bottom, 3)
    }

    private func presetGroup(_ title: String, presets: [ProviderPreset]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            groupTitle(title)
            ForEach(presets) { preset in
                AddProviderRow(
                    title: preset.name,
                    summary: preset.summary,
                    symbol: preset.kind.symbolName,
                    tint: preset.kind.tint,
                    isLocal: preset.isLocal
                ) {
                    onSelect(preset)
                    dismiss()
                }
            }
        }
    }
}

private struct AddProviderRow: View {
    let title: String
    let summary: String
    let symbol: String
    let tint: Color
    let isLocal: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tint.opacity(0.14))
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.callout.weight(.medium))
                        if isLocal {
                            Text("локально")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Color.primary.opacity(0.055), in: Capsule())
                        }
                    }
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isHovering ? Color.primary.opacity(0.055) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
