//+------------------------------------------------------------------+
//|                                                       ADX_Pro.mq5|
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "4.00" // Enterprise Apex: Atomic CopyRates, Two-Pointer O(N) MTF Sweep & Strict Level Guards
#property description "Professional ADX & DMI Suite by Welles Wilder with Zero-Lag Two-Pointer MTF Fast-Path."
#property description "Features state-safe incremental FMA calculation and Standard / Heikin Ashi candle routing."

#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   3

//--- Plot 0: ADX line (Main Trend Strength)
#property indicator_label1  "ADX"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Plot 1: +DI line (Positive Directional Indicator)
#property indicator_label2  "+DI"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOliveDrab
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1

//--- Plot 2: -DI line (Negative Directional Indicator)
#property indicator_label3  "-DI"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrTomato
#property indicator_style3  STYLE_SOLID
#property indicator_width3  1

//--- Included Engines & Core Tools
#include <MyIncludes\ADX_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Enum for selecting candle source ---
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE
  {
   CANDLE_STANDARD,      // Use standard OHLC data
   CANDLE_HEIKIN_ASHI    // Use Heikin Ashi smoothed data
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe      = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)

input group "=== ADX Core Settings ==="
input int                       InpPeriodADX      = 14;                // Period for ADX calculations
input ENUM_CANDLE_SOURCE        InpCandleSource   = CANDLE_STANDARD;   // Candle source (Standard / HA)

input group "=== Indicator Levels ==="
input double                    InpLevelTrend     = 25.0;              // Trend Strength Threshold
input double                    InpLevelExtreme   = 40.0;              // Strong Trend / Exhaustion Threshold
input color                     InpLevelColor     = clrSilver;         // Level Lines Color
input ENUM_LINE_STYLE           InpLevelStyle     = STYLE_DOT;         // Level Lines Style

input group "=== Visual Settings ==="
input color                     InpColorADX       = clrDodgerBlue;     // ADX Line Color
input ENUM_LINE_STYLE           InpStyleADX       = STYLE_SOLID;       // ADX Line Style
input int                       InpWidthADX       = 2;                 // ADX Line Width

input color                     InpColorPDI       = clrOliveDrab;      // +DI Line Color
input ENUM_LINE_STYLE           InpStylePDI       = STYLE_SOLID;       // +DI Line Style
input int                       InpWidthPDI       = 1;                 // +DI Line Width

input color                     InpColorNDI       = clrTomato;         // -DI Line Color
input ENUM_LINE_STYLE           InpStyleNDI       = STYLE_SOLID;       // -DI Line Style
input int                       InpWidthNDI       = 1;                 // -DI Line Width

//--- Indicator Buffers ---
double    BufferADX[];
double    BufferPDI[];
double    BufferNDI[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double    h_open[], h_high[], h_low[], h_close[];
double    h_res_adx[], h_res_pdi[], h_res_ndi[];
datetime  h_time[];

//--- Global Objects & State Management ---
CADXCalculator *g_calculator = NULL;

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

// 2. Validate Core & Level Inputs
   if(InpPeriodADX < 1 || InpLevelTrend < 0.0 || InpLevelExtreme <= InpLevelTrend)
     {
      Print("Critical Error: Invalid ADX period or threshold levels.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers (No manual ArrayInitialize on bound buffers)
   SetIndexBuffer(0, BufferADX, INDICATOR_DATA);
   SetIndexBuffer(1, BufferPDI, INDICATOR_DATA);
   SetIndexBuffer(2, BufferNDI, INDICATOR_DATA);

   ArraySetAsSeries(BufferADX, false);
   ArraySetAsSeries(BufferPDI, false);
   ArraySetAsSeries(BufferNDI, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Configure Plot Visuals & Explicit Baseline / Levels
   IndicatorSetInteger(INDICATOR_DIGITS, 2);
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, InpColorADX);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpStyleADX);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpWidthADX);

   PlotIndexSetInteger(1, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorPDI);
   PlotIndexSetInteger(1, PLOT_LINE_STYLE, InpStylePDI);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, InpWidthPDI);

   PlotIndexSetInteger(2, PLOT_DRAW_TYPE,  DRAW_LINE);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, InpColorNDI);
   PlotIndexSetInteger(2, PLOT_LINE_STYLE, InpStyleNDI);
   PlotIndexSetInteger(2, PLOT_LINE_WIDTH, InpWidthNDI);

   IndicatorSetInteger(INDICATOR_LEVELS, 2);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, InpLevelTrend);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, InpLevelExtreme);
   for(int lvl = 0; lvl < 2; lvl++)
     {
      IndicatorSetInteger(INDICATOR_LEVELCOLOR, lvl, InpLevelColor);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE, lvl, InpLevelStyle);
      IndicatorSetInteger(INDICATOR_LEVELWIDTH, lvl, 1);
     }

   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : (InpPeriodADX * 2 - 1));
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : InpPeriodADX);
   PlotIndexSetInteger(2, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : InpPeriodADX);

// 5. Initialize Core ADX Calculator
   if(InpCandleSource == CANDLE_HEIKIN_ASHI)
      g_calculator = new CADXCalculator_HA();
   else
      g_calculator = new CADXCalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID || !g_calculator.Init(InpPeriodADX))
     {
      Print("Critical Error: Failed to create or initialize ADX Calculator object.");
      return INIT_FAILED;
     }

   string ha_tag     = (InpCandleSource == CANDLE_HEIKIN_ASHI) ? " HA" : "";
   string tf_str     = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   string short_name = StringFormat("ADX Pro%s%s(%d)", ha_tag, tf_str, InpPeriodADX);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);

   PlotIndexSetString(0, PLOT_LABEL, StringFormat("ADX(%d)", InpPeriodADX));
   PlotIndexSetString(1, PLOT_LABEL, StringFormat("+DI(%d)", InpPeriodADX));
   PlotIndexSetString(2, PLOT_LABEL, StringFormat("-DI(%d)", InpPeriodADX));

// 6. Initialize Background Synchronization Timer (Only for MTF mode)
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
   int required_bars = InpPeriodADX * 2 + 10;
   if(rates_total < required_bars || CheckPointer(g_calculator) == POINTER_INVALID)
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
      g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close,
                             BufferADX, BufferPDI, BufferNDI);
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

      g_htf_count = MathMin(htf_bars, 3000);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,    g_htf_count, 2048);
         ArrayResize(h_open,    g_htf_count, 2048);
         ArrayResize(h_high,    g_htf_count, 2048);
         ArrayResize(h_low,     g_htf_count, 2048);
         ArrayResize(h_close,   g_htf_count, 2048);
         ArrayResize(h_res_adx, g_htf_count, 2048);
         ArrayResize(h_res_pdi, g_htf_count, 2048);
         ArrayResize(h_res_ndi, g_htf_count, 2048);

         ArraySetAsSeries(h_time,    false);
         ArraySetAsSeries(h_open,    false);
         ArraySetAsSeries(h_high,    false);
         ArraySetAsSeries(h_low,     false);
         ArraySetAsSeries(h_close,   false);
         ArraySetAsSeries(h_res_adx, false);
         ArraySetAsSeries(h_res_pdi, false);
         ArraySetAsSeries(h_res_ndi, false);
        }

      MqlRates htf_bulk_rates[];
      ArraySetAsSeries(htf_bulk_rates, false);
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }
      ArraySetAsSeries(htf_bulk_rates, false);

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk_rates[i].time;
         h_open[i]  = htf_bulk_rates[i].open;
         h_high[i]  = htf_bulk_rates[i].high;
         h_low[i]   = htf_bulk_rates[i].low;
         h_close[i] = htf_bulk_rates[i].close;
        }

      g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close,
                             h_res_adx, h_res_pdi, h_res_ndi);
      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (O(N) Projection, Zero iBarShift API Calls!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferADX[i] = EMPTY_VALUE;
            BufferPDI[i] = EMPTY_VALUE;
            BufferNDI[i] = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferADX[i] = h_res_adx[htf_ptr];
         BufferPDI[i] = h_res_pdi[htf_ptr];
         BufferNDI[i] = h_res_ndi[htf_ptr];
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

         g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close,
                                h_res_adx, h_res_pdi, h_res_ndi);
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

   double adx_val = h_res_adx[live_idx];
   double pdi_val = h_res_pdi[live_idx];
   double ndi_val = h_res_ndi[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufferADX[i] = adx_val;
      BufferPDI[i] = pdi_val;
      BufferNDI[i] = ndi_val;
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = InpPeriodADX * 2 + 10;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
