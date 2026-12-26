import AVFoundation
import Foundation
import WatchConnectivity

/// The Watch's side of WatchConnectivity: sends recordings and taps, receives the to-dos.
@MainActor
@Observable
final class PhoneLink: NSObject {
    private(set) var snapshot = WatchSnapshot()
    /// Recordings on their way to the iPhone.
    private(set) var sending = 0
    /// Items acted on here, hidden until the iPhone sends the list again.
    private var handled: Set<String> = []

    var todos: [WatchSnapshot.Item] { snapshot.todos.filter { !handled.contains($0.id) } }
    var suggestions: [WatchSnapshot.Item] { snapshot.suggestions.filter { !handled.contains($0.id) } }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ file: URL, _ recording: WatchRecording) {
        guard WCSession.default.activationState == .activated else { return } // sent on activation
        WCSession.default.transferFile(file, metadata: recording.metadata)
        countTransfers()
    }

    func request(_ action: WatchRequest.Action, _ item: WatchSnapshot.Item) {
        handled.insert(item.id)
        WCSession.default.transferUserInfo(WatchRequest(action, id: item.id).userInfo)
    }

    private func apply(_ snapshot: WatchSnapshot) {
        self.snapshot = snapshot
        handled = []
    }

    #if DEBUG
    /// Debug builds can send an audio file as if just recorded (`OL_SEND_FILE`, `OL_SEND_KIND`: note or
    /// ask), to try the path to the iPhone in the simulators.
    private func sendTestFileIfAsked() {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["OL_SEND_FILE"] else { return }
        let kind = WatchRecording.Kind(rawValue: environment["OL_SEND_KIND"] ?? "") ?? .note
        let source = URL(fileURLWithPath: path)
        let duration = (try? AVAudioFile(forReading: source)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 1
        let recording = WatchRecording(kind: kind, start: .now.addingTimeInterval(-duration), duration: duration)
        try? FileManager.default.copyItem(at: source, to: Outbox.url(for: recording))
    }
    #endif

    /// Sends what's in the outbox and isn't already on its way (after a relaunch, or a failed transfer).
    private func resend() {
        let busy = Set(WCSession.default.outstandingFileTransfers.map(\.file.fileURL.lastPathComponent))
        for (file, recording) in Outbox.waiting() where !busy.contains(file.lastPathComponent) {
            WCSession.default.transferFile(file, metadata: recording.metadata)
        }
        countTransfers()
    }

    private func countTransfers() {
        sending = WCSession.default.outstandingFileTransfers.count
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let snapshot = WatchSnapshot(session.receivedApplicationContext)
        Task { @MainActor in
            if let snapshot { self.apply(snapshot) }
            #if DEBUG
            if state == .activated { self.sendTestFileIfAsked() }
            #endif
            if state == .activated { self.resend() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let snapshot = WatchSnapshot(context)
        Task { @MainActor in if let snapshot { self.apply(snapshot) } }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        // Delivered: the iPhone has its own copy. Failed: it stays in the outbox for the next try.
        if error == nil { try? FileManager.default.removeItem(at: fileTransfer.file.fileURL) }
        Task { @MainActor in self.countTransfers() }
    }
}
