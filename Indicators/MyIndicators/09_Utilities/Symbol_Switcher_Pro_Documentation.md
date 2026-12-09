# Symbol Switcher Pro (v2.00)

## Institutional 4-Corner Multi-Asset Symbol Matrix & 1-Click Chart Switcher

**Enterprise UI Edition — Seamless Flat UI, DirectX Raster Shields & Dynamic Market Watch Sync for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Symbol Switcher Pro (v2.00)** is an ultra-lightweight, zero-buffer (`indicator_buffers 0`) chart navigation matrix designed for rapid 1-click symbol switching across multi-asset MetaTrader 5 workspaces. Preserving the active chart timeframe and all attached indicators/templates via `ChartSetSymbolPeriod()`, it replaces slow Market Watch drag-and-drop workflows with a crisp, lag-free button grid.

Upgraded in **v2.00** to match the visual architecture of the **Pro Dashboard Suite**, it eliminates legacy gray button borders (`OBJPROP_BORDER_COLOR = bg_col`), supports all **4 chart corners**, replaces fixed `3x9` limits with configurable **`InpColumns` × `InpRowsPerCol`** grid geometry, automatically adds custom symbols via `SymbolSelect()`, and isolates multiple instances via `InpInstanceID`:

```text
┌────────────────────────────────────────────────────────────────────────┐
│               SYMBOL SWITCHER PRO ARCHITECTURAL OVERVIEW               │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Seamless Flat UI           • Matching OBJPROP_BORDER_COLOR = bg_col │
│    (DirectX Shielded Z=1000)    + solid OBJ_RECTANGLE_LABEL (Z=999)    │
├────────────────────────────────────────────────────────────────────────┤
│ 2. 4-Corner Exact Geometry    • Supports Bottom-Left, Top-Left,        │
│                                 Bottom-Right & Top-Right anchors       │
├────────────────────────────────────────────────────────────────────────┤
│ 3. Dynamic Configurable Grid  • InpColumns x InpRowsPerCol (default 3x9│
│                                 = 27 buttons), optional unified Header │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Live Market Watch Sync     • Auto-detects SymbolsTotal(true) changes│
│    & SYMBOL_EXIST Validation    and activates custom CSV symbols       │
├────────────────────────────────────────────────────────────────────────┤
│ 5. Multi-Instance Isolation   • SSW_<ChartID>_<InstanceID>_ namespace  │
│                                 + hidden Object List flag (HIDDEN=true)│
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Coordinate Geometry & Dynamic Layout Foundations

```text
   ASSET SOURCE (InpCustomSymbols CSV or Market Watch)
                            │
                            ▼
        ParseSymbols() ──> g_symbols[0 .. min(N, Cols * Rows) - 1]
                            │
                            ▼
        Map Index k ──> col = k / RowsPerCol,  row = k % RowsPerCol
                            │
        ┌───────────────────┴───────────────────┐
        ▼                                       ▼
   LEFT CORNERS (Left -> Right)            RIGHT CORNERS (Right-Edge Offset)
   x = X + col*(W+Gap)                     x = X + (C-col)*W + (C-1-col)*Gap
```

### 2.1. Exact 4-Corner Coordinate Equations

Let $C = \text{num\_cols}$, $R = \text{num\_rows}$, $W = \text{InpButtonWidth}$, $H = \text{InpButtonHeight}$, $G = \text{InpGap}$, $\text{step}_x = W + G$, and $\text{step}_y = H + G$. For button index $k$ ($\text{col} = \lfloor k / R_{\text{max}} \rfloor$, $\text{row} = k \bmod R_{\text{max}}$):

- **Horizontal Position ($x$):**
  $$x = \begin{cases} \text{InpTableX} + \text{col} \cdot \text{step}_x, & \text{if Left Corner} \\ \text{InpTableX} + (C - \text{col}) \cdot W + (C - 1 - \text{col}) \cdot G, & \text{if Right Corner} \end{cases}$$
  Because right-corner `XDISTANCE` in MT5 anchors the *left* edge of an object measured leftward from the right window border, this formula guarantees `col = 0` always sits on the left and `col = C - 1` aligns flush against `InpTableX` from the right border.

- **Vertical Position ($y$):**
  $$y = \begin{cases} \text{InpTableY} + (R - 1 - \text{row}) \cdot \text{step}_y, & \text{if Bottom Corner} \\ \text{InpTableY} + \text{header\_offset} + \text{row} \cdot \text{step}_y, & \text{if Top Corner} \end{cases}$$
  Row `0` always renders visually at the top of the grid in both top and bottom corners. When `InpShowHeader = true`, the unified header bar spans `total_w = C * W + (C - 1) * G`, sitting at `InpTableY + R * step_y` in Bottom corners and at `InpTableY` in Top corners.

---

## 3. Corner Placement & Configuration Matrices

### 3.1. Anchor Corner Modes (`ENUM_SWITCHER_CORNER`)

| Setting | MT5 Constant | Visual Growth & Recommended Placement |
| :--- | :---: | :--- |
| `SWITCH_BOTTOM_LEFT` | `CORNER_LEFT_LOWER` | Anchored bottom-left; header sits above row 0 (classic corner switcher). |
| `SWITCH_TOP_LEFT` | `CORNER_LEFT_UPPER` | Anchored top-left; grows downward cleanly beneath header bar. |
| `SWITCH_BOTTOM_RIGHT` | `CORNER_RIGHT_LOWER` | Anchored bottom-right; keeps left chart space free for Beta/Alpha HUDs. |
| `SWITCH_TOP_RIGHT` | `CORNER_RIGHT_UPPER` | Anchored top-right; keeps left chart space free for Dashboards. |

### 3.2. Asset Selection & Styling Modes

| Setting | Mode / Value | Operational Behavior |
| :--- | :--- | :--- |
| `InpCustomSymbols` | Non-empty CSV (`"EURUSD,GBPUSD,..."`) | Verifies `SYMBOL_EXIST`, auto-enables via `SymbolSelect(sym, true)`, skips missing broker symbols. |
| `InpCustomSymbols` | Empty string (`""`) | Loads active MT5 Market Watch symbols automatically and tracks live Market Watch additions/removals. |
| `InpShowHeader` | `true` / `false` | Toggles a full-width `InpHeaderText` title bar above the symbol matrix. |
| Active Button Highlight | `sym == _Symbol` | Applies `InpColorActiveBg` (`clrDodgerBlue`) and `InpColorActiveTxt` (`clrWhite`). |

---

## 4. Event-Driven Protocol & Performance Safeguards

1. **Zero-Tick Overhead State Sync (`500 ms` Throttle):** `OnCalculate()` performs no mathematical calculations (`return rates_total`). At most once every `500 ms` (`GetTickCount64()`), it checks two lightweight conditions:
   - Whether `InpCustomSymbols == ""` and `SymbolsTotal(true) != g_last_mw_total` (Market Watch changed $\rightarrow$ rebuilds grid cleanly).
   - Whether `g_active_sym != _Symbol` (external symbol change $\rightarrow$ updates active button highlight).
2. **Dual-Layer Click Handling (`OnChartEvent`):** Clicking either the foreground `Btn_<idx>` (`Z = 1000`) or the underlying `Shld_<idx>` (`Z = 999`) immediately resets `OBJPROP_STATE = false`, ignores clicks on `Header`, and triggers `ChartSetSymbolPeriod(0, target_symbol, _Period)` when `target_symbol != _Symbol`. Clicking the already-active symbol triggers a clean `ChartRedraw(0)` so the button never appears stuck.
3. **Clean Exit & Object List Hygiene:** Every object sets `OBJPROP_HIDDEN = true` and `OBJPROP_SELECTABLE = false`, keeping the chart Object List (`Ctrl+B`) uncluttered. `OnDeinit()` deletes strictly objects prefixed by `SSW_<ChartID>_<InstanceID>_` and calls `ChartRedraw(0)`.

---

## 5. Parameters Reference

### === Asset Selection Settings ===

- **`InpCustomSymbols`** (*default: `""`*): Comma-separated symbol list (e.g., `"EURUSD,GBPUSD,US500,USTEC,XAUUSD,BTCUSD"`); leave empty to mirror active Market Watch symbols.
- **`InpColumns`** (*default: `3`*): Maximum number of columns in the matrix (minimum: `1`).
- **`InpRowsPerCol`** (*default: `9`*): Maximum number of rows per column (minimum: `1`; total capacity = `InpColumns * InpRowsPerCol`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple independent switchers (e.g., FX Majors on left + Indices/Crypto on right) on the same chart.

### === Placement, Header & Sizing (Pixels) ===

- **`InpAnchorCorner`** (*default: `SWITCH_BOTTOM_LEFT`*): Selects `SWITCH_BOTTOM_LEFT`, `SWITCH_TOP_LEFT`, `SWITCH_BOTTOM_RIGHT`, or `SWITCH_TOP_RIGHT`.
- **`InpTableX`** (*default: `20`*) / **`InpTableY`** (*default: `30`*): Horizontal and vertical pixel offset from the selected chart corner.
- **`InpButtonWidth`** (*default: `85`*) / **`InpButtonHeight`** (*default: `22`*): Dimensions of each button in pixels.
- **`InpGap`** (*default: `2`*): Pixel spacing between adjacent grid cells and the optional header.
- **`InpFontSize`** (*default: `9`*): `Trebuchet MS` font size.
- **`InpShowHeader`** (*default: `false`*) / **`InpHeaderText`** (*default: `"Market Watch"`*): Enables and titles the optional top header bar.

### === Visual Settings (Flat UI Palette) ===

- **`InpHeaderBG`** (*default: `clrDarkSlateGray`*) / **`InpHeaderTxt`** (*default: `clrWhite`*): Header bar colors.
- **`InpColorActiveBg`** (*default: `clrDodgerBlue`*) / **`InpColorActiveTxt`** (*default: `clrWhite`*): Highlight colors for the active chart symbol.
- **`InpColorIdleBg`** (*default: `clrLightGray`*) / **`InpColorIdleTxt`** (*default: `clrBlack`*): Colors for inactive symbol buttons.

---

## 6. Operational Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                    SYMBOL SWITCHER PRO PLAYBOOKS                       │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Dual-Zone Workspace:     Place FX Majors Switcher in Bottom-Right   │
│                             (ID=1) while Beta/Alpha HUD sits Bottom-L. │
│ 2. Categorized Multi-Grid:  Instance 1 (FX, 2x4, Top-Right) + Instance │
│                             2 (Indices/Crypto, 2x3, Bottom-Right).     │
│ 3. Compact Single Strip:    Set InpColumns=8, InpRowsPerCol=1 for a    │
│                             sleek horizontal top/bottom ticker bar.    │
│ 4. Live Market Watch Sync:  Keep InpCustomSymbols="" so adding/hiding  │
│                             assets in Market Watch updates grid auto.  │
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Conflict-Free Corner Pairing with Dashboards & HUDs

- **Setup:** When running `Beta_Alpha_Dashboard_Pro` (`TOP_LEFT`) and `Beta_Alpha_Widget_Pro` (`BOTTOM_LEFT`), place `Symbol_Switcher_Pro` at `InpAnchorCorner = SWITCH_BOTTOM_RIGHT` (`InpTableX = 20`, `InpTableY = 30`).
- **Benefit:** Zero object overlap across the chart while preserving instant 1-click navigation.

### 6.2. Playbook 2: Categorized Multi-Instance Matrices

- **Setup:**
  - Instance 1: `InpCustomSymbols = "EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"`, `InpColumns = 1`, `InpRowsPerCol = 7`, `InpShowHeader = true`, `InpHeaderText = "FX Majors"`, `InpAnchorCorner = SWITCH_TOP_RIGHT`, `InpInstanceID = 1`.
  - Instance 2: `InpCustomSymbols = "US500,USTEC,DE40,XAUUSD,BTCUSD,ETHUSD"`, `InpColumns = 1`, `InpRowsPerCol = 6`, `InpShowHeader = true`, `InpHeaderText = "Cross-Asset"`, `InpAnchorCorner = SWITCH_BOTTOM_RIGHT`, `InpInstanceID = 2`.

> **Risk & Testing Disclaimer:** This indicator is a chart-navigation utility and performs no market analysis or order execution. It does not guarantee profitability or risk-free trading. Always verify template/indicator state persistence on a demo account when rapidly switching symbols during live automated or discretionary trading.

---

## 7. Graphical Object Map & Programmatic Control

Because **Symbol Switcher Pro** is a pure UI navigation overlay (`#property indicator_buffers 0`, `#property indicator_plots 0`), all grid cells are managed via hidden, flat-bordered graphical objects.

### Deterministic Object Namespace & Z-Order Map

All objects share the instance-isolated prefix:
`SSW_<ChartID>_<InpInstanceID>_`

| Element Role | Raster Shield (`Z=999`, `OBJ_RECTANGLE_LABEL`) | Foreground Button (`Z=1000`, `OBJ_BUTTON`) | Notes |
| :--- | :--- | :--- | :--- |
| **Optional Header** | `<prefix>Shld_Header` | `<prefix>Btn_Header` | Spans full grid width (`total_w`), click ignored for switching |
| **Grid Cell `k`** | `<prefix>Shld_<k>` | `<prefix>Btn_<k>` | Carries symbol name in `OBJPROP_TEXT` and tooltip with timeframe |

### Programmatic Attachment Snippet (MQL5)

```mql5
//--- Example: Attach a Bottom-Right 3x9 Symbol Switcher Pro with Header Enabled
int sw_handle = iCustom(_Symbol, _Period, "Symbol_Switcher_Pro",
                        "",                    // InpCustomSymbols (Empty = Market Watch)
                        3,                     // InpColumns
                        9,                     // InpRowsPerCol
                        1,                     // InpInstanceID
                        SWITCH_BOTTOM_RIGHT,   // InpAnchorCorner
                        20,                    // InpTableX
                        30,                    // InpTableY
                        85,                    // InpButtonWidth
                        22,                    // InpButtonHeight
                        2,                     // InpGap
                        9,                     // InpFontSize
                        true,                  // InpShowHeader
                        "Quick Switcher"       // InpHeaderText
                        // ... color parameters fall back to defaults
                       );

if(sw_handle != INVALID_HANDLE)
   ChartIndicatorAdd(0, 0, sw_handle);
```
