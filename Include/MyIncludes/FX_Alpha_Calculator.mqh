//+------------------------------------------------------------------+
//|                                           FX_Alpha_Calculator.mqh|
//|      Quantitative Engine for FX-Specific Rolling Alpha           |
//|      VERSION 3.00: Dual Benchmark Source (Custom/Synthetic Symbol|
//|                    or Built-In EW7 USD) & Chan O(1) Live-Tick    |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "3.00"

#ifndef FX_ALPHA_CALCULATOR_MQH
#define FX_ALPHA_CALCULATOR_MQH

#include <MyIncludes\USD_Index_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- FX Benchmark Source Mode Enum (Identical Guard with FX_Beta_Calculator.mqh)
#ifndef ENUM_FX_BENCH_SOURCE_DEFINED
#define ENUM_FX_BENCH_SOURCE_DEFINED
enum ENUM_FX_BENCH_SOURCE
  {
   FX_BENCH_CUSTOM_SYMBOL, // Custom / Synthetic Benchmark Symbol (e.g. USD_EW5, DXY)
   FX_BENCH_EW7_INTERNAL   // Built-In 7-Pair Equal-Weighted G8 USD Index
  };
#endif

//--- Alpha Directional Perspective Enum
#ifndef ENUM_ALPHA_DIR_MODE_DEFINED
#define ENUM_ALPHA_DIR_MODE_DEFINED
enum ENUM_ALPHA_DIR_MODE
  {
   ALPHA_DIR_CHART,        // Chart Direction (+Alpha = Long Edge, -Alpha = Short Edge)
   ALPHA_DIR_VS_USD        // Non-USD Currency Strength (+Alpha = Non-USD Strong vs USD)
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
//| CLASS: CFXAlphaCalculator (FX-Specific Single-Symbol Engine)     |
//+==================================================================+
class CFXAlphaCalculator
  {
private:
   //--- Embedded 7-Pair Equal-Weighted USD Index Engine (Used in EW7 Mode)
   CUSDIndexCalculator   m_usd_idx_calc;

   //--- Core Configuration
   ENUM_FX_BENCH_SOURCE  m_bench_source;
   string                m_target_symbol;
   string                m_bench_symbol;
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
   datetime              m_bench_cache_time[];
   double                m_bench_cache_close[];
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

   bool                  AcquireCustomBenchFull(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[]);
   bool                  AcquireCustomBenchNewBar(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[]);
   bool                  AcquireCustomBenchLiveTick(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[]);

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

   //--- Legacy 15-Parameter Init (100% Backward Compatible: Built-In 7-Pair EW-USD)
   bool                  Init(const string target_symbol,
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

   //--- Custom / Synthetic Benchmark Symbol Init (9 Parameters)
   bool                  Init(const string target_symbol,
                              const string benchmark_symbol,
                              const int alpha_period,
                              const ENUM_ALPHA_DIR_MODE dir_mode,
                              const ENUM_ALPHA_SCALE_MODE scale_mode,
                              const ENUM_ALPHA_COLOR_MODE color_mode,
                              const double high_alpha_lvl,
                              const double low_alpha_lvl,
                              const int max_bars);

   bool                  EnsureDataReady(const ENUM_TIMEFRAMES calc_tf, const int required_bars) const;

   bool                  Calculate(const ENUM_TIMEFRAMES calc_tf,
                                   const int rates_total,
                                   const int prev_calculated,
                                   const datetime &ref_time[],
                                   const double &ref_close[],
                                   double &out_alpha[],
                                   double &out_color[]);

   string                GetBasketSymbol(const int idx) const { return m_usd_idx_calc.GetSymbol(idx); }
   string                GetBenchmarkSymbol(void)       const { return (m_bench_source == FX_BENCH_CUSTOM_SYMBOL) ? m_bench_symbol : "EW7-USD"; }
   ENUM_FX_BENCH_SOURCE  GetBenchSource(void)           const { return m_bench_source; }
   double                GetOutputSign(void)            const { return m_output_sign; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CFXAlphaCalculator::CFXAlphaCalculator(void) : m_bench_source(FX_BENCH_EW7_INTERNAL),
   m_target_symbol(""),
   m_bench_symbol(""),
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
   ArraySetAsSeries(m_bench_cache_time,  false);
   ArraySetAsSeries(m_bench_cache_close, false);
   ArraySetAsSeries(m_bench_price,       false);
   ArraySetAsSeries(m_bench_dummy_col,   false);
   ArraySetAsSeries(m_bench_ret,         false);
   ArraySetAsSeries(m_target_ret,        false);
  }

//+------------------------------------------------------------------+
//| Resolve Alpha Output Sign Based on Directional Perspective       |
//+------------------------------------------------------------------+
double CFXAlphaCalculator::ResolveOutputSign(const string symbol) const
  {
   if(m_dir_mode == ALPHA_DIR_CHART)
      return 1.0;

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
//| Initialization 1: Legacy 15-Param Built-In 7-Pair EW-USD         |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::Init(const string target_symbol,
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

   m_bench_source  = FX_BENCH_EW7_INTERNAL;
   m_target_symbol = target_symbol;
   m_bench_symbol  = "";
   m_dir_mode      = dir_mode;
   m_scale_mode    = scale_mode;
   m_color_mode    = color_mode;
   m_alpha_period  = MathMax(4, alpha_period);
   m_max_bars      = MathMax(200, max_bars);
   m_high_lvl      = MathMax(0.001, high_alpha_lvl);
   m_low_lvl       = MathMax(0.0, MathMin(m_high_lvl, low_alpha_lvl));

   m_inv_n       = 1.0 / (double)m_alpha_period;
   m_chan_factor = (double)(m_alpha_period - 1) * m_inv_n;
   m_sqrt_n      = MathSqrt((double)m_alpha_period);
   m_inv_nm2     = 1.0 / (double)(m_alpha_period - 2);

   if(!m_usd_idx_calc.Init(sym_eurusd, sym_gbpusd, sym_audusd, sym_nzdusd,
                           sym_usdjpy, sym_usdchf, sym_usdcad,
                           USDX_MODE_INDEX_100, USDX_COLOR_SINGLE, m_max_bars))
      return false;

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
//| Initialization 2: Custom / Synthetic Benchmark Symbol            |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::Init(const string target_symbol,
                              const string benchmark_symbol,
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

   if(benchmark_symbol == "" || !SymbolInfoInteger(benchmark_symbol, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Benchmark symbol '%s' does not exist on broker/Market Watch.", benchmark_symbol);
      return false;
     }
   SymbolSelect(benchmark_symbol, true);

   m_bench_source  = FX_BENCH_CUSTOM_SYMBOL;
   m_target_symbol = target_symbol;
   m_bench_symbol  = benchmark_symbol;
   m_dir_mode      = dir_mode;
   m_scale_mode    = scale_mode;
   m_color_mode    = color_mode;
   m_alpha_period  = MathMax(4, alpha_period);
   m_max_bars      = MathMax(200, max_bars);
   m_high_lvl      = MathMax(0.001, high_alpha_lvl);
   m_low_lvl       = MathMax(0.0, MathMin(m_high_lvl, low_alpha_lvl));

   m_inv_n       = 1.0 / (double)m_alpha_period;
   m_chan_factor = (double)(m_alpha_period - 1) * m_inv_n;
   m_sqrt_n      = MathSqrt((double)m_alpha_period);
   m_inv_nm2     = 1.0 / (double)(m_alpha_period - 2);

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
//| Unified Data Readiness Check for Active Benchmark Source         |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::EnsureDataReady(const ENUM_TIMEFRAMES calc_tf, const int required_bars) const
  {
   if(m_bench_source == FX_BENCH_CUSTOM_SYMBOL)
      return CDataSync::EnsureHTFDataReady(m_bench_symbol, calc_tf, required_bars);

   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      if(!CDataSync::EnsureHTFDataReady(m_usd_idx_calc.GetSymbol(s), calc_tf, required_bars))
         return false;
     }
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
//| Custom Symbol Benchmark: Two-Pointer Chronological Full Sync     |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::AcquireCustomBenchFull(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[])
  {
   int history_start = MathMax(0, rates_total - m_max_bars);
   int avail         = iBars(m_bench_symbol, calc_tf);
   int req           = MathMin(avail, m_max_bars + 200);
   if(req < 10)
      return false;

   MqlRates tmp_rates[];
   ArraySetAsSeries(tmp_rates, false);
   int copied = CopyRates(m_bench_symbol, calc_tf, 0, req, tmp_rates);
   if(copied < 10)
      return false;
   ArraySetAsSeries(tmp_rates, false);

   if(ArraySize(m_bench_cache_time) != copied)
     {
      ArrayResize(m_bench_cache_time,  copied, 2048);
      ArrayResize(m_bench_cache_close, copied, 2048);
      ArraySetAsSeries(m_bench_cache_time,  false);
      ArraySetAsSeries(m_bench_cache_close, false);
     }

   for(int k = 0; k < copied; k++)
     {
      m_bench_cache_time[k]  = tmp_rates[k].time;
      m_bench_cache_close[k] = tmp_rates[k].close;
     }

   datetime oldest_common = MathMax(ref_time[history_start], m_bench_cache_time[0]);
   int first_valid = history_start;
   while(first_valid < rates_total && ref_time[first_valid] < oldest_common)
      first_valid++;

   if(first_valid >= rates_total - 5)
      return false;

   for(int i = 0; i < first_valid; i++)
      m_bench_price[i] = EMPTY_VALUE;

   int ptr = 0;
   for(int i = first_valid; i < rates_total; i++)
     {
      datetime t = ref_time[i];
      while(ptr + 1 < copied && m_bench_cache_time[ptr + 1] <= t)
         ptr++;

      m_bench_price[i] = m_bench_cache_close[ptr];
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Custom Symbol Benchmark: O(1) New-Bar Close & Live Fetch         |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::AcquireCustomBenchNewBar(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[])
  {
   int closed_idx = rates_total - 2;
   int live_idx   = rates_total - 1;
   datetime t_closed = ref_time[closed_idx];
   datetime t_live   = ref_time[live_idx];

   MqlRates r4[];
   ArraySetAsSeries(r4, false);
   int copied = CopyRates(m_bench_symbol, calc_tf, 0, 4, r4);
   if(copied < 1)
      return false;
   ArraySetAsSeries(r4, false);

   double c_closed = m_prev_bench_close;
   for(int k = 0; k < copied; k++)
     {
      if(r4[k].time <= t_closed)
         c_closed = r4[k].close;
     }

   double c_live = c_closed;
   for(int k = 0; k < copied; k++)
     {
      if(r4[k].time <= t_live)
         c_live = r4[k].close;
     }

   m_bench_price[closed_idx] = c_closed;
   m_bench_price[live_idx]   = c_live;

   return true;
  }

//+------------------------------------------------------------------+
//| Custom Symbol Benchmark: O(1) Intra-Bar Live Tick Fetch          |
//+------------------------------------------------------------------+
bool CFXAlphaCalculator::AcquireCustomBenchLiveTick(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[])
  {
   int live_idx = rates_total - 1;
   datetime t_live = ref_time[live_idx];

   MqlRates r2[];
   ArraySetAsSeries(r2, false);
   int copied = CopyRates(m_bench_symbol, calc_tf, 0, 2, r2);
   if(copied < 1)
      return false;
   ArraySetAsSeries(r2, false);

   double c_live = m_prev_bench_close;
   for(int k = 0; k < copied; k++)
     {
      if(r2[k].time <= t_live)
         c_live = r2[k].close;
     }

   m_bench_price[live_idx] = c_live;
   return true;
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

// 1. Acquire Benchmark Series (Custom Symbol or Built-In 7-Pair EW-USD)
   if(m_bench_source == FX_BENCH_CUSTOM_SYMBOL)
     {
      if(!AcquireCustomBenchFull(calc_tf, rates_total, ref_time))
         return false;
     }
   else
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, 0, ref_time, m_bench_price, m_bench_dummy_col))
         return false;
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

   if(ArraySize(m_bench_price) != rates_total)
     {
      ArrayResize(m_bench_price,     rates_total, 2048);
      ArrayResize(m_bench_dummy_col, rates_total, 2048);
      ArrayResize(m_bench_ret,       rates_total, 2048);
      ArrayResize(m_target_ret,      rates_total, 2048);
     }

// 1. Update Benchmark for Closed & Live Bars
   if(m_bench_source == FX_BENCH_CUSTOM_SYMBOL)
     {
      if(!AcquireCustomBenchNewBar(calc_tf, rates_total, ref_time))
         return false;
     }
   else
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, rates_total - 1, ref_time, m_bench_price, m_bench_dummy_col))
         return false;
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

   if(m_bench_source == FX_BENCH_CUSTOM_SYMBOL)
     {
      if(!AcquireCustomBenchLiveTick(calc_tf, rates_total, ref_time))
         return false;
     }
   else
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, rates_total, ref_time, m_bench_price, m_bench_dummy_col))
         return false;
     }

   double b_live = m_bench_price[live_idx];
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