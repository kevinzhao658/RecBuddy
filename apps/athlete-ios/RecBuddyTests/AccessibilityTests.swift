import Testing
import UIKit
@testable import RecBuddy

@Suite struct TextSizeTests {
    @Test func theFirstChoiceLeavesTheIPhonesSizeAlone() {
        #expect(TextSizeChoice.system.size(system: .small) == nil)
    }
    @Test func theOthersEnlargeText() {
        #expect(TextSizeChoice.larger.size(system: .large) == .extraExtraLarge)
        #expect(TextSizeChoice.largest.size(system: .large) == .accessibilityLarge)
    }
    @Test func aLargerIPhoneSettingAlwaysWins() {
        for choice in [TextSizeChoice.larger, .largest] {
            #expect(choice.size(system: .accessibilityExtraExtraLarge) == .accessibilityExtraExtraLarge)
        }
    }
}
