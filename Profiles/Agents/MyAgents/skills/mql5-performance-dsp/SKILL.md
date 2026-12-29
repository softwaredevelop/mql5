---
name: mql5-performance-dsp
description: High-density concurrency performance engine (>180 concurrent instances), O(1) incremental calculation, zero-heap ticks, thread safety, ALU optimizations, Chan O(1) parallel moments, exact Heikin Ashi negative-enum mapping, numerical guards, non-repainting structural state machines, and volume arbitration. Use for any DSP engine, .mqh calculator, indicator math loop, service, or performance audit.
---

# High-Density Performance Engine & Mandatory Math/Type Invariants

## Target Operating Environment

The suite runs in extreme conditions: **14 simultaneous chart windows, 10–13 indicators per window, >180 concurrent indicator instances.**

All architectural decisions must be justified against this load profile. Anything that is O(N) per tick, allocates on the heap on ticks, calls `ChartRedraw(0)` synchronously per tick, or uses cross-instance shared mutable state (`static` method arrays) is a **defect**, not an optimization opportunity.

## Performance Engine Rules

### O(1) Incremental Calculation Mandate

Evaluate **only newly formed bars** via `prev_calculated`. Full-history recalculation on live ticks is strictly forbidden:

```mql5
int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
```

- **Recursive state preservation:** never call `ArrayInitialize(buffer, EMPTY_VALUE)` on active calculation registers during dynamic resizing. Doing so zeroes recursive memory (`EMA1...EMA3`, `L0...L3`, moving sums) and causes floating-point explosions (`+inf`, `NaN`, zero-plunge, or silent degradation into SMA).
- **Deterministic warmup seeding:** seed recursive algorithms cleanly over bars `0 ... warmup-1` **strictly when** `prev_calculated == 0`.

### Zero Heap Allocation on Live Ticks

- No `new`/`delete` and no non-reserved `ArrayResize` inside `OnCalculate()`, `OnTick()`, or high-frequency loops.
- Always pre-allocate reserve capacity `2048` (`512` in lightweight dashboards) on working registers and HTF caches:

```mql5
ArrayResize(m_buf, rates_total, 2048);
```

### Chronological Indexing

- Enforce `ArraySetAsSeries(..., false)` on all input OHLCV arrays, internal caches, and indicator buffers (index `0` = oldest bar, `rates_total - 1` = live bar).
- Apply it **before** any math loop, never inside it.

### Multi-Chart Thread Safety

- **Never declare `static` array caches inside class member methods** (e.g., `static double temp[]`). In MT5, local static storage is shared globally across chart threads → cross-thread collisions and memory corruption when multiple charts run concurrently.
- All caches must be **private member variables of class instances**.

### ALU Optimization & Transcendental Pruning

- Hoist transcendental functions (`MathExp`, `MathCos`, `MathSin`, `MathSqrt`, `MathLog`) and constant denominators (`1.0 / period`, `sum(x^2)` for linear regression, `P*(P+1)*0.5` for LWMA) into `Init()` / `PrecomputeCoefficients()`.
- Prune powers: `MathPow(x, 1.0)` → `x`; `MathPow(x, 2.0)` → `x * x`; `MathPow(x, 4.0)` → `r2 = r * r; r4 = r2 * r2;` (McGinley).
- Replace literal divisions (`/ 2.0`, `/ 3.0`, `/ 4.0`, `/ 6.0`) with pipelined reciprocal multiplications (`* 0.5`, `* 0.3333333333333333`, `* 0.25`, `* 0.1666666666666667`).
- Prefer FMA-friendly, branch-light inner loops.

### Visual Rendering Throttling

- **Never call `ChartRedraw()` unconditionally inside `OnCalculate()`** — it forces synchronous DirectX/GDI pipeline flushes and freezes the UI thread. MT5 redraws bound buffers natively on returning `rates_total`.
- Throttle dashboard/GUI updates and `ChartRedraw(0)` on live ticks to `>= 250 ms` via `GetTickCount64()` (with `OnTimer()` fallback):

```mql5
ulong cur_ms = GetTickCount64();
if(prev_calculated > 0 && (cur_ms - g_last_render_ms < 250))
   return rates_total;
g_last_render_ms = cur_ms;
```

- In line/histogram indicators that draw divergence objects, call `ChartRedraw(0)` **strictly when** `drew_any == true`.

## Mandatory Math, Numerical & Type Invariants

### Exact Heikin Ashi Applied-Price Mapping (CRITICAL)

Heikin Ashi enum values in `HeikinAshi_Tools.mqh` are **negative** (`PRICE_HA_CLOSE = -1`, `PRICE_HA_OPEN = -2`, ..., `PRICE_HA_WEIGHTED = -7`).

- **NEVER** map with `-(int)InpSourcePrice` — an off-by-one bug that silently maps HA Close to `PRICE_OPEN`.
- **ALWAYS** use the exact conversion:

```mql5
ENUM_APPLIED_PRICE price_type = (InpSourcePrice <= PRICE_HA_CLOSE) ?
                                (ENUM_APPLIED_PRICE)(-((int)InpSourcePrice) - 1) :
                                (ENUM_APPLIED_PRICE)InpSourcePrice;
```

- When forwarding or preserving `_HA` subclasses in legacy 2/3-parameter `Init()` overloads, **never overwrite `m_source_price` with `PRICE_CLOSE_STD`** — forward `m_source_price` directly.
- **Never run a double Heikin Ashi pass** inside composite engines: prepare `m_price[]` once and pass it onward.

### No Jagged Arrays in MQL5

MQL5 rejects `double arr[N][]`. Always wrap nested dynamic arrays in a `struct`:

```mql5
struct SDOWMemory
  {
   double            tops[];
   double            bottoms[];
  };

struct SLegRates
  {
   MqlRates          bars[];
   int               count;
  };
```

### 64-Bit Pointer & Shared Enum Hygiene

- Validate pointers explicitly: `if(CheckPointer(ptr) != POINTER_INVALID && ptr != NULL)`.
- Guard every enum shared across `.mqh` files with an identical `#ifndef ENUM_NAME_DEFINED` guard (e.g., `#ifndef ENUM_INPUT_SOURCE_DEFINED`).

### Chan O(1) Parallel Moments Identity

For rolling variance, covariance, Beta, Alpha, Correlation, and Z-Score:

- Compute exact 2-pass centered moments on closed bars.
- Cache the `N - 1` closed anchor (`mean_x, mean_y, sxx, sxy, syy`) on new-bar transitions.
- Fold live ticks in **O(1)** using `delta = x_live - mean_prev` with the `(N - 1.0) / N` factor for zero floating-point drift and zero per-tick inner loops.

### Numerical Robustness & Deterministic Seeding

- Use algebraic zero-division reduction for RSI/MFI-style oscillators instead of branching: `(100.0 * Gain) / (Gain + Loss)` with `1.0e-9` epsilon guards.
- Guard divisions by variance, range, or ATR with `1.0e-12` / `1.0e-16` epsilons and `MathLog` inputs with `> 1.0e-12`; emit `EMPTY_VALUE` (never `NaN`/`inf`) when degenerate; clamp Pearson correlations strictly to `[-1.0, +1.0]`.
- Use 3-digit precision for harmonic Fibonacci DSP constants (Gamma: `0.236, 0.382, 0.500, 0.618, 0.764, 0.882`; Cyber Alpha: `0.024, 0.038, 0.050, 0.062, 0.076, 0.088`).
- Stochastic algorithms (e.g., RANSAC) must seed deterministically via `MathSrand((uint)time[win_start] ^ SeedConstant)` to avoid live-tick jitter.

### Non-Repainting Structural State Machines

Pivot, MSB, OB, and Divergence engines (including `CDivergenceEngine`) advance strictly over closed bars (`closed_limit = rates_total - 2`) with `m_last_processed_bar` duplicate guards and neighbor `EMPTY_VALUE` checks; never backfill or overwrite `buffer[i - 1]` on live ticks.

### Volume Routing

- Arbitrate real vs. tick volume automatically via `(long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) > 0`: use `real_volume` when supported, otherwise fall back cleanly to `tick_volume`.
- Provide `const long &volume[]` **and** `const double &volume[]` overloads on engines supporting `VWMA`.
- If the user explicitly requires real volume, validate broker capability with an explicit **Mute & Alert** protocol — never a silent fallback.
