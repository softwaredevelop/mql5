//+------------------------------------------------------------------+
//|                                                    FRAMA_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Dual-Mode FRAMA (Ehlers Box-Counting & Sevcik FDI), HA, MTF Fast-Path & Diagnostics
#property description "Fractal Adaptive Moving Average (FRAMA) by John Ehlers + Sevcik Fractal Engine Modes."
#property description "Features Heikin Ashi support, Two-Pointer MTF Fast-Path & Data Window D/Alpha diagnostics."

//--- Indicator Window and Plot Properties ---
#property indicator_chart_window
#property indicator_buffers 4
#property indicator_plots   3

//--- Plot 0: FRAMA Line (Invariant DRAW_COLOR_LINE: Buffers 0 & 1) ---
#property indicator_label1  "FRAMA"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrGray, clrMediumSeaGreen, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Plot 1: Data Window Diagnostic - Fractal Dimension D (Buffer 2) ---
#property indicator_label2  "Fractal Dim (D)"
#property indicator_type2   DRAW_NONE

//--- Plot 2: Data Window Diagnostic - Adaptive Alpha (Buffer 3) ---
#property indicator_label3  "Adaptive Alpha"
#property indicator_type3   DRAW_NONE

//--- Included Engines & Core Tools ---
#include <MyIncludes\FRAMA_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Color Mode Enumeration ---
#ifndef ENUM_FRAMA_COLOR_MODE_DEFINED
#define ENUM_FRAMA_COLOR_MODE_DEFINED
enum ENUM_FRAMA_COLOR_MODE
  {
   FRAMA_COLOR_SLOPE,       // Trend Slope Coloring (Bull / Bear / Flat)
   FRAMA_COLOR_MONOCHROME   // Monochrome (Single Color)
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe      = PERIOD_CURRENT;       // Calculation Timeframe (Current or HTF)

input group "=== FRAMA Core Settings ==="
input ENUM_FRAMA_CALC_MODE      InpCalcMode       = FRAMA_EHLERS_CLASSIC; // Fractal Dimension Method (Ehlers / Sevcik)
input int                       InpPeriod         = 16;                   // FRAMA Period (Even for Ehlers, >= 5 for Sevcik)
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice    = PRICE_MEDIAN_STD;     // Applied Price (Ehlers Default: Median (H+L)/2)

input group "=== Visual Settings ==="
input ENUM_FRAMA_COLOR_MODE     InpColorMode      = FRAMA_COLOR_SLOPE;    // Line Coloring Mode
input color                     InpColorMono      = clrDodgerBlue;        // Monochrome Line Color
input color                     InpColorBull      = clrMediumSeaGreen;    // Bullish Slope Color
input color                     InpColorBear      = clrCrimson;           // Bearish Slope Color
input color                     InpColorFlat      = clrGray;              // Flat / Neutral Color
input ENUM_LINE_STYLE           InpLineStyle      = STYLE_SOLID;          // Line Style
input int                       InpLineWidth      = 2;                    // Line Width

//--- Indicator Output Buffers ---
double BufferFRAMA[];
double BufferFRAMAColor[];
double BufferDimen[];
double BufferAlpha[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
double   h_frama[], h_dimen[], h_alpha[];
datetime h_time[];

//--- Global Calculator & MTF State Management ---
CFRAMACalculator *g_calculator     = NULL;
bool              g_is_mtf_mode    = false;
ENUM_TIMEFRAMES   g_calc_timeframe;
bool              g_data_ready     = false;
bool              g_data_synced    = false;
int               g_htf_count      = 0;
datetime          g_last_htf_time  = 0;

//+------------------------------------------------------------------+
//| Helper: Resolve Slope Color Index (0=Flat, 1=Bull, 2=Bear)       |
//+------------------------------------------------------------------+
double GetColorIndex(const int idx, const double &frama_arr[])
  {
   if(InpColorMode == FRAMA_COLOR_MONOCHROME)
      return 0.0;

   double curr = frama_arr[idx];
   if(curr == EMPTY_VALUE || idx <= 0)
      return 0.0;

   double prev = frama_arr[idx - 1];
   if(prev == EMPTY_VALUE)
      return 0.0;

   if(curr > prev)
      return 1.0;
   if(curr < prev)
      return 2.0;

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

// 2. Validate Core Inputs
   int min_p = (InpCalcMode == FRAMA_EHLERS_CLASSIC) ? 2 : 5;
   if(InpPeriod < min_p)
     {
      PrintFormat("Critical Error: InpPeriod (%d) must be >= %d for selected mode (%s).",
                  InpPeriod, min_p, EnumToString(InpCalcMode));
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers & Chronological Indexing
   SetIndexBuffer(0, BufferFRAMA,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferFRAMAColor, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, BufferDimen,      INDICATOR_DATA);
   SetIndexBuffer(3, BufferAlpha,      INDICATOR_DATA);

   ArraySetAsSeries(BufferFRAMA,      false);
   ArraySetAsSeries(BufferFRAMAColor, false);
   ArraySetAsSeries(BufferDimen,      false);
   ArraySetAsSeries(BufferAlpha,      false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Configure Plot Visuals (Invariant DRAW_COLOR_LINE)
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits + 2);

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,  DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);

   if(InpColorMode == FRAMA_COLOR_MONOCHROME)
     {
      PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 1);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorMono);
     }
   else
     {
      PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 3);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorFlat);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorBull);
      PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorBear);
     }

   PlotIndexSetInteger(1, PLOT_DRAW_TYPE, DRAW_NONE);
   PlotIndexSetInteger(2, PLOT_DRAW_TYPE, DRAW_NONE);

// 5. Instantiate Polymorphic Calculator Engine (Standard vs HA)
   if(InpSourcePrice <= PRICE_HA_CLOSE)
      g_calculator = new CFRAMACalculator_HA();
   else
      g_calculator = new CFRAMACalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID || !g_calculator.Init(InpPeriod, InpCalcMode))
     {
      Print("Critical Error: Failed to initialize CFRAMACalculator.");
      return INIT_FAILED;
     }

// 6. Labels & Shortname
   string mode_tag = (InpCalcMode == FRAMA_EHLERS_CLASSIC) ? "Ehlers" :
                     ((InpCalcMode == FRAMA_SEVCIK_BROWNIAN) ? "Sevcik-B" : "Sevcik-C");
   string ha_tag   = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_tag   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string shortname = StringFormat("FRAMA Pro %s%s%s(%d)", mode_tag, ha_tag, tf_tag, g_calculator.GetEffectivePeriod());
   IndicatorSetString(INDICATOR_SHORTNAME, shortname);
   PlotIndexSetString(0, PLOT_LABEL, StringFormat("FRAMA(%d)", g_calculator.GetEffectivePeriod()));
   PlotIndexSetString(1, PLOT_LABEL, "Fractal Dim (D)");
   PlotIndexSetString(2, PLOT_LABEL, "Adaptive Alpha");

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

   int required_bars = g_calculator.GetEffectivePeriod() + 5;
   if(rates_total < required_bars)
      return 0;

   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(open,  false);
   ArraySetAsSeries(high,  false);
   ArraySetAsSeries(low,   false);
   ArraySetAsSeries(close, false);

// Exact HA-to-AppliedPrice Mapping
   ENUM_APPLIED_PRICE price_type = (InpSourcePrice <= PRICE_HA_CLOSE) ?
                                   (ENUM_APPLIED_PRICE)(-((int)InpSourcePrice) - 1) :
                                   (ENUM_APPLIED_PRICE)InpSourcePrice;

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      g_calculator.Calculate(rates_total, prev_calculated, price_type, open, high, low, close,
                             BufferFRAMA, BufferDimen, BufferAlpha);

      int start_col = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
      for(int i = start_col; i < rates_total; i++)
         BufferFRAMAColor[i] = GetColorIndex(i, BufferFRAMA);

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   int required_bars_mtf = g_calculator.GetEffectivePeriod() + 15;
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

      g_htf_count = MathMin(htf_bars, 3000);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,  g_htf_count, 2048);
         ArrayResize(h_open,  g_htf_count, 2048);
         ArrayResize(h_high,  g_htf_count, 2048);
         ArrayResize(h_low,   g_htf_count, 2048);
         ArrayResize(h_close, g_htf_count, 2048);
         ArrayResize(h_frama, g_htf_count, 2048);
         ArrayResize(h_dimen, g_htf_count, 2048);
         ArrayResize(h_alpha, g_htf_count, 2048);

         ArraySetAsSeries(h_time,  false);
         ArraySetAsSeries(h_open,  false);
         ArraySetAsSeries(h_high,  false);
         ArraySetAsSeries(h_low,   false);
         ArraySetAsSeries(h_close, false);
         ArraySetAsSeries(h_frama, false);
         ArraySetAsSeries(h_dimen, false);
         ArraySetAsSeries(h_alpha, false);
        }

      MqlRates htf_bulk_rates[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk_rates[i].time;
         h_open[i]  = htf_bulk_rates[i].open;
         h_high[i]  = htf_bulk_rates[i].high;
         h_low[i]   = htf_bulk_rates[i].low;
         h_close[i] = htf_bulk_rates[i].close;
        }

      g_calculator.Calculate(g_htf_count, 0, price_type, h_open, h_high, h_low, h_close,
                             h_frama, h_dimen, h_alpha);
      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (O(N) Projection)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferFRAMA[i]      = EMPTY_VALUE;
            BufferFRAMAColor[i] = 0.0;
            BufferDimen[i]      = EMPTY_VALUE;
            BufferAlpha[i]      = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferFRAMA[i]      = h_frama[htf_ptr];
         BufferDimen[i]      = h_dimen[htf_ptr];
         BufferAlpha[i]      = h_alpha[htf_ptr];
         BufferFRAMAColor[i] = GetColorIndex(htf_ptr, h_frama);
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

         g_calculator.Calculate(g_htf_count, g_htf_count, price_type, h_open, h_high, h_low, h_close,
                                h_frama, h_dimen, h_alpha);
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

   double val_frama = h_frama[live_idx];
   double val_dimen = h_dimen[live_idx];
   double val_alpha = h_alpha[live_idx];
   double val_color = GetColorIndex(live_idx, h_frama);

   for(int i = start; i < rates_total; i++)
     {
      BufferFRAMA[i]      = val_frama;
      BufferFRAMAColor[i] = val_color;
      BufferDimen[i]      = val_dimen;
      BufferAlpha[i]      = val_alpha;
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int req = (CheckPointer(g_calculator) != POINTER_INVALID) ? (g_calculator.GetEffectivePeriod() + 15) : (InpPeriod + 15);
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, req, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
