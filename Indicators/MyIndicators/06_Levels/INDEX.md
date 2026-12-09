# 06 — Levels

**Group code:** `06` · **Axis:** subject

**Definition:** indicators whose subject is a **reference price or price zone** — a level that later decisions are measured against.

## Definition

A member answers *"where"*: where the previous day closed, where last week's high sits, where the session opened, where market structure broke. The product is a **reusable price level, a band of levels or a zone**, valid beyond the bar that created it, normally exported as EA buffers so other programs can consume it as context.

Levels are context, not signals. A file may also colour or score its zone, but the primary product remains the level.

## Membership criteria

- Output is a price (or price zone) that can be referenced later, independently of the indicator's own momentum or volatility.
- Levels derive from calendar horizons, session/period boundaries, market structure or a profile.
- Expected to be consumed as context by EAs (`iCustom` buffers) or by other indicators.

## Not in this group

- Channel geometry derived from the symbol's own dispersion (N-bar range, StDev, ATR) → `03_Volatility`
- A level that is the by-product of a trend state (Supertrend line, Gann Hi-Lo) → `01_Trend`
- A level that is a volatility multiple used as a stop → `03_Volatility` (`Chandelier_Exit_*`)
- Relationship measured *against* a level or benchmark → `05_Statistics`
- **Strength/index time series built from a basket** → `10_Strength_Indices`
- Cosmetic chart decoration → `08_Overlays`

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `Previous_Highs_Lows_Pro` | Historical period highs, lows and equilibrium midpoints | Calendar-horizon scan (H1 / H4 / D1 / W1 / MN1 / Year), gradient levels, percentile liquidity areas, price-position filter | Chart overlay: level lines, midpoint (50%) lines, top/bottom percentile zones, 5 EA buffers (PrevHigh, PrevLow, TopZone, BtmZone, PrevMid) | `In development` | `Previous_Highs_Lows_Pro_Documentation.md` |
| `MSB_OB_Toolkit_Pro` | Market structure breaks and order-block zones | Pivot-based MSB detection with momentum z-score confirmation, order-block probability engine, Standard/Synthetic HA source, MTF Fast-Path | Chart overlay: MSB lines, order-block boxes, POC lines; hidden Data Window analytics (Reliability %, HP-OB count, active OBs, momentum Z) | `In development` | `MSB_OB_Toolkit_Pro_Documentation.md` |

## Housekeeping

- **`USD_Index_Pro` copies:** the indicator is now canonical in `10_Strength_Indices`. The `USD_Index_Pro.mq5`, `.ex5` and `_Documentation.md` still present in this folder are leftovers of a copy-not-move and must be deleted here (rule **D8**).
- **`MSB_OB_Toolkit_Pro2.ex5`** is an orphan binary with no matching source in this folder → `_Archive` or delete.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members |
| --- | --- |
| `Historical_Levels` | `Previous_Highs_Lows_Pro`, `PivotPoints_Pro`, `VWAP_History_Levels`, `Murrey_Math_Line_X` |
| `Session_Levels` | `SessionLevels_Pro`, `InitialBalance_Breakout_Pro`, `Session_Analysis_Pro`, `Session_Analysis_Single_Pro` |
| `Structure_Zones` | `MSB_OB_Toolkit_Pro`, `RejectionBlock_Pro`, `SpringUpthrust_Pro` (`Quant\`) |

## Boundary notes

- **Naming:** `Previous_Highs_Lows_Pro` must **not** receive an `_MTF` suffix. It is *multi-horizon* (each horizon computed on its own bars), not a higher-timeframe calculation of the current chart.
- **`Donchian_Channel_Pro`** (`03`) is bar-count based; `Previous_Highs_Lows_Pro` is calendar-horizon based.
- **Percentile Liquidity Areas** inside `Previous_Highs_Lows_Pro` are dual-natured: display says `06`, content is volume. Keep them here and tag as a composite overlay; move only if a standalone `Liquidity_Profile_Pro` is created in `04`.
- **`Currency_Strength_Pro` / `Global_Market_Strength_Pro`** are *not* levels — they are cross-sectional strength series → `10`.
- **`Market_Inspector_Pro`** reports levels *and* statistics → `07`, because the product is a panel.

## Related groups

- `10_Strength_Indices` — benchmark series and strength context.
- `03_Volatility` — dispersion-based contrast to structural levels.
- `04_Volume` — the volume content behind liquidity areas.
