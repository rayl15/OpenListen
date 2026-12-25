import BeeKit
import Foundation
import OpenListenMemory
import SwiftData

/// Forgetting, done completely: a conversation's transcript, notes, to-dos (and their reminders), the
/// assistant's memory of it and, if asked, its audio. The research found wearers want to delete while
/// capture is still going ("delete the last 15 minutes"), and that a delete that leaves derived copies
/// behind isn't one.
extension BeeStore {
    func forget(_ conversation: Conversation, withAudio: Bool) {
        for todo in conversation.todos { reminders.remove(todo) }
        let id = conversation.id.uuidString
        if let memory = assistant.memory { Task { try? await memory.delete(sourceID: id) } }
        processor.delete(conversation, withAudio: withAudio)
    }

    /// Deletes everything recorded in the last `minutes`: the audio (the recording in progress is closed
    /// first so it can be cut), any conversation that overlaps, and voice commands given in that time.
    func forgetRecent(minutes: Int) {
        let from = Date.now.addingTimeInterval(-Double(minutes) * 60)
        recorder.close(.rolled)
        let overlapping = (try? container.mainContext.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.end >= from }))) ?? []
        for conversation in overlapping { forget(conversation, withAudio: false) }
        processor.cutAudio(from: from, to: .now)
        try? container.mainContext.delete(model: AssistantMessage.self, where: #Predicate { $0.date >= from })
        try? container.mainContext.save()
        log(.other, "Forgot the last \(minutes) minutes: \(overlapping.count) conversation\(overlapping.count == 1 ? "" : "s") and the audio")
    }
}
