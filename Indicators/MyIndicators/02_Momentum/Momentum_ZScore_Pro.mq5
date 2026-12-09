//+------------------------------------------------------------------+
//|                                          Momentum_ZScore_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Enterprise Edition: 7-Zone Super-Thermal Palette, Chan O(1) & MTF Fast-Path
#property description "Standardized Price-Change Velocity (Momentum Z-Score) Oscillator."
#property description "Features 7-Zone Super-Thermal Palette, Synthetic HA, Configurable Step & MTF Fast-Path."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- Plot 0: Momentum Z-Score (7-Zone Super-Thermal Histogram / Line) ---
#property indicator_label1  "Momentum Z"
#property indicator_type1   DRAW_COLOR_HISTOGRAM
#property indicator_color1  clrDarkGray, clrLightSkyBlue, clrDeepSkyBlue, clrMidnightBlue, clrCoral, clrOrangeRed, clrDarkRed
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engine & Sync Daemon ---
#include <MyIncludes\Momentum_ZScore_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Visual Plot Style Enum
#ifndef ENUM_MZ_PLOT_STYLE_DEFINED
#define ENUM_MZ_PLOT_STYLE_DEFINED
enum ENUM_MZ_PLOT_STYLE
  {
   MZ_PLOT_HISTOGRAM,  // Colored Histogram (Zero-Centered)
   MZ_PLOT_LINE        // Colored Line
  };
#endif

//--- Color Logic Enum
#ifndef ENUM_MZ_COLOR_MODE_DEFINED
#define ENUM_MZ_COLOR_MODE_DEFINED
enum ENUM_MZ_COLOR_MODE
  {
   MZ_COLOR_THERMAL,   // 7-Zone Super-Thermal Sigma Palette
   MZ_COLOR_SIGN,      // 2-Zone Sign Split (Positive vs Negative)
   MZ_COLOR_SINGLE     // Uniform Single Color
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe      = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)

input group "=== Momentum Z-Score Core Settings ==="
input int                       InpZPeriod        = 50;                // Rolling Mean & StDev Window (Min: 3)
input int                       InpMomStep        = 1;                 // Price-Change Step Bars (1 = Bar-to-Bar)
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice    = PRICE_CLOSE_STD;   // Price Source (Standard / Synthetic HA)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Visual Settings & 7-Zone Thresholds (Sigma) ==="
input ENUM_MZ_PLOT_STYLE        InpPlotStyle      = MZ_PLOT_HISTOGRAM; // Plot Type (Histogram / Line)
input ENUM_MZ_COLOR_MODE        InpColorMode      = MZ_COLOR_THERMAL;  // Color Logic (7-Zone / Sign / Single)
input double                    InpLevelFlow      = 1.50;              // Flow Expansion Threshold (Sigma)
input double                    InpLevelClimax    = 2.00;              // Climax Threshold (Sigma)
input double                    InpLevelExtreme   = 2.50;              // Extreme Exhaustion Threshold (Sigma)
input ENUM_LINE_STYLE           InpLineStyle      = STYLE_SOLID;       // Line Style (Line Mode)
input int                       InpLineWidth      = 2;                 // Bar / Line Width
input color                     InpColorSingle    = clrDodgerBlue;     // Single-Color Mode Color
input color                     InpColorNeutral   = clrDarkGray;       // Zone 0: Equilibrium / Noise
input color                     InpColorBullFlow  = clrLightSkyBlue;   // Zone 1: Bullish Flow (+Flow .. +Climax)
input color                     InpColorBullClimax= clrDeepSkyBlue;    // Zone 2: Bullish Climax (+Climax .. +Extreme)
input color                     InpColorBullExt   = clrMidnightBlue;   // Zone 3: Bullish Extreme (>= +Extreme)
input color                     InpColorBearFlow  = clrCoral;          // Zone 4: Bearish Flow (-Climax .. -Flow)
input color                     InpColorBearClimax= clrOrangeRed;      // Zone 5: Bearish Climax (-Extreme .. -Climax)
input color                     InpColorBearExt   = clrDarkRed;        // Zone 6: Bearish Extreme (<= -Extreme)

input group "=== Reference Level Lines ==="
input bool                      InpShowRefLevels  = true;              // Display +/-Flow & +/-Climax Sigma Lines
input color                     InpLevelColor     = clrDarkGray;       // Reference Levels Color
input ENUM_LINE_STYLE           InpLevelStyle     = STYLE_DOT;         // Reference Levels Style

//--- Indicator Output Buffers ---
double BufferMomZ[];
double BufferMomZColor[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
double   h_res_z[], h_res_col[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation) ---
CMomentumZScoreCalculator g_calculator;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

//+------------------------------------------------------------------+
//| Helper: Map Z-Score Value to 7-Zone Super-Thermal Color Index    |
//+------------------------------------------------------------------+
double ResolveZColorIndex(const double z_val)
  {
   if(InpColorMode == MZ_COLOR_SINGLE || z_val == EMPTY_VALUE)
      return 0.0;

   if(InpColorMode == MZ_COLOR_SIGN)
      return (z_val >= 0.0) ? 2.0 : 5.0;

// 7-Zone Super-Thermal Matrix (§15.3)
   if(z_val >= InpLevelExtreme)
      return 3.0;
   if(z_val >= InpLevelClimax)
      return 2.0;
   if(z_val >= InpLevelFlow)
      return 1.0;
   if(z_val <= -InpLevelExtreme)
      return 6.0;
   if(z_val <= -InpLevelClimax)
      return 5.0;
   if(z_val <= -InpLevelFlow)
      return 4.0;

   return 0.0;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_data_ready    = false;
   g_data_synced   = false;
   g_htf_count     = 0;
   g_last_htf_time = 0;

// 1. Timeframe Resolution & Direction Guard
   g_calc_timeframe = InpTimeframe;
   if(g_calc_timeframe == PERIOD_CURRENT)
      g_calc_timeframe = (ENUM_TIMEFRAMES)Period();

   if(g_calc_timeframe < Period())
     {
      PrintFormat("Critical Error: Target timeframe (%s) must be >= current timeframe (%s).",
                  EnumToString(g_calc_timeframe), EnumToString(Period()));
      return INIT_PARAMETERS_INCORRECT;
     }
   g_is_mtf_mode = (g_calc_timeframe > Period());

// 2. Validate Core Inputs & Sigma Hierarchy
   if(InpZPeriod < 3 || InpMomStep < 1 ||
      InpLevelFlow <= 0.0 || InpLevelClimax <= InpLevelFlow || InpLevelExtreme <= InpLevelClimax)
     {
      Print("Critical Error: Invalid period, step, or sigma threshold hierarchy (require 0 < Flow < Climax < Extreme).");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers (Invariant 2-Buffer Layout across Histogram & Line)
   SetIndexBuffer(0, BufferMomZ,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferMomZColor, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(BufferMomZ,      false);
   ArraySetAsSeries(BufferMomZColor, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Dynamic Visual Styling
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, (InpPlotStyle == MZ_PLOT_HISTOGRAM) ? DRAW_COLOR_HISTOGRAM : DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 7);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, (InpColorMode == MZ_COLOR_SINGLE) ? InpColorSingle : InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorBullFlow);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorBullClimax);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 3, InpColorBullExt);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 4, InpColorBearFlow);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 5, InpColorBearClimax);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 6, InpColorBearExt);

   int draw_begin = g_is_mtf_mode ? 0 : (InpZPeriod + InpMomStep - 1);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, draw_begin);
   IndicatorSetInteger(INDICATOR_DIGITS, 3);

// 5. Reference Levels (+/-Flow, +/-Climax, plus 0.0 in Line mode per §15.2)
   if(InpShowRefLevels)
     {
      if(InpPlotStyle == MZ_PLOT_LINE)
        {
         IndicatorSetInteger(INDICATOR_LEVELS, 5);
         double ref_vals[5];
         ref_vals[0] =  InpLevelClimax;
         ref_vals[1] =  InpLevelFlow;
         ref_vals[2] =  0.0;
         ref_vals[3] = -InpLevelFlow;
         ref_vals[4] = -InpLevelClimax;

         for(int i = 0; i < 5; i++)
           {
            IndicatorSetDouble(INDICATOR_LEVELVALUE, i, ref_vals[i]);
            IndicatorSetInteger(INDICATOR_LEVELCOLOR, i, InpLevelColor);
            IndicatorSetInteger(INDICATOR_LEVELSTYLE, i, InpLevelStyle);
            IndicatorSetInteger(INDICATOR_LEVELWIDTH, i, 1);
           }
        }
      else
        {
         IndicatorSetInteger(INDICATOR_LEVELS, 4);
         double ref_vals[4];
         ref_vals[0] =  InpLevelClimax;
         ref_vals[1] =  InpLevelFlow;
         ref_vals[2] = -InpLevelFlow;
         ref_vals[3] = -InpLevelClimax;

         for(int i = 0; i < 4; i++)
           {
            IndicatorSetDouble(INDICATOR_LEVELVALUE, i, ref_vals[i]);
            IndicatorSetInteger(INDICATOR_LEVELCOLOR, i, InpLevelColor);
            IndicatorSetInteger(INDICATOR_LEVELSTYLE, i, InpLevelStyle);
            IndicatorSetInteger(INDICATOR_LEVELWIDTH, i, 1);
           }
        }
     }
   else
     {
      IndicatorSetInteger(INDICATOR_LEVELS, 0);
     }

// 6. Initialize Core Momentum Z-Score Engine
   if(!g_calculator.Init(InpZPeriod, InpMomStep, InpSourcePrice))
     {
      Print("Critical Error: Failed to initialize Momentum Z-Score Calculator.");
      return INIT_FAILED;
     }

   string ha_tag = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_str = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("Momentum Z%s%s(N%d, Step %d)", ha_tag, tf_str, InpZPeriod, InpMomStep);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "Momentum Z");

   if(g_is_mtf_mode)
      EventSetTimer(1);

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_is_mtf_mode)
      EventKillTimer();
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
   int required_bars = InpZPeriod + InpMomStep + 10;
   if(rates_total < required_bars)
      return 0;

   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(open,  false);
   ArraySetAsSeries(high,  false);
   ArraySetAsSeries(low,   false);
   ArraySetAsSeries(close, false);

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Chan O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, BufferMomZ);

      int start = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
      for(int i = start; i < rates_total; i++)
         BufferMomZColor[i] = ResolveZColorIndex(BufferMomZ[i]);

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (Two-Pointer Fast-Path)
//===================================================================
   int required_bars_mtf = required_bars + 10;
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, required_bars_mtf))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic HTF sync & Two-Pointer sweep
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars_mtf)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      g_htf_count = MathMin(htf_bars, 3000);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,    g_htf_count, 2048);
         ArrayResize(h_open,    g_htf_count, 2048);
         ArrayResize(h_high,    g_htf_count, 2048);
         ArrayResize(h_low,     g_htf_count, 2048);
         ArrayResize(h_close,   g_htf_count, 2048);
         ArrayResize(h_res_z,   g_htf_count, 2048);
         ArrayResize(h_res_col, g_htf_count, 2048);

         ArraySetAsSeries(h_time,    false);
         ArraySetAsSeries(h_open,    false);
         ArraySetAsSeries(h_high,    false);
         ArraySetAsSeries(h_low,     false);
         ArraySetAsSeries(h_close,   false);
         ArraySetAsSeries(h_res_z,   false);
         ArraySetAsSeries(h_res_col, false);
        }

      MqlRates htf_bulk[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk[i].time;
         h_open[i]  = htf_bulk[i].open;
         h_high[i]  = htf_bulk[i].high;
         h_low[i]   = htf_bulk[i].low;
         h_close[i] = htf_bulk[i].close;
        }

      g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_res_z);
      for(int i = 0; i < g_htf_count; i++)
         h_res_col[i] = ResolveZColorIndex(h_res_z[i]);

      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (Zero API calls!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferMomZ[i]      = EMPTY_VALUE;
            BufferMomZColor[i] = 0.0;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferMomZ[i]      = h_res_z[htf_ptr];
         BufferMomZColor[i] = h_res_col[htf_ptr];
        }

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH: Update strictly forming HTF candle in RAM (O(1))
   int live_idx = g_htf_count - 1;
   if(live_idx >= required_bars_mtf)
     {
      MqlRates htf_rate[1];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate) == 1)
        {
         h_time[live_idx]  = htf_rate[0].time;
         h_open[live_idx]  = htf_rate[0].open;
         h_high[live_idx]  = htf_rate[0].high;
         h_low[live_idx]   = htf_rate[0].low;
         h_close[live_idx] = htf_rate[0].close;

         g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_res_z);
         h_res_col[live_idx] = ResolveZColorIndex(h_res_z[live_idx]);
        }
     }

   int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
   if(first_bar_of_forming_htf < 0)
      first_bar_of_forming_htf = 0;
   if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
      first_bar_of_forming_htf++;

   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   if(start > first_bar_of_forming_htf)
      start = first_bar_of_forming_htf;

   double val_z   = h_res_z[live_idx];
   double val_col = h_res_col[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufferMomZ[i]      = val_z;
      BufferMomZColor[i] = val_col;
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = InpZPeriod + InpMomStep + 20;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
