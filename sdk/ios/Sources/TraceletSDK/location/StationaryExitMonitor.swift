import CoreLocation
import Foundation

final class StationaryExitMonitor {
    private var anchor: CLLocation?

    func observe(
        _ location: CLLocation, stationary: Bool, radius: CLLocationDistance, now: Date = Date()
    ) -> Bool {
        let accuracy = location.horizontalAccuracy
        let age = now.timeIntervalSince(location.timestamp)
        guard (0...15).contains(age), CLLocationCoordinate2DIsValid(location.coordinate),
              accuracy.isFinite, accuracy > 0 else { return false }
        if #available(iOS 15.0, *), location.sourceInformation?.isSimulatedBySoftware == true { return false }

        if !stationary {
            if LocationEngine.isGpsFix(location), anchor.map({ location.timestamp > $0.timestamp }) ?? true {
                anchor = location
            }
            return false
        }
        guard let anchor, location.timestamp > anchor.timestamp else { return false }

        return location.distance(from: anchor) - anchor.horizontalAccuracy - accuracy > radius
    }

    func reset() {
        anchor = nil
    }
}
