import SwiftUI
import AIHubCore

enum UsageDimension: String, CaseIterable, Identifiable {
    case providers
    case projects
    case models

    var id: Self { self }

    var title: String {
        switch self {
        case .providers: return "По API"
        case .projects: return "По проектам"
        case .models: return "По моделям"
        }
    }
}

enum UsagePeriod: String, CaseIterable, Identifiable {
    case allTime
    case month
    case week

    var id: Self { self }

    var title: String {
        switch self {
        case .allTime: return "За всё время"
        case .month: return "30 дней"
        case .week: return "7 дней"
        }
    }

    var days: Int? {
        switch self {
        case .allTime: return nil
        case .month: return 30
        case .week: return 7
        }
    }
}

struct UsageDashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var dimension: UsageDimension = .providers
    @State private var period: UsagePeriod = .allTime

    init(
        initialDimension: UsageDimension = .providers,
        initialPeriod: UsagePeriod = .allTime
    ) {
        _dimension = State(initialValue: initialDimension)
        _period = State(initialValue: initialPeriod)
    }

    private var records: [TokenUsageRecord] {
        guard let days = period.days else { return model.usageRecords }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        return model.usageRecords.filter { $0.createdAt >= cutoff }
    }

    private var totals: TokenUsageTotals {
        TokenUsageAggregator.totals(records)
    }

    private var buckets: [TokenUsageBucket] {
        switch dimension {
        case .providers:
            return TokenUsageAggregator.byProvider(records: records, providers: model.providers)
        case .projects:
            return TokenUsageAggregator.byProject(records: records, projects: model.projects)
        case .models:
            return TokenUsageAggregator.byModel(records: records, providers: model.providers)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCards
                    filterBar
                    if totals.requests == 0 {
                        emptyState
                    } else {
                        bucketList
                    }
                    footnote
                }
                .padding(20)
            }
        }
        .frame(width: 860, height: 680)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Brand.gradient.opacity(0.14))
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Brand.gradient)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text("Расход токенов")
                    .font(.system(size: 18, weight: .semibold))
                Text("Фактический usage от выбранных API. Оценка контекста в журнале — отдельная метрика.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button("Закрыть") { dismiss() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
        }
        .padding(18)
    }

    private var summaryCards: some View {
        HStack(spacing: 9) {
            summaryCard(
                title: "Всего токенов",
                value: totals.totalTokens.formatted(),
                detail: "Учтённых ответов: \(totals.requests)",
                accent: true
            )
            summaryCard(
                title: "Вход",
                value: totals.inputTokens.formatted(),
                detail: cacheDetail
            )
            summaryCard(
                title: "Выход",
                value: totals.outputTokens.formatted(),
                detail: reasoningDetail
            )
            summaryCard(
                title: "Кэш во входе",
                value: totals.cachedInputSharePercent.map { "\($0)%" } ?? "—",
                detail: totals.cachedInputTokens > 0 ? "\(totals.cachedInputTokens.formatted()) ток." : "нет данных"
            )
        }
    }

    private var cacheDetail: String {
        guard totals.cachedInputTokens > 0 else { return "без кэша" }
        return "кэш \(totals.cachedInputTokens.formatted())"
    }

    private var reasoningDetail: String {
        guard totals.reasoningTokens > 0 else { return "видимый ответ" }
        return "размышления \(totals.reasoningTokens.formatted())"
    }

    private func summaryCard(title: String, value: String, detail: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(accent ? Brand.accent : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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

    private var filterBar: some View {
        HStack(spacing: 10) {
            Text("Показать")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Группировка", selection: $dimension) {
                ForEach(UsageDimension.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 360)

            Spacer(minLength: 8)

            Picker("Период", selection: $period) {
                ForEach(UsagePeriod.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 140, alignment: .trailing)
        }
    }

    private var bucketList: some View {
        let maximum = max(1, buckets.map(\.totals.totalTokens).max() ?? 0)
        return VStack(alignment: .leading, spacing: 8) {
            if buckets.isEmpty {
                Text("Для выбранного фильтра пока нет данных.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 18)
            } else {
                ForEach(buckets) { bucket in
                    UsageBucketRow(bucket: bucket, maximum: maximum)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Brand.gradient)
            Text("Фактических данных пока нет")
                .font(.headline)
            Text("Они появятся после ответа, в котором API вернул usage. Оценки токенов из журнала в эти суммы не входят: это разные величины.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 520)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var footnote: some View {
        Text("Суммы включают только ответы, для которых API вернул usage. Кэшированные токены — часть входа, размышления — часть выхода. Деньги не считаются: тарифы и валюта не заданы.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

private struct UsageBucketRow: View {
    let bucket: TokenUsageBucket
    let maximum: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(bucket.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let subtitle = bucket.subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 8)
                Text(bucket.totals.totalTokens.formatted())
                    .font(.system(.callout, design: .monospaced).weight(.semibold))
                    .lineLimit(1)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.07))
                    if bucket.totals.totalTokens > 0 {
                        Capsule()
                            .fill(Brand.gradient)
                            .frame(width: max(
                                2,
                                geometry.size.width * min(
                                    1,
                                    Double(bucket.totals.totalTokens) / Double(maximum)
                                )
                            ))
                    }
                }
            }
            .frame(height: 5)

            HStack(spacing: 10) {
                Text("Запросов: \(bucket.totals.requests)")
                Text("вход \(bucket.totals.inputTokens.formatted())")
                Text("выход \(bucket.totals.outputTokens.formatted())")
                if bucket.totals.cachedInputTokens > 0 {
                    Text("кэш \(bucket.totals.cachedInputTokens.formatted())")
                }
                if bucket.totals.reasoningTokens > 0 {
                    Text("размышления \(bucket.totals.reasoningTokens.formatted())")
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(11)
        .background(Color.primary.opacity(0.032), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }
}
