# Shared document data contract

This defines the first portable contract between Readlight and the future standalone knowledge app.

## Design rules
- The original file is authoritative and is never silently rewritten.
- Stable identity is the SHA-256 hash of exact source bytes, not its path or filename.
- File name, extension, local path, and import time are metadata, not identity.
- Anchors refer to the original document and must be validated when a new revision is imported.
- Page numbers are one-based; geometry uses normalized page coordinates from 0.0 to 1.0.
- Derived content identifies the source document and extraction/parser version.
- Unknown schema versions fail explicitly; consumers must not guess.

## Version 1 entities
### DocumentManifest
| Field | Meaning |
|---|---|
| schema_version | Contract version; currently 1 |
| document_id | sha256:<64 lowercase hex characters> |
| sha256 | SHA-256 of exact source bytes |
| file_name | Original display filename |
| format | Lowercase extension without a dot |
| byte_length | Source file size in bytes |

### DocumentAnchor
- page_number: one-based page number.
- block_id: block identifier within a particular extraction.
- start_offset / end_offset: character offsets within the referenced block.
- x, y, width, height: normalized page geometry.

An anchor is a locator, not a guarantee that the same passage exists in another revision. A changed document hash requires revalidation or re-anchoring.

### ReadingAnnotation
- id: annotation identifier.
- document_id: exact source document identity.
- anchor: location in the source document.
- quote: optional quote retained as a locator aid.
- note: user-authored note.
- created_at / updated_at: UTC timestamps.

## Future extension points
The knowledge app may add separate, versioned records for extracted blocks, OCR runs, embeddings, claims, evidence, and graph edges. These must not be mixed into user-authored annotations.

Any AI-generated claim must retain provenance: source document hash, source anchors, model/provider metadata where available, and whether it is a direct extraction or an inference.

## Exchange
Version 1 is JSON-serializable. A future export bundle should include the manifest, original source file or a user-approved reference, annotations JSON, and optional parser metadata.
Never include API keys, OAuth tokens, camera frames, or private model credentials in an exchange bundle.