import CoreLocation
import Foundation

final class StationaryExitMonitor {
    private var anchor: CLLocation?

    func observe(
        _ locations: [CLLocation], stationary: Bool, threshold: CLLocationDistance, now: Date = Date()
    ) -> Bool {
        // Core Location delivers batches oldest first. Search only when choosing an anchor.
        let candidates = stationary ? locations.suffix(1) : locations[...]
        for location in candidates.reversed() {
            if let anchor, location.timestamp <= anchor.timestamp { break }

            let accuracy = location.horizontalAccuracy
            let age = now.timeIntervalSince(location.timestamp)
            guard (0...15).contains(age), CLLocationCoordinate2DIsValid(location.coordinate),
                  accuracy.isFinite, accuracy > 0 else { continue }
            if #available(iOS 15.0, *), location.sourceInformation?.isSimulatedBySoftware == true { continue }

            if stationary {
                guard let anchor else { return false }
                return location.distance(from: anchor) - anchor.horizontalAccuracy - accuracy > threshold
            }
            if LocationEngine.isGpsFix(location) {
                anchor = location
                break
            }
        }
        return false
    }

    func reset() {
        anchor = nil
    }
}
