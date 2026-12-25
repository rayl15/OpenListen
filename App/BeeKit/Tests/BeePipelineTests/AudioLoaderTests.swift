import AVFoundation
@testable import BeePipeline
import Foundation
import Testing

/// Two seconds of a 440 Hz tone, encoded as ADTS AAC at 16 kHz mono like the Bee's audio.
private func writeTone(to url: URL, seconds: Double = 2) throws {
    let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000,
    ]
    let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    let count = AVAudioFrameCount(seconds * 16_000)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
    buffer.frameLength = count
    for i in 0..<Int(count) {
        buffer.floatChannelData![0][i] = 0.3 * sin(2 * .pi * 440 * Float(i) / 16_000)
    }
    try file.write(from: buffer)
}

private func temporaryURL() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("openlisten-test-\(UUID().uuidString).aac")
}

@Test func findsADTSFrames() throws {
    let url = temporaryURL()
    defer { try? FileManager.default.removeItem(at: url) }
    try writeTone(to: url)
    let data = try Data(contentsOf: url)
    let offsets = ADTSFrames.offsets(in: data, limit: 1000)
    #expect(offsets.first == 0)
    #expect(offsets.count >= 30)
    #expect(ADTSFrames.offsets(in: data, limit: 3).count == 3)
    #expect(ADTSFrames.offsets(in: Data([0x00, 0x01, 0x02]), limit: 3).isEmpty)
}

/// Core Audio judges an ADTS file by its first frame and refuses some of the Bee's ('fmt?'). The loader
/// drops that frame, reads the rest, and keeps the original timing by putting silence in its place.
@Test func readsADTSWhoseFirstFrameCoreAudioRejects() throws {
    let good = temporaryURL(), bad = temporaryURL()
    defer {
        try? FileManager.default.removeItem(at: good)
        try? FileManager.default.removeItem(at: bad)
    }
    try writeTone(to: good)
    var data = try Data(contentsOf: good)
    let second = ADTSFrames.offsets(in: data, limit: 2)[1]
    var seed: UInt32 = 7
    for index in 7..<second { // scramble the first frame's payload, keep its header
        seed = seed &* 1_664_525 &+ 1_013_904_223
        data[index] = UInt8(truncatingIfNeeded: seed >> 24)
    }
    try data.write(to: bad)
    #expect(throws: (any Error).self) { try AVAudioFile(forReading: bad) }

    let original = try AudioLoader.samples(from: good)
    let repaired = try AudioLoader.samples(from: bad)
    #expect(abs(repaired.count - original.count) <= 1024)
    #expect(repaired.prefix(1024).allSatisfy { $0 == 0 })
    #expect(repaired.suffix(8000).reduce(0) { max($0, abs($1)) } > 0.1)

    // A span past the dropped frame lines up with the same span of the original.
    let span = TimeSpan(start: 1, end: 1.5)
    #expect(abs(try AudioLoader.samples(from: bad, in: span).count - 8000) <= 1024)
    // A span over the dropped frame starts with its silence.
    let opening = try AudioLoader.samples(from: bad, in: TimeSpan(start: 0, end: 0.5))
    #expect(abs(opening.count - 8000) <= 1024)
    #expect(opening.prefix(1024).allSatisfy { $0 == 0 })
}

@Test func reportsAFileThatIsNotAudio() throws {
    let url = temporaryURL()
    defer { try? FileManager.default.removeItem(at: url) }
    try Data(repeating: 0x42, count: 4096).write(to: url)
    #expect(throws: PipelineError.self) { try AudioLoader.samples(from: url) }
}

/// Reads a recording copied off a phone, to check a file the app couldn't process. Recordings are personal:
/// keep them out of the repo. `OPENLISTEN_AUDIO=/path/file.aac swift test --filter readsARecording`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["OPENLISTEN_AUDIO"] != nil))
func readsARecording() throws {
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["OPENLISTEN_AUDIO"]!)
    let samples = try AudioLoader.samples(from: url)
    #expect(samples.count > 16_000)
    #expect(samples.reduce(0) { max($0, abs($1)) } > 0.001)
}
