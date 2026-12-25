import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct AutoHideTests {
    private final class ManualTimer {
        private var action: (@MainActor () -> Void)?
        private(set) var delays: [Duration] = []
        var isRunning: Bool { action != nil }

        @MainActor func schedule(_ delay: Duration, _ action: @escaping @MainActor () -> Void) -> () -> Void {
            delays.append(delay)
            self.action = action
            return { self.action = nil }
        }

        @MainActor func runOut() {
            let action = action
            self.action = nil
            action?()
        }
    }

    private let timer = ManualTimer()
    private let point = CGPoint(x: 10, y: 10)

    private func started() -> AutoHide {
        let bar = AutoHide(schedule: timer.schedule)
        bar.start(pointer: point)
        return bar
    }

    @Test func showsAtFirstThenHidesOnce() {
        var hides = 0
        let bar = started()
        bar.onHide = { hides += 1 }
        #expect(bar.isShown)
        #expect(timer.delays == [AutoHide.delay])
        timer.runOut()
        #expect(!bar.isShown)
        #expect(hides == 1)
        #expect(!timer.isRunning)
    }

    @Test func movingThePointerShowsItAndStartsTheWaitAgain() {
        let bar = started()
        timer.runOut()
        bar.pointerMoved(to: CGPoint(x: 11, y: 10))
        #expect(bar.isShown)
        #expect(timer.isRunning)
        timer.runOut()
        #expect(!bar.isShown)
    }

    /// Views moving under a still pointer report it again.
    @Test func aPointerReportedWhereItWasHasNotMoved() {
        let bar = started()
        timer.runOut()
        bar.pointerMoved(to: point)
        #expect(!bar.isShown)
    }

    @Test func staysWhileInUse() {
        let bar = started()
        var inUse = true
        bar.isInUse = { inUse }
        timer.runOut()
        #expect(bar.isShown)
        #expect(timer.isRunning, "it asks again later")
        inUse = false
        timer.runOut()
        #expect(!bar.isShown)
    }

    @Test func aClickKeepsItButDoesNotBringItBack() {
        let bar = started()
        bar.clicked()
        #expect(timer.delays.count == 2)
        timer.runOut()
        bar.clicked()
        #expect(!bar.isShown)
        #expect(!timer.isRunning)
    }

    @Test func stoppedItIgnoresThePointer() {
        let bar = started()
        bar.stop()
        #expect(!bar.isShown)
        #expect(!timer.isRunning)
        bar.pointerMoved(to: .zero)
        #expect(!bar.isShown)
        bar.start(pointer: point)
        #expect(bar.isShown)
    }
}
