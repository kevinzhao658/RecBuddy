import Testing
@testable import RecBuddy

struct RaceCountdownTests {
    private func make(_ date: String?, today: String = "2026-12-24", window: Int? = 2, name: String? = "Harbor City Half") -> RaceCountdown? {
        RaceCountdown(raceName: name, raceDate: date, windowWeeks: window, today: today)
    }

    @Test func turnsGreenInsideTheWindow() {
        #expect(make("2027-01-07")?.days == 14)
        #expect(make("2027-01-07")?.isClose == true)
        #expect(make("2027-01-08")?.isClose == false)
        #expect(make("2027-01-15", window: 3)?.isClose == false)
        #expect(make("2027-01-14", window: 3)?.isClose == true)
    }

    @Test func aNilWindowNeverTurnsGreen() {
        #expect(make("2026-12-25", window: nil)?.isClose == false)
    }

    @Test func raceDayAndAfter() {
        let day = make("2026-12-24")
        #expect(day?.days == 0)
        #expect(make("2026-12-23") == nil)
    }

    @Test func noRaceMeansNoCountdown() {
        #expect(make(nil) == nil)
        #expect(make("") == nil)
        #expect(make("soon") == nil)
    }

    @Test func theTextBesideTheHourglass() {
        #expect(make("2027-01-03")?.shortText == "10 days")
        #expect(make("2026-12-25")?.shortText == "1 day")
        #expect(make("2026-12-24")?.shortText == "Race day")
    }

    @Test func daysAcrossADaylightSavingChange() {
        #expect(make("2027-03-15", today: "2027-03-13")?.days == 2)         // clocks change Mar 14
        #expect(make("2026-11-02", today: "2026-10-31")?.days == 2)         // and Nov 1
    }

    @Test func speech() {
        #expect(make("2027-01-03")?.spokenText == "10 days until Harbor City Half")
        #expect(make("2026-12-25")?.spokenText == "1 day until Harbor City Half")
        #expect(make("2026-12-24")?.spokenText == "Race day: Harbor City Half")
        #expect(make("2027-01-03", name: nil)?.spokenText == "10 days until race day")
        #expect(make("2026-12-24", name: " ")?.spokenText == "Race day")
    }
}
