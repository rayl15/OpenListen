#if DEBUG
import BeePipeline
import Foundation
import SwiftData

/// Debug builds only: with `OL_SAMPLES` set to a folder of evaluation conversations (docs/EVAL.md), loads
/// them as transcribed conversations spread over the last few days and runs the real processing on them,
/// so notes, to-dos, mentions and digests can be checked in the simulator without a Bee.
/// `SIMCTL_CHILD_OL_SAMPLES=/path/to/tools/eval/synthetic xcrun simctl launch booted <bundle id>`
enum DebugSamples {
    struct File: Decodable {
        struct Line: Decodable { var speaker: String; var start: Double; var end: Double; var text: String }
        var id: String
        var utterances: [Line]
    }

    @MainActor static func loadIfAsked(into context: ModelContext, processor: Processor) {
        guard let folder = ProcessInfo.processInfo.environment["OL_SAMPLES"], !folder.isEmpty else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<Conversation>())) ?? 0
        guard existing == 0 else { return }
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
        let calendar = Calendar.current
        for (n, name) in files.enumerated() {
            guard let data = FileManager.default.contents(atPath: (folder as NSString).appendingPathComponent(name)),
                  let file = try? JSONDecoder().decode(File.self, from: data), let last = file.utterances.last else { continue }
            // A few a day, during the day, ending today.
            let day = calendar.date(byAdding: .day, value: -((files.count - 1 - n) / 4), to: calendar.startOfDay(for: .now))!
            let start = calendar.date(bySettingHour: 9 + (n % 4) * 3, minute: 0, second: 0, of: day)!
            let conversation = Conversation(start: start, end: start.addingTimeInterval(last.end), speechSeconds: last.end,
                                            regions: [DateInterval(start: start, duration: last.end)])
            context.insert(conversation)
            var speakers: [String: SpeakerInfo] = [:]
            for (i, line) in file.utterances.enumerated() {
                if speakers[line.speaker] == nil {
                    speakers[line.speaker] = SpeakerInfo(label: line.speaker, number: speakers.count + 1,
                                                         name: line.speaker == "Me" ? nil : line.speaker, isMe: line.speaker == "Me",
                                                         centroid: [], seconds: 0, loudness: 0)
                }
                let row = TranscriptLine(index: i, start: start.addingTimeInterval(line.start), end: start.addingTimeInterval(line.end),
                                         speaker: line.speaker, text: line.text)
                context.insert(row)
                row.conversation = conversation
            }
            conversation.speakers = Array(speakers.values)
            conversation.engine = "sample"
            conversation.stage = .transcribed
        }
        try? context.save()
        Task { await processor.process() }
    }
}
#endif
