import AppKit
import MinuteGlassCore
import SwiftUI

@main
struct MinuteGlassApp: App {
    @StateObject private var model = AppModel()
    @AppStorage("statusItemInserted") private var statusItemInserted = true

    var body: some Scene {
        MenuBarExtra(isInserted: $statusItemInserted) {
            MenuBarPanelView(model: model)
        } label: {
            MenuBarCountdownLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            PreferencesView(model: model)
                .onOpenURL(perform: model.handle)
        }
        .defaultSize(width: 720, height: 610)
    }
}

private struct MenuBarCountdownLabel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let snapshot = model.snapshot
        HStack(spacing: 3) {
            if model.configuration.showIconInMenuBar || model.configuration.menuBarStyle == .iconOnly {
                Image(systemName: "hourglass.bottomhalf.filled")
            }
            if !snapshot.menuBarText.isEmpty {
                Text(snapshot.menuBarText)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("MinuteGlass")
        .accessibilityValue("\(snapshot.minutesRemaining) minutes remaining for \(snapshot.title)")
    }
}
