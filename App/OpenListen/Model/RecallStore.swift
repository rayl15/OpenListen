import BeePipeline
import Foundation
import Observation
import SwiftData

/// "What did Priya say about the tickets?": finds the moments in every conversation and answers with
/// citations you can play. The index is built off the main thread and rebuilt when conversations change.
@MainActor @Observable
final class RecallStore {
    struct Result {
        var question: String
        var hits: [RecallIndex.Hit]
        var answer: RecallAnswerer.Answer?
        var answering = false
        var error: String?
    }

    private(set) var result: Result?
    @ObservationIgnored private var index: RecallIndex?
    @ObservationIgnored private var indexedLines = -1
    @ObservationIgnored private var building: Task<RecallIndex, Never>?
    @ObservationIgnored private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// Moments for a search as you type; no model involved.
    func search(_ question: String) async {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { result = nil; return }
        let index = await currentIndex()
        let hits = index.search(text)
        guard !Task.isCancelled else { return }
        result = Result(question: text, hits: hits)
    }

    /// A cited answer from Apple's on-device model.
    func ask(_ question: String) async {
        await search(question)
        guard var current = result, let index else { return }
        current.answering = true
        result = current
        do {
            current.answer = try await RecallAnswerer().answer(current.question, from: current.hits, in: index)
        } catch {
            current.error = error.localizedDescription
        }
        current.answering = false
        if result?.question == current.question { result = current }
    }

    func clear() { result = nil }

    private func currentIndex() async -> RecallIndex {
        let count = (try? context.fetchCount(FetchDescriptor<TranscriptLine>())) ?? 0
        if let index, count == indexedLines { return index }
        if let building { return await building.value }
        let summarized = Conversation.Stage.summarized.rawValue
        let conversations = ((try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.stageRaw == summarized && !$0.soundsLikeMedia },
                                                                                 sortBy: [SortDescriptor(\.start)]))) ?? [])
        var moments: [Moment] = []
        var vectors: [[Float]?] = []
        var rows: [TranscriptLine] = []
        for conversation in conversations {
            let names = conversation.speakerNames
            for line in conversation.sortedLines {
                moments.append(Moment(id: moments.count, conversation: conversation.id.uuidString, conversationTitle: conversation.displayTitle,
                                      start: line.start, speaker: names[line.speaker] ?? line.speaker, text: line.text))
                vectors.append(line.vectorData.map(Self.floats))
                rows.append(line)
            }
        }
        let task = Task.detached(priority: .userInitiated) { RecallIndex(moments: moments, vectors: vectors) }
        building = task
        let built = await task.value
        building = nil
        // Keep the vectors computed this time.
        for (i, row) in rows.enumerated() where row.vectorData == nil {
            if let vector = built.vectors[i] { row.vectorData = Self.data(vector) }
        }
        try? context.save()
        index = built
        indexedLines = count
        return built
    }

    func conversation(for moment: Moment) -> Conversation? {
        guard let id = UUID(uuidString: moment.conversation) else { return nil }
        return try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.id == id })).first
    }

    static func data(_ vector: [Float]) -> Data { vector.withUnsafeBufferPointer { Data(buffer: $0) } }
    static func floats(_ data: Data) -> [Float] {
        data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}
