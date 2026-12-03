//+------------------------------------------------------------------+
//|                                                     Beta_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Universal Cross-Asset Edition: Overlap/Bridge/Hold Sync, Chan O(1) & MTF Fast-Path
#property description "Universal Cross-Asset Rolling Beta against Benchmark (US500, USTEC, VIX, BTC, etc.)."
#property description "Handles asynchronous trading sessions via Active-Overlap & Common-Bridge Sync + MTF Fast-Path."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- Plot 0: Rolling Cross-Asset Beta (5-Zone Colored Line) ---
#property indicator_label1  "Beta"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDarkGray, clrMediumSeaGreen, clrDodgerBlue, clrCoral, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\Beta_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Timeframe & History Settings ==="
input ENUM_TIMEFRAMES         InpTimeframe      = PERIOD_CURRENT;           // Calculation Timeframe (Current or HTF)
input int                     InpMaxBars        = 3000;                     // Maximum Calculation Bars

input group "=== Cross-Asset Beta Core Settings ==="
input string                  InpBenchmarkSym   = "US500";                  // Benchmark Symbol (e.g., US500, USTEC, VIX, BTCUSD)
input int                     InpBetaPeriod     = 20;                       // Rolling Beta Observation Window (Min: 3)
input ENUM_BETA_SYNC_MODE     InpSyncMode       = BETA_SYNC_ACTIVE_OVERLAP; // Session Sync Mode (Overlap / Bridge / Hold)
input bool                    InpInvertBench    = false;                    // Invert Benchmark Return (e.g., for VIX)

input group "=== Visual Settings - Beta Curve ==="
input ENUM_CA_BETA_COLOR_MODE InpColorMode      = CA_BETA_COLOR_REGIME;     // Color Logic (5-Zone / Sign / Single)
input double                  InpHighBetaLvl    = 1.00;                     // High-Beta Threshold (>= 1.00)
input double                  InpLowBetaLvl     = 0.25;                     // Neutral/Decoupled Threshold (< 0.25)
input ENUM_LINE_STYLE         InpLineStyle      = STYLE_SOLID;              // Beta Line Style
input int                     InpLineWidth      = 2;                        // Beta Line Width
input color                   InpColorSingle    = clrDodgerBlue;            // Single-Color Mode Color
input color                   InpColorNeutral   = clrDarkGray;              // Zone Color: Neutral / Decoupled
input color                   InpColorPosNorm   = clrMediumSeaGreen;        // Zone Color: Defensive Positive (+0.25..+1.0)
input color                   InpColorPosHigh   = clrDodgerBlue;            // Zone Color: Aggressive High-Beta (>= +1.0)
input color                   InpColorNegNorm   = clrCoral;                 // Zone Color: Moderate Inverse (-1.0..-0.25)
input color                   InpColorNegHigh   = clrCrimson;               // Zone Color: Strong Inverse (<= -1.0)

input group "=== Reference Level Lines ==="
input bool                    InpShowRefLevels  = true;                     // Display Reference Levels (+High, 0.0, -High)
input color                   InpLevelColor     = clrDarkGray;              // Reference Levels Color
input ENUM_LINE_STYLE         InpLevelStyle     = STYLE_DOT;                // Reference Levels Style

//--- Indicator Output Buffers ---
double BufferBeta[];
double BufferBetaColor[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_close[];
double   h_res_beta[], h_res_col[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation) ---
CBetaCalculator g_calculator;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

//+------------------------------------------------------------------+
//| Helper: Check Data Readiness for Benchmark & Target Symbol       |
//+------------------------------------------------------------------+
bool EnsureAllDataReady(const ENUM_TIMEFRAMES tf, const int required_bars)
  {
   if(g_is_mtf_mode && !CDataSync::EnsureHTFDataReady(_Symbol, tf, required_bars))
      return false;

   if(!CDataSync::EnsureHTFDataReady(InpBenchmarkSym, tf, required_bars))
      return false;

   return true;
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

// 2. Validate Thresholds
   if(InpBetaPeriod < 3 || InpLowBetaLvl < 0.0 || InpHighBetaLvl <= InpLowBetaLvl)
     {
      Print("Critical Error: Invalid Beta period or threshold levels (require Period >= 3 and 0.0 <= Low < High).");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers
   SetIndexBuffer(0, BufferBeta,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferBetaColor, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(BufferBeta,      false);
   ArraySetAsSeries(BufferBetaColor, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Dynamic Visual Styling
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 5);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, (InpColorMode == CA_BETA_COLOR_SINGLE) ? InpColorSingle : InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorPosNorm);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorPosHigh);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 3, InpColorNegNorm);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 4, InpColorNegHigh);

   int draw_begin = g_is_mtf_mode ? 0 : (InpBetaPeriod + 1);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, draw_begin);
   IndicatorSetInteger(INDICATOR_DIGITS, 3);

// 5. Uniform Reference Levels (+High, 0.0, -High) Managed Cleanly in OnInit
   if(InpShowRefLevels)
     {
      IndicatorSetInteger(INDICATOR_LEVELS, 3);
      double ref_vals[3];
      ref_vals[0] = InpHighBetaLvl;
      ref_vals[1] = 0.0;
      ref_vals[2] = -InpHighBetaLvl;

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
      IndicatorSetInteger(INDICATOR_LEVELS, 0);
     }

// 6. Initialize Universal Cross-Asset Beta Engine
   if(!g_calculator.Init(_Symbol, InpBenchmarkSym, InpBetaPeriod, InpSyncMode, InpInvertBench,
                         InpColorMode, InpHighBetaLvl, InpLowBetaLvl, InpMaxBars))
     {
      Print("Critical Error: Failed to initialize Universal Beta Calculator.");
      return INIT_PARAMETERS_INCORRECT;
     }

   string sync_str = (InpSyncMode == BETA_SYNC_ACTIVE_OVERLAP) ? "Overlap" :
                     ((InpSyncMode == BETA_SYNC_COMMON_BRIDGE) ? "Bridge" : "Hold");
   string inv_str  = InpInvertBench ? " Inv" : "";
   string tf_str   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("Beta(%d | vs %s%s | %s)%s",
                                    InpBetaPeriod, InpBenchmarkSym, inv_str, sync_str, tf_str);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "Beta");

// 7. Background Multi-Symbol Synchronization Daemon
   EventSetTimer(1);

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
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
   int required_bars = MathMax(InpBetaPeriod + 15, 50);
   if(rates_total < required_bars)
      return 0;

// Enforce chronological indexing (0 = oldest bar)
   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(close, false);

   if(!EnsureAllDataReady(g_calc_timeframe, required_bars))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      if(!g_calculator.Calculate(g_calc_timeframe, rates_total, prev_calculated, time, close,
                                 BufferBeta, BufferBetaColor))
         return (prev_calculated > 0) ? prev_calculated : 0;

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic HTF sync & sweep
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      g_htf_count = MathMin(htf_bars, InpMaxBars);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,     g_htf_count, 2048);
         ArrayResize(h_close,    g_htf_count, 2048);
         ArrayResize(h_res_beta, g_htf_count, 2048);
         ArrayResize(h_res_col,  g_htf_count, 2048);

         ArraySetAsSeries(h_time,     false);
         ArraySetAsSeries(h_close,    false);
         ArraySetAsSeries(h_res_beta, false);
         ArraySetAsSeries(h_res_col,  false);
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
         h_close[i] = htf_bulk[i].close;
        }

      if(!g_calculator.Calculate(g_calc_timeframe, g_htf_count, 0, h_time, h_close,
                                 h_res_beta, h_res_col))
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }
      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (Zero API calls!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferBeta[i]      = EMPTY_VALUE;
            BufferBetaColor[i] = 0.0;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferBeta[i]      = h_res_beta[htf_ptr];
         BufferBetaColor[i] = h_res_col[htf_ptr];
        }

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH: Update strictly forming HTF candle in RAM (O(1))
   int live_idx = g_htf_count - 1;
   if(live_idx >= required_bars)
     {
      MqlRates htf_rate[1];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate) == 1)
        {
         h_time[live_idx]  = htf_rate[0].time;
         h_close[live_idx] = htf_rate[0].close;

         if(g_calculator.Calculate(g_calc_timeframe, g_htf_count, g_htf_count, h_time, h_close,
                                   h_res_beta, h_res_col))
           {
            int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
            if(first_bar_of_forming_htf < 0)
               first_bar_of_forming_htf = 0;
            if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
               first_bar_of_forming_htf++;

            int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
            if(start > first_bar_of_forming_htf)
               start = first_bar_of_forming_htf;

            double val_beta = h_res_beta[live_idx];
            double val_col  = h_res_col[live_idx];

            for(int i = start; i < rates_total; i++)
              {
               BufferBeta[i]      = val_beta;
               BufferBetaColor[i] = val_col;
              }
           }
        }
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Multi-Symbol Synchronization Daemon)      |
//+------------------------------------------------------------------+
void OnTimer()
  {
   if(!g_data_synced)
     {
      int required_bars = MathMax(InpBetaPeriod + 20, 60);
      if(EnsureAllDataReady(g_calc_timeframe, required_bars))
        {
         g_data_synced = true;
         ChartRedraw(0);
        }
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
