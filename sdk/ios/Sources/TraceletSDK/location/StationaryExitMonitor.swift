import CoreLocation
import Foundation

/// One fixed anchor per low-power interval. The system region is supplementary:
/// the existing recording stream can provide independent evidence of an exit.
final class StationaryExitMonitor {
    private static let regionPrefix = "tracelet-stationary-exit-"
    private static let maxAnchorAge: TimeInterval = 120
    private static let maxCurrentFixAge: TimeInterval = 15

    private var latestAnchorCandidate: CLLocation?
    private(set) var anchor: CLLocation?
    private(set) var identifier: String?
    private var radius: CLLocationDistance = 0
    private var region: CLCircularRegion?

    func arm(radius: CLLocationDistance, manager: CLLocationManager, now: Date = Date()) {
        guard radius.isFinite, radius > 0, identifier == nil else { return }
        self.radius = radius
        let identifier = Self.regionPrefix + UUID().uuidString
        self.identifier = identifier
        // The cached point already passed the coordinate and accuracy checks.
        if let candidate = latestAnchorCandidate, (0...Self.maxAnchorAge).contains(now.timeIntervalSince(candidate.timestamp)) {
            setAnchor(candidate, identifier: identifier, manager: manager)
        }
    }

    func observe(_ location: CLLocation, manager: CLLocationManager, now: Date = Date()) -> String? {
        let maxAge = identifier == nil ? Self.maxAnchorAge : Self.maxCurrentFixAge
        let age = now.timeIntervalSince(location.timestamp)
        let accuracy = location.horizontalAccuracy
        guard (0...maxAge).contains(age), CLLocationCoordinate2DIsValid(location.coordinate),
              accuracy.isFinite, accuracy > 0 else { return nil }
        if #available(iOS 15.0, *), location.sourceInformation?.isSimulatedBySoftware == true { return nil }

        let previous = latestAnchorCandidate
        let canAnchor = accuracy <= 100
        if canAnchor, previous.map({ location.timestamp > $0.timestamp }) ?? true {
            latestAnchorCandidate = location
        }
        guard let identifier else { return nil }
        guard anchor != nil || canAnchor else { return nil }

        // An older fix from this recording can prove displacement even when it
        // is too old to place a system region at the start of this interval.
        if let reference = anchor ?? previous {
            guard location.timestamp > reference.timestamp else { return nil }
            let displacement = location.distance(from: reference) - reference.horizontalAccuracy - accuracy
            if displacement >= radius { return identifier }
        }
        if anchor == nil { setAnchor(location, identifier: identifier, manager: manager) }
        return nil
    }

    func disarm(manager: CLLocationManager, endingSession: Bool = false) {
        identifier = nil
        anchor = nil
        if let region {
            manager.stopMonitoring(for: region)
            TraceletLog.lifecycle("stationary exit: requested system region removal (id=\(region.identifier))")
        }
        region = nil
        if endingSession { latestAnchorCandidate = nil }
    }

    func ownsSystemRegion(_ region: CLRegion) -> Bool {
        identifier == region.identifier && self.region != nil
    }

    private func setAnchor(_ location: CLLocation, identifier: String, manager: CLLocationManager) {
        anchor = location
        guard manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse,
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self),
              radius >= 100, radius <= manager.maximumRegionMonitoringDistance else {
            TraceletLog.lifecycle("stationary exit: system region unavailable; using recording fixes")
            return
        }

        for oldRegion in manager.monitoredRegions
        where oldRegion.identifier.hasPrefix(Self.regionPrefix) && oldRegion.identifier != identifier {
            manager.stopMonitoring(for: oldRegion)
        }
        let region = CLCircularRegion(center: location.coordinate, radius: radius, identifier: identifier)
        region.notifyOnEntry = false
        self.region = region
        manager.startMonitoring(for: region)
        TraceletLog.lifecycle("stationary exit: requested system region (radius=\(radius)m)")
    }
}
