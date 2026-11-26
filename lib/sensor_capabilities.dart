import 'package:flutter/services.dart';

/// Hardware capability probe. Detection is separate from starting a sensor
/// session: a positive result means the platform exposes the capability,
/// not that Readlight is already receiving depth/gaze frames.
class SensorCapabilities {
  SensorCapabilities({
    this.platform = 'unknown',
    this.trueDepthFaceTracking = false,
    this.frontDepthOutput = false,
    this.depthFormats = const <String>[],
    this.rgbCameraFallback = true,
    this.note = 'Capability probe unavailable',
  });

  final String platform;
  final bool trueDepthFaceTracking;
  final bool frontDepthOutput;
  final List<String> depthFormats;
  final bool rgbCameraFallback;
  final String note;

  static const MethodChannel _channel =
      MethodChannel('com.mustafa.readlight/sensors');

  static Future<SensorCapabilities> detect() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getCapabilities',
      );
      if (result == null) return SensorCapabilities();
      return SensorCapabilities(
        platform: result['platform'] as String? ?? 'unknown',
        trueDepthFaceTracking:
            result['trueDepthFaceTracking'] as bool? ?? false,
        frontDepthOutput: result['frontDepthOutput'] as bool? ?? false,
        depthFormats: (result['depthFormats'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(growable: false),
        rgbCameraFallback: result['rgbCameraFallback'] as bool? ?? true,
        note: result['note'] as String? ?? '',
      );
    } on MissingPluginException {
      return SensorCapabilities(note: 'Native sensor probe not installed');
    } on PlatformException catch (error) {
      return SensorCapabilities(note: 'Sensor probe failed: ${error.code}');
    }
  }

  String get summary {
    if (trueDepthFaceTracking) {
      return 'ARKit / TrueDepth hardware detected · live eye tracking not active';
    }
    if (frontDepthOutput) {
      return 'Front depth hardware detected (${depthFormats.join(', ')}) · depth stream not active';
    }
    return 'RGB + ML Kit fallback · no front depth stream exposed';
  }

  Map<String, Object?> toJson() => {
        'platform': platform,
        'trueDepthFaceTracking': trueDepthFaceTracking,
        'frontDepthOutput': frontDepthOutput,
        'depthFormats': depthFormats,
        'rgbCameraFallback': rgbCameraFallback,
        'note': note,
      };
}
