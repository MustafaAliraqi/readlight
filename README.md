# Readlight

**Adaptive-focus PDF reader for iOS 16+ and Android**

Readlight dims the page around a movable reading band. Optional camera assistance estimates vertical reading movement from facial landmarks and head pitch.

## Current prototype
- Open local PDF files and read in-app.
- Drag the focus band; adjust its height and surrounding dim level.
- Toggle the front camera, view a small live preview, and calibrate your normal posture.
- On-device ML Kit face detection estimates reading-line movement; smoothing and a dead zone reduce jitter.
- Camera permission is opt-in. Frames are processed locally, not uploaded or stored.

## Sensor capability detection

Readlight now checks for iOS ARKit face-tracking / TrueDepth support and Android front-facing Camera2 depth output. The result is shown in the reader when camera tracking is enabled. This is hardware capability detection only: live ARKit eye transforms and Android depth-frame capture are not connected yet. Devices without front depth continue to use the RGB + ML Kit fallback. See [sensor architecture](docs/SENSOR_ARCHITECTURE.md).

## Honest tracking limitation
This version is a **head/eye-region proxy**, not precise pupil tracking. ML Kit Face Detection reports eye landmarks and head pose, but not iris gaze vectors. It can follow some head-assisted reading movement; it cannot consistently identify the exact word or paragraph, especially when only the eyes move. A future MediaPipe Face Landmarker/iris implementation and per-device calibration may improve this, but phone-camera gaze remains approximate.

## Build and install packages
GitHub Actions workflow `.github/workflows/build-mobile.yml` builds:
- Android release APK (directly installable after download; Android may ask to allow installation from the source).
- iOS unsigned IPA archive. **An unsigned IPA cannot be installed normally**; it must be signed with an Apple Development/Distribution certificate and a provisioning profile, or re-signed by a compatible sideloading tool.

Open the repository's **Actions → Build Readlight mobile packages → Run workflow** to start a build manually. Download each package from the completed run's **Artifacts** section. Pushes affecting app/workflow files also trigger the build.

## Local development
```sh
flutter create . --platforms=android,ios --org com.mustafa.readlight --project-name readlight
flutter pub get
flutter run
```

## Not yet implemented
PDF text extraction and paragraph snapping, OCR for scanned documents, true iris/pupil gaze tracking, signed iOS distribution, and real-device QA. The current code has not been validated on physical iOS/Android devices.
