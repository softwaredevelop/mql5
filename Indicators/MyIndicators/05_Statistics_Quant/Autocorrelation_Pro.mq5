//+------------------------------------------------------------------+
//|                                          Autocorrelation_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.00" // Enterprise Edition: Chan O(1) Engine, Configurable Lag, HA & MTF Fast-Path
#property description "Rolling Lag-L Serial Autocorrelation Oscillator."
#property description "Positive = Trend / Momentum Persistence. Negative = Mean Reversion."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- Plot 0: Autocorrelation (3-Zone Colored Histogram / Line) ---
#property indicator_label1  "AutoCorr"
#property indicator_type1   DRAW_COLOR_HISTOGRAM
#property indicator_color1  clrCrimson, clrDarkGray, clrMediumSeaGreen // 0=MeanRev, 1=Random, 2=Momentum
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\Autocorrelation_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Visual Plot Style Enum
#ifndef ENUM_AC_PLOT_STYLE_DEFINED
#define ENUM_AC_PLOT_STYLE_DEFINED
enum ENUM_AC_PLOT_STYLE
  {
   AC_PLOT_HISTOGRAM,  // Colored Histogram (Zero-Centered)
   AC_PLOT_LINE        // Colored Line
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe      = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)

input group "=== Autocorrelation Core Settings ==="
input int                       InpPeriod         = 20;                // Rolling Lookback Window (Min: 5)
input int                       InpLag            = 1;                 // Autocorrelation Lag (1 = Serial Lag-1)
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice    = PRICE_CLOSE_STD;   // Price Source (Standard / Synthetic HA)

input group "=== Visual Settings ==="
input ENUM_AC_PLOT_STYLE        InpPlotStyle      = AC_PLOT_HISTOGRAM; // Plot Type (Histogram / Line)
input double                    InpThreshold      = 0.10;              // Regime Significance Threshold (0.00 .. 0.95)
input bool                      InpFixScale       = true;              // Lock Window Scale to [-1.05 .. +1.05]
input ENUM_LINE_STYLE           InpLineStyle      = STYLE_SOLID;       // Line Style (Line Mode)
input int                       InpLineWidth      = 2;                 // Bar / Line Width
input color                     InpColorMeanRev   = clrCrimson;        // Mean Reversion Color (AC <= -Threshold)
input color                     InpColorRandom    = clrDarkGray;       // Random Walk / Noise Color
input color                     InpColorTrend     = clrMediumSeaGreen; // Momentum / Trend Color (AC >= +Threshold)

input group "=== Reference Level Lines ==="
input bool                      InpShowRefLevels  = true;              // Display +Threshold / -Threshold Level Lines
input color                     InpLevelColor     = clrDarkGray;       // Reference Levels Color
input ENUM_LINE_STYLE           InpLevelStyle     = STYLE_DOT;         // Reference Levels Style

//--- Indicator Output Buffers ---
double BufAC[];
double BufColors[]; // 0=Neg (MeanRev), 1=Neu (Random), 2=Pos (Trend)

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
double   h_res_ac[], h_res_col[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation, Zero Pointer Overhead) ---
CAutocorrelationCalculator g_calculator;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

//+------------------------------------------------------------------+
//| Helper: Map Autocorrelation Value to Color Index (0, 1, 2)       |
//+------------------------------------------------------------------+
double ResolveACColor(const double ac_val)
  {
   if(ac_val == EMPTY_VALUE)
      return 1.0;
   if(ac_val >= InpThreshold)
      return 2.0; // Momentum / Trend
   if(ac_val <= -InpThreshold)
      return 0.0; // Mean Reversion
   return 1.0;    // Random Walk / Noise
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

// 2. Validate Core Inputs
   if(InpPeriod < 5 || InpLag < 1 || InpThreshold < 0.0 || InpThreshold >= 1.0)
     {
      Print("Critical Error: Invalid inputs (require Period >= 5, Lag >= 1, and 0.0 <= Threshold < 1.0).");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers (Invariant 2-Buffer Layout)
   SetIndexBuffer(0, BufAC,     INDICATOR_DATA);
   SetIndexBuffer(1, BufColors, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(BufAC,     false);
   ArraySetAsSeries(BufColors, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Dynamic Visual Styling
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, (InpPlotStyle == AC_PLOT_HISTOGRAM) ? DRAW_COLOR_HISTOGRAM : DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 3);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorMeanRev);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorRandom);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorTrend);

   int draw_begin = g_is_mtf_mode ? 0 : (InpPeriod + InpLag);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, draw_begin);
   IndicatorSetInteger(INDICATOR_DIGITS, 3);

   if(InpFixScale)
     {
      IndicatorSetDouble(INDICATOR_MINIMUM, -1.05);
      IndicatorSetDouble(INDICATOR_MAXIMUM,  1.05);
     }

// 5. Reference Levels (+Threshold, -Threshold, and 0.0 in Line Mode)
   if(InpShowRefLevels)
     {
      if(InpPlotStyle == AC_PLOT_LINE)
        {
         IndicatorSetInteger(INDICATOR_LEVELS, 3);
         double ref_vals[3];
         ref_vals[0] = InpThreshold;
         ref_vals[1] = 0.0;
         ref_vals[2] = -InpThreshold;

         for(int i = 0; i < 3; i++)
           {
            IndicatorSetDouble(INDICATOR_LEVELVALUE, i, ref_vals[i]);
            IndicatorSetInteger(INDICATOR_LEVELCOLOR, i, InpLevelColor);
            IndicatorSetInteger(INDICATOR_LEVELSTYLE, i, InpLevelStyle);
            IndicatorSetInteger(INDICATOR_LEVELWIDTH, i, 1);
           }
        }
      else
        {
         IndicatorSetInteger(INDICATOR_LEVELS, 2);
         IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, InpThreshold);
         IndicatorSetInteger(INDICATOR_LEVELCOLOR, 0, InpLevelColor);
         IndicatorSetInteger(INDICATOR_LEVELSTYLE, 0, InpLevelStyle);
         IndicatorSetInteger(INDICATOR_LEVELWIDTH, 0, 1);

         IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, -InpThreshold);
         IndicatorSetInteger(INDICATOR_LEVELCOLOR, 1, InpLevelColor);
         IndicatorSetInteger(INDICATOR_LEVELSTYLE, 1, InpLevelStyle);
         IndicatorSetInteger(INDICATOR_LEVELWIDTH, 1, 1);
        }
     }
   else
     {
      IndicatorSetInteger(INDICATOR_LEVELS, 0);
     }

// 6. Initialize Autocorrelation Engine
   if(!g_calculator.Init(InpPeriod, InpLag, InpSourcePrice))
     {
      Print("Critical Error: Failed to initialize Autocorrelation Calculator.");
      return INIT_FAILED;
     }

   string ha_tag = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_str = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("AutoCorr%s(%d, L%d)%s", ha_tag, InpPeriod, InpLag, tf_str);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "AutoCorr");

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
   int required_bars = InpPeriod + InpLag + 5;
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
      g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, BufAC);

      int start = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
      for(int i = start; i < rates_total; i++)
         BufColors[i] = ResolveACColor(BufAC[i]);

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

// A) HTF Bar Closure / Startup: Perform atomic full history sync once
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
         ArrayResize(h_time,     g_htf_count, 2048);
         ArrayResize(h_open,     g_htf_count, 2048);
         ArrayResize(h_high,     g_htf_count, 2048);
         ArrayResize(h_low,      g_htf_count, 2048);
         ArrayResize(h_close,    g_htf_count, 2048);
         ArrayResize(h_res_ac,   g_htf_count, 2048);
         ArrayResize(h_res_col,  g_htf_count, 2048);

         ArraySetAsSeries(h_time,    false);
         ArraySetAsSeries(h_open,    false);
         ArraySetAsSeries(h_high,    false);
         ArraySetAsSeries(h_low,     false);
         ArraySetAsSeries(h_close,   false);
         ArraySetAsSeries(h_res_ac,  false);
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

      g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_res_ac);
      for(int i = 0; i < g_htf_count; i++)
         h_res_col[i] = ResolveACColor(h_res_ac[i]);

      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (Zero API calls!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufAC[i]     = EMPTY_VALUE;
            BufColors[i] = 1.0;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufAC[i]     = h_res_ac[htf_ptr];
         BufColors[i] = h_res_col[htf_ptr];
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

         g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_res_ac);
         h_res_col[live_idx] = ResolveACColor(h_res_ac[live_idx]);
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

   double val_ac  = h_res_ac[live_idx];
   double val_col = h_res_col[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufAC[i]     = val_ac;
      BufColors[i] = val_col;
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = InpPeriod + InpLag + 20;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
