//+------------------------------------------------------------------+
//|                            Ehlers_Channel_PercentC_Calculator.mqh|
//|      DSP Engine for Ehlers Channel %C Oscillator (0.0 - 1.0)     |
//|      VERSION 1.00: Composition over CEhlersChannelCalculator     |
//|                    Zero-Copy Price Access & O(1) Live Tick       |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef EHLERS_CHANNEL_PERCENTC_CALCULATOR_MQH
#define EHLERS_CHANNEL_PERCENTC_CALCULATOR_MQH

#include <MyIncludes\Ehlers_Channel_Calculator.mqh>

//--- %C Color Mode Enum
#ifndef ENUM_PC_COLOR_MODE_DEFINED
#define ENUM_PC_COLOR_MODE_DEFINED
enum ENUM_PC_COLOR_MODE
  {
   PC_COLOR_ZONES,         // 5-Zone Thermal / Breakout Coloring
   PC_COLOR_TREND_MID,     // 2-Zone Midline (0.50) Equilibrium Split
   PC_COLOR_SINGLE         // Uniform Single Color
  };
#endif

//+==================================================================+
//| HELPER CLASS 1: CEhlersSmootherPriceAccessor                     |
//| Purpose: Exposes O(1) lookup of CEhlersSmootherCalculator's      |
//|          single-pass prepared m_price[] array without copying.   |
//+==================================================================+
class CEhlersSmootherPriceAccessor : public CEhlersSmootherCalculator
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
//| HELPER CLASS 2: CEhlersChannelPriceAccessor                      |
//| Purpose: Overrides CreateCalculators() factory to inject         |
//|          CEhlersSmootherPriceAccessor without altering           |
//|          Ehlers_Channel_Calculator.mqh.                          |
//+==================================================================+
class CEhlersChannelPriceAccessor : public CEhlersChannelCalculator
  {
private:
   CEhlersSmootherPriceAccessor *m_price_smoother_ref; // Non-owning typed alias to m_smoother_calc

protected:
   virtual void      CreateCalculators(void) override
     {
      if(CheckPointer(m_smoother_calc) != POINTER_INVALID && m_smoother_calc != NULL)
        {
         delete m_smoother_calc;
         m_smoother_calc      = NULL;
         m_price_smoother_ref = NULL;
        }
      if(CheckPointer(m_atr_calc) != POINTER_INVALID && m_atr_calc != NULL)
        {
         delete m_atr_calc;
         m_atr_calc = NULL;
        }

      m_price_smoother_ref = new CEhlersSmootherPriceAccessor();
      m_smoother_calc      = m_price_smoother_ref;

      if(m_atr_source == ATR_SOURCE_HEIKIN_ASHI)
         m_atr_calc = new CATRCalculator_HA();
      else
         m_atr_calc = new CATRCalculator();
     }

public:
                     CEhlersChannelPriceAccessor(void) : m_price_smoother_ref(NULL) {}
   virtual          ~CEhlersChannelPriceAccessor(void)
     {
      // Base ~CEhlersChannelCalculator() owns and deletes m_smoother_calc
      m_price_smoother_ref = NULL;
     }

   double            GetPriceAt(const int index) const
     {
      if(CheckPointer(m_price_smoother_ref) == POINTER_INVALID || m_price_smoother_ref == NULL)
         return EMPTY_VALUE;
      return m_price_smoother_ref.GetPriceAt(index);
     }
  };

//+==================================================================+
//| CLASS: CEhlersChannelPercentCCalculator                          |
//+==================================================================+
class CEhlersChannelPercentCCalculator
  {
private:
   //--- Embedded Composition Engine
   CEhlersChannelPriceAccessor m_channel_engine;

   //--- Zone & Color Configuration
   ENUM_PC_COLOR_MODE          m_color_mode;
   double                      m_ob_threshold;
   double                      m_os_threshold;

   //--- Persistent Working Registers (Instance-Scoped)
   double                      m_middle[];
   double                      m_upper[];
   double                      m_lower[];

   double                      ResolveColorIndex(const double pc_val) const;

public:
                     CEhlersChannelPercentCCalculator(void);
                    ~CEhlersChannelPercentCCalculator(void) {}

   bool                      Init(const int period,
                                  const ENUM_SMOOTHER_TYPE smoother_type,
                                  const int atr_period,
                                  const double multiplier,
                                  const ENUM_ATR_SOURCE atr_source,
                                  const ENUM_APPLIED_PRICE_HA_ALL price_source,
                                  const ENUM_PC_COLOR_MODE color_mode,
                                  const double ob_threshold,
                                  const double os_threshold);

   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &pc_buffer[], double &color_buffer[]);

   int                       GetWarmupBars(void) const { return m_channel_engine.GetWarmupBars(); }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CEhlersChannelPercentCCalculator::CEhlersChannelPercentCCalculator(void) : m_color_mode(PC_COLOR_ZONES),
   m_ob_threshold(0.80),
   m_os_threshold(0.20)
  {
   ArraySetAsSeries(m_middle, false);
   ArraySetAsSeries(m_upper,  false);
   ArraySetAsSeries(m_lower,  false);
  }

//+------------------------------------------------------------------+
//| Resolve Color Index from Normalized %C Value                     |
//+------------------------------------------------------------------+
double CEhlersChannelPercentCCalculator::ResolveColorIndex(const double pc_val) const
  {
   if(m_color_mode == PC_COLOR_SINGLE)
      return 0.0;

   if(m_color_mode == PC_COLOR_TREND_MID)
      return (pc_val >= 0.5) ? 1.0 : 3.0;

// PC_COLOR_ZONES:
// 0 = Neutral (os < pc < ob)
// 1 = Bullish Zone (ob <= pc < 1.0)
// 2 = Bullish Breakout (pc >= 1.0)
// 3 = Bearish Zone (0.0 < pc <= os)
// 4 = Bearish Breakdown (pc <= 0.0)
   if(pc_val >= 1.0)
      return 2.0;
   if(pc_val >= m_ob_threshold)
      return 1.0;
   if(pc_val <= 0.0)
      return 4.0;
   if(pc_val <= m_os_threshold)
      return 3.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CEhlersChannelPercentCCalculator::Init(const int period,
      const ENUM_SMOOTHER_TYPE smoother_type,
      const int atr_period,
      const double multiplier,
      const ENUM_ATR_SOURCE atr_source,
      const ENUM_APPLIED_PRICE_HA_ALL price_source,
      const ENUM_PC_COLOR_MODE color_mode,
      const double ob_threshold,
      const double os_threshold)
  {
   if(!m_channel_engine.Init(period, smoother_type, atr_period, multiplier, atr_source, price_source))
      return false;

   m_color_mode   = color_mode;
   m_ob_threshold = MathMax(0.5, MathMin(1.0, ob_threshold));
   m_os_threshold = MathMin(0.5, MathMax(0.0, os_threshold));

   return true;
  }

//+------------------------------------------------------------------+
//| Main Incremental Calculation (O(1) Live Tick Pipeline)           |
//+------------------------------------------------------------------+
void CEhlersChannelPercentCCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &pc_buffer[], double &color_buffer[])
  {
   int warmup = GetWarmupBars();
   if(rates_total <= warmup)
      return;

// Ensure capacity of internal working registers
   if(ArraySize(m_middle) != rates_total)
     {
      ArrayResize(m_middle, rates_total, 2048);
      ArrayResize(m_upper,  rates_total, 2048);
      ArrayResize(m_lower,  rates_total, 2048);

      ArraySetAsSeries(m_middle, false);
      ArraySetAsSeries(m_upper,  false);
      ArraySetAsSeries(m_lower,  false);
     }

// 1. Compute underlying Ehlers ATR Channel incrementally (Note argument order: middle, upper, lower!)
   m_channel_engine.Calculate(rates_total, prev_calculated, open, high, low, close,
                              m_middle, m_upper, m_lower);

// 2. Clean pre-warmup zones strictly on fresh calculation
   if(prev_calculated == 0)
     {
      int clear_limit = MathMin(warmup, rates_total);
      for(int i = 0; i < clear_limit; i++)
        {
         pc_buffer[i]    = EMPTY_VALUE;
         color_buffer[i] = 0.0;
        }
     }

   int start_index = (prev_calculated == 0) ? 0 : (prev_calculated - 1);
   int loop_start  = MathMax(warmup, start_index);

// 3. Compute Normalized %C Ratio (0.0 - 1.0) and Color Index
   for(int i = loop_start; i < rates_total; i++)
     {
      double price = m_channel_engine.GetPriceAt(i);
      double up    = m_upper[i];
      double lo    = m_lower[i];

      if(price == EMPTY_VALUE || up == EMPTY_VALUE || lo == EMPTY_VALUE)
        {
         pc_buffer[i]    = EMPTY_VALUE;
         color_buffer[i] = 0.0;
         continue;
        }

      double width = up - lo;
      if(width <= 1.0e-12)
        {
         pc_buffer[i]    = EMPTY_VALUE;
         color_buffer[i] = 0.0;
         continue;
        }

      double pc_val   = (price - lo) / width;
      pc_buffer[i]    = pc_val;
      color_buffer[i] = ResolveColorIndex(pc_val);
     }
  }

#endif // EHLERS_CHANNEL_PERCENTC_CALCULATOR_MQH
//+------------------------------------------------------------------+