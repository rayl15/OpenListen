import Foundation
import FoundationModels

/// Something to do that came out of a conversation: a promise the wearer made, a request they accepted,
/// a note to self, or something someone else agreed to do for them ("waiting on").
public struct Commitment: Sendable, Codable, Hashable {
    public enum Kind: String, Sendable, Codable, Hashable {
        case myPromise, requestToMe, noteToSelf, theirPromise
    }

    public var kind: Kind
    /// A short imperative: what to do.
    public var task: String
    /// Words copied from the transcript, checked to be there.
    public var quote: String
    /// Which utterance the quote is in.
    public var line: Int
    /// Who said the quote ("Me", a name, "Speaker 2").
    public var speaker: String
    /// When, in the speaker's words ("by Friday"), or empty.
    public var timePhrase: String
    /// `timePhrase` resolved against the conversation's start. Nil when nothing was said or it's unclear.
    public var due: Date?
    /// The time of day was said, not just the day.
    public var dueHasTime: Bool
    /// The model's one-line reason it's real.
    public var reason: String
    /// Found by rules because the model couldn't read the language; less certain.
    public var fromRules: Bool
    /// Firm: the words and the model agree. Otherwise a suggestion to check, never a notification.
    public var firm: Bool

    public var owner: TaskOwner { kind == .theirPromise ? .someoneElse : .me }

    public init(kind: Kind, task: String, quote: String, line: Int, speaker: String, timePhrase: String,
                due: Date? = nil, dueHasTime: Bool = false, reason: String = "", fromRules: Bool = false, firm: Bool = true) {
        self.kind = kind
        self.task = task
        self.quote = quote
        self.line = line
        self.speaker = speaker
        self.timePhrase = timePhrase
        self.due = due
        self.dueHasTime = dueHasTime
        self.reason = reason
        self.fromRules = fromRules
        self.firm = firm
    }
}

/// Finds commitments in a transcript, in the steps the research found work for small models
/// (docs/research/second-brain/README.md):
/// 1. code picks the turns that could hold one: a promise ("I'll", "kar dunga"), a reminder to self, or a
///    request the other person accepted in the next turn or two. Everything else never reaches the model;
/// 2. code decides whose it is from who said it, never the model;
/// 3. the model judges one candidate at a time, seeing three turns before and two after (the window
///    that worked best in the research), writing its reason before its verdict, and names the task;
/// 4. code resolves "by Friday" to a date.
/// Apple's on-device model only; nothing leaves the phone.
public struct CommitmentExtractor: Sendable {
    public struct Line: Sendable, Hashable {
        public var speaker: String
        public var text: String
        public init(speaker: String, text: String) {
            self.speaker = speaker
            self.text = text
        }

        var isMe: Bool { speaker == "Me" }
    }

    /// Each step's decisions, for the evaluation runner.
    public var trace: (@Sendable (String) -> Void)?

    public init(trace: (@Sendable (String) -> Void)? = nil) {
        self.trace = trace
    }

    private var model: SystemLanguageModel { SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations) }

    /// `start`: when the conversation began, for "tomorrow" and "by Friday".
    public func commitments(in lines: [Line], start: Date, calendar: Calendar = .current) async throws -> [Commitment] {
        // Nobody talked with the wearer: TV, a podcast, people nearby. Nothing here is theirs to do.
        guard lines.contains(where: \.isMe) else { return [] }
        var found: [Commitment] = []
        for candidate in Self.candidates(in: lines) {
            try Task.checkCancellation()
            if var item = try await judge(candidate, in: lines) {
                // The same task twice in one conversation ("you're on the release notes" … "I'll have
                // the release notes ready"): keep the first, which is where it was agreed.
                if let same = found.firstIndex(where: { $0.owner == item.owner && Self.similar($0.task, item.task) >= 0.6 }) {
                    // Keep the one that says when, or the firmer one.
                    if (found[same].timePhrase.isEmpty && !item.timePhrase.isEmpty) || (!found[same].firm && item.firm) { found[same] = item }
                    continue
                }
                if let resolved = DueDate.resolve(item.timePhrase, from: start, calendar: calendar) {
                    item.due = resolved.date
                    item.dueHasTime = resolved.hasTime
                }
                found.append(item)
            }
        }
        return found
    }

    // MARK: 1–2. candidates, in code

    struct Candidate: Equatable {
        var line: Int
        var kind: Commitment.Kind
        /// For a request: the line that accepted it.
        var acceptedAt: Int?
    }

    static func candidates(in lines: [Line]) -> [Candidate] {
        var found: [Candidate] = []
        for (i, line) in lines.enumerated() {
            let text = line.text
            if line.isMe, matches(selfReminder, text) {
                found.append(Candidate(line: i, kind: .noteToSelf))
            } else if matches(firstPersonFuture, text), !matches(hypothetical, text) {
                // "Sure, I'll do it" right after a request is the acceptance; the request is the task.
                if line.isMe, let request = requestBefore(i, in: lines) {
                    if !found.contains(where: { $0.line == request }) { found.append(Candidate(line: request, kind: .requestToMe, acceptedAt: i)) }
                } else {
                    found.append(Candidate(line: i, kind: line.isMe ? .myPromise : .theirPromise))
                }
            } else if let accepted = acceptance(after: i, in: lines), matches(requestCue, text) || startsWithVerb(text) {
                // A request accepted in the next turn or two. Me accepting: Me's to-do. Someone else
                // accepting Me's request: waiting on them.
                // Accepted with a promise of its own ("Fine, I'll get her at seven"): that line is the item.
                guard accepted.byWord, line.isMe != lines[accepted.line].isMe else { continue }
                let kind: Commitment.Kind = lines[accepted.line].isMe ? .requestToMe : .theirPromise
                if !found.contains(where: { $0.line == i }) { found.append(Candidate(line: i, kind: kind, acceptedAt: accepted.line)) }
            }
        }
        return found
    }

    /// The other side's request in the turn or two before a promise.
    private static func requestBefore(_ i: Int, in lines: [Line]) -> Int? {
        guard let j = lines[..<i].lastIndex(where: { $0.isMe != lines[i].isMe }), i - j <= 2 else { return nil }
        // Only when Me's reply leans on the request ("sure, I'll do it"); "I'll send you the deck by
        // Friday" says it all and is Me's own promise.
        guard matches(requestCue, lines[j].text), matches(anaphoric, lines[i].text) else { return nil }
        return j
    }

    /// The next turn or two from the other side, if it agrees ("okay", "theek hai", "I'll…").
    private static func acceptance(after i: Int, in lines: [Line]) -> (line: Int, byWord: Bool)? {
        let speaker = lines[i].speaker
        for j in (i + 1)..<min(lines.count, i + 3) where lines[j].speaker != speaker {
            if matches(firstPersonFuture, lines[j].text) { return (j, false) }
            if matches(acceptanceWord, lines[j].text) { return (j, true) }
            return nil
        }
        return nil
    }

    private static func startsWithVerb(_ text: String) -> Bool {
        matches(imperative, text)
    }

    static let firstPersonFuture = try! NSRegularExpression(pattern: #"\b(i'?ll|i will|i'?m going to|i am going to|i'?m gonna|let me|i can do|we'?ll|will do|on it|i'?m on it|i promise|consider it done|leave it (with|to) me|count me in|count on me|(is|are) mine|i'?ll make sure|\w+(unga|ungi|oonga|oongi)|\w+ (deta|deti|leta|leti) (hoon|hu|hun)|ho jayega|ho jaega|i'?m (calling|sending|doing|booking|taking|picking|dropping|paying|bringing|getting|fixing)\b[^.?!]*\b(tomorrow|tonight|today|first thing|this evening|monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b"#, options: .caseInsensitive)
    static let selfReminder = try! NSRegularExpression(pattern: #"\b(remind me|remember to|don'?t (let me )?forget|i (need|have|must|got) to|i gotta|note to self|yaad dila|(has|have|needs|need) to (be |go )?\w+[^.?!]*\b(by|before|tonight|tomorrow|today))\b"#, options: .caseInsensitive)
    static let requestCue = try! NSRegularExpression(pattern: #"\b(can you|could you|would you|will you|can u|please|pls|you need to|you have to|you should|you must|make sure|i need\b|(has|have|needs|need) to be\b|i want you to|i'?d like you to|send me|kar (do|dena|dijiye|lena)|\w+ (dena|dijiye|lena|aana))\b"#, options: .caseInsensitive)
    static let anaphoric = try! NSRegularExpression(pattern: #"(\b(do|did|handle|manage|check) (it|that|this)\b|\b(will do|on it|i'?ll do|kar dunga|kar dungi|ho jayega)\b|^\W*(sure|ok(ay)?|yes|yeah|haan|theek hai|fine)\W+i'?ll \w+( it| that)?\W*$)"#, options: .caseInsensitive)
    static let acceptanceWord = try! NSRegularExpression(pattern: #"^\W*(sure|ok(ay)?|alright|all right|yes|yeah|yep|fine|done|will do|no problem|of course|definitely|got it|no worries|for sure|sounds good|consider it done|leave it (with|to) me|count me in|haan|ha|theek hai|thik hai|ji|pakka|zaroor|chalo)\b"#, options: .caseInsensitive)
    static let imperative = try! NSRegularExpression(pattern: #"^\W*(\w+ (ji|bhai|doctor|sir|madam)\W+)?(get|send|book|call|bring|buy|pay|transfer|sign|check|fix|email|message|tell|ask|pick|drop|share|submit|fill|order|keep|come|go|take|finish|review|reply|write|update|remember)\b"#, options: .caseInsensitive)
    static let hypothetical = try! NSRegularExpression(pattern: #"\b(if (i|we) ever|if only|one day|someday|some day|would be nice|i wish)\b"#, options: .caseInsensitive)

    /// "Remind me to renew the insurance", "I'll call you back tomorrow": a promise or reminder by Me
    /// with a real action after it, not "I'll see" or "I'll figure something out".
    static let plainPromise = try! NSRegularExpression(pattern: #"\b(remind me to|don'?t (let me )?forget to|i'?ll|i will|i'?m going to)\s+(also\s+|just\s+|definitely\s+)?(come |go )?(call|send|book|pay|bring|buy|pick|drop|email|message|share|submit|fix|push|finish|review|check|get|order|renew|transfer|sign|text|reply|write|update|ask|tell|return|look into)\b"#, options: .caseInsensitive)

    /// The same, from anyone.
    static let actionPromise = try! NSRegularExpression(pattern: #"\b(i'?ll|i will|i'?m going to)\s+(also\s+|just\s+|definitely\s+)?(come |go )?(call|send|book|pay|bring|buy|pick|drop|email|message|share|submit|fix|push|finish|review|check|get|order|renew|transfer|sign|text|reply|write|update|ask|tell|return|look into|put|file|reattempt|deliver|keep)\b"#, options: .caseInsensitive)

    static func unmistakable(_ line: Line) -> Bool {
        line.isMe && matches(plainPromise, line.text)
    }

    static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    // MARK: 3. the model's judgment

    @Generable
    struct Judgment {
        @Guide(description: "One short sentence: what the lines show about the marked line")
        var reason: String
        @Guide(description: "Where it stands")
        var status: Status
        @Guide(description: "What has to be done, as a short instruction starting with a verb, naming the other person if there is one. Empty if nothing.")
        var task: String
        @Guide(description: "When it should be done, copied from the lines, or empty if nobody said")
        var when: String
    }

    @Generable
    enum Status: String {
        case willBeDone
        case noTaskInTheMarkedLine
        case alreadyDone
        case turnedDown
        case onlyAnIdeaOrMaybe
        case onlyAQuestion
        case jokeOrSarcasm
        case reportedAboutSomeoneElse
        case adviceFromTVOrAPodcast
        case notATask
    }

    private static let instructions = """
        You read a few lines of a transcript from a microphone the user wears. "Me" is the user; other \
        speakers are named or numbered. Speech recognition makes mistakes, and some lines mix Hindi and \
        English. The line marked with >> may contain a task: something a speaker committed to doing, or \
        a request that was accepted. Judge only the marked line; the others are context. Decide whether \
        the marked line holds a real task that is still to be done later.
        """

    private func judge(_ candidate: Candidate, in lines: [Line]) async throws -> Commitment? {
        let i = candidate.line
        let range = max(0, i - 3)..<min(lines.count, max(i, candidate.acceptedAt ?? i) + 3)
        let text = range.map { "\($0 == i ? ">> " : "")\(lines[$0].speaker): \(lines[$0].text)" }.joined(separator: "\n")
        let judgment: Judgment
        do {
            judgment = try await respond(Self.instructions, "Lines:\n\n\(text)\n\nMarked line: \(lines[i].speaker): \(lines[i].text)", generating: Judgment.self)
        } catch let error as PipelineError {
            // Apple's model refuses some languages, and some topics (health, money). Rules alone keep the
            // clear promises, as suggestions.
            switch error {
            case .notesUnavailable, .declined: break
            default: throw error
            }
            trace?("[\(i)] \(candidate.kind.rawValue): model refused (\(error.localizedDescription))")
            // Without the model, only a clear promise in Hindi or English counts ("bhej dunga"), or a reminder.
            guard candidate.acceptedAt == nil || Self.matches(Self.firstPersonFuture, lines[i].text) || Self.matches(Self.requestCue, lines[i].text) else { return nil }
            return Commitment(kind: candidate.kind, task: lines[i].text, quote: lines[i].text, line: i, speaker: lines[i].speaker,
                              timePhrase: DueDate.phrase(in: lines[i].text) ?? "", fromRules: true, firm: false)
        }
        trace?("[\(i)] \(candidate.kind.rawValue) \(lines[i].speaker): \(lines[i].text.prefix(70)) → \(judgment.status.rawValue): \(judgment.task) (\(judgment.reason))")
        var task = judgment.task.replacingOccurrences(of: #"^\s*[\w.' ]{1,20}:\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        // Addressed to the wearer: "file your return", not "file the user's return".
        for (from, to) in [("the user's", "your"), ("The user's", "Your"), ("Me's", "your"), ("the user", "you"), ("The user", "You")] {
            task = task.replacingOccurrences(of: from, with: to)
        }
        // A task that shares no words with its line (or the line that accepted it) describes another line.
        let source = lines[i].text + " " + (candidate.acceptedAt.map { lines[$0].text } ?? "")
        var offTarget = false
        if !task.isEmpty, Self.similar(task, source) == 0 {
            task = lines[i].text
            offTarget = true
        }
        let when = judgment.when.trimmingCharacters(in: .whitespacesAndNewlines)
        let phrase = when.isEmpty ? (DueDate.phrase(in: lines[i].text) ?? "") : when
        if judgment.status == .willBeDone, !task.isEmpty {
            // Firm needs more than the model's yes: an accepted request, a real action, or a when.
            // "I'll take one" and "I'll try it" stay suggestions.
            let firm = !offTarget && (candidate.acceptedAt != nil || Self.matches(Self.actionPromise, lines[i].text))
                || !offTarget && DueDate.resolve(phrase, from: .now) != nil && DueDate.phrase(in: lines[i].text) != nil
            return Commitment(kind: candidate.kind, task: task, quote: lines[i].text, line: i, speaker: lines[i].speaker,
                              timePhrase: phrase, reason: judgment.reason, firm: firm)
        }
        // The model is unreliable at saying "no" to plain promises ("I'll come pick it up Wednesday
        // evening" came back as "no task"). When the words are unmistakable, keep it as a suggestion to
        // check. Its other doubts (an idea, a joke, turned down, second-hand, advice, a question) stand.
        let unsure: Set<Status> = [.noTaskInTheMarkedLine, .alreadyDone, .notATask]
        guard unsure.contains(judgment.status), Self.unmistakable(lines[i]) else { return nil }
        return Commitment(kind: candidate.kind, task: task.isEmpty ? lines[i].text : task, quote: lines[i].text, line: i,
                          speaker: lines[i].speaker, timePhrase: phrase, reason: judgment.reason, firm: false)
    }

    // MARK: helpers

    static func sameItem(_ a: Commitment, _ b: Commitment) -> Bool {
        a.line == b.line || normalized(a.quote) == normalized(b.quote) || normalized(a.task) == normalized(b.task)
    }

    /// Shared content words over the shorter side's.
    public static func similar(_ a: String, _ b: String) -> Double {
        let stop: Set = ["the", "a", "an", "to", "and", "of", "for", "me", "my", "your", "by", "on", "in", "with", "will", "it"]
        let x = Set(normalized(a).split(separator: " ").map(String.init)).subtracting(stop)
        let y = Set(normalized(b).split(separator: " ").map(String.init)).subtracting(stop)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(min(x.count, y.count))
    }

    static func normalized(_ text: String) -> String {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    /// The quote is in the line, ignoring case and punctuation; or most of its words are, in order of
    /// appearance not required (the model sometimes drops a word).
    static func contains(_ line: String, _ quote: String) -> Bool {
        let haystack = normalized(line), needle = normalized(quote)
        guard !needle.isEmpty else { return false }
        if haystack.contains(needle) { return true }
        let words = Set(haystack.split(separator: " "))
        let quoted = needle.split(separator: " ")
        let present = quoted.filter { words.contains($0) }.count
        return quoted.count >= 3 && Double(present) / Double(quoted.count) >= 0.8
    }

    private func respond<T: Generable>(_ instructions: String, _ prompt: String, generating type: T.Type) async throws -> T {
        let session = LanguageModelSession(model: model, instructions: Instructions(instructions))
        do {
            return try await session.respond(to: prompt, generating: type, options: GenerationOptions(sampling: .greedy)).content
        } catch {
            throw NoteTaker.translate(error)
        }
    }
}
