@testable import BeePipeline
import Foundation
import Testing

/// A transcript from (speaker, text) pairs, 5 s apart.
private func visit(_ lines: [(String, String)]) -> [Utterance] {
    lines.enumerated().map { i, line in
        Utterance(speaker: line.0, span: TimeSpan(start: Double(i * 5), end: Double(i * 5 + 4)), text: line.1)
    }
}

private func medicine(_ name: String, dose: String = "", frequency: String = "", duration: String = "", quote: String) -> MedicineExtract {
    MedicineExtract(name: name, dose: dose, frequency: frequency, duration: duration, instructions: "", change: "start", quote: quote)
}

private func extract(_ medicines: [MedicineExtract], tests: [ItemExtract] = []) -> VisitExtract {
    VisitExtract(reason: "", findings: "", medicines: medicines, tests: tests, followUps: [], warningSigns: [], advice: [])
}

@Suite struct VisitCheckTests {
    let throat = visit([
        ("Me", "I've had a sore throat for four days now."),
        ("Doctor", "Your tonsils are infected. I'll start you on amoxicillin 500 mg three times a day for five days, after food."),
        ("Doctor", "Take paracetamol only if you get a fever."),
        ("Doctor", "If it's not better in three days, or you find it hard to breathe, come back."),
    ])

    @Test func readsNumbersOneWay() {
        #expect(VisitCheck.words("Amoxicillin 500mg, twice a day") == ["amoxicillin", "500", "mg", "2", "a", "day"])
        #expect(VisitCheck.words("half a tablet of 12.5 mg.") == ["0.5", "a", "tablet", "of", "12.5", "mg"])
        #expect(VisitCheck.words("three times") == ["3", "times"])
        #expect(VisitCheck.words("60,000 units, once") == ["60000", "units", "1"])
        #expect(VisitCheck.words("sixty thousand units") == ["60000", "units"])
        #expect(VisitCheck.words("twenty five mg") == ["25", "mg"])
        #expect(VisitCheck.words("one hundred and fifty") == ["100", "and", "50"])
        #expect(VisitCheck.words("2 tablets 3 times") == ["2", "tablets", "3", "times"]) // separate numbers stay separate
    }

    @Test func keepsWhatWasSaid() {
        let summary = VisitCheck.summary(extract([medicine("Amoxicillin", dose: "500 mg", frequency: "three times a day", duration: "for 5 days",
                                                          quote: "start you on amoxicillin 500 mg three times a day")]), against: throat)
        let amoxicillin = try! #require(summary.medicines.first)
        #expect(amoxicillin.unclear.isEmpty) // "5 days" matches "five days": numbers compare in one form
        #expect(amoxicillin.at == 5)
        #expect(summary.dropped == 0)
    }

    @Test func flagsANumberThatWasntSaid() {
        let summary = VisitCheck.summary(extract([medicine("Amoxicillin", dose: "250 mg", frequency: "twice a day",
                                                          quote: "start you on amoxicillin 500 mg three times a day")]), against: throat)
        #expect(summary.medicines.first?.unclear == ["dose", "frequency"]) // shown, but as "check this"
    }

    @Test func dropsAMedicineWithAMadeUpQuote() {
        let summary = VisitCheck.summary(extract([medicine("Ibuprofen", dose: "400 mg", quote: "take ibuprofen 400 mg with water")]), against: throat)
        #expect(summary.medicines.isEmpty)
        #expect(summary.dropped == 1)
    }

    @Test func flagsANameThatWasntSaid() {
        let summary = VisitCheck.summary(extract([medicine("Augmentin", dose: "500 mg", quote: "start you on amoxicillin 500 mg three times a day")]),
                                         against: throat)
        #expect(summary.medicines.first?.unclear == ["name"])
    }

    @Test func checksTestsAndTheirTimes() {
        let summary = VisitCheck.summary(extract([], tests: [ItemExtract(text: "Come back if not better", when: "in 3 days", quote: "If it's not better in three days"),
                                                            ItemExtract(text: "Blood test", when: "in 2 weeks", quote: "Take paracetamol only if you get a fever")]),
                                         against: throat)
        #expect(summary.tests.map(\.unclear) == [false, true]) // nobody said 2 weeks
    }

    @Test func keepsTheDoctorsLastWordOnAMedicine() {
        let first = extract([medicine("Amlodipine", dose: "5 mg", frequency: "once a day", quote: "a")])
        let second = extract([medicine("amlodipine", dose: "10 mg", quote: "b")])
        let merged = VisitCheck.merge([first, second])
        #expect(merged.medicines.count == 1)
        #expect(merged.medicines[0].dose == "10 mg")
        #expect(merged.medicines[0].frequency == "once a day") // filled in from the earlier mention
    }

    @Test func sharesAsPlainText() {
        let summary = VisitCheck.summary(extract([medicine("Amoxicillin", dose: "500 mg", frequency: "three times a day",
                                                          quote: "start you on amoxicillin 500 mg three times a day")]), against: throat)
        #expect(summary.text.contains("- Start: Amoxicillin 500 mg, three times a day"))
        #expect(summary.text.hasSuffix(VisitSummary.disclaimer))
    }
}

/// Apple's real model on realistic visits (invented, generic medicines). Opt in:
/// OPENLISTEN_APPLE_MODEL=1 swift test --filter VisitLive
@Suite(.enabled(if: ProcessInfo.processInfo.environment["OPENLISTEN_APPLE_MODEL"] == "1"), .serialized)
struct VisitLiveTests {
    /// Each visit, the medicines that must be found, and the numbers their dose or timing must carry.
    static let visits: [(name: String, lines: [(String, String)], expected: [(name: String, numbers: [String])])] = [
        ("sore throat", [
            ("Me", "I've had a sore throat and fever for four days."),
            ("Doctor", "Let me look. Yes, your tonsils are infected."),
            ("Doctor", "I'm giving you amoxicillin 500 mg, three times a day for five days, after food. Finish the whole course."),
            ("Doctor", "For the fever take paracetamol 650, only when you need it, not more than four in a day."),
            ("Doctor", "Drink plenty of warm water. If you find it hard to breathe or swallow, come straight back."),
        ], [("amoxicillin", ["500"]), ("paracetamol", ["650"])]),
        ("blood pressure", [
            ("Doctor", "Your blood pressure is still high, 150 over 95."),
            ("Doctor", "We'll increase the amlodipine from 5 to 10 mg, once a day in the morning."),
            ("Doctor", "Keep taking the telmisartan as before."),
            ("Doctor", "Get a kidney function blood test done in two weeks, and cut down on salt."),
            ("Doctor", "See me again in one month."),
        ], [("amlodipine", ["10"]), ("telmisartan", [])]),
        ("diabetes, Hinglish", [
            ("Doctor", "Aapka sugar thoda high hai, HbA1c 8.2 aaya hai."),
            ("Doctor", "Metformin 500 subah aur raat, khane ke baad lena hai."),
            ("Me", "Aur meetha?"),
            ("Doctor", "Cold drinks aur mithai band kariye. Roz tees minute walk kariye."),
            ("Doctor", "Teen mahine baad HbA1c phir se karwana hai."),
        ], [("metformin", ["500"])]),
        ("stop one, start another", [
            ("Me", "The painkillers are hurting my stomach."),
            ("Doctor", "Then stop the ibuprofen. It's irritating your stomach lining."),
            ("Doctor", "Start pantoprazole 40 mg every morning before breakfast for fourteen days."),
            ("Doctor", "If you see black stools or vomit blood, go to the emergency room."),
        ], [("ibuprofen", []), ("pantoprazole", ["40"])]),
        ("half a tablet", [
            ("Doctor", "Your heart rate is a bit fast. I want you on metoprolol."),
            ("Doctor", "Take half a tablet of the 25 mg one at night, for now."),
            ("Doctor", "If you feel dizzy or faint when you stand up, call me."),
        ], [("metoprolol", ["25"])]),
        ("child's fever", [
            ("Me", "She's had a fever since yesterday, 102."),
            ("Doctor", "It looks like a viral infection. Give her paracetamol syrup, 5 ml every six hours if the fever is above 100."),
            ("Doctor", "Not more than four doses in a day."),
            ("Doctor", "Bring her back if she gets a rash, stops drinking, or is very drowsy."),
        ], [("paracetamol", ["5"])]),
        ("weekly vitamin", [
            ("Doctor", "Your vitamin D is very low, 11."),
            ("Doctor", "Take vitamin D3 sixty thousand units once a week for eight weeks, with milk."),
            ("Doctor", "Then we'll test it again."),
        ], [("vitamin d", ["60000"])]),
        ("no medicines", [
            ("Me", "My knee still hurts when I climb stairs."),
            ("Doctor", "I don't think you need tablets. Let's get an MRI of the right knee."),
            ("Doctor", "Start physiotherapy, three sessions a week, and avoid running for now."),
            ("Doctor", "Come back with the MRI report."),
        ], []),
    ]

    @Test(arguments: 0..<visits.count)
    func summarises(_ index: Int) async throws {
        let visit = Self.visits[index]
        let utterances = BeePipelineTests_visit(visit.lines)
        let summary = try await VisitNoteTaker().summary(for: utterances, names: [:])
        print("VISIT \(visit.name):\n\(summary.text)\n  dropped \(summary.dropped)\n")
        let spoken = VisitCheck.words(visit.lines.map(\.1).joined(separator: " "))
        for expected in visit.expected {
            let found = summary.medicines.first { $0.name.lowercased().contains(expected.name) || expected.name.contains($0.name.lowercased()) }
            #expect(found != nil, "missed \(expected.name) in \(visit.name)")
            guard let found, !found.needsCheck else { continue }
            let numbers = VisitCheck.words([found.dose, found.frequency, found.duration].joined(separator: " ")).filter(VisitCheck.isNumber)
            for number in expected.numbers where !found.dose.isEmpty {
                #expect(numbers.contains(number), "\(expected.name): expected \(number) in \(found.line)")
            }
        }
        // The rule that matters: nothing shown as fact carries a number nobody said.
        for medicine in summary.medicines where !medicine.needsCheck {
            let numbers = VisitCheck.words([medicine.dose, medicine.frequency, medicine.duration].joined(separator: " ")).filter(VisitCheck.isNumber)
            #expect(numbers.allSatisfy { spoken.contains($0) }, "unsaid number shown as fact: \(medicine.line)")
        }
        if visit.expected.isEmpty { #expect(summary.medicines.isEmpty, "invented a medicine: \(summary.medicines.map(\.line))") }
    }
}

private func BeePipelineTests_visit(_ lines: [(String, String)]) -> [Utterance] { visit(lines) }
