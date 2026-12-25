import CoreGraphics
import Observation

/// Shows the full-screen player bar while the pointer moves, and hides it once the pointer has been still.
@MainActor
@Observable
public final class AutoHide {
    /// Returns a closure that cancels.
    public typealias Schedule = @MainActor (Duration, @escaping @MainActor () -> Void) -> () -> Void

    public static let delay: Duration = .seconds(3)

    public private(set) var isShown = false
    /// Asked when the time is up: while true it stays, and the wait starts again.
    @ObservationIgnored public var isInUse: () -> Bool = { false }
    @ObservationIgnored public var onHide: () -> Void = {}

    @ObservationIgnored private let schedule: Schedule
    @ObservationIgnored private var cancel: (() -> Void)?
    /// `nil` while stopped.
    @ObservationIgnored private var pointer: CGPoint?

    public init(schedule: @escaping Schedule = AutoHide.afterDelay) {
        self.schedule = schedule
    }

    public func start(pointer: CGPoint) {
        self.pointer = pointer
        isShown = true
        wait()
    }

    public func stop() {
        pointer = nil
        isShown = false
        cancel?()
        cancel = nil
    }

    /// The same position again is not a movement: views also report the pointer when they move under it.
    public func pointerMoved(to point: CGPoint) {
        guard let pointer, pointer != point else { return }
        self.pointer = point
        if !isShown { isShown = true }
        wait()
    }

    public func clicked() {
        if isShown { wait() }
    }

    private func wait() {
        cancel?()
        cancel = schedule(Self.delay) { [weak self] in self?.timeIsUp() }
    }

    private func timeIsUp() {
        cancel = nil
        if isInUse() {
            wait()
        } else {
            isShown = false
            onHide()
        }
    }

    public static func afterDelay(_ delay: Duration, _ action: @escaping @MainActor () -> Void) -> () -> Void {
        let task = Task { @MainActor in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { action() }
        }
        return { task.cancel() }
    }
}
