# Readlight

**Adaptive-focus document reader for iOS and Android**

Readlight is a local-first reading app. It opens documents from the device or from a direct HTTPS link, stores imported files in an on-device library, and helps preserve reading continuity with a configurable focus band and dimmed surroundings.

Readlight is deliberately a focused reader, not a general-purpose AI research or knowledge-management platform. See [the product boundary](docs/PRODUCT_BOUNDARY.md) and [the split roadmap](docs/SPLIT_ROADMAP.md).

## Supported formats
- **Books and documents:** PDF, EPUB, DOCX, ODT, TXT, Markdown, HTML, and RTF.
- **Office files:** PPTX slide text and XLSX worksheet cell values.
- **Other text files:** CSV and JSON.
- **Images:** JPG, JPEG, PNG, and WebP, with OCR available.

PDFs retain their page layout and use the PDF viewer. Other document formats are converted to readable text inside Readlight; complex page layout, embedded images, charts, and some table formatting are not preserved. Older binary Office files such as DOC, XLS, and PPT are not supported in this build.

## Import and local library
- Browse supported files using the iOS or Android file picker.
- Paste a **direct HTTPS download link** to a supported document.
- Downloads are limited to 150 MB and saved in the app's persistent Readlight documents folder. A download can be cancelled at any time.
- Links and redirects must use HTTPS. Downloaded content is checked against its claimed file type, so a web page or sign-in page saved under a PDF name is rejected.
- Imported files are stored in the app library and remain available offline. Importing the same file again reuses the stored copy.
- Recently opened files are listed on the home screen. You can remove an item from the recent list or delete its local copy.
- Use the share action in a reader to export the original file through the system share sheet.

A web page or cloud-drive preview page is not necessarily a direct file link. The server must return a supported document file.

## Reading features
- PDF viewing with pinch zoom and page navigation.
- Adjustable focus band, surrounding dim level, and band height.
- Draggable focus guide and full-screen fit or landscape modes.
- Text reading for EPUB, DOCX, ODT, PPTX, XLSX, TXT, Markdown, HTML, RTF, CSV, and JSON.
- Per-paragraph text direction, including right-to-left Arabic paragraphs.
- Adjustable text size and reading controls for text-based documents.
- Reading progress: page for PDFs and approximate position for text documents.
- Screen-awake support while a document is open.
- Easy (5-second) or Hard (200-second) focus-guide intervals.
- Optional front-camera assistance using on-device face/head estimation. This is experimental, not precise pupil or word tracking.

## OCR
OCR recognizes text from scanned PDF pages and imported images using on-device Google ML Kit.

**Language limitation:** this build uses the Latin-script recognizer. It is suitable for English and other Latin-script text, but Arabic OCR is not included yet. OCR extracts text; it does not translate it.

## Camera tracking limitations
The camera assistance estimates reading movement from face/head landmarks. It is not true pupil tracking and does not identify the exact word being read. Eye-only movement, head pose, lighting, camera angle, and posture can affect the estimate.
- iOS checks whether ARKit face tracking is supported; live ARKit eye transforms are not connected.
- Android checks whether a front-facing Camera2 camera advertises depth output; it does not capture a depth stream.
- Fallback is RGB camera plus on-device ML Kit face/head estimation.

A positive hardware capability result must not be interpreted as active 3D eye tracking. Manual focus controls remain available. See [sensor architecture](docs/SENSOR_ARCHITECTURE.md).

## Product boundary and data exchange
Readlight remains useful without an account, API key, cloud AI service, or companion application. Cloud-based knowledge analysis, cross-book reasoning, MCP integrations, OAuth connections, and AI agents belong in a separate standalone application.

The apps will exchange versioned document identities and user annotations rather than sharing private application databases. See [the shared data contract](docs/SHARED_DATA_CONTRACT.md).

## Install
### Android
1. Download app-release.apk from the [latest Readlight release](https://github.com/MustafaAliraqi/readlight/releases/latest).
2. Open the APK and approve installation from that source if Android asks.
3. Camera access is only needed when you enable camera assistance.

Updating requires APKs signed with the same key. See [release signing](docs/RELEASE_SIGNING.md).

### iOS
The release contains Readlight-unsigned.ipa. It is an unsigned build, not an App Store-ready or directly installable IPA. Sign it with an Apple developer certificate and provisioning profile, or use a compatible sideloading workflow.

## Build from source
Requirements: Flutter 3.41.3, Android SDK/JDK 17 for Android builds, and macOS with Xcode for iOS builds.

    flutter create . --platforms=android,ios --org com.mustafa.readlight --project-name readlight
    flutter pub get
    flutter analyze
    flutter test
    flutter run

GitHub Actions runs analysis, tests, and Android/iOS builds. Successful pushes to main publish an Android APK and an unsigned iOS IPA as a GitHub Release. Commit pubspec.lock so dependency versions are consistent.

## Privacy
- Imported and downloaded documents are stored locally in the app's documents directory.
- OCR runs on-device; documents and recognized text are not uploaded by the OCR feature.
- Camera use is optional and starts only after the user enables it.
- Camera frames are processed locally.
- The direct-link downloader connects to the HTTPS URL supplied by the user.
- No account or analytics service is required.