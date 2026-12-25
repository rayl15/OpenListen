import Foundation

/// Turns "by Friday", "tomorrow morning", "kal", "end of the month" into a date, counted from when the
/// conversation happened. Done in code because small models get date arithmetic wrong (the most common
/// error reported is a deadline off by exactly a week).
public enum DueDate {
    public struct Resolved: Equatable, Sendable {
        public var date: Date
        /// A time of day was said ("at 5", "tonight"); otherwise only the day counts.
        public var hasTime: Bool
    }

    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    static let shortWeekdays = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

    /// A time phrase found in a line, for rule-found items.
    static func phrase(in text: String) -> String? {
        let pattern = #"\b(kal|parso|aaj|today|tonight|tomorrow( morning| evening| night)?|next week|this week(end)?|end of (the )?(day|week|month)|(by |on |next )?(monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        return String(text[range])
    }

    public static func resolve(_ phrase: String, from start: Date, calendar: Calendar = .current) -> Resolved? {
        let text = " " + phrase.lowercased().replacingOccurrences(of: #"[^a-z0-9: ]"#, with: " ", options: .regularExpression) + " "
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let today = calendar.startOfDay(for: start)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        func has(_ word: String) -> Bool { text.contains(" \(word) ") }

        var date: Date?
        if has("today") || has("aaj") || text.contains("end of the day") || text.contains("end of day") || has("eod") || has("tonight") || has("this evening") || has("this afternoon") {
            date = today
        } else if has("tomorrow") || has("kal") || has("tmrw") {
            date = day(1)
        } else if has("parso") || text.contains("day after tomorrow") {
            date = day(2)
        } else if text.contains("next week") {
            // Monday of next week.
            let weekday = calendar.component(.weekday, from: today)
            date = day((9 - weekday) % 7 == 0 ? 7 : (9 - weekday) % 7)
        } else if text.contains("end of the week") || text.contains("end of week") || text.contains("this week") || text.contains("within the week") || text.contains("within a week") {
            date = upcoming(weekday: 6, from: today, calendar: calendar, allowToday: true)
        } else if text.contains("weekend") {
            date = upcoming(weekday: 7, from: today, calendar: calendar, allowToday: true)
        } else if text.contains("end of the month") || text.contains("end of month") || text.contains("month end") {
            let interval = calendar.dateInterval(of: .month, for: today)!
            date = calendar.date(byAdding: .day, value: -1, to: interval.end)
        } else if let match = text.firstMatch(of: /\bin (\d+|a|one|two|three) (day|days|week|weeks)\b/) {
            let count = Int(match.1) ?? ["a": 1, "one": 1, "two": 2, "three": 3][String(match.1)] ?? 1
            date = day(match.2.hasPrefix("week") ? count * 7 : count)
        } else if let match = text.firstMatch(of: /\b(?:the |on |by |before )?(\d{1,2})(?:st|nd|rd|th)\b(?! (?:of )?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec))/),
                  let number = Int(match.1), (1...31).contains(number) {
            // "By the 15th", "1st tak": that day of this month, or next month if it's past.
            var parts = calendar.dateComponents([.year, .month], from: today)
            parts.day = number
            if let candidate = calendar.date(from: parts), calendar.component(.day, from: candidate) == number, candidate >= today {
                date = candidate
            } else {
                parts.month = (parts.month ?? 1) + 1
                date = calendar.date(from: parts)
            }
        } else if let index = weekdayIndex(in: text) {
            var found = upcoming(weekday: index + 1, from: today, calendar: calendar, allowToday: !has("next"))
            // "Next Friday" said early in the week means the one after this week's.
            if has("next"), let candidate = found, sameWeek(candidate, today, calendar) {
                found = calendar.date(byAdding: .day, value: 7, to: candidate)
            }
            date = found
        }

        var hasTime = false
        var result = date
        if let time = timeOfDay(in: text) {
            result = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: date ?? today)
            hasTime = true
            // "At 5" said after five, with no day: tomorrow.
            if date == nil, let value = result, value < start { result = calendar.date(byAdding: .day, value: 1, to: value) }
        } else if has("tonight") {
            result = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: today)
        }
        if result == nil {
            result = detected(phrase, from: start)
        }
        return result.map { Resolved(date: $0, hasTime: hasTime) }
    }

    private static func weekdayIndex(in text: String) -> Int? {
        for (i, name) in weekdays.enumerated() where text.contains(" \(name) ") || text.contains(" \(name)s ") { return i }
        for (i, name) in shortWeekdays.enumerated() where text.contains(" \(name) ") { return i }
        return nil
    }

    /// `weekday`: 1 is Sunday, as in `Calendar`.
    private static func upcoming(weekday: Int, from today: Date, calendar: Calendar, allowToday: Bool) -> Date? {
        let current = calendar.component(.weekday, from: today)
        var offset = (weekday - current + 7) % 7
        if offset == 0, !allowToday { offset = 7 }
        return calendar.date(byAdding: .day, value: offset, to: today)
    }

    private static func sameWeek(_ a: Date, _ b: Date, _ calendar: Calendar) -> Bool {
        calendar.isDate(a, equalTo: b, toGranularity: .weekOfYear)
    }

    private static func timeOfDay(in text: String) -> (hour: Int, minute: Int)? {
        if let match = text.firstMatch(of: /\b(\d{1,2})(?::(\d{2}))? ?(am|pm|baje)\b/) {
            var hour = Int(match.1) ?? 0
            let minute = match.2.flatMap { Int($0) } ?? 0
            if match.3 == "pm", hour < 12 { hour += 12 }
            if match.3 == "am", hour == 12 { hour = 0 }
            // "5 baje": daytime hours are more likely than 5 in the morning.
            if match.3 == "baje", hour < 8 { hour += 12 }
            return hour < 24 ? (hour, minute) : nil
        }
        if let match = text.firstMatch(of: /\b(?:at|by) (\d{1,2})(?::(\d{2}))?(?: o ?clock)?\b/) {
            var hour = Int(match.1) ?? 0
            let minute = match.2.flatMap { Int($0) } ?? 0
            if hour >= 1, hour < 8 { hour += 12 }
            return hour < 24 ? (hour, minute) : nil
        }
        if text.contains(" noon ") { return (12, 0) }
        if text.contains(" morning ") { return nil }
        return nil
    }

    private static func detected(_ phrase: String, from start: Date) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let match = detector.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase))
        guard let date = match?.date else { return nil }
        // The detector counts from now; only trust absolute dates ("December 28").
        return abs(date.timeIntervalSince(start)) < 400 * 86_400 ? date : nil
    }
}
