import Foundation
import MinuteGlassCore
import XCTest
@testable import MinuteGlass

final class AppSmokeTests: XCTestCase {
    func testConfigurationPersistsAndDecodes() throws {
        try withIsolatedDefaults { defaults in
            let configuration = CountdownConfiguration(
                defaultTargetMinute: 1_020,
                usesWeekdaySchedule: true,
                weekdayTargets: [WeekdayTarget(weekday: 2, minuteOfDay: 960)],
                afterTargetBehavior: .countOvertime,
                menuBarStyle: .hoursMinutes,
                activeLens: .nextAnchor,
                reservedMinutes: 45,
                reminderThresholds: [90, 15],
                remindersEnabled: true,
                urgencyColorsEnabled: false,
                showIconInMenuBar: true,
                keepLocalHistory: true
            )

            SharedStore.save(configuration, key: SharedStore.configurationKey, defaults: defaults)

            let decoded = SharedStore.load(
                CountdownConfiguration.self,
                key: SharedStore.configurationKey,
                defaults: defaults
            )
            XCTAssertEqual(decoded, configuration)
        }
    }

    func testMalformedConfigurationFallsBackToSafeDefaults() throws {
        try withIsolatedDefaults { defaults in
            defaults.set(Data("not valid JSON".utf8), forKey: SharedStore.configurationKey)

            let configuration = MinuteGlassIntentSupport.configuration(defaults: defaults)

            XCTAssertEqual(configuration, CountdownConfiguration())
        }
    }

    func testStartFocusValidatesAndPersistsSessionAndLens() throws {
        try withIsolatedDefaults { defaults in
            let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

            let session = try MinuteGlassIntentSupport.startFocus(
                minutes: 25,
                name: "  Draft launch notes  ",
                at: now,
                defaults: defaults
            )

            XCTAssertEqual(session.title, "Draft launch notes")
            XCTAssertEqual(session.startedAt, now)
            XCTAssertEqual(session.endsAt, now.addingTimeInterval(25 * 60))
            XCTAssertEqual(
                SharedStore.load(FocusSession.self, key: SharedStore.focusSessionKey, defaults: defaults),
                session
            )
            XCTAssertEqual(MinuteGlassIntentSupport.configuration(defaults: defaults).activeLens, .session)
        }
    }

    func testStartFocusRejectsInvalidInputsWithoutWriting() throws {
        try withIsolatedDefaults { defaults in
            let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

            XCTAssertThrowsError(
                try MinuteGlassIntentSupport.startFocus(minutes: 0, name: nil, at: now, defaults: defaults)
            ) { error in
                XCTAssertEqual(error as? MinuteGlassIntentError, .invalidFocusDuration)
            }
            XCTAssertThrowsError(
                try MinuteGlassIntentSupport.startFocus(minutes: 721, name: nil, at: now, defaults: defaults)
            ) { error in
                XCTAssertEqual(error as? MinuteGlassIntentError, .invalidFocusDuration)
            }
            XCTAssertThrowsError(
                try MinuteGlassIntentSupport.startFocus(
                    minutes: 25,
                    name: String(repeating: "a", count: 121),
                    at: now,
                    defaults: defaults
                )
            ) { error in
                XCTAssertEqual(error as? MinuteGlassIntentError, .focusNameTooLong)
            }
            XCTAssertThrowsError(
                try MinuteGlassIntentSupport.startFocus(
                    minutes: 25,
                    name: "Deep\u{0000}work",
                    at: now,
                    defaults: defaults
                )
            ) { error in
                XCTAssertEqual(error as? MinuteGlassIntentError, .invalidFocusName)
            }

            XCTAssertNil(
                SharedStore.load(FocusSession.self, key: SharedStore.focusSessionKey, defaults: defaults)
            )
        }
    }

    func testSwitchLensRequiresUsableLocalDataAndPersistsValidSelections() throws {
        try withIsolatedDefaults { defaults in
            let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

            XCTAssertThrowsError(
                try MinuteGlassIntentSupport.switchLens(.session, at: now, defaults: defaults)
            ) { error in
                XCTAssertEqual(error as? MinuteGlassIntentError, .noActiveFocusSession)
            }
            XCTAssertThrowsError(
                try MinuteGlassIntentSupport.switchLens(.nextAnchor, at: now, defaults: defaults)
            ) { error in
                XCTAssertEqual(error as? MinuteGlassIntentError, .noFutureAnchor)
            }

            let session = FocusSession(
                title: "Planning",
                startedAt: now,
                endsAt: now.addingTimeInterval(30 * 60)
            )
            SharedStore.save(session, key: SharedStore.focusSessionKey, defaults: defaults)
            let sessionConfiguration = try MinuteGlassIntentSupport.switchLens(.session, at: now, defaults: defaults)
            XCTAssertEqual(sessionConfiguration.activeLens, .session)

            let anchors = [
                TimeAnchor(title: "Past", date: now.addingTimeInterval(-60)),
                TimeAnchor(title: "Review", date: now.addingTimeInterval(60 * 60))
            ]
            SharedStore.save(anchors, key: SharedStore.anchorsKey, defaults: defaults)
            let anchorConfiguration = try MinuteGlassIntentSupport.switchLens(.nextAnchor, at: now, defaults: defaults)
            XCTAssertEqual(anchorConfiguration.activeLens, .nextAnchor)
            XCTAssertEqual(MinuteGlassIntentSupport.configuration(defaults: defaults), anchorConfiguration)

            let dayConfiguration = try MinuteGlassIntentSupport.switchLens(.day, at: now, defaults: defaults)
            XCTAssertEqual(dayConfiguration.activeLens, .day)
        }
    }

    func testRemainingTimeUsesPersistedCurrentLens() throws {
        try withIsolatedDefaults { defaults in
            let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
            let configuration = CountdownConfiguration(activeLens: .session)
            let session = FocusSession(
                title: "Offline focus",
                startedAt: now,
                endsAt: now.addingTimeInterval(25 * 60)
            )
            SharedStore.save(configuration, key: SharedStore.configurationKey, defaults: defaults)
            SharedStore.save(session, key: SharedStore.focusSessionKey, defaults: defaults)

            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let snapshot = MinuteGlassIntentSupport.snapshot(
                at: now,
                defaults: defaults,
                calendar: calendar
            )

            XCTAssertEqual(snapshot.lens, .session)
            XCTAssertEqual(snapshot.title, "Offline focus")
            XCTAssertEqual(snapshot.minutesRemaining, 25)
        }
    }

    private func withIsolatedDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suiteName = "MinuteGlassTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            return XCTFail("Could not create isolated user defaults")
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(defaults)
    }
}
