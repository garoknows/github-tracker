import Foundation
import SwiftUI
import Testing
@testable import TrackerKit

/// The text size chosen in iOS Settings enlarges the iPhone and iPad screens' text.
@Suite("Larger text")
struct LargerTextTests {
    @Test func theDefaultAndSmallerSizesKeepTheDesignSoNothingGoesUnder11Points() {
        for size in [DynamicTypeSize.xSmall, .small, .medium, .large] {
            #expect(PhoneLayout.textScale(size) == 1, "\(size)")
        }
    }

    @Test func largerSizesEnlargeStepByStepUpToALimit() {
        let sizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge, .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5]
        let scales = sizes.map(PhoneLayout.textScale)
        #expect(scales[1] > 1, "one step larger than the default must already be larger")
        for (a, b) in zip(scales, scales.dropFirst()) { #expect(b >= a) }
        #expect(PhoneLayout.textScale(.xxxLarge) >= 1.25)
        #expect(scales.max() == PhoneLayout.largestTextScale)
        #expect(PhoneLayout.textScale(.accessibility5) == PhoneLayout.largestTextScale)
    }
}
