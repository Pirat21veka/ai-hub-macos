import SwiftUI
import AIHubCore

struct ProjectStructureView: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    @Binding var selectedSectionID: UUID?
    let onOpenPassport: () -> Void

    @State private var showDocuments = true

    private var project: AIProject? {
        model.project(id: projectID)
    }

    var body: some View {
        if let project {
            content(project)
        } else {
            Spacer()
        }
    }

    private func content(_ project: AIProject) -> some View {
        let layout = ProjectStructureLayout.build(
            project: project,
            includeDocuments: showDocuments
        )
        return VStack(spacing: 0) {
            toolbar(project)
            Divider()
            if project.sections.isEmpty {
                emptyState
            } else {
                ScrollView([.horizontal, .vertical]) {
                    ProjectStructureCanvas(
                        layout: layout,
                        project: project,
                        selectedSectionID: selectedSectionID,
                        onSelect: { sectionID in
                            selectedSectionID = sectionID
                        }
                    )
                }
            }
            Divider()
            contextBar(project)
        }
    }

    private func toolbar(_ project: AIProject) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Карта документов")
                    .font(.headline)
                Text("BPMN-подобная карта: проект → разделы → подразделы → документы. Сплошная линия — вложенность, пунктир — документ.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button {
                showDocuments.toggle()
            } label: {
                Label(
                    showDocuments ? "Скрыть документы" : "Показать документы",
                    systemImage: showDocuments ? "doc.text.fill" : "doc.text"
                )
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Показывать документы на карте")
            Button("Весь проект") {
                selectedSectionID = nil
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .disabled(selectedSectionID == nil)
            .help("Снять выбор раздела и показать весь маршрут проекта")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.on.square.dashed")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Brand.gradient)
            Text("В проекте пока нет разделов")
                .font(.headline)
            Text("Добавьте раздел на вкладке «Паспорт» — он появится на этой карте вместе с документами.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func contextBar(_ project: AIProject) -> some View {
        let pack = ProjectContextBuilder.build(project: project, targetSectionID: selectedSectionID)
        let hasSelection = selectedSectionID.flatMap { project.section(id: $0) } != nil
        let title = hasSelection
            ? project.headingPath(for: selectedSectionID)
            : "Весь проект"

        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.caption)
                .foregroundStyle(Brand.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(hasSelection ? "Выбран раздел: \(title)" : "Выбран весь проект")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Text(pack.route.joined(separator: " → "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 10)
            VStack(alignment: .trailing, spacing: 2) {
                Text("≈ \(pack.estimatedTokens.formatted()) ток.")
                    .font(.caption.weight(.medium))
                Text("документов: \(pack.documentTitles.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Button("Открыть паспорт") {
                onOpenPassport()
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct ProjectStructureCanvas: View {
    let layout: ProjectStructureLayout
    let project: AIProject
    let selectedSectionID: UUID?
    let onSelect: (UUID?) -> Void

    private var pathIDs: Set<UUID> {
        guard let selectedSectionID, project.section(id: selectedSectionID) != nil else { return [] }
        return Set(project.sectionPath(to: selectedSectionID).map(\.id))
    }

    private var hasSelection: Bool {
        !pathIDs.isEmpty
    }

    private var highlightedNodeIDs: Set<String> {
        guard hasSelection else { return [] }
        var result: Set<String> = []
        for node in layout.nodes {
            switch node.kind {
            case .project:
                result.insert(node.id)
            case .section, .document:
                if let sectionID = node.sectionID, pathIDs.contains(sectionID) {
                    result.insert(node.id)
                }
            }
        }
        return result
    }

    var body: some View {
        let highlighted = highlightedNodeIDs
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                for edge in layout.edges {
                    let isHighlighted = hasSelection
                        && highlighted.contains(edge.fromNodeID)
                        && highlighted.contains(edge.toNodeID)
                    let isDimmed = hasSelection && !isHighlighted
                    var path = Path()
                    let start = edge.start
                    let end = edge.end
                    path.move(to: start)
                    path.addCurve(
                        to: end,
                        control1: CGPoint(x: start.x + 48, y: start.y),
                        control2: CGPoint(x: end.x - 48, y: end.y)
                    )
                    let color = isHighlighted
                        ? Brand.accent.opacity(0.78)
                        : Color.primary.opacity(isDimmed ? 0.08 : 0.17)
                    context.stroke(
                        path,
                        with: .color(color),
                        style: StrokeStyle(
                            lineWidth: isHighlighted ? 1.8 : 1.1,
                            lineCap: .round,
                            dash: edge.dashed ? [4, 4] : []
                        )
                    )

                    var arrow = Path()
                    arrow.move(to: CGPoint(x: end.x - 6, y: end.y - 3.5))
                    arrow.addLine(to: end)
                    arrow.addLine(to: CGPoint(x: end.x - 6, y: end.y + 3.5))
                    context.stroke(
                        arrow,
                        with: .color(color),
                        style: StrokeStyle(lineWidth: isHighlighted ? 1.8 : 1.1, lineCap: .round)
                    )
                }
            }

            ForEach(layout.nodes) { node in
                ProjectStructureNodeView(
                    node: node,
                    isHighlighted: hasSelection && highlighted.contains(node.id),
                    isSelected: isSelected(node),
                    isDimmed: hasSelection && !highlighted.contains(node.id)
                )
                .frame(width: node.frame.width, height: node.frame.height, alignment: .leading)
                .position(x: node.frame.midX, y: node.frame.midY)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onTapGesture {
                    onSelect(node.sectionID)
                }
                .help(node.subtitle)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func isSelected(_ node: ProjectStructureNode) -> Bool {
        switch node.kind {
        case .project:
            return selectedSectionID == nil
        case .section:
            return node.sectionID == selectedSectionID
        case .document:
            return false
        }
    }
}

private struct ProjectStructureNodeView: View {
    let node: ProjectStructureNode
    let isHighlighted: Bool
    let isSelected: Bool
    let isDimmed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: node.kind == .document ? 3 : 5) {
            HStack(spacing: 6) {
                Image(systemName: node.kind.symbolName)
                    .font(.system(size: node.kind == .document ? 9.5 : 10.5, weight: .semibold))
                    .foregroundStyle(node.kind == .document ? Brand.accent : node.kind.tint)
                Text(node.kind.label)
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                if node.isMissingPassport {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.orange)
                        .help("Паспорт не заполнен")
                }
                Spacer(minLength: 0)
            }

            Text(node.title)
                .font(node.titleFont)
                .lineLimit(node.kind == .document ? 1 : 2)
                .fixedSize(horizontal: false, vertical: true)

            if !node.subtitle.isEmpty {
                Text(node.subtitle)
                    .font(.caption2)
                    .foregroundStyle(node.kind == .document ? Color.secondary : Color.secondary)
                    .lineLimit(node.kind == .document ? 1 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !node.meta.isEmpty {
                Spacer(minLength: 0)
                Text(node.meta)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, node.kind == .document ? 10 : 12)
        .padding(.vertical, node.kind == .document ? 8 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: node.kind == .document ? 8 : 11, style: .continuous)
                .fill(node.kind == .project
                      ? AnyShapeStyle(Brand.gradient.opacity(0.15))
                      : AnyShapeStyle(Color(nsColor: .textBackgroundColor)))
        )
        .overlay {
            RoundedRectangle(cornerRadius: node.kind == .document ? 8 : 11, style: .continuous)
                .stroke(
                    isHighlighted || isSelected
                        ? Brand.accent.opacity(isSelected ? 0.9 : 0.6)
                        : Color.primary.opacity(node.kind == .document ? 0.10 : 0.13),
                    lineWidth: isSelected ? 1.8 : (isHighlighted ? 1.4 : 1)
                )
        }
        .overlay(alignment: .trailing) {
            if node.kind == .section || node.kind == .project {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(isHighlighted || isSelected
                          ? Brand.accent.opacity(0.8)
                          : Color.primary.opacity(0.10))
                    .frame(width: 3)
                    .padding(.vertical, 10)
                    .padding(.trailing, 2)
            }
        }
        .shadow(
            color: .black.opacity(node.kind == .document ? 0.015 : 0.04),
            radius: 3,
            x: 0,
            y: 1
        )
        .opacity(isDimmed ? 0.36 : 1)
        .animation(.easeInOut(duration: 0.15), value: isDimmed)
        .animation(.easeInOut(duration: 0.15), value: isHighlighted)
    }
}

private enum ProjectStructureNodeKind {
    case project
    case section
    case document

    var label: String {
        switch self {
        case .project: return "ПРОЕКТ"
        case .section: return "РАЗДЕЛ"
        case .document: return "ДОКУМЕНТ"
        }
    }

    var symbolName: String {
        switch self {
        case .project: return "book.closed.fill"
        case .section: return "folder.fill"
        case .document: return "doc.text.fill"
        }
    }

    var tint: Color {
        switch self {
        case .project: return Brand.accent
        case .section: return Color(red: 0.34, green: 0.47, blue: 0.84)
        case .document: return Brand.accent
        }
    }
}

private struct ProjectStructureNode: Identifiable {
    let id: String
    let kind: ProjectStructureNodeKind
    let title: String
    let subtitle: String
    let meta: String
    let isMissingPassport: Bool
    let sectionID: UUID?
    let frame: CGRect

    var titleFont: Font {
        switch kind {
        case .project: return .system(size: 16, weight: .semibold)
        case .section: return .system(size: 13, weight: .semibold)
        case .document: return .system(size: 12, weight: .medium)
        }
    }
}

private struct ProjectStructureEdge: Identifiable {
    let id: String
    let fromNodeID: String
    let toNodeID: String
    let dashed: Bool
    let start: CGPoint
    let end: CGPoint
}

private final class ProjectStructureItem {
    let id: String
    let kind: ProjectStructureNodeKind
    let title: String
    let subtitle: String
    let meta: String
    let isMissingPassport: Bool
    let sectionID: UUID?
    let size: CGSize
    let children: [ProjectStructureItem]
    var frame: CGRect = .zero

    init(
        id: String,
        kind: ProjectStructureNodeKind,
        title: String,
        subtitle: String,
        meta: String,
        isMissingPassport: Bool,
        sectionID: UUID?,
        size: CGSize,
        children: [ProjectStructureItem]
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.meta = meta
        self.isMissingPassport = isMissingPassport
        self.sectionID = sectionID
        self.size = size
        self.children = children
    }
}

private struct ProjectStructureLayout {
    let nodes: [ProjectStructureNode]
    let edges: [ProjectStructureEdge]
    let size: CGSize

    private static let margin: CGFloat = 24
    private static let rootWidth: CGFloat = 280
    private static let columnWidth: CGFloat = 256
    private static let columnGap: CGFloat = 68
    private static let rowGap: CGFloat = 16
    private static let rootSize = CGSize(width: 280, height: 102)
    private static let sectionSize = CGSize(width: 256, height: 108)
    private static let documentSize = CGSize(width: 236, height: 64)

    static func build(project: AIProject, includeDocuments: Bool) -> ProjectStructureLayout {
        let outline = project.sectionOutline()
        var childrenByParent: [UUID: [ProjectSectionNode]] = [:]
        for node in outline {
            if let parentID = node.section.parentID {
                childrenByParent[parentID, default: []].append(node)
            }
        }

        func clean(_ raw: String, fallback: String) -> String {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? fallback : value
        }

        func shortLine(_ raw: String, limit: Int = 92) -> String {
            let oneLine = raw
                .split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ")
            if oneLine.isEmpty { return "" }
            if oneLine.count <= limit { return oneLine }
            return String(oneLine.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
        }

        func documentItem(_ document: ProjectDocument, sectionID: UUID) -> ProjectStructureItem {
            let title = clean(document.title, fallback: "Без названия")
            let snippet = shortLine(document.body)
            return ProjectStructureItem(
                id: "document-\(document.id.uuidString)",
                kind: .document,
                title: title,
                subtitle: snippet.isEmpty ? "Пустой документ" : snippet,
                meta: "",
                isMissingPassport: false,
                sectionID: sectionID,
                size: documentSize,
                children: []
            )
        }

        func sectionItem(_ node: ProjectSectionNode) -> ProjectStructureItem {
            let section = node.section
            var children = (childrenByParent[section.id] ?? []).map(sectionItem)
            if includeDocuments {
                children += section.documents.map { documentItem($0, sectionID: section.id) }
            }
            let title = clean(section.title, fallback: "Без названия")
            let passportEmpty = section.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let summarySource = section.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? section.passport
                : section.summary
            let tasks = project.tasks.filter { $0.sectionID == section.id }.count
            return ProjectStructureItem(
                id: "section-\(section.id.uuidString)",
                kind: .section,
                title: title,
                subtitle: shortLine(summarySource).isEmpty ? "Без описания" : shortLine(summarySource),
                meta: "Документов: \(section.documents.count) · задач: \(tasks)",
                isMissingPassport: passportEmpty,
                sectionID: section.id,
                size: sectionSize,
                children: children
            )
        }

        let topLevel = outline.filter { $0.section.parentID == nil }
        let root = ProjectStructureItem(
            id: "project",
            kind: .project,
            title: clean(project.name, fallback: "Без названия"),
            subtitle: "Паспорт проекта",
            meta: "Разделов: \(project.sections.count) · документов: \(project.sections.reduce(0) { $0 + $1.documents.count })",
            isMissingPassport: project.passport.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            sectionID: nil,
            size: rootSize,
            children: topLevel.map(sectionItem)
        )

        var heights: [String: CGFloat] = [:]
        func height(of item: ProjectStructureItem) -> CGFloat {
            if let cached = heights[item.id] { return cached }
            let result: CGFloat
            if item.children.isEmpty {
                result = item.size.height
            } else {
                let childrenHeight = item.children.reduce(CGFloat(0)) { $0 + height(of: $1) }
                    + rowGap * CGFloat(item.children.count - 1)
                result = max(item.size.height, childrenHeight)
            }
            heights[item.id] = result
            return result
        }

        func xOffset(for column: Int) -> CGFloat {
            guard column > 0 else { return 0 }
            return rootWidth + columnGap + CGFloat(column - 1) * (columnWidth + columnGap)
        }

        var positioned: [ProjectStructureNode] = []
        var edges: [ProjectStructureEdge] = []

        func place(_ item: ProjectStructureItem, column: Int, top: CGFloat) {
            let x = margin + xOffset(for: column)
            let subtreeHeight = height(of: item)
            item.frame = CGRect(
                x: x,
                y: top + (subtreeHeight - item.size.height) / 2,
                width: item.size.width,
                height: item.size.height
            )
            positioned.append(ProjectStructureNode(
                id: item.id,
                kind: item.kind,
                title: item.title,
                subtitle: item.subtitle,
                meta: item.meta,
                isMissingPassport: item.isMissingPassport,
                sectionID: item.sectionID,
                frame: item.frame
            ))

            guard !item.children.isEmpty else { return }
            let childrenHeight = item.children.reduce(CGFloat(0)) { $0 + height(of: $1) }
                + rowGap * CGFloat(item.children.count - 1)
            var childTop = top + (subtreeHeight - childrenHeight) / 2
            for child in item.children {
                place(child, column: column + 1, top: childTop)
                edges.append(ProjectStructureEdge(
                    id: "\(item.id)->\(child.id)",
                    fromNodeID: item.id,
                    toNodeID: child.id,
                    dashed: child.kind == .document,
                    start: CGPoint(x: item.frame.maxX + 2, y: item.frame.midY),
                    end: CGPoint(x: child.frame.minX - 4, y: child.frame.midY)
                ))
                childTop += height(of: child) + rowGap
            }
        }

        place(root, column: 0, top: margin)
        let maxX = positioned.map(\.frame.maxX).max() ?? margin
        let totalHeight = height(of: root) + margin * 2
        return ProjectStructureLayout(
            nodes: positioned,
            edges: edges,
            size: CGSize(width: maxX + margin, height: totalHeight)
        )
    }
}
