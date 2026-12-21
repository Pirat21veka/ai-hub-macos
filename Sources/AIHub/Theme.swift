import SwiftUI
import AppKit
import AIHubCore

enum Brand {
    static let accent = Color(red: 0.35, green: 0.30, blue: 0.93)
    static let accentEnd = Color(red: 0.18, green: 0.64, blue: 0.85)
    static let gradient = LinearGradient(
        colors: [accent, accentEnd],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension ProviderKind {
    var tint: Color {
        switch self {
        case .openAICompatible: return Color(red: 0.13, green: 0.61, blue: 0.51)
        case .anthropic: return Color(red: 0.82, green: 0.45, blue: 0.23)
        case .gemini: return Color(red: 0.22, green: 0.44, blue: 0.92)
        case .gigachat: return Color(red: 0.05, green: 0.64, blue: 0.38)
        case .yandex: return Color(red: 0.91, green: 0.22, blue: 0.22)
        }
    }

    var symbolName: String {
        switch self {
        case .openAICompatible: return "bolt.fill"
        case .anthropic: return "asterisk"
        case .gemini: return "sparkle"
        case .gigachat: return "bubble.left.and.bubble.right.fill"
        case .yandex: return "paperplane.fill"
        }
    }
}

struct AppMark: View {
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let icon = AppIconAsset.image {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                AppMarkFallback(size: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private enum AppIconAsset {
    /// В собранном .app рядом лежит Resources/AppIcon.png — тот же рисунок, что и в .icns.
    static let image: NSImage? = {
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }()
}

/// Векторный запасной вариант для запуска из SwiftPM, где PNG-ресурс ещё не собран в бандл.
private struct AppMarkFallback: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(Brand.gradient)
            VStack(spacing: -size * 0.045) {
                Text("AI")
                    .font(.system(size: size * 0.45, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("HUB")
                    .font(.system(size: size * 0.155, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.06, green: 0.10, blue: 0.11))
                    .padding(.horizontal, size * 0.075)
                    .padding(.vertical, size * 0.022)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 0.88, green: 0.99, blue: 0.56),
                                Color(red: 0.68, green: 0.98, blue: 0.83)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: Capsule()
                    )
            }
        }
        .frame(width: size, height: size)
    }
}

struct ProviderIcon: View {
    let kind: ProviderKind
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(kind.tint.opacity(0.14))
            Image(systemName: kind.symbolName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(kind.tint)
        }
        .frame(width: size, height: size)
    }
}

extension ProjectTaskStatus {
    var tint: Color {
        switch self {
        case .idea: return .gray
        case .ready: return Color(red: 0.24, green: 0.50, blue: 0.94)
        case .inProgress: return .orange
        case .review: return Color(red: 0.55, green: 0.33, blue: 0.92)
        case .done: return Color(red: 0.12, green: 0.66, blue: 0.39)
        case .blocked: return .red
        }
    }

    var symbolName: String {
        switch self {
        case .idea: return "lightbulb"
        case .ready: return "tray.full"
        case .inProgress: return "play.circle.fill"
        case .review: return "eye"
        case .done: return "checkmark.circle.fill"
        case .blocked: return "exclamationmark.octagon.fill"
        }
    }
}

extension ProjectTaskPriority {
    var tint: Color {
        switch self {
        case .low: return Color.secondary
        case .normal: return Color(red: 0.24, green: 0.50, blue: 0.94)
        case .high: return .orange
        case .critical: return .red
        }
    }
}

extension ProjectRunStatus {
    var tint: Color {
        switch self {
        case .running: return .orange
        case .completed: return Color(red: 0.12, green: 0.66, blue: 0.39)
        case .failed: return .red
        case .cancelled: return .gray
        }
    }

    var symbolName: String {
        switch self {
        case .running: return "arrow.triangle.2.circlepath"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .cancelled: return "stop.circle"
        }
    }
}
