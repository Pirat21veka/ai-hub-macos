import SwiftUI
import AppKit

struct ComposerView: View {
    @Binding var text: String
    let canSubmit: Bool
    let isStreaming: Bool
    let isBusyElsewhere: Bool
    let placeholder: String
    let onSend: () -> Void
    let onStop: () -> Void

    @State private var editorHeight: CGFloat = 38

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(placeholder)
                            .font(.system(size: NSFont.systemFontSize))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 7)
                            .padding(.top, 7)
                            .allowsHitTesting(false)
                    }

                    ComposerTextView(
                        text: $text,
                        height: $editorHeight,
                        canSubmit: canSubmit,
                        onSend: onSend
                    )
                    .frame(height: editorHeight)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    Color(nsColor: .textBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.primary.opacity(0.11), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.04), radius: 8, x: 0, y: 2)

                actionButton
            }

            HStack(spacing: 6) {
                Text(footerHint)
                Spacer()
                Text("Ключи — в Связке ключей macOS")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 13)
        .background(.regularMaterial)
    }

    private var footerHint: String {
        if isStreaming {
            return "Модель отвечает… Нажмите ■, чтобы остановить."
        }
        if isBusyElsewhere {
            return "Идёт ответ в другом чате. Дождитесь завершения или остановите его там."
        }
        return "Enter — отправить · Shift+Enter — новая строка"
    }

    private var actionButton: some View {
        Button {
            if isStreaming {
                onStop()
            } else {
                onSend()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(isStreaming ? Color.primary : Brand.accent)
                    .frame(width: 36, height: 36)
                Image(systemName: isStreaming ? "stop.fill" : "arrow.up")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isStreaming ? Color(nsColor: .windowBackgroundColor) : .white)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isStreaming && !canSubmit)
        .opacity(isStreaming || canSubmit ? 1 : 0.32)
        .help(isStreaming ? "Остановить ответ" : "Отправить сообщение")
        .accessibilityLabel(isStreaming ? "Остановить ответ" : "Отправить сообщение")
        .padding(.bottom, 5)
    }
}

private struct ComposerTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    let canSubmit: Bool
    let onSend: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 280, height: 38))
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.textContainerInset = NSSize(width: 2, height: 6)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = .zero
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false

        if let container = textView.textContainer {
            container.widthTracksTextView = true
            container.heightTracksTextView = false
            container.lineFragmentPadding = 5
            container.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        }

        textView.string = text
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.labelColor
        ]
        scrollView.documentView = textView
        context.coordinator.textView = textView

        DispatchQueue.main.async {
            context.coordinator.updateHeight()
            if let window = textView.window, window.firstResponder !== textView {
                window.makeFirstResponder(textView)
            }
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }

        if textView.string != text {
            textView.string = text
            let length = (text as NSString).length
            textView.setSelectedRange(NSRange(location: length, length: 0))
            context.coordinator.updateHeight()
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ComposerTextView
        weak var textView: NSTextView?

        init(_ parent: ComposerTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            updateHeight()
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard commandSelector == #selector(NSResponder.insertNewline(_:)) else {
                return false
            }
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            if !flags.intersection([.shift, .option]).isEmpty {
                return false
            }
            if textView.hasMarkedText() {
                return false
            }
            if parent.canSubmit {
                parent.onSend()
            }
            return true
        }

        func updateHeight() {
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      let textView = self.textView,
                      textView.bounds.width > 20,
                      let layoutManager = textView.layoutManager,
                      let textContainer = textView.textContainer else { return }

                layoutManager.ensureLayout(for: textContainer)
                let usedHeight = layoutManager.usedRect(for: textContainer).height
                let total = usedHeight + textView.textContainerInset.height * 2
                let newHeight = min(max(ceil(total), 38), 136)
                if abs(self.parent.height - newHeight) > 0.5 {
                    self.parent.height = newHeight
                }
            }
        }
    }
}
