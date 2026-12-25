//+------------------------------------------------------------------+
//|                                          DMIStochastic_Pro.mq5   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "4.10" // Added Central CDivergenceEngine (%K), InpInstanceID Isolation & Polarity Guard
#property description "Barbara Star's DMI Stochastic Oscillator with Two-Pointer MTF Fast-Path & Non-Repainting Divergences."
#property description "Combines Directional Movement with Stochastic normalization & Standard / Heikin Ashi support."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   2

#property indicator_minimum 0
#property indicator_maximum 100

//--- Plot 0: DMI Stoch %K (Main Line)
#property indicator_label1  "%K"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Plot 1: DMI Stoch %D (Signal Line)
#property indicator_label2  "%D"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrCoral
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1

//--- Included Engines & Core Tools
#include <MyIncludes\DMIStochastic_Calculator.mqh>
#include <MyIncludes\Divergence_Engine.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES      InpTimeframe          = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)
input int                  InpInstanceID         = 1;                 // Unique Indicator Instance ID

input group "=== DMI & Stochastic Settings ==="
input ENUM_CANDLE_SOURCE   InpCandleSource       = CANDLE_STANDARD;   // Candle Source (Standard / HA)
input ENUM_DMI_OSC_TYPE    InpOscType            = OSC_PDI_MINUS_NDI; // Oscillator Formula (+DI - -DI)
input int                  InpDMIPeriod          = 10;                // DMI Smoothing Period
input int                  InpFastKPeriod        = 10;                // Stochastic %K Lookback Period
input int                  InpSlowKPeriod        = 3;                 // Stochastic %K Slowing Period
input ENUM_MA_TYPE         InpStochMethod        = SMA;               // Smoothing Method for %K
input int                  InpSmoothPeriod       = 3;                 // Stochastic %D Period (Signal)
input ENUM_MA_TYPE         InpSignalMethod       = SMA;               // Smoothing Method for %D

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Indicator Levels (0-100 Range) ==="
input double               InpLevelExtrHigh      = 90.0;              // Extreme Overbought Level
input double               InpLevelHigh          = 80.0;              // Overbought Warning Level
input double               InpLevelMid           = 50.0;              // Equilibrium Level
input double               InpLevelLow           = 20.0;              // Oversold Warning Level
input double               InpLevelExtrLow       = 10.0;              // Extreme Oversold Level
input color                InpLevelColor         = clrSilver;         // Level Lines Color
input ENUM_LINE_STYLE      InpLevelStyle         = STYLE_DOT;         // Level Lines Style

input group "=== Divergence Engine Settings ==="
input bool                 InpEnableDivergence   = true;              // Enable Divergence Scanner (on %K)
input ENUM_DIV_FILTER_MODE InpDivMode            = DIV_FILTER_BOTH;   // Divergence Mode (Regular, Hidden, Both)
input int                  InpPivotLeftBars      = 5;                 // Pivot Left Confirmation Bars
input int                  InpPivotRightBars     = 3;                 // Pivot Right Confirmation Bars
input int                  InpMinDistance        = 5;                 // Min Pivot Distance (Bars)
input int                  InpMaxDistance        = 80;                // Max Pivot Distance (Bars)
input bool                 InpDrawSubwindowLines = true;              // Draw Divergence Lines on Subwindow
input bool                 InpDrawMainChartLines = true;              // Draw Divergence Lines on Main Price Chart

input group "=== Divergence Visual Settings ==="
input color                InpColorRegBull       = clrMediumSeaGreen; // Regular Bullish Divergence Color
input color                InpColorRegBear       = clrCrimson;        // Regular Bearish Divergence Color
input color                InpColorHidBull       = clrDodgerBlue;     // Hidden Bullish Divergence Color
input color                InpColorHidBear       = clrOrangeRed;      // Hidden Bearish Divergence Color
input int                  InpDivLineWidth       = 1;                 // Divergence Line Width
input ENUM_LINE_STYLE      InpDivLineStyle       = STYLE_DOT;         // Divergence Line Style

input group "=== Visual Settings ==="
input color                InpColorK             = clrDodgerBlue;     // %K Line Color
input ENUM_LINE_STYLE      InpStyleK             = STYLE_SOLID;       // %K Line Style
input int                  InpWidthK             = 2;                 // %K Line Width

input color                InpColorD             = clrCoral;          // %D Line Color
input ENUM_LINE_STYLE      InpStyleD             = STYLE_SOLID;       // %D Line Style
input int                  InpWidthD             = 1;                 // %D Line Width

//--- Indicator Buffers ---
double    BufferK[];
double    BufferD[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double    h_open[], h_high[], h_low[], h_close[];
long      h_vol[];
double    h_res_k[], h_res_d[];
datetime  h_time[];

//--- Global Objects & State Management ---
CDMIStochasticCalculator *g_calculator = NULL;
CDivergenceEngine         g_divergence_engine;

string          g_indicator_shortname = "";
string          g_prefix              = "";
bool            g_is_mtf_mode         = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_need_volume         = false;
bool            g_div_active          = false;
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
   if(!g_div_active)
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
   g_need_volume       = (InpStochMethod == VWMA || InpSignalMethod == VWMA);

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
   if(InpDMIPeriod < 1 || InpFastKPeriod < 1 || InpSlowKPeriod < 1 || InpSmoothPeriod < 1 ||
      InpInstanceID < 1 || InpPivotLeftBars < 1 || InpPivotRightBars < 1 ||
      InpMinDistance < 2 || InpMaxDistance <= InpMinDistance)
     {
      Print("Critical Error: Invalid DMI Stochastic, Instance ID, or Divergence parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// Polarity Shield: Inverted oscillator (-DI - +DI) violates standard price/oscillator divergence polarity
   g_div_active = InpEnableDivergence;
   if(g_div_active && InpOscType == OSC_NDI_MINUS_PDI)
     {
      Print("DMIStochastic_Pro Warning: Divergence scanner disabled automatically in OSC_NDI_MINUS_PDI (inverted polarity) mode.");
      g_div_active = false;
     }

// 3. Bind Output Buffers
   SetIndexBuffer(0, BufferK, INDICATOR_DATA);
   SetIndexBuffer(1, BufferD, INDICATOR_DATA);

   ArraySetAsSeries(BufferK, false);
   ArraySetAsSeries(BufferD, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Configure Plot Visuals & Explicit Levels
   IndicatorSetInteger(INDICATOR_DIGITS, 2);
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM, 100.0);

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, InpColorK);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpStyleK);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpWidthK);

   PlotIndexSetInteger(1, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorD);
   PlotIndexSetInteger(1, PLOT_LINE_STYLE, InpStyleD);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, InpWidthD);

   IndicatorSetInteger(INDICATOR_LEVELS, 5);
   double lvl_vals[5];
   lvl_vals[0] = InpLevelExtrLow;
   lvl_vals[1] = InpLevelLow;
   lvl_vals[2] = InpLevelMid;
   lvl_vals[3] = InpLevelHigh;
   lvl_vals[4] = InpLevelExtrHigh;

   for(int lvl = 0; lvl < 5; lvl++)
     {
      IndicatorSetDouble(INDICATOR_LEVELVALUE, lvl, lvl_vals[lvl]);
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, lvl, InpLevelColor);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, lvl, InpLevelStyle);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, lvl, 1);
     }

// 5. Initialize Core Calculator & Divergence Engine
   if(InpCandleSource == CANDLE_HEIKIN_ASHI)
      g_calculator = new CDMIStochasticCalculator_HA();
   else
      g_calculator = new CDMIStochasticCalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID ||
      !g_calculator.Init(InpDMIPeriod, InpFastKPeriod, InpSlowKPeriod, InpSmoothPeriod, InpStochMethod, InpSignalMethod, InpOscType))
     {
      Print("Critical Error: Failed to create or initialize DMI Stochastic Calculator.");
      return INIT_FAILED;
     }

   if(g_div_active)
      g_divergence_engine.Init(InpPivotLeftBars, InpPivotRightBars, InpMinDistance, InpMaxDistance, InpDivMode);

   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : g_calculator.GetDrawBeginK());
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : g_calculator.GetDrawBeginD());

// 6. Deterministic Multi-Instance Shortname & Object Prefix
   string ha_tag   = (InpCandleSource == CANDLE_HEIKIN_ASHI) ? " HA" : "";
   string tf_str   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   string inst_str = (InpInstanceID > 1) ? StringFormat(" #%d", InpInstanceID) : "";
   g_indicator_shortname = StringFormat("DMI Stoch%s%s(%d,%d,%d,%d)%s",
                                        ha_tag, tf_str,
                                        InpDMIPeriod, InpFastKPeriod, InpSlowKPeriod, InpSmoothPeriod, inst_str);
   IndicatorSetString(INDICATOR_SHORTNAME, g_indicator_shortname);

   PlotIndexSetString(0, PLOT_LABEL, StringFormat("%%K(%d,%d,%d)", InpDMIPeriod, InpFastKPeriod, InpSlowKPeriod));
   PlotIndexSetString(1, PLOT_LABEL, StringFormat("%%D(%d)", InpSmoothPeriod));

   g_prefix = StringFormat("DMISTOCH_%I64d_%s_%d_%d_%d_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpDMIPeriod,
                           InpFastKPeriod,
                           InpSlowKPeriod,
                           InpSmoothPeriod,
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

   int required_bars = g_calculator.GetDrawBeginD() + 10;
   if(g_div_active)
      required_bars = MathMax(required_bars, g_calculator.GetDrawBeginK() + InpPivotLeftBars + InpPivotRightBars + 5);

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
            g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, volume, BufferK, BufferD);
         else
            g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, tick_volume, BufferK, BufferD);
        }
      else
        {
         g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, BufferK, BufferD);
        }

      if(g_div_active)
        {
         int div_start = (prev_calculated > 0 && g_divergences_ready) ? MathMax(0, prev_calculated - 2) : 0;
         if(prev_calculated == 0)
           {
            g_divergence_engine.Reset();
            ObjectsDeleteAll(0, g_prefix);
            g_divergences_ready = false;
            div_start = 0;
           }

         if(ProcessAndDrawDivergences(div_start, rates_total, time, high, low, BufferK))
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
         ArrayResize(h_time,  g_htf_count, 2048);
         ArrayResize(h_open,  g_htf_count, 2048);
         ArrayResize(h_high,  g_htf_count, 2048);
         ArrayResize(h_low,   g_htf_count, 2048);
         ArrayResize(h_close, g_htf_count, 2048);
         ArrayResize(h_res_k, g_htf_count, 2048);
         ArrayResize(h_res_d, g_htf_count, 2048);

         ArraySetAsSeries(h_time,  false);
         ArraySetAsSeries(h_open,  false);
         ArraySetAsSeries(h_high,  false);
         ArraySetAsSeries(h_low,   false);
         ArraySetAsSeries(h_close, false);
         ArraySetAsSeries(h_res_k, false);
         ArraySetAsSeries(h_res_d, false);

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
            h_vol[i] = (vol_limit > 0 && htf_bulk_rates[i].real_volume > 0) ? (long)htf_bulk_rates[i].real_volume : htf_bulk_rates[i].tick_volume;
        }

      if(g_need_volume)
         g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_vol, h_res_k, h_res_d);
      else
         g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_res_k, h_res_d);

      g_data_ready = true;

      // TRUE MTF DIVERGENCES ON %K (Incremental on closed HTF bars)
      if(g_div_active)
        {
         bool need_div_reset = (prev_calculated == 0 || prev_htf_cnt == 0 || !g_divergences_ready || h_time[0] != g_first_htf_time);
         if(need_div_reset)
           {
            g_divergence_engine.Reset();
            ObjectsDeleteAll(0, g_prefix);
            g_first_htf_time    = h_time[0];
            g_divergences_ready = ProcessAndDrawDivergences(0, g_htf_count, h_time, h_high, h_low, h_res_k);
           }
         else
           {
            int div_start = MathMax(0, g_htf_count - 2);
            ProcessAndDrawDivergences(div_start, g_htf_count, h_time, h_high, h_low, h_res_k);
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
            BufferK[i] = EMPTY_VALUE;
            BufferD[i] = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferK[i] = h_res_k[htf_ptr];
         BufferD[i] = h_res_d[htf_ptr];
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
            h_vol[live_idx] = (vol_limit > 0 && htf_rate[0].real_volume > 0) ? (long)htf_rate[0].real_volume : htf_rate[0].tick_volume;
            g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_vol, h_res_k, h_res_d);
           }
         else
           {
            g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_res_k, h_res_d);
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

   double k_val = h_res_k[live_idx];
   double d_val = h_res_d[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufferK[i] = k_val;
      BufferD[i] = d_val;
     }

// Retry divergence rendering on live ticks if subwindow binding was pending during TF switch
   if(g_div_active && !g_divergences_ready)
     {
      g_divergence_engine.Reset();
      ObjectsDeleteAll(0, g_prefix);
      g_first_htf_time    = h_time[0];
      g_divergences_ready = ProcessAndDrawDivergences(0, g_htf_count, h_time, h_high, h_low, h_res_k);
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = 50;
   if(CheckPointer(g_calculator) != POINTER_INVALID)
     {
      required_bars = g_calculator.GetDrawBeginD() + 10;
      if(g_div_active)
         required_bars = MathMax(required_bars, g_calculator.GetDrawBeginK() + InpPivotLeftBars + InpPivotRightBars + 5);
     }
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
