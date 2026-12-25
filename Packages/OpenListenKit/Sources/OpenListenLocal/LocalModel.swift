import CryptoKit
import Foundation

/// An open-weight model OpenListen can download and run on the phone. Weights are never part of the
/// app or the repository: the app fetches them from the publisher's page, at a pinned revision, and
/// checks them.
public struct LocalModel: Sendable, Hashable, Identifiable {
    public struct File: Sendable, Hashable {
        public var name: String
        public var bytes: Int64
        /// For the large files, so a damaged download is caught before MLX loads it.
        public var sha256: String?
    }

    public var id: String
    public var displayName: String
    /// One line for the settings screen.
    public var summary: String
    public var repository: String
    public var revision: String
    public var files: [File]
    public var license: String
    public var licenseURL: URL
    /// How much conversation OpenListen gives it. The model takes far more; the phone's memory is the limit.
    public var contextTokens: Int

    public var totalBytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    func url(of file: File) -> URL {
        URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(file.name)")!
    }

    /// Liquid AI's LFM3 1.7B, 4-bit MLX: about 1 GB, built for tool calling on phones.
    public static let lfm3 = LocalModel(
        id: "lfm3-1.7b-mlx-4bit",
        displayName: "LFM3 1.7B",
        summary: "Liquid AI's small open model, made for tool use on phones. About 1 GB.",
        repository: "LiquidAI/LFM3-1.7B-MLX-4bit",
        revision: "356383899812cb71b07f5a0620e0835d316aa3f4",
        files: [
            File(name: "config.json", bytes: 2_423),
            File(name: "generation_config.json", bytes: 328),
            File(name: "chat_template.jinja", bytes: 12_477),
            File(name: "special_tokens_map.json", bytes: 92),
            File(name: "tokenizer_config.json", bytes: 1_859),
            File(name: "tokenizer.json", bytes: 17_908_634,
                 sha256: "41927bd314d17d7d7fadb44e10cd0919f7b71528d7741596d8cbd15c6945ec44"),
            File(name: "model.safetensors.index.json", bytes: 50_700),
            File(name: "model.safetensors", bytes: 973_083_386,
                 sha256: "1be5bf672013cd91aa62148f77c5eea8d2784a95845d5fe826e08c7b84823815"),
            File(name: "LICENSE", bytes: 10_574),
        ],
        license: "LFM Open License 1.0: free to use, including commercially for anyone under US$10M annual revenue.",
        licenseURL: URL(string: "https://huggingface.co/LiquidAI/LFM3-1.7B-MLX-4bit/blob/main/LICENSE")!,
        contextTokens: 32_000
    )

    public static let all: [LocalModel] = [.lfm3]

    public static func named(_ id: String) -> LocalModel? { all.first { $0.id == id } }
}

public enum LocalModelError: Error, LocalizedError, Sendable {
    case download(String)
    case damaged(String)

    public var errorDescription: String? {
        switch self {
        case let .download(reason): "The download failed: \(reason)"
        case let .damaged(file): "\(file) arrived damaged. Try the download again."
        }
    }
}

/// Where downloaded models live: Application Support/Models, kept out of iCloud backups.
public enum LocalModelStorage {
    public static var root: URL {
        URL.applicationSupportDirectory.appending(path: "Models", directoryHint: .isDirectory)
    }

    public static func directory(for model: LocalModel) -> URL {
        root.appending(path: model.id, directoryHint: .isDirectory)
    }

    /// Every file there, at the expected size.
    public static func isInstalled(_ model: LocalModel) -> Bool {
        model.files.allSatisfy { size(of: directory(for: model).appending(path: $0.name)) == $0.bytes }
    }

    public static func remove(_ model: LocalModel) throws {
        let directory = directory(for: model)
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }

    /// Fetches what's missing, checks it, and reports progress from 0 to 1. Files already there at the
    /// right size are kept, so a download that stopped picks up at the next file.
    public static func download(_ model: LocalModel, progress report: @escaping @Sendable (Double) -> Void) async throws {
        // URLSession reports every few kilobytes: pass on whole tenths of a percent.
        let step = Throttle(report)
        let progress: @Sendable (Double) -> Void = { step.send($0) }
        let directory = directory(for: model)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var root = root
        try? root.setResourceValues(excluded)

        let total = Double(model.totalBytes)
        var done: Int64 = 0
        for file in model.files {
            try Task.checkCancellation()
            let destination = directory.appending(path: file.name)
            if size(of: destination) == file.bytes {
                done += file.bytes
                progress(Double(done) / total)
                continue
            }
            let before = done
            try await FileDownload(destination: destination) { received in
                progress(Double(before + min(received, file.bytes)) / total)
            }.run(model.url(of: file))
            guard size(of: destination) == file.bytes else {
                try? FileManager.default.removeItem(at: destination)
                throw LocalModelError.damaged(file.name)
            }
            if let expected = file.sha256, try sha256(of: destination) != expected {
                try? FileManager.default.removeItem(at: destination)
                throw LocalModelError.damaged(file.name)
            }
            done += file.bytes
            progress(Double(done) / total)
        }
    }

    static func size(of url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 8 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

final class Throttle: @unchecked Sendable {
    private let lock = NSLock()
    private var last = -1.0
    private let forward: @Sendable (Double) -> Void

    init(_ forward: @escaping @Sendable (Double) -> Void) { self.forward = forward }

    func send(_ value: Double) {
        let due = lock.withLock {
            guard value >= 1 || value - last >= 0.001 else { return false }
            last = value
            return true
        }
        if due { forward(value) }
    }
}

/// One file over URLSession with byte progress. The file is moved into place before the task ends.
final class FileDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let onBytes: @Sendable (Int64) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var failure: Error?

    init(destination: URL, onBytes: @escaping @Sendable (Int64) -> Void) {
        self.destination = destination
        self.onBytes = onBytes
    }

    func run(_ url: URL) async throws {
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                self.continuation = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        onBytes(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The temporary file is gone once this returns: move it now.
        if let status = (downloadTask.response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            failure = LocalModelError.download("the server answered \(status)")
            return
        }
        do {
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            failure = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let result = error ?? failure
        let continuation = continuation
        self.continuation = nil
        if let result { continuation?.resume(throwing: result) } else { continuation?.resume() }
    }
}
