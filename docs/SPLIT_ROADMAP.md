# Split roadmap

## Track A — Readlight reader
1. Preserve the existing reader and supported import formats.
2. Keep cloud AI, MCP, OAuth, cross-book graphs, and research agents out of the reading runtime.
3. Introduce stable content identity and versioned portable annotations.
4. Improve reading-position estimation only behind confidence thresholds and manual controls.
5. Keep camera assistance optional, local, and explicitly experimental.
6. Expand tests around import validation, reading progress, OCR cancellation, and document anchors.
7. Validate Android and iOS builds and test on physical devices before claiming release readiness.

## Track B — Standalone knowledge application
1. Create a separate repository and independent product identity.
2. Accept documents directly; Readlight is an optional source.
3. Reuse the versioned document/annotation contract, not Readlight's UI or mutable local database.
4. Build ingestion, extraction provenance, search, and evidence records before graph visualization.
5. Add provider-neutral cloud AI routing only after the non-AI ingestion path works.
6. Add MCP as a tool/context integration protocol and OAuth only for explicit user-authorized services.
7. Add budgets, task queues, cancellation, retries, provider fallback, and privacy controls before broad AI workflows.

## Shared principles
- Neither app requires the other.
- Keep source documents immutable.
- Keep user-authored notes distinct from machine-generated claims.
- Cloud AI is opt-in and replaceable.
- Do not claim precise eye tracking from face/head landmarks.