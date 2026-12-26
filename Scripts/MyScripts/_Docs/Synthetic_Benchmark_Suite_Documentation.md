# Synthetic Benchmark Suite (Engine v2.05)

## Institutional Multi-Leg Custom Symbol Engine, FX & Equity Basket Builders & Self-Healing Live Feed Service for MetaTrader 5

**Enterprise Apex Edition — Two-Pointer M1 Backfill, Anchor Base-100 Calibration & Self-Healing Background Streaming*

---

## 1. Executive Summary & Architecture Overview

The **Synthetic Benchmark Suite** enables quantitative traders to construct, calibrate, backfill, and stream custom multi-asset benchmark symbols directly inside MetaTrader 5 under `Custom\Benchmarks\`. Once created, these benchmarks behave like native chart symbols (`M1` through `MN1`) and can be analyzed seamlessly with `FRAMA_Pro`, `FDI_Pro`, `RSI_Pro`, `ChaosWeighted*`, `Beta_Pro`, `Alpha_Pro`, and `Correlation_Pro`.

Unlike MT5's manual GUI Synthetic Symbol formula engine—which cannot be created or batch-maintained via MQL5 APIs, depends passively on pre-cached local history, and exhibits coarser live tick batching—this suite uses a **3-tier program-driven architecture**:

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│                SYNTHETIC BENCHMARK SUITE 3-TIER ARCHITECTURE                  │
├───────────────────────────────────────────────────────────────────────────────┤
│ 1. Build Scripts (On-Demand M1 Backfill & Symbol Provisioning)                │
│    • Build_FX_Benchmark.mq5 (v1.04)     -> USD_EW5, USD_EW6, USD_EW7, BBDXY   │
│    • Build_Equity_Benchmark.mq5 (v1.03) -> MAG7_EW, EQ_EW9                    │
├───────────────────────────────────────────────────────────────────────────────┤
│ 2. Core Engine (SyntheticBenchmark_Engine.mqh v2.05)                          │
│    • Geometric Product & Arithmetic Buy-and-Hold Basket Math                  │
│    • Anchor Base-100 Calibration & Server-Tip History Synchronization         │
│    • Deferred Market Watch Subscription & .cfg Recipe Persistence             │
├───────────────────────────────────────────────────────────────────────────────┤
│ 3. Live Service (Benchmarks_LiveService.mq5 v1.04)                            │
│    • Chart-Free Background Service (Navigator -> Services -> Start)           │
│    • Self-Healing Startup, Reconnect & Sleep-Wake Gap Synchronization         │
│    • Passive Inspection, Whitelist & 15-Minute Zero-Recompile Reload Guard    │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Independent vs. Live-Streamed Operation

- **Without the Service:** Custom symbols created by the Build Scripts retain their complete synchronized M1–MN1 historical data and are immediately usable for historical chart analysis.
- **With `Benchmarks_LiveService`:** On startup, reconnect, or OS sleep wake-up, the Service automatically verifies server history tips across all FX and equity legs, heals any missed M1 bars non-destructively, and streams real-time synthetic `Bid`/`Ask` ticks continuously in the background without requiring any open chart.

---

## 2. Mathematical Foundations & Two-Pointer M1 Sync

```text
          COMPONENT M1 RATES / LIVE TICKS (N Legs with Weights w_k)
                                         │
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    Bid/Ask Leg Side Selection                   Two-Pointer M1 Alignment
    • w_k < 0: Basket Bid uses Ask               • Common Start = max(first_t)
    • w_k > 0: Basket Bid uses Bid               • Reference Grid = Densest Leg
    • Historical Ask = Bid + spread · Point      • Carry-Forward Missing Minutes
                  └──────────────────────┬──────────────────────┘
                                         ▼
                      Basket Mode & Anchor Calibration (t_0)
                  ┌──────────────────────┴──────────────────────┐
                  ▼                                             ▼
    BASKET_GEOMETRIC_POW                         BASKET_ARITHMETIC_SUM
    K · prod(P_k(t) ^ w_k)                       K · sum(|w_k| · s_k · dir_k(t))
                  └──────────────────────┬──────────────────────┘
                                         ▼
             M1 Body: O, C, H = max(O, C), L = min(O, C), Spread, TickVol
```

### 2.1. Asymmetric `Bid` / `Ask` Basket Mirroring

In multi-currency FX baskets, inverted legs (negative exponent $w_k < 0$, such as `EURUSD^{-0.2}`) sit in the denominator. Because $1 / \text{Ask} < 1 / \text{Bid}$, **using `Ask` on negative-weight legs and `Bid` on positive-weight legs produces the true synthetic `Bid` of the basket**:

- **Synthetic `Bid`:** $\text{leg\_bid}_k = \text{Ask}_k$ when `use_ask_for_bid == true` ($w_k < 0$); $\text{Bid}_k$ otherwise ($w_k > 0$).
- **Synthetic `Ask`:** Exact mirror ($\text{Bid}_k$ when $w_k < 0$; $\text{Ask}_k$ when $w_k > 0$).

This guarantees $\text{Ask}_{\text{syn}} \ge \text{Bid}_{\text{syn}}$ at all times and preserves the true aggregated spread of the underlying legs. On historical M1 bars (`MqlRates`), each leg's historical `Ask` is reconstructed accurately using `r.close + r.spread * leg_point`.

### 2.2. Basket Calculation Modes (`ENUM_BASKET_CALC_MODE`)

Let $P_k(t)$ denote the selected `Bid`-side price of leg $k$ at time $t$, and define the directional leg price:
$$\text{dir}_k(t) = \begin{cases} \dfrac{1}{P_k(t)}, & \text{if } w_k < 0 \\ P_k(t), & \text{if } w_k > 0 \end{cases}$$

1. **`BASKET_GEOMETRIC_POW` (Scale-Free / Continuously Rebalanced):**
   $$I_{\text{geom}}(t) = K \cdot \prod_{k=0}^{N-1} P_k(t)^{w_k}$$
   - Log-returns equal the exact weighted sum of component log-returns, making the index invariant to unit differences (`USDJPY ~ 150` vs. `EURUSD ~ 1.08`).
   - When `InpUseAnchorScaling = true`, $K = \dfrac{\text{BaseTarget}}{\prod P_k(t_{\text{anchor}})^{w_k}}$; otherwise $K = \text{InpManualMultiplier}$.

2. **`BASKET_ARITHMETIC_SUM` (Equal-Capital Buy & Hold):**
   $$I_{\text{arith}}(t) = K \cdot \sum_{k=0}^{N-1} |w_k| \cdot s_k \cdot \text{dir}_k(t), \quad\quad s_k = \frac{1}{\text{dir}_k(t_{\text{anchor}})}$$
   - **Mandatory Unit Equalization:** Even when `InpUseAnchorScaling = false`, arithmetic mode calibrates per-leg scale factors $s_k$ at the common start bar (using $K = \text{InpManualMultiplier}$) so high-priced instruments (`USDJPY ~ 150` or `MSFT ~ 420`) do not dominate lower-priced legs (`EURUSD ~ 1.08` or `BAC ~ 45`).
   - For equity baskets ($w_k = 1/N > 0$), this replicates holding fixed share quantities initialized with equal capital $\frac{\text{BaseTarget}}{N}$ on the anchor date.

### 2.3. Two-Pointer M1 Synchronization & Conservative Bar Construction

1. **Common History Alignment:** After downloading M1 rates for all legs (`WaitForComponentHistory` up to `12,000 ms` per leg), `common_start` is set to $\max_k(\text{first\_time}_k)$ so every leg has a valid quote at bar `0`. The leg with the highest bar count supplies the reference time grid, while each leg advances via a monotonic carry-forward pointer (`bars[p + 1].time <= t`), bridging missing rollover minutes cleanly.
2. **Ghost-Wick-Free M1 Envelope:** Because component intrabar highs/lows do not occur at the same second, multiplying or summing leg highs/lows would fabricate unrealistic phantom wicks. Instead, M1 bars use exact synchronized `Open` and `Close` prices with `High = max(Open, Close)` and `Low = min(Open, Close)`—allowing MT5 to aggregate authentic, noise-free bodies and wicks on `M5`, `M15`, `H1`, `H4`, and `D1`.

---

## 3. Preset Catalog & Mode Comparison Matrices

### 3.1. Built-In FX Presets (`Build_FX_Benchmark.mq5 v1.04`)

| Preset Enum | Default Symbol | Legs | Exact Weights & Bid-Side Convention | Typical Use Case |
| :--- | :--- | :---: | :--- | :--- |
| `FX_PRESET_USD_EW5` | `USD_EW5` | `5` | `EURUSD (-0.2 Ask)`, `GBPUSD (-0.2 Ask)`, `AUDUSD (-0.2 Ask)`, `USDJPY (+0.2 Bid)`, `USDCHF (+0.2 Bid)` | Unbiased equal-weight USD factor matching a 5-pair traded FX portfolio |
| `FX_PRESET_USD_EW6` | `USD_EW6` | `6` | `EURUSD, GBPUSD, AUDUSD (-1/6 Ask)`, `USDJPY, USDCAD, USDCHF (+1/6 Bid)` | Broad G7 major USD factor including `USDCAD` |
| `FX_PRESET_USD_EW7` | `USD_EW7` | `7` | `EURUSD, GBPUSD, AUDUSD, NZDUSD (-1/7 Ask)`, `USDJPY, USDCAD, USDCHF (+1/7 Bid)` | Full G8 equal-weight USD benchmark balancing commodity currencies |
| `FX_PRESET_USD_BBDXY` | `USD_BBDXY` | `10` | `EUR (-0.30883)`, `JPY (+0.13626)`, `CAD (+0.11721)`, `MXN (+0.10465)`, `GBP (-0.09560)`, `CNH (+0.07000)`, `CHF (+0.05759)`, `AUD (-0.04652)`, `KRW (+0.03428)`, `SGD (+0.02906)` | 2026 Bloomberg BBDXY proxy obeying the official `7.00%` CNH cap (`sum = 1.00000`) |

#### 2026 Annual Rebalance & 7% CNH Cap Note (`USD_BBDXY`)

Per Bloomberg's *2026 Annual Rebalance of Bloomberg Currency Indices* and *Bloomberg US Dollar Spot Index* methodology:

- New target weights take effect **after the close of June 30, 2026** (matching the default FX anchor `D'2026.07.01 00:00'`).
- `CNH` exposure is strictly **capped at `7.00%`** (`0.07000`). Excluding `INR` (`3.14%`) and `TWD` (`2.50%`), the remaining 9 broker-available currencies (`87.36%`) are re-normalized onto `93.00%` (scaling factor `0.93 / 0.8736`), maintaining an exact `1.00000` weight sum without violating the CNH ceiling.
- **Annual Maintenance:** Because Bloomberg rebalances BBDXY once per year on the last business day of June, review and update these weights and the anchor cycle annually after each June close.

### 3.2. Built-In Equity Presets (`Build_Equity_Benchmark.mq5 v1.03`)

| Preset Enum | Default Symbol | Legs | Weighting | Session Origin | Typical Use Case |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `EQ_PRESET_MAG7_EW` | `MAG7_EW` | `7` | Equal `1/7` across `AAPL.NAS`, `MSFT.NAS`, `GOOGL.NAS`, `AMZN.NAS`, `META.NAS`, `NVDA.NAS`, `TSLA.NAS` | `AAPL.NAS` | Tracking mega-cap US tech leadership vs. `NDX100` / `US500` (YTD Base-100) |
| `EQ_PRESET_EQ_EW9` | `EQ_EW9` | `9` | Equal `1/9` across `MAG7` plus `JPM.NYSE` and `BAC.NYSE` | `AAPL.NAS` | Tracking full 9-stock portfolio performance vs. broad indices (YTD Base-100) |

### 3.3. Calculation Mode Comparison

| Aspect | `BASKET_GEOMETRIC_POW` | `BASKET_ARITHMETIC_SUM` |
| :--- | :--- | :--- |
| **Mathematical Form** | Multiplicative geometric mean | Additive linear sum of normalized legs |
| **Weight Behavior Over Time** | Constant instantaneous percentage weights (continuous rebalance) | Fixed unit quantities after anchor (weights drift with performance; Buy & Hold) |
| **Log-Return Property** | Exact average of component log-returns | Weighted by current share of basket value |
| **Recommended Default** | FX USD benchmarks (`Build_FX_Benchmark`) | Equity Buy & Hold portfolios (`Build_Equity_Benchmark`) |

---

## 4. Session Inheritance, History Depth & Self-Healing Live Protocol

### 4.1. Trading Sessions & Off-Hours Protection

- **Session Origin Inheritance:** `CustomSymbolCreate` inherits quote and trade sessions from a designated `origin` symbol—`EURUSD` (24/5 FX schedule) for FX benchmarks, and `AAPL.NAS` (`11:05–02:55` Mon–Thu, `11:05–23:00` Fri) for equity baskets.
- **Session & Staleness Guard (`PushLiveTick`):** Before emitting any live tick (unless `force_push == true`), `IsMarketSessionActive()` checks `SymbolInfoSessionQuote()` against `TimeCurrent()`, and verifies that the latest component tick is not stale (`<= 180` seconds old) and moved by at least `0.5 * Point`. Off-hours stock gaps remain completely clean.

### 4.2. MT5 `Max Bars in Chart` Depth & Temporary-Depth Calibration Strategy

- **Terminal History Cap (`TERMINAL_MAXBARS`):** MT5's *Tools -> Options -> Charts -> Max bars in chart* setting limits how many M1 bars `CopyRates()` can fetch for each component leg.
  - At **`100,000` bars**, `SyncAndBuildHistory()` fetches ~`99,997` M1 bars (~3 months / ~`1,670` H1 bars / ~`70` D1 bars).
  - **Recommended Anchor-Extraction Workflow:** Temporarily increase MT5's *Max bars in chart* (e.g., `200,000–500,000`), restart MT5, and build both `Build_FX_Benchmark` (`InpAnchorDate = D'2026.07.01 00:00'`) and `Build_Equity_Benchmark` (`InpAnchorDate = D'2026.01.01 00:00'`). The calibrated `BaseMultiplier` and per-leg `LegScale` factors are persisted in the `.cfg` recipes, and the constructed `H1`/`D1` bars remain on disk. You may then revert *Max bars in chart* back to `100,000` to conserve chart RAM—`Benchmarks_LiveService` preserves all `.cfg` factors during gap syncs and live ticks. *(If you later rebuild FX baskets under a `100,000`-bar limit, supply the recorded multiplier with `InpUseAnchorScaling = false` and `InpManualMultiplier = <recorded_K>`.)*
- **Anchor Fallback Rule:** If `InpAnchorDate` precedes the earliest common component bar (`common_start`), the engine logs a notice and automatically calibrates `BaseTarget` (`100.0`) at `common_start`.
- **Chunked Database Writes & 63-Char Description Limit:** Historical M1 bars are pushed in `50,000`-bar batches via `CustomRatesUpdate()`. `SYMBOL_DESCRIPTION` is capped safely at `63` characters so MT5 never rejects custom descriptions.

### 4.3. Self-Healing Zero-Recompile Service Protocol (`Benchmarks_LiveService.mq5 v1.04`)

1. **Startup Connection & Server-Tip Verification (`v2.05` + `v1.04`):**
   - `WaitForBrokerConnection()` waits up to `30` seconds for `TERMINAL_CONNECTED` plus a `1.5`-second handshake delay so the terminal finishes logging in before history queries begin.
   - `WaitForComponentHistory()` verifies that each leg's M1 history tip actually reaches `end_time - 180` seconds (or exits cleanly after a `2`-second stable-tip check during closed equity sessions or weekends, avoiding unnecessary stalls).
2. **Full-Window Startup Gap Healing (`InpStartupGapDays = 7`):** Rather than trusting `SERIES_LASTBAR_DATE`—which can jump past an earlier outage if a single newer live tick arrives—the Service synchronizes the full `InpStartupGapDays` M1 window non-destructively (`overwrite_all = false`, preserving `.cfg` multipliers and older history) to patch any mid-history gaps across both FX and equity baskets.
3. **Runtime Reconnect & Sleep-Wake Self-Healing (`HealActiveSlotGaps`):** The main loop monitors `!was_connected -> is_connected` transitions and server/wall-clock jumps (`> 120` seconds, such as OS sleep wake-up), automatically healing the missing M1 interval and emitting an immediate live tick.
4. **Passive Recipe Inspection & Hot-Reload (`InpReloadIntervalSec = 900`):** Startup and periodic 15-minute folder scans inspect `.cfg` recipes passively (`subscribe = false`) so disabled or filtered benchmarks never pollute Market Watch, and no log spam is emitted when recipes are unchanged.

---

## 5. Parameters Reference

### 5.1. `Build_FX_Benchmark.mq5` (`v1.04`)

- **`InpPreset`** (*default: `FX_PRESET_USD_EW5`*): Selects `FX_PRESET_USD_EW5`, `USD_EW6`, `USD_EW7`, or `USD_BBDXY`.
- **`InpCustomSymbolName`** (*default: `""`*): Optional custom name override (empty uses preset name).
- **`InpGroupPath`** (*default: `"Benchmarks"`*): Subfolder path under `Custom\` (leading `"Custom\"` is stripped automatically if entered).
- **`InpSymbolColor`** (*default: `clrSteelBlue`*): Market Watch background color (`SYMBOL_BACKGROUND_COLOR`; use `clrNONE` for default theme background).
- **`InpDigits`** (*default: `5`*): Decimal precision (`0` to `8`).
- **`InpCalcMode`** (*default: `BASKET_GEOMETRIC_POW`*): `BASKET_GEOMETRIC_POW` or `BASKET_ARITHMETIC_SUM`.
- **`InpUseAnchorScaling`** (*default: `true`*): Calibrates basket value to `InpBaseTarget` at `InpAnchorDate`.
- **`InpAnchorDate`** (*default: `D'2026.07.01 00:00'`*): Annual BBDXY rebalance anchor (effective after close of June 30, 2026).
- **`InpBaseTarget`** (*default: `100.0`*): Normalized index value at anchor date.
- **`InpManualMultiplier`** (*default: `1.0`*): Constant multiplier (used when `InpUseAnchorScaling = false`).
- **`InpHistoryDays`** (*default: `730`*): M1 backfill window in days (`0` = requests maximum broker history from `2010.01.01`).
- **`InpOverwriteAll`** (*default: `true`*): Deletes existing custom M1 history (`CustomRatesDelete`) before rebuilding.
- **`InpEnableLiveService`** (*default: `true`*): Writes `Enabled=true` or `false` into the `.cfg` recipe for `Benchmarks_LiveService`.
- **`InpOpenChart`** (*default: `true`*): Opens the custom symbol chart automatically after build (`PERIOD_CURRENT`).

### 5.2. `Build_Equity_Benchmark.mq5` (`v1.03`)

- **`InpPreset`** (*default: `EQ_PRESET_MAG7_EW`*): Selects `EQ_PRESET_MAG7_EW` or `EQ_PRESET_EQ_EW9`.
- **`InpCustomSymbolName`** (*default: `""`*): Optional custom symbol name override.
- **`InpGroupPath`** (*default: `"Benchmarks"`*): Subfolder under `Custom\`.
- **`InpSymbolColor`** (*default: `clrTeal`*): Market Watch background color.
- **`InpDigits`** (*default: `2`*): Decimal precision (`2` standard for stock indices).
- **`InpCalcMode`** (*default: `BASKET_ARITHMETIC_SUM`*): `BASKET_ARITHMETIC_SUM` (Buy & Hold) or `BASKET_GEOMETRIC_POW`.
- **`InpUseAnchorScaling`** (*default: `true`*): Calibrates index to `InpBaseTarget` on `InpAnchorDate`.
- **`InpAnchorDate`** (*default: `D'2026.01.01 00:00'`*): Annual YTD anchor date (automatically snaps to the year's first opening bar, e.g., Jan 2 at `11:05` server time).
- **`InpBaseTarget`** (*default: `100.0`*): Normalized index value at anchor date.
- **`InpManualMultiplier`** (*default: `1.0`*): Constant multiplier when `InpUseAnchorScaling = false`.
- **`InpHistoryDays`** (*default: `730`*): M1 backfill depth in days (`0` = from `2015.01.01`).
- **`InpOverwriteAll`** (*default: `true`*): Deletes and rebuilds M1 history.
- **`InpEnableLiveService`** (*default: `true`*): Registers symbol for live streaming.
- **`InpOpenChart`** (*default: `true`*): Opens chart automatically on completion (`PERIOD_CURRENT`).

### 5.3. `Benchmarks_LiveService.mq5` (`v1.04`)

- **`InpActiveSymbols`** (*default: `""`*): Comma-separated whitelist of symbol names to stream (empty = all enabled valid recipes).
- **`InpStartupGapDays`** (*default: `7`*, *min: `1`*): Full recent M1 window (in days) non-destructively synchronized on startup to heal any missed bars or mid-history gaps.
- **`InpPollIntervalMs`** (*default: `100`*, *clamped `25–5000`*): Background tick polling interval in milliseconds.
- **`InpReloadIntervalSec`** (*default: `900`*, *`0` = startup only*): Interval in seconds (`900` = 15 minutes) to scan `SyntheticBenchmarks\` for actionable new or edited recipes.

---

## 6. Quantitative Trading Workflows & Risk Disclaimer

### 6.1. Workflow 1: Anchor-100 Cross-Dollar Divergence Analysis

1. Run `Build_FX_Benchmark.mq5` for `USD_EW5`, `USD_EW7`, and `USD_BBDXY` using the **same `InpAnchorDate`** (`D'2026.07.01 00:00'`) and `InpBaseTarget = 100.0`.
2. Any current price difference directly reflects cumulative percentage divergence since the June 30 rebalance (e.g., `USD_EW5 = 104.70` vs. `USD_BBDXY = 103.85` highlights stronger G5 major USD strength relative to EM/CAD/NZD weights).

### 6.2. Workflow 2: Equity Basket Alpha & Beta vs. `US500` / `NDX100`

1. Build `MAG7_EW` and `EQ_EW9` on Broker 1 anchored to `D'2026.01.01 00:00'` (`100.00` = YTD starting baseline).
2. Open `MAG7_EW` and attach `Beta_Pro`, `Alpha_Pro`, or `Correlation_Pro` benchmarked against `US500` or `NDX100` (`ACTIVE_OVERLAP` sync mode) to quantify whether portfolio outperformance is pure market beta or genuine stock-selection alpha.

### 6.3. Workflow 3: Regime & Trend Analysis on Clean Custom Benchmarks

- Attach `FRAMA_Pro`, `FDI_Pro`, `RSI_Pro`, or `ChaosWeightedRSI_Pro` onto `USD_EW5`. Because the M1 backfill eliminates unsynchronized intrabar ghost wicks, `FDI_EHLERS_CLASSIC` and `FRAMA_EHLERS_CLASSIC` measure structural basket regimes cleanly.

### 6.4. Workflow 4: Selective Multi-Broker Service Deployment

- Keep `Benchmarks_LiveService` running on Broker 1 (`InpActiveSymbols = ""` streams FX + Equities).
- On Broker 2 (FX/Indices only), run `Benchmarks_LiveService` either with `InpActiveSymbols = "USD_EW5"` or let `ValidateAllLegsExist()` automatically skip stock recipes while streaming FX benchmarks uninterrupted without cluttering Market Watch.

### 6.5. Basket Design Guidelines: Multi-Leg Diversification vs. 2-Leg Commodities (Crude Oil)

- **Why `5+` Legs Excel for Factor Benchmarks:** Baskets like `USD_EW5` (`5` FX pairs) or `MAG7_EW` (`7` stocks) average out idiosyncratic noise ($\propto 1/\sqrt{N}$) to isolate a pure shared macro factor.
- **Why a 2-Leg `OIL_EW2` (`Brent` + `WTI`) Basket Is Generally Unnecessary:** Because `Brent` and `WTI` exhibit `0.95–0.98` correlation, a 50/50 average adds little diversification, while staggered monthly CFD contract rollovers across two legs can introduce two separate synthetic price jumps per month. Moreover, running `Alpha` on `WTI` against a 50/50 `OIL_EW2` basket reduces mathematically to $\frac{1}{2}(R_{\text{WTI}} - R_{\text{Brent}})$—measuring the **`Brent–WTI` spread**. You can track that spread directly (without building a custom symbol) by running `Alpha_Pro` or `Beta_Alpha_Dashboard_Pro` on `XTIUSD`/`USOUSD` benchmarked directly against `Brent`, or against `US500` and `USD_EW5` for macro demand/currency attribution.
- **Asynchronous Global Indices (`US500`, `USTEC`, `DE40`, `JP225`):** Because these four indices operate across non-overlapping Tokyo, European, and US cash sessions, analyzing them side-by-side in `Beta_Alpha_Dashboard_Pro` and `Correlation_Dashboard_Pro` (`ACTIVE_OVERLAP` / `COMMON_BRIDGE` mode against `US500`) avoids artificial session-blending artifacts.

### Risk & Validation Disclaimer

All symbols produced by the Synthetic Benchmark Suite are configured as **`SYMBOL_TRADE_MODE_DISABLED` (non-tradable analysis instruments)** and represent mathematical aggregations of underlying broker quotes. They do **not** guarantee profitability or risk-free trading, and actual execution on constituent pairs incurs individual spreads, swaps, commissions, and slippage. Any trading strategy informed by synthetic benchmarks requires rigorous historical backtesting, walk-forward / out-of-sample validation, and strict position-sizing and stop-loss risk controls prior to live deployment.

---

## 7. Custom Symbol Specification, Recipe Schema & Developer API

### 7.1. Custom Symbol Properties (`EnsureCustomSymbol`)

| Property | FX Benchmarks | Equity Benchmarks | Purpose |
| :--- | :--- | :--- | :--- |
| `SYMBOL_TRADE_MODE` | `SYMBOL_TRADE_MODE_DISABLED` | `SYMBOL_TRADE_MODE_DISABLED` | Analysis-only safety lock |
| `SYMBOL_TRADE_CALC_MODE` | `SYMBOL_CALC_MODE_FOREX` | `SYMBOL_CALC_MODE_CFD` | Instrument classification |
| `SYMBOL_DIGITS` / `POINT` | `5` / `0.00001` (configurable) | `2` / `0.01` (configurable) | Price resolution |
| `SYMBOL_CHART_MODE` | `SYMBOL_CHART_MODE_BID` | `SYMBOL_CHART_MODE_BID` | Standard Bid OHLC plotting |
| `SYMBOL_SPREAD_FLOAT` | `true` | `true` | Real aggregated Bid/Ask spread |
| `SYMBOL_BACKGROUND_COLOR` | `InpSymbolColor` | `InpSymbolColor` | Custom Market Watch row tint |
| `SYMBOL_DESCRIPTION` | `<= 63` chars custom label | `<= 63` chars custom label | Cleared of inherited origin text |
| Session Origin | `EURUSD` (24/5 FX) | `AAPL.NAS` (Stock hours) | Exact broker server schedule |

### 7.2. Recipe File Schema (`MQL5\Files\SyntheticBenchmarks\<Symbol>.cfg`)

Each recipe is plain ANSI `Key=Value` text. Individual legs use pipe-delimited fields (`Symbol|Weight|UseAskForBid|LegScale`):

```ini
Enabled=true
Symbol=USD_EW5
GroupPath=Benchmarks
Description=USD EW5 Portfolio Benchmark (Analysis)
Currency=USD
CalcMode=0
TradeCalcMode=0
Digits=5
BaseMultiplier=38.0279735641
BgColor=11829830
AnchorTime=1782864000
Formula=38.027974*pow(ask(EURUSD),-0.20000)*pow(ask(GBPUSD),-0.20000)*pow(ask(AUDUSD),-0.20000)*pow(USDJPY,0.20000)*pow(USDCHF,0.20000)
LegCount=5
Leg0=EURUSD|-0.2000000000|1|1.0000000000
Leg1=GBPUSD|-0.2000000000|1|1.0000000000
Leg2=AUDUSD|-0.2000000000|1|1.0000000000
Leg3=USDJPY|0.2000000000|0|1.0000000000
Leg4=USDCHF|0.2000000000|0|1.0000000000
```

### 7.3. Developer API: Building a Custom Benchmark Script

Any new multi-leg benchmark script requires only initializing `CSyntheticBenchmarkEngine` and registering legs:

```mql5
#property script_show_inputs
#include <MyIncludes\SyntheticBenchmark_Engine.mqh>

void OnStart()
  {
   CSyntheticBenchmarkEngine engine;

   // 1. Initialize target symbol under Custom\Benchmarks\EUR_CROSS3
   if(!engine.Init("EUR_CROSS3", "Benchmarks", "EUR 3-Cross Benchmark (Analysis)",
                   BASKET_GEOMETRIC_POW, SYMBOL_CALC_MODE_FOREX,
                   1.0, 5, clrDarkSlateBlue, "EUR"))
      return;

   // 2. Register component legs (Symbol, Weight, UseAskForBid)
   if(!engine.AddLeg("EURUSD", 1.0 / 3.0, false) ||
      !engine.AddLeg("EURGBP", 1.0 / 3.0, false) ||
      !engine.AddLeg("EURJPY", 1.0 / 3.0, false))
      return;

   // 3. Create Custom Symbol inheriting FX sessions from EURUSD
   if(!engine.EnsureCustomSymbol("EURUSD"))
      return;

   // 4. Backfill 365 days of M1 history anchored to Base = 100.0 on 2026.07.01
   datetime end_t   = TimeCurrent();
   datetime start_t = end_t - 365 * 86400;
   if(!engine.SyncAndBuildHistory(start_t, end_t, true, true, D'2026.07.01 00:00', 100.0))
      return;

   // 5. Persist Zero-Recompile recipe for Benchmarks_LiveService & push initial tick
   engine.SaveRecipe(true);
   engine.PushLiveTick(true);

   ChartOpen("EUR_CROSS3", PERIOD_CURRENT);
  }
```
