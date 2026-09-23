import Foundation
import Testing
@testable import MinuteGlassCore

struct CountdownEngineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }

    @Test func classicModeCountsCeilingMinutesToMidnight() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 23, minute: 58, second: 1)))
        let snapshot = CountdownEngine.snapshot(at: now, configuration: .init(), calendar: calendar)
        #expect(snapshot.minutesRemaining == 2)
        #expect(snapshot.title == "Until midnight")
        #expect(snapshot.menuBarText == "2")
    }

    @Test func customCutoffHoldsAtZero() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 18, minute: 1)))
        let configuration = CountdownConfiguration(defaultTargetMinute: 18 * 60, afterTargetBehavior: .holdAtZero)
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.minutesRemaining == 0)
        #expect(snapshot.progress == 1)
    }

    @Test func customCutoffCanCountOvertime() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 18, minute: 14, second: 1)))
        let configuration = CountdownConfiguration(defaultTargetMinute: 18 * 60, afterTargetBehavior: .countOvertime)
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.minutesRemaining == -15)
        #expect(snapshot.menuBarText == "+15")
    }

    @Test func rollForwardUsesTomorrowSchedule() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 19)))
        var configuration = CountdownConfiguration(defaultTargetMinute: 18 * 60, afterTargetBehavior: .rollForward)
        configuration.usesWeekdaySchedule = true
        configuration.weekdayTargets = CountdownConfiguration.standardWeek.map {
            WeekdayTarget(weekday: $0.weekday, minuteOfDay: $0.weekday == 5 ? 17 * 60 : 18 * 60)
        }
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.minutesRemaining == 22 * 60)
    }

    @Test func activeSessionOverridesDayLens() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 12)))
        let session = FocusSession(title: "Write", startedAt: now, endsAt: now.addingTimeInterval(25 * 60))
        var configuration = CountdownConfiguration()
        configuration.activeLens = .session
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, session: session, calendar: calendar)
        #expect(snapshot.minutesRemaining == 25)
        #expect(snapshot.title == "Write")
        #expect(snapshot.lens == .session)
    }

    @Test func missingSessionFallsBackToDay() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 12)))
        var configuration = CountdownConfiguration()
        configuration.activeLens = .session
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.lens == .day)
        #expect(snapshot.minutesRemaining == 720)
    }

    @Test func nextAnchorLensUsesNearestFutureAnchor() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 12)))
        var configuration = CountdownConfiguration()
        configuration.activeLens = .nextAnchor
        let later = TimeAnchor(title: "Later", date: now.addingTimeInterval(120 * 60))
        let sooner = TimeAnchor(title: "Sooner", date: now.addingTimeInterval(30 * 60))
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, anchors: [later, sooner], calendar: calendar)
        #expect(snapshot.minutesRemaining == 30)
        #expect(snapshot.title == "Sooner")
    }

    @Test func reservedTimeCreatesHonestUsableBudget() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 22)))
        var configuration = CountdownConfiguration(reservedMinutes: 90)
        configuration.menuBarStyle = .minutes
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.minutesRemaining == 120)
        #expect(snapshot.usableMinutesRemaining == 30)
        #expect(snapshot.menuBarText == "120m")
    }

    @Test func calendarFileParserImportsOnlyFutureEvents() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 12)))
        let ics = """
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        DTSTART:20260819T130000
        SUMMARY:Design review
        END:VEVENT
        BEGIN:VEVENT
        DTSTART:20260819T100000
        SUMMARY:Past event
        END:VEVENT
        END:VCALENDAR
        """
        let anchors = try CalendarFileParser.parse(data: Data(ics.utf8), now: now, calendar: calendar)
        #expect(anchors.count == 1)
        #expect(anchors.first?.title == "Design review")
    }

    @Test func percentageStyleUsesRemainingDayFraction() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 19, hour: 6)))
        var configuration = CountdownConfiguration()
        configuration.menuBarStyle = .percent
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.menuBarText == "75%")
    }

    @Test func springForwardDayEndsAtRealLocalMidnight() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 0)))
        let snapshot = CountdownEngine.snapshot(at: now, configuration: .init(), calendar: calendar)
        #expect(snapshot.minutesRemaining == 23 * 60)
        #expect(calendar.component(.hour, from: snapshot.targetDate) == 0)
        #expect(calendar.component(.day, from: snapshot.targetDate) == 9)
    }

    @Test func fallBackDayEndsAtRealLocalMidnight() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0)))
        let snapshot = CountdownEngine.snapshot(at: now, configuration: .init(), calendar: calendar)
        #expect(snapshot.minutesRemaining == 25 * 60)
        #expect(calendar.component(.hour, from: snapshot.targetDate) == 0)
        #expect(calendar.component(.day, from: snapshot.targetDate) == 2)
    }

    @Test func nonexistentCutoffMovesToNextValidWallTime() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 1, minute: 45)))
        let configuration = CountdownConfiguration(defaultTargetMinute: 2 * 60 + 30)
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.minutesRemaining == 15)
        #expect(calendar.component(.hour, from: snapshot.targetDate) == 3)
    }

    @Test func repeatedCutoffUsesFirstWallTimeOccurrence() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0, minute: 45)))
        let configuration = CountdownConfiguration(defaultTargetMinute: 90)
        let snapshot = CountdownEngine.snapshot(at: now, configuration: configuration, calendar: calendar)
        #expect(snapshot.minutesRemaining == 45)
    }
}
