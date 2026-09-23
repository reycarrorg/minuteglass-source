import MinuteGlassCore
import SwiftUI
import WidgetKit

struct MinuteGlassWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: MinuteGlassWidgetEntry

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                MinuteGlassMediumWidgetView(entry: entry)
#if !os(macOS)
            case .accessoryRectangular:
                MinuteGlassAccessoryWidgetView(entry: entry)
#endif
            default:
                MinuteGlassSmallWidgetView(entry: entry)
            }
        }
        .widgetURL(URL(string: "minuteglass://dashboard"))
        .containerBackground(for: .widget) {
            MinuteGlassWidgetBackground(accent: accentColor)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accentColor: Color {
        MinuteGlassWidgetPalette.accent(
            for: entry.snapshot.urgency,
            colorsEnabled: entry.configuration.urgencyColorsEnabled
        )
    }

    private var accessibilitySummary: String {
        var parts = [
            entry.snapshot.title,
            "\(entry.minuteValue) \(entry.minuteCaption)",
            "Target \(entry.snapshot.targetDate.formatted(date: .omitted, time: .shortened))",
            "\(entry.progressPercentage) percent elapsed"
        ]
        if let usable = entry.usableTimeCaption {
            parts.append(usable)
        }
        return parts.joined(separator: ", ")
    }
}

private struct MinuteGlassSmallWidgetView: View {
    let entry: MinuteGlassWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinuteGlassWidgetHeader(entry: entry, compact: true)

            Spacer(minLength: 8)

            Text(entry.minuteValue)
                .font(.system(size: 43, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.55)

            Text(entry.minuteCaption)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)

            Spacer(minLength: 10)

            MinuteGlassProgressBar(
                progress: entry.snapshot.progress,
                accent: accentColor
            )

            HStack(spacing: 4) {
                Text("Target")
                    .foregroundStyle(.secondary)
                Text(entry.snapshot.targetDate, style: .time)
                    .fontWeight(.semibold)
                Spacer(minLength: 4)
                Text("\(entry.progressPercentage)%")
                    .foregroundStyle(.secondary)
            }
            .font(.caption2)
            .monospacedDigit()
            .padding(.top, 5)
        }
    }

    private var accentColor: Color {
        MinuteGlassWidgetPalette.accent(
            for: entry.snapshot.urgency,
            colorsEnabled: entry.configuration.urgencyColorsEnabled
        )
    }
}

private struct MinuteGlassMediumWidgetView: View {
    let entry: MinuteGlassWidgetEntry

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                MinuteGlassWidgetHeader(entry: entry, compact: false)

                Spacer(minLength: 8)

                Text(entry.minuteValue)
                    .font(.system(size: 47, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)

                Text(entry.minuteCaption)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
                .overlay(.primary.opacity(0.08))

            VStack(alignment: .leading, spacing: 10) {
                LabeledContent {
                    Text(entry.snapshot.targetDate, style: .time)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                } label: {
                    Label("Target", systemImage: "flag.checkered")
                }

                if let usable = entry.usableTimeCaption {
                    LabeledContent {
                        Text("\(entry.snapshot.usableMinutesRemaining)m")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    } label: {
                        Label("Usable", systemImage: "sparkles")
                    }
                    .accessibilityLabel(usable)
                }

                Spacer(minLength: 2)

                MinuteGlassProgressBar(
                    progress: entry.snapshot.progress,
                    accent: accentColor
                )

                HStack {
                    Text("Day progress")
                    Spacer()
                    Text("\(entry.progressPercentage)%")
                        .monospacedDigit()
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var accentColor: Color {
        MinuteGlassWidgetPalette.accent(
            for: entry.snapshot.urgency,
            colorsEnabled: entry.configuration.urgencyColorsEnabled
        )
    }
}

struct MinuteGlassAccessoryWidgetView: View {
    let entry: MinuteGlassWidgetEntry

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "hourglass")
                .font(.title3.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
                .widgetAccentable()

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(entry.minuteValue)
                        .font(.headline.weight(.bold))
                        .monospacedDigit()
                    Text(entry.minuteCaption)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                MinuteGlassProgressBar(
                    progress: entry.snapshot.progress,
                    accent: .accentColor
                )

                Text(entry.snapshot.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct MinuteGlassWidgetHeader: View {
    let entry: MinuteGlassWidgetEntry
    let compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: iconName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accentColor)
                .symbolRenderingMode(.hierarchical)

            Text(entry.snapshot.title)
                .font(compact ? .caption2 : .caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
    }

    private var iconName: String {
        switch entry.snapshot.lens {
        case .day:
            return "hourglass"
        case .session:
            return "timer"
        case .nextAnchor:
            return "flag"
        }
    }

    private var accentColor: Color {
        MinuteGlassWidgetPalette.accent(
            for: entry.snapshot.urgency,
            colorsEnabled: entry.configuration.urgencyColorsEnabled
        )
    }
}

private struct MinuteGlassProgressBar: View {
    let progress: Double
    let accent: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.primary.opacity(0.10))
                Capsule()
                    .fill(accent.gradient)
                    .frame(width: max(3, proxy.size.width * min(max(progress, 0), 1)))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

private struct MinuteGlassWidgetBackground: View {
    let accent: Color

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            LinearGradient(
                colors: [accent.opacity(0.20), accent.opacity(0.035), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

private enum MinuteGlassWidgetPalette {
    static func accent(
        for urgency: MinuteGlassCore.CountdownUrgency,
        colorsEnabled: Bool
    ) -> Color {
        guard colorsEnabled else {
            return Color(red: 0.40, green: 0.37, blue: 0.95)
        }

        switch urgency {
        case .calm:
            return Color(red: 0.33, green: 0.45, blue: 0.98)
        case .aware:
            return Color(red: 0.75, green: 0.47, blue: 0.05)
        case .soon:
            return Color(red: 0.92, green: 0.34, blue: 0.08)
        case .now:
            return Color(red: 0.88, green: 0.15, blue: 0.33)
        }
    }
}
