# Readlight

**Adaptive-focus PDF reader for iOS 16+ and Android**

Readlight dims the surrounding page and keeps a reading region bright. The first version prioritizes reliable manual controls; camera-based gaze estimation is optional research, not a dependency.

## Product approach

- Manual focus window: move and resize the illuminated region. Works on every supported phone.
- PDF import: open a local PDF and read it inside the app.
- Adjustable dimming.
- Camera assist (planned, experimental): a selfie camera cannot reliably identify the exact paragraph being read. Any future assist must be confidence-aware and avoid abrupt jumps.
- Face ID is not a public eye-tracking API. The app will not access Face ID sensors or biometric templates.
- Scanned PDFs need OCR; that is not included in this initial scaffold.

## Platforms

Flutter targets **iOS 16+** and Android. PDF rendering uses `pdfx`; local file selection uses `file_picker`.

## Run

```sh
flutter pub get
flutter run
```

For iOS, set the deployment target to 16.0 or later in Xcode.

## Status

This is an initial app scaffold and reader interaction prototype, not a store-ready release. Paragraph extraction, OCR, accessibility testing, camera calibration, and device validation remain future work.

## Architecture

1. PDF renderer provides page content.
2. Focus controller maintains a normalized focus rectangle and dimming level.
3. Touch adjusts focus immediately.
4. A future text-layout/OCR module can snap focus to paragraph bounds.
5. A future camera module may suggest focus after calibration and opt-in; it must not take control when confidence is low.

## Privacy

The initial build requests no camera permission and processes no biometric data. Any future camera assist should be opt-in and process frames on-device.
