import AppKit
import MinuteGlassCore
import SwiftUI
import UniformTypeIdentifiers

struct MenuBarPanelView: View {
    @ObservedObject var model: AppModel
    @State private var focusTitle = ""
    @State private var showingImporter = false
    @State private var showingAnchorSheet = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    MinuteGlassTheme.indigo.opacity(0.30),
                    MinuteGlassTheme.violet.opacity(0.12),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    header
                    if !model.hasCompletedWelcome { welcomeCard }
                    countdownCard
                    lensPicker
                    focusCard
                    anchorsCard
                    footer
                }
                .padding(16)
            }
        }
        .frame(width: 390, height: 620)
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [UTType(filenameExtension: "ics") ?? .calendarEvent],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.importCalendarFile(from: url)
            }
        }
        .sheet(isPresented: $showingAnchorSheet) {
            AddAnchorView(model: model)
        }
        .onOpenURL(perform: model.handle)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(MinuteGlassTheme.violet.gradient)
                    Image(systemName: "hourglass.bottomhalf.filled")
                        .foregroundStyle(.white)
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 0) {
                    Text("MinuteGlass").font(.headline)
                    Text("Private time compass").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(Date.now, format: .dateTime.hour().minute())
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Make the day visible", systemImage: "sparkles")
                .font(.headline)
            Text("The menu bar already matches 1440’s essential behavior. Keep the classic midnight counter, or explore private focus and planning tools when you want them.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Keep it classic") { model.completeWelcome(useClassicMode: true) }
                    .buttonStyle(.borderedProminent)
                    .tint(MinuteGlassTheme.violet)
                Button("Explore") { model.completeWelcome(useClassicMode: false) }
                    .buttonStyle(.borderless)
            }
        }
        .glassCard()
        .accessibilityElement(children: .contain)
    }

    private var countdownCard: some View {
        let snapshot = model.snapshot
        let color = MinuteGlassTheme.color(
            for: snapshot.urgency,
            enabled: model.configuration.urgencyColorsEnabled
        )

        return VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 18) {
                ZStack {
                    MinuteProgressRing(progress: snapshot.progress, color: color, lineWidth: 9)
                    VStack(spacing: -2) {
                        Text(snapshot.minutesRemaining.formatted())
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.65)
                            .monospacedDigit()
                        Text("MINUTES")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.3)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                }
                .frame(width: 126, height: 126)

                VStack(alignment: .leading, spacing: 7) {
                    Text(snapshot.title)
                        .font(.title3.weight(.semibold))
                    Text(snapshot.targetDate, format: .dateTime.weekday(.wide).hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Divider()
                    Label("\(snapshot.usableMinutesRemaining) usable", systemImage: "leaf.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(model.configuration.reservedMinutes > 0 ? MinuteGlassTheme.mint : .secondary)
                    Text(humanSummary(snapshot))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            ProgressView(value: snapshot.progress)
                .tint(color)
        }
        .glassCard(padding: 16)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(snapshot.minutesRemaining) minutes remaining. \(snapshot.title).")
    }

    private var lensPicker: some View {
        Picker("Time lens", selection: Binding(
            get: { model.configuration.activeLens },
            set: model.setLens
        )) {
            ForEach(TimeLens.allCases) { lens in
                Label(lens.title, systemImage: lensIcon(lens)).tag(lens)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityHint("Changes what the menu bar countdown represents")
    }

    private var focusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Focus block", systemImage: "scope")
                    .font(.headline)
                Spacer()
                if model.focusSession != nil {
                    Button("Finish") { model.finishFocus() }
                        .buttonStyle(.borderless)
                }
            }

            if let session = model.focusSession {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("Ends \(session.endsAt, format: .dateTime.hour().minute())")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("+10m") { model.extendFocus(by: 10) }
                    Button {
                        model.finishFocus(completed: false)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .help("Clear this focus session")
                }
            } else {
                TextField("What deserves your attention?", text: Binding(
                    get: { focusTitle },
                    set: { focusTitle = String($0.prefix(120)); model.setIntention($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .onAppear { if focusTitle.isEmpty { focusTitle = model.intention } }

                HStack(spacing: 7) {
                    ForEach([15, 25, 45, 60, 90], id: \.self) { minutes in
                        Button("\(minutes)") { model.startFocus(minutes: minutes, title: focusTitle) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Start a \(minutes)-minute focus block")
                    }
                }
            }
        }
        .glassCard()
    }

    private var anchorsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("What’s next", systemImage: "signpost.right.and.left")
                    .font(.headline)
                Spacer()
                Menu {
                    Button("Add manually", systemImage: "plus") { showingAnchorSheet = true }
                    Button("Import .ics file…", systemImage: "calendar.badge.plus") { showingImporter = true }
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            if model.upcomingAnchors.isEmpty {
                Text("Add a local deadline or explicitly import a calendar file. MinuteGlass never scans your calendars.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(model.upcomingAnchors) { anchor in
                    HStack(spacing: 9) {
                        Circle().fill(anchor.source == .calendarFile ? MinuteGlassTheme.amber : MinuteGlassTheme.violet)
                            .frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(anchor.title).font(.subheadline).lineLimit(1)
                            Text(anchor.date, format: .dateTime.weekday(.abbreviated).hour().minute())
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            model.removeAnchor(anchor)
                        } label: {
                            Image(systemName: "xmark.circle")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Remove anchor")
                    }
                }
            }
        }
        .glassCard()
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let message = model.lastMessage {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(MinuteGlassTheme.mint)
                    .transition(.opacity)
            }
            HStack {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .keyboardShortcut(",", modifiers: .command)
                Spacer()
                Text("Offline by construction")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            }
            .buttonStyle(.borderless)
        }
    }

    private func humanSummary(_ snapshot: CountdownSnapshot) -> String {
        switch snapshot.minutesRemaining {
        case ...0: "Your selected boundary has arrived."
        case 1..<60: "Less than an hour remains."
        case 60..<180: "About \(snapshot.minutesRemaining / 60) hours remain."
        default: "\(Int(((1 - snapshot.progress) * 100).rounded()))% of this window remains."
        }
    }

    private func lensIcon(_ lens: TimeLens) -> String {
        switch lens {
        case .day: "sun.max"
        case .session: "scope"
        case .nextAnchor: "flag.checkered"
        }
    }
}

private struct AddAnchorView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var date = Date.now.addingTimeInterval(60 * 60)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Add a time anchor").font(.title2.weight(.semibold))
                    Text("Stored only on this Mac.").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "flag.checkered")
                    .font(.largeTitle)
                    .foregroundStyle(MinuteGlassTheme.violet)
            }
            TextField("Name", text: $title)
            DatePicker("When", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Add") {
                    model.addAnchor(title: title, date: date)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(MinuteGlassTheme.violet)
            }
        }
        .padding(24)
        .frame(width: 390)
    }
}
