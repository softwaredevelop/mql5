//+------------------------------------------------------------------+
//|                               ChaosWeightedRSI_Calculator.mqh   |
//|      Engine for Fractal-Chaos-Weighted Relative Strength Index   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.00" // Multi-Method CFractalEngine v2.00 (Sevcik Canonical/Brownian & Ehlers Box-Counting)
#property description "Mathematical engine for Chaos-Weighted RSI utilizing unified CFractalEngine v2.00."

#ifndef CHAOS_WEIGHTED_RSI_CALCULATOR_MQH
#define CHAOS_WEIGHTED_RSI_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>
#include <MyIncludes\Fractal_Engine.mqh>

//+==================================================================+
//|             CLASS: CChaosWeightedRSI_Calculator                  |
//+==================================================================+
class CChaosWeightedRSI_Calculator
  {
private:
   int                       m_rsi_period;
   int                       m_fdi_period;
   int                       m_eff_fdi_period;
   double                    m_sensitivity;
   ENUM_APPLIED_PRICE_HA_ALL m_source_type;
   ENUM_FDI_METHOD           m_fdi_method;
   double                    m_base_alpha;

   // Embedded Central DSP Engines
   CFractalEngine            m_fractal_engine;
   CHeikinAshi_Calculator    m_ha_engine;

   // Persistent Buffers (Chronological Indexing)
   double                    m_price[];
   double                    m_avg_gain[];
   double                    m_avg_loss[];
   double                    m_wrsi[];
   double                    m_dimen[]; // Used strictly for Ehlers flat-bar prev_d tracking

   // Heikin Ashi Buffers
   double                    m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];

   bool                      PreparePriceSeries(const int rates_total, const int start_index,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);

public:
                     CChaosWeightedRSI_Calculator(void);
                    ~CChaosWeightedRSI_Calculator(void);

   bool                      Init(const int rsi_period, const int fdi_period,
                                  const double sensitivity, const ENUM_APPLIED_PRICE_HA_ALL source,
                                  const ENUM_FDI_METHOD fdi_method = FDI_CANONICAL_SEVCIK);

   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &out_wrsi[], const int history_limit = 0);

   double                    GetWRSI(const int index)        const;
   int                       GetEffectiveFDIPeriod(void)     const { return m_eff_fdi_period; }
   ENUM_FDI_METHOD           GetFDIMethod(void)              const { return m_fdi_method; }
   int                       GetWarmupBars(void)             const { return MathMax(m_rsi_period, m_eff_fdi_period) + 2; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CChaosWeightedRSI_Calculator::CChaosWeightedRSI_Calculator(void) :
   m_rsi_period(14),
   m_fdi_period(20),
   m_eff_fdi_period(20),
   m_sensitivity(1.0),
   m_source_type(PRICE_CLOSE_STD),
   m_fdi_method(FDI_CANONICAL_SEVCIK),
   m_base_alpha(1.0 / 14.0)
  {
   ArraySetAsSeries(m_price,    false);
   ArraySetAsSeries(m_avg_gain, false);
   ArraySetAsSeries(m_avg_loss, false);
   ArraySetAsSeries(m_wrsi,     false);
   ArraySetAsSeries(m_dimen,    false);
   ArraySetAsSeries(m_ha_open,  false);
   ArraySetAsSeries(m_ha_high,  false);
   ArraySetAsSeries(m_ha_low,   false);
   ArraySetAsSeries(m_ha_close, false);
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CChaosWeightedRSI_Calculator::~CChaosWeightedRSI_Calculator(void)
  {
   ArrayFree(m_price);
   ArrayFree(m_avg_gain);
   ArrayFree(m_avg_loss);
   ArrayFree(m_wrsi);
   ArrayFree(m_dimen);
   ArrayFree(m_ha_open);
   ArrayFree(m_ha_high);
   ArrayFree(m_ha_low);
   ArrayFree(m_ha_close);
  }

//+------------------------------------------------------------------+
//| Initialization (100% Backward Compatible 4 or 5 Arguments)       |
//+------------------------------------------------------------------+
bool CChaosWeightedRSI_Calculator::Init(const int rsi_period, const int fdi_period,
                                        const double sensitivity, const ENUM_APPLIED_PRICE_HA_ALL source,
                                        const ENUM_FDI_METHOD fdi_method)
  {
   m_rsi_period  = (rsi_period < 2) ? 2 : rsi_period;
   m_fdi_method  = fdi_method;
   m_sensitivity = (sensitivity <= 0.0) ? 1.0 : sensitivity;
   m_source_type = source;
   m_base_alpha  = 1.0 / (double)m_rsi_period;

   if(!m_fractal_engine.Init(fdi_period, m_fdi_method))
      return false;

   m_fdi_period     = m_fractal_engine.GetPeriod();
   m_eff_fdi_period = m_fractal_engine.GetEffectivePeriod();

   return true;
  }

//+------------------------------------------------------------------+
//| Prepare Price Series (Standard or Single-Pass Heikin Ashi)       |
//+------------------------------------------------------------------+
bool CChaosWeightedRSI_Calculator::PreparePriceSeries(const int rates_total, const int start_index,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
  {
   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, 2048);
      ArraySetAsSeries(m_price, false);
     }

   bool is_ha = (m_source_type <= PRICE_HA_CLOSE);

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
         switch(m_source_type)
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
         switch(m_source_type)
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
//| Main Incremental Calculation Engine                              |
//+------------------------------------------------------------------+
void CChaosWeightedRSI_Calculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &out_wrsi[], const int history_limit)
  {
   int warmup = GetWarmupBars();
   if(rates_total < warmup)
      return;

   if(ArraySize(out_wrsi) != rates_total)
     {
      ArrayResize(out_wrsi, rates_total, 2048);
      ArraySetAsSeries(out_wrsi, false);
     }

   bool is_ehlers = (m_fdi_method == FDI_EHLERS_CLASSIC);
   bool is_ha     = (m_source_type <= PRICE_HA_CLOSE);

// Safe state allocation preserving recursive EMA & Dimension registers
   if(ArraySize(m_avg_gain) != rates_total)
     {
      int old_sz = ArraySize(m_avg_gain);
      ArrayResize(m_avg_gain, rates_total, 2048);
      ArrayResize(m_avg_loss, rates_total, 2048);
      ArrayResize(m_wrsi,     rates_total, 2048);
      ArraySetAsSeries(m_avg_gain, false);
      ArraySetAsSeries(m_avg_loss, false);
      ArraySetAsSeries(m_wrsi,     false);

      if(is_ehlers)
        {
         ArrayResize(m_dimen, rates_total, 2048);
         ArraySetAsSeries(m_dimen, false);
        }

      if(old_sz == 0 || prev_calculated == 0)
        {
         ArrayInitialize(m_avg_gain, EMPTY_VALUE);
         ArrayInitialize(m_avg_loss, EMPTY_VALUE);
         ArrayInitialize(m_wrsi,     EMPTY_VALUE);
         if(is_ehlers)
            ArrayInitialize(m_dimen, EMPTY_VALUE);
        }
      else
        {
         for(int k = old_sz; k < rates_total; k++)
           {
            m_avg_gain[k] = EMPTY_VALUE;
            m_avg_loss[k] = EMPTY_VALUE;
            m_wrsi[k]     = EMPTY_VALUE;
            if(is_ehlers)
               m_dimen[k] = EMPTY_VALUE;
           }
        }
     }

   int start_prep = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   if(!PreparePriceSeries(rates_total, start_prep, open, high, low, close))
      return;

   int start        = (prev_calculated > 0) ? (prev_calculated - 1) : 1;
   int actual_start = 1;

   if(history_limit > 0 && prev_calculated == 0)
     {
      int limit_start = rates_total - history_limit;
      if(limit_start > start)
        {
         start        = limit_start;
         actual_start = limit_start;
        }
     }

   if(prev_calculated == 0)
     {
      for(int i = 0; i < start; i++)
        {
         out_wrsi[i]   = EMPTY_VALUE;
         m_avg_gain[i] = EMPTY_VALUE;
         m_avg_loss[i] = EMPTY_VALUE;
         m_wrsi[i]     = EMPTY_VALUE;
         if(is_ehlers)
            m_dimen[i] = EMPTY_VALUE;
        }
     }

   for(int i = start; i < rates_total; i++)
     {
      // 1. Evaluate Normalized Chaos Ratio via Central Fractal Engine v2.00
      double chaos;
      if(is_ehlers)
        {
         double prev_d = (i > 0 && m_dimen[i - 1] != EMPTY_VALUE) ? m_dimen[i - 1] : 1.0;
         double dimen  = is_ha ?
                         m_fractal_engine.CalculateFDIPointHL(i, m_eff_fdi_period, m_ha_high, m_ha_low, prev_d) :
                         m_fractal_engine.CalculateFDIPointHL(i, m_eff_fdi_period, high, low, prev_d);
         m_dimen[i] = dimen;
         chaos      = MathMax(0.0, MathMin(1.0, dimen - 1.0));
        }
      else
        {
         chaos = m_fractal_engine.CalculateChaosPoint(i, m_eff_fdi_period, m_price);
        }

      double one_minus_chaos = 1.0 - chaos;

      // 2. ALU-pruned adaptive smoothing modulation
      double mod;
      if(m_sensitivity == 1.0)
         mod = one_minus_chaos;
      else
         if(m_sensitivity == 2.0)
            mod = one_minus_chaos * one_minus_chaos;
         else
            mod = (one_minus_chaos > 1.0e-12) ? MathPow(one_minus_chaos, m_sensitivity) : 0.0;

      double adjusted_alpha = m_base_alpha * mod;
      adjusted_alpha = MathMax(0.001, MathMin(1.0, adjusted_alpha));

      double change = m_price[i] - m_price[i - 1];
      double gain   = (change > 0.0) ? change : 0.0;
      double loss   = (change < 0.0) ? -change : 0.0;

      if(i == actual_start || m_avg_gain[i - 1] == EMPTY_VALUE || m_avg_loss[i - 1] == EMPTY_VALUE)
        {
         m_avg_gain[i] = gain;
         m_avg_loss[i] = loss;
        }
      else
        {
         m_avg_gain[i] = m_avg_gain[i - 1] + adjusted_alpha * (gain - m_avg_gain[i - 1]);
         m_avg_loss[i] = m_avg_loss[i - 1] + adjusted_alpha * (loss - m_avg_loss[i - 1]);
        }

      // 3. Algebraic zero-division reduction: (100 * AvgGain) / (AvgGain + AvgLoss)
      double sum_gl = m_avg_gain[i] + m_avg_loss[i];
      double wrsi   = (sum_gl > 1.0e-12) ? ((100.0 * m_avg_gain[i]) / sum_gl) : 50.0;

      out_wrsi[i] = wrsi;
      m_wrsi[i]   = wrsi;
     }
  }

//+------------------------------------------------------------------+
//| Accessor                                                         |
//+------------------------------------------------------------------+
double CChaosWeightedRSI_Calculator::GetWRSI(const int index) const
  {
   if(index >= 0 && index < ArraySize(m_wrsi))
      return m_wrsi[index];
   return EMPTY_VALUE;
  }

#endif // CHAOS_WEIGHTED_RSI_CALCULATOR_MQH
//+------------------------------------------------------------------+