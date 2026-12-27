import Foundation
import Testing
import OpenListenAI
@testable import OpenListenAgent
@testable import OpenListenConnectors

@Suite struct IntentRouterTests {
    @Test func mapsTheModelsChoice() {
        #expect(AppleIntentRouter.intent("summarise_email", sender: "", saying: "") == .summariseEmail(from: nil))
        #expect(AppleIntentRouter.intent("summarise_email", sender: "Priya", saying: "") == .summariseEmail(from: "Priya"))
        #expect(AppleIntentRouter.intent("draft_reply", sender: "Priya", saying: "I can join on Friday") == .draftReply(to: "Priya", saying: "I can join on Friday"))
        #expect(AppleIntentRouter.intent("draft_reply", sender: "Priya", saying: " ") == .other) // nothing to say: ask the agent
        #expect(AppleIntentRouter.intent("other", sender: "Priya", saying: "") == .other)
        #expect(AppleIntentRouter.intent("something", sender: "", saying: "") == .other)
        #expect(AppleIntentRouter.intent("find_emails", sender: "the bank", saying: "", topic: "", command: "any emails from the bank?")
                == .findEmails(from: "the bank", about: nil, question: "any emails from the bank?"))
        #expect(AppleIntentRouter.intent("find_emails", sender: "", saying: "", topic: "fish oil refund", command: "q")
                == .findEmails(from: nil, about: "fish oil refund", question: "q"))
        #expect(AppleIntentRouter.intent("find_emails", sender: "Priya", saying: "", topic: "Priya", command: "anything from Priya?")
                == .findEmails(from: "Priya", about: nil, question: "anything from Priya?")) // the topic was just the sender again
        #expect(AppleIntentRouter.intent("find_emails", sender: "", saying: "", topic: "emails", command: "q") == .other) // nothing to search for
    }

    @Test(arguments: ["", "me", "Unknown", "the sender", "N/A", "my email", "from: ", "someone."])
    func dropsPlaceholderSenders(_ sender: String) {
        #expect(AppleIntentRouter.cleanSender(sender) == nil)
    }

    @Test func findsANameTheModelMissed() {
        #expect(AppleIntentRouter.namedPerson(in: "reply to Priya saying I can join on Friday") == "Priya")
        #expect(AppleIntentRouter.namedPerson(in: "my last email from Thomas Cook please") == "Thomas Cook")
        #expect(AppleIntentRouter.namedPerson(in: "reply to the bank") == nil)
        #expect(AppleIntentRouter.namedPerson(in: "what's my last email") == nil)
    }

    @Test func dropsASenderTheUserNeverSaid() {
        #expect(AppleIntentRouter.intent("draft_reply", sender: "Priya", saying: "thanks", command: "respond to the last email and say thanks")
                == .draftReply(to: nil, saying: "thanks"))
        #expect(AppleIntentRouter.intent("summarise_email", sender: "the bank", saying: "", command: "anything from my bank?") == .summariseEmail(from: "the bank"))
        #expect(AppleIntentRouter.said("Thomas Cook", in: "what did thomas cook send me"))
        #expect(!AppleIntentRouter.said("Priya", in: "reply to the last email"))
    }

    @Test func leavesConversationQuestionsToMemory() {
        #expect(AppleIntentRouter.intent("summarise_email", sender: "Sam", saying: "", command: "what did Sam say about the tickets yesterday") == .other)
        #expect(AppleIntentRouter.intent("summarise_email", sender: "Sam", saying: "", command: "what did Sam say in his last email")
                == .summariseEmail(from: "Sam"))
        #expect(AppleIntentRouter.intent("draft_reply", sender: "Priya", saying: "I'll be late", command: "tell Priya I'll be late")
                == .draftReply(to: "Priya", saying: "I'll be late")) // replies aren't affected
    }

    @Test func keepsRealSenders() {
        #expect(AppleIntentRouter.cleanSender("from:Priya") == "Priya")
        #expect(AppleIntentRouter.cleanSender(" Thomas Cook ") == "Thomas Cook")
        #expect(AppleIntentRouter.cleanSender("a very long name that is not a name") == nil)
    }
}

@Suite struct GmailRecipeTests {
    /// A one-email inbox (Priya, lunch). Searches for anyone else find nothing. Records drafts.
    final class Inbox: @unchecked Sendable {
        let lock = NSLock()
        var queries: [String] = []
        var drafts: [String] = []

        func session() -> URLSession {
            MockURLProtocol.session { request in
                let url = request.url?.absoluteString ?? ""
                switch (request.httpMethod ?? "", request.url?.path() ?? "") {
                case ("GET", "/gmail/v1/users/me/messages"):
                    let q = URLComponents(string: url)?.queryItems?.first { $0.name == "q" }?.value ?? ""
                    self.lock.withLock { self.queries.append(q) }
                    let hit = q == "in:inbox" || q.lowercased().contains("priya")
                    return (200, [:], json(hit ? ["messages": [["id": "m1"]]] : ["resultSizeEstimate": 0]))
                case ("GET", "/gmail/v1/users/me/messages/m1"):
                    return (200, [:], json(GmailTests.message(id: "m1")))
                case ("POST", "/gmail/v1/users/me/drafts"):
                    let raw = body(of: request)["message"]?["raw"]?.string.flatMap(GmailConnector.base64URLDecode) ?? ""
                    self.lock.withLock { self.drafts.append(raw) }
                    return (200, [:], json(["id": "d1"]))
                default:
                    Issue.record("unexpected \(request.httpMethod ?? "") \(url)")
                    return (404, [:], Data())
                }
            }
        }
    }

    func recipes(_ inbox: Inbox, writes: [String], decision: ConfirmationDecision = .approve) -> (GmailRecipes, ScriptedProvider, RecordingConfirmations) {
        let writer = ScriptedProvider(writes.map { .assistant($0) })
        let confirmations = RecordingConfirmations(decision)
        let gmail = GmailConnector(tokens: StaticToken("tok"), http: HTTPClient(session: inbox.session()))
        return (GmailRecipes(gmail: gmail, writer: writer, confirmations: confirmations), writer, confirmations)
    }

    @Test func summarisesTheLatestEmail() async throws {
        let inbox = Inbox()
        let (recipes, writer, _) = recipes(inbox, writes: ["**Priya** asks if you're free for lunch on Friday. Reply to let her know."])
        let result = try #require(try await recipes.run(.summariseEmail(from: nil)))
        #expect(result.answer == "Priya asks if you're free for lunch on Friday. Reply to let her know.") // markdown gone
        #expect(inbox.queries == ["in:inbox"])
        let asked = try #require(writer.requests.first)
        #expect(asked.tools.isEmpty)
        #expect(asked.messages.last?.content.contains("Are you free for lunch on Friday?") == true)
    }

    @Test func saysWhenTheSenderIsntThere() async throws {
        let inbox = Inbox()
        let (recipes, _, _) = recipes(inbox, writes: ["Priya asks about lunch."])
        let result = try #require(try await recipes.run(.summariseEmail(from: "Sam")))
        #expect(inbox.queries == ["from:Sam", "in:inbox"])
        #expect(result.answer.hasPrefix("I couldn't find an email from Sam. Your latest one instead: Priya asks about lunch."))
    }

    @Test func draftsAReplyAfterApproval() async throws {
        let inbox = Inbox()
        let (recipes, writer, confirmations) = recipes(inbox, writes: ["Subject: Re: Lunch\nHi Sam,\n\nFriday works for me.\n\nSee you then!"])
        let result = try #require(try await recipes.run(.draftReply(to: "Priya", saying: "Friday works")))
        #expect(inbox.queries == ["from:Priya"])
        #expect(writer.requests.first?.messages.last?.content.contains("What the user wants to say: Friday works") == true)
        let preview = try #require(confirmations.shown.first)
        #expect(preview.toolName == "gmail_draft_reply")
        #expect(preview.detail.hasSuffix("Hi Priya,\n\nFriday works for me.\n\nSee you then!")) // our greeting, not the model's
        #expect(inbox.drafts.count == 1)
        #expect(result.answer == "Saved a draft reply to Priya in Gmail. It hasn't been sent.")
    }

    @Test func savesNothingWhenDeclined() async throws {
        let inbox = Inbox()
        let (recipes, _, _) = recipes(inbox, writes: ["Hi Priya, Friday works."], decision: .reject(reason: nil))
        let result = try #require(try await recipes.run(.draftReply(to: "Priya", saying: "Friday works")))
        #expect(inbox.drafts.isEmpty)
        #expect(result.answer == "OK, I didn't save the reply to Priya.")
    }

    @Test func neverRepliesToTheWrongPerson() async throws {
        let inbox = Inbox()
        let (recipes, writer, confirmations) = recipes(inbox, writes: [])
        let result = try #require(try await recipes.run(.draftReply(to: "Sam", saying: "yes")))
        #expect(result.answer == "I couldn't find an email from Sam, so I didn't draft anything.")
        #expect(writer.requests.isEmpty)
        #expect(confirmations.shown.isEmpty)
        #expect(inbox.drafts.isEmpty)
    }

    @Test func findsEmailsAndAnswersFromTheList() async throws {
        let inbox = Inbox()
        let (recipes, writer, _) = recipes(inbox, writes: ["Yes, Priya emailed you about lunch on Friday."])
        let result = try #require(try await recipes.run(.findEmails(from: "Priya", about: "lunch", question: "any emails from Priya about lunch?")))
        #expect(inbox.queries == ["from:Priya lunch"])
        #expect(result.answer == "Yes, Priya emailed you about lunch on Friday.")
        let asked = try #require(writer.requests.first)
        #expect(asked.tools.isEmpty) // the writer gets no tools
        #expect(asked.messages.last?.content.contains("The user asked: any emails from Priya about lunch?") == true)
        #expect(asked.messages.last?.content.contains("from Priya") == true)
    }

    @Test func saysWhenNothingMatchesWithoutAskingTheModel() async throws {
        let inbox = Inbox()
        let (recipes, writer, _) = recipes(inbox, writes: [])
        let result = try #require(try await recipes.run(.findEmails(from: "the bank", about: nil, question: "any emails from the bank?")))
        #expect(inbox.queries == ["from:\"the bank\"", "bank"]) // the sender, then its words anywhere
        #expect(result.answer == "I couldn't find any emails from or about the bank.")
        #expect(writer.requests.isEmpty)
    }

    @Test func searchesTheWordsWhenTheSenderFindsNothing() async throws {
        let inbox = Inbox()
        let (recipes, _, _) = recipes(inbox, writes: [])
        let result = try #require(try await recipes.run(.findEmails(from: "my flight booking", about: nil, question: "find the email about my flight booking")))
        #expect(inbox.queries == ["from:\"my flight booking\"", "flight booking"])
        #expect(result.answer == "I couldn't find any emails from or about my flight booking.")
    }

    @Test func buildsTheSearchInCode() {
        #expect(GmailRecipes.findQuery(from: nil, about: nil) == "in:inbox")
        #expect(GmailRecipes.findQuery(from: "Thomas Cook", about: "refund") == "from:\"Thomas Cook\" refund")
        #expect(GmailRecipes.findQuery(from: nil, about: "the \"fish oil\" order") == "the fish oil order") // quotes can't change the search
    }

    @Test func greetsPeopleByNameAndShopsPlainly() {
        #expect(GmailRecipes.greeting(for: "Priya Nair <priya@example.com>") == "Hi Priya,")
        #expect(GmailRecipes.greeting(for: "PRIYA NAIR <priya@example.com>") == "Hi Priya,")
        #expect(GmailRecipes.greeting(for: "Best Buy Year-End Sale <BestBuy@email.bestbuy.com>") == "Hi,")
        #expect(GmailRecipes.greeting(for: "Thomas Cook <offers@thomascook.in>") == "Hi,")
        #expect(GmailRecipes.greeting(for: "Apollo 24|7 <updates@updates.apollo247.com>") == "Hi,")
        #expect(GmailRecipes.greeting(for: "priya@example.com") == "Hi,")
        #expect(GmailRecipes.withoutGreeting("Hi Sam,\n\nThanks!") == "Thanks!")
        #expect(GmailRecipes.withoutGreeting("Hiking on Friday works.") == "Hiking on Friday works.")
    }

    @Test func leavesOtherCommandsToTheAgent() async throws {
        let (recipes, _, _) = recipes(Inbox(), writes: [])
        #expect(try await recipes.run(.other) == nil)
    }

    @Test func assistantUsesTheRecipeFirst() async throws {
        let agentModel = ScriptedProvider([.assistant("from the agent")])
        var assistant = Assistant(router: ModelRouter(providers: [agentModel]), tools: [], confirmations: RecordingConfirmations(.approve))
        assistant.recipe = { command in command.contains("last email") ? AgentResult(answer: "from the recipe", events: []) : nil }
        #expect(try await assistant.handle("OK Vision, what's my last email?", from: .app).answer == "from the recipe")
        #expect(agentModel.requests.isEmpty)
        #expect(try await assistant.handle("what's on tomorrow?", from: .app).answer == "from the agent")
    }
}

/// Apple's real model sorting real spoken commands. Opt in: OPENLISTEN_APPLE_MODEL=1 swift test --filter AppleRouter
@Suite(.enabled(if: ProcessInfo.processInfo.environment["OPENLISTEN_APPLE_MODEL"] == "1"))
struct AppleRouterLiveTests {
    @Test func writesTheSummaryAndTheReply() async throws {
        let inbox = GmailRecipeTests.Inbox()
        let gmail = GmailConnector(tokens: StaticToken("tok"), bodyLimit: 1_200, http: HTTPClient(session: inbox.session()))
        let confirmations = RecordingConfirmations(.approve)
        let recipes = GmailRecipes(gmail: gmail, writer: AppleOnDeviceProvider(), confirmations: confirmations)
        let summary = try #require(try await recipes.run(try await AppleIntentRouter().route("uh what's my last email about and do I need to do anything")))
        print("SUMMARY \(summary.answer)")
        #expect(summary.answer.localizedCaseInsensitiveContains("lunch"))
        #expect(!summary.answer.contains("*"))
        let reply = try #require(try await recipes.run(try await AppleIntentRouter().route("reply to Priya saying Friday works for me")))
        print("DRAFT \(confirmations.shown.first?.detail ?? "none")")
        #expect(confirmations.shown.first?.detail.localizedCaseInsensitiveContains("friday") == true)
        #expect(inbox.drafts.count == 1)
        #expect(reply.answer.hasPrefix("Saved a draft reply to Priya"))
    }

    /// The case that went wrong on the phone: a shop's email addressed to the user by name.
    @Test func greetsTheSenderNotTheUser() async throws {
        let shop: JSONValue = ["id": "m1", "threadId": "t1", "snippet": "", "payload": [
            "mimeType": "text/plain",
            "headers": [["name": "From", "value": "Best Buy Year-End Sale <BestBuy@email.bestbuy.com>"],
                        ["name": "To", "value": "SAM LEE <sam@example.com>"], ["name": "Subject", "value": "Your Year-End Sale starts here"],
                        ["name": "Message-ID", "value": "<m1@example.com>"]],
            "body": ["data": .string(GmailConnector.base64URLEncode(Data("Hi Sam, our biggest sale of the year is on. Shop now.".utf8)))],
        ]]
        let session = MockURLProtocol.session { request in
            switch (request.httpMethod ?? "", request.url?.path() ?? "") {
            case ("GET", "/gmail/v1/users/me/messages"): (200, [:], json(["messages": [["id": "m1"]]]))
            case ("GET", "/gmail/v1/users/me/messages/m1"): (200, [:], json(shop))
            default: (200, [:], json(["id": "d1"]))
            }
        }
        let confirmations = RecordingConfirmations(.reject(reason: nil))
        let recipes = GmailRecipes(gmail: GmailConnector(tokens: StaticToken("tok"), bodyLimit: 1_200, http: HTTPClient(session: session)),
                                   writer: AppleOnDeviceProvider(), confirmations: confirmations)
        _ = try await recipes.run(.draftReply(to: nil, saying: "thank you"))
        let draft = try #require(confirmations.shown.first?.detail)
        print("SHOP DRAFT \(draft)")
        #expect(!draft.contains("Hi Sam"))
    }

    @Test(arguments: [
        ("Uh, can you check what was my last email about and uh, what it talks about and do I need to craft any reply to it or just an informational email", "summarise"),
        ("find my last email and summarise it for me. Also tell me if I need to take any action", "summarise"),
        ("check my last email from Priya", "summarise:priya"),
        ("what did Thomas Cook send me", "summarise|find:thomas cook"),
        ("reply to Priya saying I can join on Friday", "reply:priya"),
        ("check my last email from Priya and draft a reply saying I can join on Friday", "reply:priya"),
        ("write back to the bank and tell them I didn't make that transaction", "reply:bank"),
        ("do I have any emails from the bank?", "find:bank"),
        ("I'm looking for evidence of where I bought fish oil and whether they processed my refund", "find"),
        ("what's on my calendar tomorrow", "other"),
        // Said holding the Bee's button (December 2026), names changed.
        ("Can you check my last email and see if it is any important or, you know, I need to take any action?", "summarise"),
        ("Can you summarise my last email that I received?", "summarise"),
        ("is there anything important in my latest email", "summarise"),
        ("what's the newest email from Amazon about", "summarise:amazon"),
        ("did I get anything from Priya this week", "find:priya"),
        ("find the email about my flight booking", "find"),
        ("search my email for the electricity bill", "find"),
        ("have I got any emails about the job application", "find"),
        ("tell Priya I'll be ten minutes late", "reply:priya"),
        ("respond to the last email and say thanks, got it", "reply:none"),
        ("what's on my to-do list", "other"),
        ("remind me to call mom at six", "other"),
        ("what did Sam say about the tickets yesterday", "other"),
        ("who am I meeting on Friday", "other"),
        ("hi Vision how are you", "other"),
    ])
    func routes(_ command: String, _ expected: String) async throws {
        let intent = try await AppleIntentRouter().route(command)
        print("ROUTE \(intent) ← \(command)")
        switch intent {
        case let .summariseEmail(sender):
            #expect(expected.hasPrefix("summarise"))
            if expected.contains(":") { #expect(sender?.lowercased().contains(expected.split(separator: ":")[1]) == true) }
        case let .draftReply(sender, _):
            #expect(expected.hasPrefix("reply"))
            if expected == "reply:none" { #expect(sender == nil) } // nobody named: never a guessed name
            else if expected.contains(":") { #expect(sender?.lowercased().contains(expected.split(separator: ":")[1]) == true) }
        case let .findEmails(sender, _, _):
            #expect(expected.hasPrefix("find") || expected.hasPrefix("summarise|find"))
            if expected.contains(":") { #expect(sender?.lowercased().contains(expected.split(separator: ":")[1]) == true) }
        case .other:
            #expect(expected == "other")
        }
    }
}
