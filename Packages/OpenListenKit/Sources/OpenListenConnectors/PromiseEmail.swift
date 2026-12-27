import Foundation
import OpenListenAI

// Promises that write themselves: "I'll send Priya the tickets" becomes a Gmail draft to Priya, written
// from what was said. Saved as a draft only; the user attaches anything and sends it from Gmail.
//
// Code decides what a small model is bad at: which promises are emails, who it's to, their address, and
// whether the draft added a time, date or amount nobody said.

public enum PromiseEmail {
    // MARK: which promises are emails

    /// "Send Priya the tickets", "email Sam the deck", "share the link with Ana", "slides bhej dunga".
    /// Not "send money", "call Sam", "text Ana" or "WhatsApp him": those aren't emails.
    public static func looksLikeEmail(_ task: String) -> Bool {
        let words = Set(tokens(task))
        let verbs: Set = ["send", "email", "mail", "share", "forward", "bhej", "bhejna", "bhejo", "bhejdo", "bhejunga", "bhejdunga",
                          "dunga", "e-mail"]
        guard !words.isDisjoint(with: verbs) || task.lowercased().contains("send over") else { return false }
        let notEmail: Set = ["money", "payment", "pay", "paid", "rupees", "rs", "dollars", "cash", "upi", "gpay", "paytm", "venmo",
                             "text", "sms", "whatsapp", "message", "call", "ring", "courier", "post", "parcel", "package", "car",
                             "driver", "cab", "flowers", "gift"]
        if !words.isDisjoint(with: notEmail) { return false }
        // "bhej" or "dunga" alone are too loose: they need something to send.
        if words.isDisjoint(with: ["send", "email", "mail", "share", "forward", "e-mail"]) {
            return !words.isDisjoint(with: Set(attachables.keys))
        }
        return true
    }

    /// Things people send by email that need attaching: the draft says "[attach the tickets]".
    static let attachables: [String: String] = [
        "deck": "the deck", "slides": "the slides", "presentation": "the presentation", "ppt": "the slides",
        "tickets": "the tickets", "ticket": "the ticket", "invoice": "the invoice", "receipt": "the receipt",
        "report": "the report", "doc": "the document", "document": "the document", "file": "the file", "files": "the files",
        "pdf": "the PDF", "photos": "the photos", "pictures": "the pictures", "pics": "the photos", "resume": "the resume",
        "cv": "the CV", "contract": "the contract", "proposal": "the proposal", "spreadsheet": "the spreadsheet",
        "sheet": "the sheet", "notes": "the notes", "draft": "the draft", "quote": "the quote", "estimate": "the estimate",
        "itinerary": "the itinerary", "agreement": "the agreement", "form": "the form", "statement": "the statement",
        "screenshot": "the screenshot", "screenshots": "the screenshots", "recording": "the recording", "video": "the video",
    ]

    /// "[attach the tickets]" when the promise is a file to send; nil for "email Sam about Friday".
    public static func attachment(in task: String) -> String? {
        let words = tokens(task)
        return words.lazy.compactMap { attachables[$0] }.first
    }

    /// "the link" or "link": something to paste in, not attach.
    public static func needsLink(_ task: String) -> Bool { tokens(task).contains { ["link", "links", "url"].contains($0) } }

    // MARK: who it's to

    /// The person a promise is for: a known name in the task ("Send Priya the tickets"), else the one other
    /// person in the conversation. Nil when it can't tell: the user types it.
    public static func recipient(task: String, names: [String]) -> String? {
        let said = Set(tokens(task))
        let people = names.filter { !$0.isEmpty && $0.lowercased() != "me" && !$0.lowercased().hasPrefix("speaker") }
        if let named = people.first(where: { name in tokens(name).first.map { said.contains($0) } ?? false }) { return named }
        // A capitalised word after "send"/"email" that isn't a thing: "Send Ravi the notes".
        let original = task.split { !$0.isLetter && $0 != "'" }.map(String.init)
        for (i, word) in original.enumerated() where i > 0 {
            let before = original[i - 1].lowercased()
            if ["send", "email", "mail", "forward", "to", "with"].contains(before), let first = word.first, first.isUppercase,
               attachables[word.lowercased()] == nil, !["The", "A", "An", "Me", "Him", "Her", "Them", "It", "I"].contains(word) {
                return word
            }
        }
        return people.count == 1 ? people[0] : nil
    }

    // MARK: their address

    public struct Contact: Hashable, Sendable {
        public var name: String
        public var address: String
        /// How many recent emails they're on: more is likelier the right one.
        public var count: Int
        public var formatted: String { name.isEmpty ? address : "\(name) <\(address)>" }
    }

    /// People in these headers ("Priya Nair <priya@x.com>, Sam <sam@y.com>") whose name or address
    /// matches `name`, most frequent first. Skips the user's own address and no-reply senders.
    public static func contacts(named name: String, in headers: [String], excluding own: String?) -> [Contact] {
        let wanted = tokens(name).filter { $0.count > 1 }
        guard let first = wanted.first else { return [] }
        var found: [String: Contact] = [:]
        for header in headers {
            for (display, address) in parseAddresses(header) {
                let lower = address.lowercased()
                if lower == own?.lowercased() { continue }
                let mailbox = lower.split(separator: "@").first.map(String.init) ?? lower
                if ["noreply", "no-reply", "donotreply", "notification", "mailer", "newsletter", "support", "info"].contains(where: mailbox.contains) { continue }
                let displayWords = tokens(display)
                let mailboxWords = mailbox.split { !$0.isLetter }.map(String.init)
                let matches = displayWords.contains(first) || mailboxWords.contains(first) || mailbox.hasPrefix(first)
                // A surname, when given, must match too.
                let surnameOK = wanted.count < 2 || displayWords.contains(wanted[1]) || mailbox.contains(wanted[1])
                guard matches, surnameOK else { continue }
                var contact = found[lower] ?? Contact(name: display, address: address, count: 0)
                contact.count += 1
                if contact.name.isEmpty { contact.name = display }
                found[lower] = contact
            }
        }
        return found.values.sorted { ($0.count, $1.address) > ($1.count, $0.address) }
    }

    /// "A <a@x.com>, b@y.com, \"Last, First\" <c@z.com>" → [(name, address)].
    static func parseAddresses(_ header: String) -> [(String, String)] {
        var parts: [String] = []
        var current = "", quoted = false, angle = false
        for ch in header {
            if ch == "\"" { quoted.toggle() }
            if ch == "<" { angle = true }
            if ch == ">" { angle = false }
            if ch == ",", !quoted, !angle {
                parts.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        parts.append(current)
        return parts.compactMap { part in
            let part = part.trimmingCharacters(in: .whitespaces)
            if let open = part.lastIndex(of: "<"), let close = part.lastIndex(of: ">"), open < close {
                let address = String(part[part.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
                let name = part[..<open].trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\"")))
                return address.contains("@") ? (name, address) : nil
            }
            return part.contains("@") ? ("", part) : nil
        }
    }

    // MARK: checking the draft

    /// Times, dates, amounts and numbers in the draft that weren't in what was said: "by 5 pm", "on
    /// Friday", "$200". Shown to the user as "Check this"; the draft isn't saved with them unseen.
    public static func unsaid(in draft: String, source: String) -> [String] {
        let said = Set(tokens(source))
        let saidNumbers = Set(tokens(source).filter { $0.first?.isNumber == true })
        let days: Set = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "tomorrow", "tonight", "today",
                         "morning", "evening", "afternoon", "weekend", "week", "month", "eod"]
        var out: [String] = []
        for word in tokens(draft) {
            if word.first?.isNumber == true, !saidNumbers.contains(word) { out.append(word) }
            if days.contains(word), !said.contains(word) {
                // "kal" is tomorrow, "aaj" today, "raat" tonight.
                let hindi = ["tomorrow": "kal", "today": "aaj", "tonight": "raat"][word]
                if hindi.map({ !said.contains($0) }) ?? true { out.append(word) }
            }
        }
        return Array(NSOrderedSet(array: out)) as? [String] ?? out
    }

    static func tokens(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "-" }.map(String.init)
    }
}

/// Writes the email for a promise. Apple's on-device model by default: the conversation stays on the phone.
public struct PromiseDrafter: Sendable {
    public var writer: any LanguageModelProvider

    public init(writer: any LanguageModelProvider) {
        self.writer = writer
    }

    public struct Draft: Equatable, Sendable {
        public var subject: String
        public var body: String
        /// Times, dates or numbers in it that weren't said.
        public var unsaid: [String]
    }

    /// - Parameters:
    ///   - task: the promise, "Send Priya the tickets".
    ///   - quote: the words it came from.
    ///   - context: a few lines around the quote, "Name: text".
    ///   - to: how the recipient is shown, "Priya Nair <priya@x.com>" or "Priya".
    public func draft(task: String, quote: String, context: String, to: String) async throws -> Draft {
        let first = GmailRecipes.displayName(to).split(separator: " ").first.map(String.init) ?? ""
        let thing = PromiseEmail.attachment(in: task) ?? (PromiseEmail.needsLink(task) ? "the link" : nil)
        // What kind of email it is, decided here: a small model told "if it's a file" says so for every one.
        let kind = thing.map {
            "The user is sending \($0), which will be attached. Say, as promised, here is \($0), in one full sentence, adding what it's for only if the conversation says. Then one short friendly line."
        } ?? "The user promised to write about this. In two full sentences, say what the conversation says about it, in the user's voice. Don't say anything is attached."
        let response = try await writer.respond(to: ChatRequest(messages: [
            .system(Self.instructions),
            .user("""
                The promise: \(task)
                The words: "\(quote)"
                The conversation around it:
                \(context)

                \(kind)
                Write the email to \(first.isEmpty ? "them" : first), in English.
                """),
        ], temperature: 0.3, maxTokens: 300))
        var text = GmailRecipes.plain(response.text)
        var subject = ""
        if let line = text.split(separator: "\n", maxSplits: 1).first, line.lowercased().hasPrefix("subject:") {
            subject = line.dropFirst("subject:".count).trimmingCharacters(in: .whitespaces)
            text = String(text.dropFirst(line.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        text = GmailRecipes.withoutGreeting(GmailRecipes.withoutSubject(text))
        if subject.isEmpty { subject = Self.subject(for: task) }
        // The placeholder is ours, so it's always there and always the same.
        var placeholder: String?
        if let thing = PromiseEmail.attachment(in: task), !text.lowercased().contains("[attach") {
            placeholder = "[attach \(thing)]"
        } else if PromiseEmail.needsLink(task), !text.lowercased().contains("[paste") {
            placeholder = "[paste the link]"
        }
        if let placeholder { text = Self.inserting(placeholder, beforeClosingOf: text) }
        let greeting = GmailRecipes.greeting(for: to.contains("<") ? to : "\(to) <x@x>")
        let body = greeting + "\n\n" + text
        let unsaid = PromiseEmail.unsaid(in: subject + " " + text, source: "\(task) \(quote) \(context)")
        return Draft(subject: subject, body: body, unsaid: unsaid)
    }

    /// The placeholder goes above "Thanks" or "Best", where the link or file would sit.
    static func inserting(_ line: String, beforeClosingOf text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        let closings = ["thanks", "thank you", "best", "cheers", "regards", "best regards", "warm regards", "talk soon", "see you"]
        if let last = lines.last?.trimmingCharacters(in: .whitespaces).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",.!")),
           closings.contains(last), lines.count > 1 {
            let closing = lines.removeLast()
            while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
            // "Thanks." then "Best": one closing is enough.
            if let before = lines.last?.trimmingCharacters(in: .whitespaces).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",.!")),
               closings.contains(before), lines.count > 1 {
                lines.removeLast()
                while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
            }
            return (lines + ["", line, "", closing]).joined(separator: "\n")
        }
        return (lines + ["", line]).joined(separator: "\n")
    }

    /// "Send Priya the tickets" → "The tickets".
    static func subject(for task: String) -> String {
        if let thing = PromiseEmail.attachment(in: task) { return thing.prefix(1).uppercased() + thing.dropFirst() }
        return "Following up"
    }

    static let instructions = """
        You write a short email the user promised to send, in their voice, from what was said. Always in English, \
        even when the conversation is in Hindi or Hinglish. No greeting (it's added separately). Start with \
        "Subject: " and a short subject, then a blank line, then the email in full sentences ending with a full \
        stop, then a short closing such as "Thanks" or "Best", without a name. Don't describe what a file \
        contains. Use only what was said: never add times, dates, amounts, places or promises nobody mentioned. \
        In the conversation, "Me" is the user and the other person is who the email is to: write as the user, \
        to them, and never repeat their words as if the user said them (if they said "Wednesday is bad for me", \
        write "You said Wednesday doesn't work for you"). Plain text, no markdown.
        """
}
