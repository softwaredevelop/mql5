---
name: mql5-workspace-catalog
description: Verified core library catalog (A–F), Engine–Wrapper/Micro-Kernel/SSOT architecture rules, backward-compatibility mandate, broker portfolios, terminal constraints, and open roadmap for the Professional MQL5 Indicator Suite. Use whenever referencing, reusing, extending, or auditing any existing project .mqh or .mq5 module.
---

# Architectural Ecosystem, Verified Suite Catalog & Workspace State

## Engine–Wrapper, Composition & Micro-Kernel

- **Engines (`.mqh` in `<MyIncludes\>`):** headless, pure-math, stateful DSP classes. Never touch chart plots, GUI objects, or visual indicator buffers.
- **Wrappers (`.mq5` in `Indicators\`):** thin graphical/MTF shells — user inputs, plot/buffer binding, MTF fast-path sync, chart objects/HUDs/dashboards, event handlers.
- **Composition over inheritance:** embed calculators as stack/member variables (`m_ma_engine`, `m_ha_engine`) or cleanly managed pointers.
- **Component-based micro-kernel:** isolate growing algorithm families into per-algorithm files (e.g., `<MyIncludes\MACalculators\SMA_Calculator.mqh>`) inheriting from a pure abstract base (`CBaseMACalculator`), wired through a unified Facade/Factory.
- **Single Source of Truth (SSOT) & pay-only-for-what-you-use:** unified indicators delegate to existing core calculators and instantiate only the active strategy.

## Backward Compatibility Mandate

Core shared engines (`RSI_Engine`, `RSI_Pro_Calculator`, `Divergence_Engine`, `Autocorrelation_Calculator`, `MathStatistics_Calculator`, `GannHiLo_Calculator`, `Ehlers_Bands_Calculator`, `Ehlers_Channel_Calculator`, `Ehlers_Smoother_Calculator`, `HeikinAshi_Tools`, `DataSync_Tools`, `MovingAverage_Engine`, `ATR_Calculator`, `ClustersVolumeProfile_Calculator`, `Fractal_Engine`) **must preserve 100% backward compatibility** for existing class names, `Init()` overloads, `Calculate()` signatures, and `virtual` hooks. Brand-new standalone engines without external dependents use clean-slate signatures. State explicitly in `## 1. Elemzés és Terv` which compatibility surface was touched and how it was preserved.

## Verified Core Library & Suite Catalog

> **Grounding rule:** Do not guess signatures or internal bodies of files marked *"verify source before editing"* if not present in the current context — ask the user or read the file first.

### A) Core Infrastructure (`MQL5\Include\MyIncludes\`)

- `HeikinAshi_Tools.mqh` (`v3.10`): `CHeikinAshi_Calculator`, `ENUM_APPLIED_PRICE_HA_ALL` (negative HA values `-1..-7` + standard `PRICE_*_STD`).
- `DataSync_Tools.mqh` (`v1.20`): `CDataSync::EnsureHTFDataReady`, `CDataSync::OnTimerUpdate`.
- `ATR_Calculator.mqh` (`v3.11`): `CATRCalculator`, `CATRCalculator_HA`, `ENUM_ATR_SOURCE`, `ENUM_CANDLE_SOURCE`.
- `MovingAverage_Engine.mqh` (`v3.60`): `CMovingAverageCalculator`, `CMovingAverageCalculator_HA`, `ENUM_MA_TYPE` (`SMA, EMA, SMMA, LWMA, TMA, DEMA, TEMA, VWMA, HMA` under `MACalculators\Base_Calculator.mqh`).
- `MathStatistics_Calculator.mqh` (`v2.00`): `CMathStatisticsCalculator` (include guard, ALU `d*d`, `1e-16` variance guard, `[-1,+1]` clamping, `> 1e-12` `MathLog` guard).
- `Divergence_Engine.mqh` (`v2.01`): `CDivergenceEngine`, `ENUM_DIVERGENCE_TYPE`, `ENUM_DIV_FILTER_MODE` (strictly closed-bar confirmation, `m_last_processed_bar` duplicate guard, neighbor `EMPTY_VALUE` guards).
- `Fractal_Engine.mqh` (`v2.10`): `CFractalEngine`, unified `ENUM_FDI_METHOD` (`FDI_SEVCIK_BROWNIAN=0`, `FDI_SEVCIK_CANONICAL=1`, `FDI_SEVCIK_RETAIL=2`, `FDI_EHLERS_CLASSIC=3` + `#define` legacy aliases `FDI_NORMALIZED_BROWNIAN`, `FDI_CANONICAL_SEVCIK`, `FDI_RETAIL_CLASSIC`). Supports 1-D `CalculateFDIPoint*` and High/Low `CalculateFDIPointHL*` (`prev_d` flat-bar carry), scale-aware `ScaleChaos` (`D - 1.0` for Ehlers/Brownian; `(D - 1.0) * 2.0` for Canonical/Retail), and `GetEffectivePeriod()` (auto-even in Ehlers mode).

### B) Fractal, Chaos, ADX, Ehlers DSP & Oscillator Suite

- `RSI_Engine.mqh` (`v2.10`), `RSI_Pro_Calculator.mqh` (`v5.10`), `RSI_Pro.mq5` (`v6.21`): `InpInstanceID`, `CDivergenceEngine`, MTF divergences, `ChartWindowFind()` self-window detection. Doc: `RSI_Pro_Documentation.md`.
- `FRAMA_Calculator.mqh` (`v2.10`) + `FRAMA_Pro.mq5` (`v1.10`): `ENUM_FRAMA_CALC_MODE` (`FRAMA_EHLERS_CLASSIC`, `FRAMA_SEVCIK_BROWNIAN`, `FRAMA_SEVCIK_CANONICAL`), `CFRAMACalculator` + `_HA`, `CalculateOnArray`, 4 buffers (`FRAMA`, `Color`, `DRAW_NONE` `Fractal Dim (D)`, `DRAW_NONE` `Adaptive Alpha`). Doc: `FRAMA_Pro_Documentation.md`.
- `ChaosWeightedRSI_Calculator.mqh` (`v3.01`) + `ChaosWeightedRSI_Pro.mq5` (`v4.01`): Uses `CFractalEngine v2.10` (`FDI_SEVCIK_CANONICAL` default, zero-copy `high/low` Ehlers), `ENUM_WRSI_COLOR_MODE` (`MONOCHROME` / `BULL_BEAR > 50` via invariant 3-buffer `DRAW_COLOR_LINE`, Signal Line on Buffer 2), `CDivergenceEngine`, `InpInstanceID`. Doc: `ChaosWeightedRSI_Pro_Documentation.md`.
- `ChaosWeightedStochastic_Calculator.mqh` (`v3.00`) + `ChaosWeightedStochastic_Pro.mq5` (`v3.00`): Uses `CFractalEngine v2.10` (`FDI_SEVCIK_CANONICAL` default, Ehlers on `m_src_high/low`), monochrome 2-buffer `%K`/`%D`, `CDivergenceEngine`, `10/20/50/80/90` levels, `InpInstanceID`. Doc: `ChaosWeightedStochastic_Pro_Documentation.md`.
- `FDI_Calculator.mqh` (`v4.00`) + `FDI_Pro.mq5` (`v3.00`): Uses `CFractalEngine v2.10` (`FDI_SEVCIK_BROWNIAN` default + Ehlers High/Low), 3-buffer `DRAW_COLOR_LINE`/`HISTOGRAM` + lazy-VWMA Signal Line, auto-calibrated `GetTheoreticalRandomWalkD() ± 0.05` thresholds. Doc: `FDI_Pro_Documentation.md`.
- `DMI_Engine.mqh` (`v1.40`) + `ADX_Calculator.mqh` (`v3.40`) + `ADX_Pro.mq5` (`v4.00`): State-safe `2048` resize, `1.0e-12` guards, clean `EMPTY_VALUE` warmup, `INDICATOR_MINIMUM = 0.0`, atomic `CopyRates` + Two-Pointer $O(N)$ MTF Fast-Path. Doc: `ADX_Pro_Documentation.md`.
- **Other Ehlers DSP, volatility & ensemble modules (verify source before editing):** `Ehlers_Smoother_Calculator.mqh` (`v4.00`, `SUPERSMOOTHER`/`ULTIMATESMOOTHER`, `#ifndef ENUM_INPUT_SOURCE_DEFINED`), `MAMA_Calculator.mqh`, `Laguerre_Engine.mqh`, `Laguerre_RSI_Calculator.mqh`, `Cyber_Cycle_Calculator.mqh`, `Roofing_Filter_Calculator.mqh`, `Ehlers_Bands_Calculator.mqh` (`v3.00`, `BANDS_RMS_RESIDUAL`/`BANDS_CLASSIC_STDEV`), `Ehlers_Bands_PercentB_Calculator.mqh` (`v1.10`) + `Ehlers_Bands_PercentB_Pro.mq5` (`v2.12`), `Ehlers_Channel_Calculator.mqh` (`v2.00`, arg order: `middle, upper, lower`), `Ehlers_Channel_PercentC_Calculator.mqh` (`v1.00`) + `Ehlers_Channel_PercentC_Pro.mq5` (`v2.00`), `Ehlers_Unified_Channel_Calculator.mqh` (`ENUM_EHLERS_ENVELOPE_MODE`), `Ehlers_Squeeze_Calculator.mqh` (`v1.11`) + `Ehlers_Squeeze_Pro.mq5` (`v1.10`, 11-param `Init()`), `Bollinger_Bands_Calculator.mqh`, `KeltnerChannel_Calculator.mqh`, `Donchian_Calculator.mqh` (`ENUM_DONCHIAN_PRICE_TYPE`), `Squeeze_Calculator.mqh`, `InitialBalance_Engine.mqh`, `GannHiLo_Calculator.mqh` (`v4.00`) + `Gann_HiLo_Pro.mq5` (`v5.00`, non-repainting), `MACD_Calculator.mqh`, `StochasticFast/Slow_Calculator.mqh`, `OBV_Calculator.mqh`, `MFI_Calculator.mqh`, `VolumePressure_Calculator.mqh`, `Ensemble_Voting_Calculator.mqh` (9 classical voters), `DSP_Ensemble_Calculator.mqh` (8 zero-lag DSP voters).

### C) Synthetic Benchmark Suite (Zero-Recompile Architecture)

- `SyntheticBenchmark_Engine.mqh` (`v2.05`): Multi-leg basket engine under `Custom\Benchmarks\` (`SYMBOL_TRADE_MODE_DISABLED`, `63`-char description limit guard, `SYMBOL_BACKGROUND_COLOR`, asymmetric `Bid`/`Ask` mirroring, `BASKET_GEOMETRIC_POW` & `BASKET_ARITHMETIC_SUM`, Anchor Base-100 scaling, Two-Pointer M1 alignment, `WaitForComponentHistory` server-tip verification, `HasActiveSession`, passive `LoadRecipe(..., false)` & `SubscribeAllLegs()`, `.cfg` recipes in `MQL5\Files\SyntheticBenchmarks\`).
- `Build_FX_Benchmark.mq5` (`v1.04`): Presets `USD_EW5`, `USD_EW6`, `USD_EW7`, `USD_BBDXY` (2026 post-June-30 Bloomberg rebalance weights with official 7.00% CNH cap across 10 broker pairs, default anchor `D'2026.07.01 00:00'`).
- `Build_Equity_Benchmark.mq5` (`v1.03`): Presets `MAG7_EW` (`AAPL..TSLA .NAS`) and `EQ_EW9` (`+ JPM.NYSE, BAC.NYSE`), session inheritance from `AAPL.NAS` (`11:05–02:55` Mon–Thu, `11:05–23:00` Fri), default YTD anchor `D'2026.01.01 00:00'`.
- `Benchmarks_LiveService.mq5` (`v1.04`): `#property service`, waits for `TERMINAL_CONNECTED`, self-healing `InpStartupGapDays = 7` full M1 catch-up, reconnect/sleep-wake (`>120s`) `HealActiveSlotGaps`, `InpActiveSymbols` whitelist, passive folder scan every `900s`. Doc: `Synthetic_Benchmark_Suite_Documentation.md`.

### D) Specialized FX Factor Suite (Dual Benchmark Source)

- `USD_Index_Calculator.mqh` (`v1.11`) + `USD_Index_Pro.mq5` (`v1.10`): Equal-Weighted 7-pair G8 USD Index (`EURUSD, GBPUSD, AUDUSD, NZDUSD` sign `-1`, `USDJPY, USDCHF, USDCAD` sign `+1`), Two-Pointer timestamp alignment, `Base-100` / `Cum%` (3 digits, no signal line).
- `FX_Beta_Calculator.mqh` (`v3.00`) + `FX_Beta_Pro.mq5` (`v3.00`): `FX_ORIENT_ALIGNED` / `RAW`, Chan O(1).
- `FX_Alpha_Calculator.mqh` (`v3.00`) + `FX_Alpha_Pro.mq5` (`v3.00`): `ALPHA_DIR_CHART` / `VS_USD`, `Cum%` / `bps` / `tStat`, Chan O(1).
- `FX_Correlation_Calculator.mqh` (`v2.00`) + `FX_Correlation_Pro.mq5` (`v2.00`): `Log-Returns` / `Raw Price`, `[-1.05, +1.05]` fixed scale, Chan O(1).
  - All three FX factor modules support `ENUM_FX_BENCH_SOURCE` (`FX_BENCH_CUSTOM_SYMBOL` default e.g. `"USD_EW5"` + `FX_BENCH_EW7_INTERNAL` built-in 7-pair G8), 100% backward-compatible `Init()` overloads, `EnsureDataReady()`, Two-Pointer custom sync, Chan O(1). Docs: `FX_*_Pro_Documentation.md`.
- `FX_Beta_Alpha_Dashboard_Pro.mq5` (`v3.00`, `FAD_` prefix, dual benchmark source, `g_min_req_bars` D1 guard). Doc: `FX_Beta_Alpha_Dashboard_Pro_Documentation.md`.
- `FX_Correlation_Dashboard_Pro.mq5` (`v1.00`, 2-column `Symbol` + `FX Corr`, `FCD_` prefix, dual benchmark source, `g_min_req_bars` D1 guard). Doc: `FX_Correlation_Dashboard_Pro_Documentation.md`.

### E) Cross-Asset & Statistical / Structure / Volume Tools (verify source before editing)

- **Universal Cross-Asset Factor Suite:** `Beta_Calculator`/`Beta_Pro`, `Alpha_Calculator`/`Alpha_Pro`, `Correlation_Calculator`/`Correlation_Pro`, `Beta_Alpha_Dashboard_Pro`, `Correlation_Dashboard_Pro` (3-mode sync `ACTIVE_OVERLAP`, `COMMON_BRIDGE`, `TIME_HOLD`, extended `4x–6x` benchmark lookback).
- **Statistical, Structure & Volume Tools:**
  - `Autocorrelation_Calculator.mqh` (`v3.00`) + `Autocorrelation_Pro.mq5` (`v2.00`): configurable `InpLag`, Synthetic HA, Chan O(1), `0=MeanRev, 1=Random, 2=Momentum`.
  - `VScore_Calculator.mqh` + `VScore_Dual_Dashboard_Pro.mq5` (`v4.00`): 4-corner, 1-Row Widget, `TitleHeader`, 7-zone Super-Thermal palette.
  - `Symbol_Switcher_Pro.mq5` (`v2.00`): 4-corner dynamic `InpColumns x InpRowsPerCol` grid, seamless `OBJPROP_BORDER_COLOR`, live Market Watch sync.
  - `Previous_Highs_Lows_Calculator.mqh` (`v1.10`) + `Previous_Highs_Lows_Pro.mq5` (`v1.10`): `H1/H4/D1/W1/MN1/Year`, `0`-index current-only, `M0..Mk` midpoints, percentile zones, `BlendColor()`, 5 hidden EA buffers.
  - `MSB_OB_Toolkit_Calculator.mqh` (`v1.20`) + `MSB_OB_Toolkit_Pro.mq5` (`v1.20`): closed-bar state machine, `ENUM_APPLIED_PRICE_HA_ALL`, dotted POC midlines, MTF Fast-Path, 4 `DRAW_NONE` buffers (`Reliability (%)`, `HP-OB Count`, `Active OBs`, `Momentum Z`).
  - `Momentum_ZScore_Calculator.mqh` (`v1.00`) + `Momentum_ZScore_Pro.mq5` (`v1.00`): standardized `K`-bar velocity, Chan O(1), 7-zone palette.
  - `ClustersVolumeProfile_Calculator.mqh` (`v2.20`) + `ClustersVolumeProfile_Pro.mq5` (`v3.01`): K-Means clustering, in-place zero-flicker upsert, `PALETTE[10]`, `InpPOCLineStyle`/`Width`, 2 `DRAW_NONE` buffers (`Active Cluster ID`, `Active Cluster POC`).

### F) User Broker Environments & Open Roadmap

- **Broker 1 Portfolio:** `USDOLLAR`, `EURUSD`, `USDJPY`, `GBPUSD`, `USDCHF`, `AUDUSD`, `XAUUSD`, `US500`, `NDX100`, `DAX40`, `USOUSD`, `ETHUSD`, `AAPL.NAS`, `MSFT.NAS`, `GOOGL.NAS`, `AMZN.NAS`, `META.NAS`, `NVDA.NAS`, `TSLA.NAS`, `JPM.NYSE`, `BAC.NYSE`, `VIX` (Stock hours: Mon–Thu `11:05–02:55`, Fri `11:05–23:00`).
- **Broker 2 Portfolio:** `DXY`, `EURUSD`, `USDJPY`, `GBPUSD`, `USDCHF`, `AUDUSD`, `XAUUSD`, `US500`, `USTEC`, `DE40`, `XTIUSD`, `ETHUSD`, `VIX`.
- **MT5 Terminal Note:** User typically keeps `TERMINAL_MAXBARS = 100,000` (temporarily raising to `200,000+` when calibrating new annual anchor multipliers).
- **Planned Future Task (Roadmap):** Integrate `FRAMA` into `MovingAverage_Engine.mqh` (as `MACalculators\FRAMA_Calculator.mqh` with `FRAMA_EHLERS` / `FRAMA_SEVCIK` enum values in `ENUM_MA_TYPE`, preserving the 1-period `Init(period, ma_type)` signature).
