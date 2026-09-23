import Foundation

public enum CountdownUrgency: String, Codable, Sendable {
    case calm
    case aware
    case soon
    case now
}

public struct CountdownSnapshot: Equatable, Sendable {
    public var lens: TimeLens
    public var targetDate: Date
    public var rawSecondsRemaining: TimeInterval
    public var minutesRemaining: Int
    public var usableMinutesRemaining: Int
    public var progress: Double
    public var title: String
    public var urgency: CountdownUrgency
    public var menuBarText: String

    public init(
        lens: TimeLens,
        targetDate: Date,
        rawSecondsRemaining: TimeInterval,
        minutesRemaining: Int,
        usableMinutesRemaining: Int,
        progress: Double,
        title: String,
        urgency: CountdownUrgency,
        menuBarText: String
    ) {
        self.lens = lens
        self.targetDate = targetDate
        self.rawSecondsRemaining = rawSecondsRemaining
        self.minutesRemaining = minutesRemaining
        self.usableMinutesRemaining = usableMinutesRemaining
        self.progress = progress
        self.title = title
        self.urgency = urgency
        self.menuBarText = menuBarText
    }
}

public enum CountdownEngine {
    public static func snapshot(
        at now: Date,
        configuration: CountdownConfiguration,
        session: FocusSession? = nil,
        anchors: [TimeAnchor] = [],
        calendar: Calendar = .autoupdatingCurrent
    ) -> CountdownSnapshot {
        let selection = selectedTarget(
            at: now,
            lens: configuration.activeLens,
            configuration: configuration,
            session: session,
            anchors: anchors,
            calendar: calendar
        )
        let rawSeconds = selection.date.timeIntervalSince(now)
        let displayedMinutes = displayMinutes(
            rawSeconds: rawSeconds,
            behavior: selection.isDaily ? configuration.afterTargetBehavior : .holdAtZero
        )
        let usableMinutes = max(0, displayedMinutes - configuration.reservedMinutes)
        let progress = progressValue(
            now: now,
            start: selection.start,
            target: selection.date
        )
        let urgency = urgency(for: displayedMinutes)
        let menuText = menuBarText(
            minutes: displayedMinutes,
            progress: progress,
            style: configuration.menuBarStyle
        )

        return CountdownSnapshot(
            lens: selection.lens,
            targetDate: selection.date,
            rawSecondsRemaining: rawSeconds,
            minutesRemaining: displayedMinutes,
            usableMinutesRemaining: usableMinutes,
            progress: progress,
            title: selection.title,
            urgency: urgency,
            menuBarText: menuText
        )
    }

    public static func dailyTarget(
        at now: Date,
        configuration: CountdownConfiguration,
        calendar: Calendar = .autoupdatingCurrent
    ) -> (date: Date, start: Date) {
        let start = calendar.startOfDay(for: now)
        let weekday = calendar.component(.weekday, from: now)
        let targetMinute = configuration.targetMinute(for: weekday)
        let target = targetDate(on: start, minuteOfDay: targetMinute, calendar: calendar)

        if now <= target || configuration.afterTargetBehavior != .rollForward {
            return (target, start)
        }

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let nextWeekday = calendar.component(.weekday, from: tomorrow)
        let nextTargetMinute = configuration.targetMinute(for: nextWeekday)
        let nextTarget = targetDate(on: tomorrow, minuteOfDay: nextTargetMinute, calendar: calendar)
        return (nextTarget, tomorrow)
    }

    /// Resolves a wall-clock target instead of adding elapsed minutes. This is
    /// what keeps midnight and custom cutoffs correct across 23- and 25-hour
    /// daylight-saving days. Nonexistent times move to the next valid local
    /// time, and repeated times consistently use their first occurrence.
    private static func targetDate(on dayStart: Date, minuteOfDay: Int, calendar: Calendar) -> Date {
        if minuteOfDay >= 1440 {
            return calendar.date(byAdding: .day, value: 1, to: dayStart)
                ?? dayStart.addingTimeInterval(86_400)
        }

        let hour = minuteOfDay / 60
        let minute = minuteOfDay % 60
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        components.second = 0

        return calendar.nextDate(
            after: dayStart.addingTimeInterval(-1),
            matching: components,
            matchingPolicy: .nextTime,
            repeatedTimePolicy: .first,
            direction: .forward
        ) ?? calendar.date(byAdding: .minute, value: minuteOfDay, to: dayStart)
            ?? dayStart.addingTimeInterval(Double(minuteOfDay) * 60)
    }

    public static func menuBarText(minutes: Int, progress: Double, style: MenuBarStyle) -> String {
        let absoluteMinutes = abs(minutes)
        let overtimePrefix = minutes < 0 ? "+" : ""

        switch style {
        case .number:
            return "\(overtimePrefix)\(absoluteMinutes)"
        case .minutes:
            return "\(overtimePrefix)\(absoluteMinutes)m"
        case .hoursMinutes:
            let hours = absoluteMinutes / 60
            let remainder = absoluteMinutes % 60
            return hours > 0 ? "\(overtimePrefix)\(hours)h \(remainder)m" : "\(overtimePrefix)\(remainder)m"
        case .percent:
            return "\(Int(((1 - progress) * 100).rounded()))%"
        case .iconOnly:
            return ""
        }
    }

    private static func selectedTarget(
        at now: Date,
        lens: TimeLens,
        configuration: CountdownConfiguration,
        session: FocusSession?,
        anchors: [TimeAnchor],
        calendar: Calendar
    ) -> (date: Date, start: Date, title: String, lens: TimeLens, isDaily: Bool) {
        switch lens {
        case .session:
            if let session, session.endsAt > now {
                return (session.endsAt, session.startedAt, session.title.isEmpty ? "Focus session" : session.title, .session, false)
            }
        case .nextAnchor:
            if let anchor = anchors.filter({ $0.date > now }).sorted(by: { $0.date < $1.date }).first {
                return (anchor.date, now, anchor.title.isEmpty ? "Next anchor" : anchor.title, .nextAnchor, false)
            }
        case .day:
            break
        }

        let daily = dailyTarget(at: now, configuration: configuration, calendar: calendar)
        let midnight = configuration.targetMinute(for: calendar.component(.weekday, from: now)) == 1440
        return (daily.date, daily.start, midnight ? "Until midnight" : "Until today’s cutoff", .day, true)
    }

    private static func displayMinutes(rawSeconds: TimeInterval, behavior: AfterTargetBehavior) -> Int {
        if rawSeconds >= 0 {
            return Int(ceil(rawSeconds / 60))
        }
        switch behavior {
        case .holdAtZero:
            return 0
        case .countOvertime:
            return -Int(ceil(abs(rawSeconds) / 60))
        case .rollForward:
            return Int(ceil(rawSeconds / 60))
        }
    }

    private static func progressValue(now: Date, start: Date, target: Date) -> Double {
        let duration = target.timeIntervalSince(start)
        guard duration > 0 else { return 1 }
        return min(max(now.timeIntervalSince(start) / duration, 0), 1)
    }

    private static func urgency(for minutes: Int) -> CountdownUrgency {
        switch minutes {
        case ...0: .now
        case 1...30: .now
        case 31...120: .soon
        case 121...360: .aware
        default: .calm
        }
    }
}
