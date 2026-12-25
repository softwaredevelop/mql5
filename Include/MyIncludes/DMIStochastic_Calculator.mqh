//+------------------------------------------------------------------+
//|                                     DMIStochastic_Calculator.mqh |
//|      Engine for Barbara Star's DMI Stochastic Oscillator         |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.40" // State-Safe 2048 Resize, Exact GetDrawBegin Sync (HMA/TEMA Safe) & EMPTY_VALUE Guards
#property description "High-performance calculation engine for DMI Stochastic Oscillator."

#ifndef DMISTOCHASTIC_CALCULATOR_MQH
#define DMISTOCHASTIC_CALCULATOR_MQH

#include <MyIncludes\DMI_Engine.mqh>
#include <MyIncludes\MovingAverage_Engine.mqh>

#ifndef ENUM_DMISTOCH_DEFINITIONS_DEFINED
#define ENUM_DMISTOCH_DEFINITIONS_DEFINED
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE { CANDLE_STANDARD, CANDLE_HEIKIN_ASHI };
#endif
enum ENUM_DMI_OSC_TYPE  { OSC_PDI_MINUS_NDI, OSC_NDI_MINUS_PDI };
#endif

//+==================================================================+
//|           CLASS: CDMIStochasticCalculator                        |
//+==================================================================+
class CDMIStochasticCalculator
  {
protected:
   CDMIEngine               *m_dmi_engine;
   CMovingAverageCalculator  m_slow_k_engine;
   CMovingAverageCalculator  m_smooth_d_engine;

   int                       m_dmi_period;
   int                       m_fast_k_period;
   int                       m_slow_k_period;
   int                       m_smooth_period;
   ENUM_DMI_OSC_TYPE         m_osc_type;

   //--- Persistent State Buffers (Chronological, Zero Heap Churn on Live Ticks)
   double                    m_pDI[], m_nDI[];
   double                    m_dmiOsc[], m_fastK[];
   double                    m_vol_double[];

   virtual void              CreateEngine(void);
   bool                      ComputeFastK(const int rates_total, const int prev_calculated,
                                          const double &open[], const double &high[],
                                          const double &low[], const double &close[],
                                          const int fast_k_start);

public:
                     CDMIStochasticCalculator(void);
   virtual                  ~CDMIStochasticCalculator(void);

   bool                      Init(const int dmi_p, const int fast_k, const int slow_k, const int smooth_p,
                                  const ENUM_MA_TYPE k_method, const ENUM_MA_TYPE d_method, const ENUM_DMI_OSC_TYPE osc_type);

   int                       GetDrawBeginK(void) const { return (m_dmi_period + m_fast_k_period - 1) + m_slow_k_engine.GetDrawBegin(); }
   int                       GetDrawBeginD(void) const { return GetDrawBeginK() + m_smooth_d_engine.GetDrawBegin(); }

   //--- Standard Calculate (Without Volume)
   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &k_buffer[], double &d_buffer[]);

   //--- Overloaded Calculate (With Volume to support VWMA Slowing/Signal)
   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       const long &volume[],
                                       double &k_buffer[], double &d_buffer[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CDMIStochasticCalculator::CDMIStochasticCalculator(void) :
   m_dmi_engine(NULL),
   m_dmi_period(10),
   m_fast_k_period(10),
   m_slow_k_period(3),
   m_smooth_period(3),
   m_osc_type(OSC_PDI_MINUS_NDI)
  {
   ArraySetAsSeries(m_pDI,        false);
   ArraySetAsSeries(m_nDI,        false);
   ArraySetAsSeries(m_dmiOsc,     false);
   ArraySetAsSeries(m_fastK,      false);
   ArraySetAsSeries(m_vol_double, false);
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CDMIStochasticCalculator::~CDMIStochasticCalculator(void)
  {
   if(CheckPointer(m_dmi_engine) != POINTER_INVALID && m_dmi_engine != NULL)
     {
      delete m_dmi_engine;
      m_dmi_engine = NULL;
     }
  }

//+------------------------------------------------------------------+
//| Factory Method                                                   |
//+------------------------------------------------------------------+
void CDMIStochasticCalculator::CreateEngine(void)
  {
   if(CheckPointer(m_dmi_engine) != POINTER_INVALID && m_dmi_engine != NULL)
     {
      delete m_dmi_engine;
      m_dmi_engine = NULL;
     }
   m_dmi_engine = new CDMIEngine();
  }

//+------------------------------------------------------------------+
//| Init                                                             |
//+------------------------------------------------------------------+
bool CDMIStochasticCalculator::Init(const int dmi_p, const int fast_k, const int slow_k, const int smooth_p,
                                    const ENUM_MA_TYPE k_method, const ENUM_MA_TYPE d_method, const ENUM_DMI_OSC_TYPE osc_type)
  {
   m_dmi_period    = (dmi_p < 1) ? 1 : dmi_p;
   m_fast_k_period = (fast_k < 1) ? 1 : fast_k;
   m_slow_k_period = (slow_k < 1) ? 1 : slow_k;
   m_smooth_period = (smooth_p < 1) ? 1 : smooth_p;
   m_osc_type      = osc_type;

   CreateEngine();
   if(CheckPointer(m_dmi_engine) == POINTER_INVALID || !m_dmi_engine.Init(m_dmi_period))
      return false;

   if(!m_slow_k_engine.Init(m_slow_k_period, k_method))
      return false;

   if(!m_smooth_d_engine.Init(m_smooth_period, d_method))
      return false;

   return true;
  }

//+------------------------------------------------------------------+
//| Shared DMI -> Osc -> Fast %K Pipeline (EMPTY_VALUE Protected)    |
//+------------------------------------------------------------------+
bool CDMIStochasticCalculator::ComputeFastK(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      const int fast_k_start)
  {
   if(ArraySize(m_pDI) != rates_total)
     {
      int old_sz = ArraySize(m_pDI);
      ArrayResize(m_pDI,    rates_total, 2048);
      ArrayResize(m_nDI,    rates_total, 2048);
      ArrayResize(m_dmiOsc, rates_total, 2048);
      ArrayResize(m_fastK,  rates_total, 2048);

      ArraySetAsSeries(m_pDI,    false);
      ArraySetAsSeries(m_nDI,    false);
      ArraySetAsSeries(m_dmiOsc, false);
      ArraySetAsSeries(m_fastK,  false);

      if(old_sz == 0 || prev_calculated == 0)
        {
         ArrayInitialize(m_dmiOsc, EMPTY_VALUE);
         ArrayInitialize(m_fastK,  EMPTY_VALUE);
        }
      else
        {
         for(int k = old_sz; k < rates_total; k++)
           {
            m_dmiOsc[k] = EMPTY_VALUE;
            m_fastK[k]  = EMPTY_VALUE;
           }
        }
     }

// 1. Calculate +DI and -DI values using Fused DMI Engine v1.40
   m_dmi_engine.Calculate(rates_total, prev_calculated, open, high, low, close, m_pDI, m_nDI);

// 2. Calculate DMI Oscillator
   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   int loop_start  = MathMax(m_dmi_period, start_index);

   if(m_osc_type == OSC_PDI_MINUS_NDI)
     {
      for(int i = loop_start; i < rates_total; i++)
        {
         double p = m_pDI[i];
         double n = m_nDI[i];
         m_dmiOsc[i] = (p != EMPTY_VALUE && n != EMPTY_VALUE) ? (p - n) : EMPTY_VALUE;
        }
     }
   else
     {
      for(int i = loop_start; i < rates_total; i++)
        {
         double p = m_pDI[i];
         double n = m_nDI[i];
         m_dmiOsc[i] = (p != EMPTY_VALUE && n != EMPTY_VALUE) ? (n - p) : EMPTY_VALUE;
        }
     }

// 3. Calculate Fast %K via Stochastic Min/Max Normalization
   int loop_start_k = MathMax(fast_k_start, start_index);

   for(int i = loop_start_k; i < rates_total; i++)
     {
      double cur = m_dmiOsc[i];
      if(cur == EMPTY_VALUE)
        {
         m_fastK[i] = EMPTY_VALUE;
         continue;
        }

      double highest = cur;
      double lowest  = cur;
      bool   valid   = true;

      for(int j = 1; j < m_fast_k_period; j++)
        {
         double v = m_dmiOsc[i - j];
         if(v == EMPTY_VALUE)
           {
            valid = false;
            break;
           }
         if(v > highest)
            highest = v;
         if(v < lowest)
            lowest = v;
        }

      if(!valid)
        {
         m_fastK[i] = 50.0;
         continue;
        }

      double range = highest - lowest;
      double fk    = (range > 1.0e-12) ? (((cur - lowest) / range) * 100.0) : 50.0;
      m_fastK[i]   = MathMax(0.0, MathMin(100.0, fk));
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Calculate (Standard - No Volume)                                 |
//+------------------------------------------------------------------+
void CDMIStochasticCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &k_buffer[], double &d_buffer[])
  {
   int fast_k_start = m_dmi_period + m_fast_k_period - 1;
   int d_start      = GetDrawBeginK();
   if(rates_total <= d_start || CheckPointer(m_dmi_engine) == POINTER_INVALID)
      return;

   if(!ComputeFastK(rates_total, prev_calculated, open, high, low, close, fast_k_start))
      return;

   if(prev_calculated == 0)
     {
      int pre_k = MathMin(d_start, rates_total);
      for(int i = 0; i < pre_k; i++)
         k_buffer[i] = EMPTY_VALUE;

      int pre_d = MathMin(GetDrawBeginD(), rates_total);
      for(int i = 0; i < pre_d; i++)
         d_buffer[i] = EMPTY_VALUE;
     }

// Smooth %K and %D (Incremental O(1), Exact DrawBegin Alignment for HMA/DEMA/TEMA)
   m_slow_k_engine.CalculateOnArray(rates_total, prev_calculated, m_fastK, k_buffer, fast_k_start);
   m_smooth_d_engine.CalculateOnArray(rates_total, prev_calculated, k_buffer, d_buffer, d_start);
  }

//+------------------------------------------------------------------+
//| Calculate (Overloaded - With Persistent Volume for VWMA)         |
//+------------------------------------------------------------------+
void CDMIStochasticCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      const long &volume[],
      double &k_buffer[], double &d_buffer[])
  {
   int fast_k_start = m_dmi_period + m_fast_k_period - 1;
   int d_start      = GetDrawBeginK();
   if(rates_total <= d_start || CheckPointer(m_dmi_engine) == POINTER_INVALID)
      return;

   if(ArraySize(m_vol_double) != rates_total)
     {
      ArrayResize(m_vol_double, rates_total, 2048);
      ArraySetAsSeries(m_vol_double, false);
     }

   if(!ComputeFastK(rates_total, prev_calculated, open, high, low, close, fast_k_start))
      return;

   if(prev_calculated == 0)
     {
      int pre_k = MathMin(d_start, rates_total);
      for(int i = 0; i < pre_k; i++)
         k_buffer[i] = EMPTY_VALUE;

      int pre_d = MathMin(GetDrawBeginD(), rates_total);
      for(int i = 0; i < pre_d; i++)
         d_buffer[i] = EMPTY_VALUE;
     }

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   for(int j = start_index; j < rates_total; j++)
      m_vol_double[j] = (volume[j] < 1) ? 1.0 : (double)volume[j];

// Smooth %K and %D (With Volume)
   m_slow_k_engine.CalculateOnArray(rates_total, prev_calculated, m_fastK, m_vol_double, k_buffer, fast_k_start);
   m_smooth_d_engine.CalculateOnArray(rates_total, prev_calculated, k_buffer, m_vol_double, d_buffer, d_start);
  }

//+==================================================================+
//|             CLASS 2: CDMIStochasticCalculator_HA (Heikin Ashi)   |
//+==================================================================+
class CDMIStochasticCalculator_HA : public CDMIStochasticCalculator
  {
protected:
   virtual void      CreateEngine(void) override
     {
      if(CheckPointer(m_dmi_engine) != POINTER_INVALID && m_dmi_engine != NULL)
        {
         delete m_dmi_engine;
         m_dmi_engine = NULL;
        }
      m_dmi_engine = new CDMIEngine_HA();
     }
  };

#endif // DMISTOCHASTIC_CALCULATOR_MQH
//+------------------------------------------------------------------+