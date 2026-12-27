import AVFoundation
import UIKit
import UserNotifications

/// What you hear after holding the Bee's button: a short rising chime when the words are heard, a low
/// tone when nothing was, and (if you turn it on) the answer read aloud.
///
/// - Headphones (AirPods, a car): the chime plays even with the phone locked (the app declares
///   background audio), and answers can be read aloud.
/// - The app open, no headphones: a tap, and the chime unless the silent switch is on.
/// - Locked, no headphones: a "Heard you" notification, which buzzes or sounds as your notification
///   settings and silent switch say, and goes away when the answer arrives. iOS mutes sound that follows
///   the silent switch while the phone is locked, so a speaker chime can't work there; answers are
///   never read aloud on the speaker either.
@MainActor
final class VoiceFeedback: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = VoiceFeedback()

    /// A chime and, with the app open, a tap when a held command is heard.
    var chime: Bool { UserDefaults.standard.object(forKey: "holdChime") as? Bool ?? true }
    /// Read the answer to a held command aloud, through headphones only.
    var speakAnswers: Bool { UserDefaults.standard.bool(forKey: "holdSpeak") }

    /// Goes to the event log: which output was found, and why nothing played.
    var log: (String) -> Void = { _ in }

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private lazy var rising = Self.tone([660, 880], seconds: 0.11)
    private lazy var low = Self.tone([330, 247], seconds: 0.14)

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    static let heardNotification = "vision.heard"

    /// The words were heard and are on their way to the assistant.
    func heard(_ command: String) {
        guard chime else { return }
        let open = UIApplication.shared.applicationState == .active
        if open { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        let headphones = headphonesReady()
        if open || headphones {
            play(rising, headphones: headphones)
        } else {
            let content = UNMutableNotificationContent()
            content.title = "Heard you"
            content.body = String(command.prefix(200))
            content.sound = .default
            content.threadIdentifier = "vision"
            content.interruptionLevel = .active
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.heardNotification, content: content, trigger: nil))
        }
    }

    /// The answer is in: the "Heard you" notification has done its job.
    static func clearHeard() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [heardNotification])
    }

    /// The hold was too short, or no words were heard.
    func missed() {
        guard chime else { return }
        let open = UIApplication.shared.applicationState == .active
        if open { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        let headphones = headphonesReady()
        if open || headphones { play(low, headphones: headphones) }
    }

    /// Reads an answer aloud if that's on and headphones are connected.
    func speak(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard speakAnswers, !text.isEmpty else { return }
        guard headphonesReady() else {
            log("Read aloud: skipped, no headphones (output: \(Self.outputs))")
            return
        }
        synthesizer.stopSpeaking(at: .immediate)
        log("Read aloud: speaking through \(Self.outputs)")
        let utterance = AVSpeechUtterance(string: String(text.prefix(600)))
        utterance.prefersAssistiveTechnologySettings = true
        synthesizer.speak(utterance)
    }

    // MARK: audio

    /// Switches to `.playback` and checks where sound would go: the route is only reliable once the app's
    /// own session is active. Stays active for headphones; turns off again for the speaker.
    private func headphonesReady() -> Bool {
        guard activate(headphones: true) else { return false }
        if Self.headphonesConnected { return true }
        if !synthesizer.isSpeaking { deactivate() }
        return false
    }

    private func play(_ data: Data?, headphones: Bool) {
        guard let data else { return }
        if !headphones, !activate(headphones: false) { return }
        do {
            player = try AVAudioPlayer(data: data)
            player?.volume = 0.6
            if player?.play() != true { log("Chime: didn't play (output: \(Self.outputs))") }
        } catch {
            log("Chime: \(error.localizedDescription)")
        }
        let duration = player?.duration ?? 0.3
        Task {
            try? await Task.sleep(for: .seconds(duration + 0.2))
            if !self.synthesizer.isSpeaking { self.deactivate() }
        }
    }

    /// Headphones: `.playback`, which plays over the silent switch. The speaker: `.ambient`, which doesn't.
    /// Both mix with whatever else is playing and duck it a little.
    private func activate(headphones: Bool) -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(headphones ? .playback : .ambient, mode: .spokenAudio,
                                    options: [.mixWithOthers, .duckOthers])
            try session.setActive(true)
            return true
        } catch {
            log("Audio: couldn't start (\(error.localizedDescription))")
            return false
        }
    }

    private func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.deactivate() }
    }

    static var outputs: String {
        AVAudioSession.sharedInstance().currentRoute.outputs.map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", ")
    }

    static var headphonesConnected: Bool {
        let ports: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .carAudio, .usbAudio]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { ports.contains($0.portType) }
    }

    /// A short two-note chime as a WAV, made in code so there's no audio file to ship.
    static func tone(_ frequencies: [Double], seconds: Double, rate: Double = 44_100) -> Data? {
        var samples: [Int16] = []
        for frequency in frequencies {
            let count = Int(seconds * rate)
            for i in 0..<count {
                let t = Double(i) / rate
                let envelope = min(1, Double(i) / (rate * 0.01)) * exp(-4 * t / seconds) // quick fade in, soft decay
                samples.append(Int16(sin(2 * .pi * frequency * t) * envelope * 0.5 * Double(Int16.max)))
            }
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate) * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(bytes)
        for sample in samples { append(sample) }
        return data
    }
}
