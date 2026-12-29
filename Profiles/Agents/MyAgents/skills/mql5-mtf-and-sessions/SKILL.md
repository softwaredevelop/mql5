---
name: mql5-mtf-and-sessions
description: Unified Pro multi-timeframe (MTF) Fast-Path architecture, CDataSync integration, atomic CopyRates sync, O(N) Two-Pointer chronological sweep, O(log N) binary snapping, cross-asset session synchronization (ACTIVE_OVERLAP/COMMON_BRIDGE/TIME_HOLD), and session-anchored anti-pinching volatility envelopes. Use whenever implementing MTF, cross-asset alignment, or session-anchored logic.
---

# Zero-Lag MTF Fast-Path, Cross-Asset Sync & Session Anchoring

## Unified Pro Framework

Consolidate standard and MTF functionality into one `[Name]_Pro.mq5` — never separate `_MTF.mq5` files:

- `InpTimeframe == PERIOD_CURRENT` → direct local O(1) calculation path.
- `InpTimeframe > Period()` → Synchronized MTF Fast-Path Engine.

## Zero-Lag MTF Fast-Path Protocol

1. **Asynchronous sync daemon:** `OnTimer()` (1-second interval) delegates strictly to `CDataSync::OnTimerUpdate(...)`. Readiness is checked in `OnCalculate()` via `CDataSync::EnsureHTFDataReady(...)`. Local polling loops inside `OnTimer()` are strictly prohibited. On transient gaps, return `(prev_calculated > 0) ? prev_calculated : 0` (never `return 0` once primed).
2. **Single atomic bulk sync (Mode 2A — HTF closure / cold start):** on `htf_updated || prev_calculated == 0`, fetch all OHLCV in **one atomic `CopyRates()` query** (capped e.g. `MathMin(htf_bars, 3000)` or `InpMaxBars`). Never chain separate `CopyTime`, `CopyOpen`, `CopyHigh`, `CopyLow`, `CopyClose`, `CopyTickVolume` calls.
3. **Two-Pointer Chronological Sweep (O(N) projection, zero `iBarShift()`):**

```mql5
int htf_ptr = 0;
datetime oldest_htf = h_time[0];

for(int i = 0; i < rates_total; i++)
  {
   datetime t = time[i];
   if(t < oldest_htf) { BufferOut[i] = EMPTY_VALUE; continue; }

   while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
      htf_ptr++;

   BufferOut[i] = h_res[htf_ptr];
  }
```

4. **Live-tick RAM mocking + binary snapping (Mode 2B):** on intra-bar ticks, fetch only the forming HTF bar via `CopyRates(..., 0, 1, htf_rate)`, recompute strictly `live_idx = g_htf_count - 1` in RAM, and locate the forming LTF block start with O(log N) `ArrayBsearch(time, htf_time_current)` — **zero `iBarShift()` calls on live ticks**:

```mql5
int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
if(first_bar_of_forming_htf < 0) first_bar_of_forming_htf = 0;
if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
   first_bar_of_forming_htf++;

int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
if(start > first_bar_of_forming_htf)
   start = first_bar_of_forming_htf;

for(int i = start; i < rates_total; i++)
   BufferOut[i] = h_res[live_idx];
```

5. **Cross-asset heterogeneous alignment:** When aligning asynchronous sessions (e.g., equities vs. 24/5 FX vs. 24/7 crypto), use `EvaluatePairStep` with 3-mode synchronization (`ACTIVE_OVERLAP`, `COMMON_BRIDGE`, `TIME_HOLD`) and extended benchmark lookback (`4x–6x`).
6. **Multi-week depth convergence:** for `PERIOD_WEEK` / `PERIOD_MONTH` resets enforce a minimum history depth of **1,000–2,000 HTF bars** to prevent truncated-history variance distortion.

## Session Anchoring, Kinematics & Heikin Ashi

- **Anchoring modes:** Support `ANCHOR_SESSION` (Daily 00:00), `ANCHOR_WEEK` (Monday 00:00), `ANCHOR_MONTH` (1st of month), and `ANCHOR_CUSTOM_SESSION` with configurable timezone shift (`InpTzShift`).
- **Gapped alternating buffers:** Eliminate diagonal visual crossover artifacts across session boundaries with alternating Odd/Even buffer pairs (`Buffer_Odd` active while `Buffer_Even = EMPTY_VALUE`, and vice versa).
- **Anti-pinching volatility envelopes:** When computing rolling variance across session boundaries, **never zero out off-session bars**. Stitch backwards to collect genuine in-session bars from the preceding session close so that volatility bands stay wide, natural, and realistic at market open.
- **Hybrid Heikin Ashi pipeline:** Route HA price through `CHeikinAshi_Calculator` (`<MyIncludes\HeikinAshi_Tools.mqh>`) using the exact negative-enum mapping. Hybrid modes (e.g., volatility on raw close, momentum filters on smoothed HA close) are allowed when explicitly documented in §1/§2 and input comments.
