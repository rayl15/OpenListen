import BeePipeline
import Foundation
import FoundationModels
import OpenListenAgent
import UIKit

/// An experiment, off by default: what can OpenListen do with a recording that ends while the phone is
/// locked? Nobody has published whether Apple's speech engine and Apple's model keep working for a
/// background app on iOS 27, so this tries both on the recording and writes what happened
/// to the event log: how long it took, or the error. Nothing it produces is kept; the recording is
/// processed as usual later.
@MainActor
enum LockedPhoneTest {
    static let enabledKey = "lockedPhoneTest"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    private static var running = false
    private static var observers: [NSObjectProtocol] = []

    /// Notes when the phone locks and unlocks, so the log shows what the test ran under.
    static func watchLock(log: @escaping @MainActor (String) -> Void) {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { if isEnabled { log("Phone locked") } }
            },
            center.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { if isEnabled { log("Phone unlocked") } }
            },
        ]
    }

    static func run(file: URL, seconds: Double, assistantName: String, log: @escaping @MainActor (String) -> Void) {
        guard isEnabled, !running else { return }
        running = true
        let app = UIApplication.shared
        var hold = UIBackgroundTaskIdentifier.invalid
        hold = app.beginBackgroundTask(withName: "Locked-phone test") {
            log("Locked-phone test: iOS ended the background time before the test finished")
            app.endBackgroundTask(hold)
            hold = .invalid
        }
        log("Locked-phone test: a \(Int(seconds.rounded())) s recording ended. \(conditions())")
        Task {
            await speech(file, assistantName: assistantName, log)
            await appleModel(log)
            log("Locked-phone test: finished. \(conditions())")
            running = false
            if hold != .invalid {
                app.endBackgroundTask(hold)
                hold = .invalid
            }
        }
    }

    private static func conditions() -> String {
        let app = UIApplication.shared
        let state = switch app.applicationState {
        case .active: "on screen"
        case .inactive: "inactive"
        case .background: "in the background"
        @unknown default: "unknown"
        }
        var line = "Phone \(app.isProtectedDataAvailable ? "unlocked" : "locked"), app \(state)"
        let remaining = app.backgroundTimeRemaining
        if remaining < 10_000 { line += ", \(Int(remaining)) s of background time left" }
        return line
    }

    private static func elapsed(since start: ContinuousClock.Instant) -> String {
        ((ContinuousClock.now - start) / .seconds(1)).formatted(.number.precision(.fractionLength(1))) + " s"
    }

    private static func describe(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(error.localizedDescription) (\(ns.domain) \(ns.code))"
    }

    // MARK: the tries

    /// Apple's speech engine on up to the first minute of the recording.
    private static func speech(_ file: URL, assistantName: String, _ log: @MainActor (String) -> Void) async {
        let start = ContinuousClock.now
        do {
            let samples = try await Task.detached(priority: .utility) {
                Array(try AudioLoader.samples(from: file).prefix(AudioLoader.sampleRate * 60))
            }.value
            let words = try await AppleSpeechEngine().transcribe(samples)
            let text = words.map(\.text).joined(separator: " ")
            let wake = WakePhraseDetector(name: assistantName).detect(in: text) != nil
            log("Locked-phone test: Apple Speech transcribed \(samples.count / AudioLoader.sampleRate) s of audio in \(elapsed(since: start)): \(words.count) words, wake phrase \(wake ? "found" : "not found"). \(conditions())")
        } catch {
            log("Locked-phone test: Apple Speech failed after \(elapsed(since: start)): \(describe(error)). \(conditions())")
        }
    }

    /// Apple's on-device model, one short request.
    private static func appleModel(_ log: @MainActor (String) -> Void) async {
        guard case .available = SystemLanguageModel.default.availability else {
            log("Locked-phone test: Apple's model isn't available on this iPhone")
            return
        }
        let start = ContinuousClock.now
        do {
            let reply = try await LanguageModelSession().respond(to: "Reply with the single word OK.").content
            log("Locked-phone test: Apple's model answered in \(elapsed(since: start)) (\(reply.count) characters). \(conditions())")
        } catch {
            log("Locked-phone test: Apple's model failed after \(elapsed(since: start)): \(describe(error)). \(conditions())")
        }
    }
}
