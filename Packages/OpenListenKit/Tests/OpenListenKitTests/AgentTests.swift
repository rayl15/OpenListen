import Foundation
import Testing
import OpenListenAI
import OpenListenMemory
@testable import OpenListenAgent

@Suite struct WakePhraseTests {
    let detector = WakePhraseDetector(name: "Vision")

    @Test(arguments: [
        "OK Vision, check my email from Priya",
        "okay vision check my email from Priya",
        "O.K. Vision: check my email from Priya.",
        "ok visions check my email from Priya",
        "Hey Vision, check my email from Priya",
        "OkayVision, check my email from Priya", // as Parakeet wrote it
        "OKVision check my email from Priya",
        "Ocavision, check my email from Priya", // as Parakeet wrote it
        "Oca vision, check my email from Priya",
        "Okey Vision, check my email from Priya",
        "Hay vision check my email from Priya",
    ])
    func hearsTheWakePhraseHoweverItWasTranscribed(_ text: String) {
        #expect(detector.detect(in: text)?.command == "check my email from Priya")
    }

    @Test func ignoresOrdinarySpeech() {
        #expect(detector.detect(in: "The vision for the product is okay") == nil)
        #expect(detector.detect(in: "ok division, let's move on") == nil)
        #expect(detector.detect(in: "OK Vision") == nil) // nothing asked
        #expect(detector.detect(in: "That's a provision for television and revision, okay?") == nil)
        #expect(detector.detect(in: "My field of vision is fine, on vision we agree, envision it, supervision too") == nil)
        #expect(detector.detect(in: "Only vision matters; the division of the revision") == nil)
    }

    @Test func splitsSeveralCommandsInOneTranscript() {
        let found = detector.detectAll(in: "Me: so anyway. OK Vision remind me to call Sam. Then lunch. Hey vision what's on tomorrow")
        #expect(found.map(\.command) == ["remind me to call Sam. Then lunch", "what's on tomorrow"])
    }
}

@Suite struct AgentLoopTests {
    let draftTool = ClosureTool(
        ToolSpec(name: "draft_reply", description: "Draft a reply", parameters: Schema.object(["body": Schema.string("text")])),
        risk: .write
    ) { arguments in "Draft saved: \(arguments["body"]?.string ?? "")" }

    let searchTool = ClosureTool(ToolSpec(name: "search", description: "Search email")) { _ in "1 email from Priya: lunch Friday?" }

    @Test func readsThenDraftsAfterConfirmation() async throws {
        let provider = ScriptedProvider([
            .assistant("", toolCalls: [ToolCall(name: "search", arguments: ["query": "from:priya"])]),
            .assistant("", toolCalls: [ToolCall(name: "draft_reply", arguments: ["body": "Friday works!"])]),
            .assistant("I drafted a reply saying Friday works."),
        ])
        let confirmations = RecordingConfirmations(.approve)
        let result = try await Agent(provider: provider, tools: [searchTool, draftTool], confirmations: confirmations)
            .run("check my email from Priya and draft a reply")
        #expect(result.answer == "I drafted a reply saying Friday works.")
        // Reading never asks; drafting does, once.
        #expect(confirmations.shown.map(\.toolName) == ["draft_reply"])
        #expect(result.actionsTaken.count == 1)
        #expect(provider.requests[1].messages.last?.content == "1 email from Priya: lunch Friday?")
        #expect(provider.requests[2].messages.last?.content == "Draft saved: Friday works!")
    }

    @Test func aNoMeansNothingRuns() async throws {
        let provider = ScriptedProvider([
            .assistant("", toolCalls: [ToolCall(name: "draft_reply", arguments: ["body": "Sure"])]),
            .assistant("Okay, I didn't draft anything."),
        ])
        let result = try await Agent(provider: provider, tools: [draftTool], confirmations: RecordingConfirmations(.reject(reason: "too short")))
            .run("reply to Priya")
        #expect(!result.events.contains { if case .usedTool = $0 { true } else { false } })
        #expect(provider.requests[1].messages.last?.content.contains("declined") == true)
        #expect(provider.requests[1].messages.last?.content.contains("too short") == true)
    }

    @Test func runsTheEditedVersion() async throws {
        let provider = ScriptedProvider([
            .assistant("", toolCalls: [ToolCall(name: "draft_reply", arguments: ["body": "Sure"])]),
            .assistant("Done."),
        ])
        _ = try await Agent(provider: provider, tools: [draftTool], confirmations: RecordingConfirmations(.approveEdited(["body": "Friday at 1 works for me."])))
            .run("reply to Priya")
        #expect(provider.requests[1].messages.last?.content == "Draft saved: Friday at 1 works for me.")
    }

    @Test func worksWithModelsThatHaveNoToolCalling() async throws {
        let provider = ScriptedProvider([
            .assistant("{\"tool\": \"search\", \"arguments\": {\"query\": \"from:priya\"}}"),
            .assistant("{\"answer\": \"Priya asked about lunch on Friday.\"}"),
        ], nativeTools: false)
        let result = try await Agent(provider: provider, tools: [searchTool], confirmations: RecordingConfirmations(.approve))
            .run("any email from Priya?")
        #expect(result.answer == "Priya asked about lunch on Friday.")
        #expect(provider.requests.allSatisfy { $0.tools.isEmpty && $0.wantsJSON })
    }

    @Test func tellsTheModelAboutUnknownTools() async throws {
        let provider = ScriptedProvider([.assistant("", toolCalls: [ToolCall(name: "launch_rocket", arguments: [:])]), .assistant("Sorry.")])
        let result = try await Agent(provider: provider, tools: [searchTool], confirmations: RecordingConfirmations(.approve)).run("go")
        #expect(result.answer == "Sorry.")
        #expect(provider.requests[1].messages.last?.content.contains("There is no tool named launch_rocket") == true)
    }

    @Test func doesNotRunTheSameCallTwice() async throws {
        let call = ToolCall(name: "search", arguments: ["query": ""])
        let provider = ScriptedProvider([.assistant("", toolCalls: [call]), .assistant("", toolCalls: [call]), .assistant("Priya asks about lunch.")])
        let result = try await Agent(provider: provider, tools: [searchTool], confirmations: RecordingConfirmations(.approve)).run("my last email?")
        #expect(result.answer == "Priya asks about lunch.")
        #expect(result.events.filter { if case .usedTool = $0 { true } else { false } }.count == 1)
        #expect(provider.requests[2].messages.last?.content.contains("You already have this result") == true)
        #expect(provider.requests[1].tools.count == 1)
        #expect(provider.requests[2].tools.isEmpty) // a repeat takes the tools away: it has to answer
    }

    @Test func stopsAfterTooManySteps() async throws {
        let loop = (0..<5).map { i in ChatMessage.assistant("", toolCalls: [ToolCall(name: "search", arguments: ["query": .string("\(i)")])]) }
        let result = try await Agent(provider: ScriptedProvider(loop), tools: [searchTool], confirmations: RecordingConfirmations(.approve), maxSteps: 3).run("go")
        #expect(result.answer.contains("stopped after 3 steps"))
    }

    @Test func answersFromWhatItHasWhenOutOfSteps() async throws {
        let loop = (0..<3).map { i in ChatMessage.assistant("", toolCalls: [ToolCall(name: "search", arguments: ["query": .string("\(i)")])]) }
        let provider = ScriptedProvider(loop + [.assistant("It's a Reddit reply; nothing to do.")])
        let result = try await Agent(provider: provider, tools: [searchTool], confirmations: RecordingConfirmations(.approve), maxSteps: 3).run("is my last email important?")
        #expect(result.answer == "It's a Reddit reply; nothing to do.")
        #expect(provider.requests.count == 4)
        #expect(provider.requests[3].tools.isEmpty) // the last turn has no tools: it has to answer
        #expect(provider.requests[3].messages.last?.content.contains("Stop looking things up") == true)
    }
}

@Suite struct AssistantTests {
    @Test func stripsTheWakePhraseAndLogsTheCommand() async throws {
        let memory = try MemoryStore()
        let provider = ScriptedProvider([.assistant("You have nothing on tomorrow.")])
        let assistant = Assistant(router: ModelRouter(providers: [provider]), tools: [], confirmations: RecordingConfirmations(.approve), memory: memory)
        let result = try await assistant.handle("OK Vision, what's on tomorrow?", from: .buttonHold)
        #expect(result.answer == "You have nothing on tomorrow.")
        #expect(provider.requests[0].messages.last?.content == "what's on tomorrow?")
        let logged = try await memory.recent([.command])
        #expect(logged.first?.title == "what's on tomorrow?")
        #expect(logged.first?.tags == ["buttonHold", "private"])
    }
}
