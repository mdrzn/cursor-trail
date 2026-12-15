import AppKit

/// Exists only while Sparkle has a verified update ready for installation.
@MainActor final class IdleRestart {
    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "restartWhenIdle") as? Bool ?? true
    }
    private var timer: Timer?
    private var install: (() -> Void)?

    func schedule(when safe: @escaping @MainActor () -> Bool, install: @escaping () -> Void) {
        cancel()
        self.install = install
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let idle = CGEventSource.secondsSinceLastEventType(
                    .combinedSessionState, eventType: CGEventType(rawValue: UInt32.max)!)
                self.poll(enabled: Self.enabled, idle: idle,
                          blocked: NSApp.modalWindow != nil || NSEvent.pressedMouseButtons != 0 || !safe())
            }
        }
        timer.tolerance = 2
        self.timer = timer
        // Default mode pauses while the user is tracking menus or dragging controls.
        RunLoop.main.add(timer, forMode: .default)
    }

    func poll(enabled: Bool, idle: TimeInterval, blocked: Bool) {
        guard enabled, idle.isFinite, idle >= 30, !blocked, let action = install else { return }
        cancel()
        action()
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        install = nil
    }
}
