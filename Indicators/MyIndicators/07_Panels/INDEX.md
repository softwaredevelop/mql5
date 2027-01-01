# 07 — Panels

**Group code:** `07` · **Axis:** role (display)

**Definition:** indicators whose subject is the **presentation of several measurements together** — dashboards and widgets that display values computed elsewhere.

## Definition

A member does not introduce a new measurement. It aggregates, sorts or compares existing measurements into one visual object: a multi-row panel, a matrix across instruments, or a compact widget. The product is a *view*; its value lies in comparison and monitoring rather than in a single signal buffer.

Two display forms share the group:

| Form | Meaning |
| --- | --- |
| `_Dashboard` | Full panel: several metrics, or one metric across several instruments, with labels and status |
| `_Widget` | Compact readout of the same content |

## Membership criteria

- Product is a tabulated panel, table, matrix or compact widget rendered as chart objects.
- Underlying values are, or could be, produced by indicators already classified in `01`–`06`, `10`.
- The indicator is a **consumer** of measurements, not the owner of an algorithm.

## Not in this group

- A single-series oscillator with colour zones → its subject group (`01`–`06`)
- A level, zone or session-structure overlay → `06_Levels`
- A value series that merely happens to be drawn in a subwindow → its subject group
- Anything that *computes* the values it shows while also drawing them as lines or zones → its subject group
- Tooling without a market measurement (symbol switching, test harness) → `09_Utilities`

## Members

| Indicator | Subject / Role | Technique | Output | Status | Documentation |
| --- | --- | --- | --- | --- | --- |
| `Beta_Alpha_Dashboard_Pro` | Full α/β readout against a generic benchmark | Rolling OLS engine + chart-object panel, configurable benchmark | Panel: alpha, beta, R², orientation and per-row diagnostics | `Stable` | `Beta_Alpha_Dashboard_Pro_Documentation.md` |
| `Beta_Alpha_Widget_Pro` | Compact α/β readout | Same engine, condensed single-column layout | Widget: current alpha / beta | `Stable` | `Beta_Alpha_Widget_Pro_Documentation.md` |
| `FX_Beta_Alpha_Dashboard_Pro` | α/β readout against the EW G8 USD basket | `FX_` tier: EW USD benchmark + base/quote orientation alignment | Panel: alpha, beta, R² per instrument | `Stable` | `FX_Beta_Alpha_Dashboard_Pro_Documentation.md` |
| `FX_Beta_Alpha_Widget_Pro` | Compact FX α/β readout | `FX_` tier, condensed layout | Widget: current alpha / beta | `Stable` | `FX_Beta_Alpha_Widget_Pro_Documentation.md` |
| `Correlation_Dashboard_Pro` | Correlation matrix / multi-row correlation view | Rolling Pearson engine + chart-object table | Panel: correlation rows with colour coding | `Stable` | `Correlation_Dashboard_Pro_Documentation.md` |
| `Correlation_Widget_Pro` | Compact correlation readout | Rolling Pearson engine, condensed layout | Widget: current correlation value and state | `Stable` | `Correlation_Widget_Pro_Documentation.md` |

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members |
| --- | --- |
| `Factor_Panels` | `Beta_Alpha_Dashboard_Pro`, `Beta_Alpha_Widget_Pro`, `FX_Beta_Alpha_Dashboard_Pro`, `FX_Beta_Alpha_Widget_Pro` |
| `Correlation_Panels` | `Correlation_Dashboard_Pro`, `Correlation_Widget_Pro`, planned `Correlation_Matrix_Pro` |
| `Market_Panels` | `Market_Inspector_Pro` |
| `Score_Panels` | Composite `_Score` / `Ensemble_*` aggregate displays (`VScore_Dashboard_Pro`, `VScore_Dual_Widget_Pro`, `RVScore_Widget_Pro`, `Ensemble_Dashboards_Suite_Pro` in `Quant\`) |

## Boundary notes

- Every panel here is a **consumer** of a `05` member. Keep the algorithm in `05`, the display in `07` — do not duplicate the rolling engine inside the panel.
- **`Session_Analysis_Pro` and `Session_Analysis_Single_Pro` do not belong here.** Despite the aggregate-sounding name, they draw session boxes, mean lines, regression trendlines and VWAP curves — measurements rendered as geometry, not tabulated values. They are `06_Levels\Session_Levels`. The earlier listing of them under `Market_Panels` was a name-based guess and has been removed.
- The `_Score` families are composite measurements first and displays second; triage per product. Only their aggregate panels belong here.
- `Market_Inspector_Pro` lands here as a market panel; it would move to `09` only if reduced to a pure "what is on this chart" listing.

## Related groups

- `05_Statistics` — supplies alpha, beta, correlation.
- `06_Levels` — supplies session and structure context.
- `09_Utilities` — non-measurement tooling.
