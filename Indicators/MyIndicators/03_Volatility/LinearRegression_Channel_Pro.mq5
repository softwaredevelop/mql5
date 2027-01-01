//+------------------------------------------------------------------+
//|                                 LinearRegression_Channel_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.00" // Apex Edition: Centered OLS, HA cold-start fix, ghost-free static segment
#property description "Professional Linear Regression Channel (Straight Segment)."
#property description "Draws the regression centerline and parallel channel for the most recent N bars."

//--- Indicator Window and Plot Properties ---
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3

//--- Plot 1: Upper Channel
#property indicator_label1  "Upper"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_DOT
#property indicator_width1  1

//--- Plot 2: Lower Channel
#property indicator_label2  "Lower"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrDodgerBlue
#property indicator_style2  STYLE_DOT
#property indicator_width2  1

//--- Plot 3: Regression Line (Middle)
#property indicator_label3  "Regression"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrRed
#property indicator_style3  STYLE_SOLID
#property indicator_width3  2

#include <MyIncludes\LinearRegression_Calculator.mqh>

//--- Input Parameters (first 4 inputs preserve legacy iCustom() compatibility) ---
input group "=== Regression Settings ==="
input int                       InpRegressionPeriod = 100;                // Regression Window Period (bars, >= 2)
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice      = PRICE_CLOSE_STD;    // Applied Price Source (Standard or Heikin Ashi)
input ENUM_CHANNEL_MODE         InpChannelMode      = DEVIATION_STANDARD; // Channel Deviation Mode (Maximum is unscaled)
input double                    InpDeviations       = 2.0;                // StdDev Multiplier (> 0 for DEVIATION_STANDARD)

input group "=== Visual Settings ==="
input color                     InpColorUpper       = clrDodgerBlue;      // Upper Band Color
input color                     InpColorLower       = clrDodgerBlue;      // Lower Band Color
input color                     InpColorMiddle      = clrRed;             // Regression Line Color
input ENUM_LINE_STYLE           InpStyleBands       = STYLE_DOT;          // Channel Band Style
input ENUM_LINE_STYLE           InpStyleMiddle      = STYLE_SOLID;        // Regression Line Style
input int                       InpWidthBands       = 1;                  // Channel Band Width (1..5)
input int                       InpWidthMiddle      = 2;                  // Regression Line Width (1..5)

//--- Buffers ---
double BufferUpper[];
double BufferLower[];
double BufferMiddle[];

//--- Global State ---
CLinearRegressionCalculator *g_calculator          = NULL;
ENUM_APPLIED_PRICE           g_applied_price       = PRICE_CLOSE;
string                       g_indicator_shortname = "";

//+------------------------------------------------------------------+
//| Exact mapping from ENUM_APPLIED_PRICE_HA_ALL to MQL5 price enum  |
//| (Avoids off-by-one arithmetic mismatch with MQL5 1..7 constants) |
//+------------------------------------------------------------------+
ENUM_APPLIED_PRICE ResolveAppliedPrice(const ENUM_APPLIED_PRICE_HA_ALL source)
  {
   switch(source)
     {
      case PRICE_HA_CLOSE:
         return PRICE_CLOSE;
      case PRICE_HA_OPEN:
         return PRICE_OPEN;
      case PRICE_HA_HIGH:
         return PRICE_HIGH;
      case PRICE_HA_LOW:
         return PRICE_LOW;
      case PRICE_HA_MEDIAN:
         return PRICE_MEDIAN;
      case PRICE_HA_TYPICAL:
         return PRICE_TYPICAL;
      case PRICE_HA_WEIGHTED:
         return PRICE_WEIGHTED;
      default:
         return (ENUM_APPLIED_PRICE)source;
     }
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
// 1. Validate User Inputs
   if(InpRegressionPeriod < 2)
     {
      PrintFormat("Critical Error: InpRegressionPeriod (%d) must be >= 2.", InpRegressionPeriod);
      return INIT_PARAMETERS_INCORRECT;
     }

   if(InpChannelMode == DEVIATION_STANDARD && InpDeviations <= 0.0)
     {
      PrintFormat("Critical Error: InpDeviations (%.4f) must be > 0 in DEVIATION_STANDARD mode.", InpDeviations);
      return INIT_PARAMETERS_INCORRECT;
     }

   if(InpWidthBands < 1 || InpWidthBands > 5 || InpWidthMiddle < 1 || InpWidthMiddle > 5)
     {
      PrintFormat("Critical Error: Line widths must be within [1..5] (bands=%d, middle=%d).",
                  InpWidthBands, InpWidthMiddle);
      return INIT_PARAMETERS_INCORRECT;
     }

   g_applied_price = ResolveAppliedPrice(InpSourcePrice);

// 2. Bind Buffers (chronological ordering enforced)
   SetIndexBuffer(0, BufferUpper,  INDICATOR_DATA);
   SetIndexBuffer(1, BufferLower,  INDICATOR_DATA);
   SetIndexBuffer(2, BufferMiddle, INDICATOR_DATA);

   ArraySetAsSeries(BufferUpper,  false);
   ArraySetAsSeries(BufferLower,  false);
   ArraySetAsSeries(BufferMiddle, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, 0);
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, 0);
   PlotIndexSetInteger(2, PLOT_DRAW_BEGIN, 0);

// 3. Configure Visual Styling
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, InpColorUpper);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpStyleBands);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpWidthBands);

   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorLower);
   PlotIndexSetInteger(1, PLOT_LINE_STYLE, InpStyleBands);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, InpWidthBands);

   PlotIndexSetInteger(2, PLOT_LINE_COLOR, InpColorMiddle);
   PlotIndexSetInteger(2, PLOT_LINE_STYLE, InpStyleMiddle);
   PlotIndexSetInteger(2, PLOT_LINE_WIDTH, InpWidthMiddle);

   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

// 4. Allocate & Initialize Regression Engine
   if(InpSourcePrice <= PRICE_HA_CLOSE)
      g_calculator = new CLinearRegressionCalculator_HA();
   else
      g_calculator = new CLinearRegressionCalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID || g_calculator == NULL)
     {
      Print("Critical Error: Failed to allocate LinearRegression Calculator.");
      return INIT_FAILED;
     }

   if(!g_calculator.Init(InpRegressionPeriod, InpChannelMode, InpDeviations))
     {
      Print("Critical Error: Failed to initialize LinearRegression Calculator.");
      delete g_calculator;
      g_calculator = NULL;
      return INIT_PARAMETERS_INCORRECT;
     }

   const string ha_tag = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   if(InpChannelMode == DEVIATION_STANDARD)
      g_indicator_shortname = StringFormat("LinReg Channel%s(%d, %.2f)", ha_tag, InpRegressionPeriod, InpDeviations);
   else
      g_indicator_shortname = StringFormat("LinReg Channel%s(%d, MAX)", ha_tag, InpRegressionPeriod);

   IndicatorSetString(INDICATOR_SHORTNAME, g_indicator_shortname);
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(CheckPointer(g_calculator) != POINTER_INVALID && g_calculator != NULL)
     {
      delete g_calculator;
      g_calculator = NULL;
     }
  }

//+------------------------------------------------------------------+
//| Custom Indicator Calculation Loop                                |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   if(rates_total < InpRegressionPeriod ||
      CheckPointer(g_calculator) == POINTER_INVALID || g_calculator == NULL)
      return 0;

// Chronological alignment enforcement before any loop
   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(open,  false);
   ArraySetAsSeries(high,  false);
   ArraySetAsSeries(low,   false);
   ArraySetAsSeries(close, false);

// Full buffer clear strictly on cold start or history shrink (prevents ghost 0.0 vertical lines)
   if(prev_calculated <= 0 || prev_calculated > rates_total)
     {
      ArrayInitialize(BufferUpper,  EMPTY_VALUE);
      ArrayInitialize(BufferLower,  EMPTY_VALUE);
      ArrayInitialize(BufferMiddle, EMPTY_VALUE);
      g_calculator.ResetState();
     }

// Engine handles O(N_period) centered OLS evaluation and clears stale preceding bars
   g_calculator.CalculateStaticChannel(rates_total, open, high, low, close, g_applied_price,
                                       BufferMiddle, BufferUpper, BufferLower);

   return rates_total;
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
