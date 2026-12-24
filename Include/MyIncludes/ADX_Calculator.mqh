//+------------------------------------------------------------------+
//|                                               ADX_Calculator.mqh |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.40" // State-Safe Resize (2048 Reserve), Clean Warmup EMPTY_VALUE & 1e-12 Epsilon Guard

#ifndef ADX_CALCULATOR_MQH
#define ADX_CALCULATOR_MQH

#include <MyIncludes\DMI_Engine.mqh>

//+==================================================================+
//|             CLASS 1: CADXCalculator                             |
//+==================================================================+
class CADXCalculator
  {
protected:
   CDMIEngine        *m_dmi_engine;
   int               m_adx_period;
   double            m_adx_decay;      // Precalculated (period - 1) / period
   double            m_adx_inv_period; // Precalculated 1.0 / period
   double            m_dx[];

   virtual void      CreateEngine(void);

public:
                     CADXCalculator(void);
   virtual          ~CADXCalculator(void);

   bool              Init(const int period);
   int               GetPeriod(void) const { return m_adx_period; }

   void              Calculate(const int rates_total, const int prev_calculated,
                               const double &open[], const double &high[],
                               const double &low[], const double &close[],
                               double &adx_buffer[], double &pdi_buffer[], double &ndi_buffer[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CADXCalculator::CADXCalculator(void) :
   m_dmi_engine(NULL),
   m_adx_period(14),
   m_adx_decay(13.0 / 14.0),
   m_adx_inv_period(1.0 / 14.0)
  {
   ArraySetAsSeries(m_dx, false);
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CADXCalculator::~CADXCalculator(void)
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
void CADXCalculator::CreateEngine(void)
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
bool CADXCalculator::Init(const int period)
  {
   m_adx_period     = (period < 1) ? 1 : period;
   m_adx_inv_period = 1.0 / (double)m_adx_period;
   m_adx_decay      = (double)(m_adx_period - 1) * m_adx_inv_period;

   CreateEngine();
   if(CheckPointer(m_dmi_engine) == POINTER_INVALID)
      return false;

   return m_dmi_engine.Init(m_adx_period);
  }

//+------------------------------------------------------------------+
//| Main Incremental Calculation Loop                                |
//+------------------------------------------------------------------+
void CADXCalculator::Calculate(const int rates_total, const int prev_calculated,
                               const double &open[], const double &high[],
                               const double &low[], const double &close[],
                               double &adx_buffer[], double &pdi_buffer[], double &ndi_buffer[])
  {
   if(rates_total < m_adx_period * 2 || CheckPointer(m_dmi_engine) == POINTER_INVALID)
      return;

// Safe allocation of internal DX buffer preserving historical state
   if(ArraySize(m_dx) != rates_total)
     {
      int old_sz = ArraySize(m_dx);
      ArrayResize(m_dx, rates_total, 2048);
      ArraySetAsSeries(m_dx, false);
      if(old_sz == 0 || prev_calculated == 0)
         ArrayInitialize(m_dx, 0.0);
      else
        {
         for(int k = old_sz; k < rates_total; k++)
            m_dx[k] = 0.0;
        }
     }

// 1. Calculate DI values using Fused DMI Engine
   m_dmi_engine.Calculate(rates_total, prev_calculated, open, high, low, close, pdi_buffer, ndi_buffer);

// 2. Calculate Directional Index (DX)
   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   int loop_start  = MathMax(m_adx_period, start_index);

   for(int i = loop_start; i < rates_total; i++)
     {
      double pdi = pdi_buffer[i];
      double ndi = ndi_buffer[i];
      if(pdi == EMPTY_VALUE || ndi == EMPTY_VALUE)
        {
         m_dx[i] = 0.0;
         continue;
        }

      double di_sum = pdi + ndi;
      m_dx[i] = (di_sum > 1.0e-12) ? ((100.0 * MathAbs(pdi - ndi)) / di_sum) : 0.0;
     }

// 3. Clear Pre-Warmup ADX Zone on Cold Start
   int adx_start = m_adx_period * 2 - 1;
   if(prev_calculated == 0)
     {
      int pre_limit = MathMin(adx_start, rates_total);
      for(int i = 0; i < pre_limit; i++)
         adx_buffer[i] = EMPTY_VALUE;
     }

// 4. Calculate ADX (Pipelined Wilder's RMA Smoothing on DX)
   int loop_start_adx = MathMax(adx_start, start_index);

   for(int i = loop_start_adx; i < rates_total; i++)
     {
      if(i == adx_start || adx_buffer[i - 1] == EMPTY_VALUE)
        {
         double sum_dx = 0.0;
         for(int j = i - m_adx_period + 1; j <= i; j++)
            sum_dx += m_dx[j];
         adx_buffer[i] = sum_dx * m_adx_inv_period;
        }
      else
        {
         // Pipelined FMA Multiplication: Zero divisions in loop!
         adx_buffer[i] = adx_buffer[i - 1] * m_adx_decay + m_dx[i] * m_adx_inv_period;
        }
     }
  }

//+==================================================================+
//|             CLASS 2: CADXCalculator_HA (Heikin Ashi)             |
//+==================================================================+
class CADXCalculator_HA : public CADXCalculator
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

#endif // ADX_CALCULATOR_MQH
//+------------------------------------------------------------------+