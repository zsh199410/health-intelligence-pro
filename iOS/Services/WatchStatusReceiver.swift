import Foundation
import HealthCore
import WatchConnectivity

/// WatchConnectivity hub: receives Watch activity timestamps and sends the
/// latest pulse summary to the paired Watch app. One delegate only, so the
/// two directions never fight over WCSession.default.delegate.
final class WatchStatusReceiver: NSObject, WCSessionDelegate {
    static let shared = WatchStatusReceiver()
    private(set) var lastRefresh: Date?
    private var pendingPulse: WatchPulseSync?
    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    func sendPulse(rate: Double, tendency: String?, date: Date) {
        guard let payload = WatchPulseSync(rate: rate, tendency: tendency, date: date) else { return }
        pendingPulse = payload
        flushPulse()
    }
    private func flushPulse() {
        guard let pendingPulse, WCSession.isSupported(),
              WCSession.default.activationState == .activated else { return }
        try? WCSession.default.updateApplicationContext(pendingPulse.applicationContext)
    }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if let timestamp = applicationContext["watchLastRefresh"] as? Double {
            DispatchQueue.main.async { self.lastRefresh = Date(timeIntervalSince1970: timestamp) }
        }
    }
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        if activationState == .activated { flushPulse() }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
