# Readlight

**Adaptive-focus document reader for iOS and Android**

Readlight is a local-first reading app. It opens documents from the device or from a direct HTTPS link, stores imported files in an on-device library, and lets you keep a bright reading band while dimming the surrounding page.

## Supported formats

- **Books and documents:** PDF, EPUB, DOCX, ODT, TXT, Markdown, HTML, and RTF.
- **Office files:** PPTX slide text and XLSX worksheet cell values.
- **Other text files:** CSV and JSON.
- **Images:** JPG, JPEG, PNG, and WebP, with OCR available.

PDFs retain their page layout and use the PDF viewer. Other document formats are converted to readable text inside Readlight; complex page layout, embedded images, charts, and some table formatting are not preserved. Older binary Office files such as DOC, XLS, and PPT are not supported in this build.

## Import and local library

- Browse supported files using the iOS or Android file picker.
- Paste a **direct HTTPS download link** to a supported document.
- Downloads are limited to 150 MB and saved in the app's persistent `Readlight` documents folder. A download can be cancelled at any time.
- Links must be HTTPS, and so must every redirect they follow. The downloaded content is checked against the file type it claims to be, so a web page or sign-in page saved under a `.pdf` name is rejected instead of being stored.
- Imported files are moved into the same app library (no second copy is kept), so they remain available offline. Importing the same file again reuses the stored copy.
- Recently opened files are listed on the home screen. You can remove an item from the recent list or delete its local copy.
- Use the share action in a reader to export the original file through the system share sheet (including Save to Files where available).

A link to a web page or a cloud-drive preview page is not necessarily a direct file link. The server must return a supported document file; a page that is not a document is refused.

## Reading features

- PDF viewing with pinch zoom and page navigation.
- Adjustable focus band, surrounding dim level, and band height.
- Draggable focus guide and full-screen fit or landscape modes.
- Text reading for EPUB, DOCX, ODT, PPTX, XLSX, TXT, Markdown, HTML, RTF, CSV, and JSON. Documents are parsed in the background and shown in a lazily built list, so long books stay responsive.
- Per-paragraph text direction: an English document with a few Arabic words stays left-to-right, and Arabic paragraphs are right-to-left. Legacy Arabic text files (Windows-1256) and RTF files with Arabic text are read correctly.
- Adjustable text size and reading controls for text-based documents.
- Readlight remembers where you stopped: the page for PDFs, and the approximate position for text documents (very long documents are positioned by an estimate, so the spot can be slightly off).
- The screen stays on while a document is open, so slow focus-guide steps are not interrupted by the screen timeout.
- Easy (5-second) or Hard (200-second) focus-guide intervals.
- Optional front-camera assistance using on-device face/head estimation.

## OCR

OCR can recognize text from scanned PDF pages and imported images. Processing is performed on-device using Google ML Kit.

**Language limitation:** this build uses ML Kit's Latin-script recognizer. It is suitable for English and other Latin-script text, but Arabic OCR is not included yet. The OCR feature does not translate text; it extracts characters that the recognizer can read.

For a PDF, the OCR action processes all pages (one at a time, and it can be cancelled) and shows the recognized text in a copyable result window. For an image, open the image and tap **Recognize text in image**.

## Camera tracking: limitations

The camera assistance estimates reading movement from face/head landmarks. It is not true pupil tracking and does not identify the exact word being read. Eye-only movement, head pose, lighting, camera angle, and posture can affect the estimate.

- **iOS:** Readlight checks whether ARKit face tracking is supported. Live ARKit eye transforms are not connected.
- **Android:** Readlight checks whether a front-facing Camera2 camera advertises depth output. It does not capture a depth stream.
- **Fallback:** RGB camera plus on-device ML Kit face/head estimation.

A positive hardware capability result must not be interpreted as active 3D eye tracking. Manual focus controls remain available at all times. See [sensor architecture](docs/SENSOR_ARCHITECTURE.md).

## Install

### Android
1. Download `app-release.apk` from the [latest Readlight release](https://github.com/MustafaAliraqi/readlight/releases/latest).
2. Open the APK and approve installation from that source if Android asks.
3. Camera access is only needed when you enable camera assistance.

Updating over an installed copy requires that both APKs are signed with the same key. Release builds are signed with a fixed key once the signing secrets are configured (see [release signing](docs/RELEASE_SIGNING.md)); builds made before that was set up used a temporary key and must be uninstalled first, which also removes the on-device library.

### iOS
The release contains `Readlight-unsigned.ipa`. It is an **unsigned build**, not an App Store-ready or directly installable IPA. Sign it with an Apple developer certificate and provisioning profile, or use a compatible sideloading workflow.

## Build from source

Requirements: Flutter 3.41.3, Android SDK/JDK 17 for Android builds, and macOS with Xcode for iOS builds.

```sh
flutter create . --platforms=android,ios --org com.mustafa.readlight --project-name readlight
flutter pub get
flutter analyze
flutter test
flutter run
```

GitHub Actions runs analysis, tests, and Android/iOS builds. Successful pushes to `main` publish an Android APK and an unsigned iOS IPA as a GitHub Release. The release tag and title come from the `version:` in `pubspec.yaml`, and the release text from `.github/release-notes.md`; bump the version and update the notes for each release.

Commit `pubspec.lock` (the first CI run uploads it as the `pubspec-lock` artifact if it is missing) so dependency versions are the same on every build.

## Privacy

- Imported and downloaded documents are stored locally in the app's documents directory.
- OCR runs on-device; documents and recognized text are not uploaded by the OCR feature.
- Camera use is optional and starts only after the user enables it.
- Camera frames are processed locally.
- The direct-link downloader connects to the HTTPS URL supplied by the user.
- No account or analytics service is required.
