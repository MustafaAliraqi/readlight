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
    if (trueDepthFaceTracking) return 'Apple TrueDepth face tracking available';
    if (frontDepthOutput) {
      return 'Front-camera depth output available (${depthFormats.join(', ')})';
    }
    return 'RGB camera tracking available; no front depth sensor exposed';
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
