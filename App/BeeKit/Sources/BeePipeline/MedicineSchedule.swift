import Foundation

/// Turns what the doctor said ("three times a day", "for five days", "at night", "once a week") into a
/// suggested reminder schedule. Only a suggestion: the user sees and edits the times before anything is
/// saved, and nothing is suggested for "only when needed".
public struct MedicineSchedule: Equatable, Sendable {
    /// Times of day, as (hour, minute).
    public var times: [Time]
    public var weekly: Bool
    /// How many days the course lasts, when said.
    public var days: Int?

    public struct Time: Hashable, Sendable, Comparable {
        public var hour: Int
        public var minute: Int
        public init(_ hour: Int, _ minute: Int = 0) {
            self.hour = hour
            self.minute = minute
        }
        public static func < (a: Time, b: Time) -> Bool { (a.hour, a.minute) < (b.hour, b.minute) }
    }

    public init(times: [Time], weekly: Bool, days: Int?) {
        self.times = times
        self.weekly = weekly
        self.days = days
    }

    /// The suggestion for a medicine, or nil when it's taken only when needed (no fixed times).
    public static func suggest(frequency: String, duration: String, instructions: String = "") -> MedicineSchedule? {
        let said = " " + VisitCheck.words("\(frequency) \(instructions)").joined(separator: " ") + " "
        let asNeeded = ["when needed", "when you need", "as needed", "if needed", "only if", "only when", "sos", "when required", "zaroorat"]
        if asNeeded.contains(where: { said.contains(" \($0)") }) { return nil }
        let weekly = said.contains(" week ") || said.contains(" weekly ") || said.contains(" hafte ")
        let days = Self.days(in: duration)

        var times: [Time]
        if let hours = every(said), hours >= 4, hours <= 12 {
            // "every six hours": from 6 am, as many as fit in a day.
            times = stride(from: 6, to: 6 + 24, by: hours).map { Time($0 % 24) }.sorted()
        } else if let count = timesADay(said) {
            times = [[Time(9)], [Time(9), Time(21)], [Time(8), Time(14), Time(20)], [Time(8), Time(12), Time(16), Time(20)]][min(count, 4) - 1]
        } else if has(said, ["morning", "breakfast", "subah"]) && has(said, ["night", "bedtime", "evening", "raat", "shaam", "dinner"]) {
            times = [Time(9), Time(21)]
        } else if has(said, ["night", "bedtime", "raat", "sleep"]) {
            times = [Time(21)]
        } else if has(said, ["evening", "shaam", "dinner"]) {
            times = [Time(19)]
        } else if has(said, ["morning", "breakfast", "subah"]) {
            times = [Time(8)]
        } else if has(said, ["afternoon", "lunch", "dopahar"]) {
            times = [Time(13)]
        } else {
            times = [Time(9)] // "daily", or nothing said: once, editable
        }
        if has(said, ["before"]) && has(said, ["breakfast", "food", "meal", "meals", "khane"]) {
            times = times.map { $0.hour == 8 || $0.hour == 9 ? Time(7, 30) : $0 }
        }
        return MedicineSchedule(times: times, weekly: weekly, days: days)
    }

    /// "for five days" → 5, "14 days" → 14, "eight weeks" → 56, "one month" → 30, "teen din" → 3.
    public static func days(in text: String) -> Int? {
        let words = VisitCheck.words(text).map { hindiNumbers[$0] ?? $0 }
        for (i, word) in words.enumerated() {
            let unit: Int? = switch word {
            case "day", "days", "din", "dino", "dinon": 1
            case "week", "weeks", "hafte", "hafta", "hafton": 7
            case "month", "months", "mahine", "mahina": 30
            default: nil
            }
            guard let unit else { continue }
            let count = i > 0 ? Double(words[i - 1]) : nil
            if let count { return max(1, Int((count * Double(unit)).rounded())) }
            if i > 0, words[i - 1] == "a" || words[i - 1] == "ek" { return unit }
        }
        return nil
    }

    private static func timesADay(_ said: String) -> Int? {
        // "three times a day", "twice a day", "2 times daily", "once daily", "din mein do baar"
        let words = said.split(separator: " ").map { hindiNumbers[String($0)] ?? String($0) }
        for (i, word) in words.enumerated() where ["times", "time", "baar", "bar"].contains(word) && i > 0 {
            if let n = Int(words[i - 1]), n >= 1 { return n }
        }
        for (i, word) in words.enumerated() {
            guard let n = Int(word), n >= 1, n <= 6 else { continue }
            let next = words[(i + 1)...].prefix(2)
            if next.first == "daily" || next.first == "din" || Array(next) == ["a", "day"] { return n } // "once daily", "2 a day"
        }
        return nil
    }

    private static func every(_ said: String) -> Int? {
        let words = said.split(separator: " ").map(String.init)
        for (i, word) in words.enumerated() where ["hours", "hour", "hrs", "hr", "ghante"].contains(word) && i > 0 {
            if let n = Int(words[i - 1]) { return n }
        }
        return nil
    }

    private static func has(_ said: String, _ any: [String]) -> Bool { any.contains { said.contains(" \($0) ") } }

    static let hindiNumbers = ["ek": "1", "do": "2", "teen": "3", "char": "4", "chaar": "4", "paanch": "5", "panch": "5",
                               "saat": "7", "das": "10", "pandrah": "15", "bees": "20", "tees": "30"]
}
