import Testing
@testable import RecBuddy

@Suite struct QuarterLightsTests {
    @Test func aWeekIsCompleteOnceItsPlannedMilesAreRun() {
        #expect(QuarterLights.complete(done: 35, planned: 35))
        #expect(QuarterLights.complete(done: 41, planned: 35))
        #expect(QuarterLights.complete(done: 34.96, planned: 35))   // shows as 35.0
        #expect(!QuarterLights.complete(done: 34.9, planned: 35))
        #expect(!QuarterLights.complete(done: 5, planned: 0))
    }
    @Test func onlyTheRunThatFillsTheBarPlaysIt() {
        #expect(QuarterLights.plays(landing: 5, done: 35, planned: 35))
        #expect(!QuarterLights.plays(landing: 5, done: 30, planned: 35))
        #expect(!QuarterLights.plays(landing: 3, done: 38, planned: 35))   // already full
        #expect(!QuarterLights.plays(landing: 0, done: 35, planned: 35))
    }
    @Test func theLightSwellsAtTheDots() {
        for quarter in [0.25, 0.5, 0.75] {
            #expect(QuarterLights.brightness(at: quarter) > QuarterLights.brightness(at: quarter - 0.125) + 0.1)
            #expect(QuarterLights.brightness(at: quarter) <= 1)
        }
        #expect(QuarterLights.brightness(at: 0) >= 0.5)
    }
    @Test func itBurstsAsTheLightReachesTheEnd() {
        for bar in [300.0, 362] {
            let front = (QuarterLights.burst(width: bar) - QuarterLights.wait) / QuarterLights.pace * bar - Double(QuarterLights.spill)
            #expect(front >= bar && front < bar * 1.24)   // the end is lit, and the brightest part hasn't passed
            #expect(QuarterLights.burst(width: bar) + 1.5 < QuarterLights.seconds)
        }
    }
    @Test func itLastsUntilTheLongestTailHasLeft() {
        let bar = 340.0, size = bar + 2 * Double(QuarterLights.spill), tail = (2.2 + 0.24) * bar
        #expect(QuarterLights.wait + (size + tail) / bar * QuarterLights.pace < QuarterLights.seconds)
    }
}
