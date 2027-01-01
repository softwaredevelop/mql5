# 06 — Levels

**Group code:** `06` · **Axis:** subject

**Definition:** indicators whose subject is a **reference price or price zone** — a level that later decisions are measured against.

## Definition

A member answers *"where"*: where the previous day closed, where last week's high sits, where the session opened and where its structural boundaries lie, where market structure broke. The product is a **reusable price level, a band of levels or a zone**, valid beyond the bar that created it, normally exported as EA buffers so other programs can consume it as context.

Levels are context, not signals. A file may also colour or score its zone, but the primary product remains the level.

## Membership criteria

- Output is a price (or price zone) that can be referenced later, independently of the indicator's own momentum or volatility.
- Levels derive from calendar horizons, session/period boundaries, market structure or a profile.
- Expected to be consumed as context by EAs (`iCustom` buffers) or by other indicators.

## Not in this group

- Envelope geometry derived from the symbol's own dispersion (N-bar range, StDev, ATR, regression residuals) → `03_Volatility`
- A level that is the by-product of a trend state (Supertrend line, Gann Hi-Lo) → `01_Trend`
- A level that is a volatility multiple used as a stop → `03_Volatility` (`Chandelier_Exit_*`)
- Relationship measured *against* a level or benchmark → `05_Statistics`
- **Strength/index time series built from a basket** → `10_Strength_Indices`
- A live, continuously recomputed value series (rolling VWAP, session VWAP curves) → `04_Volume`
- Cosmetic chart decoration → `08_Overlays`

## Subgroup labelling policy

The **Subgroup** column is a **logical label only**. Every member sits flat in `06_Levels\`; subfolders are introduced in bulk once a subgroup reaches the D3 threshold (≥4 members with a common subject).

## Members

| Indicator | Subgroup (planned) | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- | --- |
| `Previous_Highs_Lows_Pro` | `Historical_Levels` | Historical period highs, lows and equilibrium midpoints | Calendar-horizon scan (H1 / H4 / D1 / W1 / MN1 / Year), gradient levels, percentile liquidity areas, price-position filter | Chart overlay: level lines, midpoint (50%) lines, top/bottom percentile zones; 5 EA buffers (PrevHigh, PrevLow, TopZone, BtmZone, PrevMid) | `In development` | `Previous_Highs_Lows_Pro_Documentation.md` |
| `MSB_OB_Toolkit_Pro` | `Structure_Zones` | Market structure breaks and order-block zones | Pivot-based MSB detection with momentum z-score confirmation, order-block probability engine, Standard/Synthetic HA source, MTF Fast-Path | Chart overlay: MSB lines, order-block boxes, POC lines; hidden Data Window analytics (Reliability %, HP-OB count, active OBs, momentum Z) | `In development` | `MSB_OB_Toolkit_Pro_Documentation.md` |
| `Session_Analysis_Single_Pro` | `Session_Levels` | Intraday session structure for a single market: structural High/Low boundaries, equilibrium mean, regression trend and session VWAP | Four user-defined broker-time sub-sessions (Pre / Core / Post / Full Day); session boxes as chart objects; arithmetic mean; least-squares regression line; O(1) incremental VWAP with alternating odd/even buffers to avoid cross-session joins; object-change guards and no synchronous `ChartRedraw`; Standard or Heikin-Ashi candles; `VOLUME_TICK` / `VOLUME_REAL` routing | Chart window: session high/low boxes, mean lines, regression trendlines, gapped VWAP curves; 8 VWAP buffers (Pre / Core / Post / Full + segmented variants) | `Stable` (v2.10) | `Session_Analysis_Single_Pro_Documentation.md` |

## Composite composition

Some members draw chart objects and expose buffers at the same time. The `#property` block shows **only the buffers**, so a composite must declare its components explicitly (rule **D11**). The primary product decides the group; the other components are recorded here.

| Indicator | Component | Would live in, on its own |
| --- | --- | --- |
| `Session_Analysis_Single_Pro` | Session High/Low boxes (structural S/R) | `06_Levels` |
| | Session mean price (equilibrium) | `06_Levels` |
| | Session VWAP curves (gapped, alternating buffers) | `04_Volume` |
| | Session least-squares regression line | `01_Trend` |
| `Previous_Highs_Lows_Pro` | Previous highs / lows / midpoints | `06_Levels` |
| | Percentile liquidity areas | `06_Levels` (tagged composite; `04` only if a standalone `Liquidity_Profile_Pro` is created) |
| `MSB_OB_Toolkit_Pro` | MSB lines, order-block zones, POC lines | `06_Levels` |
| | Momentum Z confirmation and reliability analytics | `02_Momentum` / `05_Statistics` (technique, not product) |

## Housekeeping

- **Documentation drift:** `Session_Analysis_Single_Pro_Documentation.md` describes **v2.00** while the source is **v2.10** ("Centered OLS, gap-safe sessions, throttled redraw, instance isolation"). The centred OLS and gap-safe session handling are not documented yet.
- **Legacy duplicate:** an older `Session_Analysis_Single_Pro` (12 289 B, 2026-09-27) may still sit in the `MyIndicators` root → `_Archive` (rule D8).
- **`MSB_OB_Toolkit_Pro2.ex5`** was an orphan binary; removed during the December cleanup.

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Members on disk | Intended members |
| --- | --- | --- |
| `Session_Levels` | `Session_Analysis_Single_Pro` | `Session_Analysis_Pro` (multi-market form, root), `SessionLevels_Pro`, `InitialBalance_Breakout_Pro` |
| `Structure_Zones` | `MSB_OB_Toolkit_Pro` | `RejectionBlock_Pro`, `SpringUpthrust_Pro` (`Quant\`) |
| `Historical_Levels` | `Previous_Highs_Lows_Pro` | `PivotPoints_Pro`, `VWAP_History_Levels`, `Murrey_Math_Line_X` |

## Boundary notes

- **`Session_Analysis_Single_Pro` is not `04_Volume`,** although eight of its buffers are VWAP: the VWAP is one reference *inside* the session frame. The product is the session structure (boxes + mean), which is why it lives here.
- **`Session_Analysis_Single_Pro` is not `07_Panels`:** it draws chart objects and buffers, it does not tabulate values. Panels display measurements; this file makes them.
- **The name is correct as it stands.** "Session Analysis" describes the session-frame product; a rename to a VWAP-style name would misrepresent it.
- **Naming:** `Previous_Highs_Lows_Pro` must **not** receive an `_MTF` suffix. It is *multi-horizon* (each horizon computed on its own bars), not a higher-timeframe calculation of the current chart.
- **`Donchian_Channel_Pro`** (`03`) is bar-count based; `Previous_Highs_Lows_Pro` is calendar-horizon based.
- **Live value series vs. stored level:** a session/rolling VWAP curve is recomputed every bar → `04_Volume`; `VWAP_History_Levels` is a stored reference from previous sessions → `06_Levels`.
- **`Currency_Strength_Pro` / `Global_Market_Strength_Pro`** are *not* levels — cross-sectional strength series → `10_Strength_Indices`.
- **`Market_Inspector_Pro`** reports levels *and* statistics → `07_Panels`, because the product is a panel.

## Related groups

- `10_Strength_Indices` — benchmark series and strength context.
- `03_Volatility` — dispersion-based contrast to structural levels.
- `04_Volume` — the volume content behind liquidity areas and VWAP curves.
- `07_Panels` — tabulated views of these levels.
