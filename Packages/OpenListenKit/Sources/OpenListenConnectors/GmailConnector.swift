import Foundation
import OpenListenAgent
import OpenListenAI

/// Gmail through Google's REST API: search, read, draft a reply, send a draft. Drafting and sending
/// both wait for your yes; the preview shows the exact email. Needs an OAuth token with the
/// `gmail.modify` scope (or `gmail.readonly` + `gmail.compose`).
public struct GmailConnector: Connector {
    public var tokens: any AccessTokenProvider
    /// How much of an email's body the model sees. Small on-device models need it short.
    public var bodyLimit: Int
    var http: HTTPClient
    var baseURL: URL

    public var id: String { "gmail" }
    public var displayName: String { "Gmail" }
    public var summary: String { "Reads and drafts email in your Google account. Sends only after you confirm." }

    public init(tokens: any AccessTokenProvider, bodyLimit: Int = 4_000, http: HTTPClient = HTTPClient(),
                baseURL: URL = URL(string: "https://gmail.googleapis.com/gmail/v1/users/me")!) {
        self.tokens = tokens
        self.bodyLimit = bodyLimit
        self.http = http
        self.baseURL = baseURL
    }

    public func tools() async throws -> [any AgentTool] {
        let api = self
        // One email, in full, in one step: what "my last email" means, and easy for a small model.
        let latest = ClosureTool(
            ToolSpec(
                name: "gmail_latest",
                description: "Read the user's most recent email in full: sender, date, subject and text. Use for \"my last email\" or \"my latest email\". Leave query empty unless the user named a sender or topic.",
                parameters: Schema.object([
                    "query": Schema.string("Only a sender or words the user actually said, as from:<their name> or plain words. Empty otherwise."),
                ], required: [])
            )
        ) { arguments in
            try await api.latest(arguments["query"]?.string ?? "")
        }
        let search = ClosureTool(
            ToolSpec(
                name: "gmail_search",
                description: "List several emails in the user's Gmail inbox, newest first, with sender, subject and a preview. For one email (\"my last email\") use gmail_latest instead. To filter, use Gmail syntax with only names or words the user said, e.g. from:<their name> or subject:<words> is:unread.",
                parameters: Schema.object([
                    "query": Schema.string("Optional Gmail search. Empty for the newest emails."),
                    "max": Schema.integer("How many to return, 1 to 10 (default 5)"),
                ], required: [])
            )
        ) { arguments in
            try await api.search(arguments["query"]?.string ?? "", max: min(10, max(1, arguments["max"]?.int ?? 5)))
        }
        let read = ClosureTool(
            ToolSpec(
                name: "gmail_read",
                description: "Read one email in full, by the id gmail_search returned.",
                parameters: Schema.object(["id": Schema.string("Message id")], required: ["id"])
            )
        ) { arguments in
            try await api.read(try arguments.required("id")).text(limit: api.bodyLimit)
        }
        let draft = ClosureTool(
            ToolSpec(
                name: "gmail_draft_reply",
                description: "Write a reply to an email and save it as a Gmail draft (not sent). The user sees it first.",
                parameters: Schema.object([
                    "id": Schema.string("Id of the message being replied to"),
                    "body": Schema.string("The reply text, plain, in the user's voice, without a subject line"),
                ], required: ["id", "body"])
            ),
            risk: .write,
            preview: { arguments in
                let original = try? await api.read(arguments["id"]?.string ?? "")
                let to = original?.from ?? "the sender"
                return ActionPreview(
                    toolName: "gmail_draft_reply",
                    title: "Save a reply to \(to) as a draft",
                    detail: "To: \(to)\nSubject: \(Self.replySubject(original?.subject ?? ""))\n\n\(arguments["body"]?.string ?? "")",
                    risk: .write,
                    arguments: arguments
                )
            }
        ) { arguments in
            try await api.draftReply(to: try arguments.required("id"), body: try arguments.required("body"))
        }
        let send = ClosureTool(
            ToolSpec(
                name: "gmail_send_draft",
                description: "Send a draft that gmail_draft_reply created. Only when the user asked to send.",
                parameters: Schema.object(["draft_id": Schema.string("Draft id")], required: ["draft_id"])
            ),
            risk: .send,
            preview: { arguments in
                ActionPreview(toolName: "gmail_send_draft", title: "Send this email now",
                              detail: (try? await api.describeDraft(arguments["draft_id"]?.string ?? "")) ?? "Draft \(arguments["draft_id"]?.string ?? "")",
                              risk: .send, arguments: arguments)
            }
        ) { arguments in
            try await api.send(draft: try arguments.required("draft_id"))
        }
        return [latest, search, read, draft, send]
    }

    // MARK: API

    struct Message: Sendable {
        var id: String
        var threadID: String
        var from: String
        var to: String
        var subject: String
        var date: String
        var messageID: String
        var references: String
        var snippet: String
        var body: String

        func text(limit: Int) -> String {
            let body = GmailConnector.withoutQuotes(body)
            let cut = body.count > limit ? body.prefix(limit) + "\n[…cut]" : Substring(body)
            return "id: \(id)\nFrom: \(from)\nTo: \(to)\nDate: \(date)\nSubject: \(subject)\n\n\(cut)"
        }
    }

    private func call(_ path: String, method: String = "GET", query: [URLQueryItem] = [], json: JSONValue? = nil) async throws -> JSONValue {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        let token = try await tokens.accessToken()
        return try await http.send(url, method: method, headers: ["Authorization": "Bearer \(token)"], json: json).0
    }

    func search(_ query: String, max: Int) async throws -> String {
        let cleaned = Self.cleanQuery(query)
        var ids = try await messageIDs(cleaned, max: max)
        var heading = ""
        if ids.isEmpty {
            guard cleaned != "in:inbox" else { return "The inbox is empty." }
            // Small models over-filter ("newer_than:1d"). Show the newest instead of a dead end.
            ids = try await messageIDs("in:inbox", max: max)
            if ids.isEmpty { return "The inbox is empty." }
            heading = "No emails match \"\(cleaned)\". The newest emails in the inbox instead:\n"
        }
        var lines: [String] = []
        for id in ids {
            let message = try await metadata(id)
            lines.append("- id \(message.id) | \(message.date) | from \(message.from) | \(message.subject) | \(message.snippet.prefix(160))")
        }
        return heading + lines.joined(separator: "\n")
    }

    func latest(_ query: String) async throws -> String {
        let cleaned = Self.cleanQuery(query)
        var id = try await messageIDs(cleaned, max: 1).first
        var heading = cleaned == "in:inbox" ? "The user's most recent email:" : "The most recent email matching \"\(cleaned)\":"
        if id == nil, cleaned != "in:inbox" {
            id = try await messageIDs("in:inbox", max: 1).first
            heading = "No email matches \"\(cleaned)\". The most recent email in the inbox instead:"
        }
        guard let id else { return "The inbox is empty." }
        return heading + "\n" + (try await read(id)).text(limit: bodyLimit)
    }

    func messageIDs(_ query: String, max: Int) async throws -> [String] {
        let list = try await call("messages", query: [.init(name: "q", value: query), .init(name: "maxResults", value: String(max))])
        return (list["messages"]?.array ?? []).compactMap { $0["id"]?.string }
    }

    func metadata(_ id: String) async throws -> Message {
        let json = try await call("messages/\(id)", query: [
            .init(name: "format", value: "metadata"),
            .init(name: "metadataHeaders", value: "From"), .init(name: "metadataHeaders", value: "Subject"),
            .init(name: "metadataHeaders", value: "Date"),
        ])
        return Self.message(from: json)
    }

    func read(_ id: String) async throws -> Message {
        Self.message(from: try await call("messages/\(id)", query: [.init(name: "format", value: "full")]))
    }

    func draftReply(to id: String, body: String) async throws -> String {
        let original = try await read(id)
        let raw = Self.mime(to: Self.replyAddress(original), subject: Self.replySubject(original.subject), body: body,
                            inReplyTo: original.messageID, references: original.references)
        let json = try await call("drafts", method: "POST", json: ["message": ["raw": .string(raw), "threadId": .string(original.threadID)]])
        guard let draftID = json["id"]?.string else { throw ToolError("Gmail didn't return a draft id.") }
        return "Draft saved (draft_id \(draftID)). It hasn't been sent."
    }

    /// People named `name` the user has emailed or heard from recently, most frequent first: for a promise
    /// to "send Priya the tickets", Priya's address. Headers only.
    public func contacts(named name: String) async throws -> [PromiseEmail.Contact] {
        let query = PromiseEmail.tokens(name).filter { $0.count > 1 }.prefix(2).joined(separator: " ")
        guard !query.isEmpty else { return [] }
        let ids = try await messageIDs("from:(\(query)) OR to:(\(query)) newer_than:2y", max: 15)
        var headers: [String] = []
        for id in ids {
            let json = try await call("messages/\(id)", query: [
                .init(name: "format", value: "metadata"),
                .init(name: "metadataHeaders", value: "From"), .init(name: "metadataHeaders", value: "To"),
                .init(name: "metadataHeaders", value: "Cc"),
            ])
            for header in json["payload"]?["headers"]?.array ?? [] {
                if let value = header["value"]?.string { headers.append(value) }
            }
        }
        let own = try? await emailAddress()
        return PromiseEmail.contacts(named: name, in: headers, excluding: own)
    }

    /// A new email saved as a draft, not sent. Returns the draft id.
    public func createDraft(to: String, subject: String, body: String) async throws -> String {
        let raw = Self.mime(to: to, subject: subject, body: body, inReplyTo: "", references: "")
        let json = try await call("drafts", method: "POST", json: ["message": ["raw": .string(raw)]])
        guard let id = json["id"]?.string else { throw ToolError("Gmail didn't return a draft id.") }
        return id
    }

    func describeDraft(_ id: String) async throws -> String {
        let json = try await call("drafts/\(id)", query: [.init(name: "format", value: "full")])
        let message = Self.message(from: json["message"] ?? .null)
        return "To: \(message.to)\nSubject: \(message.subject)\n\n\(message.body)"
    }

    func send(draft id: String) async throws -> String {
        let json = try await call("drafts/send", method: "POST", json: ["id": .string(id)])
        return "Sent (message id \(json["id"]?.string ?? "unknown"))."
    }

    /// The signed-in address, for the settings screen.
    public func emailAddress() async throws -> String {
        try await call("profile")["emailAddress"]?.string ?? "unknown"
    }

    // MARK: parsing and MIME

    /// Repairs what small models write: placeholder senders ("from:user", "from:me", "from:sender") match
    /// nothing, and an empty query means the inbox, newest first.
    static func cleanQuery(_ query: String) -> String {
        let placeholders: Set<String> = ["user", "me", "sender", "someone", "anyone", "xyz", "the_user", "name"]
        let kept = query.split(separator: " ").filter { term in
            let lower = term.lowercased()
            if lower.contains("<") || lower.contains(">") { return false } // a copied placeholder: from:<their name>
            for prefix in ["from:", "to:"] where lower.hasPrefix(prefix) {
                let who = lower.dropFirst(prefix.count).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if who.isEmpty || placeholders.contains(who) { return false }
            }
            return true
        }
        // "my last email" names no email: words like these alone mean the newest.
        let filler: Set<String> = ["my", "the", "a", "last", "latest", "newest", "recent", "most", "email", "emails",
                                   "mail", "mails", "message", "messages", "inbox", "gmail", "in", "of", "new"]
        let cleaned = kept.filter { !filler.contains($0.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
            .joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "in:inbox" : cleaned
    }

    /// Drops the quoted thread below a reply ("On … wrote:" and "> " lines): the model only needs the new part.
    static func withoutQuotes(_ body: String) -> String {
        var kept: [Substring] = []
        for line in body.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(">") { continue }
            if trimmed.hasPrefix("On "), trimmed.hasSuffix("wrote:") { break }
            if trimmed.hasPrefix("-----Original Message-----") { break }
            kept.append(line)
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func message(from json: JSONValue) -> Message {
        let headers = json["payload"]?["headers"]?.array ?? []
        func header(_ name: String) -> String {
            headers.first { $0["name"]?.string?.caseInsensitiveCompare(name) == .orderedSame }?["value"]?.string ?? ""
        }
        return Message(
            id: json["id"]?.string ?? "",
            threadID: json["threadId"]?.string ?? "",
            from: header("From"), to: header("To"), subject: header("Subject"), date: header("Date"),
            messageID: header("Message-ID"), references: header("References"),
            snippet: json["snippet"]?.string ?? "",
            body: plainText(json["payload"] ?? .null) ?? json["snippet"]?.string ?? ""
        )
    }

    /// The text/plain part, depth first; falls back to text/html with the tags stripped.
    static func plainText(_ part: JSONValue) -> String? {
        func find(_ part: JSONValue, _ type: String) -> String? {
            if part["mimeType"]?.string == type, let data = part["body"]?["data"]?.string, let text = base64URLDecode(data) {
                return text
            }
            for child in part["parts"]?.array ?? [] { if let text = find(child, type) { return text } }
            return nil
        }
        if let text = find(part, "text/plain") { return text }
        if let html = find(part, "text/html") {
            return html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        }
        return nil
    }

    static func replySubject(_ subject: String) -> String {
        subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)"
    }

    static func replyAddress(_ message: Message) -> String { message.from }

    static func mime(to: String, subject: String, body: String, inReplyTo: String, references: String) -> String {
        var headers = [
            "To: \(to)",
            "Subject: \(encodeHeader(subject))",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: 8bit",
        ]
        if !inReplyTo.isEmpty {
            headers.append("In-Reply-To: \(inReplyTo)")
            headers.append("References: \(references.isEmpty ? inReplyTo : "\(references) \(inReplyTo)")")
        }
        let raw = headers.joined(separator: "\r\n") + "\r\n\r\n" + body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
        return base64URLEncode(Data(raw.utf8))
    }

    /// RFC 2047 for non-ASCII subjects.
    static func encodeHeader(_ text: String) -> String {
        text.allSatisfy(\.isASCII) ? text : "=?UTF-8?B?\(Data(text.utf8).base64EncodedString())?="
    }

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ text: String) -> String? {
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64).map { String(decoding: $0, as: UTF8.self) }
    }
}
