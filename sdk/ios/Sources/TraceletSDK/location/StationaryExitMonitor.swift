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
        self.identifier = Self.regionPrefix + UUID().uuidString
        if let candidate = latestAnchorCandidate, isAnchorCandidate(candidate, now: now) {
            setAnchor(candidate, manager: manager)
        }
    }

    func observe(_ location: CLLocation, manager: CLLocationManager, now: Date = Date()) -> String? {
        let maxAge = identifier == nil ? Self.maxAnchorAge : Self.maxCurrentFixAge
        guard isUsable(location, maxAge: maxAge, now: now) else { return nil }

        let previous = latestAnchorCandidate
        let canAnchor = location.horizontalAccuracy <= 100
        if canAnchor, previous.map({ location.timestamp > $0.timestamp }) ?? true {
            latestAnchorCandidate = location
        }
        guard let identifier else { return nil }
        guard anchor != nil || canAnchor else { return nil }

        // An older fix from this recording can prove displacement even when it
        // is too old to place a system region at the start of this interval.
        if let reference = anchor ?? previous {
            guard location.timestamp > reference.timestamp else { return nil }
            let displacement = location.distance(from: reference) - reference.horizontalAccuracy - location.horizontalAccuracy
            if displacement >= radius { return identifier }
        }
        if anchor == nil { setAnchor(location, manager: manager) }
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

    private func discardOrphanedRegions(manager: CLLocationManager) {
        for region in manager.monitoredRegions
        where region.identifier.hasPrefix(Self.regionPrefix) && region.identifier != identifier {
            manager.stopMonitoring(for: region)
        }
    }

    func systemExited(_ region: CLRegion) -> String? {
        self.region?.identifier == region.identifier ? identifier : nil
    }

    private func isUsable(_ location: CLLocation, maxAge: TimeInterval, now: Date) -> Bool {
        if #available(iOS 15.0, *), location.sourceInformation?.isSimulatedBySoftware == true { return false }
        let age = now.timeIntervalSince(location.timestamp)
        return age >= 0 && age <= maxAge && CLLocationCoordinate2DIsValid(location.coordinate)
            && location.horizontalAccuracy.isFinite && location.horizontalAccuracy > 0
    }

    private func isAnchorCandidate(_ location: CLLocation, now: Date) -> Bool {
        isUsable(location, maxAge: Self.maxAnchorAge, now: now) && location.horizontalAccuracy <= 100
    }

    private func setAnchor(_ location: CLLocation, manager: CLLocationManager) {
        anchor = location
        guard let identifier else { return }
        guard manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse,
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self),
              radius >= 100, radius <= manager.maximumRegionMonitoringDistance else {
            TraceletLog.lifecycle("stationary exit: system region unavailable; using recording fixes")
            return
        }

        discardOrphanedRegions(manager: manager)
        let region = CLCircularRegion(center: location.coordinate, radius: radius, identifier: identifier)
        region.notifyOnEntry = false
        self.region = region
        manager.startMonitoring(for: region)
        TraceletLog.lifecycle("stationary exit: requested system region (radius=\(radius)m)")
    }
}
