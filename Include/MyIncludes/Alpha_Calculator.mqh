//+------------------------------------------------------------------+
//|                                             Alpha_Calculator.mqh |
//|      Universal Cross-Asset Rolling Alpha Engine                  |
//|      VERSION 1.00: Active-Overlap, Common-Bridge & Time-Hold     |
//|                    Cum%, bps/bar & Residual t-Stat (Chan O(1))   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef ALPHA_CALCULATOR_MQH
#define ALPHA_CALCULATOR_MQH

//--- Cross-Asset Alpha Session Synchronization Mode Enum
#ifndef ENUM_ALPHA_SYNC_MODE_DEFINED
#define ENUM_ALPHA_SYNC_MODE_DEFINED
enum ENUM_ALPHA_SYNC_MODE
  {
   ALPHA_SYNC_ACTIVE_OVERLAP, // Strict Active Session Overlap (Excludes Overnight Gaps)
   ALPHA_SYNC_COMMON_BRIDGE,  // Common Active Timestamp Bridge (Includes Overnight Gaps)
   ALPHA_SYNC_TIME_HOLD       // Standard Timestamp Hold (Homogeneous 24/7 or D1 Charts)
  };
#endif

//--- Cross-Asset Alpha Output Scale Mode Enum
#ifndef ENUM_CA_ALPHA_SCALE_MODE_DEFINED
#define ENUM_CA_ALPHA_SCALE_MODE_DEFINED
enum ENUM_CA_ALPHA_SCALE_MODE
  {
   CA_ALPHA_CUM_PCT,          // Rolling Window Cumulative Excess Return (%)
   CA_ALPHA_BPS_BAR,          // Average Excess Return per Active Observation (bps)
   CA_ALPHA_TSTAT_IR          // Regression Alpha t-Statistic (Noise-Normalized IR)
  };
#endif

//--- Cross-Asset Alpha Color Logic Enum
#ifndef ENUM_CA_ALPHA_COLOR_MODE_DEFINED
#define ENUM_CA_ALPHA_COLOR_MODE_DEFINED
enum ENUM_CA_ALPHA_COLOR_MODE
  {
   CA_ALPHA_COLOR_REGIME,     // 5-Zone Excess Return Regime (Strong/Normal/Noise)
   CA_ALPHA_COLOR_SIGN,       // 2-Zone Sign Split (Positive vs Negative)
   CA_ALPHA_COLOR_SINGLE      // Uniform Single Color
  };
#endif

//+==================================================================+
//| CLASS: CAlphaCalculator (Universal Cross-Asset Engine)           |
//+==================================================================+
class CAlphaCalculator
  {
private:
   //--- Core Configuration
   string                   m_target_symbol;
   string                   m_bench_symbol;
   int                      m_alpha_period;
   ENUM_ALPHA_SYNC_MODE     m_sync_mode;
   ENUM_CA_ALPHA_SCALE_MODE m_scale_mode;
   ENUM_CA_ALPHA_COLOR_MODE m_color_mode;
   double                   m_high_lvl;
   double                   m_low_lvl;
   int                      m_max_bars;

   //--- Observation Stream Registers (Contains only valid paired returns)
   double                   m_obs_x[];
   double                   m_obs_y[];
   int                      m_closed_obs_count;

   //--- Active Anchor State (At latest closed valid point)
   bool                     m_has_active_anchor;
   datetime                 m_last_active_time;
   double                   m_last_active_bench_c;
   double                   m_last_active_target_c;
   double                   m_closed_alpha_val;

   //--- O(1) Chan Live-Tick Anchor State (for N-1 closed observations)
   double                   m_closed_mean_x;
   double                   m_closed_mean_y;
   double                   m_closed_sxx;
   double                   m_closed_sxy;
   double                   m_closed_syy;
   double                   m_inv_n;
   double                   m_chan_factor;
   double                   m_sqrt_n;
   double                   m_inv_nm2;

   //--- Chart Axis Sync Tracking
   int                      m_last_rates_total;
   datetime                 m_first_ref_time;
   datetime                 m_last_bar_time;
   bool                     m_is_primed;

   double                   ResolveColorIndex(const double alpha_val) const;
   double                   FormatAlphaOutput(const double mean_x, const double mean_y,
         const double sxx, const double sxy, const double syy) const;
   double                   ComputeExactObsAlpha(const int end_obs_idx) const;
   void                     CacheClosedNMinusOneState(void);
   void                     AppendClosedObservation(const double x_val, const double y_val);

   bool                     EvaluatePairStep(const datetime t, const double target_c,
         const datetime b_time, const double b_close,
         const int tf_sec, const int max_gap_sec,
         const bool commit_closed,
         double &out_x, double &out_y);

   bool                     RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                        const datetime &ref_time[], const double &ref_close[],
                                        double &out_alpha[], double &out_color[]);
   bool                     UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_alpha[], double &out_color[]);
   bool                     UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_alpha[], double &out_color[]);

public:
                     CAlphaCalculator(void);
                    ~CAlphaCalculator(void) {}

   bool                     Init(const string target_symbol,
                                 const string benchmark_symbol,
                                 const int alpha_period,
                                 const ENUM_ALPHA_SYNC_MODE sync_mode,
                                 const ENUM_CA_ALPHA_SCALE_MODE scale_mode,
                                 const ENUM_CA_ALPHA_COLOR_MODE color_mode,
                                 const double high_alpha_lvl,
                                 const double low_alpha_lvl,
                                 const int max_bars);

   bool                     Calculate(const ENUM_TIMEFRAMES calc_tf,
                                      const int rates_total,
                                      const int prev_calculated,
                                      const datetime &ref_time[],
                                      const double &ref_close[],
                                      double &out_alpha[],
                                      double &out_color[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CAlphaCalculator::CAlphaCalculator(void) : m_target_symbol(""),
   m_bench_symbol(""),
   m_alpha_period(20),
   m_sync_mode(ALPHA_SYNC_ACTIVE_OVERLAP),
   m_scale_mode(CA_ALPHA_CUM_PCT),
   m_color_mode(CA_ALPHA_COLOR_REGIME),
   m_high_lvl(1.00),
   m_low_lvl(0.20),
   m_max_bars(3000),
   m_closed_obs_count(0),
   m_has_active_anchor(false),
   m_last_active_time(0),
   m_last_active_bench_c(0.0),
   m_last_active_target_c(0.0),
   m_closed_alpha_val(EMPTY_VALUE),
   m_closed_mean_x(0.0),
   m_closed_mean_y(0.0),
   m_closed_sxx(0.0),
   m_closed_sxy(0.0),
   m_closed_syy(0.0),
   m_inv_n(0.05),
   m_chan_factor(19.0 / 20.0),
   m_sqrt_n(MathSqrt(20.0)),
   m_inv_nm2(1.0 / 18.0),
   m_last_rates_total(0),
   m_first_ref_time(0),
   m_last_bar_time(0),
   m_is_primed(false)
  {
   ArraySetAsSeries(m_obs_x, false);
   ArraySetAsSeries(m_obs_y, false);
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CAlphaCalculator::Init(const string target_symbol,
                            const string benchmark_symbol,
                            const int alpha_period,
                            const ENUM_ALPHA_SYNC_MODE sync_mode,
                            const ENUM_CA_ALPHA_SCALE_MODE scale_mode,
                            const ENUM_CA_ALPHA_COLOR_MODE color_mode,
                            const double high_alpha_lvl,
                            const double low_alpha_lvl,
                            const int max_bars)
  {
   if(!SymbolInfoInteger(target_symbol, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Target symbol '%s' does not exist.", target_symbol);
      return false;
     }
   if(!SymbolInfoInteger(benchmark_symbol, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Benchmark symbol '%s' does not exist.", benchmark_symbol);
      return false;
     }

   SymbolSelect(target_symbol, true);
   SymbolSelect(benchmark_symbol, true);

   m_target_symbol = target_symbol;
   m_bench_symbol  = benchmark_symbol;
   m_alpha_period  = MathMax(4, alpha_period); // Requires N >= 4 for N-2 >= 2 residual DOF
   m_sync_mode     = sync_mode;
   m_scale_mode    = scale_mode;
   m_color_mode    = color_mode;
   m_high_lvl      = MathMax(0.001, high_alpha_lvl);
   m_low_lvl       = MathMax(0.0, MathMin(m_high_lvl, low_alpha_lvl));
   m_max_bars      = MathMax(200, max_bars);

   m_inv_n       = 1.0 / (double)m_alpha_period;
   m_chan_factor = (double)(m_alpha_period - 1) * m_inv_n;
   m_sqrt_n      = MathSqrt((double)m_alpha_period);
   m_inv_nm2     = 1.0 / (double)(m_alpha_period - 2);

   m_closed_obs_count  = 0;
   m_has_active_anchor = false;
   m_closed_alpha_val  = EMPTY_VALUE;
   m_last_rates_total  = 0;
   m_first_ref_time    = 0;
   m_last_bar_time     = 0;
   m_is_primed         = false;

   return true;
  }

//+------------------------------------------------------------------+
//| Resolve Plot Color Index                                         |
//+------------------------------------------------------------------+
double CAlphaCalculator::ResolveColorIndex(const double alpha_val) const
  {
   if(m_color_mode == CA_ALPHA_COLOR_SINGLE || alpha_val == EMPTY_VALUE)
      return 0.0;

   if(m_color_mode == CA_ALPHA_COLOR_SIGN)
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
//| Format Alpha Output in Selected Scale                            |
//+------------------------------------------------------------------+
double CAlphaCalculator::FormatAlphaOutput(const double mean_x, const double mean_y,
      const double sxx, const double sxy, const double syy) const
  {
   if(sxx <= 1.0e-16)
      return EMPTY_VALUE;

   double beta      = sxy / sxx;
   double alpha_obs = mean_y - beta * mean_x;

   if(m_scale_mode == CA_ALPHA_CUM_PCT)
      return alpha_obs * (double)m_alpha_period * 100.0;

   if(m_scale_mode == CA_ALPHA_BPS_BAR)
      return alpha_obs * 10000.0;

// CA_ALPHA_TSTAT_IR
   double rss       = MathMax(0.0, syy - beta * sxy);
   double sigma_eps = MathSqrt(rss * m_inv_nm2);
   if(sigma_eps <= 1.0e-12)
      return EMPTY_VALUE;

   return (alpha_obs * m_sqrt_n) / sigma_eps;
  }

//+------------------------------------------------------------------+
//| Numerically Stable 2-Pass Centered Observation Window Alpha      |
//+------------------------------------------------------------------+
double CAlphaCalculator::ComputeExactObsAlpha(const int end_obs_idx) const
  {
   int start = end_obs_idx - m_alpha_period + 1;
   if(start < 0)
      return EMPTY_VALUE;

   double sx = 0.0;
   double sy = 0.0;
   for(int j = start; j <= end_obs_idx; j++)
     {
      sx += m_obs_x[j];
      sy += m_obs_y[j];
     }

   double mx = sx * m_inv_n;
   double my = sy * m_inv_n;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int j = start; j <= end_obs_idx; j++)
     {
      double dx = m_obs_x[j] - mx;
      double dy = m_obs_y[j] - my;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   return FormatAlphaOutput(mx, my, sxx, sxy, syy);
  }

//+------------------------------------------------------------------+
//| Cache Centered Moments for N-1 Closed Observations               |
//+------------------------------------------------------------------+
void CAlphaCalculator::CacheClosedNMinusOneState(void)
  {
   int n_minus_1 = m_alpha_period - 1;
   if(m_closed_obs_count < n_minus_1)
     {
      m_closed_mean_x = 0.0;
      m_closed_mean_y = 0.0;
      m_closed_sxx    = 0.0;
      m_closed_sxy    = 0.0;
      m_closed_syy    = 0.0;
      return;
     }

   int start = m_closed_obs_count - n_minus_1;
   double sx = 0.0;
   double sy = 0.0;
   for(int j = start; j < m_closed_obs_count; j++)
     {
      sx += m_obs_x[j];
      sy += m_obs_y[j];
     }

   double inv_nm1 = 1.0 / (double)n_minus_1;
   m_closed_mean_x = sx * inv_nm1;
   m_closed_mean_y = sy * inv_nm1;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int j = start; j < m_closed_obs_count; j++)
     {
      double dx = m_obs_x[j] - m_closed_mean_x;
      double dy = m_obs_y[j] - m_closed_mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   m_closed_sxx = sxx;
   m_closed_sxy = sxy;
   m_closed_syy = syy;
  }

//+------------------------------------------------------------------+
//| Append Finalized Observation Pair Safely                         |
//+------------------------------------------------------------------+
void CAlphaCalculator::AppendClosedObservation(const double x_val, const double y_val)
  {
   if(m_closed_obs_count >= ArraySize(m_obs_x))
     {
      int new_cap = m_closed_obs_count + 256;
      ArrayResize(m_obs_x, new_cap, 2048);
      ArrayResize(m_obs_y, new_cap, 2048);
      ArraySetAsSeries(m_obs_x, false);
      ArraySetAsSeries(m_obs_y, false);
     }

   m_obs_x[m_closed_obs_count] = x_val;
   m_obs_y[m_closed_obs_count] = y_val;
   m_closed_obs_count++;
  }

//+------------------------------------------------------------------+
//| Unified Step Evaluator for Overlap, Bridge, and Hold Sync Modes  |
//+------------------------------------------------------------------+
bool CAlphaCalculator::EvaluatePairStep(const datetime t, const double target_c,
                                        const datetime b_time, const double b_close,
                                        const int tf_sec, const int max_gap_sec,
                                        const bool commit_closed,
                                        double &out_x, double &out_y)
  {
   bool bench_active = (b_time > 0 && t >= b_time && (t - b_time) < tf_sec);

   if(m_sync_mode == ALPHA_SYNC_TIME_HOLD)
     {
      if(b_time <= 0)
         return false;

      if(!m_has_active_anchor)
        {
         if(commit_closed)
           {
            m_has_active_anchor    = true;
            m_last_active_time     = t;
            m_last_active_bench_c  = b_close;
            m_last_active_target_c = target_c;
           }
         return false;
        }

      out_x = (b_close > 1.0e-12 && m_last_active_bench_c > 1.0e-12) ?
              MathLog(b_close / m_last_active_bench_c) : 0.0;
      out_y = (target_c > 1.0e-12 && m_last_active_target_c > 1.0e-12) ?
              MathLog(target_c / m_last_active_target_c) : 0.0;

      if(commit_closed)
        {
         m_last_active_time     = t;
         m_last_active_bench_c  = b_close;
         m_last_active_target_c = target_c;
        }
      return true;
     }

// Active-Session Modes: ALPHA_SYNC_ACTIVE_OVERLAP or ALPHA_SYNC_COMMON_BRIDGE
   if(!bench_active)
      return false;

   if(!m_has_active_anchor)
     {
      if(commit_closed)
        {
         m_has_active_anchor    = true;
         m_last_active_time     = t;
         m_last_active_bench_c  = b_close;
         m_last_active_target_c = target_c;
        }
      return false;
     }

   bool valid_obs = true;
   if(m_sync_mode == ALPHA_SYNC_ACTIVE_OVERLAP)
     {
      if((t - m_last_active_time) > max_gap_sec)
         valid_obs = false; // Exclude overnight / closed-session gap; re-anchor cleanly
     }

   if(valid_obs)
     {
      out_x = (b_close > 1.0e-12 && m_last_active_bench_c > 1.0e-12) ?
              MathLog(b_close / m_last_active_bench_c) : 0.0;
      out_y = (target_c > 1.0e-12 && m_last_active_target_c > 1.0e-12) ?
              MathLog(target_c / m_last_active_target_c) : 0.0;
     }

   if(commit_closed)
     {
      m_last_active_time     = t;
      m_last_active_bench_c  = b_close;
      m_last_active_target_c = target_c;
     }

   return valid_obs;
  }

//+------------------------------------------------------------------+
//| Full Synchronized History Calculation (Cold Start / Resync)      |
//+------------------------------------------------------------------+
bool CAlphaCalculator::RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                   const datetime &ref_time[], const double &ref_close[],
                                   double &out_alpha[], double &out_color[])
  {
   if(rates_total <= m_alpha_period + 5)
      return false;

   int tf_sec = PeriodSeconds(calc_tf);
   if(tf_sec < 1)
      tf_sec = 60;
   int max_gap_sec = (tf_sec >= 86400) ? 100000000 : (int)(tf_sec * 1.5);

   int history_start = MathMax(0, rates_total - m_max_bars);
   int bench_avail   = iBars(m_bench_symbol, calc_tf);
   if(bench_avail < m_alpha_period + 5)
      return false;

// Pull extended benchmark history to cover async session bars
   int bench_req = MathMin(bench_avail, m_max_bars * 4 + 500);
   MqlRates bench_rates[];
   int bench_copied = CopyRates(m_bench_symbol, calc_tf, 0, bench_req, bench_rates);
   if(bench_copied < m_alpha_period + 5)
      return false;

   datetime oldest_b = bench_rates[0].time;

   if(ArraySize(m_obs_x) < rates_total)
     {
      ArrayResize(m_obs_x, rates_total, 2048);
      ArrayResize(m_obs_y, rates_total, 2048);
      ArraySetAsSeries(m_obs_x, false);
      ArraySetAsSeries(m_obs_y, false);
     }

   m_closed_obs_count  = 0;
   m_has_active_anchor = false;
   m_closed_alpha_val  = EMPTY_VALUE;

   for(int i = 0; i < history_start; i++)
     {
      out_alpha[i] = EMPTY_VALUE;
      out_color[i] = 0.0;
     }

   int b_ptr = 0;
   double cur_alpha = EMPTY_VALUE;

// Sweep closed bars [history_start .. rates_total - 2]
   for(int i = history_start; i < rates_total - 1; i++)
     {
      datetime t = ref_time[i];
      if(t < oldest_b)
        {
         out_alpha[i] = EMPTY_VALUE;
         out_color[i] = 0.0;
         continue;
        }

      while(b_ptr + 1 < bench_copied && bench_rates[b_ptr + 1].time <= t)
         b_ptr++;

      double ox = 0.0, oy = 0.0;
      if(EvaluatePairStep(t, ref_close[i], bench_rates[b_ptr].time, bench_rates[b_ptr].close,
                          tf_sec, max_gap_sec, true, ox, oy))
        {
         AppendClosedObservation(ox, oy);
         if(m_closed_obs_count >= m_alpha_period)
            cur_alpha = ComputeExactObsAlpha(m_closed_obs_count - 1);
        }

      out_alpha[i] = cur_alpha;
      out_color[i] = ResolveColorIndex(cur_alpha);
     }

   m_closed_alpha_val = cur_alpha;
   CacheClosedNMinusOneState();

// Evaluate forming live bar (rates_total - 1) without committing anchor
   int live_idx = rates_total - 1;
   datetime t_live = ref_time[live_idx];
   while(b_ptr + 1 < bench_copied && bench_rates[b_ptr + 1].time <= t_live)
      b_ptr++;

   double live_x = 0.0, live_y = 0.0;
   double live_alpha = m_closed_alpha_val;
   if(t_live >= oldest_b && m_closed_obs_count >= m_alpha_period - 1 &&
      EvaluatePairStep(t_live, ref_close[live_idx], bench_rates[b_ptr].time, bench_rates[b_ptr].close,
                       tf_sec, max_gap_sec, false, live_x, live_y))
     {
      double dx     = live_x - m_closed_mean_x;
      double dy     = live_y - m_closed_mean_y;
      double mean_x = m_closed_mean_x + dx * m_inv_n;
      double mean_y = m_closed_mean_y + dy * m_inv_n;
      double sxx    = m_closed_sxx + m_chan_factor * dx * dx;
      double sxy    = m_closed_sxy + m_chan_factor * dx * dy;
      double syy    = m_closed_syy + m_chan_factor * dy * dy;

      live_alpha = FormatAlphaOutput(mean_x, mean_y, sxx, sxy, syy);
     }

   out_alpha[live_idx] = live_alpha;
   out_color[live_idx] = ResolveColorIndex(live_alpha);

   m_last_rates_total = rates_total;
   m_first_ref_time   = ref_time[0];
   m_last_bar_time    = t_live;
   m_is_primed        = true;

   return true;
  }

//+------------------------------------------------------------------+
//| O(1) New-Bar Finalization (Closes prev bar & opens live bar)     |
//+------------------------------------------------------------------+
bool CAlphaCalculator::UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_alpha[], double &out_color[])
  {
   int closed_idx = rates_total - 2;
   int live_idx   = rates_total - 1;

   int tf_sec = PeriodSeconds(calc_tf);
   if(tf_sec < 1)
      tf_sec = 60;
   int max_gap_sec = (tf_sec >= 86400) ? 100000000 : (int)(tf_sec * 1.5);

   MqlRates r4[];
   int copied = CopyRates(m_bench_symbol, calc_tf, 0, 4, r4);
   if(copied < 1)
      return false;

// 1. Locate benchmark bar matching closed_idx
   datetime t_closed = ref_time[closed_idx];
   int ptr_c = 0;
   while(ptr_c + 1 < copied && r4[ptr_c + 1].time <= t_closed)
      ptr_c++;

   datetime b_time_c  = (r4[ptr_c].time <= t_closed) ? r4[ptr_c].time : 0;
   double   b_close_c = r4[ptr_c].close;

   double ox = 0.0, oy = 0.0;
   if(EvaluatePairStep(t_closed, ref_close[closed_idx], b_time_c, b_close_c,
                       tf_sec, max_gap_sec, true, ox, oy))
     {
      AppendClosedObservation(ox, oy);
      if(m_closed_obs_count >= m_alpha_period)
         m_closed_alpha_val = ComputeExactObsAlpha(m_closed_obs_count - 1);
      CacheClosedNMinusOneState();
     }

   out_alpha[closed_idx] = m_closed_alpha_val;
   out_color[closed_idx] = ResolveColorIndex(m_closed_alpha_val);

// 2. Evaluate newly opened live bar via Chan O(1) Formula
   datetime t_live = ref_time[live_idx];
   int ptr_l = ptr_c;
   while(ptr_l + 1 < copied && r4[ptr_l + 1].time <= t_live)
      ptr_l++;

   datetime b_time_l  = (r4[ptr_l].time <= t_live) ? r4[ptr_l].time : 0;
   double   b_close_l = r4[ptr_l].close;

   double live_x = 0.0, live_y = 0.0;
   double live_alpha = m_closed_alpha_val;
   if(m_closed_obs_count >= m_alpha_period - 1 &&
      EvaluatePairStep(t_live, ref_close[live_idx], b_time_l, b_close_l,
                       tf_sec, max_gap_sec, false, live_x, live_y))
     {
      double dx     = live_x - m_closed_mean_x;
      double dy     = live_y - m_closed_mean_y;
      double mean_x = m_closed_mean_x + dx * m_inv_n;
      double mean_y = m_closed_mean_y + dy * m_inv_n;
      double sxx    = m_closed_sxx + m_chan_factor * dx * dx;
      double sxy    = m_closed_sxy + m_chan_factor * dx * dy;
      double syy    = m_closed_syy + m_chan_factor * dy * dy;

      live_alpha = FormatAlphaOutput(mean_x, mean_y, sxx, sxy, syy);
     }

   out_alpha[live_idx] = live_alpha;
   out_color[live_idx] = ResolveColorIndex(live_alpha);

   m_last_rates_total = rates_total;
   m_last_bar_time    = t_live;

   return true;
  }

//+------------------------------------------------------------------+
//| True O(1) Intra-Bar Live Tick Update (Zero Loops, Zero Drift)    |
//+------------------------------------------------------------------+
bool CAlphaCalculator::UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_alpha[], double &out_color[])
  {
   int live_idx = rates_total - 1;
   int tf_sec = PeriodSeconds(calc_tf);
   if(tf_sec < 1)
      tf_sec = 60;
   int max_gap_sec = (tf_sec >= 86400) ? 100000000 : (int)(tf_sec * 1.5);

   MqlRates r2[];
   int copied = CopyRates(m_bench_symbol, calc_tf, 0, 2, r2);
   if(copied < 1)
      return false;

   datetime t_live = ref_time[live_idx];
   int ptr = 0;
   while(ptr + 1 < copied && r2[ptr + 1].time <= t_live)
      ptr++;

   datetime b_time_l  = (r2[ptr].time <= t_live) ? r2[ptr].time : 0;
   double   b_close_l = r2[ptr].close;

   double live_x = 0.0, live_y = 0.0;
   double live_alpha = m_closed_alpha_val;
   if(m_closed_obs_count >= m_alpha_period - 1 &&
      EvaluatePairStep(t_live, ref_close[live_idx], b_time_l, b_close_l,
                       tf_sec, max_gap_sec, false, live_x, live_y))
     {
      double dx     = live_x - m_closed_mean_x;
      double dy     = live_y - m_closed_mean_y;
      double mean_x = m_closed_mean_x + dx * m_inv_n;
      double mean_y = m_closed_mean_y + dy * m_inv_n;
      double sxx    = m_closed_sxx + m_chan_factor * dx * dx;
      double sxy    = m_closed_sxy + m_chan_factor * dx * dy;
      double syy    = m_closed_syy + m_chan_factor * dy * dy;

      live_alpha = FormatAlphaOutput(mean_x, mean_y, sxx, sxy, syy);
     }

   out_alpha[live_idx] = live_alpha;
   out_color[live_idx] = ResolveColorIndex(live_alpha);

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Dispatcher                                      |
//+------------------------------------------------------------------+
bool CAlphaCalculator::Calculate(const ENUM_TIMEFRAMES calc_tf,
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

#endif // ALPHA_CALCULATOR_MQH
//+------------------------------------------------------------------+
