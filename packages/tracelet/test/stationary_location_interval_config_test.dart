import 'package:flutter_test/flutter_test.dart';
import 'package:tracelet/tracelet.dart';
import 'package:tracelet_platform_interface/tracelet_platform_interface.dart';

void main() {
  test('defaults omit stationary interval from partial update fields', () {
    const android = AndroidConfig();
    expect(android.stationaryLocationUpdateInterval, 0);
    expect(android.toMap(), isEmpty);
    expect(android.toTlConfig().stationaryLocationUpdateInterval, isNull);
    expect(android.resolved().toTlConfig().stationaryLocationUpdateInterval, 0);
  });

  test('explicit options survive map and Pigeon round trips', () {
    const android = AndroidConfig(stationaryLocationUpdateInterval: 10000);
    final restored = AndroidConfig.fromMap(android.toMap());
    expect(restored, android);
    final wire = restored.toTlConfig();
    final decoded = TlAndroidConfig.decode(wire.encode());
    expect(decoded.stationaryLocationUpdateInterval, 10000);
    expect(android.copyWith(), android);
  });

  test('partial updates preserve options and explicit defaults reset them', () {
    const android = AndroidConfig(stationaryLocationUpdateInterval: 10000);
    expect(android.mergedWith(const AndroidConfig()), android);
    final reset = android.mergedWith(
      const AndroidConfig(stationaryLocationUpdateInterval: 0),
    );
    expect(reset.stationaryLocationUpdateInterval, 0);
    expect(reset.toMap(), {'stationaryLocationUpdateInterval': 0});
    expect(reset, isNot(const AndroidConfig()));
  });

  test('negative stationary intervals are rejected', () {
    expect(
      () => AndroidConfig(stationaryLocationUpdateInterval: -1),
      throwsAssertionError,
    );
  });
}
