import SwiftUI
import AppKit
import AIHubCore

struct MessageRow: View {
    let message: ChatMessage
    let isActivelyStreaming: Bool
    let canRetry: Bool
    let onRetry: () -> Void

    @State private var showReasoning = false

    private var reasoningText: String {
        message.reasoning ?? ""
    }

    private var hasReasoning: Bool {
        !reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Group {
            if message.role == .user {
                userRow
            } else {
                assistantRow
            }
        }
        .onAppear {
            if isActivelyStreaming, message.content.isEmpty, hasReasoning {
                showReasoning = true
            }
        }
        .onChange(of: hasReasoning) { _, hasReasoning in
            if hasReasoning, isActivelyStreaming, message.content.isEmpty {
                showReasoning = true
            }
        }
        .onChange(of: isActivelyStreaming) { _, streaming in
            if streaming, message.content.isEmpty, hasReasoning {
                showReasoning = true
            }
        }
        .onChange(of: message.content.isEmpty) { _, isEmpty in
            if !isEmpty {
                showReasoning = false
            }
        }
    }

    private var userRow: some View {
        HStack {
            Spacer(minLength: 110)
            Text(message.content)
                .font(.body)
                .foregroundStyle(.white)
                .lineSpacing(2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Brand.gradient, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
    }

    private var assistantRow: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(Brand.gradient.opacity(0.14))
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Brand.gradient)
            }
            .frame(width: 28, height: 28)
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 9) {
                if hasReasoning {
                    reasoningBlock
                }

                if !message.content.isEmpty {
                    MarkdownContentView(text: message.content)
                } else if isActivelyStreaming {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Модель печатает…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 1)
                }

                if let error = message.error, !error.isEmpty {
                    errorNotice(error)
                }

                if !message.content.isEmpty, !isActivelyStreaming {
                    Button {
                        copy(message.content)
                    } label: {
                        Label("Копировать", systemImage: "doc.on.doc")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Скопировать ответ")
                }
            }
            .padding(14)
            .frame(maxWidth: 760, alignment: .leading)
            .background(Color.primary.opacity(0.042), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.primary.opacity(0.055), lineWidth: 1)
            }

            Spacer(minLength: 24)
        }
    }

    private var reasoningBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showReasoning.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "brain")
                        .font(.caption)
                    Text(reasoningTitle)
                        .font(.caption.weight(.medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .rotationEffect(.degrees(showReasoning ? 90 : 0))
                }
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showReasoning {
                Text(reasoningText)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)
                    .padding(.leading, 9)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.22))
                            .frame(width: 2)
                    }
            }
        }
    }

    private var reasoningTitle: String {
        if isActivelyStreaming, message.content.isEmpty {
            return "Размышляет…"
        }
        return "Размышления"
    }

    private func errorNotice(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
            Text(error)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            if canRetry {
                Button("Повторить", action: onRetry)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.orange.opacity(0.18), lineWidth: 1)
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private enum MarkdownSegment {
    case text(String)
    case code(language: String?, source: String)
}

private enum MarkdownSegmentParser {
    static func parse(_ source: String) -> [MarkdownSegment] {
        let parts = source.components(separatedBy: "```")
        var segments: [MarkdownSegment] = []

        for (index, rawPart) in parts.enumerated() {
            if index.isMultiple(of: 2) {
                let text = rawPart.trimmingCharacters(in: .newlines)
                if !text.isEmpty {
                    segments.append(.text(text))
                }
            } else {
                var lines = rawPart
                    .split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
                    .map(String.init)
                var language: String?
                if let candidate = lines.first?.trimmingCharacters(in: .whitespaces),
                   candidate.range(of: #"^[A-Za-z0-9_+#.-]{1,24}$"#, options: .regularExpression) != nil {
                    language = candidate
                    lines.removeFirst()
                }
                let code = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
                segments.append(.code(language: language, source: code))
            }
        }
        return segments
    }
}

struct MarkdownContentView: View {
    let text: String

    var body: some View {
        let segments = MarkdownSegmentParser.parse(text)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                switch segment {
                case .text(let text):
                    InlineMarkdownText(text: text)
                case .code(let language, let source):
                    CodeBlockView(language: language, code: source)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InlineMarkdownText: View {
    let text: String

    var body: some View {
        if let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace,
                failurePolicy: .returnPartiallyParsedIfPossible
            )
        ) {
            Text(attributed)
                .font(.body)
                .lineSpacing(2.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(text)
                .font(.body)
                .lineSpacing(2.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct CodeBlockView: View {
    let language: String?
    let code: String

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language?.uppercased() ?? "КОД")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        copied = false
                    }
                } label: {
                    Label(copied ? "Скопировано" : "Копировать", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)

            Divider()
                .opacity(0.5)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        }
    }
}
