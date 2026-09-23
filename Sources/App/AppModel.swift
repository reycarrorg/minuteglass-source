import AppKit
import Combine
import Foundation
import MinuteGlassCore
import WidgetKit

@MainActor
final class AppModel: NSObject, ObservableObject {
    @Published private(set) var now: Date
    @Published var configuration: CountdownConfiguration
    @Published private(set) var focusSession: FocusSession?
    @Published private(set) var anchors: [TimeAnchor]
    @Published var intention: String
    @Published private(set) var history: [DailyRecord]
    @Published var hasCompletedWelcome: Bool
    @Published var lastMessage: String?

    private let defaults: UserDefaults
    private var minuteTimer: Timer?
    private var messageTimer: Timer?
    private var lastObservedSessionID: UUID?

    override init() {
        let defaults = SharedStore.defaults()
        let loadedSession = SharedStore.load(FocusSession.self, key: SharedStore.focusSessionKey, defaults: defaults)
        self.defaults = defaults
        self.now = .now
        self.configuration = SharedStore.load(
            CountdownConfiguration.self,
            key: SharedStore.configurationKey,
            defaults: defaults
        ) ?? CountdownConfiguration()
        self.focusSession = loadedSession
        self.anchors = SharedStore.load([TimeAnchor].self, key: SharedStore.anchorsKey, defaults: defaults) ?? []
        self.intention = defaults.string(forKey: SharedStore.intentionKey) ?? ""
        self.history = SharedStore.load([DailyRecord].self, key: SharedStore.historyKey, defaults: defaults) ?? []
        self.hasCompletedWelcome = defaults.bool(forKey: "hasCompletedWelcome")
        self.lastObservedSessionID = loadedSession?.id
        super.init()
        installSystemObservers()
        scheduleMinuteBoundary()
        refresh(reason: "launch")
    }

    var snapshot: CountdownSnapshot {
        CountdownEngine.snapshot(
            at: now,
            configuration: configuration,
            session: focusSession,
            anchors: anchors
        )
    }

    var nextAnchor: TimeAnchor? {
        anchors.filter { $0.date > now }.sorted(by: { $0.date < $1.date }).first
    }

    var upcomingAnchors: [TimeAnchor] {
        Array(anchors.filter { $0.date > now }.sorted(by: { $0.date < $1.date }).prefix(4))
    }

    func updateConfiguration(_ mutate: (inout CountdownConfiguration) -> Void) {
        var updated = configuration
        mutate(&updated)
        configuration = updated
        persistConfiguration()
        refresh(reason: "settings")
        if updated.remindersEnabled {
            Task { await ReminderService.shared.rescheduleDailyReminders(configuration: updated) }
        }
    }

    func setLens(_ lens: TimeLens) {
        updateConfiguration { $0.activeLens = lens }
    }

    func startFocus(minutes: Int, title: String? = nil) {
        let duration = min(max(minutes, 1), 12 * 60)
        let cleanTitle = (title ?? intention).trimmingCharacters(in: .whitespacesAndNewlines)
        let session = FocusSession(
            title: cleanTitle.isEmpty ? "Focus session" : cleanTitle,
            startedAt: now,
            endsAt: now.addingTimeInterval(Double(duration) * 60)
        )
        focusSession = session
        lastObservedSessionID = session.id
        SharedStore.save(session, key: SharedStore.focusSessionKey, defaults: defaults)
        updateConfiguration { $0.activeLens = .session }
        Task { await ReminderService.shared.scheduleFocusCompletion(for: session) }
        showMessage("Focus started for \(duration) minutes")
    }

    func extendFocus(by minutes: Int) {
        guard var session = focusSession else { return }
        session.endsAt = session.endsAt.addingTimeInterval(Double(max(1, minutes)) * 60)
        focusSession = session
        SharedStore.save(session, key: SharedStore.focusSessionKey, defaults: defaults)
        Task { await ReminderService.shared.scheduleFocusCompletion(for: session) }
        refresh(reason: "session extended")
    }

    func finishFocus(completed: Bool = true) {
        guard let session = focusSession else { return }
        let elapsed = max(0, Int(now.timeIntervalSince(session.startedAt) / 60))
        if completed, configuration.keepLocalHistory {
            recordSession(minutes: elapsed)
        }
        focusSession = nil
        lastObservedSessionID = nil
        SharedStore.save(Optional<FocusSession>.none, key: SharedStore.focusSessionKey, defaults: defaults)
        ReminderService.shared.removeFocusReminder()
        updateConfiguration { if $0.activeLens == .session { $0.activeLens = .day } }
        showMessage(completed ? "Focus session completed" : "Focus session cleared")
    }

    func setIntention(_ value: String) {
        intention = String(value.prefix(120))
        defaults.set(intention, forKey: SharedStore.intentionKey)
    }

    func addAnchor(title: String, date: Date) {
        guard date > now else {
            showMessage("Choose a future time")
            return
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        anchors.append(TimeAnchor(title: cleanTitle.isEmpty ? "Time anchor" : cleanTitle, date: date))
        cleanAndPersistAnchors()
        showMessage("Anchor added")
    }

    func removeAnchor(_ anchor: TimeAnchor) {
        anchors.removeAll { $0.id == anchor.id }
        cleanAndPersistAnchors()
    }

    func importCalendarFile(from url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            let imported = try CalendarFileParser.parse(data: data, now: now)
            var byIdentity = Dictionary(uniqueKeysWithValues: anchors.map { ("\($0.title)|\($0.date.timeIntervalSinceReferenceDate)", $0) })
            for anchor in imported {
                byIdentity["\(anchor.title)|\(anchor.date.timeIntervalSinceReferenceDate)"] = anchor
            }
            anchors = Array(byIdentity.values).sorted(by: { $0.date < $1.date })
            cleanAndPersistAnchors()
            showMessage("Imported \(imported.count) future event\(imported.count == 1 ? "" : "s")")
        } catch {
            showMessage(error.localizedDescription)
        }
    }

    func completeWelcome(useClassicMode: Bool) {
        if useClassicMode {
            configuration = CountdownConfiguration()
            persistConfiguration()
        }
        hasCompletedWelcome = true
        defaults.set(true, forKey: "hasCompletedWelcome")
        refresh(reason: "welcome")
    }

    func exportSettings() {
        do {
            let export = SettingsExport(
                version: 1,
                exportedAt: now,
                configuration: configuration,
                anchors: anchors,
                intention: intention,
                history: configuration.keepLocalHistory ? history : []
            )
            let data = try JSONEncoder.minuteGlass.encode(export)
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "MinuteGlass Settings.json"
            panel.allowedContentTypes = [.json]
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
            showMessage("Local export saved")
        } catch {
            showMessage("Export failed: \(error.localizedDescription)")
        }
    }

    func resetAllLocalData() {
        ReminderService.shared.removeAllPending()
        for key in [
            SharedStore.configurationKey,
            SharedStore.focusSessionKey,
            SharedStore.anchorsKey,
            SharedStore.intentionKey,
            SharedStore.historyKey,
            "hasCompletedWelcome"
        ] {
            defaults.removeObject(forKey: key)
        }
        configuration = CountdownConfiguration()
        focusSession = nil
        anchors = []
        intention = ""
        history = []
        hasCompletedWelcome = false
        WidgetCenter.shared.reloadAllTimelines()
        refresh(reason: "reset")
        showMessage("All MinuteGlass data was removed")
    }

    func handle(url: URL) {
        guard url.scheme?.lowercased() == "minuteglass" else { return }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        switch url.host?.lowercased() {
        case "focus":
            let minutes = components?.queryItems?.first(where: { $0.name == "minutes" })?.value.flatMap(Int.init) ?? 25
            let title = components?.queryItems?.first(where: { $0.name == "title" })?.value
            startFocus(minutes: minutes, title: title)
        case "lens":
            if let raw = components?.queryItems?.first(where: { $0.name == "name" })?.value,
               let lens = TimeLens(rawValue: raw) {
                setLens(lens)
            }
        default:
            refresh(reason: "deep link")
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    @objc private func systemStateChanged(_ notification: Notification) {
        refresh(reason: notification.name.rawValue)
        scheduleMinuteBoundary()
    }

    @objc private func minuteBoundaryReached(_ timer: Timer) {
        refresh(reason: "minute")
        scheduleMinuteBoundary()
    }

    private func refresh(reason: String) {
        reloadSharedState()
        now = .now
        anchors.removeAll { $0.date < now.addingTimeInterval(-86_400) }
        if let session = focusSession, session.endsAt <= now, lastObservedSessionID == session.id {
            if configuration.keepLocalHistory {
                recordSession(minutes: Int(session.duration / 60))
            }
            focusSession = nil
            lastObservedSessionID = nil
            SharedStore.save(Optional<FocusSession>.none, key: SharedStore.focusSessionKey, defaults: defaults)
            ReminderService.shared.removeFocusReminder()
            if configuration.activeLens == .session {
                configuration.activeLens = .day
                persistConfiguration()
            }
        }
        WidgetCenter.shared.reloadTimelines(ofKind: "com.bigsby.MinuteGlass.countdown")
    }

    private func reloadSharedState() {
        if let storedConfiguration = SharedStore.load(
            CountdownConfiguration.self,
            key: SharedStore.configurationKey,
            defaults: defaults
        ), storedConfiguration != configuration {
            configuration = storedConfiguration
        }

        let storedSession = SharedStore.load(
            FocusSession.self,
            key: SharedStore.focusSessionKey,
            defaults: defaults
        )
        if storedSession != focusSession {
            focusSession = storedSession
            lastObservedSessionID = storedSession?.id
        }

        if let storedAnchors = SharedStore.load(
            [TimeAnchor].self,
            key: SharedStore.anchorsKey,
            defaults: defaults
        ), storedAnchors != anchors {
            anchors = storedAnchors
        }

        let storedIntention = defaults.string(forKey: SharedStore.intentionKey) ?? ""
        if storedIntention != intention {
            intention = storedIntention
        }
    }

    private func installSystemObservers() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(systemStateChanged(_:)), name: .NSSystemClockDidChange, object: nil)
        center.addObserver(self, selector: #selector(systemStateChanged(_:)), name: .NSSystemTimeZoneDidChange, object: nil)
        center.addObserver(self, selector: #selector(systemStateChanged(_:)), name: .NSCalendarDayChanged, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemStateChanged(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    private func scheduleMinuteBoundary() {
        minuteTimer?.invalidate()
        let seconds = now.timeIntervalSinceReferenceDate
        let interval = max(0.25, 60 - seconds.truncatingRemainder(dividingBy: 60) + 0.05)
        minuteTimer = Timer.scheduledTimer(
            timeInterval: interval,
            target: self,
            selector: #selector(minuteBoundaryReached(_:)),
            userInfo: nil,
            repeats: false
        )
        if let minuteTimer { RunLoop.main.add(minuteTimer, forMode: .common) }
    }

    private func persistConfiguration() {
        SharedStore.save(configuration, key: SharedStore.configurationKey, defaults: defaults)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func cleanAndPersistAnchors() {
        anchors = Array(anchors.sorted(by: { $0.date < $1.date }).prefix(100))
        SharedStore.save(anchors, key: SharedStore.anchorsKey, defaults: defaults)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func recordSession(minutes: Int) {
        let day = Calendar.autoupdatingCurrent.startOfDay(for: now)
        if let index = history.firstIndex(where: { Calendar.autoupdatingCurrent.isDate($0.day, inSameDayAs: day) }) {
            history[index].focusMinutes += max(0, minutes)
            history[index].completedSessions += 1
        } else {
            history.append(DailyRecord(day: day, focusMinutes: minutes, completedSessions: 1))
        }
        history = Array(history.sorted(by: { $0.day > $1.day }).prefix(90))
        SharedStore.save(history, key: SharedStore.historyKey, defaults: defaults)
    }

    private func showMessage(_ message: String) {
        lastMessage = message
        messageTimer?.invalidate()
        messageTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.lastMessage = nil }
        }
    }
}

private struct SettingsExport: Codable {
    var version: Int
    var exportedAt: Date
    var configuration: CountdownConfiguration
    var anchors: [TimeAnchor]
    var intention: String
    var history: [DailyRecord]
}

private extension JSONEncoder {
    static var minuteGlass: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
