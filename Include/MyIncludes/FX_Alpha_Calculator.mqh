//+------------------------------------------------------------------+
//|                                           FX_Alpha_Calculator.mqh|
//|      Quantitative Engine for Single-Symbol Rolling FX Alpha      |
//|      VERSION 1.00: Composition over CUSDIndexCalculator,         |
//|                    Cum%, bps/bar & Residual t-Stat (Chan O(1))   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef FX_ALPHA_CALCULATOR_MQH
#define FX_ALPHA_CALCULATOR_MQH

#include <MyIncludes\USD_Index_Calculator.mqh>

//--- Benchmark Source Mode Enum
#ifndef ENUM_ALPHA_BENCH_MODE_DEFINED
#define ENUM_ALPHA_BENCH_MODE_DEFINED
enum ENUM_ALPHA_BENCH_MODE
  {
   ALPHA_BENCH_EW_USD,     // Equal-Weighted 7-Pair G8 USD Index
   ALPHA_BENCH_CUSTOM      // Custom Benchmark Symbol (e.g., DXY, BTCUSD)
  };
#endif

//--- Alpha Directional Perspective Enum
#ifndef ENUM_ALPHA_DIR_MODE_DEFINED
#define ENUM_ALPHA_DIR_MODE_DEFINED
enum ENUM_ALPHA_DIR_MODE
  {
   ALPHA_DIR_CHART,        // Chart Direction (+Alpha = Long Edge, -Alpha = Short Edge)
   ALPHA_DIR_VS_USD        // Non-USD Currency Strength (+Alpha = Base/Quote Non-USD Strong vs USD)
  };
#endif

//--- Alpha Output Scale Mode Enum
#ifndef ENUM_ALPHA_SCALE_MODE_DEFINED
#define ENUM_ALPHA_SCALE_MODE_DEFINED
enum ENUM_ALPHA_SCALE_MODE
  {
   ALPHA_SCALE_CUM_PCT,    // Rolling Window Cumulative Excess Return (%)
   ALPHA_SCALE_BPS_BAR,    // Average Excess Return per Bar (bps = 0.01%)
   ALPHA_SCALE_TSTAT_IR    // Regression Alpha t-Statistic (Noise-Normalized IR)
  };
#endif

//--- Alpha Color Logic Enum
#ifndef ENUM_ALPHA_COLOR_MODE_DEFINED
#define ENUM_ALPHA_COLOR_MODE_DEFINED
enum ENUM_ALPHA_COLOR_MODE
  {
   ALPHA_COLOR_REGIME,     // 5-Zone Excess Return Regime (Strong/Normal/Noise)
   ALPHA_COLOR_SIGN,       // 2-Zone Sign Split (Positive vs Negative)
   ALPHA_COLOR_SINGLE      // Uniform Single Color
  };
#endif

//+==================================================================+
//| CLASS: CFXAlphaCalculator (Single-Symbol Focused Engine)         |
//+==================================================================+
class CFXAlphaCalculator
  {
private:
   //--- Embedded Composition Engine
   CUSDIndexCalculator   m_usd_idx_calc;

   //--- Core Configuration
   string                m_target_symbol;
   ENUM_ALPHA_BENCH_MODE m_bench_mode;
   string                m_custom_bench_sym;
   ENUM_ALPHA_DIR_MODE   m_dir_mode;
   ENUM_ALPHA_SCALE_MODE m_scale_mode;
   ENUM_ALPHA_COLOR_MODE m_color_mode;
   int                   m_alpha_period;
   int                   m_max_bars;
   double                m_high_lvl;
   double                m_low_lvl;
   double                m_output_sign;
   double                m_sqrt_n;
   double                m_inv_nm2;

   //--- Instance-Scoped Working Registers (Chronological)
   double                m_bench_price[];
   double                m_bench_dummy_col[];
   double                m_bench_ret[];
   double                m_target_ret[];
   double                m_prev_target_close;
   double                m_prev_bench_close;

   //--- O(1) Chan Live-Tick Anchor State (for N-1 closed bars)
   double                m_closed_mean_x;
   double                m_closed_mean_y;
   double                m_closed_sxx;
   double                m_closed_sxy;
   double                m_closed_syy;
   double                m_chan_factor;     // (N - 1.0) / N
   double                m_inv_n;           // 1.0 / N
   int                   m_first_valid_ret;
   int                   m_first_alpha_idx;
   int                   m_last_rates_total;
   datetime              m_first_ref_time;
   datetime              m_prev_bar_time;
   datetime              m_last_bar_time;
   bool                  m_is_primed;

   double                ResolveOutputSign(const string symbol) const;
   double                ResolveColorIndex(const double alpha_val) const;
   double                FormatAlphaOutput(const double mean_x, const double mean_y,
                                           const double sxx, const double sxy, const double syy) const;
   double                ComputeExactWindowAlpha(const int end_idx) const;
   void                  CacheClosedNMinusOneState(const int closed_end_idx);

   bool                  RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                     const datetime &ref_time[], const double &ref_close[],
                                     double &out_alpha[], double &out_color[]);
   bool                  UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_alpha[], double &out_color[]);
   bool                  UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_alpha[], double &out_color[]);

public:
                     CFXAlphaCalculator(void);
                    ~CFXAlphaCalculator(void) {}

   bool                  Init(const string target_symbol,
                              const ENUM_ALPHA_BENCH_MODE bench_mode,
                              const string custom_bench_sym,
                              const string sym_eurusd, const string sym_gbpusd,
                              const string sym_audusd, const string sym_nzdusd,
                              const string sym_usdjpy, const string sym_usdchf,
                              const string sym_usdcad,
                              const int alpha_period,
                              const ENUM_ALPHA_DIR_MODE dir_mode,
                              const ENUM_ALPHA_SCALE_MODE scale_mode,
                              const ENUM_ALPHA_COLOR_MODE color_mode,
                              const double high_alpha_lvl,
                              const double low_alpha_lvl,
                              const int max_bars);

   bool                  Calculate(const ENUM_TIMEFRAMES calc_tf,
                                   const int rates_total,
                                   const int prev_calculated,
                                   const datetime &ref_time[],
                                   const double &ref_close[],
                                   double &out_alpha[],
                                   double &out_color[]);

   string                GetBasketSymbol(const int idx) const { return m_usd_idx_calc.GetSymbol(idx); }
   double                GetOutputSign(void) const { return m_output_sign; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CFXAlphaCalculator::CFXAlphaCalculator(void) : m_target_symbol(""),
   m_bench_mode(ALPHA_BENCH_EW_USD),
   m_custom_bench_sym(""),
   m_dir_mode(ALPHA_DIR_CHART),
   m_scale_mode(ALPHA_SCALE_CUM_PCT),
   m_color_mode(ALPHA_COLOR_REGIME),
   m_alpha_period(20),
   m_max_bars(3000),
   m_high_lvl(0.25),
   m_low_lvl(0.05),
   m_output_sign(1.0),
   m_sqrt_n(MathSqrt(20.0)),
   m_inv_nm2(1.0 / 18.0),
   m_prev_target_close(0.0),
   m_prev_bench_close(0.0),
   m_closed_mean_x(0.0),
   m_closed_mean_y(0.0),
   m_closed_sxx(0.0),
   m_closed_sxy(0.0),
   m_closed_syy(0.0),
   m_chan_factor(19.0 / 20.0),
   m_inv_n(1.0 / 20.0),
   m_first_valid_ret(0),
   m_first_alpha_idx(0),
   m_last_rates_total(0),
   m_first_ref_time(0),
   m_prev_bar_time(0),
   m_last_bar_time(0),
   m_is_primed(false)
  {
   ArraySetAsSeries(m_bench_price,     false);
   ArraySetAsSeries(m_bench_dummy_col, false);
   ArraySetAsSeries(m_bench_ret,       false);
   ArraySetAsSeries(m_target_ret,      false);
  }

//+------------------------------------------------------------------+
//| Resolve Alpha Output Sign Based on Directional Perspective       |
//+------------------------------------------------------------------+
double CFXAlphaCalculator::ResolveOutputSign(const string symbol) const
  {
   if(m_dir_mode == ALPHA_DIR_CHART)
      return 1.0;

// ALPHA_DIR_VS_USD:
// Measures relative strength of the non-USD currency leg vs USD.
// EURUSD (+1 -> EUR strong), USDJPY (-1 -> JPY strong when USDJPY falls).
   string base   = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
   string profit = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);
   StringToUpper(base);
   StringToUpper(profit);

   if(base == "USD")
      return -1.0;
   if(profit == "USD")
      return 1.0;

   string upper_sym = symbol;
   StringToUpper(upper_sym);
   int pos = StringFind(upper_sym, "USD");
   if(pos == 0)
      return -1.0;

   return 1.0;
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::Init(const string target_symbol,
                              const ENUM_ALPHA_BENCH_MODE bench_mode,
                              const string custom_bench_sym,
                              const string sym_eurusd, const string sym_gbpusd,
                              const string sym_audusd, const string sym_nzdusd,
                              const string sym_usdjpy, const string sym_usdchf,
                              const string sym_usdcad,
                              const int alpha_period,
                              const ENUM_ALPHA_DIR_MODE dir_mode,
                              const ENUM_ALPHA_SCALE_MODE scale_mode,
                              const ENUM_ALPHA_COLOR_MODE color_mode,
                              const double high_alpha_lvl,
                              const double low_alpha_lvl,
                              const int max_bars)
  {
   if(!SymbolInfoInteger(target_symbol, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Target symbol '%s' does not exist.", target_symbol);
      return false;
     }
   SymbolSelect(target_symbol, true);

   m_target_symbol    = target_symbol;
   m_bench_mode       = bench_mode;
   m_custom_bench_sym = custom_bench_sym;
   m_dir_mode         = dir_mode;
   m_scale_mode       = scale_mode;
   m_color_mode       = color_mode;
   m_alpha_period     = MathMax(4, alpha_period); // Requires N >= 4 for N-2 >= 2 residual DOF
   m_max_bars         = MathMax(200, max_bars);
   m_high_lvl         = MathMax(0.001, high_alpha_lvl);
   m_low_lvl          = MathMax(0.0, MathMin(m_high_lvl, low_alpha_lvl));

   m_inv_n       = 1.0 / (double)m_alpha_period;
   m_chan_factor = (double)(m_alpha_period - 1) * m_inv_n;
   m_sqrt_n      = MathSqrt((double)m_alpha_period);
   m_inv_nm2     = 1.0 / (double)(m_alpha_period - 2);

   if(m_bench_mode == ALPHA_BENCH_EW_USD)
     {
      if(!m_usd_idx_calc.Init(sym_eurusd, sym_gbpusd, sym_audusd, sym_nzdusd,
                              sym_usdjpy, sym_usdchf, sym_usdcad,
                              USDX_MODE_INDEX_100, USDX_COLOR_SINGLE, m_max_bars))
         return false;
     }
   else
     {
      if(!SymbolInfoInteger(m_custom_bench_sym, SYMBOL_EXIST))
        {
         PrintFormat("Critical Error: Custom benchmark symbol '%s' does not exist.", m_custom_bench_sym);
         return false;
        }
      SymbolSelect(m_custom_bench_sym, true);
     }

   m_output_sign      = ResolveOutputSign(m_target_symbol);
   m_is_primed        = false;
   m_first_valid_ret  = 0;
   m_first_alpha_idx  = 0;
   m_last_rates_total = 0;
   m_first_ref_time   = 0;
   m_prev_bar_time    = 0;
   m_last_bar_time    = 0;

   return true;
  }

//+------------------------------------------------------------------+
//| Resolve Plot Color Index                                         |
//+------------------------------------------------------------------+
double CFXAlphaCalculator::ResolveColorIndex(const double alpha_val) const
  {
   if(m_color_mode == ALPHA_COLOR_SINGLE || alpha_val == EMPTY_VALUE)
      return 0.0;

   if(m_color_mode == ALPHA_COLOR_SIGN)
      return (alpha_val >= 0.0) ? 1.0 : 3.0;

// ALPHA_COLOR_REGIME:
// 0 = Noise (-low < alpha < +low)
// 1 = Positive Normal (+low <= alpha < +high)
// 2 = Positive Strong (+high <= alpha)
// 3 = Negative Normal (-high < alpha <= -low)
// 4 = Negative Strong (alpha <= -high)
   if(alpha_val >= m_high_lvl)
      return 2.0;
   if(alpha_val >= m_low_lvl)
      return 1.0;
   if(alpha_val <= -m_high_lvl)
      return 4.0;
   if(alpha_val <= -m_low_lvl)
      return 3.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Compute Alpha Output in Selected Scale from Regression Moments   |
//+------------------------------------------------------------------+
double CFXAlphaCalculator::FormatAlphaOutput(const double mean_x, const double mean_y,
      const double sxx, const double sxy, const double syy) const
  {
   if(sxx <= 1.0e-16)
      return EMPTY_VALUE;

   double beta      = sxy / sxx;
   double alpha_bar = (mean_y - beta * mean_x) * m_output_sign;

   if(m_scale_mode == ALPHA_SCALE_CUM_PCT)
      return alpha_bar * (double)m_alpha_period * 100.0;

   if(m_scale_mode == ALPHA_SCALE_BPS_BAR)
      return alpha_bar * 10000.0;

// ALPHA_SCALE_TSTAT_IR
   double rss       = MathMax(0.0, syy - beta * sxy);
   double sigma_eps = MathSqrt(rss * m_inv_nm2);
   if(sigma_eps <= 1.0e-12)
      return EMPTY_VALUE;

   return (alpha_bar * m_sqrt_n) / sigma_eps;
  }

//+------------------------------------------------------------------+
//| Numerically Stable 2-Pass Centered Window Alpha                  |
//+------------------------------------------------------------------+
double CFXAlphaCalculator::ComputeExactWindowAlpha(const int end_idx) const
  {
   int start = end_idx - m_alpha_period + 1;
   if(start < 0)
      return EMPTY_VALUE;

   double sum_x = 0.0;
   double sum_y = 0.0;
   for(int j = start; j <= end_idx; j++)
     {
      if(m_bench_ret[j] == EMPTY_VALUE || m_target_ret[j] == EMPTY_VALUE)
         return EMPTY_VALUE;
      sum_x += m_bench_ret[j];
      sum_y += m_target_ret[j];
     }

   double mean_x = sum_x * m_inv_n;
   double mean_y = sum_y * m_inv_n;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int j = start; j <= end_idx; j++)
     {
      double dx = m_bench_ret[j]  - mean_x;
      double dy = m_target_ret[j] - mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   return FormatAlphaOutput(mean_x, mean_y, sxx, sxy, syy);
  }

//+------------------------------------------------------------------+
//| Cache Centered Moments for N-1 Closed Bars (Chan Anchor)         |
//+------------------------------------------------------------------+
void CFXAlphaCalculator::CacheClosedNMinusOneState(const int closed_end_idx)
  {
   int n_minus_1 = m_alpha_period - 1;
   int start     = closed_end_idx - n_minus_1 + 1;
   if(start < m_first_valid_ret)
     {
      m_closed_mean_x = 0.0;
      m_closed_mean_y = 0.0;
      m_closed_sxx    = 0.0;
      m_closed_sxy    = 0.0;
      m_closed_syy    = 0.0;
      return;
     }

   double sx = 0.0;
   double sy = 0.0;
   for(int j = start; j <= closed_end_idx; j++)
     {
      sx += m_bench_ret[j];
      sy += m_target_ret[j];
     }

   double inv_nm1 = 1.0 / (double)n_minus_1;
   m_closed_mean_x = sx * inv_nm1;
   m_closed_mean_y = sy * inv_nm1;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int j = start; j <= closed_end_idx; j++)
     {
      double dx = m_bench_ret[j]  - m_closed_mean_x;
      double dy = m_target_ret[j] - m_closed_mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   m_closed_sxx = sxx;
   m_closed_sxy = sxy;
   m_closed_syy = syy;
  }

//+------------------------------------------------------------------+
//| Full Synchronized History Calculation (Cold Start / Resync)      |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                     const datetime &ref_time[], const double &ref_close[],
                                     double &out_alpha[], double &out_color[])
  {
   if(rates_total <= m_alpha_period + 5)
      return false;

   if(ArraySize(m_bench_price) != rates_total)
     {
      ArrayResize(m_bench_price,     rates_total, 2048);
      ArrayResize(m_bench_dummy_col, rates_total, 2048);
      ArrayResize(m_bench_ret,       rates_total, 2048);
      ArrayResize(m_target_ret,      rates_total, 2048);

      ArraySetAsSeries(m_bench_price,     false);
      ArraySetAsSeries(m_bench_dummy_col, false);
      ArraySetAsSeries(m_bench_ret,       false);
      ArraySetAsSeries(m_target_ret,      false);
     }

// 1. Acquire Benchmark Series (EW USD Index or Custom Symbol)
   if(m_bench_mode == ALPHA_BENCH_EW_USD)
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, 0, ref_time, m_bench_price, m_bench_dummy_col))
         return false;
     }
   else
     {
      MqlRates bench_rates[];
      int avail = iBars(m_custom_bench_sym, calc_tf);
      int req   = MathMin(avail, m_max_bars + 200);
      int copied = CopyRates(m_custom_bench_sym, calc_tf, 0, req, bench_rates);
      if(copied < m_alpha_period + 5)
         return false;

      datetime oldest_b = bench_rates[0].time;
      int ptr = 0;
      int history_start = MathMax(0, rates_total - m_max_bars);

      for(int i = 0; i < rates_total; i++)
        {
         if(i < history_start || ref_time[i] < oldest_b)
           {
            m_bench_price[i] = EMPTY_VALUE;
            continue;
           }
         while(ptr + 1 < copied && bench_rates[ptr + 1].time <= ref_time[i])
            ptr++;
         m_bench_price[i] = bench_rates[ptr].close;
        }
     }

// 2. Locate first valid benchmark anchor and first valid return index
   int first_valid = 0;
   while(first_valid < rates_total && m_bench_price[first_valid] == EMPTY_VALUE)
      first_valid++;

   int first_valid_ret = first_valid + 1;
   int first_alpha_idx = first_valid_ret + m_alpha_period - 1;
   if(first_alpha_idx >= rates_total - 2)
      return false;

   for(int i = 0; i < first_valid_ret; i++)
     {
      m_bench_ret[i]  = EMPTY_VALUE;
      m_target_ret[i] = EMPTY_VALUE;
     }

// 3. Build Aligned Raw Chart Log-Return Series
   for(int i = first_valid_ret; i < rates_total; i++)
     {
      double b_cur  = m_bench_price[i];
      double b_prev = m_bench_price[i - 1];
      double t_cur  = ref_close[i];
      double t_prev = ref_close[i - 1];

      m_bench_ret[i]  = (b_cur > 1.0e-12 && b_prev > 1.0e-12 && b_cur != EMPTY_VALUE && b_prev != EMPTY_VALUE) ?
                        MathLog(b_cur / b_prev) : 0.0;
      m_target_ret[i] = (t_cur > 1.0e-12 && t_prev > 1.0e-12) ?
                        MathLog(t_cur / t_prev) : 0.0;
     }

// 4. Clear Pre-Warmup Zone & Compute Numerically Stable Rolling Alpha
   for(int i = 0; i < first_alpha_idx; i++)
     {
      out_alpha[i] = EMPTY_VALUE;
      out_color[i] = 0.0;
     }

   for(int i = first_alpha_idx; i < rates_total; i++)
     {
      double alpha = ComputeExactWindowAlpha(i);
      out_alpha[i] = alpha;
      out_color[i] = ResolveColorIndex(alpha);
     }

// 5. Persist O(1) Anchor & Chan N-1 State for Live Ticks
   m_first_valid_ret   = first_valid_ret;
   m_first_alpha_idx   = first_alpha_idx;
   m_last_rates_total  = rates_total;
   m_first_ref_time    = ref_time[0];
   m_prev_bar_time     = ref_time[rates_total - 2];
   m_last_bar_time     = ref_time[rates_total - 1];
   m_prev_bench_close  = m_bench_price[rates_total - 2];
   m_prev_target_close = ref_close[rates_total - 2];

   CacheClosedNMinusOneState(rates_total - 2);
   m_is_primed = true;

   return true;
  }

//+------------------------------------------------------------------+
//| O(1) New-Bar Finalization (Closes prev bar & opens live bar)     |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_alpha[], double &out_color[])
  {
   int closed_idx = rates_total - 2;
   int live_idx   = rates_total - 1;
   if(closed_idx <= m_first_alpha_idx + 1)
      return RunFullSync(calc_tf, rates_total, ref_time, ref_close, out_alpha, out_color);

// Resize internal return registers with reserve capacity (preserves existing data)
   if(ArraySize(m_bench_price) != rates_total)
     {
      ArrayResize(m_bench_price,     rates_total, 2048);
      ArrayResize(m_bench_dummy_col, rates_total, 2048);
      ArrayResize(m_bench_ret,       rates_total, 2048);
      ArrayResize(m_target_ret,      rates_total, 2048);
     }

// 1. Update Benchmark Prices for Closed & Live Bars
   if(m_bench_mode == ALPHA_BENCH_EW_USD)
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, rates_total - 1, ref_time, m_bench_price, m_bench_dummy_col))
         return false;
     }
   else
     {
      MqlRates r4[];
      int copied = CopyRates(m_custom_bench_sym, calc_tf, 0, 4, r4);
      if(copied < 1)
         return false;

      double c_closed = m_prev_bench_close;
      for(int k = 0; k < copied; k++)
        {
         if(r4[k].time <= ref_time[closed_idx])
            c_closed = r4[k].close;
        }
      m_bench_price[closed_idx] = c_closed;
      m_bench_price[live_idx]   = r4[copied - 1].close;
     }

// 2. Finalize Closed Bar Returns & Exact Window Alpha
   double b_prev_closed = m_bench_price[closed_idx - 1];
   double b_closed      = m_bench_price[closed_idx];
   double t_prev_closed = ref_close[closed_idx - 1];
   double t_closed      = ref_close[closed_idx];

   m_bench_ret[closed_idx]  = (b_closed > 1.0e-12 && b_prev_closed > 1.0e-12) ? MathLog(b_closed / b_prev_closed) : 0.0;
   m_target_ret[closed_idx] = (t_closed > 1.0e-12 && t_prev_closed > 1.0e-12) ? MathLog(t_closed / t_prev_closed) : 0.0;

   double alpha_closed = ComputeExactWindowAlpha(closed_idx);
   out_alpha[closed_idx] = alpha_closed;
   out_color[closed_idx] = ResolveColorIndex(alpha_closed);

// 3. Re-anchor Chan N-1 State on Newly Closed Bar
   m_prev_bench_close  = b_closed;
   m_prev_target_close = t_closed;
   m_prev_bar_time     = ref_time[closed_idx];
   m_last_bar_time     = ref_time[live_idx];
   m_last_rates_total  = rates_total;
   CacheClosedNMinusOneState(closed_idx);

// 4. Compute Newly Opened Live Bar via Chan O(1) Formula
   double b_live = m_bench_price[live_idx];
   double t_live = ref_close[live_idx];

   double rx = (b_live > 1.0e-12 && b_closed > 1.0e-12) ? MathLog(b_live / b_closed) : 0.0;
   double ry = (t_live > 1.0e-12 && t_closed > 1.0e-12) ? MathLog(t_live / t_closed) : 0.0;

   m_bench_ret[live_idx]  = rx;
   m_target_ret[live_idx] = ry;

   double dx     = rx - m_closed_mean_x;
   double dy     = ry - m_closed_mean_y;
   double mean_x = m_closed_mean_x + dx * m_inv_n;
   double mean_y = m_closed_mean_y + dy * m_inv_n;
   double sxx    = m_closed_sxx + m_chan_factor * dx * dx;
   double sxy    = m_closed_sxy + m_chan_factor * dx * dy;
   double syy    = m_closed_syy + m_chan_factor * dy * dy;

   double alpha_live = FormatAlphaOutput(mean_x, mean_y, sxx, sxy, syy);
   out_alpha[live_idx] = alpha_live;
   out_color[live_idx] = ResolveColorIndex(alpha_live);

   return true;
  }

//+------------------------------------------------------------------+
//| True O(1) Intra-Bar Live Tick Update (Zero Loops, Zero Drift)    |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_alpha[], double &out_color[])
  {
   int live_idx = rates_total - 1;
   if(live_idx <= m_first_alpha_idx)
      return false;

   double b_live = EMPTY_VALUE;
   if(m_bench_mode == ALPHA_BENCH_EW_USD)
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, rates_total, ref_time, m_bench_price, m_bench_dummy_col))
         return false;
      b_live = m_bench_price[live_idx];
     }
   else
     {
      MqlRates r2[];
      int copied = CopyRates(m_custom_bench_sym, calc_tf, 0, 2, r2);
      if(copied < 1)
         return false;
      b_live = r2[copied - 1].close;
      m_bench_price[live_idx] = b_live;
     }

   double t_live = ref_close[live_idx];
   double rx = (b_live > 1.0e-12 && m_prev_bench_close > 1.0e-12) ? MathLog(b_live / m_prev_bench_close) : 0.0;
   double ry = (t_live > 1.0e-12 && m_prev_target_close > 1.0e-12) ? MathLog(t_live / m_prev_target_close) : 0.0;

   m_bench_ret[live_idx]  = rx;
   m_target_ret[live_idx] = ry;

   double dx     = rx - m_closed_mean_x;
   double dy     = ry - m_closed_mean_y;
   double mean_x = m_closed_mean_x + dx * m_inv_n;
   double mean_y = m_closed_mean_y + dy * m_inv_n;
   double sxx    = m_closed_sxx + m_chan_factor * dx * dx;
   double sxy    = m_closed_sxy + m_chan_factor * dx * dy;
   double syy    = m_closed_syy + m_chan_factor * dy * dy;

   double alpha_live = FormatAlphaOutput(mean_x, mean_y, sxx, sxy, syy);
   out_alpha[live_idx] = alpha_live;
   out_color[live_idx] = ResolveColorIndex(alpha_live);

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Dispatcher                                      |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::Calculate(const ENUM_TIMEFRAMES calc_tf,
                                   const int rates_total,
                                   const int prev_calculated,
                                   const datetime &ref_time[],
                                   const double &ref_close[],
                                   double &out_alpha[],
                                   double &out_color[])
  {
   if(rates_total <= m_alpha_period + 5 || ArraySize(ref_time) < rates_total || ArraySize(ref_close) < rates_total)
      return false;

   if(!m_is_primed ||
      prev_calculated == 0 ||
      ref_time[0] != m_first_ref_time ||
      rates_total < m_last_rates_total ||
      (rates_total - m_last_rates_total) > 1)
     {
      return RunFullSync(calc_tf, rates_total, ref_time, ref_close, out_alpha, out_color);
     }

   if(ref_time[rates_total - 1] != m_last_bar_time)
     {
      return UpdateClosedAndLiveBars(calc_tf, rates_total, ref_time, ref_close, out_alpha, out_color);
     }

   return UpdateLiveTickOnly(calc_tf, rates_total, ref_time, ref_close, out_alpha, out_color);
  }

#endif // FX_ALPHA_CALCULATOR_MQH
//+------------------------------------------------------------------+
