# Readlight product boundary

## Product definition
Readlight is a focused, local-first document reader for iOS and Android. Its primary job is to import, open, display, and help a person continue reading a document comfortably and reliably.

The product promise: **Readlight preserves reading continuity and improves the act of reading; it is not a general-purpose knowledge-management system.**

## In scope
- Local document library and secure file import.
- Direct HTTPS document download with validation and cancellation.
- PDF page rendering and text-based reading for supported formats.
- OCR as a reading/import utility, with language support stated accurately.
- Focus band, dimming, typography, orientation, and reading controls.
- Reading progress, session recovery, and portable annotations.
- Optional on-device camera assistance, explicitly described as experimental head/face estimation rather than precise gaze tracking.
- Export and backup of user documents and annotations.

## Out of scope
These belong in a separate, standalone knowledge and AI application:
- Cross-book knowledge graphs and evidence graphs.
- Semantic research, synthesis, and cross-document reasoning.
- AI agents and cloud orchestration.
- MCP servers, OAuth integrations, and external knowledge connectors.
- Long-term personal knowledge memory and spaced-repetition systems.
- Research timelines, multi-document comparison, and AI-generated concept maps.

Readlight may expose an explicit share/export action or a documented integration contract. It must remain useful without the companion app, an account, an API key, or an internet connection.

## Engineering constraints
1. Local reading must never depend on cloud AI availability.
2. Camera frames and derived face/gaze measurements stay on-device by default.
3. Cloud processing is not added to the core reading path.
4. Every feature must have a useful manual fallback.
5. Imported source files remain unchanged; derived text and annotations are separate data.
6. Format limitations must be disclosed accurately.
7. A positive hardware capability probe is not evidence that a sensor stream or gaze tracking is active.

## Companion-app boundary
The future knowledge app is independent and can import files directly. Readlight is one possible source, never a prerequisite.
The apps share a versioned, portable document/annotation contract. They do not share mutable application databases or assume that both apps are installed.