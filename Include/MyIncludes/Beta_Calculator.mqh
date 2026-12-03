//+------------------------------------------------------------------+
//|                                              Beta_Calculator.mqh |
//|      Universal Cross-Asset Rolling Beta Engine                   |
//|      VERSION 1.00: Active-Overlap, Common-Bridge & Time-Hold     |
//|                    Sync Modes + Zero-Drift Chan O(1) Live-Tick   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef BETA_CALCULATOR_MQH
#define BETA_CALCULATOR_MQH

//--- Cross-Asset Session Synchronization Mode Enum
#ifndef ENUM_BETA_SYNC_MODE_DEFINED
#define ENUM_BETA_SYNC_MODE_DEFINED
enum ENUM_BETA_SYNC_MODE
  {
   BETA_SYNC_ACTIVE_OVERLAP, // Strict Active Session Overlap (Excludes Overnight Gaps)
   BETA_SYNC_COMMON_BRIDGE,  // Common Active Timestamp Bridge (Includes Overnight Gaps)
   BETA_SYNC_TIME_HOLD       // Standard Timestamp Hold (Homogeneous 24/7 or D1 Charts)
  };
#endif

//--- Cross-Asset Beta Color Logic Enum
#ifndef ENUM_CA_BETA_COLOR_MODE_DEFINED
#define ENUM_CA_BETA_COLOR_MODE_DEFINED
enum ENUM_CA_BETA_COLOR_MODE
  {
   CA_BETA_COLOR_REGIME,     // 5-Zone Sensitivity Regime (High/Normal/Neutral/Inverse)
   CA_BETA_COLOR_SIGN,       // 2-Zone Sign Split (Positive vs Negative)
   CA_BETA_COLOR_SINGLE      // Uniform Single Color
  };
#endif

//+==================================================================+
//| CLASS: CBetaCalculator (Universal Cross-Asset Engine)            |
//+==================================================================+
class CBetaCalculator
  {
private:
   //--- Core Configuration
   string                  m_target_symbol;
   string                  m_bench_symbol;
   int                     m_beta_period;
   ENUM_BETA_SYNC_MODE     m_sync_mode;
   bool                    m_invert_bench;
   double                  m_bench_sign;
   ENUM_CA_BETA_COLOR_MODE m_color_mode;
   double                  m_high_lvl;
   double                  m_low_lvl;
   int                     m_max_bars;

   //--- Observation Stream Registers (Contains only valid paired returns)
   double                  m_obs_x[];
   double                  m_obs_y[];
   int                     m_closed_obs_count;

   //--- Active Anchor State (At latest closed valid point)
   bool                    m_has_active_anchor;
   datetime                m_last_active_time;
   double                  m_last_active_bench_c;
   double                  m_last_active_target_c;
   double                  m_closed_beta_val;

   //--- O(1) Chan Live-Tick Anchor State (for N-1 closed observations)
   double                  m_closed_mean_x;
   double                  m_closed_mean_y;
   double                  m_closed_sxx;
   double                  m_closed_sxy;
   double                  m_inv_n;
   double                  m_chan_factor;

   //--- Chart Axis Sync Tracking
   int                     m_last_rates_total;
   datetime                m_first_ref_time;
   datetime                m_last_bar_time;
   bool                    m_is_primed;

   double                  ResolveColorIndex(const double beta_val) const;
   double                  ComputeExactObsBeta(const int end_obs_idx) const;
   void                    CacheClosedNMinusOneState(void);
   void                    AppendClosedObservation(const double x_val, const double y_val);

   bool                    EvaluatePairStep(const datetime t, const double target_c,
         const datetime b_time, const double b_close,
         const int tf_sec, const int max_gap_sec,
         const bool commit_closed,
         double &out_x, double &out_y);

   bool                    RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                       const datetime &ref_time[], const double &ref_close[],
                                       double &out_beta[], double &out_color[]);
   bool                    UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_beta[], double &out_color[]);
   bool                    UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[], const double &ref_close[],
         double &out_beta[], double &out_color[]);

public:
                     CBetaCalculator(void);
                    ~CBetaCalculator(void) {}

   bool                    Init(const string target_symbol,
                                const string benchmark_symbol,
                                const int beta_period,
                                const ENUM_BETA_SYNC_MODE sync_mode,
                                const bool invert_benchmark,
                                const ENUM_CA_BETA_COLOR_MODE color_mode,
                                const double high_beta_lvl,
                                const double low_beta_lvl,
                                const int max_bars);

   bool                    Calculate(const ENUM_TIMEFRAMES calc_tf,
                                     const int rates_total,
                                     const int prev_calculated,
                                     const datetime &ref_time[],
                                     const double &ref_close[],
                                     double &out_beta[],
                                     double &out_color[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CBetaCalculator::CBetaCalculator(void) : m_target_symbol(""),
   m_bench_symbol(""),
   m_beta_period(20),
   m_sync_mode(BETA_SYNC_ACTIVE_OVERLAP),
   m_invert_bench(false),
   m_bench_sign(1.0),
   m_color_mode(CA_BETA_COLOR_REGIME),
   m_high_lvl(1.0),
   m_low_lvl(0.25),
   m_max_bars(3000),
   m_closed_obs_count(0),
   m_has_active_anchor(false),
   m_last_active_time(0),
   m_last_active_bench_c(0.0),
   m_last_active_target_c(0.0),
   m_closed_beta_val(EMPTY_VALUE),
   m_closed_mean_x(0.0),
   m_closed_mean_y(0.0),
   m_closed_sxx(0.0),
   m_closed_sxy(0.0),
   m_inv_n(0.05),
   m_chan_factor(19.0 / 20.0),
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
bool CBetaCalculator::Init(const string target_symbol,
                           const string benchmark_symbol,
                           const int beta_period,
                           const ENUM_BETA_SYNC_MODE sync_mode,
                           const bool invert_benchmark,
                           const ENUM_CA_BETA_COLOR_MODE color_mode,
                           const double high_beta_lvl,
                           const double low_beta_lvl,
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
   m_beta_period   = MathMax(3, beta_period);
   m_sync_mode     = sync_mode;
   m_invert_bench  = invert_benchmark;
   m_bench_sign    = invert_benchmark ? -1.0 : 1.0;
   m_color_mode    = color_mode;
   m_high_lvl      = MathMax(0.05, high_beta_lvl);
   m_low_lvl       = MathMax(0.0, MathMin(m_high_lvl, low_beta_lvl));
   m_max_bars      = MathMax(200, max_bars);

   m_inv_n       = 1.0 / (double)m_beta_period;
   m_chan_factor = (double)(m_beta_period - 1) * m_inv_n;

   m_closed_obs_count  = 0;
   m_has_active_anchor = false;
   m_closed_beta_val   = EMPTY_VALUE;
   m_last_rates_total  = 0;
   m_first_ref_time    = 0;
   m_last_bar_time     = 0;
   m_is_primed         = false;

   return true;
  }

//+------------------------------------------------------------------+
//| Resolve Plot Color Index                                         |
//+------------------------------------------------------------------+
double CBetaCalculator::ResolveColorIndex(const double beta_val) const
  {
   if(m_color_mode == CA_BETA_COLOR_SINGLE || beta_val == EMPTY_VALUE)
      return 0.0;

   if(m_color_mode == CA_BETA_COLOR_SIGN)
      return (beta_val >= 0.0) ? 1.0 : 3.0;

   if(beta_val >= m_high_lvl)
      return 2.0;
   if(beta_val >= m_low_lvl)
      return 1.0;
   if(beta_val <= -m_high_lvl)
      return 4.0;
   if(beta_val <= -m_low_lvl)
      return 3.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Numerically Stable 2-Pass Centered Observation Window Beta       |
//+------------------------------------------------------------------+
double CBetaCalculator::ComputeExactObsBeta(const int end_obs_idx) const
  {
   int start = end_obs_idx - m_beta_period + 1;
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
   for(int j = start; j <= end_obs_idx; j++)
     {
      double dx = m_obs_x[j] - mx;
      double dy = m_obs_y[j] - my;
      sxx += dx * dx;
      sxy += dx * dy;
     }

   if(sxx <= 1.0e-16)
      return EMPTY_VALUE;

   return sxy / sxx;
  }

//+------------------------------------------------------------------+
//| Cache Centered Variance/Covariance State for N-1 Observations    |
//+------------------------------------------------------------------+
void CBetaCalculator::CacheClosedNMinusOneState(void)
  {
   int n_minus_1 = m_beta_period - 1;
   if(m_closed_obs_count < n_minus_1)
     {
      m_closed_mean_x = 0.0;
      m_closed_mean_y = 0.0;
      m_closed_sxx    = 0.0;
      m_closed_sxy    = 0.0;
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
   for(int j = start; j < m_closed_obs_count; j++)
     {
      double dx = m_obs_x[j] - m_closed_mean_x;
      double dy = m_obs_y[j] - m_closed_mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
     }

   m_closed_sxx = sxx;
   m_closed_sxy = sxy;
  }

//+------------------------------------------------------------------+
//| Append Finalized Observation Pair Safely                         |
//+------------------------------------------------------------------+
void CBetaCalculator::AppendClosedObservation(const double x_val, const double y_val)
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
bool CBetaCalculator::EvaluatePairStep(const datetime t, const double target_c,
                                       const datetime b_time, const double b_close,
                                       const int tf_sec, const int max_gap_sec,
                                       const bool commit_closed,
                                       double &out_x, double &out_y)
  {
   bool bench_active = (b_time > 0 && t >= b_time && (t - b_time) < tf_sec);

   if(m_sync_mode == BETA_SYNC_TIME_HOLD)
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
              (m_bench_sign * MathLog(b_close / m_last_active_bench_c)) : 0.0;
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

// Active-Session Modes: BETA_SYNC_ACTIVE_OVERLAP or BETA_SYNC_COMMON_BRIDGE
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
   if(m_sync_mode == BETA_SYNC_ACTIVE_OVERLAP)
     {
      if((t - m_last_active_time) > max_gap_sec)
         valid_obs = false; // Exclude overnight / closed-session gap; re-anchor cleanly
     }

   if(valid_obs)
     {
      out_x = (b_close > 1.0e-12 && m_last_active_bench_c > 1.0e-12) ?
              (m_bench_sign * MathLog(b_close / m_last_active_bench_c)) : 0.0;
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
bool CBetaCalculator::RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                  const datetime &ref_time[], const double &ref_close[],
                                  double &out_beta[], double &out_color[])
  {
   if(rates_total <= m_beta_period + 5)
      return false;

   int tf_sec = PeriodSeconds(calc_tf);
   if(tf_sec < 1)
      tf_sec = 60;
   int max_gap_sec = (tf_sec >= 86400) ? 100000000 : (int)(tf_sec * 1.5);

   int history_start = MathMax(0, rates_total - m_max_bars);
   int bench_avail   = iBars(m_bench_symbol, calc_tf);
   if(bench_avail < m_beta_period + 5)
      return false;

// Pull extended benchmark history to cover async session bars (e.g., 24h bench vs 6.5h equity)
   int bench_req = MathMin(bench_avail, m_max_bars * 4 + 500);
   MqlRates bench_rates[];
   int bench_copied = CopyRates(m_bench_symbol, calc_tf, 0, bench_req, bench_rates);
   if(bench_copied < m_beta_period + 5)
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
   m_closed_beta_val   = EMPTY_VALUE;

// Clear pre-window bars
   for(int i = 0; i < history_start; i++)
     {
      out_beta[i]  = EMPTY_VALUE;
      out_color[i] = 0.0;
     }

   int b_ptr = 0;
   double cur_beta = EMPTY_VALUE;

// Sweep closed bars [history_start .. rates_total - 2] and build observation stream
   for(int i = history_start; i < rates_total - 1; i++)
     {
      datetime t = ref_time[i];
      if(t < oldest_b)
        {
         out_beta[i]  = EMPTY_VALUE;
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
         if(m_closed_obs_count >= m_beta_period)
            cur_beta = ComputeExactObsBeta(m_closed_obs_count - 1);
        }

      out_beta[i]  = cur_beta;
      out_color[i] = ResolveColorIndex(cur_beta);
     }

   m_closed_beta_val = cur_beta;
   CacheClosedNMinusOneState();

// Evaluate forming live bar (rates_total - 1) without committing anchor
   int live_idx = rates_total - 1;
   datetime t_live = ref_time[live_idx];
   while(b_ptr + 1 < bench_copied && bench_rates[b_ptr + 1].time <= t_live)
      b_ptr++;

   double live_x = 0.0, live_y = 0.0;
   double live_beta = m_closed_beta_val;
   if(t_live >= oldest_b && m_closed_obs_count >= m_beta_period - 1 &&
      EvaluatePairStep(t_live, ref_close[live_idx], bench_rates[b_ptr].time, bench_rates[b_ptr].close,
                       tf_sec, max_gap_sec, false, live_x, live_y))
     {
      double dx    = live_x - m_closed_mean_x;
      double dy    = live_y - m_closed_mean_y;
      double var_x = m_closed_sxx + m_chan_factor * dx * dx;
      double cov   = m_closed_sxy + m_chan_factor * dx * dy;
      live_beta    = (var_x > 1.0e-16) ? (cov / var_x) : EMPTY_VALUE;
     }

   out_beta[live_idx]  = live_beta;
   out_color[live_idx] = ResolveColorIndex(live_beta);

   m_last_rates_total = rates_total;
   m_first_ref_time   = ref_time[0];
   m_last_bar_time    = t_live;
   m_is_primed        = true;

   return true;
  }

//+------------------------------------------------------------------+
//| O(1) New-Bar Finalization (Closes prev bar & opens live bar)     |
//+------------------------------------------------------------------+
bool CBetaCalculator::UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_beta[], double &out_color[])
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
      if(m_closed_obs_count >= m_beta_period)
         m_closed_beta_val = ComputeExactObsBeta(m_closed_obs_count - 1);
      CacheClosedNMinusOneState();
     }

   out_beta[closed_idx]  = m_closed_beta_val;
   out_color[closed_idx] = ResolveColorIndex(m_closed_beta_val);

// 2. Evaluate newly opened live bar via Chan O(1) Formula
   datetime t_live = ref_time[live_idx];
   int ptr_l = ptr_c;
   while(ptr_l + 1 < copied && r4[ptr_l + 1].time <= t_live)
      ptr_l++;

   datetime b_time_l  = (r4[ptr_l].time <= t_live) ? r4[ptr_l].time : 0;
   double   b_close_l = r4[ptr_l].close;

   double live_x = 0.0, live_y = 0.0;
   double live_beta = m_closed_beta_val;
   if(m_closed_obs_count >= m_beta_period - 1 &&
      EvaluatePairStep(t_live, ref_close[live_idx], b_time_l, b_close_l,
                       tf_sec, max_gap_sec, false, live_x, live_y))
     {
      double dx    = live_x - m_closed_mean_x;
      double dy    = live_y - m_closed_mean_y;
      double var_x = m_closed_sxx + m_chan_factor * dx * dx;
      double cov   = m_closed_sxy + m_chan_factor * dx * dy;
      live_beta    = (var_x > 1.0e-16) ? (cov / var_x) : EMPTY_VALUE;
     }

   out_beta[live_idx]  = live_beta;
   out_color[live_idx] = ResolveColorIndex(live_beta);

   m_last_rates_total = rates_total;
   m_last_bar_time    = t_live;

   return true;
  }

//+------------------------------------------------------------------+
//| True O(1) Intra-Bar Live Tick Update (Zero Loops, Zero Drift)    |
//+------------------------------------------------------------------+
bool CBetaCalculator::UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[], const double &ref_close[],
      double &out_beta[], double &out_color[])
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
   double live_beta = m_closed_beta_val;
   if(m_closed_obs_count >= m_beta_period - 1 &&
      EvaluatePairStep(t_live, ref_close[live_idx], b_time_l, b_close_l,
                       tf_sec, max_gap_sec, false, live_x, live_y))
     {
      double dx    = live_x - m_closed_mean_x;
      double dy    = live_y - m_closed_mean_y;
      double var_x = m_closed_sxx + m_chan_factor * dx * dx;
      double cov   = m_closed_sxy + m_chan_factor * dx * dy;
      live_beta    = (var_x > 1.0e-16) ? (cov / var_x) : EMPTY_VALUE;
     }

   out_beta[live_idx]  = live_beta;
   out_color[live_idx] = ResolveColorIndex(live_beta);

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Dispatcher                                      |
//+------------------------------------------------------------------+
bool CBetaCalculator::Calculate(const ENUM_TIMEFRAMES calc_tf,
                                const int rates_total,
                                const int prev_calculated,
                                const datetime &ref_time[],
                                const double &ref_close[],
                                double &out_beta[],
                                double &out_color[])
  {
   if(rates_total <= m_beta_period + 5 || ArraySize(ref_time) < rates_total || ArraySize(ref_close) < rates_total)
      return false;

   if(!m_is_primed ||
      prev_calculated == 0 ||
      ref_time[0] != m_first_ref_time ||
      rates_total < m_last_rates_total ||
      (rates_total - m_last_rates_total) > 1)
     {
      return RunFullSync(calc_tf, rates_total, ref_time, ref_close, out_beta, out_color);
     }

   if(ref_time[rates_total - 1] != m_last_bar_time)
     {
      return UpdateClosedAndLiveBars(calc_tf, rates_total, ref_time, ref_close, out_beta, out_color);
     }

   return UpdateLiveTickOnly(calc_tf, rates_total, ref_time, ref_close, out_beta, out_color);
  }

#endif // BETA_CALCULATOR_MQH
//+------------------------------------------------------------------+
