import Foundation
import OpenListenAgent
import OpenListenAI
@testable import OpenListenConnectors
@testable import OpenListenLocal
import Testing

// Runs a downloaded model for real through the agent and the actual Gmail tools, against a made-up
// inbox. MLX needs its Metal shaders, which `swift test` doesn't build, so run it with xcodebuild:
//
//   TEST_RUNNER_OPENLISTEN_MLX_MODEL=/path/to/LFM3-1.7B-MLX-4bit \
//   xcodebuild test -scheme OpenListenKit-Package -destination platform=macOS -only-testing:OpenListenLocalTests

private let modelDirectory = ProcessInfo.processInfo.environment["OPENLISTEN_MLX_MODEL"].map { URL(fileURLWithPath: $0) }

@Suite(.serialized, .enabled(if: modelDirectory != nil))
struct LocalModelAgentTests {
    // The app gives LFM3 emails up to 12,000 characters.
    let gmail = GmailConnector(tokens: FixedToken(), bodyLimit: 12_000, http: HTTPClient(session: FakeGmail.session()))
    let memory = ClosureTool(ToolSpec(
        name: "search_memory", description: "Search what the user said in past conversations.",
        parameters: Schema.object(["query": Schema.string("Words to look for")], required: ["query"])
    )) { _ in "Nothing found." }

    func agent(_ confirmations: Approvals) async throws -> Agent {
        Agent(provider: MLXProvider(model: .lfm3, directory: modelDirectory), tools: try await gmail.tools() + [memory], confirmations: confirmations)
    }

    func report(_ name: String, _ result: AgentResult, started: Date) {
        print("[\(name)] prompt up to ~\(result.promptTokens) tokens, \(result.droppedExchanges) exchanges left out, \(result.shortenedResults) results shortened")
        let steps = result.events.compactMap { event -> String? in
            if case let .usedTool(name, arguments, _) = event { return "\(name) \(arguments.jsonString)" }
            if case let .toolFailed(name, error) = event { return "\(name) failed: \(error)" }
            return nil
        }
        print("[\(name)] \(String(format: "%.1f", Date.now.timeIntervalSince(started))) s | steps: \(steps) | answer: \(result.answer)")
    }

    @Test func summarisesTheLatestEmail() async throws {
        let started = Date.now
        let result = try await agent(Approvals()).run("find my last email and summarise it for me. Also tell me if I need to take any action")
        report("latest", result, started: started)
        #expect(result.events.contains { if case .usedTool("gmail_latest", _, _) = $0 { true } else { false } })
        #expect(result.answer.localizedCaseInsensitiveContains("Thomas Cook") || result.answer.localizedCaseInsensitiveContains("holiday"))
        #expect(!result.answer.contains("{"))
        #expect(!result.answer.localizedCaseInsensitiveContains("OTP")) // only the latest email
    }

    @Test func draftsAReplyForApproval() async throws {
        let approvals = Approvals()
        let started = Date.now
        let result = try await agent(approvals).run("check my last email from Priya and draft a reply saying I can join on Friday")
        report("draft", result, started: started)
        let preview = try #require(approvals.shown.first)
        #expect(preview.toolName == "gmail_draft_reply")
        #expect(preview.detail.contains("Priya"))
        #expect(preview.detail.localizedCaseInsensitiveContains("friday"))
        #expect(!approvals.shown.contains { $0.toolName == "gmail_send_draft" })
    }

    /// A long email with the one thing to do near its end, after a long chat: the larger window at work.
    @Test func findsTheActionInALongEmailAfterALongChat() async throws {
        var history: [ChatMessage] = []
        for day in 1...10 {
            history.append(.user("what did we decide in the design review on day \(day)?"))
            history.append(.assistant("On day \(day) the team agreed to keep the onboarding flow short and revisit the pricing page. " + FakeGmail.filler(3)))
        }
        let started = Date.now
        let result = try await agent(Approvals()).run("find the offsite email from Arjun and tell me if I need to do anything", history: history)
        report("long", result, started: started)
        #expect(result.events.contains { if case let .usedTool(name, _, _) = $0 { name == "gmail_read" || name == "gmail_latest" } else { false } })
        #expect(result.answer.localizedCaseInsensitiveContains("hotel") || result.answer.contains("28"))
    }

    @Test func listsEmailsFromASender() async throws {
        let started = Date.now
        let result = try await agent(Approvals()).run("do I have any emails from the bank?")
        report("search", result, started: started)
        #expect(result.events.contains { if case let .usedTool(name, _, _) = $0 { name.hasPrefix("gmail_") } else { false } })
        #expect(result.answer.localizedCaseInsensitiveContains("OTP") || result.answer.localizedCaseInsensitiveContains("BOB"))
    }
}

struct FixedToken: AccessTokenProvider {
    func accessToken() async throws -> String { "token" }
}

final class Approvals: ConfirmationHandler, @unchecked Sendable {
    private let lock = NSLock()
    private var previews: [ActionPreview] = []
    var shown: [ActionPreview] { lock.withLock { previews } }

    func confirm(_ preview: ActionPreview) async -> ConfirmationDecision {
        lock.withLock { previews.append(preview) }
        return .approve
    }
}

/// A tiny Gmail API: three emails, newest first, search by sender, drafts.
final class FakeGmail: URLProtocol, @unchecked Sendable {
    static let emails: [(id: String, from: String, subject: String, date: String, body: String)] = [
        ("m1", "Thomas Cook <offers@thomascook.in>", "Merry Christmas from Thomas Cook", "Thu, 25 Dec 2026 09:10",
         "Wishing you a joyful Christmas! Book any 2027 holiday by 31 December and get 20% off. Use code XMAS20."),
        ("m2", "Priya Nair <priya@example.com>", "Team lunch next week?", "Wed, 24 Dec 2026 18:02",
         "Hi! We're planning a team lunch next week. Can you make it on Friday or Saturday? Let me know by Monday."),
        ("m3", "Bank of Baroda Card <alerts@bobcard.co.in>", "OTP for your transaction", "Wed, 24 Dec 2026 11:45",
         "Your one-time password for the INR 5,062.35 transaction is 482913. Do not share it with anyone."),
        ("m4", "Arjun Mehta <arjun@example.com>", "Offsite plan: agenda, travel and rooms", "Tue, 23 Dec 2026 16:20",
         "Hi all, here is everything about the January offsite in Goa. " + filler(28)
            + " One thing I need from each of you: reply by 28 December to say whether you need a hotel room,"
            + " otherwise I can't hold one for you. " + filler(2) + " Thanks, Arjun"),
    ]

    /// Paragraphs of plausible agenda text, about 400 characters each.
    static func filler(_ paragraphs: Int) -> String {
        let topics = ["the product roadmap", "customer interviews", "the hiring plan", "the Q1 budget", "support tooling",
                      "the mobile release", "pricing experiments", "the partner programme"]
        return (0..<paragraphs).map { i in
            let topic = topics[i % topics.count]
            return "Session \(i + 1) covers \(topic). We'll start with a short recap of where things stand, then split into"
                + " small groups to list what worked, what didn't and what we should stop doing. Each group presents for ten"
                + " minutes and we keep a shared list of decisions and owners. Lunch is on the terrace if the weather holds,"
                + " otherwise in the main hall. Slides are optional; a one-page note is better."
        }.joined(separator: " ")
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeGmail.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let path = url.path()
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var body: Any = ["error": "not found"]
        var status = 200
        if path.hasSuffix("/messages") {
            let q = (query.first(where: { $0.name == "q" })?.value ?? "").lowercased()
            let max = Int(query.first(where: { $0.name == "maxResults" })?.value ?? "") ?? 10
            let words = q.split(separator: " ").map { $0.replacingOccurrences(of: "from:", with: "") }.filter { $0 != "in:inbox" }
            let hits = Self.emails.filter { email in
                words.allSatisfy { email.from.lowercased().contains($0) || email.subject.lowercased().contains($0) || email.body.lowercased().contains($0) }
            }
            body = ["messages": hits.prefix(max).map { ["id": $0.id, "threadId": "t" + $0.id] }]
        } else if let email = Self.emails.first(where: { path.hasSuffix("/messages/\($0.id)") }) {
            body = [
                "id": email.id, "threadId": "t" + email.id, "snippet": String(email.body.prefix(100)),
                "payload": [
                    "mimeType": "text/plain",
                    "headers": [["name": "From", "value": email.from], ["name": "Subject", "value": email.subject],
                                ["name": "Date", "value": email.date], ["name": "To", "value": "me@example.com"],
                                ["name": "Message-ID", "value": "<\(email.id)@example.com>"]],
                    "body": ["data": GmailConnector.base64URLEncode(Data(email.body.utf8))],
                ],
            ]
        } else if path.hasSuffix("/drafts") {
            body = ["id": "d1", "message": ["id": "m9"]]
        } else {
            status = 404
        }
        let data = try! JSONSerialization.data(withJSONObject: body)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
