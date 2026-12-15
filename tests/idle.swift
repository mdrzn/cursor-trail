import Foundation

@main struct RestartTests {
    @MainActor static func main() {
        var count = 0
        let gate = IdleRestart()
        gate.schedule(when: { true }) { count += 1 }
        gate.poll(enabled: false, idle: 60, blocked: false)
        gate.poll(enabled: true, idle: 29.9, blocked: false)
        gate.poll(enabled: true, idle: 120, blocked: true)
        gate.poll(enabled: true, idle: .infinity, blocked: false)
        precondition(count == 0)
        gate.poll(enabled: true, idle: 30, blocked: false)
        gate.poll(enabled: true, idle: 90, blocked: false)
        precondition(count == 1)
        gate.schedule(when: { true }) { count += 1 }
        gate.cancel()
        gate.poll(enabled: true, idle: 60, blocked: false)
        precondition(count == 1)
        print("Idle restart checks passed")
    }
}
