import AppKit
import MinuteGlassCore
import ServiceManagement
import SwiftUI
import UserNotifications

struct PreferencesView: View {
    enum Section: String, CaseIterable, Identifiable {
        case countdown = "Countdown"
        case schedule = "Schedule"
        case appearance = "Appearance"
        case reminders = "Reminders"
        case privacy = "Privacy"
        case about = "About"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .countdown: "hourglass"
            case .schedule: "calendar"
            case .appearance: "paintpalette"
            case .reminders: "bell"
            case .privacy: "lock.shield"
            case .about: "info.circle"
            }
        }
    }

    @ObservedObject var model: AppModel
    @State private var selection: Section = .countdown

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.icon)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 150, ideal: 170)
        } detail: {
            ScrollView {
                selectedView
                    .padding(26)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 700, minHeight: 570)
    }

    @ViewBuilder
    private var selectedView: some View {
        switch selection {
        case .countdown: CountdownPreferences(model: model)
        case .schedule: SchedulePreferences(model: model)
        case .appearance: AppearancePreferences(model: model)
        case .reminders: ReminderPreferences(model: model)
        case .privacy: PrivacyPreferences(model: model)
        case .about: AboutPreferences()
        }
    }
}

private struct PreferenceHeader: View {
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(MinuteGlassTheme.violet)
                .frame(width: 42, height: 42)
                .background(MinuteGlassTheme.violet.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 8)
    }
}

private struct CountdownPreferences: View {
    @ObservedObject var model: AppModel
    @State private var loginEnabled = LoginItemService.isEnabled
    @State private var loginStatus = LoginItemService.statusText
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PreferenceHeader(
                title: "Countdown",
                subtitle: "The original 1440 experience, rebuilt with modern controls.",
                icon: "hourglass.bottomhalf.filled"
            )

            GroupBox("Classic behavior") {
                Form {
                    DatePicker("Countdown to", selection: targetTimeBinding, displayedComponents: .hourAndMinute)
                    Picker("After the target", selection: configBinding(\.afterTargetBehavior)) {
                        ForEach(AfterTargetBehavior.allCases, id: \.self) { behavior in
                            Text(behavior.title).tag(behavior)
                        }
                    }
                    Text(targetExplanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(8)
            }

            GroupBox("System") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Launch MinuteGlass at login", isOn: Binding(
                        get: { loginEnabled },
                        set: setLoginEnabled
                    ))
                    Text(loginStatus).font(.caption).foregroundStyle(.secondary)
                    if let loginError {
                        Text(loginError).font(.caption).foregroundStyle(.red)
                    }
                }
                .padding(8)
            }
        }
        .onAppear {
            loginEnabled = LoginItemService.isEnabled
            loginStatus = LoginItemService.statusText
        }
    }

    private var targetTimeBinding: Binding<Date> {
        Binding(
            get: {
                let start = Calendar.autoupdatingCurrent.startOfDay(for: .now)
                return Calendar.autoupdatingCurrent.date(
                    byAdding: .minute,
                    value: model.configuration.defaultTargetMinute % 1440,
                    to: start
                ) ?? start
            },
            set: { date in
                let components = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: date)
                let minute = (components.hour ?? 0) * 60 + (components.minute ?? 0)
                model.updateConfiguration { $0.defaultTargetMinute = minute == 0 ? 1440 : minute }
            }
        )
    }

    private var targetExplanation: String {
        let minute = model.configuration.defaultTargetMinute
        if minute == 1440 { return "The menu bar shows the calendar minutes remaining until local midnight." }
        switch model.configuration.afterTargetBehavior {
        case .holdAtZero: return "After the selected time, MinuteGlass stays at 0 until midnight."
        case .countOvertime: return "After the selected time, MinuteGlass shows how many minutes have passed."
        case .rollForward: return "After the selected time, MinuteGlass immediately counts toward tomorrow’s occurrence."
        }
    }

    private func configBinding<Value>(_ keyPath: WritableKeyPath<CountdownConfiguration, Value>) -> Binding<Value> {
        Binding(
            get: { model.configuration[keyPath: keyPath] },
            set: { value in model.updateConfiguration { $0[keyPath: keyPath] = value } }
        )
    }

    private func setLoginEnabled(_ value: Bool) {
        do {
            try LoginItemService.setEnabled(value)
            loginEnabled = LoginItemService.isEnabled
            loginStatus = LoginItemService.statusText
            loginError = nil
        } catch {
            loginEnabled = LoginItemService.isEnabled
            loginStatus = LoginItemService.statusText
            loginError = error.localizedDescription
        }
    }
}

private struct SchedulePreferences: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PreferenceHeader(
                title: "Schedule",
                subtitle: "Give each weekday its own realistic stopping point.",
                icon: "calendar.badge.clock"
            )

            Toggle("Use a different target by weekday", isOn: configBinding(\.usesWeekdaySchedule))
                .toggleStyle(.switch)

            if model.configuration.usesWeekdaySchedule {
                GroupBox("Weekday targets") {
                    VStack(spacing: 9) {
                        ForEach(1...7, id: \.self) { weekday in
                            HStack {
                                Text(weekdayName(weekday)).frame(width: 92, alignment: .leading)
                                Spacer()
                                DatePicker("", selection: weekdayBinding(weekday), displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                            }
                            if weekday < 7 { Divider() }
                        }
                    }
                    .padding(8)
                }
            }

            GroupBox("Honest time budget") {
                VStack(alignment: .leading, spacing: 10) {
                    Stepper(
                        "Keep \(model.configuration.reservedMinutes) minutes unallocated",
                        value: configBinding(\.reservedMinutes),
                        in: 0...480,
                        step: 15
                    )
                    Text("MinuteGlass shows a separate usable-minutes value after subtracting sleep, meals, travel, or anything else you do not want to pretend is free time.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(8)
            }
        }
    }

    private func configBinding<Value>(_ keyPath: WritableKeyPath<CountdownConfiguration, Value>) -> Binding<Value> {
        Binding(
            get: { model.configuration[keyPath: keyPath] },
            set: { value in model.updateConfiguration { $0[keyPath: keyPath] = value } }
        )
    }

    private func weekdayBinding(_ weekday: Int) -> Binding<Date> {
        Binding(
            get: {
                let minute = model.configuration.targetMinute(for: weekday) % 1440
                return Calendar.autoupdatingCurrent.date(byAdding: .minute, value: minute, to: Calendar.autoupdatingCurrent.startOfDay(for: .now)) ?? .now
            },
            set: { date in
                let components = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: date)
                let rawMinute = (components.hour ?? 0) * 60 + (components.minute ?? 0)
                let targetMinute = rawMinute == 0 ? 1440 : rawMinute
                model.updateConfiguration { configuration in
                    if let index = configuration.weekdayTargets.firstIndex(where: { $0.weekday == weekday }) {
                        configuration.weekdayTargets[index].minuteOfDay = targetMinute
                    } else {
                        configuration.weekdayTargets.append(WeekdayTarget(weekday: weekday, minuteOfDay: targetMinute))
                    }
                }
            }
        )
    }

    private func weekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.autoupdatingCurrent.weekdaySymbols
        return symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : "Day \(weekday)"
    }
}

private struct AppearancePreferences: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PreferenceHeader(
                title: "Appearance",
                subtitle: "Choose as much—or as little—time pressure as feels useful.",
                icon: "paintpalette.fill"
            )
            GroupBox("Menu bar") {
                Form {
                    Picker("Format", selection: configBinding(\.menuBarStyle)) {
                        ForEach(MenuBarStyle.allCases, id: \.self) { style in Text(style.title).tag(style) }
                    }
                    Toggle("Show hourglass icon", isOn: configBinding(\.showIconInMenuBar))
                    Picker("Default time lens", selection: configBinding(\.activeLens)) {
                        ForEach(TimeLens.allCases) { lens in Text(lens.title).tag(lens) }
                    }
                }
                .padding(8)
            }
            GroupBox("Gentle time") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Use urgency colors", isOn: configBinding(\.urgencyColorsEnabled))
                    Text(model.configuration.urgencyColorsEnabled
                         ? "The progress color becomes warmer as the boundary approaches; text remains fully descriptive."
                         : "A single calm violet is used at every point in the day.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(8)
            }
        }
    }

    private func configBinding<Value>(_ keyPath: WritableKeyPath<CountdownConfiguration, Value>) -> Binding<Value> {
        Binding(get: { model.configuration[keyPath: keyPath] }, set: { value in model.updateConfiguration { $0[keyPath: keyPath] = value } })
    }
}

private struct ReminderPreferences: View {
    @ObservedObject var model: AppModel
    @State private var authorization = "Not requested"
    @State private var isWorking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PreferenceHeader(
                title: "Reminders",
                subtitle: "Optional local notifications with generic, privacy-safe wording.",
                icon: "bell.badge"
            )
            GroupBox("Permission") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Enable threshold reminders", isOn: Binding(
                        get: { model.configuration.remindersEnabled },
                        set: toggleReminders
                    ))
                    .disabled(isWorking)
                    Text("Status: \(authorization)").font(.caption).foregroundStyle(.secondary)
                    Text("MinuteGlass asks macOS only when you turn this on. Event names and focus labels never appear in the scheduled notification body.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(8)
            }
            GroupBox("Thresholds") {
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.configuration.reminderThresholds.map { "\($0)m" }.joined(separator: "  •  "))
                        .font(.body.monospacedDigit())
                    Text("Current preset: 2 hours, 1 hour, 30 minutes, and 10 minutes before the selected cutoff. Reminders are recalculated locally when your schedule changes.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(8)
            }
        }
        .task { await refreshAuthorization() }
    }

    private func toggleReminders(_ enabled: Bool) {
        isWorking = true
        Task {
            if enabled {
                var proposed = model.configuration
                proposed.remindersEnabled = true
                let approved = await ReminderService.shared.enable(configuration: proposed)
                model.updateConfiguration { $0.remindersEnabled = approved }
            } else {
                model.updateConfiguration { $0.remindersEnabled = false }
                ReminderService.shared.removeAllPending()
            }
            await refreshAuthorization()
            isWorking = false
        }
    }

    private func refreshAuthorization() async {
        let status = await ReminderService.shared.authorizationStatus()
        authorization = switch status {
        case .notDetermined: "Not requested"
        case .denied: "Denied in System Settings"
        case .authorized: "Allowed"
        case .provisional: "Provisional"
        case .ephemeral: "Temporary"
        @unknown default: "Unknown"
        }
    }
}

private struct PrivacyPreferences: View {
    @ObservedObject var model: AppModel
    @State private var confirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PreferenceHeader(
                title: "Privacy",
                subtitle: "The privacy promise is enforced by the shipped app’s sandbox capabilities.",
                icon: "lock.shield.fill"
            )

            VStack(spacing: 14) {
                PrivacyBadge(icon: "network.slash", title: "No network access", detail: "The app has no outbound or inbound network entitlement.")
                PrivacyBadge(icon: "person.crop.circle.badge.xmark", title: "No accounts or analytics", detail: "No identifiers, telemetry, ads, crash uploads, or remote configuration.")
                PrivacyBadge(icon: "calendar.badge.plus", title: "Explicit calendar files only", detail: "MinuteGlass never asks for Calendar access and never scans folders. You choose each .ics file.")
                PrivacyBadge(icon: "externaldrive", title: "Local storage", detail: "Preferences, anchors, and optional history stay in the app-group container on this Mac.")
            }
            .glassCard()

            GroupBox("Local history") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Keep completed focus totals for 90 days", isOn: Binding(
                        get: { model.configuration.keepLocalHistory },
                        set: { value in model.updateConfiguration { $0.keepLocalHistory = value } }
                    ))
                    Text("Off by default. When enabled, only each day’s total focus minutes and completed-session count are stored.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(8)
            }

            HStack {
                Button("Export local settings…") { model.exportSettings() }
                Button("Erase all app data…", role: .destructive) { confirmingReset = true }
                Spacer()
            }
            .alert("Erase all MinuteGlass data?", isPresented: $confirmingReset) {
                Button("Cancel", role: .cancel) {}
                Button("Erase", role: .destructive) { model.resetAllLocalData() }
            } message: {
                Text("This removes schedules, anchors, focus state, optional history, and widget preferences from this Mac. It cannot be undone.")
            }
        }
    }
}

private struct AboutPreferences: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PreferenceHeader(
                title: "MinuteGlass",
                subtitle: "An original, open-source, Apple-silicon-native time compass.",
                icon: "hourglass.bottomhalf.filled"
            )
            VStack(alignment: .leading, spacing: 12) {
                Text("Version \(version)").font(.headline)
                Text("MinuteGlass is a clean-room replacement for the useful core idea behind 1440: put the minutes left in the day in the menu bar. No original code, artwork, name, or proprietary assets are included.")
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                Label("Native Swift 6 + SwiftUI", systemImage: "swift")
                Label("Optimized for Apple Silicon", systemImage: "cpu")
                Label("MIT licensed", systemImage: "chevron.left.forwardslash.chevron.right")
                Label("No third-party runtime dependencies", systemImage: "checkmark.seal")
            }
            .glassCard()
        }
    }

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
