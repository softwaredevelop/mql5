//+------------------------------------------------------------------+
//|                                         ChaosWeightedRSI_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "4.00" // Multi-Method CFractalEngine v2.00 (Sevcik Canonical/Brownian & Ehlers Box-Counting)
#property description "Chaos Weighted RSI with Multi-Method Fractal Engine, Modular Signal MA, MTF Fast-Path & Non-Repainting Divergences."

//--- Indicator Window and Plot Properties ---
#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   2

#property indicator_minimum 0.0
#property indicator_maximum 100.0
#property indicator_level1  30.0
#property indicator_level2  50.0
#property indicator_level3  70.0
#property indicator_levelcolor clrSilver
#property indicator_levelstyle STYLE_DOT

//--- Plot 1: WRSI Line (Invariant DRAW_COLOR_LINE: Buffers 0 & 1) ---
#property indicator_label1  "Chaos Weighted RSI"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDodgerBlue, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Plot 2: Optional Moving Average Signal Line (Buffer 2) ---
#property indicator_label2  "Signal Line"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrMagenta
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\ChaosWeightedRSI_Calculator.mqh>
#include <MyIncludes\MovingAverage_Engine.mqh>
#include <MyIncludes\Divergence_Engine.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Enum for WRSI Line Coloring Mode ---
#ifndef ENUM_WRSI_COLOR_MODE_DEFINED
#define ENUM_WRSI_COLOR_MODE_DEFINED
enum ENUM_WRSI_COLOR_MODE
  {
   WRSI_COLOR_MONOCHROME,   // Monochrome (Single Color)
   WRSI_COLOR_BULL_BEAR     // Dual Color (Bull > 50 / Bear <= 50)
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe          = PERIOD_CURRENT;        // Calculation Timeframe (Current or HTF)
input int                       InpInstanceID         = 1;                     // Unique Indicator Instance ID

input group "=== RSI & Chaos Settings ==="
input int                       InpRSILength          = 14;                    // Base RSI Length
input ENUM_FDI_METHOD           InpFDIMethod          = FDI_CANONICAL_SEVCIK;  // Fractal Dimension Method (Sevcik / Ehlers)
input int                       InpDisorderLength     = 20;                    // Disorder Lookback (FDI Period)
input double                    InpSensitivity        = 1.0;                   // Chaos Dampening Sensitivity (0.1 - 5.0)
input ENUM_APPLIED_PRICE_HA_ALL InpPriceSource        = PRICE_CLOSE_STD;       // Applied Price (Standard / Heikin Ashi)
input int                       InpHistoryBars        = 1000;                  // History Bars Limit (0 = Full Chart)

input group "=== Signal Line Settings & Visuals ==="
input bool                      InpShowSignal         = false;                 // Display Signal Line (Optional)
input int                       InpSignalPeriod       = 9;                     // Signal Smoothing Period
input ENUM_MA_TYPE              InpSignalType         = EMA;                   // Signal Line MA Type (Engine Standard)
input color                     InpColorSignal        = clrMagenta;            // Signal Line Color
input ENUM_LINE_STYLE           InpStyleSignal        = STYLE_SOLID;           // Signal Line Style
input int                       InpWidthSignal        = 2;                     // Signal Line Width

input group "=== Divergence Engine Settings ==="
input bool                      InpEnableDivergence   = true;                  // Enable Divergence Scanner
input ENUM_DIV_FILTER_MODE      InpDivMode            = DIV_FILTER_BOTH;       // Divergence Mode (Regular, Hidden, Both)
input int                       InpPivotLeftBars      = 5;                     // Pivot Left Confirmation Bars
input int                       InpPivotRightBars     = 3;                     // Pivot Right Confirmation Bars
input int                       InpMinDistance        = 5;                     // Min Pivot Distance (Bars)
input int                       InpMaxDistance        = 120;                   // Max Pivot Distance (Bars)
input bool                      InpDrawSubwindowLines = true;                  // Draw Divergence Lines on WRSI Subwindow
input bool                      InpDrawMainChartLines = true;                  // Draw Divergence Lines on Main Price Chart

input group "=== Divergence Visual Settings ==="
input color                     InpColorRegBull       = clrMediumSeaGreen;     // Regular Bullish Divergence Color
input color                     InpColorRegBear       = clrCrimson;            // Regular Bearish Divergence Color
input color                     InpColorHidBull       = clrDodgerBlue;         // Hidden Bullish Divergence Color
input color                     InpColorHidBear       = clrOrangeRed;          // Hidden Bearish Divergence Color
input int                       InpDivLineWidth       = 1;                     // Divergence Line Width
input ENUM_LINE_STYLE           InpDivLineStyle       = STYLE_DOT;             // Divergence Line Style

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Visual Settings (Core WRSI Line) ==="
input ENUM_WRSI_COLOR_MODE      InpColorMode          = WRSI_COLOR_MONOCHROME; // WRSI Coloring Mode
input color                     InpColorRSI           = clrDodgerBlue;         // Monochrome Line Color
input color                     InpColorBull          = clrMediumSeaGreen;     // Bullish Line Color (> 50)
input color                     InpColorBear          = clrCrimson;            // Bearish Line Color (<= 50)
input ENUM_LINE_STYLE           InpStyleRSI           = STYLE_SOLID;           // WRSI Line Style
input int                       InpWidthRSI           = 2;                     // WRSI Line Width

//--- Indicator Output Buffers ---
double BufferWRSI[];
double BufferWRSIColor[];
double BufferSignal[];

//--- Volume Cache (Lazy populated only for VWMA) ---
double g_double_volume[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
double   h_double_vol[];
double   h_res_wrsi[];
double   h_res_sig[];
datetime h_time[];

//--- Stack-Embedded Engines & State Management (Zero-Heap) ---
CChaosWeightedRSI_Calculator g_calc;
CMovingAverageCalculator     g_signal_calculator;
CDivergenceEngine            g_divergence_engine;

string          g_indicator_shortname = "";
string          g_prefix              = "";
bool            g_is_mtf_mode         = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready          = false;
bool            g_data_synced         = false;
int             g_htf_count           = 0;
datetime        g_last_htf_time       = 0;
datetime        g_first_htf_time      = 0;
bool            g_divergences_ready   = false;

//+------------------------------------------------------------------+
//| Helper: Draw / Upsert Divergence Trendline                       |
//+------------------------------------------------------------------+
void DrawDivergenceLine(const string name, const int window,
                        const datetime t1, const double val1,
                        const datetime t2, const double val2,
                        const color c, const ENUM_LINE_STYLE style, const int width)
  {
   string obj_name = g_prefix + name;
   if(ObjectFind(0, obj_name) < 0)
     {
      ObjectCreate(0, obj_name, OBJ_TREND, window, t1, val1, t2, val2);
      ObjectSetInteger(0, obj_name, OBJPROP_RAY_RIGHT,  false);
      ObjectSetInteger(0, obj_name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, obj_name, OBJPROP_SELECTED,   false);
      ObjectSetInteger(0, obj_name, OBJPROP_HIDDEN,     true);
      ObjectSetInteger(0, obj_name, OBJPROP_BACK,       true);
     }
   else
     {
      ObjectMove(0, obj_name, 0, t1, val1);
      ObjectMove(0, obj_name, 1, t2, val2);
     }

   ObjectSetInteger(0, obj_name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, obj_name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, obj_name, OBJPROP_WIDTH, width);
  }

//+------------------------------------------------------------------+
//| Helper: Locate Current Indicator's Exact Subwindow               |
//+------------------------------------------------------------------+
int GetSubwindow(void)
  {
// 0-parameter ChartWindowFind() directly returns THIS indicator's exact subwindow index
   int subwin = ChartWindowFind();
   if(subwin < 0 && g_indicator_shortname != "")
      subwin = ChartWindowFind(0, g_indicator_shortname);
   return subwin;
  }

//+------------------------------------------------------------------+
//| Helper: Scan Closed Bars via CDivergenceEngine & Draw Lines      |
//+------------------------------------------------------------------+
bool ProcessAndDrawDivergences(const int start_bar, const int total_bars,
                               const datetime &time_arr[], const double &high_arr[],
                               const double &low_arr[], const double &osc_arr[])
  {
   if(!InpEnableDivergence)
      return true;

   int subwin = -1;
   if(InpDrawSubwindowLines)
     {
      subwin = GetSubwindow();
      if(subwin <= 0)
         return false; // Retry on next tick if subwindow binding is pending
     }

   bool drew_any = false;

   for(int i = start_bar; i < total_bars - 1; i++)
     {
      SDivergenceEvent div_event;
      if(g_divergence_engine.ProcessBar(i, total_bars, time_arr, high_arr, low_arr, osc_arr, div_event))
        {
         color  line_color = clrGray;
         string type_str   = "";

         switch(div_event.type)
           {
            case DIV_REGULAR_BULLISH:
               line_color = InpColorRegBull;
               type_str   = "RegBull";
               break;
            case DIV_REGULAR_BEARISH:
               line_color = InpColorRegBear;
               type_str   = "RegBear";
               break;
            case DIV_HIDDEN_BULLISH:
               line_color = InpColorHidBull;
               type_str   = "HidBull";
               break;
            case DIV_HIDDEN_BEARISH:
               line_color = InpColorHidBear;
               type_str   = "HidBear";
               break;
            default:
               break;
           }

         string tag = StringFormat("%s_%I64d", type_str, (long)div_event.curr_pivot.time);

         if(InpDrawSubwindowLines && subwin > 0)
           {
            DrawDivergenceLine("Osc_" + tag, subwin,
                               div_event.prev_pivot.time, div_event.prev_pivot.osc_value,
                               div_event.curr_pivot.time, div_event.curr_pivot.osc_value,
                               line_color, InpDivLineStyle, InpDivLineWidth);
            drew_any = true;
           }

         if(InpDrawMainChartLines)
           {
            DrawDivergenceLine("Price_" + tag, 0,
                               div_event.prev_pivot.time, div_event.prev_pivot.price,
                               div_event.curr_pivot.time, div_event.curr_pivot.price,
                               line_color, InpDivLineStyle, InpDivLineWidth);
            drew_any = true;
           }
        }
     }

   if(drew_any)
      ChartRedraw(0);

   return true;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_data_ready        = false;
   g_data_synced       = false;
   g_htf_count         = 0;
   g_last_htf_time     = 0;
   g_first_htf_time    = 0;
   g_divergences_ready = false;

// 1. Resolve Timeframe & Validate Direction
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

// 2. Validate Core, Signal & Divergence Inputs
   int min_fdi = (InpFDIMethod == FDI_EHLERS_CLASSIC) ? 2 : 5;
   if(InpRSILength < 2 || InpDisorderLength < min_fdi || InpSensitivity <= 0.0 ||
      InpHistoryBars < 0 || InpSignalPeriod < 1 || InpInstanceID < 1 ||
      InpPivotLeftBars < 1 || InpPivotRightBars < 1 ||
      InpMinDistance < 2 || InpMaxDistance <= InpMinDistance)
     {
      Print("Critical Error: Invalid Chaos Weighted RSI, FDI, Signal, or Divergence parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers (Invariant 2-Buffer Color Plot + 1-Buffer Signal)
   SetIndexBuffer(0, BufferWRSI,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferWRSIColor, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, BufferSignal,    INDICATOR_DATA);

   ArraySetAsSeries(BufferWRSI,      false);
   ArraySetAsSeries(BufferWRSIColor, false);
   ArraySetAsSeries(BufferSignal,    false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Initialize Core Engines
   if(!g_calc.Init(InpRSILength, InpDisorderLength, InpSensitivity, InpPriceSource, InpFDIMethod))
     {
      Print("Critical Error: Failed to initialize CChaosWeightedRSI_Calculator.");
      return INIT_FAILED;
     }

   if(InpShowSignal && !g_signal_calculator.Init(InpSignalPeriod, InpSignalType))
     {
      Print("Critical Error: Failed to initialize CMovingAverageCalculator for Signal Line.");
      return INIT_FAILED;
     }

   if(InpEnableDivergence)
      g_divergence_engine.Init(InpPivotLeftBars, InpPivotRightBars, InpMinDistance, InpMaxDistance, InpDivMode);

   int eff_fdi = g_calc.GetEffectiveFDIPeriod();

// 5. Configure Plot Visuals & Explicit Levels
   IndicatorSetInteger(INDICATOR_DIGITS, 2);
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM, 100.0);

   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, 30.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, 50.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2, 70.0);
   for(int lvl = 0; lvl < 3; lvl++)
     {
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, lvl, clrSilver);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, lvl, STYLE_DOT);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, lvl, 1);
     }

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,  DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpStyleRSI);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpWidthRSI);
   PlotIndexSetString(0,  PLOT_LABEL,      StringFormat("CWRSI(%d,%d)", InpRSILength, eff_fdi));

   if(InpColorMode == WRSI_COLOR_MONOCHROME)
     {
      PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 1);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorRSI);
     }
   else
     {
      PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 2);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorBull);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorBear);
     }

   if(!InpShowSignal)
     {
      PlotIndexSetInteger(1, PLOT_DRAW_TYPE, DRAW_NONE);
     }
   else
     {
      PlotIndexSetInteger(1, PLOT_DRAW_TYPE,  DRAW_LINE);
      PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorSignal);
      PlotIndexSetInteger(1, PLOT_LINE_STYLE, InpStyleSignal);
      PlotIndexSetInteger(1, PLOT_LINE_WIDTH, InpWidthSignal);
     }
   PlotIndexSetString(1, PLOT_LABEL, StringFormat("Signal(%d)", InpSignalPeriod));

// 6. Deterministic Multi-Instance Shortname & Object Prefix
   string fdi_tag = "";
   if(InpFDIMethod == FDI_EHLERS_CLASSIC)
      fdi_tag = " [Ehlers]";
   else
      if(InpFDIMethod == FDI_NORMALIZED_BROWNIAN)
         fdi_tag = " [Brownian]";
      else
         if(InpFDIMethod == FDI_RETAIL_CLASSIC)
            fdi_tag = " [Retail]";

   string ha_str   = (InpPriceSource <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_str   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   string inst_str = (InpInstanceID > 1) ? StringFormat(" #%d", InpInstanceID) : "";
   g_indicator_shortname = StringFormat("Chaos Weighted RSI%s%s%s(%d,%d)%s",
                                        fdi_tag, ha_str, tf_str, InpRSILength, eff_fdi, inst_str);
   IndicatorSetString(INDICATOR_SHORTNAME, g_indicator_shortname);

   g_prefix = StringFormat("CWRSI_%I64d_%s_%d_%d_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpRSILength,
                           eff_fdi,
                           (int)InpFDIMethod,
                           InpInstanceID);
   ObjectsDeleteAll(0, g_prefix);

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

   ObjectsDeleteAll(0, g_prefix);
   ChartRedraw(0);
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
   int warmup        = g_calc.GetWarmupBars();
   int required_bars = warmup + InpPivotLeftBars + InpPivotRightBars + 5;
   if(rates_total < required_bars)
      return 0;

   ArraySetAsSeries(time,        false);
   ArraySetAsSeries(open,        false);
   ArraySetAsSeries(high,        false);
   ArraySetAsSeries(low,         false);
   ArraySetAsSeries(close,       false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume,      false);

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      int start_sync = (prev_calculated > 0) ? prev_calculated - 1 : 0;

      // 1. Compute Chaos-Weighted RSI
      g_calc.Calculate(rates_total, prev_calculated, open, high, low, close, BufferWRSI, InpHistoryBars);

      // 2. Assign Color Index Buffer (O(1) on live ticks)
      if(InpColorMode == WRSI_COLOR_MONOCHROME)
        {
         for(int i = start_sync; i < rates_total; i++)
            BufferWRSIColor[i] = 0.0;
        }
      else
        {
         for(int i = start_sync; i < rates_total; i++)
           {
            double val = BufferWRSI[i];
            BufferWRSIColor[i] = (val != EMPTY_VALUE && val <= 50.0) ? 1.0 : 0.0;
           }
        }

      int actual_start = warmup;
      if(InpHistoryBars > 0 && prev_calculated == 0)
        {
         int limit_start = rates_total - InpHistoryBars;
         if(limit_start > actual_start)
            actual_start = limit_start;
        }

      // 3. Compute Optional Signal MA Line (Lazy Volume Conversion for VWMA Only)
      if(InpShowSignal)
        {
         if(InpSignalType == VWMA)
           {
            if(ArraySize(g_double_volume) != rates_total)
              {
               ArrayResize(g_double_volume, rates_total, 2048);
               ArraySetAsSeries(g_double_volume, false);
              }

            long volume_limit = (long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
            if(volume_limit > 0)
              {
               for(int i = start_sync; i < rates_total; i++)
                  g_double_volume[i] = (double)volume[i];
              }
            else
              {
               for(int i = start_sync; i < rates_total; i++)
                  g_double_volume[i] = (double)tick_volume[i];
              }

            g_signal_calculator.CalculateOnArray(rates_total, prev_calculated, BufferWRSI, g_double_volume, BufferSignal, actual_start);
           }
         else
           {
            g_signal_calculator.CalculateOnArray(rates_total, prev_calculated, BufferWRSI, BufferSignal, actual_start);
           }
        }
      else
        {
         for(int i = start_sync; i < rates_total; i++)
            BufferSignal[i] = EMPTY_VALUE;
        }

      // 4. Process Native Chart Divergences via Central Engine
      if(InpEnableDivergence)
        {
         int div_start = (prev_calculated > 0 && g_divergences_ready) ? MathMax(0, prev_calculated - 2) : 0;
         if(prev_calculated == 0)
           {
            g_divergence_engine.Reset();
            ObjectsDeleteAll(0, g_prefix);
            g_divergences_ready = false;
            div_start = 0;
           }

         if(ProcessAndDrawDivergences(div_start, rates_total, time, high, low, BufferWRSI))
            g_divergences_ready = true;
        }

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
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

// A) HTF Bar Closure / Startup: Perform atomic bulk history sync
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars_mtf)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      int prev_htf_cnt = g_htf_count;
      g_htf_count = MathMin(htf_bars, 3000);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,       g_htf_count, 2048);
         ArrayResize(h_open,       g_htf_count, 2048);
         ArrayResize(h_high,       g_htf_count, 2048);
         ArrayResize(h_low,        g_htf_count, 2048);
         ArrayResize(h_close,      g_htf_count, 2048);
         ArrayResize(h_double_vol, g_htf_count, 2048);
         ArrayResize(h_res_wrsi,   g_htf_count, 2048);
         ArrayResize(h_res_sig,    g_htf_count, 2048);

         ArraySetAsSeries(h_time,       false);
         ArraySetAsSeries(h_open,       false);
         ArraySetAsSeries(h_high,       false);
         ArraySetAsSeries(h_low,        false);
         ArraySetAsSeries(h_close,      false);
         ArraySetAsSeries(h_double_vol, false);
         ArraySetAsSeries(h_res_wrsi,   false);
         ArraySetAsSeries(h_res_sig,    false);
        }

      MqlRates htf_bulk_rates[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      bool need_vol = (InpShowSignal && InpSignalType == VWMA);
      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk_rates[i].time;
         h_open[i]  = htf_bulk_rates[i].open;
         h_high[i]  = htf_bulk_rates[i].high;
         h_low[i]   = htf_bulk_rates[i].low;
         h_close[i] = htf_bulk_rates[i].close;
         if(need_vol)
            h_double_vol[i] = (htf_bulk_rates[i].real_volume > 0) ? (double)htf_bulk_rates[i].real_volume : (double)htf_bulk_rates[i].tick_volume;
        }

      g_calc.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_res_wrsi, InpHistoryBars);

      if(InpShowSignal)
        {
         int htf_actual_start = (InpHistoryBars > 0) ? MathMax(warmup, g_htf_count - InpHistoryBars) : warmup;
         if(need_vol)
            g_signal_calculator.CalculateOnArray(g_htf_count, 0, h_res_wrsi, h_double_vol, h_res_sig, htf_actual_start);
         else
            g_signal_calculator.CalculateOnArray(g_htf_count, 0, h_res_wrsi, h_res_sig, htf_actual_start);
        }

      g_data_ready = true;

      // TRUE MTF DIVERGENCES (Incremental on closed HTF bars)
      if(InpEnableDivergence)
        {
         bool need_div_reset = (prev_calculated == 0 || prev_htf_cnt == 0 || !g_divergences_ready || h_time[0] != g_first_htf_time);
         if(need_div_reset)
           {
            g_divergence_engine.Reset();
            ObjectsDeleteAll(0, g_prefix);
            g_first_htf_time    = h_time[0];
            g_divergences_ready = ProcessAndDrawDivergences(0, g_htf_count, h_time, h_high, h_low, h_res_wrsi);
           }
         else
           {
            int div_start = MathMax(0, g_htf_count - 2);
            ProcessAndDrawDivergences(div_start, g_htf_count, h_time, h_high, h_low, h_res_wrsi);
           }
        }

      // TWO-POINTER CHRONOLOGICAL SWEEP (O(N) Projection)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferWRSI[i]      = EMPTY_VALUE;
            BufferWRSIColor[i] = 0.0;
            BufferSignal[i]    = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         double val = h_res_wrsi[htf_ptr];
         BufferWRSI[i]      = val;
         BufferWRSIColor[i] = (InpColorMode == WRSI_COLOR_BULL_BEAR && val != EMPTY_VALUE && val <= 50.0) ? 1.0 : 0.0;
         BufferSignal[i]    = InpShowSignal ? h_res_sig[htf_ptr] : EMPTY_VALUE;
        }

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH: Update forming HTF candle strictly in RAM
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

         g_calc.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_res_wrsi, InpHistoryBars);

         if(InpShowSignal)
           {
            int htf_actual_start = (InpHistoryBars > 0) ? MathMax(warmup, g_htf_count - InpHistoryBars) : warmup;
            if(InpSignalType == VWMA)
              {
               h_double_vol[live_idx] = (htf_rate[0].real_volume > 0) ? (double)htf_rate[0].real_volume : (double)htf_rate[0].tick_volume;
               g_signal_calculator.CalculateOnArray(g_htf_count, g_htf_count, h_res_wrsi, h_double_vol, h_res_sig, htf_actual_start);
              }
            else
              {
               g_signal_calculator.CalculateOnArray(g_htf_count, g_htf_count, h_res_wrsi, h_res_sig, htf_actual_start);
              }
           }
        }
     }

// Instant O(log N) Binary Search for Forming HTF Block Start
   int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
   if(first_bar_of_forming_htf < 0)
      first_bar_of_forming_htf = 0;
   if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
      first_bar_of_forming_htf++;

   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   if(start > first_bar_of_forming_htf)
      start = first_bar_of_forming_htf;

   double wrsi_val = h_res_wrsi[live_idx];
   double wrsi_col = (InpColorMode == WRSI_COLOR_BULL_BEAR && wrsi_val != EMPTY_VALUE && wrsi_val <= 50.0) ? 1.0 : 0.0;
   double sig_val  = InpShowSignal ? h_res_sig[live_idx] : EMPTY_VALUE;

   for(int i = start; i < rates_total; i++)
     {
      BufferWRSI[i]      = wrsi_val;
      BufferWRSIColor[i] = wrsi_col;
      BufferSignal[i]    = sig_val;
     }

// Retry divergence rendering on live ticks if subwindow binding was pending during TF switch
   if(InpEnableDivergence && !g_divergences_ready)
     {
      g_divergence_engine.Reset();
      ObjectsDeleteAll(0, g_prefix);
      g_first_htf_time    = h_time[0];
      g_divergences_ready = ProcessAndDrawDivergences(0, g_htf_count, h_time, h_high, h_low, h_res_wrsi);
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int warmup            = g_calc.GetWarmupBars();
   int required_bars_mtf = warmup + InpPivotLeftBars + InpPivotRightBars + 15;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars_mtf, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
