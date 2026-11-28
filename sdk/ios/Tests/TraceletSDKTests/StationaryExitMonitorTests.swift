import CoreLocation
import XCTest

@testable import TraceletSDK

final class StationaryExitMonitorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000)

    private func fix(_ latitude: Double, accuracy: Double = 10, offset: TimeInterval = 0) -> CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: 0),
            altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: 10,
            timestamp: now.addingTimeInterval(offset)
        )
    }

    func testFixedAnchorDisplacementSubtractsBothErrors() {
        let monitor = StationaryExitMonitor()
        let manager = CLLocationManager()
        XCTAssertNil(monitor.observe(fix(0, offset: -90), manager: manager, now: now))
        monitor.arm(radius: 1_000, manager: manager, now: now)
        XCTAssertNotNil(monitor.identifier)
        XCTAssertNil(monitor.observe(fix(0.01, accuracy: 200), manager: manager, now: now))
        XCTAssertNil(monitor.observe(fix(0.008), manager: manager, now: now))
        XCTAssertEqual(monitor.observe(fix(0.012), manager: manager, now: now), monitor.identifier)
        XCTAssertEqual(monitor.anchor?.coordinate.latitude, 0)
    }

    func testStaleAndUnusableFixesDoNotSetAnAnchor() {
        let monitor = StationaryExitMonitor()
        let manager = CLLocationManager()
        XCTAssertNil(monitor.observe(fix(0, offset: -121), manager: manager, now: now))
        monitor.arm(radius: 1_000, manager: manager, now: now)
        XCTAssertNil(monitor.anchor)
        XCTAssertNil(monitor.observe(fix(0, accuracy: 110), manager: manager, now: now))
        XCTAssertNil(monitor.anchor)
        XCTAssertNil(monitor.observe(fix(0, offset: -5), manager: manager, now: now))
        XCTAssertEqual(monitor.anchor?.coordinate.latitude, 0)
        XCTAssertNil(monitor.observe(fix(0.012, offset: -20), manager: manager, now: now))
    }

    func testFirstReliableFixAfterLongGapCanWakeBeforeSettingAnchor() {
        let monitor = StationaryExitMonitor()
        let manager = CLLocationManager()
        let beforeGap = fix(0, offset: -600)
        XCTAssertNil(monitor.observe(beforeGap, manager: manager, now: beforeGap.timestamp))
        monitor.arm(radius: 1_000, manager: manager, now: now)
        XCTAssertNil(monitor.anchor)

        XCTAssertNil(monitor.observe(fix(1.35, accuracy: 110), manager: manager, now: now))
        XCTAssertNil(monitor.observe(fix(1.35, offset: -16), manager: manager, now: now))
        XCTAssertNil(monitor.anchor)
        XCTAssertEqual(monitor.observe(fix(1.35), manager: manager, now: now), monitor.identifier)
        XCTAssertNil(monitor.anchor)
    }

    func testDisarmInvalidatesOldCycleAndStopDropsAnchorCandidate() {
        let monitor = StationaryExitMonitor()
        let manager = CLLocationManager()
        monitor.arm(radius: 0, manager: manager, now: now)
        XCTAssertNil(monitor.identifier)
        _ = monitor.observe(fix(0, offset: -1), manager: manager, now: now)
        monitor.arm(radius: 1_000, manager: manager, now: now)
        let previous = monitor.identifier
        monitor.disarm(manager: manager, endingSession: true)
        XCTAssertNil(monitor.observe(fix(0.012, offset: -121), manager: manager, now: now))
        monitor.arm(radius: 1_000, manager: manager, now: now)
        XCTAssertNotEqual(monitor.identifier, previous)
        XCTAssertNil(monitor.anchor)
    }
}
