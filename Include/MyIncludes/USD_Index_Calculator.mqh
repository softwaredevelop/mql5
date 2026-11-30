//+------------------------------------------------------------------+
//|                                         USD_Index_Calculator.mqh |
//|      Quantitative Engine for Equal-Weighted G8 USD Index         |
//|      VERSION 1.10: Streamlined Pure Reference Benchmark Engine   |
//|                    7-Pair Timestamp Alignment & O(1) Live-Tick   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.10"

#ifndef USD_INDEX_CALCULATOR_MQH
#define USD_INDEX_CALCULATOR_MQH

#define USD_BASKET_SIZE 7
#define USD_INV_BASKET  0.14285714285714285 // 1.0 / 7.0

//--- USD Index Calculation Mode Enum
#ifndef ENUM_USDX_CALC_MODE_DEFINED
#define ENUM_USDX_CALC_MODE_DEFINED
enum ENUM_USDX_CALC_MODE
  {
   USDX_MODE_INDEX_100,    // Base-100 Geometric Index (exp cumulative log-return)
   USDX_MODE_CUM_PCT       // Cumulative Percentage Return (0.0% baseline)
  };
#endif

//--- USD Index Color Logic Enum
#ifndef ENUM_USDX_COLOR_MODE_DEFINED
#define ENUM_USDX_COLOR_MODE_DEFINED
enum ENUM_USDX_COLOR_MODE
  {
   USDX_COLOR_SLOPE,       // Bar-to-Bar Direction (Slope)
   USDX_COLOR_SINGLE       // Uniform Single Color
  };
#endif

//--- Non-Jagged Symbol Cache Struct (MQL5 §10.2 Rule)
struct SSymHistoryCache
  {
   datetime          time[];
   double            close[];
  };

//+==================================================================+
//| CLASS: CUSDIndexCalculator                                       |
//+==================================================================+
class CUSDIndexCalculator
  {
private:
   //--- Basket Definition
   string               m_symbols[USD_BASKET_SIZE];
   double               m_signs[USD_BASKET_SIZE];

   //--- Mode Configuration
   ENUM_USDX_CALC_MODE  m_calc_mode;
   ENUM_USDX_COLOR_MODE m_color_mode;
   int                  m_max_bars;

   //--- Instance-Scoped History Caches & Incremental Anchor State
   SSymHistoryCache     m_sym_cache[USD_BASKET_SIZE];
   double               m_prev_bar_closes[USD_BASKET_SIZE];
   double               m_anchor_prev_index;
   int                  m_first_valid;
   int                  m_last_rates_total;
   datetime             m_first_ref_time;
   datetime             m_prev_bar_time;
   datetime             m_last_bar_time;
   bool                 m_is_primed;

   double               ResolveColorIndex(const double cur_val, const double prev_val) const;
   double               ComputeBasketBarReturn(const double &curr_closes[]) const;

   bool                 RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[],
                                    double &out_index[], double &out_color[]);
   bool                 UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
         const datetime &ref_time[],
         double &out_index[], double &out_color[]);
   bool                 UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
                                           double &out_index[], double &out_color[]);

public:
                     CUSDIndexCalculator(void);
                    ~CUSDIndexCalculator(void) {}

   bool                 Init(const string sym_eurusd, const string sym_gbpusd,
                             const string sym_audusd, const string sym_nzdusd,
                             const string sym_usdjpy, const string sym_usdchf,
                             const string sym_usdcad,
                             const ENUM_USDX_CALC_MODE calc_mode,
                             const ENUM_USDX_COLOR_MODE color_mode,
                             const int max_bars);

   bool                 Calculate(const ENUM_TIMEFRAMES calc_tf,
                                  const int rates_total,
                                  const int prev_calculated,
                                  const datetime &ref_time[],
                                  double &out_index[],
                                  double &out_color[]);

   string               GetSymbol(const int idx) const
     {
      return (idx >= 0 && idx < USD_BASKET_SIZE) ? m_symbols[idx] : "";
     }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CUSDIndexCalculator::CUSDIndexCalculator(void) : m_calc_mode(USDX_MODE_INDEX_100),
   m_color_mode(USDX_COLOR_SLOPE),
   m_max_bars(3000),
   m_anchor_prev_index(100.0),
   m_first_valid(0),
   m_last_rates_total(0),
   m_first_ref_time(0),
   m_prev_bar_time(0),
   m_last_bar_time(0),
   m_is_primed(false)
  {
   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      m_symbols[s]         = "";
      m_signs[s]           = (s < 4) ? -1.0 : 1.0;
      m_prev_bar_closes[s] = 0.0;
      ArraySetAsSeries(m_sym_cache[s].time,  false);
      ArraySetAsSeries(m_sym_cache[s].close, false);
     }
  }

//+------------------------------------------------------------------+
//| Initialization & Broker Symbol Validation                        |
//+------------------------------------------------------------------+
bool CUSDIndexCalculator::Init(const string sym_eurusd, const string sym_gbpusd,
                               const string sym_audusd, const string sym_nzdusd,
                               const string sym_usdjpy, const string sym_usdchf,
                               const string sym_usdcad,
                               const ENUM_USDX_CALC_MODE calc_mode,
                               const ENUM_USDX_COLOR_MODE color_mode,
                               const int max_bars)
  {
   m_symbols[0] = sym_eurusd;
   m_signs[0] = -1.0; // USD is Quote
   m_symbols[1] = sym_gbpusd;
   m_signs[1] = -1.0;
   m_symbols[2] = sym_audusd;
   m_signs[2] = -1.0;
   m_symbols[3] = sym_nzdusd;
   m_signs[3] = -1.0;
   m_symbols[4] = sym_usdjpy;
   m_signs[4] =  1.0; // USD is Base
   m_symbols[5] = sym_usdchf;
   m_signs[5] =  1.0;
   m_symbols[6] = sym_usdcad;
   m_signs[6] =  1.0;

   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      if(!SymbolInfoInteger(m_symbols[s], SYMBOL_EXIST))
        {
         PrintFormat("Critical Error: Basket symbol '%s' does not exist on broker. Check Prefix/Suffix settings.", m_symbols[s]);
         return false;
        }
      SymbolSelect(m_symbols[s], true);
      m_prev_bar_closes[s] = 0.0;
     }

   m_calc_mode        = calc_mode;
   m_color_mode       = color_mode;
   m_max_bars         = MathMax(200, max_bars);
   m_is_primed        = false;
   m_first_valid      = 0;
   m_last_rates_total = 0;
   m_first_ref_time   = 0;
   m_prev_bar_time    = 0;
   m_last_bar_time    = 0;

   return true;
  }

//+------------------------------------------------------------------+
//| Resolve Line Color Index                                         |
//+------------------------------------------------------------------+
double CUSDIndexCalculator::ResolveColorIndex(const double cur_val, const double prev_val) const
  {
   if(m_color_mode == USDX_COLOR_SINGLE || prev_val == EMPTY_VALUE)
      return 0.0;

   if(cur_val > prev_val)
      return 1.0;
   if(cur_val < prev_val)
      return 2.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Compute Equal-Weighted Log-Return Across 7 Pairs                 |
//+------------------------------------------------------------------+
double CUSDIndexCalculator::ComputeBasketBarReturn(const double &curr_closes[]) const
  {
   double sum_ret = 0.0;
   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      double c_cur  = curr_closes[s];
      double c_prev = m_prev_bar_closes[s];

      if(c_cur > 1.0e-12 && c_prev > 1.0e-12)
         sum_ret += m_signs[s] * MathLog(c_cur / c_prev);
     }
   return sum_ret * USD_INV_BASKET;
  }

//+------------------------------------------------------------------+
//| Full Synchronized History Calculation (Cold Start / Resync)      |
//+------------------------------------------------------------------+
bool CUSDIndexCalculator::RunFullSync(const ENUM_TIMEFRAMES calc_tf, const int rates_total, const datetime &ref_time[],
                                      double &out_index[], double &out_color[])
  {
   if(rates_total < 10)
      return false;

   int history_start = MathMax(0, rates_total - m_max_bars);
   datetime target_oldest = ref_time[history_start];
   datetime oldest_common = target_oldest;

   int sym_counts[USD_BASKET_SIZE];
   MqlRates tmp_rates[];

// 1. Atomic CopyRates per Symbol & Common Horizon Discovery
   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      int avail = iBars(m_symbols[s], calc_tf);
      int req   = MathMin(avail, m_max_bars + 200);
      if(req < 10)
         return false;

      int copied = CopyRates(m_symbols[s], calc_tf, 0, req, tmp_rates);
      if(copied < 10)
         return false;

      if(ArraySize(m_sym_cache[s].time) != copied)
        {
         ArrayResize(m_sym_cache[s].time,  copied, 2048);
         ArrayResize(m_sym_cache[s].close, copied, 2048);
         ArraySetAsSeries(m_sym_cache[s].time,  false);
         ArraySetAsSeries(m_sym_cache[s].close, false);
        }

      for(int k = 0; k < copied; k++)
        {
         m_sym_cache[s].time[k]  = tmp_rates[k].time;
         m_sym_cache[s].close[k] = tmp_rates[k].close;
        }

      sym_counts[s] = copied;
      if(m_sym_cache[s].time[0] > oldest_common)
         oldest_common = m_sym_cache[s].time[0];
     }

// 2. Locate first_valid on reference time axis
   int first_valid = history_start;
   while(first_valid < rates_total && ref_time[first_valid] < oldest_common)
      first_valid++;

   if(first_valid >= rates_total - 5)
      return false;

// Clear pre-valid history cleanly
   for(int i = 0; i < first_valid; i++)
     {
      out_index[i] = EMPTY_VALUE;
      out_color[i] = 0.0;
     }

// 3. Initialize Two-Pointer Sweep at first_valid
   int ptr[USD_BASKET_SIZE];
   double prev_c[USD_BASKET_SIZE];
   datetime t0 = ref_time[first_valid];

   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      ptr[s] = 0;
      int cnt = sym_counts[s];
      while(ptr[s] + 1 < cnt && m_sym_cache[s].time[ptr[s] + 1] <= t0)
         ptr[s]++;
      prev_c[s] = m_sym_cache[s].close[ptr[s]];
     }

   out_index[first_valid] = (m_calc_mode == USDX_MODE_INDEX_100) ? 100.0 : 0.0;
   out_color[first_valid] = 0.0;

// 4. Two-Pointer Chronological Sweep across full window (O(N))
   for(int i = first_valid + 1; i < rates_total; i++)
     {
      datetime t = ref_time[i];
      double sum_ret = 0.0;

      for(int s = 0; s < USD_BASKET_SIZE; s++)
        {
         int cnt = sym_counts[s];
         while(ptr[s] + 1 < cnt && m_sym_cache[s].time[ptr[s] + 1] <= t)
            ptr[s]++;

         double cur_c = m_sym_cache[s].close[ptr[s]];
         if(cur_c > 1.0e-12 && prev_c[s] > 1.0e-12)
            sum_ret += m_signs[s] * MathLog(cur_c / prev_c[s]);

         prev_c[s] = cur_c;

         // Capture exact anchor closes at rates_total - 2 (latest closed bar)
         if(i == rates_total - 2)
            m_prev_bar_closes[s] = cur_c;
        }

      double avg_ret = sum_ret * USD_INV_BASKET;
      double idx_val = (m_calc_mode == USDX_MODE_INDEX_100) ?
                       (out_index[i - 1] * MathExp(avg_ret)) :
                       (out_index[i - 1] + avg_ret * 100.0);

      out_index[i] = idx_val;
      out_color[i] = ResolveColorIndex(idx_val, out_index[i - 1]);
     }

// 5. Persist O(1) Anchor State
   m_first_valid       = first_valid;
   m_last_rates_total  = rates_total;
   m_first_ref_time    = ref_time[0];
   m_prev_bar_time     = ref_time[rates_total - 2];
   m_last_bar_time     = ref_time[rates_total - 1];
   m_anchor_prev_index = out_index[rates_total - 2];
   m_is_primed         = true;

   return true;
  }

//+------------------------------------------------------------------+
//| O(1) New-Bar Finalization (Closes prev bar & opens live bar)     |
//+------------------------------------------------------------------+
bool CUSDIndexCalculator::UpdateClosedAndLiveBars(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      const datetime &ref_time[],
      double &out_index[], double &out_color[])
  {
   int closed_idx = rates_total - 2;
   int live_idx   = rates_total - 1;
   if(closed_idx <= m_first_valid + 2)
      return RunFullSync(calc_tf, rates_total, ref_time, out_index, out_color);

   datetime t_closed = ref_time[closed_idx];
   datetime t_live   = ref_time[live_idx];

   double closed_vals[USD_BASKET_SIZE];
   double live_vals[USD_BASKET_SIZE];

   MqlRates r4[];
   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      int copied = CopyRates(m_symbols[s], calc_tf, 0, 4, r4);
      if(copied < 1)
         return false;

      double c_closed = m_prev_bar_closes[s];
      for(int k = 0; k < copied; k++)
        {
         if(r4[k].time <= t_closed)
            c_closed = r4[k].close;
        }

      closed_vals[s] = c_closed;
      live_vals[s]   = (r4[copied - 1].time <= t_live) ? r4[copied - 1].close : c_closed;
     }

// 1. Finalize newly closed bar (closed_idx) from pre-existing (closed_idx - 1)
   double prev_closed_anchor = out_index[closed_idx - 1];
   if(prev_closed_anchor == EMPTY_VALUE)
      return RunFullSync(calc_tf, rates_total, ref_time, out_index, out_color);

   double ret_closed = ComputeBasketBarReturn(closed_vals);
   double idx_closed = (m_calc_mode == USDX_MODE_INDEX_100) ?
                       (prev_closed_anchor * MathExp(ret_closed)) :
                       (prev_closed_anchor + ret_closed * 100.0);

   out_index[closed_idx] = idx_closed;
   out_color[closed_idx] = ResolveColorIndex(idx_closed, prev_closed_anchor);

// 2. Advance anchor state to newly closed bar
   for(int s = 0; s < USD_BASKET_SIZE; s++)
      m_prev_bar_closes[s] = closed_vals[s];

   m_anchor_prev_index = idx_closed;
   m_prev_bar_time     = t_closed;
   m_last_bar_time     = t_live;
   m_last_rates_total  = rates_total;

// 3. Evaluate newly opened live bar (live_idx)
   double ret_live = ComputeBasketBarReturn(live_vals);
   double idx_live = (m_calc_mode == USDX_MODE_INDEX_100) ?
                     (m_anchor_prev_index * MathExp(ret_live)) :
                     (m_anchor_prev_index + ret_live * 100.0);

   out_index[live_idx] = idx_live;
   out_color[live_idx] = ResolveColorIndex(idx_live, m_anchor_prev_index);

   return true;
  }

//+------------------------------------------------------------------+
//| True O(1) Intra-Bar Live Tick Update                             |
//+------------------------------------------------------------------+
bool CUSDIndexCalculator::UpdateLiveTickOnly(const ENUM_TIMEFRAMES calc_tf, const int rates_total,
      double &out_index[], double &out_color[])
  {
   int live_idx = rates_total - 1;
   if(live_idx <= m_first_valid + 2)
      return false;

   double live_vals[USD_BASKET_SIZE];
   MqlRates r2[];

   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      int copied = CopyRates(m_symbols[s], calc_tf, 0, 2, r2);
      if(copied < 1)
         return false;

      live_vals[s] = r2[copied - 1].close;
     }

   double ret_live = ComputeBasketBarReturn(live_vals);
   double idx_live = (m_calc_mode == USDX_MODE_INDEX_100) ?
                     (m_anchor_prev_index * MathExp(ret_live)) :
                     (m_anchor_prev_index + ret_live * 100.0);

   out_index[live_idx] = idx_live;
   out_color[live_idx] = ResolveColorIndex(idx_live, m_anchor_prev_index);

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Dispatcher                                      |
//+------------------------------------------------------------------+
bool CUSDIndexCalculator::Calculate(const ENUM_TIMEFRAMES calc_tf,
                                    const int rates_total,
                                    const int prev_calculated,
                                    const datetime &ref_time[],
                                    double &out_index[],
                                    double &out_color[])
  {
   if(rates_total < 10)
      return false;

// Cold Start, history prepend, or multi-bar gap requires full atomic synchronization
   if(!m_is_primed ||
      prev_calculated == 0 ||
      ref_time[0] != m_first_ref_time ||
      rates_total < m_last_rates_total ||
      (rates_total - m_last_rates_total) > 1)
     {
      return RunFullSync(calc_tf, rates_total, ref_time, out_index, out_color);
     }

// Single New Bar Transition
   if(ref_time[rates_total - 1] != m_last_bar_time)
     {
      return UpdateClosedAndLiveBars(calc_tf, rates_total, ref_time, out_index, out_color);
     }

// Intra-Bar Live Tick (Strict O(1))
   return UpdateLiveTickOnly(calc_tf, rates_total, out_index, out_color);
  }

#endif // USD_INDEX_CALCULATOR_MQH
//+------------------------------------------------------------------+
