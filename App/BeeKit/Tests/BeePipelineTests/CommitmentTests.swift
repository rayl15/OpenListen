import Foundation
import Testing
@testable import BeePipeline

@Suite struct DueDateTests {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }

    /// Thursday 24 December 2026, 10:00 in India.
    static let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 10))!

    func day(_ phrase: String) -> String? {
        guard let resolved = DueDate.resolve(phrase, from: Self.start, calendar: Self.calendar) else { return nil }
        let parts = Self.calendar.dateComponents([.month, .day, .hour, .minute], from: resolved.date)
        let time = resolved.hasTime ? String(format: " %02d:%02d", parts.hour!, parts.minute!) : ""
        return "\(parts.month!)/\(parts.day!)\(time)"
    }

    @Test func resolvesDaysFromTheConversation() {
        #expect(day("by Friday") == "12/25")
        #expect(day("tomorrow morning") == "12/25")
        #expect(day("kal") == "12/25")
        #expect(day("parso") == "12/26")
        #expect(day("Monday") == "12/28")
        #expect(day("next week") == "12/28")
        #expect(day("end of the month") == "12/31")
        #expect(day("in two days") == "12/26")
        #expect(day("today") == "12/24")
        #expect(day("Thursday") == "12/24")
        #expect(day("by the 15th") == "1/15")
        #expect(day("1st tak") == "1/1")
        #expect(day("by the 28th") == "12/28")
        #expect(day("within the week") == "12/25")
    }

    @Test func resolvesTimes() {
        #expect(day("at 5") == "12/24 17:00")
        #expect(day("tomorrow at 10:30 am") == "12/25 10:30")
        #expect(day("7 pm") == "12/24 19:00")
        #expect(day("by 9 am") == "12/25 09:00")
    }

    @Test func leavesVagueOnesAlone() {
        #expect(day("") == nil)
        #expect(day("soon") == nil)
        #expect(day("sometime") == nil)
    }

    @Test func findsAPhraseInALine() {
        #expect(DueDate.phrase(in: "main kal tak report bhej dunga") == "kal")
        #expect(DueDate.phrase(in: "I'll send it by Friday, promise") == "by Friday")
        #expect(DueDate.phrase(in: "sounds good") == nil)
    }
}

@Suite struct CommitmentCandidateTests {
    typealias Line = CommitmentExtractor.Line

    func kinds(_ lines: [Line]) -> [String] {
        CommitmentExtractor.candidates(in: lines).map { "\($0.line):\($0.kind.rawValue)" }
    }

    @Test func aFullPromiseIsMine() {
        let lines = [Line(speaker: "Sam", text: "Did you get a chance to look at the numbers?"),
                     Line(speaker: "Me", text: "Mostly. I'll send you the deck by Friday.")]
        #expect(kinds(lines) == ["1:myPromise"])
    }

    @Test func aShortYesTakesTheRequest() {
        let lines = [Line(speaker: "Priya", text: "Can you book the big room for Tuesday?"),
                     Line(speaker: "Me", text: "Sure, I'll do it after lunch.")]
        #expect(kinds(lines) == ["0:requestToMe"])
        let okay = [Line(speaker: "Dr. Mehta", text: "I want you to get a blood test done before the next visit."),
                    Line(speaker: "Me", text: "Okay doctor.")]
        #expect(kinds(okay) == ["0:requestToMe"])
    }

    @Test func theirAgreementIsWaitingOn() {
        let lines = [Line(speaker: "Me", text: "Can you pick up Arya from tuition?"),
                     Line(speaker: "Ananya", text: "Fine, I'll get her at seven.")]
        #expect(kinds(lines) == ["1:theirPromise"])
    }

    @Test func remindersAndHinglish() {
        #expect(kinds([Line(speaker: "Me", text: "remind me to renew the car insurance")]) == ["0:noteToSelf"])
        #expect(kinds([Line(speaker: "Me", text: "Haan, main kal tak report bhej dunga")]) == ["0:myPromise"])
        #expect(kinds([Line(speaker: "Me", text: "Main dawai ka order kar deta hoon")]) == ["0:myPromise"])
    }

    @Test func chatterAndHypotheticalsNeverReachTheModel() {
        let lines = [Line(speaker: "Neha", text: "If we ever go to Goa again I'll rent a scooter."),
                     Line(speaker: "Me", text: "Ha, yes."),
                     Line(speaker: "Kabir", text: "How was the weekend?"),
                     Line(speaker: "Me", text: "Lazy. Watched the cricket.")]
        #expect(kinds(lines).isEmpty)
    }

    @Test func nothingWhenTheWearerNeverSpeaks() async throws {
        let tv = [Line(speaker: "Speaker 2", text: "Call now and I'll send you a free gift!")]
        let found = try await CommitmentExtractor().commitments(in: tv, start: .now)
        #expect(found.isEmpty)
    }

    @Test func similarTasks() {
        #expect(CommitmentExtractor.similar("Complete the release notes", "Write the release notes") >= 0.6)
        #expect(CommitmentExtractor.similar("Book the cab", "Check the trail") < 0.6)
    }
}
