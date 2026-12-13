# Clusters Volume Profile Pro (v3.01)

## Institutional Volume-Weighted K-Means Regime Clustering & Multi-POC Volume Profile Suite

**Enterprise Edition — In-Place Zero-Flicker Upsert, Synthetic Heikin Ashi, Data Window POC Buffers & MTF Fast-Path for MetaTrader 5*

---

## 1. Executive Summary & Clean-Slate Architecture

**Clusters Volume Profile Pro (v3.01)** segments recent market history into $k$ distinct **Volume-Weighted K-Means Price Regimes** and builds a dedicated, high-resolution horizontal **Volume Profile** and **Point of Control (POC)** for each individual regime cluster. Unlike traditional single-session Volume Profiles that merge multiple distribution regimes into one flat histogram, clustering isolates structural liquidity shelves inside each price balance zone.

Modernized around **`ClustersVolumeProfile_Calculator.mqh` (v2.20)** and **`ClustersVolumeProfile_Pro.mq5` (v3.01)**, the indicator eliminates full-object chart flicker via **In-Place Upsert (`UpsertDot`, `UpsertBox`, `UpsertPOCLine`, `UpsertVolumeLabel`) + Trailing Cleanup**, bounds MTF dot counts safely against chart-freeze explosions, enforces strict `SYMBOL_VOLUME_LIMIT` volume arbitration, and exposes **2 `DRAW_NONE` Data Window & EA buffers** (`Active Cluster ID` and `Active Cluster POC`):

```text
┌────────────────────────────────────────────────────────────────────────┐
│            CLUSTERS VOLUME PROFILE ARCHITECTURAL OVERVIEW              │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Volume-Weighted K-Means    • Iterative centroid convergence with    │
│    (2..10 Clusters, <=100 Iter) early exit when assignment_changes == 0│
├────────────────────────────────────────────────────────────────────────┤
│ 2. Wick-Proportional Profiles • Distributes bar volume across bins     │
│    (Per-Cluster POC & Totals)   proportionally by candle [Low, High]   │
├────────────────────────────────────────────────────────────────────────┤
│ 3. In-Place Zero-Flicker GUI  • Updates DOT/BOX/POCLN/LBL objects in   │
│    & 10-Color Code Palette      place + trims trailing objects cleanly │
├────────────────────────────────────────────────────────────────────────┤
│ 4. Data Window & EA Buffers   • Exposes Active Cluster ID & POC Price  │
│    (2 DRAW_NONE Buffers)        via CopyBuffer() for automated trading │
├────────────────────────────────────────────────────────────────────────┤
│ 5. 2026 MTF Fast-Path Protocol• Atomic CopyRates() + bounded HTF dot   │
│                                 rendering + 250 ms live-tick throttle  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Mathematical Foundations: Volume-Weighted K-Means & Proportional Binning

```text
                  RAW MARKET OHLCV (Standard or Heikin Ashi)
                                           │
                                           ▼
                   PrepareSourceData: P[0..N-1], H, L, Vol
                   ──> Linearly Seed k Centroids across [minP, maxP]
                                           │
                                           ▼
             Volume-Weighted K-Means Loop (Up to InpIterations)
             ├── Assign each bar i to nearest centroid c_j
             ├── Recompute c_j = Sum(P[i] * V[i]) / Sum(V[i])
             └── Early Exit if assignment_changes == 0
                                           │
                                           ▼
        Per-Cluster Volume Profile (InpRows bins over [c_min, c_max])
        ──> Proportional Candle Intersection + POC Detection + Buffers
```

### 2.1. Linear Seeding & Volume-Weighted K-Means Clustering

Over the lookback window of $N = \min(\text{InpLookback}, \text{rates\_total})$ bars ($N \ge 10$) and $k = \text{InpClusters} \in [2, 10]$, initial centroids are seeded uniformly across $[\min(P), \max(P)]$:

$$c_j^{(0)} = \min(P) + (j + 1) \cdot \frac{\max(P) - \min(P)}{k + 1}, \qquad j = 0 \dots k - 1$$

In each iteration $m = 1 \dots \text{InpIterations}$ (capped at `100`):

1. **Assignment Step:** Each bar $i$ is assigned to cluster $a_i = \arg\min_j |P_i - c_j^{(m-1)}|$. If no bar changes assignment (`assignment_changes == 0`) for $m > 0$, iteration terminates early.
2. **Volume-Weighted Update Step:**
   $$c_j^{(m)} = \frac{\sum_{i : a_i = j} P_i \cdot V_i}{\sum_{i : a_i = j} V_i}$$
   Weighting by bar volume $V_i$ pulls centroids toward high-volume institutional balance zones rather than low-volume spikes.

### 2.2. Wick-Proportional Histogram Distribution & POC Identification

For each non-empty cluster $c$, its vertical price span $[c_{\min}, c_{\max}]$ is divided into $R = \text{InpRows}$ equal bins of height $\Delta b = \max\left(\frac{c_{\max} - c_{\min}}{R},\; \text{\_Point}\right)$. Each member bar $i$ distributes its volume $V_i$ across intersecting bins $[B_b, T_b]$ proportionally to candle range overlap:

$$\Delta V_{i, b} = V_i \cdot \frac{\max\left(0,\; \min(H_i, T_b) - \max(L_i, B_b)\right)}{\max(H_i - L_i,\; \text{\_Point})}$$

The bin achieving the maximum accumulated volume $V_{\text{POC}}$ is flagged `is_poc = true`, and its midpoint defines:

$$\text{POC}_c = c_{\min} + \left(\text{poc\_idx} + 0.5\right) \cdot \Delta b$$

---

## 3. Cluster Palette & Configuration Matrices

### 3.1. In-Code 10-Cluster Color Palette (`PALETTE[10]`)

Cluster colors are deliberately maintained inside the source code (`const color PALETTE[10]`) for uncluttered input dialogs, with histogram non-POC bins blended `75%` toward `CHART_COLOR_BACKGROUND` (`BlendColor`) to keep candlesticks readable:

| Cluster ID | Assigned Color | Visual Role |
| :---: | :---: | :--- |
| **0** | `clrDodgerBlue` | Regime Cluster 0 |
| **1** | `clrCrimson` | Regime Cluster 1 |
| **2** | `clrMediumSeaGreen` | Regime Cluster 2 |
| **3** | `clrOrange` | Regime Cluster 3 |
| **4** | `clrDarkOrchid` | Regime Cluster 4 |
| **5** | `clrDarkTurquoise` | Regime Cluster 5 |
| **6** | `clrGold` | Regime Cluster 6 |
| **7** | `clrDeepPink` | Regime Cluster 7 |
| **8** | `clrChocolate` | Regime Cluster 8 |
| **9** | `clrSlateGray` | Regime Cluster 9 |

### 3.2. Price Source & Update Mode Options

| Setting | Mode | Operational Behavior |
| :--- | :--- | :--- |
| `InpPriceSource` | `PRICE_MEDIAN_STD` (Default) .. `PRICE_WEIGHTED_STD` | Standard OHLC candles; `hl2` (`PRICE_MEDIAN_STD`) matches classic Pine Script clustering. |
| `InpPriceSource` | `PRICE_HA_CLOSE` .. `PRICE_HA_WEIGHTED` | Single-pass Synthetic Heikin Ashi OHLC candles; reduces wick-noise fragmentation across clusters. |
| `InpLiveUpdate` | `false` (Default) | Executes K-Means strictly once per bar close (zero intra-bar CPU load). |
| `InpLiveUpdate` | `true` | Recalculates on live intra-bar ticks throttled to `>= 250 ms` via `GetTickCount64()`. |

---

## 4. Enterprise MTF Fast-Path & In-Place GUI Protocol

1. **Multi-Timeframe Protection & Asynchronous Sync:** When `InpTimeframe > Period()`, `CDataSync::EnsureHTFDataReady(...)` verifies HTF readiness (`OnTimer()` polls once per second during startup). An atomic `CopyRates()` pulls up to `2,000` HTF candles (`h_time[]` .. `h_real_vol[]`) and executes K-Means strictly on the HTF domain.
2. **Bounded MTF Dot Rendering:** Even on `M1` execution charts running `H1`/`H4` clustering, `RenderClusterProfiles()` plots dots strictly at the `n` (`<= InpLookback`) clustered HTF bar coordinates rather than iterating over thousands of `M1` bars—preventing UI thread stalls.
3. **In-Place Upsert & Trailing Cleanup:** `UpsertDot`, `UpsertBox`, `UpsertPOCLine`, and `UpsertVolumeLabel` reposition existing objects via `ObjectMove()` and `ObjectSet*()`, while `TrimTrailingObjects()` deletes only surplus objects when cluster counts shrink.
4. **Volume Arbitration (`SYMBOL_VOLUME_LIMIT`):** Validates broker real-volume availability once in `OnInit()`; uses `real_volume` when supported (`> 0`) and consistently routes `tick_volume` otherwise.

---

## 5. Parameters Reference

### === Timeframe Settings ===

- **`InpTimeframe`** (*default: `PERIOD_CURRENT`*): Calculation timeframe (`PERIOD_CURRENT` or higher HTF `PERIOD_M15` to `PERIOD_MN1`).
- **`InpInstanceID`** (*default: `1`*): Unique integer identifier allowing multiple profiles (e.g., `M15` and `H4`) simultaneously on one chart.

### === Clustering Settings ===

- **`InpLookback`** (*default: `200`*): Number of recent bars clustered (minimum: `10`).
- **`InpClusters`** (*default: `5`*): Number of K-Means price regimes ($2 \dots 10$).
- **`InpIterations`** (*default: `50`*): Maximum K-Means iterations ($5 \dots 100$, terminates early upon convergence).
- **`InpPriceSource`** (*default: `PRICE_MEDIAN_STD`*): Applied price & candle source (7 Standard or 7 Synthetic Heikin Ashi modes).

### === Volume Profile Settings ===

- **`InpRows`** (*default: `20`*): Vertical histogram bins per cluster profile (minimum: `2`).
- **`InpVPWidth`** (*default: `40`*): Maximum horizontal extension width of POC histogram bars (in chart bars, minimum: `5`).
- **`InpVPOffset`** (*default: `10`*): Rightward offset (in chart bars) from the live candle to the profile baseline.
- **`InpShowDots`** (*default: `true`*) / **`InpDotSize`** (*default: `DOT_SMALL`*): Toggles and sizes cluster-colored dots on clustered bars.
- **`InpShowPOCLine`** (*default: `true`*): Toggles horizontal POC ray lines spanning from window start to profile baseline.
- **`InpPOCLineStyle`** (*default: `STYLE_DASH`*): Line style for POC horizontal rays (`STYLE_SOLID`, `STYLE_DASH`, `STYLE_DOT`, etc.).
- **`InpPOCLineWidth`** (*default: `1`*): Line thickness for POC horizontal rays (minimum: `1`).
- **`InpShowLabels`** (*default: `true`*): Displays left-side POC bin volume and right-side cluster total volume labels.
- **`InpLiveUpdate`** (*default: `false`*): Toggles bar-close calculation (`false`) vs `250 ms`-throttled live-tick recalculation (`true`).

---

## 6. Quantitative Trading Playbooks

```text
┌────────────────────────────────────────────────────────────────────────┐
│                 CLUSTERS VOLUME PROFILE PLAYBOOKS                      │
├────────────────────────────────────────────────────────────────────────┤
│ 1. Regime POC Support/Resist: Treat each cluster's POC ray as a high-  │
│                               volume institutional magnet / inflection.│
│ 2. Regime Transition Break:   Price leaving an older cluster dot color │
│                               and forming new cluster dots = breakout. │
│ 3. Multi-Horizon Clustering:  Run H1 (ID=1) + M15 (ID=2, different     │
│                               VPOffset) to align micro/macro POCs.     │
│ 4. EA Automated POC Target:   Read BufferClusterPOC (Buffer 1) to trail│
│                               stops or place take-profit near regime POC│
└────────────────────────────────────────────────────────────────────────┘
```

### 6.1. Playbook 1: Cluster POC Liquidity Magnet & Reversal

- **Setup:** `InpLookback = 200`, `InpClusters = 5`, `InpShowPOCLine = true`, `InpPOCLineStyle = STYLE_DASH`.
- **Logic:** Because each K-Means cluster groups a distinct historical balance zone, its POC ray marks the exact price level where maximum volume changed hands inside that regime. Expect strong initial reactions (bounces or consolidations) when price revisits unspent cluster POCs.

### 6.2. Playbook 2: Regime Migration & Low-Volume Gap Traversals

- **Logic:** Inspect the vertical spacing between adjacent clusters' histogram boxes. Wide empty gaps between two K-Means clusters represent low-volume air pockets where price historically travels rapidly from one cluster POC to the next.

### 6.3. Playbook 3: Dual-Timeframe Nested Profiles

- **Setup:** Attach Instance 1 (`PERIOD_CURRENT`, `InpVPOffset = 10`, `InpInstanceID = 1`) and Instance 2 (`PERIOD_H4`, `InpVPOffset = 65`, `InpInstanceID = 2`) simultaneously.
- **Logic:** Aligns intraday regime boundaries cleanly alongside macro 4-hour volume clusters without object collisions.

> **Risk & Testing Disclaimer:** This indicator implements volume-weighted K-Means clustering and volume-profile approximations strictly for analytical and research purposes. It does not guarantee profitability or risk-free trading. All strategies and automated systems built upon this indicator require thorough out-of-sample validation and forward testing; historical backtest results do not guarantee future performance.

---

## 7. Data Window Buffer Map, Object Map & Developer API

**Clusters Volume Profile Pro** exposes **2 native `DRAW_NONE` `INDICATOR_DATA` buffers** visible in the MT5 Data Window (`Ctrl+D`) and directly readable by Expert Advisors via `CopyBuffer()`.

### Data Window & EA Output Buffer Indexing

| Buffer Index | Data Window Label | Buffer Type | Values & Meaning (`rates_total - 1`) |
| :---: | :--- | :---: | :--- |
| **0** | `Active Cluster ID` | `INDICATOR_DATA` (`DRAW_NONE`) | Assigned K-Means cluster index (`0.0 .. k-1`) of the latest analyzed bar |
| **1** | `Active Cluster POC` | `INDICATOR_DATA` (`DRAW_NONE`) | Exact Point of Control (`poc_price`) of the currently active cluster |

### Deterministic Chart Object Namespace

All objects share `CVP_<ChartID>_<EnumToString(CalcTimeframe)>_<InpClusters>_<InpInstanceID>_`:

- Price Dots: `DOT_<idx>` (`OBJ_ARROW`, code `159`)
- Volume Bins: `BOX_<idx>` (`OBJ_RECTANGLE`, `OBJPROP_BACK = true`)
- POC Rays: `POCLN_<idx>` (`OBJ_TREND`, `InpPOCLineStyle`, `InpPOCLineWidth`)
- Volume Labels: `LBL_<idx>` (`OBJ_TEXT`, left POC volume & right Total cluster volume)

### Expert Advisor Integration (`iCustom`)

```mql5
//--- Create handle for Clusters Volume Profile Pro
int handle = iCustom(_Symbol, _Period, "ClustersVolumeProfile_Pro",
                     PERIOD_CURRENT,             // InpTimeframe
                     1,                          // InpInstanceID
                     200,                        // InpLookback
                     5,                          // InpClusters
                     50,                         // InpIterations
                     PRICE_MEDIAN_STD,           // InpPriceSource
                     20,                         // InpRows
                     40,                         // InpVPWidth
                     10,                         // InpVPOffset
                     true,                       // InpShowDots
                     DOT_SMALL,                  // InpDotSize
                     true,                       // InpShowPOCLine
                     STYLE_DASH,                 // InpPOCLineStyle
                     1,                          // InpPOCLineWidth
                     true,                       // InpShowLabels
                     false                       // InpLiveUpdate
                    );

if(handle == INVALID_HANDLE)
  {
   Print("Critical Error: Failed to create ClustersVolumeProfile_Pro handle.");
   return;
  }

//--- Read latest Active Cluster ID & POC Price
double cid[], cpoc[];
ArraySetAsSeries(cid,  true);
ArraySetAsSeries(cpoc, true);

if(CopyBuffer(handle, 0, 0, 1, cid)  == 1 &&
   CopyBuffer(handle, 1, 0, 1, cpoc) == 1)
  {
   if(cid[0] != EMPTY_VALUE && cpoc[0] != EMPTY_VALUE)
     {
      int    active_cluster = (int)cid[0];
      double active_poc     = cpoc[0];
      // Use active_poc as dynamic mean-reversion magnet or structural reference
     }
  }
```
