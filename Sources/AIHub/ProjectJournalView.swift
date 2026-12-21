import SwiftUI
import AIHubCore

struct ProjectJournalView: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID

    private var project: AIProject? {
        model.project(id: projectID)
    }

    private var sortedRuns: [ProjectRun] {
        (project?.runs ?? []).sorted { $0.startedAt > $1.startedAt }
    }

    var body: some View {
        VStack(spacing: 0) {
            statsBar
            Divider()
            if sortedRuns.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(sortedRuns) { run in
                            ProjectRunRow(run: run)
                        }
                        Text("Оценка токенов приблизительная и нужна для сравнения маршрутов. Точный расход зависит от токенизатора выбранной модели.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                            .padding(.bottom, 14)
                    }
                    .padding(20)
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var statsBar: some View {
        let runs = project?.runs ?? []
        let completed = runs.filter { $0.status == .completed }.count
        let latest = runs.max { $0.startedAt < $1.startedAt }
        let full = project.map { ProjectContextBuilder.fullProjectEstimate(for: $0) } ?? 0
        let savings = latest?.estimatedContextSharePercent.map { max(0, 100 - $0) }

        return HStack(spacing: 10) {
            statCard(
                title: "Запусков",
                value: "\(runs.count)",
                detail: "завершено: \(completed)"
            )
            statCard(
                title: "Контекст последнего",
                value: latest.map { "≈ \($0.contextTokenEstimate)" } ?? "—",
                detail: "≈ токенов"
            )
            statCard(
                title: "Весь текст проекта",
                value: "≈ \(full)",
                detail: "≈ токенов"
            )
            statCard(
                title: "Экономия маршрута",
                value: savings.map { "−\($0)%" } ?? "—",
                detail: "к полному проекту",
                accent: true
            )
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func statCard(title: String, value: String, detail: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(accent ? Brand.accent : Color.primary)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.032), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Brand.gradient.opacity(0.11))
                    .frame(width: 82, height: 82)
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundStyle(Brand.gradient)
            }
            Text("Журнал запусков пока пуст")
                .font(.title3.weight(.semibold))
            Text("Здесь появится история: какая задача запускалась, какая модель отвечала, какой маршрут контекста был прочитан и сколько токенов он занял.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 470)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ProjectRunRow: View {
    let run: ProjectRun

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: run.status.symbolName)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(run.status.tint)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let code = run.taskCode, !code.isEmpty {
                            Text(code)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Text(run.taskTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                             ? (run.taskTitle ?? "")
                             : "Запуск из чата проекта")
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                    }
                    Text("\(run.providerName) · \(run.modelID)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 10)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(run.status.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(run.status.tint)
                    Text(run.startedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .fixedSize()
            }

            if !run.contextRoute.isEmpty {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.caption2)
                        .foregroundStyle(Brand.accent)
                        .padding(.top, 1)
                    Text(run.contextRoute.joined(separator: " → "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Label("≈ \(run.contextTokenEstimate) токенов контекста", systemImage: "text.word.spacing")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let share = run.estimatedContextSharePercent {
                    Text("\(share)% от полного проекта (≈ \(run.fullProjectTokenEstimate))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if let response = run.responsePreview, !response.isEmpty {
                Text(response)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.primary.opacity(0.07), lineWidth: 1)
                    }
            }

            if let error = run.errorMessage, !error.isEmpty {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.032), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }
}
