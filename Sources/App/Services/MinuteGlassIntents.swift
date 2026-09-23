import AppIntents
import Foundation
import MinuteGlassCore
import WidgetKit

public enum MinuteGlassLensOption: String, AppEnum, CaseIterable, Sendable {
    case day
    case session
    case nextAnchor

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Time Lens")

    public static let caseDisplayRepresentations: [MinuteGlassLensOption: DisplayRepresentation] = [
        .day: DisplayRepresentation(title: "Day"),
        .session: DisplayRepresentation(title: "Focus Session"),
        .nextAnchor: DisplayRepresentation(title: "Next Anchor")
    ]

    var timeLens: TimeLens {
        switch self {
        case .day: .day
        case .session: .session
        case .nextAnchor: .nextAnchor
        }
    }
}

enum MinuteGlassIntentError: Error, Equatable, LocalizedError, Sendable {
    case invalidFocusDuration
    case focusNameTooLong
    case invalidFocusName
    case noActiveFocusSession
    case noFutureAnchor

    var errorDescription: String? {
        switch self {
        case .invalidFocusDuration:
            "Focus duration must be between 1 minute and 12 hours."
        case .focusNameTooLong:
            "Focus name must be 120 characters or fewer."
        case .invalidFocusName:
            "Focus name cannot contain control characters."
        case .noActiveFocusSession:
            "Start a focus session before switching to the Focus Session lens."
        case .noFutureAnchor:
            "Add a future anchor before switching to the Next Anchor lens."
        }
    }
}

enum MinuteGlassIntentSupport {
    static let focusDurationRange = 1...720
    static let maximumFocusNameLength = 120

    static func configuration(defaults: UserDefaults) -> CountdownConfiguration {
        SharedStore.load(
            CountdownConfiguration.self,
            key: SharedStore.configurationKey,
            defaults: defaults
        ) ?? CountdownConfiguration()
    }

    static func snapshot(
        at now: Date,
        defaults: UserDefaults,
        calendar: Calendar = .autoupdatingCurrent
    ) -> CountdownSnapshot {
        let session = SharedStore.load(
            FocusSession.self,
            key: SharedStore.focusSessionKey,
            defaults: defaults
        )
        let anchors = SharedStore.load(
            [TimeAnchor].self,
            key: SharedStore.anchorsKey,
            defaults: defaults
        ) ?? []

        return CountdownEngine.snapshot(
            at: now,
            configuration: configuration(defaults: defaults),
            session: session,
            anchors: anchors,
            calendar: calendar
        )
    }

    @discardableResult
    static func startFocus(
        minutes: Int,
        name: String?,
        at now: Date,
        defaults: UserDefaults
    ) throws -> FocusSession {
        guard focusDurationRange.contains(minutes) else {
            throw MinuteGlassIntentError.invalidFocusDuration
        }

        let cleanName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanName.count <= maximumFocusNameLength else {
            throw MinuteGlassIntentError.focusNameTooLong
        }
        guard !cleanName.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw MinuteGlassIntentError.invalidFocusName
        }

        let session = FocusSession(
            title: cleanName.isEmpty ? "Focus session" : cleanName,
            startedAt: now,
            endsAt: now.addingTimeInterval(TimeInterval(minutes * 60))
        )
        SharedStore.save(session, key: SharedStore.focusSessionKey, defaults: defaults)

        var updatedConfiguration = configuration(defaults: defaults)
        updatedConfiguration.activeLens = .session
        SharedStore.save(updatedConfiguration, key: SharedStore.configurationKey, defaults: defaults)
        return session
    }

    @discardableResult
    static func switchLens(
        _ option: MinuteGlassLensOption,
        at now: Date,
        defaults: UserDefaults
    ) throws -> CountdownConfiguration {
        switch option {
        case .day:
            break
        case .session:
            let session = SharedStore.load(
                FocusSession.self,
                key: SharedStore.focusSessionKey,
                defaults: defaults
            )
            guard let session, session.endsAt > now else {
                throw MinuteGlassIntentError.noActiveFocusSession
            }
        case .nextAnchor:
            let anchors = SharedStore.load(
                [TimeAnchor].self,
                key: SharedStore.anchorsKey,
                defaults: defaults
            ) ?? []
            guard anchors.contains(where: { $0.date > now }) else {
                throw MinuteGlassIntentError.noFutureAnchor
            }
        }

        var updatedConfiguration = configuration(defaults: defaults)
        updatedConfiguration.activeLens = option.timeLens
        SharedStore.save(updatedConfiguration, key: SharedStore.configurationKey, defaults: defaults)
        return updatedConfiguration
    }
}

public struct GetRemainingTimeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Remaining Time"
    public static let description = IntentDescription(
        "Returns the locally calculated minutes remaining in the current MinuteGlass time lens."
    )
    public static let openAppWhenRun = false

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let snapshot = MinuteGlassIntentSupport.snapshot(
            at: .now,
            defaults: SharedStore.defaults()
        )
        let dialog: IntentDialog = "\(snapshot.minutesRemaining) minutes remain for \(snapshot.title)."
        return .result(value: snapshot.minutesRemaining, dialog: dialog)
    }
}

public struct StartLocalFocusSessionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Start a Local Focus Session"
    public static let description = IntentDescription(
        "Starts an offline focus countdown without requesting notification or other system permissions."
    )
    public static let openAppWhenRun = false

    @Parameter(
        title: "Minutes",
        description: "A duration from 1 minute through 12 hours.",
        default: 25,
        controlStyle: .field,
        inclusiveRange: (1, 720)
    )
    public var minutes: Int

    @Parameter(
        title: "Focus Name",
        description: "An optional name containing at most 120 characters."
    )
    public var focusName: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$focusName) for \(\.$minutes) minutes")
    }

    public init() {}

    public init(minutes: Int, focusName: String? = nil) {
        self.minutes = minutes
        self.focusName = focusName
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let session = try MinuteGlassIntentSupport.startFocus(
            minutes: minutes,
            name: focusName,
            at: .now,
            defaults: SharedStore.defaults()
        )
        WidgetCenter.shared.reloadAllTimelines()

        let result = "\(session.title), \(minutes) minutes"
        let dialog: IntentDialog = "Started \(session.title) for \(minutes) minutes."
        return .result(value: result, dialog: dialog)
    }
}

public struct SwitchTimeLensIntent: AppIntent {
    public static let title: LocalizedStringResource = "Switch Time Lens"
    public static let description = IntentDescription(
        "Switches MinuteGlass to the day, active focus session, or next future anchor."
    )
    public static let openAppWhenRun = false

    @Parameter(title: "Time Lens", description: "The countdown MinuteGlass should show.", default: .day)
    public var lens: MinuteGlassLensOption

    public static var parameterSummary: some ParameterSummary {
        Summary("Switch to the \(\.$lens) lens")
    }

    public init() {}

    public init(lens: MinuteGlassLensOption) {
        self.lens = lens
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let configuration = try MinuteGlassIntentSupport.switchLens(
            lens,
            at: .now,
            defaults: SharedStore.defaults()
        )
        WidgetCenter.shared.reloadAllTimelines()

        let result = configuration.activeLens.title
        let dialog: IntentDialog = "Switched MinuteGlass to the \(result) lens."
        return .result(value: result, dialog: dialog)
    }
}

public struct MinuteGlassAppShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetRemainingTimeIntent(),
            phrases: [
                "Get remaining time in \(.applicationName)",
                "How much time is left in \(.applicationName)"
            ],
            shortTitle: "Remaining Time",
            systemImageName: "hourglass"
        )
        AppShortcut(
            intent: StartLocalFocusSessionIntent(),
            phrases: [
                "Start focus in \(.applicationName)",
                "Begin a focus session with \(.applicationName)"
            ],
            shortTitle: "Start Focus",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: SwitchTimeLensIntent(),
            phrases: [
                "Switch time lens in \(.applicationName)",
                "Change the time lens in \(.applicationName)"
            ],
            shortTitle: "Switch Lens",
            systemImageName: "scope"
        )
    }

    public static let shortcutTileColor: ShortcutTileColor = .navy
}
