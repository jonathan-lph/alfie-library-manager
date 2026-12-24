import Testing
@testable import MediaCatalogueKit

@Suite struct CaptionSizeTests {
    @Test func stepsUpAndDownFromNormal() {
        #expect(CaptionSize.normal.percent == 100)
        #expect(CaptionSize.normal.scale == 1)
        #expect(CaptionSize.normal.larger.percent == 125)
        #expect(CaptionSize.normal.smaller.percent == 75)
        #expect(CaptionSize.normal.larger.smaller == .normal)
    }

    @Test func stopsAtTheLargestAndSmallest() {
        var size = CaptionSize.normal
        for _ in 0..<20 { size = size.larger }
        #expect(size.percent == 200)
        for _ in 0..<20 { size = size.smaller }
        #expect(size.percent == 50)
    }

    @Test(arguments: [(0, 50), (-10, 50), (110, 100), (130, 125), (9999, 200)])
    func anyOtherValueBecomesTheNearestStep(percent: Int, expected: Int) {
        #expect(CaptionSize(percent: percent).percent == expected)
    }
}
