//+------------------------------------------------------------------+
//|                                     BetterVolume_Calculator.mqh  |
//|        VSA Better Volume Classification Engine (Standard & HA)   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.10" // Added Zero-Copy Processed OHLC Accessors (Exposes Exact HA Candle Geometry)
#property description "Stateful O(1) VSA Better Volume classification engine with Strong/Weak lookback grading."

#ifndef BETTER_VOLUME_CALCULATOR_MQH
#define BETTER_VOLUME_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//--- Better Volume Classification State Enum
#ifndef ENUM_BV_STATE_DEFINED
#define ENUM_BV_STATE_DEFINED
enum ENUM_BV_STATE
  {
   BV_NEUTRAL      = 0, // Neutral (No extreme set)
   BV_CLIMAX_UP    = 1, // Climax Up (Volume * Range high on up bar)
   BV_CLIMAX_DOWN  = 2, // Climax Down (Volume * Range high on down bar)
   BV_CHURN        = 3, // Churn (Volume / Range high)
   BV_CLIMAX_CHURN = 4, // Climax Churn (Both Climax and Churn)
   BV_LOW_VOLUME   = 5  // Low Volume (Lowest raw volume in lookback)
  };
#endif

//--- Better Volume Grade Enum
#ifndef ENUM_BV_GRADE_DEFINED
#define ENUM_BV_GRADE_DEFINED
enum ENUM_BV_GRADE
  {
   BV_GRADE_NONE   = 0, // Neutral / Unclassified
   BV_GRADE_WEAK   = 1, // Weak Print (Short window extreme only)
   BV_GRADE_STRONG = 2  // Strong Print (Full lookback extreme)
  };
#endif

//--- Candle Source Enum (Suite Standard Guard)
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE
  {
   CANDLE_STANDARD,     // Standard raw OHLC candles
   CANDLE_HEIKIN_ASHI   // Heikin Ashi smoothed candles
  };
#endif

//+==================================================================+
//| CLASS 1: CBetterVolumeCalculator (Standard OHLC Engine)          |
//+==================================================================+
class CBetterVolumeCalculator
  {
protected:
   int               m_lookback;
   int               m_weak_lookback;
   bool              m_use_weak;

   //--- Persistent Chronological Working Registers
   double            m_open[];
   double            m_high[];
   double            m_low[];
   double            m_close[];
   double            m_vol[];
   double            m_vtr[]; // Volume * Range
   double            m_vpr[]; // Volume / Range

   virtual void      PrepareOHLC(const int rates_total, const int start_index,
                                 const double &open[], const double &high[],
                                 const double &low[], const double &close[]);

   ENUM_BV_STATE     ClassifyBar(const bool climax_hit, const bool churn_hit,
                                 const bool low_hit, const bool is_up_bar) const;
   double            WindowMaxValid(const double &arr[], const int end_idx, const int length) const;
   double            WindowMinPositive(const double &arr[], const int end_idx, const int length) const;

public:
                     CBetterVolumeCalculator(void);
   virtual          ~CBetterVolumeCalculator(void);

   bool              Init(const int lookback, const bool use_weak_grading = true, const int weak_lookback = 10);

   void              Calculate(const int rates_total, const int prev_calculated,
                               const double &open[], const double &high[],
                               const double &low[], const double &close[],
                               const long &volume[],
                               double &out_vol[], double &out_state[], double &out_grade[],
                               double &out_vtr[], double &out_vpr[]);

   int               GetLookback(void)     const { return m_lookback; }
   int               GetWeakLookback(void) const { return m_weak_lookback; }
   int               GetWarmupBars(void)   const { return m_lookback - 1; }

   //--- Processed OHLC Accessors (Returns Standard or Exact HA Candles)
   double            GetCandleOpen(const int idx)  const { return (idx >= 0 && idx < ArraySize(m_open))  ? m_open[idx]  : EMPTY_VALUE; }
   double            GetCandleHigh(const int idx)  const { return (idx >= 0 && idx < ArraySize(m_high))  ? m_high[idx]  : EMPTY_VALUE; }
   double            GetCandleLow(const int idx)   const { return (idx >= 0 && idx < ArraySize(m_low))   ? m_low[idx]   : EMPTY_VALUE; }
   double            GetCandleClose(const int idx) const { return (idx >= 0 && idx < ArraySize(m_close)) ? m_close[idx] : EMPTY_VALUE; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CBetterVolumeCalculator::CBetterVolumeCalculator(void) :
   m_lookback(20),
   m_weak_lookback(10),
   m_use_weak(true)
  {
   ArraySetAsSeries(m_open,  false);
   ArraySetAsSeries(m_high,  false);
   ArraySetAsSeries(m_low,   false);
   ArraySetAsSeries(m_close, false);
   ArraySetAsSeries(m_vol,   false);
   ArraySetAsSeries(m_vtr,   false);
   ArraySetAsSeries(m_vpr,   false);
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CBetterVolumeCalculator::~CBetterVolumeCalculator(void)
  {
   ArrayFree(m_open);
   ArrayFree(m_high);
   ArrayFree(m_low);
   ArrayFree(m_close);
   ArrayFree(m_vol);
   ArrayFree(m_vtr);
   ArrayFree(m_vpr);
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CBetterVolumeCalculator::Init(const int lookback, const bool use_weak_grading, const int weak_lookback)
  {
   m_lookback      = MathMax(2, MathMin(500, lookback));
   m_use_weak      = use_weak_grading;
   int clamped_w   = MathMax(2, MathMin(500, weak_lookback));
   m_weak_lookback = MathMin(clamped_w, m_lookback);
   return true;
  }

//+------------------------------------------------------------------+
//| Prepare OHLC (Standard Passthrough)                              |
//+------------------------------------------------------------------+
void CBetterVolumeCalculator::PrepareOHLC(const int rates_total, const int start_index,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
  {
   for(int i = start_index; i < rates_total; i++)
     {
      m_open[i]  = open[i];
      m_high[i]  = high[i];
      m_low[i]   = low[i];
      m_close[i] = close[i];
     }
  }

//+------------------------------------------------------------------+
//| Helper: Joint Volume/Range Classification Hierarchy              |
//+------------------------------------------------------------------+
ENUM_BV_STATE CBetterVolumeCalculator::ClassifyBar(const bool climax_hit, const bool churn_hit,
      const bool low_hit, const bool is_up_bar) const
  {
   if(climax_hit && churn_hit)
      return BV_CLIMAX_CHURN;
   if(climax_hit)
      return is_up_bar ? BV_CLIMAX_UP : BV_CLIMAX_DOWN;
   if(churn_hit)
      return BV_CHURN;
   if(low_hit)
      return BV_LOW_VOLUME;

   return BV_NEUTRAL;
  }

//+------------------------------------------------------------------+
//| Helper: Rolling Maximum Ignoring EMPTY_VALUE (na-safe)           |
//+------------------------------------------------------------------+
double CBetterVolumeCalculator::WindowMaxValid(const double &arr[], const int end_idx, const int length) const
  {
   int start = MathMax(0, end_idx - length + 1);
   double max_val = -1.0;
   bool   found   = false;

   for(int j = start; j <= end_idx; j++)
     {
      double v = arr[j];
      if(v == EMPTY_VALUE)
         continue;
      if(!found || v > max_val)
        {
         max_val = v;
         found   = true;
        }
     }
   return found ? max_val : EMPTY_VALUE;
  }

//+------------------------------------------------------------------+
//| Helper: Rolling Minimum Over Positive Valid Volumes              |
//+------------------------------------------------------------------+
double CBetterVolumeCalculator::WindowMinPositive(const double &arr[], const int end_idx, const int length) const
  {
   int start = MathMax(0, end_idx - length + 1);
   double min_val = 0.0;
   bool   found   = false;

   for(int j = start; j <= end_idx; j++)
     {
      double v = arr[j];
      if(v == EMPTY_VALUE || v <= 0.0)
         continue;
      if(!found || v < min_val)
        {
         min_val = v;
         found   = true;
        }
     }
   return found ? min_val : EMPTY_VALUE;
  }

//+------------------------------------------------------------------+
//| Main Incremental Calculation Loop (O(1) on Live Ticks)           |
//+------------------------------------------------------------------+
void CBetterVolumeCalculator::Calculate(const int rates_total, const int prev_calculated,
                                        const double &open[], const double &high[],
                                        const double &low[], const double &close[],
                                        const long &volume[],
                                        double &out_vol[], double &out_state[], double &out_grade[],
                                        double &out_vtr[], double &out_vpr[])
  {
   if(rates_total < m_lookback)
      return;

   if(ArraySize(m_open) != rates_total)
     {
      int old_sz = ArraySize(m_open);
      ArrayResize(m_open,  rates_total, 2048);
      ArrayResize(m_high,  rates_total, 2048);
      ArrayResize(m_low,   rates_total, 2048);
      ArrayResize(m_close, rates_total, 2048);
      ArrayResize(m_vol,   rates_total, 2048);
      ArrayResize(m_vtr,   rates_total, 2048);
      ArrayResize(m_vpr,   rates_total, 2048);

      ArraySetAsSeries(m_open,  false);
      ArraySetAsSeries(m_high,  false);
      ArraySetAsSeries(m_low,   false);
      ArraySetAsSeries(m_close, false);
      ArraySetAsSeries(m_vol,   false);
      ArraySetAsSeries(m_vtr,   false);
      ArraySetAsSeries(m_vpr,   false);

      if(old_sz == 0 || prev_calculated == 0)
        {
         ArrayInitialize(m_vol, 0.0);
         ArrayInitialize(m_vtr, EMPTY_VALUE);
         ArrayInitialize(m_vpr, EMPTY_VALUE);
        }
      else
        {
         for(int k = old_sz; k < rates_total; k++)
           {
            m_vol[k] = 0.0;
            m_vtr[k] = EMPTY_VALUE;
            m_vpr[k] = EMPTY_VALUE;
           }
        }
     }

   int start = (prev_calculated > 0) ? (prev_calculated - 1) : 0;

// 1. Prepare Candle Series & Raw Effort/Progress Measures
   PrepareOHLC(rates_total, start, open, high, low, close);

   for(int i = start; i < rates_total; i++)
     {
      double v = (volume[i] > 0) ? (double)volume[i] : 0.0;
      double r = m_high[i] - m_low[i];

      m_vol[i] = v;
      if(v > 0.0)
        {
         m_vtr[i] = v * r;
         m_vpr[i] = (r > 1.0e-12) ? (v / r) : EMPTY_VALUE;
        }
      else
        {
         m_vtr[i] = EMPTY_VALUE;
         m_vpr[i] = EMPTY_VALUE;
        }

      out_vol[i] = v;
      out_vtr[i] = m_vtr[i];
      out_vpr[i] = m_vpr[i];
     }

// 2. Pre-Warmup Neutral Output Zone
   int first_valid = m_lookback - 1;
   if(prev_calculated == 0)
     {
      int pre_limit = MathMin(first_valid, rates_total);
      for(int i = 0; i < pre_limit; i++)
        {
         out_state[i] = (double)BV_NEUTRAL;
         out_grade[i] = (double)BV_GRADE_NONE;
        }
     }

// 3. Classify Bars Across Full Lookback & Optional Weak Lookback
   int cls_start = MathMax(first_valid, start);
   for(int i = cls_start; i < rates_total; i++)
     {
      double v = m_vol[i];
      if(v <= 0.0)
        {
         out_state[i] = (double)BV_NEUTRAL;
         out_grade[i] = (double)BV_GRADE_NONE;
         continue;
        }

      double vtr_cur = m_vtr[i];
      double vpr_cur = m_vpr[i];

      double vtr_hi_strong = WindowMaxValid(m_vtr, i, m_lookback);
      double vpr_hi_strong = WindowMaxValid(m_vpr, i, m_lookback);
      double vol_lo_strong = WindowMinPositive(m_vol, i, m_lookback);

      bool climax_strong = (vtr_cur != EMPTY_VALUE && vtr_hi_strong != EMPTY_VALUE && vtr_cur >= vtr_hi_strong);
      bool churn_strong  = (vpr_cur != EMPTY_VALUE && vpr_hi_strong != EMPTY_VALUE && vpr_cur >= vpr_hi_strong);
      bool low_vol_hit   = (vol_lo_strong != EMPTY_VALUE && v <= vol_lo_strong);

      bool climax_any = climax_strong;
      bool churn_any  = churn_strong;

      if(m_use_weak && m_weak_lookback < m_lookback)
        {
         double vtr_hi_weak = WindowMaxValid(m_vtr, i, m_weak_lookback);
         double vpr_hi_weak = WindowMaxValid(m_vpr, i, m_weak_lookback);

         climax_any = (vtr_cur != EMPTY_VALUE && vtr_hi_weak != EMPTY_VALUE && vtr_cur >= vtr_hi_weak);
         churn_any  = (vpr_cur != EMPTY_VALUE && vpr_hi_weak != EMPTY_VALUE && vpr_cur >= vpr_hi_weak);
        }

      double prev_c = (i > 0) ? m_close[i - 1] : m_close[i];
      bool   is_up  = (m_close[i] > m_open[i]) || (m_close[i] == m_open[i] && m_close[i] >= prev_c);

      ENUM_BV_STATE state        = ClassifyBar(climax_any,    churn_any,    low_vol_hit, is_up);
      ENUM_BV_STATE strong_state = ClassifyBar(climax_strong, churn_strong, low_vol_hit, is_up);

      ENUM_BV_GRADE grade = BV_GRADE_NONE;
      if(state != BV_NEUTRAL)
         grade = (state != strong_state) ? BV_GRADE_WEAK : BV_GRADE_STRONG;

      out_state[i] = (double)state;
      out_grade[i] = (double)grade;
     }
  }

//+==================================================================+
//| CLASS 2: CBetterVolumeCalculator_HA (Single-Pass Heikin Ashi)    |
//+==================================================================+
class CBetterVolumeCalculator_HA : public CBetterVolumeCalculator
  {
private:
   CHeikinAshi_Calculator m_ha_calculator;
   double                 m_ha_open[];

protected:
   virtual void      PrepareOHLC(const int rates_total, const int start_index,
                                 const double &open[], const double &high[],
                                 const double &low[], const double &close[]) override;

public:
                     CBetterVolumeCalculator_HA(void)
     {
      ArraySetAsSeries(m_ha_open, false);
     }
  };

//+------------------------------------------------------------------+
//| Prepare OHLC (Single-Pass Heikin Ashi)                           |
//+------------------------------------------------------------------+
void CBetterVolumeCalculator_HA::PrepareOHLC(const int rates_total, const int start_index,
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

   for(int i = start_index; i < rates_total; i++)
      m_open[i] = m_ha_open[i];
  }

#endif // BETTER_VOLUME_CALCULATOR_MQH
//+------------------------------------------------------------------+