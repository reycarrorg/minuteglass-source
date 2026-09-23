import Foundation

public enum CalendarFileError: LocalizedError, Equatable {
    case invalidText
    case noEvents

    public var errorDescription: String? {
        switch self {
        case .invalidText: "This calendar file could not be read as UTF-8 text."
        case .noEvents: "No dated events were found in this calendar file."
        }
    }
}

public enum CalendarFileParser {
    public static func parse(data: Data, now: Date = .now, calendar: Calendar = .autoupdatingCurrent) throws -> [TimeAnchor] {
        guard let text = String(data: data, encoding: .utf8) else { throw CalendarFileError.invalidText }
        let unfolded = unfold(text)
        var anchors: [TimeAnchor] = []
        var summary = "Calendar event"
        var startDate: Date?
        var insideEvent = false

        for rawLine in unfolded.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line == "BEGIN:VEVENT" {
                insideEvent = true
                summary = "Calendar event"
                startDate = nil
            } else if line == "END:VEVENT" {
                if insideEvent, let startDate, startDate > now {
                    anchors.append(TimeAnchor(title: unescape(summary), date: startDate, source: .calendarFile))
                }
                insideEvent = false
            } else if insideEvent, line.hasPrefix("SUMMARY:") {
                summary = String(line.dropFirst("SUMMARY:".count))
            } else if insideEvent, line.hasPrefix("DTSTART") {
                startDate = parseDateValue(from: line, calendar: calendar)
            }
        }

        guard !anchors.isEmpty else { throw CalendarFileError.noEvents }
        return anchors.sorted(by: { $0.date < $1.date })
    }

    private static func unfold(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n ", with: "")
            .replacingOccurrences(of: "\r\n\t", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
    }

    private static func parseDateValue(from line: String, calendar: Calendar) -> Date? {
        guard let separator = line.firstIndex(of: ":") else { return nil }
        let attributes = String(line[..<separator])
        let value = String(line[line.index(after: separator)...])

        if attributes.contains("VALUE=DATE") || value.count == 8 {
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd"
            return formatter.date(from: value)
        }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = value.hasSuffix("Z") ? "yyyyMMdd'T'HHmmss'Z'" : "yyyyMMdd'T'HHmmss"
        formatter.timeZone = value.hasSuffix("Z") ? TimeZone(secondsFromGMT: 0) : calendar.timeZone
        return formatter.date(from: value)
    }

    private static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\n", with: " ")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }
}
