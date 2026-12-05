//+------------------------------------------------------------------+
//|                                          GannHiLo_Calculator.mqh |
//|      VERSION 4.00: 2026 Enterprise Edition - Non-Repainting,     |
//|                    EMPTY_VALUE Guards, Capacity Memory & Unified |
//|                    Standard/HA Routing (100% Backward Compatible)|
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "4.00"

#ifndef GANN_HILO_CALCULATOR_MQH
#define GANN_HILO_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>
#include <MyIncludes\MovingAverage_Engine.mqh>

//--- Candle Source Enum Guard
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE
  {
   CANDLE_STANDARD,      // Use Standard OHLC Candles
   CANDLE_HEIKIN_ASHI    // Use Synthetic Heikin Ashi Candles
  };
#endif

//+==================================================================+
//|           CLASS 1: CGannHiLoCalculator (Base Class)              |
//+==================================================================+
class CGannHiLoCalculator
  {
protected:
   int                      m_period;
   ENUM_CANDLE_SOURCE       m_candle_source;

   //--- Composition Engines for High and Low Moving Averages + HA
   CMovingAverageCalculator m_ma_high_engine;
   CMovingAverageCalculator m_ma_low_engine;
   CHeikinAshi_Calculator   m_ha_engine;

   //--- Persistent Instance-Scoped Buffers (Chronological)
   double                   m_src_high[], m_src_low[], m_src_close[];
   double                   m_hi_avg[], m_lo_avg[], m_trend[];
   double                   m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];

   //--- Preserved Virtual Signature for Legacy Subclass Compatibility
   virtual bool             PrepareSourceData(int rates_total, int start_index,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);
   bool                     PrepareSourceDataHA(const int rates_total, const int start_index,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);

public:
                     CGannHiLoCalculator(void);
   virtual                 ~CGannHiLoCalculator(void) {}

   //--- Modern Unified 3-Parameter Init (Supports Standard & HA directly)
   bool                     Init(const int period, const ENUM_MA_TYPE ma_type, const ENUM_CANDLE_SOURCE candle_source);

   //--- 100% Backward Compatible 2-Parameter Init
   bool                     Init(int period, ENUM_MA_TYPE ma_type)
     {
      return Init(period, ma_type, m_candle_source);
     }

   //--- Main Incremental Calculation (Non-Repainting O(1) Live Tick)
   void                     Calculate(int rates_total, int prev_calculated,
                                      const double &open[], const double &high[],
                                      const double &low[], const double &close[],
                                      double &hilo_buffer[], double &color_buffer[]);

   int                      GetPeriod(void)       const { return m_period; }
   int                      GetWarmupBars(void)   const { return m_period; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CGannHiLoCalculator::CGannHiLoCalculator(void) : m_period(10),
   m_candle_source(CANDLE_STANDARD)
  {
   ArraySetAsSeries(m_src_high,  false);
   ArraySetAsSeries(m_src_low,   false);
   ArraySetAsSeries(m_src_close, false);
   ArraySetAsSeries(m_hi_avg,    false);
   ArraySetAsSeries(m_lo_avg,    false);
   ArraySetAsSeries(m_trend,     false);
   ArraySetAsSeries(m_ha_open,   false);
   ArraySetAsSeries(m_ha_high,   false);
   ArraySetAsSeries(m_ha_low,    false);
   ArraySetAsSeries(m_ha_close,  false);
  }

//+------------------------------------------------------------------+
//| Unified 3-Parameter Initialization                               |
//+------------------------------------------------------------------+
bool CGannHiLoCalculator::Init(const int period, const ENUM_MA_TYPE ma_type, const ENUM_CANDLE_SOURCE candle_source)
  {
   m_period        = MathMax(1, period);
   m_candle_source = candle_source;

   if(!m_ma_high_engine.Init(m_period, ma_type))
      return false;
   if(!m_ma_low_engine.Init(m_period, ma_type))
      return false;

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Calculation (Strictly Non-Repainting)           |
//+------------------------------------------------------------------+
void CGannHiLoCalculator::Calculate(int rates_total, int prev_calculated,
                                    const double &open[], const double &high[],
                                    const double &low[], const double &close[],
                                    double &hilo_buffer[], double &color_buffer[])
  {
   if(rates_total <= m_period)
      return;

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;

// 1. Resize State Buffers with Capacity Reservation (Zero Recursive Wipe)
   if(ArraySize(m_src_high) != rates_total)
     {
      ArrayResize(m_src_high,  rates_total, 2048);
      ArrayResize(m_src_low,   rates_total, 2048);
      ArrayResize(m_src_close, rates_total, 2048);
      ArrayResize(m_hi_avg,    rates_total, 2048);
      ArrayResize(m_lo_avg,    rates_total, 2048);
      ArrayResize(m_trend,     rates_total, 2048);

      ArraySetAsSeries(m_src_high,  false);
      ArraySetAsSeries(m_src_low,   false);
      ArraySetAsSeries(m_src_close, false);
      ArraySetAsSeries(m_hi_avg,    false);
      ArraySetAsSeries(m_lo_avg,    false);
      ArraySetAsSeries(m_trend,     false);
     }

// 2. Prepare Source Candles (Standard or Single-Pass Synthetic HA)
   if(m_candle_source == CANDLE_HEIKIN_ASHI)
     {
      if(!PrepareSourceDataHA(rates_total, start_index, open, high, low, close))
         return;
     }
   else
     {
      if(!PrepareSourceData(rates_total, start_index, open, high, low, close))
         return;
     }

// 3. Calculate High/Low Moving Averages Incrementally
   m_ma_high_engine.CalculateOnArray(rates_total, prev_calculated, m_src_high, m_hi_avg, 0);
   m_ma_low_engine.CalculateOnArray(rates_total, prev_calculated, m_src_low,  m_lo_avg, 0);

// 4. Deterministic Pre-Warmup Clearing & Initial Trend Seeding (Cold Start Only)
   if(prev_calculated == 0)
     {
      int clear_limit = MathMin(m_period, rates_total);
      for(int i = 0; i < clear_limit; i++)
        {
         hilo_buffer[i]  = EMPTY_VALUE;
         color_buffer[i] = 0.0;
         m_trend[i]      = (m_src_close[i] >= open[i]) ? 1.0 : -1.0;
        }
     }

   int loop_start = MathMax(m_period, start_index);

// 5. Incremental Gann HiLo Trend State & Output (Strictly Non-Repainting)
   for(int i = loop_start; i < rates_total; i++)
     {
      double hi_prev = m_hi_avg[i - 1];
      double lo_prev = m_lo_avg[i - 1];
      double hi_cur  = m_hi_avg[i];
      double lo_cur  = m_lo_avg[i];

      if(hi_prev == EMPTY_VALUE || lo_prev == EMPTY_VALUE ||
         hi_cur  == EMPTY_VALUE || lo_cur  == EMPTY_VALUE ||
         hi_prev == 0.0         || lo_prev == 0.0)
        {
         hilo_buffer[i]  = EMPTY_VALUE;
         color_buffer[i] = 0.0;
         m_trend[i]      = (i > 0) ? m_trend[i - 1] : 1.0;
         continue;
        }

      double prev_trend = m_trend[i - 1];
      if(prev_trend != 1.0 && prev_trend != -1.0)
         prev_trend = (m_src_close[i] >= (hi_prev + lo_prev) * 0.5) ? 1.0 : -1.0;

      if(m_src_close[i] > hi_prev)
         m_trend[i] = 1.0;
      else
         if(m_src_close[i] < lo_prev)
            m_trend[i] = -1.0;
         else
            m_trend[i] = prev_trend;

      if(m_trend[i] == 1.0)
        {
         hilo_buffer[i]  = lo_cur;
         color_buffer[i] = 0.0; // Bullish Support
        }
      else
        {
         hilo_buffer[i]  = hi_cur;
         color_buffer[i] = 1.0; // Bearish Resistance
        }
     }
  }

//+------------------------------------------------------------------+
//| Prepare Source Data (Standard OHLC - Preserved Virtual Method)   |
//+------------------------------------------------------------------+
bool CGannHiLoCalculator::PrepareSourceData(int rates_total, int start_index,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
  {
   for(int i = start_index; i < rates_total; i++)
     {
      m_src_high[i]  = high[i];
      m_src_low[i]   = low[i];
      m_src_close[i] = close[i];
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Prepare Source Data (Synthetic Heikin Ashi Single-Pass)          |
//+------------------------------------------------------------------+
bool CGannHiLoCalculator::PrepareSourceDataHA(const int rates_total, const int start_index,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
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
      m_src_high[i]  = m_ha_high[i];
      m_src_low[i]   = m_ha_low[i];
      m_src_close[i] = m_ha_close[i];
     }
   return true;
  }

//+==================================================================+
//|             CLASS 2: CGannHiLoCalculator_HA (Legacy Wrapper)     |
//+==================================================================+
class CGannHiLoCalculator_HA : public CGannHiLoCalculator
  {
public:
                     CGannHiLoCalculator_HA(void)
     {
      m_candle_source = CANDLE_HEIKIN_ASHI;
     }
  };

#endif // GANN_HILO_CALCULATOR_MQH
//+------------------------------------------------------------------+
