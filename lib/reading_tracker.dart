import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'dart:ui' show Size;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// Local, experimental head/eye-region proxy for vertical reading position.
/// ML Kit Face Detection does not expose pupil/iris gaze coordinates.
class ReadingTracker extends ChangeNotifier {
  CameraController? camera;
  final FaceDetector _detector = FaceDetector(options: FaceDetectorOptions(
    performanceMode: FaceDetectorMode.fast,
    enableLandmarks: true,
    // Contours are not used, and ML Kit advises against combining contour
    // detection with face tracking (tracking is also unnecessary here because
    // only the largest face of each frame is used).
    enableClassification: true,
  ));
  bool running = false, busy = false, calibrated = false, _disposed = false;
  String _lastStatus = '';
  double _lastFocus = -1;
  bool _lastCalibrated = false, _lastRunning = false;

  /// Camera frames arrive ~30 times a second. Only wake the UI when something
  /// the UI shows has actually changed.
  void _notify({bool force = false}) {
    if (_disposed) return;
    if (!force &&
        status == _lastStatus &&
        (_filtered - _lastFocus).abs() < 0.001 &&
        calibrated == _lastCalibrated &&
        running == _lastRunning) {
      return;
    }
    _lastStatus = status;
    _lastFocus = _filtered;
    _lastCalibrated = calibrated;
    _lastRunning = running;
    notifyListeners();
  }
  String status = 'Camera off';
  double _neutralPitch = 0, _filtered = 0.46;
  final List<double> _calibration = [];
  double get focusY => _filtered;

  Future<void> start() async {
    if (_disposed) return;
    try {
      final cams = await availableCameras();
      final front = cams.where((c) => c.lensDirection == CameraLensDirection.front);
      if (front.isEmpty) { status = 'No front camera'; _notify(); return; }
      final desc = front.first;
      calibrated = false;
      _calibration.clear();
      camera = CameraController(desc, ResolutionPreset.low, enableAudio: false,
          imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
              ? ImageFormatGroup.bgra8888 : ImageFormatGroup.nv21);
      await camera!.initialize();
      await camera!.startImageStream(_onFrame);
      running = true;
      status = 'Look at your usual reading position, then calibrate';
      _notify();
    } catch (e) {
      // stop() resets the status to 'Camera off', so set the real reason after.
      await stop();
      status = 'Camera unavailable: permission or device error';
      _notify(force: true);
    }
  }

  void calibrate() {
    _calibration.clear();
    calibrated = false;
    status = 'Hold your normal reading posture for 2 seconds';
    _notify(force: true);
    // Calibration samples are collected from subsequent frames.
  }

  Future<void> _onFrame(CameraImage image) async {
    if (busy || !running || camera == null) return;
    busy = true;
    try {
      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) return;
      final bytes = WriteBuffer();
      for (final plane in image.planes) { bytes.putUint8List(plane.bytes); }
      final rotation = InputImageRotationValue.fromRawValue(
        camera!.description.sensorOrientation) ?? InputImageRotation.rotation0deg;
      final input = InputImage.fromBytes(bytes: bytes.done().buffer.asUint8List(),
        metadata: InputImageMetadata(size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation, format: format, bytesPerRow: image.planes.first.bytesPerRow));
      final faces = await _detector.processImage(input);
      if (faces.isEmpty) { status = 'Face not visible — tracking paused'; _notify(); return; }
      final face = faces.reduce((a,b) => a.boundingBox.width > b.boundingBox.width ? a : b);
      final pitch = face.headEulerAngleX;
      final left = face.landmarks[FaceLandmarkType.leftEye];
      final right = face.landmarks[FaceLandmarkType.rightEye];
      final eyeVisible = left != null && right != null;
      if (pitch == null || !eyeVisible || face.leftEyeOpenProbability != null &&
          face.leftEyeOpenProbability! < 0.18) {
        status = 'Eyes/head not clear — hold still';
        _notify(); return;
      }
      if (!calibrated) {
        _calibration.add(pitch);
        if (_calibration.length >= 24) {
          _calibration.sort();
          _neutralPitch = _calibration[_calibration.length ~/ 2];
          calibrated = true;
          status = 'Tracking on · experimental';
        }
        _notify();
        return;
      }
      // Head pitch is a proxy for line movement, not direct eye gaze.
      final delta = (pitch - _neutralPitch).clamp(-18.0, 18.0).toDouble();
      final target = (0.46 + delta * 0.014).clamp(0.16, 0.84).toDouble();
      // Dead zone + exponential smoothing limits jitter and sudden jumps.
      if ((target - _filtered).abs() > 0.018) {
        _filtered += (target - _filtered) * 0.13;
        _filtered = _filtered.clamp(0.12, 0.88).toDouble();
      }
      status = 'Tracking on · head/eye estimate';
      _notify();
    } catch (_) {
      status = 'Tracking frame skipped';
      _notify();
    } finally { busy = false; }
  }

  Future<void> stop() async {
    running = false;
    try { if (camera?.value.isStreamingImages == true) await camera?.stopImageStream(); } catch (_) {}
    await camera?.dispose();
    camera = null;
    status = 'Camera off';
    _notify(force: true);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    _detector.close();
    super.dispose();
  }
}
