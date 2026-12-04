Readlight 0.4.1 — reliability and performance fixes.

**Fixed**
- ODT documents no longer open empty.
- RTF files keep Arabic and other non-English text and their paragraph breaks.
- Legacy Arabic text files (Windows-1256) are no longer shown as garbled characters.
- The reading controls sheet sliders follow your finger.
- A camera error now shows the real reason instead of "Camera off".
- Face detection no longer enables unused contour tracking.

**Faster**
- Text documents are parsed in the background and shown in a lazily built list, so long books stay responsive.
- Camera tracking only refreshes the reader when something actually changed, instead of on every camera frame.
- Imported files are no longer stored twice.

**Safer downloads**
- Redirects must stay on HTTPS.
- A web page or sign-in page returned under a document link is refused.
- Downloads and PDF OCR can be cancelled.

**Reading**
- Readlight remembers where you stopped, and keeps the screen on while you read.
- Text direction is detected per paragraph.
- The recent list is stored by file name instead of absolute path (iOS can change the path after an app update).

**Builds**
- Releases can be signed with a fixed key, so updates install over older copies (see docs/RELEASE_SIGNING.md).
- The APK no longer bundles four unused ML Kit language models.

- Android: release APK for direct installation.
- iOS: unsigned IPA; signing and a provisioning profile are required before installation.
- Arabic OCR is still not included (ML Kit's on-device recognizer has no Arabic model).
- Camera assistance is experimental and is not precise pupil or screen-gaze tracking.
- iOS ARKit/TrueDepth and Android front-depth checks report hardware capability only; live 3D eye/depth streams are not connected.
- Automated analysis, tests, and platform compilation passed in CI. Physical-device camera validation remains outstanding.
