import Foundation

public enum AfterTargetBehavior: String, Codable, CaseIterable, Sendable {
    case holdAtZero
    case countOvertime
    case rollForward

    public var title: String {
        switch self {
        case .holdAtZero: "Hold at zero until tomorrow"
        case .countOvertime: "Show overtime after zero"
        case .rollForward: "Start counting toward tomorrow"
        }
    }
}

public enum MenuBarStyle: String, Codable, CaseIterable, Sendable {
    case number
    case minutes
    case hoursMinutes
    case percent
    case iconOnly

    public var title: String {
        switch self {
        case .number: "Number only"
        case .minutes: "Minutes with m"
        case .hoursMinutes: "Hours and minutes"
        case .percent: "Percent remaining"
        case .iconOnly: "Icon only"
        }
    }
}

public enum TimeLens: String, Codable, CaseIterable, Sendable, Identifiable {
    case day
    case session
    case nextAnchor

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .day: "Day"
        case .session: "Focus"
        case .nextAnchor: "Next"
        }
    }
}

public struct WeekdayTarget: Codable, Equatable, Sendable, Identifiable {
    public var weekday: Int
    public var minuteOfDay: Int

    public var id: Int { weekday }

    public init(weekday: Int, minuteOfDay: Int) {
        self.weekday = min(max(weekday, 1), 7)
        self.minuteOfDay = min(max(minuteOfDay, 1), 1440)
    }
}

public struct CountdownConfiguration: Codable, Equatable, Sendable {
    public var defaultTargetMinute: Int
    public var usesWeekdaySchedule: Bool
    public var weekdayTargets: [WeekdayTarget]
    public var afterTargetBehavior: AfterTargetBehavior
    public var menuBarStyle: MenuBarStyle
    public var activeLens: TimeLens
    public var reservedMinutes: Int
    public var reminderThresholds: [Int]
    public var remindersEnabled: Bool
    public var urgencyColorsEnabled: Bool
    public var showIconInMenuBar: Bool
    public var keepLocalHistory: Bool

    public init(
        defaultTargetMinute: Int = 1440,
        usesWeekdaySchedule: Bool = false,
        weekdayTargets: [WeekdayTarget] = Self.standardWeek,
        afterTargetBehavior: AfterTargetBehavior = .holdAtZero,
        menuBarStyle: MenuBarStyle = .number,
        activeLens: TimeLens = .day,
        reservedMinutes: Int = 0,
        reminderThresholds: [Int] = [120, 60, 30, 10],
        remindersEnabled: Bool = false,
        urgencyColorsEnabled: Bool = true,
        showIconInMenuBar: Bool = false,
        keepLocalHistory: Bool = false
    ) {
        self.defaultTargetMinute = min(max(defaultTargetMinute, 1), 1440)
        self.usesWeekdaySchedule = usesWeekdaySchedule
        self.weekdayTargets = weekdayTargets
        self.afterTargetBehavior = afterTargetBehavior
        self.menuBarStyle = menuBarStyle
        self.activeLens = activeLens
        self.reservedMinutes = max(0, reservedMinutes)
        self.reminderThresholds = reminderThresholds.filter { $0 > 0 }.sorted(by: >)
        self.remindersEnabled = remindersEnabled
        self.urgencyColorsEnabled = urgencyColorsEnabled
        self.showIconInMenuBar = showIconInMenuBar
        self.keepLocalHistory = keepLocalHistory
    }

    public static let standardWeek = (1...7).map { WeekdayTarget(weekday: $0, minuteOfDay: 1440) }

    public func targetMinute(for weekday: Int) -> Int {
        guard usesWeekdaySchedule else { return defaultTargetMinute }
        return weekdayTargets.first(where: { $0.weekday == weekday })?.minuteOfDay ?? defaultTargetMinute
    }
}

public struct FocusSession: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var startedAt: Date
    public var endsAt: Date

    public init(id: UUID = UUID(), title: String, startedAt: Date, endsAt: Date) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.startedAt = startedAt
        self.endsAt = endsAt
    }

    public var duration: TimeInterval { max(0, endsAt.timeIntervalSince(startedAt)) }
}

public struct TimeAnchor: Codable, Equatable, Sendable, Identifiable {
    public enum Source: String, Codable, Sendable {
        case manual
        case calendarFile
    }

    public var id: UUID
    public var title: String
    public var date: Date
    public var source: Source

    public init(id: UUID = UUID(), title: String, date: Date, source: Source = .manual) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.date = date
        self.source = source
    }
}

public struct DailyRecord: Codable, Equatable, Sendable, Identifiable {
    public var day: Date
    public var focusMinutes: Int
    public var completedSessions: Int

    public var id: Date { day }

    public init(day: Date, focusMinutes: Int, completedSessions: Int) {
        self.day = day
        self.focusMinutes = max(0, focusMinutes)
        self.completedSessions = max(0, completedSessions)
    }
}
