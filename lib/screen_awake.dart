import 'package:flutter/services.dart';

/// Keeps the screen on while a reading session is open, so the focus guide's
/// slow steps (up to 200 seconds) are not interrupted by the screen timeout.
/// Uses the app's existing native channel; if the native side is unavailable
/// the call is ignored and the device's normal screen timeout applies.
class ScreenAwake {
  static const MethodChannel _channel = MethodChannel('com.mustafa.readlight/sensors');

  static Future<void> set(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('keepScreenOn', enabled);
    } on MissingPluginException catch (_) {
      return;
    } on PlatformException catch (_) {
      return;
    }
  }
}
