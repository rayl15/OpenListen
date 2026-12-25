import Foundation
import Testing
import OpenListenAI
import OpenListenAgent
@testable import OpenListenConnectors
@testable import OpenListenMemory

@Suite struct MemoryStoreTests {
    @Test func searchesByStemAndRanksTitles() async throws {
        let store = try MemoryStore()
        let day: TimeInterval = 86_400
        try await store.save(Memory(kind: .conversation, title: "Offsite planning with Sam", text: "You and Sam picked Goa for the offsite.", occurredAt: .now.addingTimeInterval(-2 * day), sourceID: "c1", people: ["Sam"]))
        try await store.save(Memory(kind: .fact, text: "Sam's daughter starts school in June.", occurredAt: .now.addingTimeInterval(-40 * day), sourceID: "c0", people: ["Sam"]))
        try await store.save(Memory(kind: .todo, title: "Book flights", text: "Book flights for the offsite", sourceID: "c1"))

        let hits = try await store.search("what did Sam say about the offsites?")
        #expect(hits.first?.title == "Offsite planning with Sam")
        #expect(hits.count == 3)
        #expect(try await store.search("sam", kinds: [.fact]).count == 1)
        #expect(try await store.search("sam", since: .now.addingTimeInterval(-7 * day)).count == 1)
        #expect(try await store.search("\"; DROP TABLE memories; --").isEmpty)
    }

    @Test func forgettingAConversationForgetsWhatCameFromIt() async throws {
        let store = try MemoryStore()
        try await store.save(Memory(kind: .conversation, text: "lunch talk", sourceID: "c1"))
        try await store.save(Memory(kind: .todo, text: "call the dentist", sourceID: "c1"))
        try await store.save(Memory(kind: .note, text: "gate code 4412"))
        try await store.delete(sourceID: "c1")
        #expect(try await store.count() == 1)
        #expect(try await store.search("dentist").isEmpty)
    }

    @Test func savingAgainReplaces() async throws {
        let store = try MemoryStore()
        var memory = Memory(kind: .note, text: "parking on level 2")
        try await store.save(memory)
        memory.text = "parking on level 3"
        try await store.save(memory)
        #expect(try await store.count() == 1)
        #expect(try await store.search("level").first?.text == "parking on level 3")
    }

    @Test func persistsToDisk() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "openlisten-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let store = try MemoryStore(url: url)
            try await store.save(Memory(kind: .fact, text: "Allergic to peanuts"))
        }
        #expect(try await MemoryStore(url: url).search("peanut").count == 1)
    }

    @Test func memoryToolsSearchAndSave() async throws {
        let store = try MemoryStore()
        let tools = try await MemoryConnector(store: store).tools()
        let remember = try #require(tools.first { $0.spec.name == "remember" })
        let search = try #require(tools.first { $0.spec.name == "search_memory" })
        #expect(remember.risk == .local)
        _ = try await remember.run(["text": "The wifi password is hunter2", "kind": "fact"])
        #expect(try await search.run(["query": "wifi"]).contains("hunter2"))
        #expect(try await search.run(["query": "wifi", "kind": "note"]) == "Nothing found.")
    }
}

@Suite struct GmailTests {
    static func message(id: String) -> JSONValue {
        ["id": .string(id), "threadId": "t1", "snippet": "Lunch Friday?", "payload": [
            "mimeType": "multipart/alternative",
            "headers": [["name": "From", "value": "Priya <priya@example.com>"], ["name": "Subject", "value": "Lunch"],
                        ["name": "Message-ID", "value": "<m1@example.com>"], ["name": "Date", "value": "Tue, 22 Dec 2026"]],
            "parts": [["mimeType": "text/plain", "body": ["data": .string(GmailConnector.base64URLEncode(Data("Are you free for lunch on Friday?".utf8)))]]],
        ]]
    }

    @Test func draftsAThreadedReply() async throws {
        let session = MockURLProtocol.session { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
            switch (request.httpMethod ?? "", request.url?.path() ?? "") {
            case ("GET", "/gmail/v1/users/me/messages/m1"):
                return (200, [:], json(GmailTests.message(id: "m1")))
            case ("POST", "/gmail/v1/users/me/drafts"):
                let sent = body(of: request)
                #expect(sent["message"]?["threadId"]?.string == "t1")
                let raw = try #require(sent["message"]?["raw"]?.string.flatMap(GmailConnector.base64URLDecode))
                #expect(raw.contains("To: Priya <priya@example.com>\r\n"))
                #expect(raw.contains("Subject: Re: Lunch\r\n"))
                #expect(raw.contains("In-Reply-To: <m1@example.com>\r\n"))
                #expect(raw.hasSuffix("\r\n\r\nFriday works!\r\nSee you."))
                return (200, [:], json(["id": "d9"]))
            default:
                Issue.record("unexpected \(request.httpMethod ?? "") \(request.url?.absoluteString ?? "")")
                return (404, [:], Data())
            }
        }
        let gmail = GmailConnector(tokens: StaticToken("tok"), http: HTTPClient(session: session))
        let tools = try await gmail.tools()
        let draft = try #require(tools.first { $0.spec.name == "gmail_draft_reply" })
        #expect(draft.risk == .write)
        #expect(tools.first { $0.spec.name == "gmail_send_draft" }?.risk == .send)
        #expect(tools.first { $0.spec.name == "gmail_search" }?.risk == .read)

        let preview = await draft.preview(["id": "m1", "body": "Friday works!\nSee you."])
        #expect(preview.title == "Save a reply to Priya <priya@example.com> as a draft")
        #expect(preview.detail.hasSuffix("Friday works!\nSee you."))
        #expect(try await draft.run(["id": "m1", "body": "Friday works!\nSee you."]).contains("draft_id d9"))
    }

    @Test func readsTheLatestEmailInFull() async throws {
        let session = MockURLProtocol.session { request in
            switch request.url?.path() ?? "" {
            case "/gmail/v1/users/me/messages":
                let url = request.url?.absoluteString ?? ""
                #expect(url.contains("maxResults=1"))
                let found: JSONValue = url.contains("q=from:nobody") ? ["resultSizeEstimate": 0] : ["messages": [["id": "m1"]]]
                return (200, [:], json(found))
            case "/gmail/v1/users/me/messages/m1":
                return (200, [:], json(GmailTests.message(id: "m1")))
            default:
                Issue.record("unexpected \(request.url?.absoluteString ?? "")")
                return (404, [:], Data())
            }
        }
        let gmail = GmailConnector(tokens: StaticToken("tok"), http: HTTPClient(session: session))
        let latest = try #require(try await gmail.tools().first { $0.spec.name == "gmail_latest" })
        let newest = try await latest.run([:])
        #expect(newest.hasPrefix("The user's most recent email:"))
        #expect(newest.contains("Subject: Lunch"))
        #expect(newest.contains("Are you free for lunch on Friday?"))
        let fallback = try await latest.run(["query": "from:nobody"])
        #expect(fallback.hasPrefix("No email matches \"from:nobody\""))
        #expect(fallback.contains("Subject: Lunch"))
    }

    @Test func readsThePlainTextPart() throws {
        let message = GmailConnector.message(from: Self.message(id: "m1"))
        #expect(message.body == "Are you free for lunch on Friday?")
        #expect(GmailConnector.replySubject("RE: Lunch") == "RE: Lunch")
        #expect(GmailConnector.encodeHeader("Café") == "=?UTF-8?B?Q2Fmw6k=?=")
    }
}

@Suite struct MCPTests {
    @Test func listsAndCallsToolsOverJSONAndEventStreams() async throws {
        let session = MockURLProtocol.session { request in
            let message = body(of: request)
            let id = message["id"] ?? .null
            switch message["method"]?.string {
            case "initialize":
                return (200, ["Content-Type": "application/json", "Mcp-Session-Id": "s1"],
                        json(["jsonrpc": "2.0", "id": id, "result": ["protocolVersion": "2025-06-18", "capabilities": [:]]]))
            case "notifications/initialized":
                #expect(request.value(forHTTPHeaderField: "Mcp-Session-Id") == "s1")
                return (202, [:], Data())
            case "tools/list":
                return (200, ["Content-Type": "application/json"], json(["jsonrpc": "2.0", "id": id, "result": ["tools": [
                    ["name": "search_issues", "description": "Find issues", "inputSchema": Schema.object(["q": Schema.string("query")]), "annotations": ["readOnlyHint": true]],
                    ["name": "create_issue", "description": "Create an issue", "inputSchema": Schema.object([:])],
                ]]]))
            case "tools/call":
                #expect(message["params"]?["name"]?.string == "search_issues")
                let event = "event: message\ndata: " + JSONValue.object(["jsonrpc": "2.0", "id": id, "result": ["content": [["type": "text", "text": "2 open issues"]]]]).jsonString + "\n\n"
                return (200, ["Content-Type": "text/event-stream"], Data(event.utf8))
            default:
                return (400, [:], Data())
            }
        }
        let connector = MCPConnector(displayName: "Linear", endpoint: URL(string: "https://mcp.example.com/mcp")!, http: HTTPClient(session: session))
        let tools = try await connector.tools()
        #expect(tools.map(\.spec.name) == ["linear_search_issues", "linear_create_issue"])
        #expect(tools.map(\.risk) == [.read, .write])
        #expect(try await tools[0].run(["q": "bug"]) == "2 open issues")
    }
}
