# My Indicators — Master Index

Taxonomy of the custom MQL5 indicator library under `MQL5\Indicators\MyIndicators`.

## Classification model (two axes)

The library is classified on **two axes**, and the order in which they are applied matters:

| Axis | Question | Groups |
| --- | --- | --- |
| **Subject** | What does the indicator *measure*? | `01`–`06`, `10` |
| **Role** | How does it relate to a measurement? | `07` display, `08` presentation, `09` tooling |

**Decision order: first role, then subject.**

1. Is it a pure consumer of other indicators' values (panel)? → `07`
2. Does it only change how price itself is presented? → `08`
3. Is it workflow tooling with no market measurement? → `09`
4. Otherwise → assign by **subject** (`01`–`06`, `10`).

A technique (smoothing, z-scoring, Chan O(1), MTF) never decides the group. It is recorded in the *Technique* column of the group `INDEX.md`.

## Group map

| Code | Folder | Subject / role | Members |
| --- | --- | --- | --- |
| `01` | `01_Trend` | Direction, state and strength of trend | 1 |
| `02` | `02_Momentum` | Speed and magnitude of price change | 1 |
| `03` | `03_Volatility` | Dispersion, envelopes, volatility regime | 10 |
| `04` | `04_Volume` | Participation: volume, flow, value-weighted price | 0 |
| `05` | `05_Statistics` | Relationships: coefficients, slopes, distributions | 7 |
| `06` | `06_Levels` | Reference prices and zones | 2 |
| `07` | `07_Panels` | Display of several measurements together | 6 |
| `08` | `08_Overlays` | Presentation of price itself | 0 |
| `09` | `09_Utilities` | Workflow tooling, no measurement | 0 |
| `10` | `10_Strength_Indices` | Cross-sectional strength series built from a basket | 1 |

## Rules (D1–D10)

| # | Rule |
| --- | --- |
| **D1** | Two axes, decision order role → subject (above). |
| **D2** | A group name is a **single noun naming the subject**. Technique words (*Smoothing*, *Oscillators*) and display words (*Dashboard*) are forbidden in folder and group names. |
| **D3** | **Subgroup threshold:** a subfolder is created once **≥4 members share a common subject**. Below that, the members table in `INDEX.md` is enough. |
| **D4** | `Authors\` is a **source collection outside the taxonomy**. The author is metadata (*Origin*), never a folder. Members are migrated into `01`–`10` by subject. |
| **D5** | `Quant\` is **legacy**: triage its members into `01`–`10` by subject; superseded or duplicated builds go to `_Archive`. |
| **D6** | Infrastructure folders use a leading underscore, one convention only: `_Archive`, `_Docs`, `_Sandbox`. (The earlier `99_Sandbox` plan is dropped.) |
| **D7** | Status vocabulary in every members table: `Stable` / `In development` / `Planned`. |
| **D8** | **Duplicate policy:** the copy inside the new group is canonical; the copy left in the legacy root or in `Quant\` is legacy → `_Archive`. |
| **D9** | Documentation naming: `<Indicator>_Documentation.md`. Legacy `*_Pro.md` and `*_Suite.md` are renamed during migration. |
| **D10** | Group codes `01`–`10` are the short form used in cross-references. |

## Naming conventions

Pattern: `Family[_Variant][_Scope][_Display]`

| Token | Meaning |
| --- | --- |
| `_Pro` | Production-grade implementation (buffers, EA-safe, documented) |
| `FX_` (prefix) | FX-specialised variant of a generic metric — EW G8 USD benchmark, automatic base/quote orientation |
| `_MTF` | Calculated on a higher timeframe than the chart |
| `_Oscillator` | Normalised separate-window signal form of a family member |
| `_PercentB` / `_PercentC` | Band or channel position normalised to 0..100 |
| `_Bands` / `_Channel` | Envelope geometry around price |
| `_Score` | Composite, bounded multi-factor score |
| `_Adaptive` | Parameters driven by a volatility or efficiency measure |
| `_Anchored` | Accumulation restarted from an anchor point |
| `_on_<base>` | Composite that runs on another indicator's series as its price source |
| `_Dashboard` | Multi-row panel (several metrics or several instruments) |
| `_Widget` | Compact readout of the same content |

Rules:

- **Two-tier products:** `<Metric>_Pro` (generic engine, arbitrary benchmark) and `FX_<Metric>_Pro` (FX-specialised, EW G8 USD benchmark) coexist by design — the `FX_` prefix marks a specialised application, not a duplicate.
- Version suffix is `_v2`, never `_Pro2`.
- No spaces, no parentheses, no `-b` variants.

## Two-tier FX convention

Formalised in `05_Statistics\INDEX.md`; it applies to any metric that can be measured against a benchmark:

| Tier | Benchmark | Orientation |
| --- | --- | --- |
| `<Metric>_Pro` | Arbitrary symbol or mode switch | As supplied |
| `FX_<Metric>_Pro` | Equal-Weighted G8 USD Index | Automatic base/quote alignment |

## Documentation layout

- Group descriptor: `<group folder>\INDEX.md` — English, definition + member list.
- Indicator detail: `<group folder>\<Indicator>_Documentation.md`.
- Cross-group documents (suites spanning more than one group): `_Docs\`.

## Shared engines

Indicators are thin presentation layers. The maths lives in `MQL5\Include\MyIncludes`:

- `*_Calculator.mqh` — rolling engines (Chan O(1) updates, warm-up/seed handling, forming-bar rule)
- `DataSync_Tools.mqh` — MTF Fast-Path synchronisation, history-gap and instrument-change guards

`#include <MyIncludes\...>` resolves against the MQL5 root, so moving `.mq5` files between group folders never breaks includes. Moving `.ex5` files **does** break chart attachments and any `iCustom("Indicators\\MyIndicators\\<folder>\\<name>")` string — those references must be updated first.

## Migration status

- The new structure is being populated progressively; new indicators are created directly inside their target group.
- The legacy flat root (~124 sources) and the `Authors\` / `Quant\` collections still hold the majority of the library.
- Subfolder level is created per group by rule **D3**, once the full re-categorised inventory is visible.
