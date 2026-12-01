//+------------------------------------------------------------------+
//|                                       Correlation_Calculator.mqh |
//|      Quantitative Engine for Rolling Pearson Correlation (r)     |
//|      VERSION 1.00: Universal Multi-Asset & EW-USD Benchmark      |
//|                    Log-Return / Raw Price & Chan O(1) Live-Tick  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef CORRELATION_CALCULATOR_MQH
#define CORRELATION_CALCULATOR_MQH

#include <MyIncludes\USD_Index_Calculator.mqh>

//--- Reference Benchmark Mode Enum
#ifndef ENUM_CORR_REF_MODE_DEFINED
#define ENUM_CORR_REF_MODE_DEFINED
enum ENUM_CORR_REF_MODE
  {
   CORR_REF_EW_USD,        // Equal-Weighted 7-Pair G8 USD Index
   CORR_REF_SYMBOL         // Any Broker Symbol (e.g., BTCUSD, EURUSD, XAUUSD, US500)
  };
#endif

//--- Input Data Transformation Mode Enum
#ifndef ENUM_CORR_DATA_MODE_DEFINED
#define ENUM_CORR_DATA_MODE_DEFINED
enum ENUM_CORR_DATA_MODE
  {
   CORR_DATA_LOG_RETURNS,  // Logarithmic Returns ln(P[t]/P[t-1]) (Recommended)
   CORR_DATA_RAW_PRICE     // Raw Closing Prices (Detrended by Rolling Window Mean)
  };
#endif

//--- Orientation Normalization Enum (For USD-Strength Benchmarks)
#ifndef ENUM_CORR_ORIENT_MODE_DEFINED
#define ENUM_CORR_ORIENT_MODE_DEFINED
enum ENUM_CORR_ORIENT_MODE
  {
   CORR_ORIENT_ALIGNED,    // Auto-Align USD Base/Quote Sign (When USD Benchmark Active)
   CORR_ORIENT_RAW         // Raw Uninverted Chart Direction
  };
#endif

//--- Correlation Color Logic Enum
#ifndef ENUM_CORR_COLOR_MODE_DEFINED
#define ENUM_CORR_COLOR_MODE_DEFINED
enum ENUM_CORR_COLOR_MODE
  {
   CORR_COLOR_REGIME,      // 5-Zone Correlation Strength Matrix
   CORR_COLOR_SIGN,        // 2-Zone Sign Split (Positive vs Negative)
   CORR_COLOR_SINGLE       // Uniform Single Color
  };
#endif

//+==================================================================+
//| CLASS: CCorrelationCalculator                                    |
//+==================================================================+
class CCorrelationCalculator
  {
private:
   //--- Embedded Composition Engine (Active only when CORR_REF_EW_USD)
   CUSDIndexCalculator  m_usd_idx_calc;

   //--- Core Configuration
   string               m_target_symbol;
   ENUM_CORR_REF_MODE   m_ref_mode;
   string               m_ref_symbol;
   ENUM_CORR_DATA_MODE  m_data_mode;
   ENUM_CORR_ORIENT_MODE m_orient_mode;
   ENUM_CORR_COLOR_MODE m_color_mode;
   int                  m_corr_period;
   int                  m_max_bars;
   double               m_strong_lvl;
   double               m_weak_lvl;
   double               m_pair_sign;

   //--- Instance-Scoped Working Registers (Chronological)
   double               m_ref_price[];
   double               m_ref_dummy_col[];
   double               m_series_x[];
   double               m_series_y[];
   double               m_prev_target_close;
   double               m_prev_ref_close;

   //--- O(1) Chan Live-Tick Anchor State (for N-1 closed bars)
   double               m_closed_mean_x;
   double               m_closed_mean_y;
   double               m_closed_sxx;
   double               m_closed_sxy;
   double               m_closed_syy;
   double               m_chan_factor;     // (N - 1.0) / N
   double               m_inv_n;           // 1.0 / N
   int                  m_first_valid_obs;
   int                  m_first_corr_idx;
   int                  m_last_rates_total;
   datetime             m_first_ref_time;
   datetime             m_prev_bar_time;
   datetime             m_last_bar_time;
   bool                 m_is_primed;

   double               ResolvePairSign(const string symbol) const;
   double               ResolveColorIndex(const double corr_val) const;
   double               FormatCorrelation(const double sxx, const double sxy, const double syy) const;
   double               ComputeExactWindowCorr(const int end_idx) const;
   void                 CacheClosedNMinusOneState(const int closed_end_idx);

   bool                 RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                    const datetime &ref_time[], const double &ref_close[],
                                    double &out_corr[], double &out_color[]);
   bool                 UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_corr[], double &out_color[]);
   bool                 UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                           const datetime &ref_time[], const double &ref_close[],
                                           double &out_corr[], double &out_color[]);

public:
                     CCorrelationCalculator(void);
                    ~CCorrelationCalculator(void) {}

   bool                 Init(const string target_symbol,
                             const ENUM_CORR_REF_MODE ref_mode,
                             const string ref_symbol,
                             const string sym_eurusd, const string sym_gbpusd,
                             const string sym_audusd, const string sym_nzdusd,
                             const string sym_usdjpy, const string sym_usdchf,
                             const string sym_usdcad,
                             const int corr_period,
                             const ENUM_CORR_DATA_MODE data_mode,
                             const ENUM_CORR_ORIENT_MODE orient_mode,
                             const ENUM_CORR_COLOR_MODE color_mode,
                             const double strong_lvl,
                             const double weak_lvl,
                             const int max_bars);

   bool                 Calculate(const ENUM_TIMEFRAMES calc_tf,
                                  const int rates_total,
                                  const int prev_calculated,
                                  const datetime &ref_time[],
                                  const double &ref_close[],
                                  double &out_corr[],
                                  double &out_color[]);

   string               GetBasketSymbol(const int idx) const { return m_usd_idx_calc.GetSymbol(idx); }
   double               GetPairSign(void) const { return m_pair_sign; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CCorrelationCalculator::CCorrelationCalculator(void) : m_target_symbol(""),
   m_ref_mode(CORR_REF_EW_USD),
   m_ref_symbol(""),
   m_data_mode(CORR_DATA_LOG_RETURNS),
   m_orient_mode(CORR_ORIENT_ALIGNED),
   m_color_mode(CORR_COLOR_REGIME),
   m_corr_period(20),
   m_max_bars(3000),
   m_strong_lvl(0.70),
   m_weak_lvl(0.30),
   m_pair_sign(1.0),
   m_prev_target_close(0.0),
   m_prev_ref_close(0.0),
   m_closed_mean_x(0.0),
   m_closed_mean_y(0.0),
   m_closed_sxx(0.0),
   m_closed_sxy(0.0),
   m_closed_syy(0.0),
   m_chan_factor(19.0 / 20.0),
   m_inv_n(1.0 / 20.0),
   m_first_valid_obs(0),
   m_first_corr_idx(0),
   m_last_rates_total(0),
   m_first_ref_time(0),
   m_prev_bar_time(0),
   m_last_bar_time(0),
   m_is_primed(false)
  {
   ArraySetAsSeries(m_ref_price,     false);
   ArraySetAsSeries(m_ref_dummy_col, false);
   ArraySetAsSeries(m_series_x,      false);
   ArraySetAsSeries(m_series_y,      false);
  }

//+------------------------------------------------------------------+
//| Resolve USD Base/Quote Sign (Active only for USD-Strength Refs)  |
//+------------------------------------------------------------------+
double CCorrelationCalculator::ResolvePairSign(const string symbol) const
  {
   if(m_orient_mode == CORR_ORIENT_RAW)
      return 1.0;

   bool is_usd_strength_ref = (m_ref_mode == CORR_REF_EW_USD);
   if(!is_usd_strength_ref)
     {
      string upper_r = m_ref_symbol;
      StringToUpper(upper_r);
      if(StringFind(upper_r, "DXY") >= 0 || StringFind(upper_r, "USDX") >= 0)
         is_usd_strength_ref = true;
     }

   if(!is_usd_strength_ref)
      return 1.0;

   string base   = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
   string profit = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);
   StringToUpper(base);
   StringToUpper(profit);

   if(base == "USD")
      return 1.0;
   if(profit == "USD")
      return -1.0;

   string upper_sym = symbol;
   StringToUpper(upper_sym);
   int pos = StringFind(upper_sym, "USD");
   if(pos == 0)
      return 1.0;
   if(pos > 0)
      return -1.0;

   return 1.0;
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CCorrelationCalculator::Init(const string target_symbol,
                                  const ENUM_CORR_REF_MODE ref_mode,
                                  const string ref_symbol,
                                  const string sym_eurusd, const string sym_gbpusd,
                                  const string sym_audusd, const string sym_nzdusd,
                                  const string sym_usdjpy, const string sym_usdchf,
                                  const string sym_usdcad,
                                  const int corr_period,
                                  const ENUM_CORR_DATA_MODE data_mode,
                                  const ENUM_CORR_ORIENT_MODE orient_mode,
                                  const ENUM_CORR_COLOR_MODE color_mode,
                                  const double strong_lvl,
                                  const double weak_lvl,
                                  const int max_bars)
  {
   if(!SymbolInfoInteger(target_symbol, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Target symbol '%s' does not exist.", target_symbol);
      return false;
     }
   SymbolSelect(target_symbol, true);

   m_target_symbol = target_symbol;
   m_ref_mode      = ref_mode;
   m_ref_symbol    = ref_symbol;
   m_data_mode     = data_mode;
   m_orient_mode   = orient_mode;
   m_color_mode    = color_mode;
   m_corr_period   = MathMax(3, corr_period);
   m_max_bars      = MathMax(200, max_bars);
   m_strong_lvl    = MathMax(0.10, MathMin(1.0, strong_lvl));
   m_weak_lvl      = MathMax(0.00, MathMin(m_strong_lvl, weak_lvl));

   m_inv_n       = 1.0 / (double)m_corr_period;
   m_chan_factor = (double)(m_corr_period - 1) * m_inv_n;

   if(m_ref_mode == CORR_REF_EW_USD)
     {
      if(!m_usd_idx_calc.Init(sym_eurusd, sym_gbpusd, sym_audusd, sym_nzdusd,
                              sym_usdjpy, sym_usdchf, sym_usdcad,
                              USDX_MODE_INDEX_100, USDX_COLOR_SINGLE, m_max_bars))
         return false;
     }
   else
     {
      if(!SymbolInfoInteger(m_ref_symbol, SYMBOL_EXIST))
        {
         PrintFormat("Critical Error: Reference symbol '%s' does not exist.", m_ref_symbol);
         return false;
        }
      SymbolSelect(m_ref_symbol, true);
     }

   m_pair_sign        = ResolvePairSign(m_target_symbol);
   m_is_primed        = false;
   m_first_valid_obs  = 0;
   m_first_corr_idx   = 0;
   m_last_rates_total = 0;
   m_first_ref_time   = 0;
   m_prev_bar_time    = 0;
   m_last_bar_time    = 0;

   return true;
  }

//+------------------------------------------------------------------+
//| Resolve Plot Color Index                                         |
//+------------------------------------------------------------------+
double CCorrelationCalculator::ResolveColorIndex(const double corr_val) const
  {
   if(m_color_mode == CORR_COLOR_SINGLE || corr_val == EMPTY_VALUE)
      return 0.0;

   if(m_color_mode == CORR_COLOR_SIGN)
      return (corr_val >= 0.0) ? 1.0 : 3.0;

// CORR_COLOR_REGIME:
// 0 = Uncorrelated (-weak < r < +weak)
// 1 = Positive Moderate (+weak <= r < +strong)
// 2 = Positive Strong (r >= +strong)
// 3 = Negative Moderate (-strong < r <= -weak)
// 4 = Negative Strong (r <= -strong)
   if(corr_val >= m_strong_lvl)
      return 2.0;
   if(corr_val >= m_weak_lvl)
      return 1.0;
   if(corr_val <= -m_strong_lvl)
      return 4.0;
   if(corr_val <= -m_weak_lvl)
      return 3.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Compute Clamped Pearson r from Centered Moments                  |
//+------------------------------------------------------------------+
double CCorrelationCalculator::FormatCorrelation(const double sxx, const double sxy, const double syy) const
  {
   if(sxx <= 1.0e-16 || syy <= 1.0e-16)
      return EMPTY_VALUE;

   double denom = MathSqrt(sxx * syy);
   if(denom <= 1.0e-16)
      return EMPTY_VALUE;

   double r = sxy / denom;
   if(r > 1.0)
      r = 1.0;
   else
      if(r < -1.0)
         r = -1.0;

   return r;
  }

//+------------------------------------------------------------------+
//| Numerically Stable 2-Pass Centered Window Correlation            |
//+------------------------------------------------------------------+
double CCorrelationCalculator::ComputeExactWindowCorr(const int end_idx) const
  {
   int start = end_idx - m_corr_period + 1;
   if(start < 0)
      return EMPTY_VALUE;

   double sum_x = 0.0;
   double sum_y = 0.0;
   for(int j = start; j <= end_idx; j++)
     {
      if(m_series_x[j] == EMPTY_VALUE || m_series_y[j] == EMPTY_VALUE)
         return EMPTY_VALUE;
      sum_x += m_series_x[j];
      sum_y += m_series_y[j];
     }

   double mean_x = sum_x * m_inv_n;
   double mean_y = sum_y * m_inv_n;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int j = start; j <= end_idx; j++)
     {
      double dx = m_series_x[j] - mean_x;
      double dy = m_series_y[j] - mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   return FormatCorrelation(sxx, sxy, syy);
  }

//+------------------------------------------------------------------+
//| Cache Centered Moments for N-1 Closed Bars (Chan Anchor)         |
//+------------------------------------------------------------------+
void CCorrelationCalculator::CacheClosedNMinusOneState(const int closed_end_idx)
  {
   int n_minus_1 = m_corr_period - 1;
   int start     = closed_end_idx - n_minus_1 + 1;
   if(start < m_first_valid_obs)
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
      sx += m_series_x[j];
      sy += m_series_y[j];
     }

   double inv_nm1 = 1.0 / (double)n_minus_1;
   m_closed_mean_x = sx * inv_nm1;
   m_closed_mean_y = sy * inv_nm1;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int j = start; j <= closed_end_idx; j++)
     {
      double dx = m_series_x[j] - m_closed_mean_x;
      double dy = m_series_y[j] - m_closed_mean_y;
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
bool CCorrelationCalculator::RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_corr[], double &out_color[])
  {
   if(rates_total <= m_corr_period + 5)
      return false;

   if(ArraySize(m_ref_price) != rates_total)
     {
      ArrayResize(m_ref_price,     rates_total, 2048);
      ArrayResize(m_ref_dummy_col, rates_total, 2048);
      ArrayResize(m_series_x,      rates_total, 2048);
      ArrayResize(m_series_y,      rates_total, 2048);

      ArraySetAsSeries(m_ref_price,     false);
      ArraySetAsSeries(m_ref_dummy_col, false);
      ArraySetAsSeries(m_series_x,      false);
      ArraySetAsSeries(m_series_y,      false);
     }

// 1. Acquire Reference Price Series (EW USD Index or Custom Symbol)
   if(m_ref_mode == CORR_REF_EW_USD)
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, 0, ref_time, m_ref_price, m_ref_dummy_col))
         return false;
     }
   else
     {
      MqlRates ref_rates[];
      int avail = iBars(m_ref_symbol, calc_tf);
      int req   = MathMin(avail, m_max_bars + 200);
      int copied = CopyRates(m_ref_symbol, calc_tf, 0, req, ref_rates);
      if(copied < m_corr_period + 5)
         return false;

      datetime oldest_r = ref_rates[0].time;
      int ptr = 0;
      int history_start = MathMax(0, rates_total - m_max_bars);

      for(int i = 0; i < rates_total; i++)
        {
         if(i < history_start || ref_time[i] < oldest_r)
           {
            m_ref_price[i] = EMPTY_VALUE;
            continue;
           }
         while(ptr + 1 < copied && ref_rates[ptr + 1].time <= ref_time[i])
            ptr++;
         m_ref_price[i] = ref_rates[ptr].close;
        }
     }

// 2. Locate Common Start and First Observation Index
   int first_valid = 0;
   while(first_valid < rates_total && m_ref_price[first_valid] == EMPTY_VALUE)
      first_valid++;

   int first_valid_obs = (m_data_mode == CORR_DATA_LOG_RETURNS) ? (first_valid + 1) : first_valid;
   int first_corr_idx  = first_valid_obs + m_corr_period - 1;
   if(first_corr_idx >= rates_total - 2)
      return false;

   for(int i = 0; i < first_valid_obs; i++)
     {
      m_series_x[i] = EMPTY_VALUE;
      m_series_y[i] = EMPTY_VALUE;
     }

// 3. Build Aligned Observation Series (Log-Returns or Raw Prices)
   for(int i = first_valid_obs; i < rates_total; i++)
     {
      if(m_data_mode == CORR_DATA_LOG_RETURNS)
        {
         double x_cur  = m_ref_price[i];
         double x_prev = m_ref_price[i - 1];
         double y_cur  = ref_close[i];
         double y_prev = ref_close[i - 1];

         m_series_x[i] = (x_cur > 1.0e-12 && x_prev > 1.0e-12 && x_cur != EMPTY_VALUE && x_prev != EMPTY_VALUE) ?
                         MathLog(x_cur / x_prev) : 0.0;
         m_series_y[i] = (y_cur > 1.0e-12 && y_prev > 1.0e-12) ?
                         (m_pair_sign * MathLog(y_cur / y_prev)) : 0.0;
        }
      else
        {
         m_series_x[i] = (m_ref_price[i] != EMPTY_VALUE) ? m_ref_price[i] : 0.0;
         m_series_y[i] = m_pair_sign * ref_close[i];
        }
     }

// 4. Clear Pre-Warmup Zone & Compute Numerically Stable Rolling Correlation
   for(int i = 0; i < first_corr_idx; i++)
     {
      out_corr[i]  = EMPTY_VALUE;
      out_color[i] = 0.0;
     }

   for(int i = first_corr_idx; i < rates_total; i++)
     {
      double r     = ComputeExactWindowCorr(i);
      out_corr[i]  = r;
      out_color[i] = ResolveColorIndex(r);
     }

// 5. Persist O(1) Anchor & Chan N-1 State for Live Ticks
   m_first_valid_obs   = first_valid_obs;
   m_first_corr_idx    = first_corr_idx;
   m_last_rates_total  = rates_total;
   m_first_ref_time    = ref_time[0];
   m_prev_bar_time     = ref_time[rates_total - 2];
   m_last_bar_time     = ref_time[rates_total - 1];
   m_prev_ref_close    = m_ref_price[rates_total - 2];
   m_prev_target_close = ref_close[rates_total - 2];

   CacheClosedNMinusOneState(rates_total - 2);
   m_is_primed = true;

   return true;
  }

//+------------------------------------------------------------------+
//| O(1) New-Bar Finalization (Closes prev bar & opens live bar)     |
//+------------------------------------------------------------------+
bool CCorrelationCalculator::UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_corr[], double &out_color[])
  {
   int closed_idx = rates_total - 2;
   int live_idx   = rates_total - 1;
   if(closed_idx <= m_first_corr_idx + 1)
      return RunFullSync(calc_tf, rates_total, ref_time, ref_close, out_corr, out_color);

   if(ArraySize(m_ref_price) != rates_total)
     {
      ArrayResize(m_ref_price,     rates_total, 2048);
      ArrayResize(m_ref_dummy_col, rates_total, 2048);
      ArrayResize(m_series_x,      rates_total, 2048);
      ArrayResize(m_series_y,      rates_total, 2048);
     }

// 1. Update Reference Prices for Closed & Live Bars
   if(m_ref_mode == CORR_REF_EW_USD)
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, rates_total - 1, ref_time, m_ref_price, m_ref_dummy_col))
         return false;
     }
   else
     {
      MqlRates r4[];
      int copied = CopyRates(m_ref_symbol, calc_tf, 0, 4, r4);
      if(copied < 1)
         return false;

      double c_closed = m_prev_ref_close;
      for(int k = 0; k < copied; k++)
        {
         if(r4[k].time <= ref_time[closed_idx])
            c_closed = r4[k].close;
        }
      m_ref_price[closed_idx] = c_closed;
      m_ref_price[live_idx]   = r4[copied - 1].close;
     }

// 2. Finalize Closed Bar Observation & Exact Window Correlation
   double b_prev_closed = m_ref_price[closed_idx - 1];
   double b_closed      = m_ref_price[closed_idx];
   double t_prev_closed = ref_close[closed_idx - 1];
   double t_closed      = ref_close[closed_idx];

   if(m_data_mode == CORR_DATA_LOG_RETURNS)
     {
      m_series_x[closed_idx] = (b_closed > 1.0e-12 && b_prev_closed > 1.0e-12) ? MathLog(b_closed / b_prev_closed) : 0.0;
      m_series_y[closed_idx] = (t_closed > 1.0e-12 && t_prev_closed > 1.0e-12) ? (m_pair_sign * MathLog(t_closed / t_prev_closed)) : 0.0;
     }
   else
     {
      m_series_x[closed_idx] = b_closed;
      m_series_y[closed_idx] = m_pair_sign * t_closed;
     }

   double r_closed = ComputeExactWindowCorr(closed_idx);
   out_corr[closed_idx]  = r_closed;
   out_color[closed_idx] = ResolveColorIndex(r_closed);

// 3. Re-anchor Chan N-1 State on Newly Closed Bar
   m_prev_ref_close    = b_closed;
   m_prev_target_close = t_closed;
   m_prev_bar_time     = ref_time[closed_idx];
   m_last_bar_time     = ref_time[live_idx];
   m_last_rates_total  = rates_total;
   CacheClosedNMinusOneState(closed_idx);

// 4. Compute Newly Opened Live Bar via Chan O(1) Formula
   double b_live = m_ref_price[live_idx];
   double t_live = ref_close[live_idx];

   double x_live = (m_data_mode == CORR_DATA_LOG_RETURNS) ?
                   ((b_live > 1.0e-12 && b_closed > 1.0e-12) ? MathLog(b_live / b_closed) : 0.0) :
                   b_live;
   double y_live = (m_data_mode == CORR_DATA_LOG_RETURNS) ?
                   ((t_live > 1.0e-12 && t_closed > 1.0e-12) ? (m_pair_sign * MathLog(t_live / t_closed)) : 0.0) :
                   (m_pair_sign * t_live);

   m_series_x[live_idx] = x_live;
   m_series_y[live_idx] = y_live;

   double dx  = x_live - m_closed_mean_x;
   double dy  = y_live - m_closed_mean_y;
   double sxx = m_closed_sxx + m_chan_factor * dx * dx;
   double sxy = m_closed_sxy + m_chan_factor * dx * dy;
   double syy = m_closed_syy + m_chan_factor * dy * dy;

   double r_live = FormatCorrelation(sxx, sxy, syy);
   out_corr[live_idx]  = r_live;
   out_color[live_idx] = ResolveColorIndex(r_live);

   return true;
  }

//+------------------------------------------------------------------+
//| True O(1) Intra-Bar Live Tick Update (Zero Loops, Zero Drift)    |
//+------------------------------------------------------------------+
bool CCorrelationCalculator::UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_corr[], double &out_color[])
  {
   int live_idx = rates_total - 1;
   if(live_idx <= m_first_corr_idx)
      return false;

   double b_live = EMPTY_VALUE;
   if(m_ref_mode == CORR_REF_EW_USD)
     {
      if(!m_usd_idx_calc.Calculate(calc_tf, rates_total, rates_total, ref_time, m_ref_price, m_ref_dummy_col))
         return false;
      b_live = m_ref_price[live_idx];
     }
   else
     {
      MqlRates r2[];
      int copied = CopyRates(m_ref_symbol, calc_tf, 0, 2, r2);
      if(copied < 1)
         return false;
      b_live = r2[copied - 1].close;
      m_ref_price[live_idx] = b_live;
     }

   double t_live = ref_close[live_idx];
   double x_live = (m_data_mode == CORR_DATA_LOG_RETURNS) ?
                   ((b_live > 1.0e-12 && m_prev_ref_close > 1.0e-12) ? MathLog(b_live / m_prev_ref_close) : 0.0) :
                   b_live;
   double y_live = (m_data_mode == CORR_DATA_LOG_RETURNS) ?
                   ((t_live > 1.0e-12 && m_prev_target_close > 1.0e-12) ? (m_pair_sign * MathLog(t_live / m_prev_target_close)) : 0.0) :
                   (m_pair_sign * t_live);

   m_series_x[live_idx] = x_live;
   m_series_y[live_idx] = y_live;

   double dx  = x_live - m_closed_mean_x;
   double dy  = y_live - m_closed_mean_y;
   double sxx = m_closed_sxx + m_chan_factor * dx * dx;
   double sxy = m_closed_sxy + m_chan_factor * dx * dy;
   double syy = m_closed_syy + m_chan_factor * dy * dy;

   double r_live = FormatCorrelation(sxx, sxy, syy);
   out_corr[live_idx]  = r_live;
   out_color[live_idx] = ResolveColorIndex(r_live);

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Dispatcher                                      |
//+------------------------------------------------------------------+
bool CCorrelationCalculator::Calculate(const ENUM_TIMEFRAMES calc_tf,
                                       const int rates_total,
                                       const int prev_calculated,
                                       const datetime &ref_time[],
                                       const double &ref_close[],
                                       double &out_corr[],
                                       double &out_color[])
  {
   if(rates_total <= m_corr_period + 5 || ArraySize(ref_time) < rates_total || ArraySize(ref_close) < rates_total)
      return false;

   if(!m_is_primed ||
      prev_calculated == 0 ||
      ref_time[0] != m_first_ref_time ||
      rates_total < m_last_rates_total ||
      (rates_total - m_last_rates_total) > 1)
     {
      return RunFullSync(calc_tf, rates_total, ref_time, ref_close, out_corr, out_color);
     }

   if(ref_time[rates_total - 1] != m_last_bar_time)
     {
      return UpdateClosedAndLiveBars(calc_tf, rates_total, ref_time, ref_close, out_corr, out_color);
     }

   return UpdateLiveTickOnly(calc_tf, rates_total, ref_time, ref_close, out_corr, out_color);
  }

#endif // CORRELATION_CALCULATOR_MQH
//+------------------------------------------------------------------+
