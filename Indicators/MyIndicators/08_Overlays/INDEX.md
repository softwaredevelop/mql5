# 08 — Overlays

**Group code:** `08` · **Axis:** role (presentation)

**Definition:** indicators whose subject is the **presentation of price itself** — chart transforms and display-layer modifiers that change how candles and price are drawn, without producing a market measurement.

## Definition

A member rewrites the chart's own price representation: synthetic Heikin-Ashi candles, filtered or smoothed candle bodies, chart colouring, renko-like constructions. The product is *how price looks*, not a signal, a level or a statistic. A consumer may read the transformed price, but the transform introduces no new interpretation of its own.

## Membership criteria

- Output replaces or decorates the price series itself (candles, bars, price colouring).
- No meaningful standalone signal buffer besides the transformed OHLC.
- Interpretability is visual, or as an alternative price source for other indicators.

## Not in this group

- Anything that computes a value *from* price → its subject group (`01`–`06`)
- Momentum rendered in the main chart window → `02_Momentum` (e.g. `MACD_Chart_Overlay`)
- Level overlays produced as part of a structure/session tool → `06_Levels`
- Workflow tooling → `09_Utilities`

## Members

**No member migrated yet.** Candidates in the legacy root: `Chart_HeikinAshi`, `Chart_HeikinAshi_Objects` (both documented as `*_Documentation.md`).

Note: Synthetic / Heikin-Ashi price sourcing is an **input option** in many indicators (`InpSourcePrice = PRICE_CLOSE_STD | HA`). That is a per-indicator technique, not a reason to classify the indicator here — an indicator that merely *offers* HA stays in its subject group.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members |
| --- | --- |
| `Candle_Transforms` | `Chart_HeikinAshi`, `Chart_HeikinAshi_Objects` |
| `Price_Filters` | Planned: filtered / smoothed candle display |
| `Chart_Styling` | Planned: background and session shading themes |

## Boundary notes

- `Chart_HeikinAshi_Objects` draws HA candles as chart objects instead of modifying the chart series; both variants belong here because the product is the price representation.
- If a future indicator builds a *complete alternative bar model* consumed as infrastructure by other products, it may be promoted to `09` — decision deferred until such a product exists.

## Related groups

- `09_Utilities` — infrastructure-grade tooling.
- `02_Momentum`, `06_Levels` — frequent consumers of synthetic HA price sources.
