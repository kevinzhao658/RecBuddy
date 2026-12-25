import Testing
@testable import RecBuddy

struct DialTests {
    @Test func roundingCarriesIntoTheWholeNumber() {
        #expect(DialMath.split(9.96) == (10, 0))
        #expect(DialMath.split(13.11) == (13, 1))
        #expect(DialMath.split(0) == (0, 0))
    }

    @Test func everyTenthRoundTrips() {
        for n in 0...1000 {
            let (w, t) = (n / 10, n % 10)
            #expect(DialMath.split(DialMath.join(whole: w, tenth: t)) == (w, t))
        }
    }

    @Test func paceMinutesCoverRunnersAndKeepOutliers() {
        #expect(DialMath.paceMinutes(unit: .mi, current: nil) == 3...20)
        #expect(DialMath.paceMinutes(unit: .mi, current: 25 * 60 + 10) == 3...25)
        #expect(DialMath.paceMinutes(unit: .mi, current: 2 * 60 + 50) == 2...20)
        #expect(DialMath.paceMinutes(unit: .km, current: nil) == 1...13)
    }

    @Test func kilometersSurviveBeingStoredInMiles() {
        for n in 1...1000 {
            let km = Double(n) / 10
            let stored = DialMath.miles(fromDial: km, unit: .km)
            #expect(DialMath.split(Units.fromMiles(stored, .km)) == (n / 10, n % 10))
        }
    }

    @Test func pacesPerKilometerSurviveToo() {
        for s in 112...780 {
            #expect(DialMath.dialPace(perMile: DialMath.perMile(fromDial: s, unit: .km), unit: .km) == s)
        }
    }

    @Test func loopingDialsLandOnTheRightNumber() {
        #expect(DialMath.loopStart(value: 7, count: 60) % 60 == 7)
        #expect(DialMath.loopStart(value: 0, count: 10) % 10 == 0)
    }
}
