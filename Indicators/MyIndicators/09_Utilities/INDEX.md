# 09 — Utilities

**Group code:** `09` · **Axis:** role (tooling)

**Definition:** indicators that **support the trading workflow** — navigation, inspection and test tooling — without producing a market measurement or a trade signal.

## Definition

A member exists to make the terminal easier to operate: switching symbols, inspecting what is on the chart, verifying calculations. It has no analytical output that a strategy would consume, and removing it from the chart never changes a trading decision. It is judged by ergonomics, not by statistical meaning.

## Membership criteria

- Product is operational: navigation, inspection, state readout, test harness.
- Output is not a price-derived measurement, level, coefficient or signal.
- Could be replaced by manual terminal work, just less conveniently.

## Not in this group

- Any panel displaying market measurements → `07_Panels`
- Chart transforms of price → `08_Overlays`
- Debug-only code that validates an indicator's engine → keep it next to that indicator, or in `_Sandbox`

## Members

**No member migrated yet.** Candidates in the legacy root: `Symbol_Switcher_Pro`, `Test_Pro`, `Market_Inspector_Pro` (borderline — see below).

## Planned members and subgroups

Subfolders appear at **≥4 members with a common subject** (rule D3).

| Subgroup | Intended members |
| --- | --- |
| `Navigation` | `Symbol_Switcher_Pro` |
| `Inspection` | `Market_Inspector_Pro` (only if kept as a pure inspector) |
| `Test_Harness` | `Test_Pro`, engine-validation utilities |

`_Sandbox` is not a group: it is the prototype area (rule **D6**), and nothing in it counts as a member until promoted.

## Boundary notes

- **`Market_Inspector_Pro`** reads like a utility but reports market measurements → `07_Panels`. It lands here only if reduced to a pure "what is on this chart" listing.
- **`Test_Pro`** is a developer harness. If it becomes a released product it needs documentation; until then it may be archived rather than migrated.
- `SpreadCost_Pro` (`Quant\`) is a cost measurement → decided at triage: `09` if treated as tooling, `05`/`04` if it becomes a traded-cost statistic.

## Related groups

- `07_Panels` — measurement panels (the closest neighbour and most common misclassification).
- `08_Overlays` — visual-only price presentation.
