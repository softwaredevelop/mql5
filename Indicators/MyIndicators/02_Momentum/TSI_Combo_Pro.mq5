//+------------------------------------------------------------------+
//|                                                TSI_Combo_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "4.00" // Enterprise Apex: Two-Pointer O(N) MTF, Lazy VWMA, CDivergenceEngine (TSI) & InstanceID
#property description "William Blau's True Strength Index (TSI) - Combined Tri-Plot Suite with VWMA Support."
#property description "Displays Oscillator Histogram, Main TSI Line, Signal Line & Non-Repainting Divergences."

#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   3

//--- Plot 0: Histogram (Oscillator Difference)
#property indicator_label1  "Oscillator"
#property indicator_type1   DRAW_HISTOGRAM
#property indicator_color1  clrSilver
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

//--- Plot 1: TSI Line (Main Double-Smoothed Momentum)
#property indicator_label2  "TSI"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrDodgerBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

//--- Plot 2: Signal Line
#property indicator_label3  "Signal"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrOrangeRed
#property indicator_style3  STYLE_SOLID
#property indicator_width3  1

//--- Included Engines & Core Tools
#include <MyIncludes\TSI_Calculator.mqh>
#include <MyIncludes\Divergence_Engine.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe          = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)
input int                       InpInstanceID         = 1;                 // Unique Indicator Instance ID

input group "=== TSI Core Settings ==="
input int                       InpSlowPeriod         = 25;                // Slow Momentum Period (First Smoothing)
input ENUM_MA_TYPE              InpSlowMAType         = EMA;               // Slow Smoothing MA Type (Supports VWMA)
input int                       InpFastPeriod         = 13;                // Fast Momentum Period (Second Smoothing)
input ENUM_MA_TYPE              InpFastMAType         = EMA;               // Fast Smoothing MA Type (Supports VWMA)
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice        = PRICE_CLOSE_STD;   // Price Source (Standard / HA)

input group "=== Signal Line Settings ==="
input int                       InpSignalPeriod       = 13;                // Signal Line Period
input ENUM_MA_TYPE              InpSignalMAType       = EMA;               // Signal Line MA Type (Supports VWMA)

input group "=== Indicator Levels ==="
input double                    InpLevelWallHigh      = 50.0;              // Extreme Climax Overbought (+50)
input double                    InpLevelExtrHigh      = 37.5;              // Strong Trend Overbought (+37.5)
input double                    InpLevelOverbought    = 25.0;              // Overbought Warning (+25)
input double                    InpLevelOversold      =-25.0;              // Oversold Warning (-25)
input double                    InpLevelExtrLow       =-37.5;              // Strong Trend Oversold (-37.5)
input double                    InpLevelWallLow       =-50.0;              // Extreme Climax Oversold (-50)
input color                     InpLevelColor         = clrSilver;         // Level Lines Color
input ENUM_LINE_STYLE           InpLevelStyle         = STYLE_DOT;         // Level Lines Style

input group "=== Divergence Engine Settings ==="
input bool                      InpEnableDivergence   = true;              // Enable Divergence Scanner (on TSI Line)
input ENUM_DIV_FILTER_MODE      InpDivMode            = DIV_FILTER_BOTH;   // Divergence Mode (Regular, Hidden, Both)
input int                       InpPivotLeftBars      = 5;                 // Pivot Left Confirmation Bars
input int                       InpPivotRightBars     = 3;                 // Pivot Right Confirmation Bars
input int                       InpMinDistance        = 5;                 // Min Pivot Distance (Bars)
input int                       InpMaxDistance        = 80;                // Max Pivot Distance (Bars)
input bool                      InpDrawSubwindowLines = true;              // Draw Divergence Lines on Subwindow
input bool                      InpDrawMainChartLines = true;              // Draw Divergence Lines on Main Price Chart

input group "=== Divergence Visual Settings ==="
input color                     InpColorRegBull       = clrMediumSeaGreen; // Regular Bullish Divergence Color
input color                     InpColorRegBear       = clrCrimson;        // Regular Bearish Divergence Color
input color                     InpColorHidBull       = clrDodgerBlue;     // Hidden Bullish Divergence Color
input color                     InpColorHidBear       = clrOrangeRed;      // Hidden Bearish Divergence Color
input int                       InpDivLineWidth       = 1;                 // Divergence Line Width
input ENUM_LINE_STYLE           InpDivLineStyle       = STYLE_DOT;         // Divergence Line Style

input group "=== Visual Settings - TSI Line ==="
input color                     InpColorTSI           = clrDodgerBlue;     // TSI Line Color
input ENUM_LINE_STYLE           InpStyleTSI           = STYLE_SOLID;       // TSI Line Style
input int                       InpWidthTSI           = 2;                 // TSI Line Width

input group "=== Visual Settings - Signal Line ==="
input color                     InpColorSignal        = clrOrangeRed;      // Signal Line Color
input ENUM_LINE_STYLE           InpStyleSignal        = STYLE_SOLID;       // Signal Line Style
input int                       InpWidthSignal        = 1;                 // Signal Line Width

input group "=== Visual Settings - Histogram ==="
input color                     InpColorOsc           = clrSilver;         // Histogram Color
input ENUM_LINE_STYLE           InpStyleOsc           = STYLE_SOLID;       // Histogram Style
input int                       InpWidthOsc           = 1;                 // Histogram Width

//--- Indicator Buffers ---
double    BufferOsc[];
double    BufferTSI[];
double    BufferSignal[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double    h_open[], h_high[], h_low[], h_close[];
double    h_vol[];
double    h_res_tsi[], h_res_signal[], h_res_osc[];
datetime  h_time[];

//--- Global Objects & State Management ---
CTSICalculator   *g_calculator = NULL;
CDivergenceEngine g_divergence_engine;

string          g_indicator_shortname = "";
string          g_prefix              = "";
bool            g_is_mtf_mode         = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_need_volume         = false;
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
         return false;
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
   g_need_volume       = (InpSlowMAType == VWMA || InpFastMAType == VWMA || InpSignalMAType == VWMA);

// 1. Resolve Timeframe and Validate Direction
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

// 2. Validate Core, Instance & Divergence Inputs
   if(InpSlowPeriod < 1 || InpFastPeriod < 1 || InpSignalPeriod < 1 ||
      InpInstanceID < 1 || InpPivotLeftBars < 1 || InpPivotRightBars < 1 ||
      InpMinDistance < 2 || InpMaxDistance <= InpMinDistance)
     {
      Print("Critical Error: Invalid TSI, Instance ID, or Divergence parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Buffers (No manual ArrayInitialize on bound buffers)
   SetIndexBuffer(0, BufferOsc,    INDICATOR_DATA);
   SetIndexBuffer(1, BufferTSI,    INDICATOR_DATA);
   SetIndexBuffer(2, BufferSignal, INDICATOR_DATA);

   ArraySetAsSeries(BufferOsc,    false);
   ArraySetAsSeries(BufferTSI,    false);
   ArraySetAsSeries(BufferSignal, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Configure Plot Visuals & Explicit Levels
   IndicatorSetInteger(INDICATOR_DIGITS, 2);

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,  DRAW_HISTOGRAM);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, InpColorOsc);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpStyleOsc);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpWidthOsc);

   PlotIndexSetInteger(1, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorTSI);
   PlotIndexSetInteger(1, PLOT_LINE_STYLE, InpStyleTSI);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, InpWidthTSI);

   PlotIndexSetInteger(2, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, InpColorSignal);
   PlotIndexSetInteger(2, PLOT_LINE_STYLE, InpStyleSignal);
   PlotIndexSetInteger(2, PLOT_LINE_WIDTH, InpWidthSignal);

   IndicatorSetInteger(INDICATOR_LEVELS, 6);
   double lvl_vals[6];
   lvl_vals[0] = InpLevelWallLow;
   lvl_vals[1] = InpLevelExtrLow;
   lvl_vals[2] = InpLevelOversold;
   lvl_vals[3] = InpLevelOverbought;
   lvl_vals[4] = InpLevelExtrHigh;
   lvl_vals[5] = InpLevelWallHigh;

   for(int lvl = 0; lvl < 6; lvl++)
     {
      IndicatorSetDouble(INDICATOR_LEVELVALUE, lvl, lvl_vals[lvl]);
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, lvl, InpLevelColor);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, lvl, InpLevelStyle);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, lvl, 1);
     }

// 5. Initialize Core Calculator & Divergence Engine
   if(InpSourcePrice <= PRICE_HA_CLOSE)
      g_calculator = new CTSICalculator_HA();
   else
      g_calculator = new CTSICalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID ||
      !g_calculator.Init(InpSlowPeriod, InpSlowMAType, InpFastPeriod, InpFastMAType, InpSignalPeriod, InpSignalMAType, InpSourcePrice))
     {
      Print("Critical Error: Failed to initialize TSI Calculator.");
      return INIT_FAILED;
     }

   if(InpEnableDivergence)
      g_divergence_engine.Init(InpPivotLeftBars, InpPivotRightBars, InpMinDistance, InpMaxDistance, InpDivMode);

   int tsi_begin = g_calculator.GetTSIStart();
   int osc_begin = g_calculator.GetOscStart();
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : osc_begin);
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : tsi_begin);
   PlotIndexSetInteger(2, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : osc_begin);

// 6. Deterministic Multi-Instance Shortname & Object Prefix
   string ha_tag   = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_str   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   string inst_str = (InpInstanceID > 1) ? StringFormat(" #%d", InpInstanceID) : "";
   g_indicator_shortname = StringFormat("TSI Combo%s%s(%d,%d,%d)%s",
                                        ha_tag, tf_str,
                                        InpSlowPeriod, InpFastPeriod, InpSignalPeriod, inst_str);
   IndicatorSetString(INDICATOR_SHORTNAME, g_indicator_shortname);

   PlotIndexSetString(0, PLOT_LABEL, "Oscillator");
   PlotIndexSetString(1, PLOT_LABEL, StringFormat("TSI(%d,%d)", InpSlowPeriod, InpFastPeriod));
   PlotIndexSetString(2, PLOT_LABEL, StringFormat("Signal(%d)", InpSignalPeriod));

   g_prefix = StringFormat("TSI_%I64d_%s_%d_%d_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpSlowPeriod,
                           InpFastPeriod,
                           InpSignalPeriod,
                           InpInstanceID);
   ObjectsDeleteAll(0, g_prefix);

// 7. Initialize Background Synchronization Timer (Only for MTF mode)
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
   if(CheckPointer(g_calculator) == POINTER_INVALID)
      return 0;

   int required_bars = g_calculator.GetRequiredWarmup() + 10;
   if(InpEnableDivergence)
      required_bars = MathMax(required_bars, g_calculator.GetTSIStart() + InpPivotLeftBars + InpPivotRightBars + 5);

   if(rates_total < required_bars)
      return 0;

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
      if(g_need_volume)
        {
         ArraySetAsSeries(tick_volume, false);
         ArraySetAsSeries(volume,      false);

         long volume_limit = (long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
         if(volume_limit > 0)
            g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, volume,
                                   BufferTSI, BufferSignal, BufferOsc);
         else
            g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, tick_volume,
                                   BufferTSI, BufferSignal, BufferOsc);
        }
      else
        {
         g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close,
                                BufferTSI, BufferSignal, BufferOsc);
        }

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

         if(ProcessAndDrawDivergences(div_start, rates_total, time, high, low, BufferTSI))
            g_divergences_ready = true;
        }

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, required_bars))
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
      if(htf_bars < required_bars)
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
         ArrayResize(h_res_tsi,    g_htf_count, 2048);
         ArrayResize(h_res_signal, g_htf_count, 2048);
         ArrayResize(h_res_osc,    g_htf_count, 2048);

         ArraySetAsSeries(h_time,       false);
         ArraySetAsSeries(h_open,       false);
         ArraySetAsSeries(h_high,       false);
         ArraySetAsSeries(h_low,        false);
         ArraySetAsSeries(h_close,      false);
         ArraySetAsSeries(h_res_tsi,    false);
         ArraySetAsSeries(h_res_signal, false);
         ArraySetAsSeries(h_res_osc,    false);

         if(g_need_volume)
           {
            ArrayResize(h_vol, g_htf_count, 2048);
            ArraySetAsSeries(h_vol, false);
           }
        }

      MqlRates htf_bulk_rates[];
      ArraySetAsSeries(htf_bulk_rates, false);
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }
      ArraySetAsSeries(htf_bulk_rates, false);

      long vol_limit = g_need_volume ? (long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) : 0;
      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk_rates[i].time;
         h_open[i]  = htf_bulk_rates[i].open;
         h_high[i]  = htf_bulk_rates[i].high;
         h_low[i]   = htf_bulk_rates[i].low;
         h_close[i] = htf_bulk_rates[i].close;
         if(g_need_volume)
            h_vol[i] = (vol_limit > 0 && htf_bulk_rates[i].real_volume > 0) ? (double)htf_bulk_rates[i].real_volume : (double)htf_bulk_rates[i].tick_volume;
        }

      if(g_need_volume)
         g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_vol,
                                h_res_tsi, h_res_signal, h_res_osc);
      else
         g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close,
                                h_res_tsi, h_res_signal, h_res_osc);

      g_data_ready = true;

      // TRUE MTF DIVERGENCES ON TSI LINE (Incremental on closed HTF bars)
      if(InpEnableDivergence)
        {
         bool need_div_reset = (prev_calculated == 0 || prev_htf_cnt == 0 || !g_divergences_ready || h_time[0] != g_first_htf_time);
         if(need_div_reset)
           {
            g_divergence_engine.Reset();
            ObjectsDeleteAll(0, g_prefix);
            g_first_htf_time    = h_time[0];
            g_divergences_ready = ProcessAndDrawDivergences(0, g_htf_count, h_time, h_high, h_low, h_res_tsi);
           }
         else
           {
            int div_start = MathMax(0, g_htf_count - 2);
            ProcessAndDrawDivergences(div_start, g_htf_count, h_time, h_high, h_low, h_res_tsi);
           }
        }

      // TWO-POINTER CHRONOLOGICAL SWEEP (O(N) Projection, Zero iBarShift API Calls!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferOsc[i]    = EMPTY_VALUE;
            BufferTSI[i]    = EMPTY_VALUE;
            BufferSignal[i] = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferOsc[i]    = h_res_osc[htf_ptr];
         BufferTSI[i]    = h_res_tsi[htf_ptr];
         BufferSignal[i] = h_res_signal[htf_ptr];
        }

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH: Update strictly forming HTF candle in RAM
   int live_idx = g_htf_count - 1;
   if(live_idx >= required_bars)
     {
      MqlRates htf_rate[1];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate) == 1)
        {
         h_time[live_idx]  = htf_rate[0].time;
         h_open[live_idx]  = htf_rate[0].open;
         h_high[live_idx]  = htf_rate[0].high;
         h_low[live_idx]   = htf_rate[0].low;
         h_close[live_idx] = htf_rate[0].close;

         if(g_need_volume)
           {
            long vol_limit = (long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
            h_vol[live_idx] = (vol_limit > 0 && htf_rate[0].real_volume > 0) ? (double)htf_rate[0].real_volume : (double)htf_rate[0].tick_volume;
            g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_vol,
                                   h_res_tsi, h_res_signal, h_res_osc);
           }
         else
           {
            g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close,
                                   h_res_tsi, h_res_signal, h_res_osc);
           }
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

   double osc_val = h_res_osc[live_idx];
   double tsi_val = h_res_tsi[live_idx];
   double sig_val = h_res_signal[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufferOsc[i]    = osc_val;
      BufferTSI[i]    = tsi_val;
      BufferSignal[i] = sig_val;
     }

// Retry divergence rendering on live ticks if subwindow binding was pending during TF switch
   if(InpEnableDivergence && !g_divergences_ready)
     {
      g_divergence_engine.Reset();
      ObjectsDeleteAll(0, g_prefix);
      g_first_htf_time    = h_time[0];
      g_divergences_ready = ProcessAndDrawDivergences(0, g_htf_count, h_time, h_high, h_low, h_res_tsi);
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = 60;
   if(CheckPointer(g_calculator) != POINTER_INVALID)
     {
      required_bars = g_calculator.GetRequiredWarmup() + 10;
      if(InpEnableDivergence)
         required_bars = MathMax(required_bars, g_calculator.GetTSIStart() + InpPivotLeftBars + InpPivotRightBars + 5);
     }
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
