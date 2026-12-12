/// Guarantees the overlay can never lock up the Mac.
///
/// While the overlay is up, a background thread checks that the main thread
/// answers. If it hasn't for `limit` seconds, the overlay panels are owned by a
/// hung process and would keep swallowing clicks, so the watchdog ends the
/// process: the panels vanish with it and the user gets their Mac back.
/// This is the fix for the original's worst public complaint (Setapp reviews,
/// Oct–Nov 2026: "locks the entire computer").

#if os(macOS)
import Foundation

final class Watchdog: @unchecked Sendable {

    private let limit: TimeInterval
    private let queue = DispatchQueue(label: "app.pixelme.watchdog", qos: .userInteractive)
    private let lock = NSLock()
    private var armed = false
    private var lastPong = Date()
    private var timer: DispatchSourceTimer?

    init(limit: TimeInterval = 2) {
        self.limit = limit
    }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.25, repeating: 0.25)
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    func arm() { lock.withLock { armed = true; lastPong = Date() } }
    func disarm() { lock.withLock { armed = false } }

    private func tick() {
        let (isArmed, stalledFor) = lock.withLock { (armed, Date().timeIntervalSince(lastPong)) }
        if isArmed && stalledFor > limit {
            NSLog("PixelMe watchdog: main thread unresponsive for %.1f s with the overlay up; exiting to release the screen.", stalledFor)
            _exit(3)
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lock.withLock { self.lastPong = Date() }
        }
    }
}
#endif
