import Foundation
import HealthCore
import WatchConnectivity

/// Sends a refresh timestamp to iPhone and receives the latest pulse
/// summary from iPhone. One delegate only for both directions.
final class WatchStatusBridge: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchStatusBridge()
    @Published private(set) var latestPulse: WatchPulseSync?

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
            if let payload = WatchPulseSync(applicationContext: WCSession.default.receivedApplicationContext) {
                latestPulse = payload
            }
        }
    }

    func sendRefreshDate(_ date: Date) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        try? WCSession.default.updateApplicationContext(["watchLastRefresh": date.timeIntervalSince1970])
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let payload = WatchPulseSync(applicationContext: applicationContext) else { return }
        DispatchQueue.main.async { self.latestPulse = payload }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        guard activationState == .activated,
              let payload = WatchPulseSync(applicationContext: session.receivedApplicationContext) else { return }
        DispatchQueue.main.async { self.latestPulse = payload }
    }
}
