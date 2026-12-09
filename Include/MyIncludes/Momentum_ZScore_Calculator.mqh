//+------------------------------------------------------------------+
//|                                   Momentum_ZScore_Calculator.mqh |
//|      Quantitative Engine for Standardized Price-Change Velocity  |
//|      VERSION 1.00: 2026 Enterprise Edition - Synthetic HA,       |
//|                    Configurable Mom Step & Zero-Drift Chan O(1)  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef MOMENTUM_ZSCORE_CALCULATOR_MQH
#define MOMENTUM_ZSCORE_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//+==================================================================+
//| CLASS: CMomentumZScoreCalculator                                 |
//+==================================================================+
class CMomentumZScoreCalculator
  {
private:
   int                       m_z_period;
   int                       m_mom_step;
   ENUM_APPLIED_PRICE_HA_ALL m_source_price;

   //--- Embedded Heikin Ashi Engine
   CHeikinAshi_Calculator    m_ha_engine;

   //--- Instance-Scoped Persistent Registers (Chronological)
   double                    m_price[];
   double                    m_delta[];
   double                    m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];

   //--- O(1) Chan Live-Tick Anchor State (for N-1 closed deltas)
   double                    m_closed_mean;
   double                    m_closed_sxx;
   double                    m_inv_n;
   double                    m_chan_factor;
   int                       m_last_rates_total;
   bool                      m_is_primed;

   bool                      PreparePriceSeries(const int rates_total, const int start_index,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);
   double                    ComputeExactWindowZ(const int end_idx) const;
   void                      CacheClosedNMinusOneState(const int closed_end_idx);

public:
                     CMomentumZScoreCalculator(void);
                    ~CMomentumZScoreCalculator(void) {}

   bool                      Init(const int z_period, const int mom_step, const ENUM_APPLIED_PRICE_HA_ALL price_source);

   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &out_z[]);

   int                       GetZPeriod(void)    const { return m_z_period; }
   int                       GetMomStep(void)    const { return m_mom_step; }
   int                       GetWarmupBars(void) const { return m_mom_step + m_z_period - 1; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CMomentumZScoreCalculator::CMomentumZScoreCalculator(void) : m_z_period(50),
   m_mom_step(1),
   m_source_price(PRICE_CLOSE_STD),
   m_closed_mean(0.0),
   m_closed_sxx(0.0),
   m_inv_n(0.02),
   m_chan_factor(49.0 / 50.0),
   m_last_rates_total(0),
   m_is_primed(false)
  {
   ArraySetAsSeries(m_price,    false);
   ArraySetAsSeries(m_delta,    false);
   ArraySetAsSeries(m_ha_open,  false);
   ArraySetAsSeries(m_ha_high,  false);
   ArraySetAsSeries(m_ha_low,   false);
   ArraySetAsSeries(m_ha_close, false);
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CMomentumZScoreCalculator::Init(const int z_period, const int mom_step, const ENUM_APPLIED_PRICE_HA_ALL price_source)
  {
   m_z_period         = MathMax(3, z_period);
   m_mom_step         = MathMax(1, mom_step);
   m_source_price     = price_source;
   m_inv_n            = 1.0 / (double)m_z_period;
   m_chan_factor      = (double)(m_z_period - 1) * m_inv_n;
   m_last_rates_total = 0;
   m_is_primed        = false;
   return true;
  }

//+------------------------------------------------------------------+
//| Single-Pass Price Series Preparation (Standard / Heikin Ashi)    |
//+------------------------------------------------------------------+
bool CMomentumZScoreCalculator::PreparePriceSeries(const int rates_total, const int start_index,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
  {
   bool is_ha = (m_source_price <= PRICE_HA_CLOSE);

   if(is_ha)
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
     }
   else
     {
      for(int i = start_index; i < rates_total; i++)
        {
         switch(m_source_price)
           {
            case PRICE_OPEN_STD:
               m_price[i] = open[i];
               break;
            case PRICE_HIGH_STD:
               m_price[i] = high[i];
               break;
            case PRICE_LOW_STD:
               m_price[i] = low[i];
               break;
            case PRICE_MEDIAN_STD:
               m_price[i] = (high[i] + low[i]) * 0.5;
               break;
            case PRICE_TYPICAL_STD:
               m_price[i] = (high[i] + low[i] + close[i]) * 0.3333333333333333;
               break;
            case PRICE_WEIGHTED_STD:
               m_price[i] = (high[i] + low[i] + 2.0 * close[i]) * 0.25;
               break;
            case PRICE_CLOSE_STD:
            default:
               m_price[i] = close[i];
               break;
           }
        }
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Exact 2-Pass Centered Population Z-Score over Window             |
//+------------------------------------------------------------------+
double CMomentumZScoreCalculator::ComputeExactWindowZ(const int end_idx) const
  {
   int start = end_idx - m_z_period + 1;
   if(start < m_mom_step)
      return EMPTY_VALUE;

   double sum = 0.0;
   for(int j = start; j <= end_idx; j++)
      sum += m_delta[j];

   double mean = sum * m_inv_n;

   double var_sum = 0.0;
   for(int j = start; j <= end_idx; j++)
     {
      double d = m_delta[j] - mean;
      var_sum += d * d;
     }

   double stdev = MathSqrt(var_sum * m_inv_n);
   if(stdev <= 1.0e-12)
      return EMPTY_VALUE;

   return (m_delta[end_idx] - mean) / stdev;
  }

//+------------------------------------------------------------------+
//| Cache Centered Variance State for N-1 Closed Bars (Chan Anchor)  |
//+------------------------------------------------------------------+
void CMomentumZScoreCalculator::CacheClosedNMinusOneState(const int closed_end_idx)
  {
   int n_minus_1 = m_z_period - 1;
   int start     = closed_end_idx - n_minus_1 + 1;
   if(start < m_mom_step)
     {
      m_closed_mean = 0.0;
      m_closed_sxx  = 0.0;
      return;
     }

   double sum = 0.0;
   for(int j = start; j <= closed_end_idx; j++)
      sum += m_delta[j];

   double inv_nm1 = 1.0 / (double)n_minus_1;
   m_closed_mean  = sum * inv_nm1;

   double sxx = 0.0;
   for(int j = start; j <= closed_end_idx; j++)
     {
      double d = m_delta[j] - m_closed_mean;
      sxx += d * d;
     }

   m_closed_sxx = sxx;
  }

//+------------------------------------------------------------------+
//| Main Incremental Calculation (Chan O(1) Live-Tick Pipeline)      |
//+------------------------------------------------------------------+
void CMomentumZScoreCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &out_z[])
  {
   int first_z = GetWarmupBars();
   if(rates_total <= first_z + 2)
      return;

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, 2048);
      ArrayResize(m_delta, rates_total, 2048);
      ArraySetAsSeries(m_price, false);
      ArraySetAsSeries(m_delta, false);
     }

   bool full_recalc = (!m_is_primed ||
                       prev_calculated == 0 ||
                       rates_total < m_last_rates_total ||
                       (rates_total - m_last_rates_total) > 1);

   int start_prep = full_recalc ? 0 : MathMax(0, prev_calculated - 2);

// 1. Prepare Unified Price Series
   if(!PreparePriceSeries(rates_total, start_prep, open, high, low, close))
      return;

// 2. Compute Price Changes (Delta = P[i] - P[i - step])
   if(full_recalc)
     {
      int pre_delta = MathMin(m_mom_step, rates_total);
      for(int i = 0; i < pre_delta; i++)
         m_delta[i] = 0.0;
     }

   int delta_start = MathMax(m_mom_step, start_prep);
   for(int i = delta_start; i < rates_total; i++)
      m_delta[i] = m_price[i] - m_price[i - m_mom_step];

// 3A. Full Cold Start Calculation
   if(full_recalc)
     {
      int clear_limit = MathMin(first_z, rates_total);
      for(int i = 0; i < clear_limit; i++)
         out_z[i] = EMPTY_VALUE;

      for(int i = first_z; i < rates_total; i++)
         out_z[i] = ComputeExactWindowZ(i);

      if(rates_total - 2 >= first_z)
         CacheClosedNMinusOneState(rates_total - 2);

      m_last_rates_total = rates_total;
      m_is_primed        = true;
      return;
     }

// 3B. New Bar Transition (Finalize newly closed bar & re-anchor Chan N-1 state)
   if(rates_total > m_last_rates_total)
     {
      int closed_idx = rates_total - 2;
      if(closed_idx >= first_z)
        {
         out_z[closed_idx] = ComputeExactWindowZ(closed_idx);
         CacheClosedNMinusOneState(closed_idx);
        }
      m_last_rates_total = rates_total;
     }

// 3C. True O(1) Live-Tick Calculation via Chan Identity (Zero Loops, Zero Drift)
   int live_idx = rates_total - 1;
   if(live_idx < first_z)
      return;

   if(live_idx == first_z)
     {
      out_z[live_idx] = ComputeExactWindowZ(live_idx);
      return;
     }

   double d_live  = m_delta[live_idx];
   double diff    = d_live - m_closed_mean;
   double mean_l  = m_closed_mean + diff * m_inv_n;
   double var_sum = m_closed_sxx + m_chan_factor * diff * diff;
   double stdev   = MathSqrt(var_sum * m_inv_n);

   if(stdev <= 1.0e-12)
      out_z[live_idx] = EMPTY_VALUE;
   else
      out_z[live_idx] = (d_live - mean_l) / stdev;
  }

#endif // MOMENTUM_ZSCORE_CALCULATOR_MQH
//+------------------------------------------------------------------+
