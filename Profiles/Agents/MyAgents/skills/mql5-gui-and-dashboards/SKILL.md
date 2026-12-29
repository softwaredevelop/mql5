---
name: mql5-gui-and-dashboards
description: Multi-instance chart object isolation, subwindow auto-locator, invariant plot-to-buffer allocation, color palettes (7-zone Super-Thermal, 5-zone Slope), 4-corner dashboards, 1-row active-chart widgets, flat-button grids, DirectX anti-bleed shields, and dual-layer click handling. Use whenever building or editing indicator plots, HUDs, dashboards, widgets, or chart objects.
---

# Visual, Plot, Multi-Instance & Unified Dashboard Standards

## Multi-Instance Isolation & Subwindow Auto-Locator

1. **Deterministic instance namespace** — combine `ChartID()`, target timeframe, core parameters, and explicit `InpInstanceID`:

```mql5
g_prefix = StringFormat("Tag_%I64d_%s_%d_%d_",
                        ChartID(),
                        EnumToString(g_calc_timeframe),
                        InpPeriod,
                        InpInstanceID);
```

2. **Subwindow auto-locator** — `IndicatorGetString(INDICATOR_SHORTNAME)` does **not** exist in MQL5. Persist the generated shortname in `string g_indicator_shortname` during `OnInit()`, and inside `OnCalculate()` resolve `GetSubwindow()` starting with 0-parameter `ChartWindowFind()` so concurrent multi-oscillator subwindows never draw into subwindow `1` by mistake (falling back to `ChartWindowFind(0, g_indicator_shortname)` where 0-parameter is unavailable):

```mql5
int GetSubwindow()
  {
   int subwin = ChartWindowFind();
   if(subwin < 0 && g_indicator_shortname != "")
      subwin = ChartWindowFind(0, g_indicator_shortname);
   return (subwin >= 0) ? subwin : 0;
  }
```

3. **Clean exit guarantee** — in `OnDeinit()`: `ObjectsDeleteAll(0, g_prefix); ChartRedraw(0);`.

## Invariant Plot-to-Buffer Allocation (CRITICAL MT5 RULE)

In MT5, `DRAW_COLOR_HISTOGRAM` and `DRAW_COLOR_LINE` consume **2 buffers** (Data + Color Index), whereas `DRAW_LINE` consumes **1 buffer**.

- **NEVER** dynamically switch Plot 0 between `DRAW_COLOR_HISTOGRAM` / `DRAW_COLOR_LINE` and `DRAW_LINE` in `OnInit()` — this shifts Plot 1 onto the Color Index buffer and silently breaks Signal Lines.
- **ALWAYS** switch strictly between `DRAW_COLOR_HISTOGRAM` and `DRAW_COLOR_LINE` (setting `PLOT_COLOR_INDEXES` to `1` or filling all color indices uniformly for monochrome), so Plot 0 permanently owns Buffers 0 & 1 and Plot 1 stays locked to Buffer 2. Use `INDICATOR_CALCULATIONS` for unused aux buffers when only 1 plot exists (e.g., `0.5`-centered `DRAW_COLOR_HISTOGRAM2`).

## Sectional Inputs & Neutral-Zone Coloring

- Place line color, style, width, and visibility toggles directly inside the owning component's functional `input group "=== ... ==="`.
- For consensus/pressure histograms, color the dead zone `-T < x < T` neutral gray (`clrDarkGray`); omit redundant `0.0` level lines in Histogram mode.

## Color Palettes

### Symmetrical 7-Zone Super-Thermal Palette (Volatility & Oscillators)

| Zone | Color | Meaning |
| --- | --- | --- |
| `>= +2.5 sigma` | `clrMidnightBlue` | Extreme bullish exhaustion / climax |
| `+2.0 ... +2.5 sigma` | `clrDeepSkyBlue` | Bullish climax |
| `+1.5 ... +2.0 sigma` | `clrLightSkyBlue` | Bullish flow expansion |
| `-1.5 ... +1.5 sigma` | `clrWhite` fill / `clrDarkGray` text | Equilibrium / noise |
| `-2.0 ... -1.5 sigma` | `clrCoral` | Bearish flow expansion |
| `-2.5 ... -2.0 sigma` | `clrOrangeRed` | Bearish climax |
| `<= -2.5 sigma` | `clrDarkRed` | Extreme bearish capitulation floor |

### Symmetrical 5-Zone Slope Matrix (Kinematic Trends)

| Value | Color | Meaning |
| --- | --- | --- |
| `0.0` | `clrGray` | Neutral / consolidation |
| `1.0` | `clrMediumSeaGreen` | Strong bullish acceleration |
| `2.0` | `clrPaleGreen` | Weak bullish deceleration |
| `3.0` | `clrCrimson` | Strong bearish acceleration |
| `4.0` | `clrLightCoral` | Weak bearish deceleration |

## Unified HUDs, 4-Corner Dashboards, 1-Row Widgets & DirectX Shields

- **4-Corner Anchoring:** Support `FXD_TOP_LEFT`, `FXD_BOTTOM_LEFT`, `FXD_TOP_RIGHT`, `FXD_BOTTOM_RIGHT` (lower corners grow Y upward: data row at `InpTableY`, header at `InpTableY + row_h + 2`; upper corners grow Y downward), with configurable column/row sizing and optional full-width `TitleHeader`.
- **Single-Row Active Chart Widget Mode:** When `InpMaxSymbols == 1` and `InpSymbols == ""`, automatically lock onto `_Symbol` and render a compact single-row widget.
- **Flat-Button Grids:** Build multi-asset dashboards as **flat-button grids** (`OBJ_BUTTON` with `BORDER_FLAT`, `OBJPROP_BORDER_COLOR = bg_col`, `OBJPROP_SELECTABLE = false`, `OBJPROP_HIDDEN = true`) for DPI-stable cell geometry — avoid fragile `OBJ_LABEL` layouts.
- **Z-Order, DirectX Anti-Bleed Shields & Dual-Layer Clicks:** Buttons get `OBJPROP_BACK = false`, `OBJPROP_ZORDER = 100`. To eliminate MT5's DirectX semi-transparency bleed under `BORDER_FLAT`, render a solid `OBJ_RECTANGLE_LABEL` raster shield directly behind each button with matching background color (`OBJPROP_ZORDER = 99`). Handle clicks on **both** the button layer and shield layer via `OnChartEvent()` (`_SymBtn_` -> `ChartSetSymbolPeriod(0, symbol, _Period)`).
- **Stack Instantiation:** Create headless calculators **on the stack** (`CMyCalc calc;`) inside multi-asset scanning loops — zero heap leaks, 100% thread-safe.
