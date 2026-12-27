import BeePipeline
import Foundation
import OpenListenAgent
import UIKit

/// Hold the Bee's button, say a command, let go. No wake phrase: holding the button is the intent.
///
/// What the Bee does (measured on a Frontier, December 2026): the press mutes it, about a second later it
/// reports the hold and turns the microphone on, and on release it mutes again, whether it was recording
/// or muted before. So the words held arrive as their own short recording, which closes on release. That
/// recording is transcribed with Apple Speech straight away (it works with the phone locked) and run as a
/// command. The answer shows in the Vision thread, or arrives as a notification when the app isn't on
/// screen. The recording is marked as checked with no speech, so it never becomes a conversation or to-dos.
@MainActor
enum HoldToTalk {
    /// Longest hold transcribed as a command; anything longer is treated as an ordinary recording.
    static let limit: TimeInterval = 60

    private static var busy = false

    static func commandEnded(file: URL, seconds: Double, start: Date, released: Date, assistant: AssistantStore,
                             log: @escaping @MainActor (String) -> Void) {
        guard !busy else {
            log("Hold to talk: still answering the last command; this one was skipped")
            return
        }
        guard seconds >= 0.5 else {
            VoiceFeedback.shared.missed()
            log("Hold to talk: too short to hold a command (\(seconds.formatted(.number.precision(.fractionLength(1)))) s)")
            return
        }
        busy = true
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        func finish() {
            busy = false
            if task != .invalid {
                app.endBackgroundTask(task)
                task = .invalid
            }
        }
        task = app.beginBackgroundTask(withName: "Answer a hold-to-talk command") {
            log("Hold to talk: iOS ended the background time before the command finished; it waits in the thread")
            finish()
        }
        Task {
            do {
                let samples = try await Task.detached(priority: .userInitiated) { try AudioLoader.samples(from: file) }.value
                let words = try await AppleSpeechEngine().transcribe(samples)
                let text = words.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                let heard = Self.seconds(since: released)
                guard !text.isEmpty else {
                    VoiceFeedback.shared.missed()
                    log("Hold to talk: no words in a \(Self.format(seconds)) s hold (Apple Speech, \(heard) s after release)")
                    finish()
                    return
                }
                VoiceFeedback.shared.heard(text)
                log("Hold to talk: heard \(words.count) word\(words.count == 1 ? "" : "s") in \(Self.format(seconds)) s, \(heard) s after release")
                assistant.runHeld(text, recordedAt: start)
                await assistant.settled()
                log("Hold to talk: answered \(Self.seconds(since: released)) s after release")
            } catch {
                log("Hold to talk: couldn't transcribe the command: \(error.localizedDescription)")
            }
            finish()
        }
    }

    /// Whether a recording that just closed is the words of a hold: it started around the press (the Bee
    /// mutes on the press and opens a new recording when it turns the microphone on) and before the release.
    nonisolated static func isHold(start: Date, duration: TimeInterval, pressed: Date, released: Date) -> Bool {
        start >= pressed.addingTimeInterval(-2) && start <= released && duration <= limit
    }

    private static func seconds(since date: Date) -> String {
        format(Date.now.timeIntervalSince(date))
    }

    private static func format(_ seconds: Double) -> String {
        seconds.formatted(.number.precision(.fractionLength(1)))
    }
}
