import Foundation
import Testing
import OpenListenAI
@testable import OpenListenAgent

@Suite struct ContextBudgetTests {
    let lookup = ToolCall(id: "c1", name: "gmail_read", arguments: ["id": "m1"])
    let lookup2 = ToolCall(id: "c2", name: "gmail_read", arguments: ["id": "m2"])

    func text(_ tokens: Int) -> String { String(repeating: "abc", count: tokens) } // 3 characters a token

    @Test func leavesAPromptThatFitsAlone() {
        let messages: [ChatMessage] = [.system("Be brief."), .user("hi"), .assistant("hello"), .user("my last email?")]
        let fit = ContextBudget(contextTokens: 8_000, replyTokens: 1_000).fit(messages, current: 3, tools: [])
        #expect(fit.messages == messages)
        #expect(!fit.trimmed)
    }

    @Test func dropsTheOldestExchangesFirst() {
        let messages: [ChatMessage] = [
            .system("Be brief."),
            .user(text(300)), .assistant(text(300)),       // oldest exchange
            .user("and the second?"), .assistant("Sam."),  // newer
            .user("my last email?"),
        ]
        let fit = ContextBudget(contextTokens: 1_000, replyTokens: 500).fit(messages, current: 5, tools: [])
        #expect(fit.messages.map(\.content) == ["Be brief.", "and the second?", "Sam.", "my last email?"])
        #expect(fit.droppedExchanges == 1)
        #expect(fit.tokens <= 500)
    }

    @Test func shortensOlderToolResultsBeforeTheNewest() {
        let messages: [ChatMessage] = [
            .system("Be brief."), .user("compare my last two emails"),
            .assistant("", toolCalls: [lookup]), .tool(text(400), for: lookup),
            .assistant("", toolCalls: [lookup2]), .tool(text(400), for: lookup2),
        ]
        let fit = ContextBudget(contextTokens: 1_200, replyTokens: 500).fit(messages, current: 1, tools: [])
        #expect(fit.messages.count == messages.count) // every call keeps its result
        #expect(fit.messages[3].content.hasSuffix("[…cut to fit]"))
        #expect(fit.messages[5].content == text(400)) // the newest stays whole when the older one is enough
        #expect(fit.tokens <= 700)
    }

    @Test func cutsTheNewestResultWhenThatIsAllThereIs() {
        let messages: [ChatMessage] = [.system("Be brief."), .user("summarise it"),
                                       .assistant("", toolCalls: [lookup]), .tool(text(2_000), for: lookup)]
        let fit = ContextBudget(contextTokens: 1_000, replyTokens: 500).fit(messages, current: 1, tools: [])
        #expect(fit.messages[1].content == "summarise it")
        #expect(fit.messages[3].content.hasSuffix("[…cut to fit]"))
        #expect(fit.tokens <= 500)
    }

    @Test func smallModelsKeepAQuarterOfTheirWindowForTheReply() async throws {
        let provider = ScriptedProvider([.assistant("Nothing new.")], contextTokens: 3_000)
        _ = try await Agent(provider: provider, tools: [], confirmations: RecordingConfirmations(.approve)).run("anything new?")
        #expect(provider.requests[0].maxTokens == 750)
    }

    @Test func neverTouchesTheInstructionsOrTheCommand() {
        let messages: [ChatMessage] = [.system(text(600)), .user(text(600))]
        let fit = ContextBudget(contextTokens: 1_000, replyTokens: 500).fit(messages, current: 1, tools: [])
        #expect(fit.messages == messages) // over, but there is nothing it may cut: the model reports it
    }

    @Test func agentSendsTheFittedPromptAndKeepsTheWholeTranscript() async throws {
        let read = ToolCall(id: "r1", name: "search", arguments: ["query": "from:sam"])
        let provider = ScriptedProvider([.assistant("", toolCalls: [read]), .assistant("Sam moved the offsite.")], contextTokens: 2_000)
        let long = String(repeating: "Offsite news. ", count: 400) // ~1,900 tokens by the estimate
        let tool = ClosureTool(ToolSpec(name: "search", description: "Search email")) { _ in long }
        let history: [ChatMessage] = [.user(String(repeating: "x", count: 900)), .assistant("ok")]
        var agent = Agent(provider: provider, tools: [tool], confirmations: RecordingConfirmations(.approve))
        agent.replyTokens = 500
        let result = try await agent.run("what did Sam say?", history: history)
        #expect(result.answer == "Sam moved the offsite.")
        let second = provider.requests[1]
        #expect(second.maxTokens == 500)
        #expect(!second.messages.contains { $0.content.hasPrefix("xxx") }) // old exchange dropped
        #expect(second.messages.last?.content.hasSuffix("[…cut to fit]") == true)
        #expect(result.transcript.contains { $0.content == long }) // the transcript keeps it whole
        #expect(result.droppedExchanges == 1)
        #expect(result.shortenedResults == 1)
        #expect(result.promptTokens <= 1_500)
    }
}
