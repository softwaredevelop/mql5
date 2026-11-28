//+------------------------------------------------------------------+
//|                                   Ehlers_Bands_PercentB_Pro.mq5  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.12" // Pure OnInit level management without redundant #property levels or level text clutter
#property description "Ehlers Bands %B Oscillator (Normalized 0.0 - 1.0 Ratio) with 0.5-Centered Histogram."
#property description "Supports RMS Residual & Classic StDev modes, Synthetic HA, and Two-Pointer MTF Fast-Path."

#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   1

//--- Plot 0: %B Main Line / 0.5-Centered Histogram2 ---
#property indicator_label1  "%B"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDarkGray, clrMediumSeaGreen, clrDodgerBlue, clrCoral, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\Ehlers_Bands_PercentB_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Visual Plot Style Enum
#ifndef ENUM_PB_PLOT_STYLE_DEFINED
#define ENUM_PB_PLOT_STYLE_DEFINED
enum ENUM_PB_PLOT_STYLE
  {
   PB_PLOT_LINE,       // Colored Line
   PB_PLOT_HISTOGRAM   // Colored Histogram (Centered at 0.5)
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe      = PERIOD_CURRENT;      // Calculation Timeframe (Current or HTF)

input group "=== Ehlers Bands Core Settings ==="
input ENUM_SMOOTHER_TYPE        InpCenterlineType = SUPERSMOOTHER;       // Centerline Smoother (SuperSmoother / UltimateSmoother)
input int                       InpSmoothPeriod   = 20;                  // Centerline Smoothing Period
input ENUM_EHLERS_BANDS_MODE    InpBandsMode      = BANDS_RMS_RESIDUAL;  // Dispersion Mode (RMS Residual vs Classic StDev)
input int                       InpBandPeriod     = 20;                  // Dispersion Lookback Period
input double                    InpMultiplier     = 2.0;                 // Deviation Multiplier
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice    = PRICE_CLOSE_STD;     // Price Source (Standard / HA)

input group "=== %B Zones & Visuals ==="
input ENUM_PB_PLOT_STYLE        InpPlotStyle      = PB_PLOT_LINE;        // Plot Type (Line / 0.5-Centered Histogram)
input ENUM_PB_COLOR_MODE        InpColorMode      = PB_COLOR_ZONES;      // Color Logic (5-Zone / Midline / Single)
input double                    InpOverboughtLvl  = 0.80;                // Overbought Zone Threshold (0.50 .. 1.00)
input double                    InpOversoldLvl    = 0.20;                // Oversold Zone Threshold (0.00 .. 0.50)
input ENUM_LINE_STYLE           InpLineStyle      = STYLE_SOLID;         // %B Line Style
input int                       InpLineWidth      = 2;                   // %B Line / Histogram Width
input color                     InpColorSingle    = clrDodgerBlue;       // Single-Color Mode Color
input color                     InpColorNeutral   = clrDarkGray;         // Zone Color: Equilibrium
input color                     InpColorBullZone  = clrMediumSeaGreen;   // Zone Color: Bullish Zone
input color                     InpColorBullBreak = clrDodgerBlue;       // Zone Color: Upper Band Breakout (>= 1.0)
input color                     InpColorBearZone  = clrCoral;            // Zone Color: Bearish Zone
input color                     InpColorBearBreak = clrCrimson;          // Zone Color: Lower Band Breakdown (<= 0.0)

input group "=== Overbought / Oversold Level Lines ==="
input bool                      InpShowOBOSLevels = true;                // Display Overbought & Oversold Level Lines
input color                     InpOBLevelColor   = clrMediumSeaGreen;   // Overbought Level Line Color
input color                     InpOSLevelColor   = clrCoral;            // Oversold Level Line Color
input ENUM_LINE_STYLE           InpOBOSStyle      = STYLE_DOT;           // OB/OS Level Lines Style

//--- Indicator Output Buffers ---
double BufferPB[];
double BufferBase[];
double BufferPBColor[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
double   h_res_pb[], h_res_color[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation, Zero Pointer Overhead) ---
CEhlersBandsPercentBCalculator g_calculator;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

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

// 2. Validate Threshold Inputs
   if(InpOversoldLvl < 0.0 || InpOversoldLvl > 0.5 || InpOverboughtLvl < 0.5 || InpOverboughtLvl > 1.0 || InpOversoldLvl >= InpOverboughtLvl)
     {
      Print("Critical Error: Thresholds must satisfy 0.0 <= Oversold <= 0.5 <= Overbought <= 1.0.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers (Adaptive to Line vs 0.5-Centered Histogram2)
   if(InpPlotStyle == PB_PLOT_HISTOGRAM)
     {
      SetIndexBuffer(0, BufferPB,      INDICATOR_DATA);
      SetIndexBuffer(1, BufferBase,    INDICATOR_DATA);
      SetIndexBuffer(2, BufferPBColor, INDICATOR_COLOR_INDEX);
      PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_HISTOGRAM2);
     }
   else
     {
      SetIndexBuffer(0, BufferPB,      INDICATOR_DATA);
      SetIndexBuffer(1, BufferPBColor, INDICATOR_COLOR_INDEX);
      SetIndexBuffer(2, BufferBase,    INDICATOR_CALCULATIONS);
      PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_LINE);
     }

   ArraySetAsSeries(BufferPB,      false);
   ArraySetAsSeries(BufferBase,    false);
   ArraySetAsSeries(BufferPBColor, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Dynamic Visual Styling
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 5);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, (InpColorMode == PB_COLOR_SINGLE) ? InpColorSingle : InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorBullZone);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorBullBreak);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 3, InpColorBearZone);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 4, InpColorBearBreak);

   int draw_begin = g_is_mtf_mode ? 0 : MathMax(InpSmoothPeriod, InpBandPeriod);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, draw_begin);
   IndicatorSetInteger(INDICATOR_DIGITS, 3);

// 5. Base Reference Levels (1.0, 0.5, 0.0) & Optional Overbought / Oversold Levels
   int total_levels = InpShowOBOSLevels ? 5 : 3;
   IndicatorSetInteger(INDICATOR_LEVELS, total_levels);

   double base_vals[3] = {1.0, 0.5, 0.0};
   for(int i = 0; i < 3; i++)
     {
      IndicatorSetDouble(INDICATOR_LEVELVALUE, i, base_vals[i]);
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, i, clrDarkGray);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, i, STYLE_DOT);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, i, 1);
     }

   if(InpShowOBOSLevels)
     {
      IndicatorSetDouble(INDICATOR_LEVELVALUE, 3, InpOverboughtLvl);
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, 3, InpOBLevelColor);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, 3, InpOBOSStyle);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, 3, 1);

      IndicatorSetDouble(INDICATOR_LEVELVALUE, 4, InpOversoldLvl);
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, 4, InpOSLevelColor);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, 4, InpOBOSStyle);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, 4, 1);
     }

// 6. Initialize Core %B Calculator Engine
   if(!g_calculator.Init(InpSmoothPeriod, InpBandPeriod, InpMultiplier,
                         InpCenterlineType, InpBandsMode, InpSourcePrice,
                         InpColorMode, InpOverboughtLvl, InpOversoldLvl))
     {
      Print("Critical Error: Failed to initialize Ehlers Bands %B Calculator.");
      return INIT_FAILED;
     }

   string smooth_str = (InpCenterlineType == SUPERSMOOTHER) ? "SS" : "US";
   string mode_str   = (InpBandsMode == BANDS_RMS_RESIDUAL) ? "RMS" : "StDev";
   string ha_tag     = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_str     = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("Ehlers Bands %%B %s%s%s(%d,%d x%.1f | %s)",
                                    smooth_str, ha_tag, tf_str, InpSmoothPeriod, InpBandPeriod, InpMultiplier, mode_str);

   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "%B");

// 7. Background MTF Sync Daemon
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
   int required_bars = MathMax(InpSmoothPeriod, InpBandPeriod) + 10;
   if(rates_total < required_bars)
      return 0;

// Enforce chronological indexing (0 = oldest bar)
   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(open,  false);
   ArraySetAsSeries(high,  false);
   ArraySetAsSeries(low,   false);
   ArraySetAsSeries(close, false);

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close,
                             BufferPB, BufferPBColor);

      if(InpPlotStyle == PB_PLOT_HISTOGRAM)
        {
         int base_start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
         for(int i = base_start; i < rates_total; i++)
            BufferBase[i] = (BufferPB[i] == EMPTY_VALUE) ? EMPTY_VALUE : 0.5;
        }

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   int required_bars_mtf = MathMax(InpSmoothPeriod, InpBandPeriod) + 15;
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, required_bars_mtf))
     {
      g_data_synced = false;
      return 0;
     }

   g_data_synced = true;

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic full history sync once
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars_mtf)
        {
         g_data_ready = false;
         return 0;
        }

      g_htf_count = MathMin(htf_bars, 3000);

      // Resize all HTF caching arrays with capacity reservation
      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,      g_htf_count, 2048);
         ArrayResize(h_open,      g_htf_count, 2048);
         ArrayResize(h_high,      g_htf_count, 2048);
         ArrayResize(h_low,       g_htf_count, 2048);
         ArrayResize(h_close,     g_htf_count, 2048);
         ArrayResize(h_res_pb,    g_htf_count, 2048);
         ArrayResize(h_res_color, g_htf_count, 2048);

         ArraySetAsSeries(h_time,      false);
         ArraySetAsSeries(h_open,      false);
         ArraySetAsSeries(h_high,      false);
         ArraySetAsSeries(h_low,       false);
         ArraySetAsSeries(h_close,     false);
         ArraySetAsSeries(h_res_pb,    false);
         ArraySetAsSeries(h_res_color, false);
        }

      // Single Atomic Bulk Rates Copy
      MqlRates htf_bulk_rates[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return 0;
        }

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk_rates[i].time;
         h_open[i]  = htf_bulk_rates[i].open;
         h_high[i]  = htf_bulk_rates[i].high;
         h_low[i]   = htf_bulk_rates[i].low;
         h_close[i] = htf_bulk_rates[i].close;
        }

      // Compute HTF %B on Clean HTF Domain
      g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close,
                             h_res_pb, h_res_color);
      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (Zero API calls, Nanosecond Execution!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];
      bool is_hist = (InpPlotStyle == PB_PLOT_HISTOGRAM);

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferPB[i]      = EMPTY_VALUE;
            BufferPBColor[i] = 0.0;
            if(is_hist)
               BufferBase[i] = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         double pb_val    = h_res_pb[htf_ptr];
         BufferPB[i]      = pb_val;
         BufferPBColor[i] = h_res_color[htf_ptr];
         if(is_hist)
            BufferBase[i] = (pb_val == EMPTY_VALUE) ? EMPTY_VALUE : 0.5;
        }

      return rates_total;
     }

   if(!g_data_ready)
      return 0;

// B) LIVE TICK FAST-PATH: Update forming candle strictly in RAM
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

         // Recompute strictly forming bar in RAM
         g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close,
                                h_res_pb, h_res_color);
        }
     }

// Binary Search for forming bar block start (Zero iBarShift API calls!)
   int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
   if(first_bar_of_forming_htf < 0)
      first_bar_of_forming_htf = 0;
   if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
      first_bar_of_forming_htf++;

   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   if(start > first_bar_of_forming_htf)
      start = first_bar_of_forming_htf;

   double val_pb    = h_res_pb[live_idx];
   double val_color = h_res_color[live_idx];
   bool   is_hist   = (InpPlotStyle == PB_PLOT_HISTOGRAM);
   double val_base  = (val_pb == EMPTY_VALUE) ? EMPTY_VALUE : 0.5;

   for(int i = start; i < rates_total; i++)
     {
      BufferPB[i]      = val_pb;
      BufferPBColor[i] = val_color;
      if(is_hist)
         BufferBase[i] = val_base;
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = MathMax(InpSmoothPeriod, InpBandPeriod) + 20;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
