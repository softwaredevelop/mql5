//+------------------------------------------------------------------+
//|                              Ehlers_Bands_PercentB_Calculator.mqh|
//|      DSP Engine for Ehlers Bands %B Oscillator (0.0 - 1.0)       |
//|      VERSION 1.10: Streamlined Engine without Signal Filter      |
//|                    Zero-Copy Price Access & O(1) Live Tick       |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.10"

#ifndef EHLERS_BANDS_PERCENTB_CALCULATOR_MQH
#define EHLERS_BANDS_PERCENTB_CALCULATOR_MQH

#include <MyIncludes\Ehlers_Bands_Calculator.mqh>

//--- %B Color Mode Enum
#ifndef ENUM_PB_COLOR_MODE_DEFINED
#define ENUM_PB_COLOR_MODE_DEFINED
enum ENUM_PB_COLOR_MODE
  {
   PB_COLOR_ZONES,         // 5-Zone Thermal / Breakout Coloring
   PB_COLOR_TREND_MID,     // 2-Zone Midline (0.50) Equilibrium Split
   PB_COLOR_SINGLE         // Uniform Single Color
  };
#endif

//+==================================================================+
//| HELPER CLASS: CEhlersBandsPriceAccessor                          |
//| Purpose: Single-level protected accessor exposing O(1) price     |
//|          lookup without modifying Ehlers_Bands_Calculator.mqh    |
//|          and without O(N) ArrayCopy overhead on live ticks.      |
//+==================================================================+
class CEhlersBandsPriceAccessor : public CEhlersBandsCalculator
  {
public:
   double            GetPriceAt(const int index) const
     {
      if(index < 0 || index >= ArraySize(m_price))
         return EMPTY_VALUE;
      return m_price[index];
     }
  };

//+==================================================================+
//| CLASS: CEhlersBandsPercentBCalculator                            |
//+==================================================================+
class CEhlersBandsPercentBCalculator
  {
private:
   //--- Embedded Composition Engine
   CEhlersBandsPriceAccessor m_bands_engine;

   //--- Zone & Color Configuration
   ENUM_PB_COLOR_MODE        m_color_mode;
   double                    m_ob_threshold;
   double                    m_os_threshold;

   //--- Persistent Working Registers (Instance-Scoped)
   double                    m_upper[];
   double                    m_lower[];
   double                    m_middle[];

   double                    ResolveColorIndex(const double pb_val) const;

public:
                     CEhlersBandsPercentBCalculator(void);
                    ~CEhlersBandsPercentBCalculator(void) {}

   bool                      Init(const int smooth_period,
                                  const int band_period,
                                  const double multiplier,
                                  const ENUM_SMOOTHER_TYPE smoother_type,
                                  const ENUM_EHLERS_BANDS_MODE bands_mode,
                                  const ENUM_APPLIED_PRICE_HA_ALL price_source,
                                  const ENUM_PB_COLOR_MODE color_mode,
                                  const double ob_threshold,
                                  const double os_threshold);

   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &pb_buffer[], double &color_buffer[]);

   int                       GetWarmupBars(void) const { return m_bands_engine.GetWarmupBars(); }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CEhlersBandsPercentBCalculator::CEhlersBandsPercentBCalculator(void) : m_color_mode(PB_COLOR_ZONES),
   m_ob_threshold(0.80),
   m_os_threshold(0.20)
  {
   ArraySetAsSeries(m_upper,  false);
   ArraySetAsSeries(m_lower,  false);
   ArraySetAsSeries(m_middle, false);
  }

//+------------------------------------------------------------------+
//| Resolve Color Index from Normalized %B Value                     |
//+------------------------------------------------------------------+
double CEhlersBandsPercentBCalculator::ResolveColorIndex(const double pb_val) const
  {
   if(m_color_mode == PB_COLOR_SINGLE)
      return 0.0;

   if(m_color_mode == PB_COLOR_TREND_MID)
      return (pb_val >= 0.5) ? 1.0 : 3.0;

// PB_COLOR_ZONES:
// 0 = Neutral (os < pb < ob)
// 1 = Bullish Zone (ob <= pb < 1.0)
// 2 = Bullish Breakout (pb >= 1.0)
// 3 = Bearish Zone (0.0 < pb <= os)
// 4 = Bearish Breakdown (pb <= 0.0)
   if(pb_val >= 1.0)
      return 2.0;
   if(pb_val >= m_ob_threshold)
      return 1.0;
   if(pb_val <= 0.0)
      return 4.0;
   if(pb_val <= m_os_threshold)
      return 3.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CEhlersBandsPercentBCalculator::Init(const int smooth_period,
      const int band_period,
      const double multiplier,
      const ENUM_SMOOTHER_TYPE smoother_type,
      const ENUM_EHLERS_BANDS_MODE bands_mode,
      const ENUM_APPLIED_PRICE_HA_ALL price_source,
      const ENUM_PB_COLOR_MODE color_mode,
      const double ob_threshold,
      const double os_threshold)
  {
   if(!m_bands_engine.Init(smooth_period, band_period, multiplier, smoother_type, bands_mode, price_source))
      return false;

   m_color_mode   = color_mode;
   m_ob_threshold = MathMax(0.5, MathMin(1.0, ob_threshold));
   m_os_threshold = MathMin(0.5, MathMax(0.0, os_threshold));

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Calculation (O(1) Live Tick Pipeline)           |
//+------------------------------------------------------------------+
void CEhlersBandsPercentBCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &pb_buffer[], double &color_buffer[])
  {
   int warmup = GetWarmupBars();
   if(rates_total <= warmup)
      return;

// Ensure capacity of internal working registers
   if(ArraySize(m_upper) != rates_total)
     {
      ArrayResize(m_upper,  rates_total, 2048);
      ArrayResize(m_lower,  rates_total, 2048);
      ArrayResize(m_middle, rates_total, 2048);

      ArraySetAsSeries(m_upper,  false);
      ArraySetAsSeries(m_lower,  false);
      ArraySetAsSeries(m_middle, false);
     }

// 1. Compute underlying Ehlers Volatility Bands incrementally
   m_bands_engine.Calculate(rates_total, prev_calculated, open, high, low, close,
                            m_upper, m_lower, m_middle);

// 2. Clean pre-warmup zones strictly on fresh calculation
   if(prev_calculated == 0)
     {
      int clear_limit = MathMin(warmup, rates_total);
      for(int i = 0; i < clear_limit; i++)
        {
         pb_buffer[i]    = EMPTY_VALUE;
         color_buffer[i] = 0.0;
        }
     }

   int start_index = (prev_calculated == 0) ? 0 : (prev_calculated - 1);
   int loop_start  = MathMax(warmup, start_index);

// 3. Compute Normalized %B Ratio (0.0 - 1.0) and Color Index
   for(int i = loop_start; i < rates_total; i++)
     {
      double price = m_bands_engine.GetPriceAt(i);
      double up    = m_upper[i];
      double lo    = m_lower[i];

      if(price == EMPTY_VALUE || up == EMPTY_VALUE || lo == EMPTY_VALUE)
        {
         pb_buffer[i]    = EMPTY_VALUE;
         color_buffer[i] = 0.0;
         continue;
        }

      double width = up - lo;
      if(width <= 1.0e-12)
        {
         pb_buffer[i]    = EMPTY_VALUE;
         color_buffer[i] = 0.0;
         continue;
        }

      double pb_val   = (price - lo) / width;
      pb_buffer[i]    = pb_val;
      color_buffer[i] = ResolveColorIndex(pb_val);
     }
  }

#endif // EHLERS_BANDS_PERCENTB_CALCULATOR_MQH
//+------------------------------------------------------------------+