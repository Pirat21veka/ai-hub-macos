import SwiftUI
import AIHubCore

struct ModelPickerPopover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let conversationID: UUID
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private struct ProviderSection: Identifiable {
        let provider: ProviderConfig
        let models: [String]
        var id: UUID { provider.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Выбор модели")
                    .font(.headline)
                TextField("Поиск по провайдеру или ID…", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
            }
            .padding(14)

            Divider()

            if sections.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(sections) { section in
                            Text(section.provider.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                                .padding(.horizontal, 10)
                                .padding(.top, 12)
                                .padding(.bottom, 4)

                            ForEach(section.models, id: \.self) { modelID in
                                modelRow(provider: section.provider, modelID: modelID)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)
                }
            }

            Divider()

            HStack {
                Button {
                    dismiss()
                    DispatchQueue.main.async {
                        model.isProviderManagerPresented = true
                    }
                } label: {
                    Label("Настроить API и модели", systemImage: "slider.horizontal.3")
                        .font(.callout)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Brand.accent)

                Spacer()

                Button("Закрыть") {
                    dismiss()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(12)
        }
        .frame(width: 390, height: 440)
        .onAppear {
            searchFocused = true
        }
    }

    private var filteredSections: [ProviderSection] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.providers.compactMap { provider in
            guard !provider.models.isEmpty else { return nil }
            let matchedModels: [String]
            if needle.isEmpty {
                matchedModels = provider.models
            } else if provider.name.localizedCaseInsensitiveContains(needle) {
                matchedModels = provider.models
            } else {
                matchedModels = provider.models.filter {
                    $0.localizedCaseInsensitiveContains(needle)
                }
            }
            guard !matchedModels.isEmpty else { return nil }
            return ProviderSection(provider: provider, models: matchedModels)
        }
    }

    private var sections: [ProviderSection] { filteredSections }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: model.providers.isEmpty ? "key.horizontal" : "magnifyingglass")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.secondary)
            Text(model.providers.isEmpty ? "Провайдеры ещё не подключены" : "Ничего не найдено")
                .font(.callout.weight(.medium))
            Text(emptyStateDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 270)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }

    private var emptyStateDetail: String {
        if model.providers.isEmpty {
            return "Добавьте API-провайдера и загрузите список его моделей."
        }
        if !model.hasModels {
            return "У подключённых провайдеров пока нет моделей. Откройте настройки и добавьте их."
        }
        return "Попробуйте изменить поисковый запрос."
    }

    private func modelRow(provider: ProviderConfig, modelID: String) -> some View {
        let isSelected = model.conversation(id: conversationID)?.providerID == provider.id
            && model.conversation(id: conversationID)?.modelID == modelID
        return Button {
            model.selectModel(conversationID: conversationID, providerID: provider.id, modelID: modelID)
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Text(modelID)
                    .font(.system(.callout, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 6)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Brand.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Brand.accent.opacity(0.10) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
