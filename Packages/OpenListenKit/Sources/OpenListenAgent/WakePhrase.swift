import Foundation

/// How a command reached the assistant.
public enum CommandSource: String, Sendable, Codable {
    /// Held the Bee's button while speaking (event A002 pressed → released). The reliable path.
    case buttonHold
    /// Said the wake phrase and the live transcriber caught it.
    case wakePhrase
    /// Found in a transcript after the fact ("OK Vision, remind me..." said while recording). Queued
    /// for review, never run silently.
    case transcript
    /// Typed or spoken in the app.
    case app
    /// Said while the phone was locked: heard by Apple Speech as the recording ended, answered by notification.
    case lockedPhone
}

public struct DetectedCommand: Sendable, Hashable {
    public var phrase: String
    /// What came after the wake phrase.
    public var command: String
    /// Where in the text the wake phrase started (to find the audio offset).
    public var offset: Int
}

/// Finds "OK Vision, ..." in transcribed text. Speech recognition hears wake phrases in many ways
/// ("okay vision", "o.k. vision", "ok visions", "hey vision"), so the match works on normalized words
/// and allows a small edit distance on each word.
public struct WakePhraseDetector: Sendable {
    public var phrases: [[String]]
    /// Edits allowed per word, for words of 5+ letters.
    public var tolerance: Int

    public init(phrases: [String] = ["ok vision", "okay vision", "hey vision"], tolerance: Int = 1) {
        self.phrases = phrases.map { Self.words(in: $0).map(\.word) }
        self.tolerance = tolerance
    }

    /// The assistant's name as the wake word: "Vision" gives "ok vision", "okay vision", "hey vision".
    public init(name: String) {
        let lower = name.lowercased()
        self.init(phrases: ["ok \(lower)", "okay \(lower)", "hey \(lower)"])
    }

    /// The first wake phrase in `text` and the command after it, or nil.
    public func detect(in text: String) -> DetectedCommand? {
        detectAll(in: text).first
    }

    /// Every command in a longer transcript. Each command runs until the next wake phrase.
    public func detectAll(in text: String) -> [DetectedCommand] {
        let tokens = Self.words(in: text)
        var hits: [(start: Int, end: Int, phrase: [String])] = []
        var i = 0
        while i < tokens.count {
            if let phrase = phrases.first(where: { matches($0, tokens, at: i) }) {
                hits.append((i, i + phrase.count, phrase))
                i += phrase.count
            } else if let (phrase, count) = soundsLike(tokens, at: i) {
                hits.append((i, i + count, phrase))
                i += count
            } else {
                i += 1
            }
        }
        return hits.enumerated().compactMap { n, hit in
            let commandStart = hit.end < tokens.count ? tokens[hit.end].range.lowerBound : text.endIndex
            let commandEnd = n + 1 < hits.count ? tokens[hits[n + 1].start].range.lowerBound : text.endIndex
            // Drop the comma or colon after the wake phrase and a trailing full stop; keep a question mark.
            var command = text[commandStart..<commandEnd].trimmingCharacters(in: .whitespacesAndNewlines)
            while let first = command.first, ",:;.-".contains(first) { command = String(command.dropFirst()).trimmingCharacters(in: .whitespaces) }
            while let last = command.last, ",:;.-".contains(last) { command = String(command.dropLast()).trimmingCharacters(in: .whitespaces) }
            guard !command.isEmpty else { return nil }
            return DetectedCommand(
                phrase: hit.phrase.joined(separator: " "),
                command: command,
                offset: text.distance(from: text.startIndex, to: tokens[hit.start].range.lowerBound)
            )
        }
    }

    private func matches(_ phrase: [String], _ tokens: [(word: String, range: Range<String.Index>)], at index: Int) -> Bool {
        guard index + phrase.count <= tokens.count else { return false }
        for (offset, expected) in phrase.enumerated() {
            let heard = tokens[index + offset].word
            let allowed = expected.count >= 5 ? tolerance : 0
            if heard != expected, Self.editDistance(heard, expected) > allowed { return false }
        }
        return true
    }

    /// A greeting that sounds like "ok", "okay" or "hey", then the name, as one word or two. Speech
    /// recognition spells the greeting every which way ("Ocavision", "OkayVision", "Okey Vision"),
    /// so it's matched by sound; the name still has to match closely.
    private func soundsLike(_ tokens: [(word: String, range: Range<String.Index>)], at index: Int) -> ([String], Int)? {
        for phrase in phrases where phrase.count == 2 && Self.isGreeting(phrase[0]) {
            let name = phrase[1]
            let word = tokens[index].word
            if index + 1 < tokens.count, Self.isGreeting(word), nameMatches(tokens[index + 1].word, name) {
                return (phrase, 2)
            }
            // Run together: some greeting, then the name.
            for length in max(1, name.count - 1)...(name.count + 1) where length < word.count {
                let greeting = String(word.dropLast(length)), heard = String(word.suffix(length))
                if Self.isGreeting(greeting), nameMatches(heard, name) { return (phrase, 1) }
            }
        }
        return nil
    }

    private func nameMatches(_ heard: String, _ name: String) -> Bool {
        heard == name || (name.count >= 5 && Self.editDistance(heard, name) <= tolerance)
    }

    /// "ok", "okay" and "hey" however they were spelled: "oca", "okey", "o.k.", "hay". Not real words
    /// that come before "vision" in ordinary speech: "of", "on", "or", "di" (division), "pro", "re".
    static func isGreeting(_ word: String) -> Bool {
        let sound = word.replacingOccurrences(of: "ck", with: "k")
            .replacingOccurrences(of: "c", with: "k")
            .replacingOccurrences(of: "q", with: "k")
        if ["ok", "oka", "okay", "oke", "okey", "okai", "okeh", "hey", "hay", "hei", "heya"].contains(sound) { return true }
        return sound.count >= 3 && sound.first == "o" && editDistance(sound, "okay") <= 1
    }

    /// Lowercased words with their place in the original text. "o.k." and "OK" both become "ok".
    static func words(in text: String) -> [(word: String, range: Range<String.Index>)] {
        var out: [(String, Range<String.Index>)] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, range, _, _ in
            guard let word else { return }
            out.append((word.lowercased().replacingOccurrences(of: ".", with: ""), range))
        }
        // "o.k." splits into "o" and "k": join them back.
        var merged: [(word: String, range: Range<String.Index>)] = []
        for token in out {
            if token.0 == "k", let last = merged.last, last.word == "o" {
                merged[merged.count - 1] = ("ok", last.range.lowerBound..<token.1.upperBound)
            } else {
                merged.append((token.0, token.1))
            }
        }
        return merged
    }

    static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return previous[b.count]
    }
}
