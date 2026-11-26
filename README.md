# Readlight

**Adaptive-focus PDF reader for Android and iOS**

Readlight keeps a movable reading band bright while dimming the rest of the PDF page. You can position the band manually or enable experimental camera assistance.

## What works

- Open local PDF files from the device's file picker.
- Read with pinch zoom and page navigation.
- Drag the focus band to follow the current line or paragraph.
- Adjust focus-band vertical position, height, and surrounding dim level with sliders.
- Enter immersive fullscreen in fit/current orientation or rotate to landscape; focus controls remain accessible.
- Optional front-camera assistance with on-device ML Kit face detection.
- Calibrate the camera estimate to your normal reading posture.
- Detect whether the device advertises supported face/depth hardware.
- Camera frames are processed locally; Readlight does not upload or store them.

## Camera tracking: read this before enabling

The broad-compatibility mode estimates vertical reading movement from **head pitch and eye-region landmarks**. It is not true pupil tracking and does not know the exact word being read. Eye-only movement, head movement, lighting, camera angle, and posture can affect the estimate. The camera preview label deliberately says **HEAD TRACKING**, not gaze tracking.

Hardware capability detection is separate from sensor streaming:

- **iOS:** Readlight checks whether ARKit face tracking is supported on the device. The app does not yet start an ARKit session or consume its 3D eye transforms.
- **Android:** Readlight checks whether a front-facing Camera2 camera advertises depth output. It does not yet capture depth frames. A rear ToF sensor is not treated as front-face depth.
- **Fallback:** RGB camera + ML Kit face/head estimation is used where available.

A positive hardware result must not be interpreted as active 3D eye tracking. Exact screen-gaze estimation would also require per-device calibration and physical-device validation. See [sensor architecture](docs/SENSOR_ARCHITECTURE.md).

## Install

### Android
1. Download `app-release.apk` from the [latest Readlight release](https://github.com/MustafaAliraqi/readlight/releases/latest).
2. Open the APK on the phone and approve installation from that source if Android asks.
3. Grant camera permission only if you choose to enable camera assistance.

### iOS
The release contains `Readlight-unsigned.ipa`. It is an **unsigned build**, not an App Store-ready or directly installable IPA. It must be signed with your Apple developer certificate and provisioning profile, or re-signed with a compatible sideloading workflow.

## Build from source

Requirements: Flutter 3.41.3, Android SDK/JDK 17 for Android builds, and macOS with Xcode for iOS builds.

```sh
flutter create . --platforms=android,ios --org com.mustafa.readlight --project-name readlight
flutter pub get
flutter analyze
flutter test
flutter run
```

GitHub Actions builds the Android release APK and unsigned iOS IPA on pull requests and on changes to the app. Successful pushes to `main` publish a GitHub Release automatically.

## Privacy and permissions

- PDF files are opened locally through the operating system file picker.
- Camera use is optional and starts only after the user taps the camera control.
- Camera frames are processed on-device by ML Kit.
- No account, analytics SDK, cloud upload, or network service is required by the reader.

## Reader updates (v0.3.2)

- Recently opened PDFs are saved in the app's local documents area.
- The reader offers an Easy (5-second) or Hard (200-second) focus-marker interval.
- The focus controls are presented in a draggable sheet.

## Release validation

Automated analysis, tests, and Android/iOS compilation run in GitHub Actions. These checks do not replace physical-device testing. Camera tracking has not been validated against reference gaze targets on a range of phones, and the iOS IPA remains unsigned.
