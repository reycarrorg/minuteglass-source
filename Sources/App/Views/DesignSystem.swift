import MinuteGlassCore
import SwiftUI

enum MinuteGlassTheme {
    static let violet = Color(red: 0.36, green: 0.32, blue: 0.96)
    static let indigo = Color(red: 0.22, green: 0.25, blue: 0.58)
    static let mint = Color(red: 0.25, green: 0.78, blue: 0.65)
    static let amber = Color(red: 0.97, green: 0.64, blue: 0.20)
    static let coral = Color(red: 0.95, green: 0.36, blue: 0.38)

    static func color(for urgency: CountdownUrgency, enabled: Bool) -> Color {
        guard enabled else { return violet }
        return switch urgency {
        case .calm: mint
        case .aware: violet
        case .soon: amber
        case .now: coral
        }
    }
}

struct GlassCardModifier: ViewModifier {
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.12), lineWidth: 1)
            }
    }
}

extension View {
    func glassCard(padding: CGFloat = 14) -> some View {
        modifier(GlassCardModifier(padding: padding))
    }
}

struct MinuteProgressRing: View {
    let progress: Double
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    AngularGradient(colors: [color.opacity(0.55), color], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}

struct PrivacyBadge: View {
    let icon: String
    let title: String
    let detail: String
    var good = true

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(good ? MinuteGlassTheme.mint : .secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}
