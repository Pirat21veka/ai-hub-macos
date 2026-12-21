import SwiftUI

struct ModelSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss

    let providerName: String
    let models: [String]
    let onApply: ([String]) -> Void

    @State private var selected: Set<String>
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    init(
        providerName: String,
        models: [String],
        initiallySelected: Set<String>,
        onApply: @escaping ([String]) -> Void
    ) {
        self.providerName = providerName
        self.models = models
        self.onApply = onApply
        _selected = State(initialValue: initiallySelected)
    }

    private var filteredModels: [String] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return models }
        return models.filter { $0.localizedCaseInsensitiveContains(needle) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Поиск модели…", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 18)

            HStack(spacing: 14) {
                Button("Выбрать все") {
                    selected.formUnion(models)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Brand.accent)
                Button("Снять выбор") {
                    selected.removeAll()
                }
                .buttonStyle(.plain)
                .foregroundStyle(Brand.accent)
                Spacer()
                Text("Выбрано: \(selected.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .padding(.horizontal, 18)
            .padding(.top, 11)
            .padding(.bottom, 8)

            Divider()

            ScrollView {
                LazyVStack(spacing: 1) {
                    if filteredModels.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 22))
                                .foregroundStyle(.secondary)
                            Text("Модели не найдены")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 50)
                    } else {
                        ForEach(filteredModels, id: \.self) { modelID in
                            modelRow(modelID)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(maxHeight: .infinity)

            Divider()

            footer
        }
        .frame(width: 530, height: 610)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            searchFocused = true
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Модели \(providerName)")
                    .font(.system(size: 18, weight: .semibold))
                Text("Доступно через API: \(models.count). Отметьте нужные — они появятся в списке выбора чата.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Закрыть") {
                dismiss()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 13)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("Ручные ID, которых нет в загруженном списке, останутся без изменений.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Отмена") {
                dismiss()
            }
            Button("Применить") {
                onApply(models.filter { selected.contains($0) })
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .disabled(selected.isEmpty)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }

    private func modelRow(_ modelID: String) -> some View {
        let isSelected = selected.contains(modelID)
        return Button {
            if isSelected {
                selected.remove(modelID)
            } else {
                selected.insert(modelID)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSelected ? Brand.accent : .secondary)
                Text(modelID)
                    .font(.system(.callout, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(modelID)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Brand.accent.opacity(0.075) : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
