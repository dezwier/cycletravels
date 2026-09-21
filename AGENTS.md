# AGENTS.md

Guidance for AI agents and humans working in this repo. Keep this file short
and stable.

## Placeholders

While content is loading, always use a **pulsing in-place placeholder** that is
roughly the **same size and color** as the finished widget.

- Use `PulsePlaceholder` (`frontend/lib/shared/widgets/pulse_placeholder.dart`).
  Maps: `PulsePlaceholder.map()`. Images and cards: `PulsePlaceholder.image()`.
- Fill the slot. Do not use a spinner, a tiny centered icon, or a collapsed
  `SizedBox.shrink()` / empty `SizedBox.expand()`.
- Empty and error states after loading may stay static, still at the final size.
