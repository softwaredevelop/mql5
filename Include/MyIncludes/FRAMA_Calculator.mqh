//+------------------------------------------------------------------+
//|                                              FRAMA_Calculator.mqh|
//|        Fractal Adaptive Moving Average (Central Fractal Engine)  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.00" // Refactored to Delegate All Fractal Geometry to Central CFractalEngine v2.00
#property description "Calculation engine for FRAMA powered by centralized CFractalEngine (Ehlers & Sevcik)."

#ifndef FRAMA_CALCULATOR_MQH
#define FRAMA_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>
#include <MyIncludes\Fractal_Engine.mqh>

//--- FRAMA Calculation Mode Enumeration
#ifndef ENUM_FRAMA_CALC_MODE_DEFINED
#define ENUM_FRAMA_CALC_MODE_DEFINED
enum ENUM_FRAMA_CALC_MODE
  {
   FRAMA_EHLERS_CLASSIC,    // John Ehlers Classic (High/Low Dual-Segment Box Ratio)
   FRAMA_SEVCIK_BROWNIAN,   // Sevcik Fractal Engine (Normalized Brownian, D=1.50 Baseline)
   FRAMA_SEVCIK_CANONICAL   // Sevcik Fractal Engine (Canonical 1998, Matches Chaos* Suite)
  };
#endif

//+==================================================================+
//| CLASS 1: CFRAMACalculator (Standard OHLC & Array Engine)         |
//+==================================================================+
class CFRAMACalculator
  {
protected:
   int                  m_period;
   int                  m_eff_period;
   ENUM_FRAMA_CALC_MODE m_calc_mode;

   // Embedded Central Fractal Engine
   CFractalEngine       m_fractal_engine;

   // Persistent Working & State Buffers (Chronological Indexing)
   double               m_price[];
   double               m_high[];
   double               m_low[];
   double               m_frama[];
   double               m_dimen[];
   double               m_alpha[];

   virtual void      PrepareData(const int rates_total, const int start_index, const ENUM_APPLIED_PRICE price_type,
                                 const double &open[], const double &high[], const double &low[], const double &close[]);

   void              RunCoreLoop(const int rates_total, const int prev_calculated, const int src_start_index,
                                 const bool use_price_for_hl, double &frama_out[], double &dimen_out[], double &alpha_out[],
                                 const bool write_diag);

public:
                     CFRAMACalculator(void);
   virtual          ~CFRAMACalculator(void);

   bool              Init(const int period, const ENUM_FRAMA_CALC_MODE calc_mode = FRAMA_EHLERS_CLASSIC);

   //--- Standard OHLC Calculation (FRAMA Only)
   void              Calculate(const int rates_total, const int prev_calculated, const ENUM_APPLIED_PRICE price_type,
                               const double &open[], const double &high[], const double &low[], const double &close[],
                               double &frama_out[]);

   //--- Extended OHLC Calculation (FRAMA + Fractal Dimension D + Adaptive Alpha)
   void              Calculate(const int rates_total, const int prev_calculated, const ENUM_APPLIED_PRICE price_type,
                               const double &open[], const double &high[], const double &low[], const double &close[],
                               double &frama_out[], double &dimen_out[], double &alpha_out[]);

   //--- Array Calculation (Prepares MovingAverage_Engine Integration)
   void              CalculateOnArray(const int rates_total, const int prev_calculated, const double &src_buffer[],
                                      double &frama_out[], const int src_start_index = 0);

   int               GetPeriod(void)          const { return m_period; }
   int               GetEffectivePeriod(void) const { return m_eff_period; }
   int               GetWarmupBars(void)      const { return m_eff_period - 1; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CFRAMACalculator::CFRAMACalculator(void) :
   m_period(16),
   m_eff_period(16),
   m_calc_mode(FRAMA_EHLERS_CLASSIC)
  {
   ArraySetAsSeries(m_price, false);
   ArraySetAsSeries(m_high,  false);
   ArraySetAsSeries(m_low,   false);
   ArraySetAsSeries(m_frama, false);
   ArraySetAsSeries(m_dimen, false);
   ArraySetAsSeries(m_alpha, false);
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CFRAMACalculator::~CFRAMACalculator(void)
  {
   ArrayFree(m_price);
   ArrayFree(m_high);
   ArrayFree(m_low);
   ArrayFree(m_frama);
   ArrayFree(m_dimen);
   ArrayFree(m_alpha);
  }

//+------------------------------------------------------------------+
//| Initialization (Delegates All Geometry to CFractalEngine)        |
//+------------------------------------------------------------------+
bool CFRAMACalculator::Init(const int period, const ENUM_FRAMA_CALC_MODE calc_mode)
  {
   m_calc_mode = calc_mode;

   ENUM_FDI_METHOD fdi_method;
   switch(m_calc_mode)
     {
      case FRAMA_SEVCIK_BROWNIAN:
         fdi_method = FDI_NORMALIZED_BROWNIAN;
         break;
      case FRAMA_SEVCIK_CANONICAL:
         fdi_method = FDI_CANONICAL_SEVCIK;
         break;
      case FRAMA_EHLERS_CLASSIC:
      default:
         fdi_method = FDI_EHLERS_CLASSIC;
         break;
     }

   if(!m_fractal_engine.Init(period, fdi_method))
      return false;

   m_period     = m_fractal_engine.GetPeriod();
   m_eff_period = m_fractal_engine.GetEffectivePeriod();

   return true;
  }

//+------------------------------------------------------------------+
//| Prepare Data (Standard OHLC - ALU Multiplication Optimized)      |
//+------------------------------------------------------------------+
void CFRAMACalculator::PrepareData(const int rates_total, const int start_index, const ENUM_APPLIED_PRICE price_type,
                                   const double &open[], const double &high[], const double &low[], const double &close[])
  {
   bool need_hl = (m_calc_mode == FRAMA_EHLERS_CLASSIC);

   for(int i = start_index; i < rates_total; i++)
     {
      if(need_hl)
        {
         m_high[i] = high[i];
         m_low[i]  = low[i];
        }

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
  }

//+------------------------------------------------------------------+
//| Core Incremental FRAMA Filter Kernel                             |
//+------------------------------------------------------------------+
void CFRAMACalculator::RunCoreLoop(const int rates_total, const int prev_calculated, const int src_start_index,
                                   const bool use_price_for_hl, double &frama_out[], double &dimen_out[], double &alpha_out[],
                                   const bool write_diag)
  {
   if(ArraySize(m_frama) != rates_total)
     {
      int old_sz = ArraySize(m_frama);
      ArrayResize(m_frama, rates_total, 2048);
      ArrayResize(m_dimen, rates_total, 2048);
      ArrayResize(m_alpha, rates_total, 2048);
      ArraySetAsSeries(m_frama, false);
      ArraySetAsSeries(m_dimen, false);
      ArraySetAsSeries(m_alpha, false);

      if(old_sz == 0 || prev_calculated == 0)
        {
         ArrayInitialize(m_frama, EMPTY_VALUE);
         ArrayInitialize(m_dimen, EMPTY_VALUE);
         ArrayInitialize(m_alpha, EMPTY_VALUE);
        }
      else
        {
         for(int k = old_sz; k < rates_total; k++)
           {
            m_frama[k] = EMPTY_VALUE;
            m_dimen[k] = EMPTY_VALUE;
            m_alpha[k] = EMPTY_VALUE;
           }
        }
     }

   int start       = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   int first_valid = src_start_index + m_eff_period - 1;

   if(prev_calculated == 0)
     {
      int pre_limit = MathMin(first_valid, rates_total);
      for(int i = 0; i < pre_limit; i++)
        {
         m_frama[i]   = (i >= src_start_index && m_price[i] != EMPTY_VALUE) ? m_price[i] : EMPTY_VALUE;
         m_dimen[i]   = EMPTY_VALUE;
         m_alpha[i]   = EMPTY_VALUE;
         frama_out[i] = EMPTY_VALUE;
         if(write_diag)
           {
            dimen_out[i] = EMPTY_VALUE;
            alpha_out[i] = EMPTY_VALUE;
           }
        }
      start = pre_limit;
     }
   else
     {
      if(start < src_start_index)
         start = src_start_index;
     }

   for(int i = start; i < rates_total; i++)
     {
      double p_val = m_price[i];
      if(p_val == EMPTY_VALUE)
        {
         m_frama[i]   = EMPTY_VALUE;
         m_dimen[i]   = EMPTY_VALUE;
         m_alpha[i]   = EMPTY_VALUE;
         frama_out[i] = EMPTY_VALUE;
         if(write_diag)
           {
            dimen_out[i] = EMPTY_VALUE;
            alpha_out[i] = EMPTY_VALUE;
           }
         continue;
        }

      if(i < first_valid)
        {
         m_frama[i]   = p_val;
         m_dimen[i]   = EMPTY_VALUE;
         m_alpha[i]   = EMPTY_VALUE;
         frama_out[i] = EMPTY_VALUE;
         if(write_diag)
           {
            dimen_out[i] = EMPTY_VALUE;
            alpha_out[i] = EMPTY_VALUE;
           }
         continue;
        }

      // 1. Evaluate Fractal Dimension D in [1.0, 2.0] via Central Engine
      double prev_d = (i > 0 && m_dimen[i - 1] != EMPTY_VALUE) ? m_dimen[i - 1] : 1.0;
      double dimen;

      if(m_calc_mode == FRAMA_EHLERS_CLASSIC && !use_price_for_hl)
         dimen = m_fractal_engine.CalculateFDIPointHL(i, m_eff_period, m_high, m_low, prev_d);
      else
         dimen = m_fractal_engine.CalculateFDIPoint(i, m_eff_period, m_price, prev_d);

      dimen = MathMax(1.0, MathMin(2.0, dimen));

      // 2. Compute Ehlers Exponential Alpha Modulation: exp(-4.6 * (D - 1.0)) in [0.01, 1.0]
      double alpha = MathExp(-4.6 * (dimen - 1.0));
      alpha = MathMax(0.01, MathMin(1.0, alpha));

      // 3. Apply Adaptive Exponential Filter
      double prev_filt = (i > 0 && m_frama[i - 1] != EMPTY_VALUE) ? m_frama[i - 1] : p_val;
      double filt = alpha * p_val + (1.0 - alpha) * prev_filt;

      m_dimen[i]   = dimen;
      m_alpha[i]   = alpha;
      m_frama[i]   = filt;
      frama_out[i] = filt;

      if(write_diag)
        {
         dimen_out[i] = dimen;
         alpha_out[i] = alpha;
        }
     }
  }

//+------------------------------------------------------------------+
//| Standard OHLC Calculation (FRAMA Output Only)                    |
//+------------------------------------------------------------------+
void CFRAMACalculator::Calculate(const int rates_total, const int prev_calculated, const ENUM_APPLIED_PRICE price_type,
                                 const double &open[], const double &high[], const double &low[], const double &close[],
                                 double &frama_out[])
  {
   if(rates_total < m_eff_period)
      return;

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, 2048);
      ArraySetAsSeries(m_price, false);
      if(m_calc_mode == FRAMA_EHLERS_CLASSIC)
        {
         ArrayResize(m_high, rates_total, 2048);
         ArrayResize(m_low,  rates_total, 2048);
         ArraySetAsSeries(m_high, false);
         ArraySetAsSeries(m_low,  false);
        }
     }

   PrepareData(rates_total, start_index, price_type, open, high, low, close);

   double dummy_d[], dummy_a[];
   RunCoreLoop(rates_total, prev_calculated, 0, false, frama_out, dummy_d, dummy_a, false);
  }

//+------------------------------------------------------------------+
//| Extended OHLC Calculation (FRAMA + Dimen D + Adaptive Alpha)     |
//+------------------------------------------------------------------+
void CFRAMACalculator::Calculate(const int rates_total, const int prev_calculated, const ENUM_APPLIED_PRICE price_type,
                                 const double &open[], const double &high[], const double &low[], const double &close[],
                                 double &frama_out[], double &dimen_out[], double &alpha_out[])
  {
   if(rates_total < m_eff_period)
      return;

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, 2048);
      ArraySetAsSeries(m_price, false);
      if(m_calc_mode == FRAMA_EHLERS_CLASSIC)
        {
         ArrayResize(m_high, rates_total, 2048);
         ArrayResize(m_low,  rates_total, 2048);
         ArraySetAsSeries(m_high, false);
         ArraySetAsSeries(m_low,  false);
        }
     }

   PrepareData(rates_total, start_index, price_type, open, high, low, close);
   RunCoreLoop(rates_total, prev_calculated, 0, false, frama_out, dimen_out, alpha_out, true);
  }

//+------------------------------------------------------------------+
//| Array Calculation (For Signal Lines / MovingAverage_Engine)      |
//+------------------------------------------------------------------+
void CFRAMACalculator::CalculateOnArray(const int rates_total, const int prev_calculated, const double &src_buffer[],
                                        double &frama_out[], const int src_start_index)
  {
   if(rates_total < src_start_index + m_eff_period)
      return;

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, 2048);
      ArraySetAsSeries(m_price, false);
     }

   int copy_start = MathMax(start_index, src_start_index);
   if(prev_calculated == 0)
     {
      for(int i = 0; i < MathMin(src_start_index, rates_total); i++)
         m_price[i] = EMPTY_VALUE;
     }

   for(int i = copy_start; i < rates_total; i++)
      m_price[i] = src_buffer[i];

   double dummy_d[], dummy_a[];
   RunCoreLoop(rates_total, prev_calculated, src_start_index, true, frama_out, dummy_d, dummy_a, false);
  }

//+==================================================================+
//| CLASS 2: CFRAMACalculator_HA (Single-Pass Heikin Ashi Engine)    |
//+==================================================================+
class CFRAMACalculator_HA : public CFRAMACalculator
  {
private:
   CHeikinAshi_Calculator m_ha_calculator;
   double                 m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];

protected:
   virtual void      PrepareData(const int rates_total, const int start_index, const ENUM_APPLIED_PRICE price_type,
                                 const double &open[], const double &high[], const double &low[], const double &close[]) override;

public:
                     CFRAMACalculator_HA(void)
     {
      ArraySetAsSeries(m_ha_open,  false);
      ArraySetAsSeries(m_ha_high,  false);
      ArraySetAsSeries(m_ha_low,   false);
      ArraySetAsSeries(m_ha_close, false);
     }
  };

//+------------------------------------------------------------------+
//| Prepare Data (Heikin Ashi - Single Pass OHLC & Applied Price)    |
//+------------------------------------------------------------------+
void CFRAMACalculator_HA::PrepareData(const int rates_total, const int start_index, const ENUM_APPLIED_PRICE price_type,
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

   m_ha_calculator.Calculate(rates_total, start_index, open, high, low, close,
                             m_ha_open, m_ha_high, m_ha_low, m_ha_close);

   bool need_hl = (m_calc_mode == FRAMA_EHLERS_CLASSIC);

   for(int i = start_index; i < rates_total; i++)
     {
      if(need_hl)
        {
         m_high[i] = m_ha_high[i];
         m_low[i]  = m_ha_low[i];
        }

      switch(price_type)
        {
         case PRICE_CLOSE:
            m_price[i] = m_ha_close[i];
            break;
         case PRICE_OPEN:
            m_price[i] = m_ha_open[i];
            break;
         case PRICE_HIGH:
            m_price[i] = m_ha_high[i];
            break;
         case PRICE_LOW:
            m_price[i] = m_ha_low[i];
            break;
         case PRICE_MEDIAN:
            m_price[i] = (m_ha_high[i] + m_ha_low[i]) * 0.5;
            break;
         case PRICE_TYPICAL:
            m_price[i] = (m_ha_high[i] + m_ha_low[i] + m_ha_close[i]) * 0.3333333333333333;
            break;
         case PRICE_WEIGHTED:
            m_price[i] = (m_ha_high[i] + m_ha_low[i] + 2.0 * m_ha_close[i]) * 0.25;
            break;
         default:
            m_price[i] = m_ha_close[i];
            break;
        }
     }
  }

#endif // FRAMA_CALCULATOR_MQH
//+------------------------------------------------------------------+