//+------------------------------------------------------------------+
//|                                       Correlation_Widget_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Enterprise Edition: Persistent Chan O(1) Engine, DirectX Shields & MTF Support
#property description "Cross-Asset Rolling Pearson Correlation Chart HUD Widget."
#property description "Displays active symbol, benchmark, sync regime & live/closed correlation in the bottom-left corner."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Universal Correlation Engine & Sync Daemon ---
#include <MyIncludes\Correlation_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Widget Bar Evaluation Mode Enum
#ifndef ENUM_CORR_WIDGET_EVAL_BAR_DEFINED
#define ENUM_CORR_WIDGET_EVAL_BAR_DEFINED
enum ENUM_CORR_WIDGET_EVAL_BAR
  {
   CORR_WIDGET_BAR_LIVE,   // Live Forming Bar (Real-Time HUD)
   CORR_WIDGET_BAR_CLOSED  // Last Finalized Closed Bar (Non-Repainting)
  };
#endif

//--- Input Parameters ---
input group "=== Heads-Up Display & Timeframe Settings ==="
input ENUM_TIMEFRAMES          InpTimeframe      = PERIOD_CURRENT;           // Calculation Timeframe (Current or HTF)
input ENUM_CORR_WIDGET_EVAL_BAR InpEvalBar       = CORR_WIDGET_BAR_LIVE;     // Evaluated Bar (Live vs Closed)
input int                      InpMaxBars        = 1000;                     // History Depth for Widget Sync (Min: 200)
input int                      InpRefreshSeconds = 2;                        // Background Timer Fallback (Seconds)
input int                      InpInstanceID     = 1;                        // Unique Widget Instance ID

input group "=== Cross-Asset Correlation Settings ==="
input string                   InpBenchmarkSym   = "US500";                  // Benchmark Symbol (e.g., US500, USTEC, VIX, BTCUSD)
input int                      InpCorrPeriod     = 20;                       // Rolling Observation Window (Min: 3)
input ENUM_CORR_SYNC_MODE      InpSyncMode       = CORR_SYNC_ACTIVE_OVERLAP; // Session Sync Mode (Overlap / Bridge / Hold)
input ENUM_CA_CORR_DATA_MODE   InpDataMode       = CA_CORR_LOG_RETURNS;      // Series Mode (Log-Returns vs Raw Prices)
input bool                     InpInvertBench    = false;                    // Invert Benchmark Sign (e.g., for VIX)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Thresholds, Placement & Visuals (Pixels) ==="
input double                   InpStrongLevel    = 0.70;                     // Strong Correlation Threshold (0.10 .. 1.00)
input double                   InpWeakLevel      = 0.30;                     // Uncorrelated Dead-Zone Threshold (0.00 .. Strong)
input int                      InpTableX         = 20;                       // Widget X Offset (From Left)
input int                      InpTableY         = 30;                       // Widget Y Offset (From Bottom)
input int                      InpFontSize       = 9;                        // UI Font Size
input color                    InpHeaderBG       = clrDarkSlateGray;         // Header Background Color
input color                    InpHeaderText     = clrWhite;                 // Header Text Color
input color                    InpSymBG          = clrLightGray;             // Symbol/Bench Background Color
input color                    InpSymText        = clrBlack;                 // Symbol/Bench Text Color
input color                    InpColorNeutralBG = clrWhite;                 // Uncorrelated Background Color
input color                    InpColorNeutralTx = clrDarkGray;              // Uncorrelated Text Color
input color                    InpColorPosNorm   = clrMediumSeaGreen;        // Moderate Positive Background Color
input color                    InpColorPosStrong = clrDodgerBlue;            // Strong Positive Background Color
input color                    InpColorNegNorm   = clrCoral;                 // Moderate Negative Background Color
input color                    InpColorNegStrong = clrCrimson;               // Strong Negative Background Color

//--- Persistent Core Engine (Zero Heap Churn, Chan O(1) Updates) ---
CCorrelationCalculator g_calculator;

//--- Persistent Working Buffers (Chronological) ---
double   g_corr_val[], g_corr_col[];
double   g_htf_close[];
datetime g_htf_time[];

//--- Widget State & Synchronization ---
string          g_prefix         = "";
ENUM_TIMEFRAMES g_calc_timeframe = PERIOD_CURRENT;
bool            g_is_mtf_mode    = false;
bool            g_data_synced    = false;
bool            g_direct_primed  = false;
bool            g_htf_primed     = false;
int             g_htf_count      = 0;
datetime        g_last_htf_time  = 0;
ulong           g_last_render_ms = 0;

double          g_cur_corr       = EMPTY_VALUE;

//+------------------------------------------------------------------+
//| Helper: Check Data Readiness for Benchmark & Target Symbol       |
//+------------------------------------------------------------------+
bool EnsureAllDataReady(const ENUM_TIMEFRAMES tf, const int required_bars)
  {
   if(!CDataSync::EnsureHTFDataReady(_Symbol, tf, required_bars))
      return false;

   if(!CDataSync::EnsureHTFDataReady(InpBenchmarkSym, tf, required_bars))
      return false;

   return true;
  }

//+------------------------------------------------------------------+
//| Upsert Flat Button with DirectX Anti-Bleed Raster Shield         |
//+------------------------------------------------------------------+
void UpsertCell(const string suffix, const string text,
                const int x, const int y, const int w, const int h,
                const color bg_color, const color text_color)
  {
   string shield_name = g_prefix + "S_" + suffix;
   string btn_name    = g_prefix + "B_" + suffix;

// 1. Solid Raster Shield (Z-Order 99) prevents DirectX semi-transparency bleed
   if(ObjectFind(0, shield_name) < 0)
     {
      ObjectCreate(0, shield_name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, shield_name, OBJPROP_CORNER,      CORNER_LEFT_LOWER);
      ObjectSetInteger(0, shield_name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, shield_name, OBJPROP_BACK,        false);
      ObjectSetInteger(0, shield_name, OBJPROP_SELECTABLE,  false);
      ObjectSetInteger(0, shield_name, OBJPROP_HIDDEN,      true);
      ObjectSetInteger(0, shield_name, OBJPROP_ZORDER,      99);
     }
   ObjectSetInteger(0, shield_name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, shield_name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, shield_name, OBJPROP_XSIZE,     w);
   ObjectSetInteger(0, shield_name, OBJPROP_YSIZE,     h);
   ObjectSetInteger(0, shield_name, OBJPROP_BGCOLOR,   bg_color);
   ObjectSetInteger(0, shield_name, OBJPROP_COLOR,     bg_color);

// 2. Flat Button Foreground Cell (Z-Order 100)
   if(ObjectFind(0, btn_name) < 0)
     {
      ObjectCreate(0, btn_name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, btn_name, OBJPROP_CORNER,      CORNER_LEFT_LOWER);
      ObjectSetInteger(0, btn_name, OBJPROP_FONTSIZE,    InpFontSize);
      ObjectSetString(0,  btn_name, OBJPROP_FONT,        "Trebuchet MS");
      ObjectSetInteger(0, btn_name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, btn_name, OBJPROP_BACK,        false);
      ObjectSetInteger(0, btn_name, OBJPROP_SELECTABLE,  false);
      ObjectSetInteger(0, btn_name, OBJPROP_HIDDEN,      true);
      ObjectSetInteger(0, btn_name, OBJPROP_ZORDER,      100);
     }
   ObjectSetInteger(0, btn_name, OBJPROP_STATE,        false);
   ObjectSetInteger(0, btn_name, OBJPROP_XDISTANCE,    x);
   ObjectSetInteger(0, btn_name, OBJPROP_YDISTANCE,    y);
   ObjectSetInteger(0, btn_name, OBJPROP_XSIZE,        w);
   ObjectSetInteger(0, btn_name, OBJPROP_YSIZE,        h);
   ObjectSetString(0,  btn_name, OBJPROP_TEXT,         text);
   ObjectSetInteger(0, btn_name, OBJPROP_BGCOLOR,      bg_color);
   ObjectSetInteger(0, btn_name, OBJPROP_COLOR,        text_color);
   ObjectSetInteger(0, btn_name, OBJPROP_BORDER_COLOR, bg_color);
  }

//+------------------------------------------------------------------+
//| Render Correlation Value Cell                                    |
//+------------------------------------------------------------------+
void RenderCorrCell(const double val, const int x, const int y, const int w, const int h)
  {
   string text       = "Sync...";
   color  bg_color   = InpColorNeutralBG;
   color  text_color = clrSilver;

   if(val != EMPTY_VALUE)
     {
      text = DoubleToString(val, 3);

      if(val >= InpStrongLevel)
        {
         bg_color   = InpColorPosStrong;
         text_color = clrWhite;
        }
      else
         if(val >= InpWeakLevel)
           {
            bg_color   = InpColorPosNorm;
            text_color = clrWhite;
           }
         else
            if(val <= -InpStrongLevel)
              {
               bg_color   = InpColorNegStrong;
               text_color = clrWhite;
              }
            else
               if(val <= -InpWeakLevel)
                 {
                  bg_color   = InpColorNegNorm;
                  text_color = clrWhite;
                 }
               else
                 {
                  bg_color   = InpColorNeutralBG;
                  text_color = InpColorNeutralTx;
                 }
     }

   UpsertCell("Corr", text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Full Widget HUD (Header + Active Symbol Data Row)         |
//+------------------------------------------------------------------+
void RenderWidget(void)
  {
   int col_w_sym   = 110;
   int col_w_bench = 120;
   int col_w_corr  = 105;
   int row_h       = 22;

   int header_y = InpTableY + row_h + 2; // Y grows UPWARD from bottom-left corner
   int row_y    = InpTableY;

   string tf_str   = StringSubstr(EnumToString(g_calc_timeframe), 7);
   string bar_tag  = (InpEvalBar == CORR_WIDGET_BAR_CLOSED) ? " [C]" : "";
   string sync_str = (InpSyncMode == CORR_SYNC_ACTIVE_OVERLAP) ? "Overlap" :
                     ((InpSyncMode == CORR_SYNC_COMMON_BRIDGE) ? "Bridge" : "Hold");
   string data_str = (InpDataMode == CA_CORR_LOG_RETURNS) ? "Ret" : "Price";
   string bench_lbl = InpBenchmarkSym + (InpInvertBench ? " (Inv)" : "");

// 1. Header Row
   UpsertCell("H_Sym",   "Symbol (" + tf_str + ")" + bar_tag, InpTableX, header_y, col_w_sym, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Bench", "Bench (" + sync_str + ")", InpTableX + col_w_sym + 2, header_y, col_w_bench, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Corr",  StringFormat("Corr (%d %s)", InpCorrPeriod, data_str), InpTableX + col_w_sym + col_w_bench + 4, header_y, col_w_corr, row_h, InpHeaderBG, InpHeaderText);

// 2. Data Row
   UpsertCell("SymLbl",   _Symbol,   InpTableX, row_y, col_w_sym, row_h, InpSymBG, InpSymText);
   UpsertCell("BenchLbl", bench_lbl, InpTableX + col_w_sym + 2, row_y, col_w_bench, row_h, InpSymBG, InpSymText);
   RenderCorrCell(g_cur_corr, InpTableX + col_w_sym + col_w_bench + 4, row_y, col_w_corr, row_h);

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Ensure Working Buffer Sizes with 2048 Capacity Reservation       |
//+------------------------------------------------------------------+
void EnsureCalcBuffers(const int count)
  {
   if(ArraySize(g_corr_val) != count)
     {
      ArrayResize(g_corr_val, count, 2048);
      ArrayResize(g_corr_col, count, 2048);
      ArraySetAsSeries(g_corr_val, false);
      ArraySetAsSeries(g_corr_col, false);
     }
  }

//+------------------------------------------------------------------+
//| Update Metrics from Target Timeframe (Used by HTF & Timer Sync)  |
//+------------------------------------------------------------------+
bool UpdateTargetTimeframeMetrics(void)
  {
   int required_bars = MathMax(InpCorrPeriod + 15, 50);
   if(!EnsureAllDataReady(g_calc_timeframe, required_bars))
     {
      g_data_synced = false;
      return false;
     }
   g_data_synced = true;

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) Initial Cold Sync or New Bar on Target Timeframe
   if(!g_htf_primed || htf_updated)
     {
      g_last_htf_time = htf_time_current;

      int avail = iBars(_Symbol, g_calc_timeframe);
      if(avail < required_bars)
         return false;

      g_htf_count = MathMin(avail, InpMaxBars);
      if(ArraySize(g_htf_time) != g_htf_count)
        {
         ArrayResize(g_htf_time,  g_htf_count, 2048);
         ArrayResize(g_htf_close, g_htf_count, 2048);
         ArraySetAsSeries(g_htf_time,  false);
         ArraySetAsSeries(g_htf_close, false);
        }

      MqlRates bulk[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, bulk) != g_htf_count)
         return false;

      for(int i = 0; i < g_htf_count; i++)
        {
         g_htf_time[i]  = bulk[i].time;
         g_htf_close[i] = bulk[i].close;
        }

      EnsureCalcBuffers(g_htf_count);

      if(!g_calculator.Calculate(g_calc_timeframe, g_htf_count, 0, g_htf_time, g_htf_close, g_corr_val, g_corr_col))
         return false;

      g_htf_primed = true;
     }
   else
     {
      // B) O(1) Live-Tick Update strictly on forming candle
      MqlRates rate1[1];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, rate1) != 1)
         return false;

      int live_idx = g_htf_count - 1;
      g_htf_time[live_idx]  = rate1[0].time;
      g_htf_close[live_idx] = rate1[0].close;

      g_calculator.Calculate(g_calc_timeframe, g_htf_count, g_htf_count, g_htf_time, g_htf_close, g_corr_val, g_corr_col);
     }

   int target_idx = (InpEvalBar == CORR_WIDGET_BAR_LIVE) ? (g_htf_count - 1) : (g_htf_count - 2);
   if(target_idx >= 0 && target_idx < g_htf_count)
      g_cur_corr = g_corr_val[target_idx];

   return true;
  }

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_data_synced    = false;
   g_direct_primed  = false;
   g_htf_primed     = false;
   g_htf_count      = 0;
   g_last_htf_time  = 0;
   g_last_render_ms = 0;
   g_cur_corr       = EMPTY_VALUE;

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
   if(InpCorrPeriod < 3 || InpMaxBars < 200 ||
      InpWeakLevel < 0.0 || InpStrongLevel < 0.10 || InpStrongLevel > 1.0 || InpWeakLevel > InpStrongLevel)
     {
      Print("Critical Error: Invalid Correlation period, max bars, or threshold parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("CRW_%I64d_%s_%s_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpBenchmarkSym,
                           InpCorrPeriod,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

// 4. Initialize Universal Correlation Engine
   if(!g_calculator.Init(_Symbol, InpBenchmarkSym, InpCorrPeriod, InpSyncMode, InpDataMode,
                         InpInvertBench, CA_CORR_COLOR_REGIME, InpStrongLevel, InpWeakLevel, InpMaxBars))
     {
      Print("Critical Error: Failed to initialize Correlation engine in Widget.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Corr HUD (%s vs %s)", EnumToString(g_calc_timeframe), InpBenchmarkSym));

// 5. Render Initial Placeholder & Start Sync Timer
   RenderWidget();
   EventSetTimer(MathMax(1, InpRefreshSeconds));

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, g_prefix);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| OnCalculate                                                      |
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
   int required_bars = MathMax(InpCorrPeriod + 15, 50);
   if(rates_total < required_bars)
      return 0;

   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(close, false);

// 1. Keep Mathematical State Synchronized on Every Tick (Chan O(1))
   if(!g_is_mtf_mode)
     {
      if(!EnsureAllDataReady(g_calc_timeframe, required_bars))
        {
         g_data_synced = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }
      g_data_synced = true;

      EnsureCalcBuffers(rates_total);

      if(!g_calculator.Calculate(g_calc_timeframe, rates_total, prev_calculated, time, close, g_corr_val, g_corr_col))
         return (prev_calculated > 0) ? prev_calculated : 0;

      g_direct_primed = true;

      int target_idx = (InpEvalBar == CORR_WIDGET_BAR_LIVE) ? (rates_total - 1) : (rates_total - 2);
      if(target_idx >= 0 && target_idx < rates_total)
         g_cur_corr = g_corr_val[target_idx];
     }
   else
     {
      if(!UpdateTargetTimeframeMetrics())
         return (prev_calculated > 0) ? prev_calculated : 0;
     }

// 2. Throttle DirectX / GUI Object Updates to >= 250 ms (§11.6)
   ulong cur_ms = GetTickCount64();
   if(prev_calculated == 0 || (cur_ms - g_last_render_ms >= 250))
     {
      g_last_render_ms = cur_ms;
      RenderWidget();
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer (Background Sync & Off-Hours Refresh)                    |
//+------------------------------------------------------------------+
void OnTimer()
  {
   if(!g_is_mtf_mode && g_direct_primed)
      return;

   if(UpdateTargetTimeframeMetrics())
     {
      g_last_render_ms = GetTickCount64();
      RenderWidget();
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
