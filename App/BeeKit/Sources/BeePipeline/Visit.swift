import Foundation
import FoundationModels

// Doctor visit mode: a structured summary of a medical appointment. People forget much of what a doctor
// tells them, especially doses and next steps; the Bee heard all of it.
//
// The rule: nothing medical is shown that the recording can't back up. Apple's on-device model extracts
// the details, each with the words it came from; code then checks every quote is really in the transcript
// (or drops the item) and every number in a dose was really said near it (or marks it "check this").
// Always Apple's on-device model: health details never leave the phone.

/// A visit summary, checked against the transcript.
public struct VisitSummary: Codable, Hashable, Sendable {
    public struct Medicine: Codable, Hashable, Sendable {
        public var name: String
        public var dose: String
        public var frequency: String
        public var duration: String
        public var instructions: String
        /// start, continue, stop or change.
        public var change: String
        public var quote: String
        /// Seconds from the start of the conversation, to play the moment.
        public var at: TimeInterval?
        /// Fields whose words or numbers weren't found near the quote: shown as "check this".
        public var unclear: [String]
        /// The reminders the user set for it in Apple Reminders.
        public var reminderIDs: [String]?

        public var needsCheck: Bool { !unclear.isEmpty }
    }

    public struct Item: Codable, Hashable, Sendable {
        public var text: String
        /// For tests and follow-ups: when, in the doctor's words.
        public var when: String
        public var quote: String
        public var at: TimeInterval?
        public var unclear: Bool
        /// The user added it to their to-dos.
        public var addedToTodos: Bool?
    }

    public var reason: String
    public var findings: String
    public var medicines: [Medicine]
    public var tests: [Item]
    public var followUps: [Item]
    public var warningSigns: [Item]
    public var advice: [Item]
    /// Items the model gave whose quote isn't in the transcript, left out.
    public var dropped: Int

    public var isEmpty: Bool {
        medicines.isEmpty && tests.isEmpty && followUps.isEmpty && warningSigns.isEmpty && advice.isEmpty && findings.isEmpty
    }

    public static let disclaimer = "Made from your recording. Check with your doctor or pharmacist before changing anything."

    /// Plain text, to share with family or a carer.
    public var text: String {
        var parts: [String] = []
        if !reason.isEmpty { parts.append("Why: \(reason)") }
        if !findings.isEmpty { parts.append("Doctor found: \(findings)") }
        if !medicines.isEmpty {
            parts.append("Medicines:\n" + medicines.map { "- " + $0.line + ($0.needsCheck ? " (check this)" : "") }.joined(separator: "\n"))
        }
        for (title, items) in [("Tests", tests), ("Follow-up", followUps), ("Warning signs, get help if", warningSigns), ("Advice", advice)] where !items.isEmpty {
            parts.append("\(title):\n" + items.map { "- " + $0.line + ($0.unclear ? " (check this)" : "") }.joined(separator: "\n"))
        }
        parts.append(Self.disclaimer)
        return parts.joined(separator: "\n\n")
    }
}

extension VisitSummary.Medicine {
    /// "Stop: Amoxicillin 500 mg, three times a day, for 5 days, after food".
    public var line: String {
        let verb = ["stop": "Stop: ", "change": "Change: ", "start": "Start: "][change] ?? ""
        var seen: Set<String> = [change.lowercased()]
        let details = [frequency, duration, instructions].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        return verb + ([name + (dose.isEmpty ? "" : " \(dose)")] + details).joined(separator: ", ")
    }
}

extension VisitSummary.Item {
    public var line: String { when.isEmpty ? text : "\(text) (\(when))" }
}

// MARK: - extraction

@Generable(description: "What a doctor, nurse or pharmacist told the patient during an appointment")
struct VisitExtract {
    @Guide(description: "Why the patient came, in one short sentence, or empty")
    var reason: String
    @Guide(description: "What the doctor found or diagnosed, in plain words, or empty if they didn't say")
    var findings: String
    @Guide(description: "Every medicine (a named drug, tablet, syrup, injection, inhaler or supplement) the doctor prescribed, changed, continued or stopped. Tests, therapy, food, salt, exercise and appointments are not medicines. Empty if none. Never invent one.", .maximumCount(8))
    var medicines: [MedicineExtract]
    @Guide(description: "Tests, scans or referrals to book. Empty if none.", .maximumCount(6))
    var tests: [ItemExtract]
    @Guide(description: "When to come back or check in. Empty if not said.", .maximumCount(2))
    var followUps: [ItemExtract]
    @Guide(description: "Warning signs: when to call the doctor or go to hospital. Empty if none.", .maximumCount(6))
    var warningSigns: [ItemExtract]
    @Guide(description: "Other advice: food, rest, exercise, things to avoid. Empty if none.", .maximumCount(6))
    var advice: [ItemExtract]
}

@Generable
struct MedicineExtract {
    @Guide(description: "The medicine's name as said, like \"amoxicillin\" or \"vitamin D3\"")
    var name: String
    @Guide(description: "The dose exactly as said, like \"500 mg\" or \"one tablet\", or empty if not said")
    var dose: String
    @Guide(description: "How often, exactly as said, like \"twice a day\" or \"only when needed\", or empty if not said")
    var frequency: String
    @Guide(description: "For how long, exactly as said, like \"for 5 days\", or empty if not said")
    var duration: String
    @Guide(description: "How to take it, like \"after food\", or empty")
    var instructions: String
    @Guide(description: "Whether to start, continue, stop or change it", .anyOf(["start", "continue", "stop", "change"]))
    var change: String
    @Guide(description: "The doctor's words about this medicine, copied exactly from the transcript")
    var quote: String
}

@Generable(description: "Medicines the doctor told the patient to stop taking")
struct StoppedExtract {
    @Guide(description: "Each medicine the doctor said to stop or no longer take. Empty if none.", .maximumCount(4))
    var medicines: [StoppedMedicine]
}

@Generable
struct StoppedMedicine {
    @Guide(description: "The medicine's name as said")
    var name: String
    @Guide(description: "The doctor's words, copied exactly from the transcript")
    var quote: String
}

@Generable
struct ItemExtract {
    @Guide(description: "What it is, in a few plain words")
    var text: String
    @Guide(description: "When, exactly as said, like \"in two weeks\" or \"before the next visit\", or empty")
    var when: String
    @Guide(description: "The words it comes from, copied exactly from the transcript")
    var quote: String
}

/// Writes and checks visit summaries with Apple's on-device model.
public struct VisitNoteTaker: Sendable {
    static let instructions = """
        You read the transcript of a medical appointment recorded by a microphone the patient ("Me") wears, \
        and list what the patient was told. The transcript comes from speech recognition and can have \
        mistakes. Copy medicine names, doses, numbers and times exactly as they were said. If a dose, how \
        often or how long wasn't said, leave it empty: never guess or fill in a usual dose. Every quote must be \
        words copied exactly from the transcript. Use only what was said. Include medicines the doctor says to \
        stop, with change "stop": stopping one matters as much as starting one. Each thing goes in one list only: \
        medicines are named drugs; tests are things to get done; warning signs are when to get help.
        """

    /// Said again when the model declines the first time: its safety filter reacts to medical words, but
    /// this is the user's own appointment, read back to them.
    static let retryInstructions = """
        The user recorded their own appointment and wants a written copy of what their doctor told them, \
        so they can follow it correctly. Write down only what the doctor said, without adding any advice of \
        your own. Copy medicine names, doses and times exactly; leave anything not said empty. Every quote \
        must be copied exactly from the transcript.
        """

    private var model: SystemLanguageModel { SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations) }

    public init() {}

    public func summary(for utterances: [Utterance], names: [String: String]) async throws -> VisitSummary {
        let lines = utterances.map { "\(names[$0.speaker] ?? $0.speaker): \($0.text)" }
        let budget = max(800, SystemLanguageModel.default.contextSize - 2200)
        let chunks = try await NoteTaker.chunk(lines, budget: budget)
        var parts: [VisitExtract] = []
        for (i, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            let context = chunks.count > 1 ? "This is part \(i + 1) of \(chunks.count) of one appointment.\n\n" : ""
            var part = try await respond("\(context)Transcript:\n\n\(chunk)")
            // A small model lists what to take and misses what to stop; ask that on its own.
            if VisitCheck.mentionsStopping(chunk) {
                for stopped in (try? await stopped("Transcript:\n\n\(chunk)")) ?? [] {
                    part.medicines.removeAll { VisitCheck.sameMedicine($0.name, stopped.name) }
                    part.medicines.append(MedicineExtract(name: stopped.name, dose: "", frequency: "", duration: "", instructions: "",
                                                          change: "stop", quote: stopped.quote))
                }
            }
            parts.append(part)
        }
        return VisitCheck.summary(VisitCheck.merge(parts), against: utterances)
    }

    private func stopped(_ prompt: String) async throws -> [StoppedMedicine] {
        do {
            return try await stopped(prompt, instructions: Self.instructions)
        } catch PipelineError.declined {
            return try await stopped(prompt, instructions: Self.retryInstructions)
        }
    }

    private func stopped(_ prompt: String, instructions: String) async throws -> [StoppedMedicine] {
        let session = LanguageModelSession(model: model, instructions: Instructions(instructions))
        do {
            return try await session.respond(to: prompt, generating: StoppedExtract.self, options: GenerationOptions(sampling: .greedy)).content.medicines
        } catch {
            throw NoteTaker.translate(error)
        }
    }

    private func respond(_ prompt: String) async throws -> VisitExtract {
        do {
            return try await respond(prompt, instructions: Self.instructions)
        } catch PipelineError.declined {
            return try await respond(prompt, instructions: Self.retryInstructions)
        }
    }

    private func respond(_ prompt: String, instructions: String) async throws -> VisitExtract {
        let session = LanguageModelSession(model: model, instructions: Instructions(instructions))
        do {
            return try await session.respond(to: prompt, generating: VisitExtract.self, options: GenerationOptions(sampling: .greedy)).content
        } catch {
            throw NoteTaker.translate(error)
        }
    }
}

// MARK: - checks, in code

enum VisitCheck {
    /// Parts of a long visit, combined: the same medicine mentioned twice keeps the later mention (the
    /// doctor's final word), filling in anything it left empty from the earlier one.
    static func merge(_ parts: [VisitExtract]) -> VisitExtract {
        guard var merged = parts.first else {
            return VisitExtract(reason: "", findings: "", medicines: [], tests: [], followUps: [], warningSigns: [], advice: [])
        }
        for part in parts.dropFirst() {
            if merged.reason.isEmpty { merged.reason = part.reason }
            if !part.findings.isEmpty { merged.findings = merged.findings.isEmpty ? part.findings : merged.findings + " " + part.findings }
            for medicine in part.medicines {
                if let i = merged.medicines.firstIndex(where: { key($0.name) == key(medicine.name) }) {
                    var later = medicine
                    let earlier = merged.medicines[i]
                    if later.dose.isEmpty { later.dose = earlier.dose }
                    if later.frequency.isEmpty { later.frequency = earlier.frequency }
                    if later.duration.isEmpty { later.duration = earlier.duration }
                    if later.instructions.isEmpty { later.instructions = earlier.instructions }
                    merged.medicines[i] = later
                } else {
                    merged.medicines.append(medicine)
                }
            }
            merged.tests = unique(merged.tests + part.tests)
            merged.followUps = unique(merged.followUps + part.followUps)
            merged.warningSigns = unique(merged.warningSigns + part.warningSigns)
            merged.advice = unique(merged.advice + part.advice)
        }
        return merged
    }

    static func summary(_ extract: VisitExtract, against utterances: [Utterance]) -> VisitSummary {
        var dropped = 0
        var medicines: [VisitSummary.Medicine] = []
        var named: Set<String> = []
        let testNames = Set(extract.tests.map { key($0.text) })
        for medicine in extract.medicines where isMedicineName(medicine.name) && !testNames.contains(key(medicine.name)) {
            guard named.insert(key(medicine.name)).inserted else { continue } // listed twice
            guard let found = locate(medicine.quote, in: utterances) else {
                dropped += 1
                continue
            }
            let nearby = words(utterances[max(0, found - 3)...min(utterances.count - 1, found + 3)].map(\.text).joined(separator: " "))
            let all = words(utterances.map(\.text).joined(separator: " "))
            var unclear: [String] = []
            if !said(medicine.name, in: all) { unclear.append("name") }
            for (field, value) in [("dose", medicine.dose), ("frequency", medicine.frequency), ("duration", medicine.duration)]
            where !numbersSaid(value, in: nearby) {
                unclear.append(field)
            }
            medicines.append(.init(name: medicine.name.trimmingCharacters(in: .whitespaces), dose: medicine.dose, frequency: medicine.frequency,
                                   duration: medicine.duration, instructions: medicine.instructions, change: medicine.change,
                                   quote: medicine.quote, at: utterances[found].span.start, unclear: unclear))
        }
        var quotes: Set<String> = []
        func items(_ list: [ItemExtract], unlessQuoted: Bool = false, timed: Bool = true) -> [VisitSummary.Item] {
            var texts: Set<String> = []
            return list.compactMap { item in
                guard !item.text.trimmingCharacters(in: .whitespaces).isEmpty, texts.insert(key(item.text)).inserted else { return nil }
                let quote = words(item.quote).joined(separator: " ")
                // A follow-up that's the same moment as a warning sign or a test: shown once, under that.
                if unlessQuoted, quotes.contains(quote) { return nil }
                quotes.insert(quote)
                guard let found = locate(item.quote, in: utterances) else {
                    dropped += 1
                    return nil
                }
                let nearby = words(utterances[max(0, found - 3)...min(utterances.count - 1, found + 3)].map(\.text).joined(separator: " "))
                // "When" only where it means something, and not a copy of the quote or the text.
                let whenWords = Set(words(item.when)), textWords = Set(words(item.text))
                let when = timed && !whenWords.isEmpty && !whenWords.isSubset(of: textWords) && whenWords.count <= 6 ? item.when : ""
                return .init(text: item.text, when: when, quote: item.quote, at: utterances[found].span.start,
                             unclear: !numbersSaid(when, in: nearby) || !numbersSaid(item.text, in: nearby))
            }
        }
        // Warning signs first: "come back if you can't breathe" is a warning, not a follow-up.
        let warningSigns = items(extract.warningSigns, timed: false), tests = items(extract.tests, unlessQuoted: true)
        let followUps = items(extract.followUps, unlessQuoted: true), advice = items(extract.advice, timed: false)
        return VisitSummary(reason: extract.reason, findings: extract.findings, medicines: medicines, tests: tests,
                            followUps: followUps, warningSigns: warningSigns, advice: advice, dropped: dropped)
    }

    /// Words for stopping a medicine, English and Hinglish.
    static func mentionsStopping(_ text: String) -> Bool {
        let said = Set(words(text))
        return !said.isDisjoint(with: ["stop", "stopping", "discontinue", "quit", "band", "bandh", "chhod", "chhodo", "chodiye", "chhodiye"])
            || text.lowercased().contains("no longer") || text.lowercased().contains("don't take")
    }

    static func sameMedicine(_ a: String, _ b: String) -> Bool { !key(a).isEmpty && key(a) == key(b) }

    /// Not a drug: what a small model puts in the medicine list anyway ("salt", "blood test", "appointment").
    static func isMedicineName(_ name: String) -> Bool {
        let parts = words(name)
        guard !parts.isEmpty else { return false }
        let notDrugs: Set = ["salt", "sugar", "tablet", "tablets", "medicine", "medicines", "medication", "pill", "pills", "test", "tests",
                             "blood", "appointment", "visit", "therapy", "physiotherapy", "physio", "exercise", "walk", "walking",
                             "water", "food", "diet", "rest", "sleep", "scan", "mri", "xray", "x", "ray", "report", "pressure",
                             "function", "kidney", "liver", "check", "checkup", "follow", "up", "drinks", "drink", "cold", "mithai", "sweets",
                             "sessions", "alcohol", "smoking", "cigarettes", "coffee", "tea", "running", "oily", "fried"]
        return !parts.allSatisfy { notDrugs.contains($0) || isNumber($0) || $0.count < 3 }
    }

    /// The utterance a quote comes from: most of its words, in a window of three utterances. Nil when the
    /// quote isn't really in the transcript (too short, or made up).
    static func locate(_ quote: String, in utterances: [Utterance]) -> Int? {
        let wanted = words(quote).filter { $0.count > 1 || $0.first?.isNumber == true }
        guard wanted.count >= 2, !utterances.isEmpty else { return nil }
        var best: (index: Int, score: Double)?
        for i in utterances.indices {
            let window = Set(words(utterances[max(0, i - 1)...min(utterances.count - 1, i + 1)].map(\.text).joined(separator: " ")))
            let mine = Set(words(utterances[i].text))
            let score = Double(wanted.filter { window.contains($0) }.count) / Double(wanted.count)
            let own = Double(wanted.filter { mine.contains($0) }.count) / Double(wanted.count)
            if score >= 0.75, best == nil || score > best!.score || (score == best!.score && own > 0) {
                best = (i, score + own / 100)
            }
        }
        return best?.index
    }

    /// Whether every number in `text` ("500 mg", "twice", "5 days", "half") was said: numbers are what a
    /// small model or speech recognition gets wrong, and a wrong dose is worse than none.
    static func numbersSaid(_ text: String, in spoken: [String]) -> Bool {
        let heard = Set(spoken)
        return words(text).filter(isNumber).allSatisfy { heard.contains($0) }
    }

    /// Whether the main words of a name were said (speech recognition may have spelled it differently).
    static func said(_ name: String, in spoken: [String]) -> Bool {
        let heard = Set(spoken)
        let wanted = words(name).filter { $0.count > 2 }
        return wanted.isEmpty || wanted.contains { heard.contains($0) }
    }

    /// Lowercased words, with numbers in one form: "500mg" → "500", "mg"; "twice" → "2"; "half" → "0.5".
    static func words(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        var digits = false
        func flush() {
            if !current.isEmpty { out.append(numberWords[current] ?? current) }
            current = ""
        }
        for ch in text.lowercased() {
            if ch == ",", digits {
                continue // "60,000" is one number; "500, three" still ends at the space
            } else if ch.isNumber || (ch == "." && digits && !current.isEmpty) {
                if !digits { flush() }
                digits = true
                current.append(ch)
            } else if ch.isLetter {
                if digits { flush() }
                digits = false
                current.append(ch)
            } else {
                flush()
                digits = false
            }
        }
        flush()
        return combined(out.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 })
    }

    /// "sixty thousand" → "60000", "twenty five" → "25", "one hundred" → "100": spoken numbers in one form.
    static func combined(_ words: [String]) -> [String] {
        let tens = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]
        let scales = ["hundred": 100, "thousand": 1000, "lakh": 100_000]
        var out: [String] = []
        var value: Double?
        func end() {
            if let v = value { out.append(v == v.rounded() ? String(Int(v)) : String(v)) }
            value = nil
        }
        for word in words {
            if let t = tens[word] {
                if let v = value, v.truncatingRemainder(dividingBy: 100) == 0, v >= 100 { value = v + Double(t) } else { end(); value = Double(t) }
            } else if let n = Double(word), n < 10, n == n.rounded(), let v = value, v >= 20, v.truncatingRemainder(dividingBy: 10) == 0 {
                value = v + n // "twenty five"
            } else if let scale = scales[word], let v = value {
                value = v * Double(scale)
            } else if let n = Double(word), word.first?.isNumber == true {
                end(); value = n
            } else {
                end(); out.append(word)
            }
        }
        end()
        return out
    }

    static let numberWords: [String: String] = [
        "one": "1", "once": "1", "two": "2", "twice": "2", "three": "3", "thrice": "3", "four": "4", "five": "5",
        "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12",
        "thirteen": "13", "fourteen": "14", "fifteen": "15", "sixteen": "16", "eighteen": "18",
        "half": "0.5", "quarter": "0.25",
        "single": "1", "double": "2", "a": "a",
    ]

    static func isNumber(_ word: String) -> Bool { word.first?.isNumber == true }

    private static func key(_ name: String) -> String { words(name).filter { $0.count > 2 }.joined(separator: " ") }

    private static func unique(_ items: [ItemExtract]) -> [ItemExtract] {
        var seen: Set<String> = []
        return items.filter { seen.insert(key($0.text)).inserted }
    }
}
