@testable import BeePipeline
import Testing

@Suite struct MedicineScheduleTests {
    typealias T = MedicineSchedule.Time

    @Test func timesADay() {
        #expect(MedicineSchedule.suggest(frequency: "three times a day", duration: "for five days")
            == MedicineSchedule(times: [T(8), T(14), T(20)], weekly: false, days: 5))
        #expect(MedicineSchedule.suggest(frequency: "twice a day", duration: "")?.times == [T(9), T(21)])
        #expect(MedicineSchedule.suggest(frequency: "once a day", duration: "for three days")?.times == [T(9)])
        #expect(MedicineSchedule.suggest(frequency: "2 times daily", duration: "")?.times == [T(9), T(21)])
        #expect(MedicineSchedule.suggest(frequency: "once daily", duration: "")?.times == [T(9)])
    }

    @Test func partsOfTheDay() {
        #expect(MedicineSchedule.suggest(frequency: "at night", duration: "")?.times == [T(21)])
        #expect(MedicineSchedule.suggest(frequency: "once a day in the morning", duration: "")?.times == [T(9)])
        #expect(MedicineSchedule.suggest(frequency: "every morning before breakfast", duration: "for fourteen days")
            == MedicineSchedule(times: [T(7, 30)], weekly: false, days: 14))
        #expect(MedicineSchedule.suggest(frequency: "subah aur raat", duration: "")?.times == [T(9), T(21)])
    }

    @Test func everyFewHours() {
        #expect(MedicineSchedule.suggest(frequency: "every six hours", duration: "")?.times == [T(0), T(6), T(12), T(18)])
        #expect(MedicineSchedule.suggest(frequency: "every 8 hours", duration: "")?.times == [T(6), T(14), T(22)])
    }

    @Test func weekly() {
        #expect(MedicineSchedule.suggest(frequency: "once a week", duration: "for eight weeks")
            == MedicineSchedule(times: [T(9)], weekly: true, days: 56))
    }

    @Test func nothingForWhenNeeded() {
        #expect(MedicineSchedule.suggest(frequency: "only when you need it, not more than four in a day", duration: "") == nil)
        #expect(MedicineSchedule.suggest(frequency: "only when needed", duration: "") == nil)
        #expect(MedicineSchedule.suggest(frequency: "", duration: "", instructions: "only if you get a fever") == nil)
    }

    @Test func courseLength() {
        #expect(MedicineSchedule.days(in: "for 5 days") == 5)
        #expect(MedicineSchedule.days(in: "for two weeks") == 14)
        #expect(MedicineSchedule.days(in: "one month") == 30)
        #expect(MedicineSchedule.days(in: "a week") == 7)
        #expect(MedicineSchedule.days(in: "teen mahine baad") == 90)
        #expect(MedicineSchedule.days(in: "for now") == nil)
    }
}
