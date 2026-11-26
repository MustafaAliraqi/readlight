import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/sensor_capabilities.dart';

void main() {
  group('SensorCapabilities.summary', () {
    test('does not imply that ARKit eye tracking is already running', () {
      final value = SensorCapabilities(
        platform: 'ios',
        trueDepthFaceTracking: true,
      );
      expect(value.summary, contains('hardware detected'));
      expect(value.summary, contains('not active'));
    });

    test('reports front depth separately from an active stream', () {
      final value = SensorCapabilities(
        platform: 'android',
        frontDepthOutput: true,
        depthFormats: const ['DEPTH16'],
      );
      expect(value.summary, contains('DEPTH16'));
      expect(value.summary, contains('not active'));
    });

    test('clearly identifies the RGB fallback', () {
      final value = SensorCapabilities(platform: 'android');
      expect(value.summary, contains('RGB + ML Kit fallback'));
    });
  });
}
