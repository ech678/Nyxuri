---
name: m3-expressive
description: >-
  Use when designing, reviewing, refactoring, or implementing Material Design 3
  and M3 Expressive UI in Nyxuri Shell (QML): tokens, type scale, 10-step shape
  and optical roundness, motion springs (Expressive/Standard), state layers,
  component geometry, or anti-fake-material audits.
---

# Material 3 Expressive (Nyxuri Shell)

M3 Expressive is an evolution of M3 focused on attention, hierarchy, and usability.
Every expressive choice must guide attention to what matters; otherwise it is noise.

## Source Contract

1. Look up exact numeric values, token names, and component dp geometry in `./references/` before writing UI specs or QML tokens. Do not invent values from memory.
2. Separate official specs from local customization: label **From M3** vs **Nyxuri Variant** (e.g., user-adjustable `densityScale`, `cornerScale`, translucent/glass surfaces).
3. Official provenance and refresh scripts live in `./PROVENANCE.md` and `./scripts/`.

## Progressive-Disclosure References

Read only the file(s) needed for the current task:

| Need | Reference |
| --- | --- |
| Exact tokens: 10-step shape, 30-style type, springs, Bezier fallback, contrast | [tokens.md](./references/tokens.md) |
| Per-component dp geometry, heights, paddings, shapes, elevation | [component-tokens.md](./references/component-tokens.md) |
| Motion schemes (Expressive/Standard), spatial vs effects | [motion.md](./references/motion.md) · [transitions.md](./references/transitions.md) |
| 35 shapes, morphing, tension, optical roundness | [shape.md](./references/shape.md) |
| Baseline vs Emphasized typography & roles | [typography.md](./references/typography.md) |
| Color roles, tonal surfaces, pairing rules | [color.md](./references/color.md) · [color-schemes.md](./references/color-schemes.md) |
| Expressive tactics, foundations, interaction, layout | [expressive-tactics.md](./references/expressive-tactics.md) · [foundations.md](./references/foundations.md) · [interaction.md](./references/interaction.md) · [layout.md](./references/layout.md) |
| Component families | [buttons](./references/components/buttons.md) · [fabs](./references/components/fabs.md) · [bars](./references/components/bars.md) · [navigation](./references/components/navigation.md) · [containment](./references/components/containment.md) · [input](./references/components/input.md) · [feedback](./references/components/feedback.md) |
| Fake-Material & stitching-artifact audit | [anti-patterns.md](./references/anti-patterns.md) |

## Nyxuri QML Hard Rules (Phase 1+ primitives)

1. **Single Token Source**: Consume `M3Tokens` (`shell/commons/M3Tokens.qml`) for shape, spacing/padding (scaled by `densityScale`), 30-style type, tonal surface levels, and state opacity. Do not introduce new `Metrics.`, `Sizes.`, `Appearance.rounding`, or hardcoded `radius:` / `duration:`.
2. **Optical Roundness**: Nested containers never reuse parent radius; compute `M3Tokens.innerRadius(outerRadius, padding)`.
3. **Motion Split**: Consume `M3Motion` via `M3SpatialAnim` (position/size/radius; may overshoot) and `M3EffectsAnim` / `M3ColorAnim` (opacity/color; critically damped, never overshoot).
4. **Pure State Layers**: Use `M3Surface` + `M3StateLayer` (8% hover / 10% focus / 10% press / 16% drag). Never override state-layer opacity to `1.0` with pre-mixed `col*Hover` colors.
5. **Verify**: Run `python3 -m unittest tests/shell/ui/test_m3e_design_gates.py` and visually inspect Dark + Light offscreen renders via `ui-verify`.
