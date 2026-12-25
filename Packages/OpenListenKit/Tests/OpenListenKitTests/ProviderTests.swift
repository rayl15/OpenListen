@testable import OpenListenAgent
import Foundation
import Testing
@testable import OpenListenAI

@Suite struct JSONValueTests {
    @Test func findsJSONInsideProseAndFences() {
        let text = "Sure! Here you go:\n```json\n{\"tool\": \"gmail_search\", \"arguments\": {\"query\": \"from:sam {weird}\"}}\n```"
        let value = JSONValue.extractObject(from: text)
        #expect(value?["tool"]?.string == "gmail_search")
        #expect(value?["arguments"]?["query"]?.string == "from:sam {weird}")
    }

    @Test func printsIntegersWithoutFractions() {
        #expect(JSONValue.object(["n": 3, "x": 1.5]).jsonString == "{\"n\":3,\"x\":1.5}")
    }
}

@Suite struct OpenAICompatibleTests {
    @Test func encodesToolsAndToolResults() throws {
        let provider = OpenAICompatibleProvider.ollama(host: URL(string: "http://mac.local:11434")!, model: "qwen3:8b")
        #expect(provider.baseURL.absoluteString == "http://mac.local:11434/v1")
        #expect(provider.locality == .localNetwork)
        let call = ToolCall(id: "c1", name: "search_memory", arguments: ["query": "offsite"])
        let request = ChatRequest(
            messages: [.system("be brief"), .user("what about the offsite?"), .assistant("", toolCalls: [call]), .tool("nothing", for: call)],
            tools: [ToolSpec(name: "search_memory", description: "search", parameters: Schema.object(["query": Schema.string("q")]))]
        )
        let body = provider.body(for: request)
        #expect(body["model"]?.string == "qwen3:8b")
        #expect(body["tools"]?.array?.first?["function"]?["name"]?.string == "search_memory")
        let messages = try #require(body["messages"]?.array)
        #expect(messages[2]["tool_calls"]?.array?.first?["function"]?["arguments"]?.string == "{\"query\":\"offsite\"}")
        #expect(messages[3]["tool_call_id"]?.string == "c1")
    }

    @Test func parsesToolCallsWithStringArguments() throws {
        let response = try OpenAICompatibleProvider.parse([
            "choices": [["message": [
                "content": .null,
                "tool_calls": [["id": "x", "type": "function", "function": ["name": "gmail_search", "arguments": "{\"query\":\"from:priya\"}"]]],
            ]]],
        ])
        #expect(response.toolCalls.first?.name == "gmail_search")
        #expect(response.toolCalls.first?.arguments["query"]?.string == "from:priya")
    }

    @Test func talksToTheServer() async throws {
        let session = MockURLProtocol.session { request in
            #expect(request.url?.path() == "/v1/chat/completions")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test")
            return (200, [:], json(["choices": [["message": ["role": "assistant", "content": "Hello"]]]]))
        }
        let provider = OpenAICompatibleProvider(baseURL: URL(string: "https://example.com/v1")!, model: "m", apiKey: "sk-test",
                                                locality: .cloud, http: HTTPClient(session: session))
        let response = try await provider.respond(to: ChatRequest(messages: [.user("hi")]))
        #expect(response.text == "Hello")
    }
}

@Suite struct AnthropicTests {
    @Test func groupsToolResultsIntoOneUserTurn() {
        let a = ToolCall(id: "a", name: "one", arguments: [:])
        let b = ToolCall(id: "b", name: "two", arguments: [:])
        let encoded = AnthropicProvider.encode([.user("go"), .assistant("ok", toolCalls: [a, b]), .tool("1", for: a), .tool("2", for: b)])
        #expect(encoded.count == 3)
        #expect(encoded[1]["content"]?.array?.count == 3) // text + two tool_use blocks
        #expect(encoded[2]["role"]?.string == "user")
        #expect(encoded[2]["content"]?.array?.map { $0["tool_use_id"]?.string } == ["a", "b"])
    }

    @Test func liftsSystemMessagesOut() {
        let body = AnthropicProvider(apiKey: "k").body(for: ChatRequest(messages: [.system("rules"), .user("hi")]))
        #expect(body["system"]?.string == "rules")
        #expect(body["messages"]?.array?.count == 1)
    }

    @Test func parsesTextAndToolUse() throws {
        let response = try AnthropicProvider.parse(["content": [
            ["type": "text", "text": "Looking."],
            ["type": "tool_use", "id": "t1", "name": "gmail_search", "input": ["query": "from:sam"]],
        ]])
        #expect(response.text == "Looking.")
        #expect(response.toolCalls == [ToolCall(id: "t1", name: "gmail_search", arguments: ["query": "from:sam"])])
    }
}

@Suite struct PromptedToolsTests {
    @Test func turnsJSONRepliesIntoToolCalls() {
        let call = PromptedToolsProvider.interpret("{\"tool\": \"search_memory\", \"arguments\": {\"query\": \"Sam\"}}")
        #expect(call.toolCalls.first?.name == "search_memory")
        let answer = PromptedToolsProvider.interpret("```json\n{\"answer\": \"You meet Sam at 3.\"}\n```")
        #expect(answer.toolCalls.isEmpty)
        #expect(answer.text == "You meet Sam at 3.")
        #expect(PromptedToolsProvider.interpret("plain words").text == "plain words")
    }

    /// What Apple's on-device model actually sent after searching Gmail twice: broken JSON (`"""`), a
    /// repeated call, and the real answer in "result". The user sees the answer, never the JSON.
    @Test func takesTheAnswerOutOfAToolCallWithAResult() {
        let reply = #"{"tool": "gmail_search", "arguments": {"max": 5, "query": """}, "result": "The latest email is from Sam, about lunch."}"#
        let after = PromptedToolsProvider.interpret(reply, afterToolResults: true)
        #expect(after.toolCalls.isEmpty)
        #expect(after.text == "The latest email is from Sam, about lunch.")
        // Before any tool ran, a "result" is made up: run the call instead.
        let before = PromptedToolsProvider.interpret(reply)
        #expect(before.toolCalls.first?.name == "gmail_search")
        #expect(before.toolCalls.first?.arguments["query"] == "")
    }

    /// The next thing it sent: the summary nested one level down.
    @Test func takesANestedAnswer() {
        let reply = #"{"tool": "gmail_search", "arguments": {"max": 5, "query": """}, "result": {"summary": "PhonePe offers a card; Thomas Cook wished Merry Christmas."}}"#
        let after = PromptedToolsProvider.interpret(reply, afterToolResults: true)
        #expect(after.toolCalls.isEmpty)
        #expect(after.text == "PhonePe offers a card; Thomas Cook wished Merry Christmas.")
        #expect(PromptedToolsProvider.interpret(#"{"summary": "Just this."}"#).text == "Just this.")
    }

    @Test func salvagesTheAnswerFromBrokenJSON() {
        let reply = #"{"answer": "Sam wrote about \"lunch\" on Friday.", "notes": [oops}"#
        #expect(PromptedToolsProvider.interpret(reply).text == #"Sam wrote about "lunch" on Friday."#)
    }

    @Test func describesToolsAndFeedsResultsBackAsText() {
        let call = ToolCall(name: "search_memory", arguments: ["query": "Sam"])
        let rewritten = PromptedToolsProvider.rewrite(
            [.system("You are Vision."), .user("When do I meet Sam?"), .assistant("", toolCalls: [call]), .tool("Tuesday 3pm", for: call)],
            tools: [ToolSpec(name: "search_memory", description: "Search memories")]
        )
        #expect(rewritten[0].content.contains("search_memory: Search memories"))
        #expect(rewritten[2].content.contains("\"tool\":\"search_memory\""))
        #expect(rewritten[3].role == .user)
        #expect(rewritten[3].content == "Result of search_memory: Tuesday 3pm")
    }
}

@Suite struct RouterTests {
    @Test func neverSendsATaskFurtherThanAllowed() throws {
        let cloud = ScriptedProvider([], locality: .cloud)
        let mac = ScriptedProvider([], locality: .localNetwork)
        let router = ModelRouter(providers: [cloud, mac], ceilings: [.assistant: .cloud, .remember: .localNetwork])
        #expect(try router.provider(for: .assistant).locality == .cloud)
        #expect(try router.provider(for: .remember).locality == .localNetwork)
        // Summaries default to on-device only, and there's no on-device model in this list.
        #expect(throws: ProviderError.self) { try router.provider(for: .summarize) }
    }
}

@Suite struct SummarizerTests {
    @Test func mapsChunksThenMerges() async throws {
        let part = "{\"title\": \"Part\", \"summary\": \"s\", \"actionItems\": [{\"task\": \"Send slides\", \"owner\": \"me\", \"quote\": \"I'll send the slides\"}], \"facts\": [\"Sam lives in Pune\"], \"soundsLikeMedia\": false}"
        let merged = "{\"title\": \"Offsite planning\", \"summary\": \"You planned the offsite.\", \"actionItems\": [{\"task\": \"Send slides\", \"owner\": \"me\", \"due\": \"Friday\", \"quote\": \"I'll send the slides\"}], \"topics\": [\"offsite\"], \"facts\": [\"Sam lives in Pune\"], \"people\": [\"Sam\"]}"
        let provider = ScriptedProvider([.assistant(part), .assistant(part), .assistant(merged)], contextTokens: 6_000) // two chunks
        let lines = (0..<400).map { "Speaker \($0 % 2): line number \($0) about the offsite budget and agenda" }
        let notes = try await TranscriptSummarizer(provider: provider).notes(for: lines)
        #expect(provider.requests.count == 3)
        #expect(provider.requests.allSatisfy { $0.wantsJSON })
        #expect(notes.title == "Offsite planning")
        #expect(notes.actionItems.first?.owner == .me)
        #expect(notes.actionItems.first?.due == "Friday")
        #expect(notes.facts == ["Sam lives in Pune"])
    }

    @Test func keepsWhatItCanFromSloppyJSON() {
        let notes = TranscriptSummarizer.decode(["summary": "ok", "actionItems": [["task": "Call mom", "owner": "Me!"], ["owner": "me"]], "soundsLikeMedia": "true"])
        #expect(notes.title == "Conversation")
        #expect(notes.actionItems.map(\.task) == ["Call mom"])
        #expect(notes.actionItems.first?.owner == .unclear)
        #expect(notes.soundsLikeMedia)
    }
}

#if canImport(FoundationModels)
import FoundationModels

@Suite struct AppleGuidedStepTests {
    let tools = [
        ToolSpec(name: "gmail_latest", description: "Read the newest email",
                 parameters: Schema.object(["query": Schema.string("Sender")], required: [])),
        ToolSpec(name: "set_mode", description: "Pick a mode",
                 parameters: Schema.object(["mode": Schema.string("Mode", enum: ["a", "b"]), "count": Schema.integer("How many")], required: ["mode"])),
    ]

    @Test func buildsAStepSchemaFromTheTools() throws {
        _ = try AppleOnDeviceProvider.stepSchema(tools, allowAnswer: false)
        _ = try AppleOnDeviceProvider.stepSchema(tools, allowAnswer: true)
        _ = try AppleOnDeviceProvider.stepSchema(Array(tools.prefix(1)), allowAnswer: false)
    }

    @Test func readsAGeneratedStep() {
        let call = AppleOnDeviceProvider.step(from: #"{"tool": "gmail_latest", "arguments": {}}"#)
        #expect(call.toolCalls.first?.name == "gmail_latest")
        #expect(AppleOnDeviceProvider.step(from: #"{"answer": "Your bank sent an OTP."}"#).text == "Your bank sent an OTP.")
    }

    @Test func showsEarlierToolCallsInThePrompt() {
        let call = ToolCall(name: "gmail_latest", arguments: [:])
        let prompt = AppleOnDeviceProvider.flatten([.user("my last email?"), .assistant("", toolCalls: [call]), .tool("From: Bank", for: call)])
        #expect(prompt.contains("Assistant used gmail_latest with {}"))
        #expect(prompt.contains("Result of gmail_latest: From: Bank"))
    }
}
#endif

#if canImport(FoundationModels)
/// Runs Apple's real on-device model (needs Apple Intelligence on this Mac):
/// `OPENLISTEN_APPLE_MODEL=1 swift test --filter onDeviceModelLooksUpTheLatestEmail`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["OPENLISTEN_APPLE_MODEL"] == "1" && AppleOnDeviceProvider.isAvailable))
func onDeviceModelLooksUpTheLatestEmail() async throws {
    let latest = ClosureTool(ToolSpec(
        name: "gmail_latest",
        description: "Read the user's most recent email in full: sender, date, subject and text. Use for \"my last email\" or \"my latest email\". Leave query empty unless the user named a sender or topic.",
        parameters: Schema.object(["query": Schema.string("Only a sender or words the user actually said, as from:<their name> or plain words. Empty otherwise.")], required: [])
    )) { _ in "The user's most recent email:\nFrom: Thomas Cook <offers@thomascook.in>\nDate: 25 Dec 2026\nSubject: Merry Christmas\n\nWishing you a joyful Christmas! Book your 2027 holiday by 31 Dec for 20% off." }
    let search = ClosureTool(ToolSpec(name: "gmail_search", description: "List several emails, newest first. For one email use gmail_latest instead.",
                                      parameters: Schema.object(["query": Schema.string("Gmail search")], required: []))) { _ in "nothing" }
    let memory = ClosureTool(ToolSpec(name: "search_memory", description: "Search the user's past conversations.",
                                      parameters: Schema.object(["query": Schema.string("Words to find")], required: ["query"]))) { _ in "nothing" }
    let agent = Agent(provider: PromptedToolsProvider(AppleOnDeviceProvider()), tools: [latest, search, memory], confirmations: RecordingConfirmations(.approve))
    let result = try await agent.run("find my last email and summarise it for me. Also tell me if I need to take any action")
    print("STEPS:", result.events)
    print("ANSWER:", result.answer)
    #expect(result.events.contains { if case let .usedTool(name, _, _) = $0 { name == "gmail_latest" } else { false } })
    #expect(result.answer.localizedCaseInsensitiveContains("Thomas Cook") || result.answer.localizedCaseInsensitiveContains("Christmas"))
    #expect(!result.answer.contains("{"))
}
#endif
