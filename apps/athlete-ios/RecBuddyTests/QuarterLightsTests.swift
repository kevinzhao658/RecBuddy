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
    @Test func theLightTravelsSwellsAtTheDotsAndFades() {
        #expect(QuarterLights.brightness(at: 0, after: 0.6) == 0)   // the bar is still filling
        #expect(QuarterLights.brightness(at: 0.75, after: 1) == 0)
        #expect(QuarterLights.brightness(at: 0.25, after: 1.3) > 0.3)
        let peak = { (u: Double) in stride(from: 0, to: 4, by: 0.02).map { QuarterLights.brightness(at: u, after: $0) }.max()! }
        #expect(peak(0.5) > peak(0.375))
        #expect(peak(1) > 0.2)
        for u in [0, 0.25, 0.5, 0.75, 1] { #expect(QuarterLights.brightness(at: u, after: QuarterLights.seconds) < 0.02) }
    }
}
