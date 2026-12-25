import BeePipeline
import Foundation
import OpenListenAgent
import UIKit

/// "OK Vision" said while the phone is locked. When a short recording ends and OpenListen isn't on
/// screen, Apple Speech transcribes it right away (it runs in iOS's own speech service, which background
/// apps may use; Parakeet and LFM3 need the Neural Engine or GPU, which they may not). A command in it
/// runs on a model that works in the background, and the answer, or a draft to approve, arrives as a
/// notification. Measured on an iPhone 17 Pro on iOS 27, locked: 24 s of audio in 1.5 s, Apple's model
/// in 2.3 s. The recording is still processed as usual later; the command isn't run twice.
@MainActor
enum LockedListener {
    private static var busy = false

    static func recordingEnded(file: URL, seconds: Double, start: Date, assistant: AssistantStore,
                               log: @escaping @MainActor (String) -> Void) {
        guard assistant.answerWhenLocked, assistant.runSpokenCommands, !busy, seconds >= 1 else { return }
        guard seconds <= AssistantStore.lockedRecordingLimit else { return } // a long recording: processed later as usual
        busy = true
        let app = UIApplication.shared
        var hold = UIBackgroundTaskIdentifier.invalid
        func release() {
            busy = false
            if hold != .invalid {
                app.endBackgroundTask(hold)
                hold = .invalid
            }
        }
        hold = app.beginBackgroundTask(withName: "Answer a command said while locked") {
            log("Locked phone: iOS ended the background time before the command finished; it waits in the thread")
            release()
        }
        Task {
            let started = ContinuousClock.now
            do {
                let samples = try await Task.detached(priority: .userInitiated) { try AudioLoader.samples(from: file) }.value
                let words = try await AppleSpeechEngine().transcribe(samples)
                let text = words.map(\.text).joined(separator: " ")
                let found = assistant.wakePhrases.detectAll(in: text)
                if !found.isEmpty {
                    let took = ((ContinuousClock.now - started) / .seconds(1)).formatted(.number.precision(.fractionLength(1)))
                    log("Locked phone: heard \(found.count == 1 ? "a command" : "\(found.count) commands") in a \(Int(seconds.rounded())) s recording (Apple Speech, \(took) s)")
                    for command in found { assistant.runLocked(command.command, recordedAt: start) }
                    await assistant.settled()
                }
            } catch {
                log("Locked phone: couldn't transcribe a recording for commands: \(error.localizedDescription)")
            }
            release()
        }
    }
}
