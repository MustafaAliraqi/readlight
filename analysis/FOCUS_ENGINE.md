# Focus engine notes

## Initial behavior

The current UI implements a manually positioned horizontal focus band over the PDF viewport. Its coordinates are normalized to the viewport, so the control is independent of screen resolution.

## Paragraph-aware focus (next milestone)

- Obtain text selections and bounding boxes from the PDF text layer.
- Group adjacent text lines into paragraph candidates using line spacing, indentation, and column boundaries.
- Map text bounding boxes into the rendered page coordinate system, including zoom and page rotation.
- Track user reading position with a weighted state estimate: page scroll, selected/tapped text, recent focus, and optional calibrated camera signal.
- Only snap when the candidate confidence exceeds a threshold; otherwise retain manual focus.

## Camera limitations

A front camera does not directly return gaze coordinates. Face/eye landmarks are noisy, camera perspective differs from actual eye direction, and small text reading produces subtle eye movements. A reliable implementation requires per-user calibration, temporal filtering, quality checks, and explicit opt-in. Face ID is not exposed as an eye-tracking interface.

## Accessibility and interaction

Keep manual focus available at all times. Support reduced motion, screen-reader labels, a focus-off mode, and configurable overlay opacity. Do not claim medical benefits without clinical evidence.
