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

    func testDisplacementUsesFixedAnchorAndSubtractsBothErrors() {
        let monitor = StationaryExitMonitor()
        XCTAssertFalse(monitor.observe(fix(0, accuracy: 30, offset: -3), stationary: false, radius: 500, now: now))
        XCTAssertFalse(monitor.observe(fix(0.003, offset: -2), stationary: true, radius: 500, now: now))
        XCTAssertFalse(monitor.observe(fix(0.0048, offset: -1), stationary: true, radius: 500, now: now))
        XCTAssertTrue(monitor.observe(fix(0.005, accuracy: 20), stationary: true, radius: 500, now: now))
    }

    func testOnlyAGpsQualityMovingFixCanBecomeAnchor() {
        let monitor = StationaryExitMonitor()
        XCTAssertFalse(monitor.observe(fix(0, accuracy: 51, offset: -5), stationary: false, radius: 500, now: now))
        XCTAssertFalse(monitor.observe(fix(0, offset: -4), stationary: true, radius: 500, now: now))
        XCTAssertFalse(monitor.observe(fix(0.01, offset: -3), stationary: true, radius: 500, now: now))
        XCTAssertFalse(monitor.observe(fix(0, offset: -2), stationary: false, radius: 500, now: now))
        XCTAssertFalse(monitor.observe(fix(0.01, accuracy: 51, offset: -1), stationary: false, radius: 500, now: now))
        XCTAssertTrue(monitor.observe(fix(0.01), stationary: true, radius: 500, now: now))
    }

    func testFirstFreshFixCanWakeAfterLongGap() {
        let monitor = StationaryExitMonitor()
        let beforeGap = fix(0, offset: -600)
        XCTAssertFalse(monitor.observe(beforeGap, stationary: false, radius: 500, now: beforeGap.timestamp))
        XCTAssertFalse(monitor.observe(fix(1.35, offset: -16), stationary: true, radius: 500, now: now))
        XCTAssertTrue(monitor.observe(fix(1.35), stationary: true, radius: 500, now: now))
    }

    func testResetClearsPreviousAnchor() {
        let monitor = StationaryExitMonitor()
        XCTAssertFalse(monitor.observe(fix(0, offset: -1), stationary: false, radius: 500, now: now))
        monitor.reset()
        XCTAssertFalse(monitor.observe(fix(0.01), stationary: true, radius: 500, now: now))
    }
}
