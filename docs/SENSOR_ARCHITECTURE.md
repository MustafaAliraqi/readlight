# Readlight sensor architecture

## Capability detection in this release

Readlight probes hardware independently from the PDF reader:

- **iOS:** `ARFaceTrackingConfiguration.isSupported` reports whether ARKit face tracking is supported. On supported iPhone models this uses the TrueDepth front-facing system. This is a capability check only; this release does not yet start an ARKit session or consume its eye transforms.
- **Android:** Camera2 is queried for a **front-facing** camera advertising `REQUEST_AVAILABLE_CAPABILITIES_DEPTH_OUTPUT` and `DEPTH16` / `DEPTH_POINT_CLOUD` output. Rear depth sensors are deliberately not counted as front-face depth.
- **Fallback:** the existing Flutter camera + ML Kit face detector remains the broad-compatibility path. It estimates face landmarks and head pose; it does not provide calibrated 3D eye position or pupil gaze.

## Unified capability payload

The platform channel `com.mustafa.readlight/sensors` exposes:

- `platform`
- `trueDepthFaceTracking`
- `frontDepthOutput`
- `depthFormats`
- `rgbCameraFallback`
- `note`

Dart consumes this through `SensorCapabilities.detect()`. A capability flag must not be interpreted as a live sensor stream.

## Next implementation stage

1. iOS: create an ARKit `ARSession` with `ARFaceTrackingConfiguration`, then expose face transform, left/right eye transforms, and tracking state. Coordinate camera ownership with the existing Flutter camera preview (only one session should own the front camera at a time).
2. Android: where Camera2 reports front depth output, create a Camera2 capture session and consume depth frames. Most Android phones will not expose front-facing depth; do not infer it from a rear ToF camera.
3. Add a calibrated gaze estimator that maps eye orientation plus device/screen geometry to a screen coordinate. Depth alone cannot identify the viewed line.
4. Keep RGB/ML Kit as fallback and attach confidence and source metadata to every sample.

No claim of eye-gaze accuracy should be made until validated on physical devices and against known screen targets.
