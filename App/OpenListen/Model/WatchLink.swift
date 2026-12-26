import AVFoundation
import BeePipeline
import BeeProtocol
import Foundation
import OSLog
import SwiftData
import WatchConnectivity

/// The iPhone's side of the Apple Watch app. Recordings from the Watch become recordings here, processed
/// like the Bee's (a question for the assistant runs as soon as it arrives); your to-dos and suggestions
/// go to the Watch; taps there (done, add, dismiss) come back and are carried out here.
@MainActor
@Observable
final class WatchLink: NSObject {
    static let deviceID = "apple-watch"

    @ObservationIgnored private weak var store: BeeStore?
    private(set) var isPaired = false
    private(set) var isInstalled = false
    private(set) var lastRecording: Date?

    init(store: BeeStore) {
        self.store = store
        super.init()
    }

    func activate() {
        #if DEBUG
        receiveTestFileIfAsked()
        #endif
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    #if DEBUG
    /// Debug builds can take a file as if it came from the Watch (`OL_WATCH_FILE`, `OL_WATCH_KIND`: note or
    /// ask): file transfers between paired simulators don't arrive.
    private func receiveTestFileIfAsked() {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["OL_WATCH_FILE"] else { return }
        let kind = WatchRecording.Kind(rawValue: environment["OL_WATCH_KIND"] ?? "") ?? .note
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("watch-in-test.aac")
        try? FileManager.default.removeItem(at: copy)
        try? FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: copy)
        let duration = (try? AVAudioFile(forReading: copy)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 1
        Task {
            try? await Task.sleep(for: .seconds(3))
            await ingest(copy, WatchRecording(kind: kind, start: .now.addingTimeInterval(-duration), duration: duration))
        }
    }
    #endif

    // MARK: to the Watch

    /// Sends the current to-dos, suggestions and digest. Cheap: the Watch keeps only the latest.
    func push() {
        guard let store, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let context = store.container.mainContext
        let all = (try? context.fetch(FetchDescriptor<TodoItem>(sortBy: [SortDescriptor(\.created, order: .reverse)]))) ?? []
        let mine = all.filter { $0.state == .accepted && !$0.isWaitingOn }
            .sorted { a, b in
                if a.isOverdue != b.isOverdue { return a.isOverdue }
                switch (a.dueDate, b.dueDate) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                case (nil, _?): return false
                default: return a.created > b.created
                }
            }
        let inbox = all.filter { $0.state == .inbox }.sorted { ($0.firm ? 0 : 1) < ($1.firm ? 0 : 1) }
        var snapshot = WatchSnapshot()
        snapshot.todos = mine.prefix(15).compactMap(item)
        snapshot.suggestions = inbox.prefix(10).compactMap(item)
        snapshot.suggestionCount = inbox.count
        let today = Calendar.current.startOfDay(for: .now)
        snapshot.headline = (try? context.fetch(FetchDescriptor<DayNote>(predicate: #Predicate { $0.day == today })))?.first?.headline
        snapshot.assistantName = store.assistant.name
        try? session.updateApplicationContext(snapshot.context)
    }

    private func item(_ todo: TodoItem) -> WatchSnapshot.Item? {
        guard let id = try? JSONEncoder().encode(todo.persistentModelID).base64EncodedString() else { return nil }
        let detail = [todo.dueText, todo.origin].compactMap { $0 }.joined(separator: " · ")
        return WatchSnapshot.Item(id: id, task: todo.displayTask, detail: detail,
                                  quote: todo.quote.isEmpty ? nil : todo.quote, waitingOn: todo.isWaitingOn, overdue: todo.isOverdue)
    }

    // MARK: from the Watch

    private func handle(_ request: WatchRequest) {
        guard let store, let data = Data(base64Encoded: request.id),
              let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return }
        let found = try? store.container.mainContext.fetch(FetchDescriptor<TodoItem>(predicate: #Predicate { $0.persistentModelID == id })).first
        guard let todo = found else {
            push() // gone here: refresh the Watch
            return
        }
        switch request.action {
        case .done: store.setDone(todo, true)
        case .accept: store.accept(todo)
        case .dismiss: store.dismiss(todo, because: nil)
        }
    }

    /// A recording from the Watch, already moved out of WatchConnectivity's inbox.
    private func ingest(_ file: URL, _ recording: WatchRecording) async {
        guard let store else { return }
        defer { try? FileManager.default.removeItem(at: file) }
        let name = "watch-\(Int(recording.start.timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).aac"
        let destination = Library.recordings.appendingPathComponent(name)
        do {
            // Re-encoded as ADTS AAC at 16 kHz, like the Bee's, so cutting and playback work the same.
            let frames = try await Task.detached(priority: .userInitiated) { try WatchAudio.adts(from: file, to: destination) }.value
            let bytes = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int) ?? 0
            let segment = AudioSegment(watchFile: name, start: recording.start, frames: frames, bytes: bytes, sampleRate: AudioLoader.sampleRate)
            let context = store.container.mainContext
            context.insert(segment)
            try context.save()
            lastRecording = .now
            store.log(.audio, "Apple Watch: \(recording.kind == .ask ? "a question" : "a recording") of \(Format.duration(segment.duration))")
            if recording.kind == .ask {
                LockedListener.askedOnWatch(file: destination, start: recording.start, assistant: store.assistant) { [weak store] in store?.log(.other, $0) }
            } else if !store.isActive {
                LockedListener.recordingEnded(file: destination, seconds: segment.duration, start: recording.start, assistant: store.assistant) { [weak store] in store?.log(.other, $0) }
            }
            store.processWhenOpen()
        } catch {
            logger.error("Couldn't read a recording from the Watch: \(error.localizedDescription, privacy: .public)")
            store.log(.other, "Apple Watch: couldn't read a recording: \(error.localizedDescription)")
        }
    }

    private func refreshState() {
        let session = WCSession.default
        isPaired = session.isPaired
        isInstalled = session.isWatchAppInstalled
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.refreshState()
            self.push()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Switched to another Watch: talk to that one.
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.refreshState()
            self.push()
        }
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The file is deleted when this returns: move it first.
        guard let recording = WatchRecording(file.metadata) else {
            logger.error("A file from the Watch without recording metadata: \(String(describing: file.metadata), privacy: .public)")
            return
        }
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("watch-in-\(UUID().uuidString).aac")
        do {
            try FileManager.default.moveItem(at: file.fileURL, to: kept)
        } catch {
            logger.error("Couldn't keep a file from the Watch: \(error.localizedDescription, privacy: .public)")
            return
        }
        logger.info("Received a \(recording.kind.rawValue, privacy: .public) recording of \(recording.duration) s")
        Task { @MainActor in await self.ingest(kept, recording) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let request = WatchRequest(userInfo) else { return }
        Task { @MainActor in self.handle(request) }
    }
}

private let logger = Logger(subsystem: "dev.openlisten", category: "watch")

/// Watch audio into the Bee's format.
enum WatchAudio {
    /// Writes `source` as 16 kHz mono ADTS AAC at `destination`; returns its AAC frame count.
    nonisolated static func adts(from source: URL, to destination: URL) throws -> Int {
        let samples = try AudioLoader.samples(from: source)
        guard !samples.isEmpty, let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(AudioLoader.sampleRate), channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        try? FileManager.default.removeItem(at: destination)
        do {
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: AudioLoader.sampleRate,
                                           AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000]
            let file = try AVAudioFile(forWriting: destination, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        } // closed here, so the last frames are on disk
        let frames = ADTSFile.frames(in: try Data(contentsOf: destination)).count
        guard frames > 0 else { throw CocoaError(.fileWriteUnknown) }
        return frames
    }
}
