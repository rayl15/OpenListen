import AVFoundation
import WatchKit

/// The Watch's microphone. Records AAC at 16 kHz mono, the format the iPhone's pipeline reads, into an
/// outbox; the file leaves the outbox once the iPhone has it.
@MainActor
@Observable
final class Recorder {
    private(set) var kind: WatchRecording.Kind?
    private(set) var started: Date?
    /// 0…1, for the level meter.
    private(set) var level: Float = 0
    var error: String?

    private var recorder: AVAudioRecorder?
    private var file: URL?
    private var meter: Task<Void, Never>?

    var isRecording: Bool { kind != nil }

    func start(_ kind: WatchRecording.Kind) async {
        guard !isRecording else { return }
        error = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            error = "Allow the microphone for OpenListen in your Watch's Settings › Privacy."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            let start = Date.now
            let url = Outbox.url(for: WatchRecording(kind: kind, start: start, duration: 0))
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000,
                                           AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else { throw CocoaError(.fileWriteUnknown) }
            self.recorder = recorder
            file = url
            started = start
            self.kind = kind
            WKInterfaceDevice.current().play(.start)
            meter = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self, let recorder = self.recorder else { return }
                    recorder.updateMeters()
                    self.level = max(0, min(1, (recorder.averagePower(forChannel: 0) + 50) / 50))
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
        } catch {
            self.error = "Couldn't start recording: \(error.localizedDescription)"
            try? AVAudioSession.sharedInstance().setActive(false)
        }
    }

    /// Stops, and returns the file and what it is, for sending. Nothing for a slip of the finger.
    func stop() -> (file: URL, recording: WatchRecording)? {
        guard let recorder, let file, let kind, let started else { return nil }
        let duration = recorder.currentTime
        recorder.stop()
        meter?.cancel()
        self.recorder = nil
        self.file = nil
        self.kind = nil
        self.started = nil
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        WKInterfaceDevice.current().play(.stop)
        guard duration >= 0.7 else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        // The name carries what the recording is, so it can be sent again after a relaunch.
        let recording = WatchRecording(kind: kind, start: started, duration: duration)
        let named = Outbox.url(for: recording)
        try? FileManager.default.moveItem(at: file, to: named)
        return (named, recording)
    }
}

/// Recordings waiting for the iPhone, named `kind_start_duration.aac`.
enum Outbox {
    static let folder: URL = {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Outbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func url(for recording: WatchRecording) -> URL {
        let name = "\(recording.kind.rawValue)_\(Int(recording.start.timeIntervalSince1970 * 1000))_\(Int(recording.duration * 1000)).aac"
        return folder.appendingPathComponent(name)
    }

    /// Every finished recording still here, with what it is.
    static func waiting() -> [(file: URL, recording: WatchRecording)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file in
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "_")
            guard parts.count == 3, let kind = WatchRecording.Kind(rawValue: String(parts[0])),
                  let start = Double(parts[1]), let duration = Double(parts[2]), duration > 0 else { return nil }
            return (file, WatchRecording(kind: kind, start: Date(timeIntervalSince1970: start / 1000), duration: duration / 1000))
        }
    }
}
