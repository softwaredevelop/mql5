//+------------------------------------------------------------------+
//|                                   Autocorrelation_Calculator.mqh |
//|      Engine for Lag-L Serial Correlation (Default: Lag-1).       |
//|      VERSION 3.00: 100% Backward Compatible + Synthetic HA,      |
//|                    Configurable Lag & Zero-Drift Chan O(1) Tick  |
//|                                        Copyright 2026, xxxxxxxx  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "3.00"

#ifndef AUTOCORRELATION_CALCULATOR_MQH
#define AUTOCORRELATION_CALCULATOR_MQH

#include <MyIncludes\MathStatistics_Calculator.mqh>
#include <MyIncludes\HeikinAshi_Tools.mqh>

//+==================================================================+
//| CLASS: CAutocorrelationCalculator                                |
//+==================================================================+
class CAutocorrelationCalculator
  {
protected:
   int                       m_period;
   int                       m_lag;
   ENUM_APPLIED_PRICE_HA_ALL m_source_price;
   CMathStatisticsCalculator m_stats;
   CHeikinAshi_Calculator    m_ha_engine;

   //--- Persistent Instance-Scoped Buffers
   double                    m_price[];
   double                    m_returns[];
   double                    m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];

   //--- O(1) Chan Live-Tick Anchor State (for N-1 closed return pairs)
   double                    m_closed_mean_x;
   double                    m_closed_mean_y;
   double                    m_closed_sxx;
   double                    m_closed_sxy;
   double                    m_closed_syy;
   double                    m_inv_n;
   double                    m_chan_factor;
   int                       m_last_rates_total;
   ENUM_APPLIED_PRICE_HA_ALL m_last_price_used;
   bool                      m_is_primed;

   //--- Legacy Virtual Signature Preserved 100% for Subclass Compatibility
   virtual bool              PreparePriceSeries(int rates_total, int start_index, ENUM_APPLIED_PRICE price_type,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);
   bool                      PreparePriceSeriesHA(const int rates_total, const int start_index,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);
   void                      PrepareReturns(int rates_total, int start_index);

   double                    ComputeExactWindowAC(const int end_idx) const;
   void                      CacheClosedNMinusOneState(const int closed_end_idx);

public:
                     CAutocorrelationCalculator(void);
   virtual                  ~CAutocorrelationCalculator(void) {}

   //--- Legacy Compatible 1-Param Init (Defaults: Lag = 1, PRICE_CLOSE_STD)
   bool                      Init(int period)
     {
      return Init(period, 1, PRICE_CLOSE_STD);
     }

   //--- Modern 3-Param Pro Init (Configurable Lag & Standard/HA Price Source)
   bool                      Init(const int period, const int lag, const ENUM_APPLIED_PRICE_HA_ALL price_source);

   //--- Modern Unified Calculate Method (Uses configured m_source_price)
   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &out_ac[]);

   //--- Legacy Compatible Signature (With explicit price_type parameter)
   void                      Calculate(int rates_total, int prev_calculated, ENUM_APPLIED_PRICE price_type,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &out_ac[]);

   int                       GetPeriod(void)       const { return m_period; }
   int                       GetLag(void)          const { return m_lag; }
   int                       GetWarmupBars(void)   const { return m_period + m_lag; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CAutocorrelationCalculator::CAutocorrelationCalculator(void) : m_period(20),
   m_lag(1),
   m_source_price(PRICE_CLOSE_STD),
   m_closed_mean_x(0.0),
   m_closed_mean_y(0.0),
   m_closed_sxx(0.0),
   m_closed_sxy(0.0),
   m_closed_syy(0.0),
   m_inv_n(0.05),
   m_chan_factor(19.0 / 20.0),
   m_last_rates_total(0),
   m_last_price_used(PRICE_CLOSE_STD),
   m_is_primed(false)
  {
   ArraySetAsSeries(m_price,    false);
   ArraySetAsSeries(m_returns,  false);
   ArraySetAsSeries(m_ha_open,  false);
   ArraySetAsSeries(m_ha_high,  false);
   ArraySetAsSeries(m_ha_low,   false);
   ArraySetAsSeries(m_ha_close, false);
  }

//+------------------------------------------------------------------+
//| Modern 3-Parameter Initialization                                |
//+------------------------------------------------------------------+
bool CAutocorrelationCalculator::Init(const int period, const int lag, const ENUM_APPLIED_PRICE_HA_ALL price_source)
  {
   m_period           = MathMax(5, period);
   m_lag              = MathMax(1, lag);
   m_source_price     = price_source;
   m_inv_n            = 1.0 / (double)m_period;
   m_chan_factor      = (double)(m_period - 1) * m_inv_n;
   m_last_rates_total = 0;
   m_is_primed        = false;
   return true;
  }

//+------------------------------------------------------------------+
//| Numerically Stable 2-Pass Centered Autocorrelation               |
//+------------------------------------------------------------------+
double CAutocorrelationCalculator::ComputeExactWindowAC(const int end_idx) const
  {
   int start = end_idx - m_period + 1;
   if(start - m_lag < 1)
      return EMPTY_VALUE;

   double sum_x = 0.0;
   double sum_y = 0.0;
   for(int idx = start; idx <= end_idx; idx++)
     {
      sum_x += m_returns[idx];
      sum_y += m_returns[idx - m_lag];
     }

   double mean_x = sum_x * m_inv_n;
   double mean_y = sum_y * m_inv_n;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int idx = start; idx <= end_idx; idx++)
     {
      double dx = m_returns[idx]         - mean_x;
      double dy = m_returns[idx - m_lag] - mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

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
//| Cache Centered Moments for N-1 Closed Bars (Chan Anchor)         |
//+------------------------------------------------------------------+
void CAutocorrelationCalculator::CacheClosedNMinusOneState(const int closed_end_idx)
  {
   int n_minus_1 = m_period - 1;
   int start     = closed_end_idx - n_minus_1 + 1;
   if(start - m_lag < 1)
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
   for(int idx = start; idx <= closed_end_idx; idx++)
     {
      sx += m_returns[idx];
      sy += m_returns[idx - m_lag];
     }

   double inv_nm1 = 1.0 / (double)n_minus_1;
   m_closed_mean_x = sx * inv_nm1;
   m_closed_mean_y = sy * inv_nm1;

   double sxx = 0.0;
   double sxy = 0.0;
   double syy = 0.0;
   for(int idx = start; idx <= closed_end_idx; idx++)
     {
      double dx = m_returns[idx]         - m_closed_mean_x;
      double dy = m_returns[idx - m_lag] - m_closed_mean_y;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   m_closed_sxx = sxx;
   m_closed_sxy = sxy;
   m_closed_syy = syy;
  }

//+------------------------------------------------------------------+
//| Legacy Compatible Calculate Overload (Explicit price_type)       |
//+------------------------------------------------------------------+
void CAutocorrelationCalculator::Calculate(int rates_total, int prev_calculated, ENUM_APPLIED_PRICE price_type,
      const double &open[], const double &high[], const double &low[], const double &close[],
      double &out_ac[])
  {
   if(m_source_price >= PRICE_CLOSE_STD)
      m_source_price = (ENUM_APPLIED_PRICE_HA_ALL)price_type;

   Calculate(rates_total, prev_calculated, open, high, low, close, out_ac);
  }

//+------------------------------------------------------------------+
//| Modern Unified Calculation (Chan O(1) Live-Tick Pipeline)        |
//+------------------------------------------------------------------+
void CAutocorrelationCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &out_ac[])
  {
   int first_ac = m_period + m_lag;
   if(rates_total <= first_ac + 1)
      return;

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price,   rates_total, 2048);
      ArrayResize(m_returns, rates_total, 2048);
      ArraySetAsSeries(m_price,   false);
      ArraySetAsSeries(m_returns, false);
     }

   bool full_recalc = (!m_is_primed ||
                       prev_calculated == 0 ||
                       m_last_price_used != m_source_price ||
                       rates_total < m_last_rates_total ||
                       (rates_total - m_last_rates_total) > 1);

   int start_prep = full_recalc ? 0 : (prev_calculated - 1);
   if(start_prep > rates_total - 2 && !full_recalc)
      start_prep = rates_total - 1;

// 1. Prepare Price Series (Single-Pass Standard or Synthetic Heikin Ashi)
   if(m_source_price <= PRICE_HA_CLOSE)
     {
      if(!PreparePriceSeriesHA(rates_total, start_prep, open, high, low, close))
         return;
     }
   else
     {
      if(!PreparePriceSeries(rates_total, start_prep, (ENUM_APPLIED_PRICE)m_source_price, open, high, low, close))
         return;
     }

// 2. Prepare Log Returns Safely (NaN-proof)
   PrepareReturns(rates_total, start_prep);

// 3A. Full Calculation (Cold Start / History Shift)
   if(full_recalc)
     {
      int clear_limit = MathMin(first_ac, rates_total);
      for(int i = 0; i < clear_limit; i++)
         out_ac[i] = EMPTY_VALUE;

      for(int i = first_ac; i < rates_total; i++)
         out_ac[i] = ComputeExactWindowAC(i);

      if(rates_total - 2 >= first_ac)
         CacheClosedNMinusOneState(rates_total - 2);

      m_last_rates_total = rates_total;
      m_last_price_used  = m_source_price;
      m_is_primed        = true;
      return;
     }

// 3B. New Bar Transition (Finalize newly closed bar & re-anchor Chan N-1 state)
   if(rates_total > m_last_rates_total)
     {
      int closed_idx = rates_total - 2;
      if(closed_idx >= first_ac)
        {
         out_ac[closed_idx] = ComputeExactWindowAC(closed_idx);
         CacheClosedNMinusOneState(closed_idx);
        }
      m_last_rates_total = rates_total;
     }

// 3C. True O(1) Live Bar Calculation via Chan Identity (Zero Loops, Zero Heap Churn)
   int live_idx = rates_total - 1;
   if(live_idx < first_ac)
      return;

   if(live_idx == first_ac)
     {
      out_ac[live_idx] = ComputeExactWindowAC(live_idx);
      return;
     }

   double x_live = m_returns[live_idx];
   double y_live = m_returns[live_idx - m_lag];

   double dx  = x_live - m_closed_mean_x;
   double dy  = y_live - m_closed_mean_y;
   double sxx = m_closed_sxx + m_chan_factor * dx * dx;
   double sxy = m_closed_sxy + m_chan_factor * dx * dy;
   double syy = m_closed_syy + m_chan_factor * dy * dy;

   if(sxx <= 1.0e-16 || syy <= 1.0e-16)
     {
      out_ac[live_idx] = EMPTY_VALUE;
      return;
     }

   double denom = MathSqrt(sxx * syy);
   if(denom <= 1.0e-16)
     {
      out_ac[live_idx] = EMPTY_VALUE;
      return;
     }

   double r = sxy / denom;
   if(r > 1.0)
      r = 1.0;
   else
      if(r < -1.0)
         r = -1.0;

   out_ac[live_idx] = r;
  }

//+------------------------------------------------------------------+
//| Prepare Standard Price Series (Preserved Virtual Signature)      |
//+------------------------------------------------------------------+
bool CAutocorrelationCalculator::PreparePriceSeries(int rates_total, int start_index, ENUM_APPLIED_PRICE price_type,
      const double &open[], const double &high[], const double &low[], const double &close[])
  {
   for(int i = start_index; i < rates_total; i++)
     {
      switch(price_type)
        {
         case PRICE_CLOSE:
            m_price[i] = close[i];
            break;
         case PRICE_OPEN:
            m_price[i] = open[i];
            break;
         case PRICE_HIGH:
            m_price[i] = high[i];
            break;
         case PRICE_LOW:
            m_price[i] = low[i];
            break;
         case PRICE_MEDIAN:
            m_price[i] = (high[i] + low[i]) * 0.5;
            break;
         case PRICE_TYPICAL:
            m_price[i] = (high[i] + low[i] + close[i]) * 0.3333333333333333;
            break;
         case PRICE_WEIGHTED:
            m_price[i] = (high[i] + low[i] + 2.0 * close[i]) * 0.25;
            break;
         default:
            m_price[i] = close[i];
            break;
        }
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Prepare Synthetic Heikin Ashi Price Series (Single-Pass)         |
//+------------------------------------------------------------------+
bool CAutocorrelationCalculator::PreparePriceSeriesHA(const int rates_total, const int start_index,
      const double &open[], const double &high[], const double &low[], const double &close[])
  {
   if(ArraySize(m_ha_open) != rates_total)
     {
      ArrayResize(m_ha_open,  rates_total, 2048);
      ArrayResize(m_ha_high,  rates_total, 2048);
      ArrayResize(m_ha_low,   rates_total, 2048);
      ArrayResize(m_ha_close, rates_total, 2048);

      ArraySetAsSeries(m_ha_open,  false);
      ArraySetAsSeries(m_ha_high,  false);
      ArraySetAsSeries(m_ha_low,   false);
      ArraySetAsSeries(m_ha_close, false);
     }

   m_ha_engine.Calculate(rates_total, start_index, open, high, low, close,
                         m_ha_open, m_ha_high, m_ha_low, m_ha_close);

   for(int i = start_index; i < rates_total; i++)
     {
      switch(m_source_price)
        {
         case PRICE_HA_OPEN:
            m_price[i] = m_ha_open[i];
            break;
         case PRICE_HA_HIGH:
            m_price[i] = m_ha_high[i];
            break;
         case PRICE_HA_LOW:
            m_price[i] = m_ha_low[i];
            break;
         case PRICE_HA_MEDIAN:
            m_price[i] = (m_ha_high[i] + m_ha_low[i]) * 0.5;
            break;
         case PRICE_HA_TYPICAL:
            m_price[i] = (m_ha_high[i] + m_ha_low[i] + m_ha_close[i]) * 0.3333333333333333;
            break;
         case PRICE_HA_WEIGHTED:
            m_price[i] = (m_ha_high[i] + m_ha_low[i] + 2.0 * m_ha_close[i]) * 0.25;
            break;
         case PRICE_HA_CLOSE:
         default:
            m_price[i] = m_ha_close[i];
            break;
        }
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Prepare Log Returns Safely (Protected against <= 0 / NaN)        |
//+------------------------------------------------------------------+
void CAutocorrelationCalculator::PrepareReturns(int rates_total, int start_index)
  {
   int i = (start_index < 1) ? 1 : start_index;
   if(start_index == 0)
      m_returns[0] = 0.0;

   for(; i < rates_total; i++)
     {
      if(m_price[i] > 1.0e-12 && m_price[i - 1] > 1.0e-12)
         m_returns[i] = MathLog(m_price[i] / m_price[i - 1]);
      else
         m_returns[i] = 0.0;
     }
  }

#endif // AUTOCORRELATION_CALCULATOR_MQH
//+------------------------------------------------------------------+
