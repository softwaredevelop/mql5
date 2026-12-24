//+------------------------------------------------------------------+
//|                                                DMI_Engine.mqh    |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.40" // State-Safe Resize (2048 Reserve), Clean Warmup EMPTY_VALUE & 1e-12 Epsilon Guard
#property description "Core engine for Directional Movement Index calculations."

#ifndef DMI_ENGINE_MQH
#define DMI_ENGINE_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//+==================================================================+
//|             CLASS 1: CDMIEngine (Base Class)                     |
//+==================================================================+
class CDMIEngine
  {
protected:
   int               m_period;
   double            m_decay;      // Precalculated (period - 1) / period
   double            m_inv_period; // Precalculated 1.0 / period

   //--- Persistent State Buffers (Chronological)
   double            m_pDM[], m_nDM[], m_TR[];
   double            m_smoothed_pdm[], m_smoothed_ndm[], m_smoothed_tr[];

   //--- Internal Price Buffers
   double            m_high[], m_low[], m_close[];

   virtual void      PrepareData(const int rates_total, const int start_index,
                                 const double &open[], const double &high[],
                                 const double &low[], const double &close[]);

public:
                     CDMIEngine(void);
   virtual          ~CDMIEngine(void) {};

   bool              Init(const int period);
   int               GetPeriod(void) const { return m_period; }

   void              Calculate(const int rates_total, const int prev_calculated,
                               const double &open[], const double &high[],
                               const double &low[], const double &close[],
                               double &pdi_buffer[], double &ndi_buffer[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CDMIEngine::CDMIEngine(void) :
   m_period(14),
   m_decay(13.0 / 14.0),
   m_inv_period(1.0 / 14.0)
  {
   ArraySetAsSeries(m_pDM,          false);
   ArraySetAsSeries(m_nDM,          false);
   ArraySetAsSeries(m_TR,           false);
   ArraySetAsSeries(m_smoothed_pdm, false);
   ArraySetAsSeries(m_smoothed_ndm, false);
   ArraySetAsSeries(m_smoothed_tr,  false);
   ArraySetAsSeries(m_high,         false);
   ArraySetAsSeries(m_low,          false);
   ArraySetAsSeries(m_close,        false);
  }

//+------------------------------------------------------------------+
//| Init (Precalculates Wilder Multipliers)                          |
//+------------------------------------------------------------------+
bool CDMIEngine::Init(const int period)
  {
   m_period     = (period < 1) ? 1 : period;
   m_inv_period = 1.0 / (double)m_period;
   m_decay      = (double)(m_period - 1) * m_inv_period;
   return true;
  }

//+------------------------------------------------------------------+
//| Main Calculation (Fused FMA Architecture)                        |
//+------------------------------------------------------------------+
void CDMIEngine::Calculate(const int rates_total, const int prev_calculated,
                           const double &open[], const double &high[],
                           const double &low[], const double &close[],
                           double &pdi_buffer[], double &ndi_buffer[])
  {
   if(rates_total <= m_period)
      return;

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;

// Safe allocation preserving recursive state registers across bar expansion
   if(ArraySize(m_pDM) != rates_total)
     {
      int old_sz = ArraySize(m_pDM);
      ArrayResize(m_pDM,          rates_total, 2048);
      ArrayResize(m_nDM,          rates_total, 2048);
      ArrayResize(m_TR,           rates_total, 2048);
      ArrayResize(m_smoothed_pdm, rates_total, 2048);
      ArrayResize(m_smoothed_ndm, rates_total, 2048);
      ArrayResize(m_smoothed_tr,  rates_total, 2048);
      ArrayResize(m_high,         rates_total, 2048);
      ArrayResize(m_low,          rates_total, 2048);
      ArrayResize(m_close,        rates_total, 2048);

      ArraySetAsSeries(m_pDM,          false);
      ArraySetAsSeries(m_nDM,          false);
      ArraySetAsSeries(m_TR,           false);
      ArraySetAsSeries(m_smoothed_pdm, false);
      ArraySetAsSeries(m_smoothed_ndm, false);
      ArraySetAsSeries(m_smoothed_tr,  false);
      ArraySetAsSeries(m_high,         false);
      ArraySetAsSeries(m_low,          false);
      ArraySetAsSeries(m_close,        false);

      if(old_sz == 0 || prev_calculated == 0)
        {
         ArrayInitialize(m_smoothed_pdm, EMPTY_VALUE);
         ArrayInitialize(m_smoothed_ndm, EMPTY_VALUE);
         ArrayInitialize(m_smoothed_tr,  EMPTY_VALUE);
        }
      else
        {
         for(int k = old_sz; k < rates_total; k++)
           {
            m_smoothed_pdm[k] = EMPTY_VALUE;
            m_smoothed_ndm[k] = EMPTY_VALUE;
            m_smoothed_tr[k]  = EMPTY_VALUE;
           }
        }
     }

// 1. Prepare Price Data
   PrepareData(rates_total, start_index, open, high, low, close);

// 2. Calculate Raw Directional Movements and True Range
   int loop_start_dm = MathMax(1, start_index);
   if(prev_calculated == 0)
     {
      m_pDM[0] = 0.0;
      m_nDM[0] = 0.0;
      m_TR[0]  = 0.0;
     }

   for(int i = loop_start_dm; i < rates_total; i++)
     {
      double high_diff = m_high[i] - m_high[i - 1];
      double low_diff  = m_low[i - 1] - m_low[i];

      m_pDM[i] = (high_diff > low_diff && high_diff > 0.0) ? high_diff : 0.0;
      m_nDM[i] = (low_diff > high_diff && low_diff > 0.0) ? low_diff : 0.0;
      m_TR[i]  = MathMax(m_high[i], m_close[i - 1]) - MathMin(m_low[i], m_close[i - 1]);
     }

// 3. Clear Pre-Warmup Output Zone on Cold Start
   if(prev_calculated == 0)
     {
      int pre_limit = MathMin(m_period, rates_total);
      for(int i = 0; i < pre_limit; i++)
        {
         pdi_buffer[i] = EMPTY_VALUE;
         ndi_buffer[i] = EMPTY_VALUE;
        }
     }

// 4. Fused Smoothing & DI Calculation Pass
   int loop_start_smooth = MathMax(m_period, start_index);

   for(int i = loop_start_smooth; i < rates_total; i++)
     {
      if(i == m_period || m_smoothed_tr[i - 1] == EMPTY_VALUE)
        {
         double sum_pdm = 0.0, sum_ndm = 0.0, sum_tr = 0.0;
         int win_start = i - m_period + 1;
         for(int j = win_start; j <= i; j++)
           {
            sum_pdm += m_pDM[j];
            sum_ndm += m_nDM[j];
            sum_tr  += m_TR[j];
           }
         m_smoothed_pdm[i] = sum_pdm;
         m_smoothed_ndm[i] = sum_ndm;
         m_smoothed_tr[i]  = sum_tr;
        }
      else
        {
         m_smoothed_pdm[i] = m_smoothed_pdm[i - 1] * m_decay + m_pDM[i];
         m_smoothed_ndm[i] = m_smoothed_ndm[i - 1] * m_decay + m_nDM[i];
         m_smoothed_tr[i]  = m_smoothed_tr[i - 1]  * m_decay + m_TR[i];
        }

      double tr_val = m_smoothed_tr[i];
      if(tr_val > 1.0e-12)
        {
         pdi_buffer[i] = (100.0 * m_smoothed_pdm[i]) / tr_val;
         ndi_buffer[i] = (100.0 * m_smoothed_ndm[i]) / tr_val;
        }
      else
        {
         pdi_buffer[i] = 0.0;
         ndi_buffer[i] = 0.0;
        }
     }
  }

//+------------------------------------------------------------------+
//| Prepare Data (Standard)                                          |
//+------------------------------------------------------------------+
void CDMIEngine::PrepareData(const int rates_total, const int start_index,
                             const double &open[], const double &high[],
                             const double &low[], const double &close[])
  {
   for(int i = start_index; i < rates_total; i++)
     {
      m_high[i]  = high[i];
      m_low[i]   = low[i];
      m_close[i] = close[i];
     }
  }

//+==================================================================+
//|             CLASS 2: CDMIEngine_HA (Heikin Ashi)                 |
//+==================================================================+
class CDMIEngine_HA : public CDMIEngine
  {
private:
   CHeikinAshi_Calculator m_ha_calculator;
   double                 m_ha_open[];

protected:
   virtual void           PrepareData(const int rates_total, const int start_index,
                                      const double &open[], const double &high[],
                                      const double &low[], const double &close[]) override;

public:
                     CDMIEngine_HA(void)
     {
      ArraySetAsSeries(m_ha_open, false);
     }
  };

//+------------------------------------------------------------------+
//| Prepare Data (Heikin Ashi - Single Pass)                         |
//+------------------------------------------------------------------+
void CDMIEngine_HA::PrepareData(const int rates_total, const int start_index,
                                const double &open[], const double &high[],
                                const double &low[], const double &close[])
  {
   if(ArraySize(m_ha_open) != rates_total)
     {
      ArrayResize(m_ha_open, rates_total, 2048);
      ArraySetAsSeries(m_ha_open, false);
     }

   m_ha_calculator.Calculate(rates_total, start_index, open, high, low, close,
                             m_ha_open, m_high, m_low, m_close);
  }

#endif // DMI_ENGINE_MQH
//+------------------------------------------------------------------+