//+------------------------------------------------------------------+
//|                                       Beta_Alpha_Widget_Pro.mq5  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Universal Cross-Asset Edition: Overlap/Bridge/Hold Sync, Chan O(1) & DirectX Shields
#property description "Unified Cross-Asset Rolling Beta & Alpha Chart HUD Widget against Benchmark (US500, VIX, BTC, etc.)."
#property description "Displays symbol, benchmark, sync regime & live/closed Beta and Alpha in the bottom-left corner."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Universal Cross-Asset Engines & Sync Daemon ---
#include <MyIncludes\Beta_Calculator.mqh>
#include <MyIncludes\Alpha_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Widget Bar Evaluation Mode Enum
#ifndef ENUM_CA_WIDGET_EVAL_BAR_DEFINED
#define ENUM_CA_WIDGET_EVAL_BAR_DEFINED
enum ENUM_CA_WIDGET_EVAL_BAR
  {
   CA_WIDGET_BAR_LIVE,     // Live Forming Bar (Real-Time HUD)
   CA_WIDGET_BAR_CLOSED    // Last Finalized Closed Bar (Non-Repainting)
  };
#endif

//--- Input Parameters ---
input group "=== Heads-Up Display & Timeframe Settings ==="
input ENUM_TIMEFRAMES          InpTimeframe      = PERIOD_CURRENT;           // Calculation Timeframe (Current or HTF)
input ENUM_CA_WIDGET_EVAL_BAR  InpEvalBar        = CA_WIDGET_BAR_LIVE;       // Evaluated Bar (Live vs Closed)
input int                      InpMaxBars        = 1000;                     // History Depth for Widget Sync (Min: 200)
input int                      InpRefreshSeconds = 2;                        // Background Timer Fallback (Seconds)
input int                      InpInstanceID     = 1;                        // Unique Widget Instance ID

input group "=== Benchmark & Session Sync Settings ==="
input string                   InpBenchmarkSym   = "US500";                  // Benchmark Symbol (e.g., US500, USTEC, VIX, BTCUSD)
input ENUM_BETA_SYNC_MODE      InpSyncMode       = BETA_SYNC_ACTIVE_OVERLAP; // Session Sync Mode (Overlap / Bridge / Hold)
input bool                     InpInvertBench    = false;                    // Invert Benchmark for Beta (e.g., for VIX)

input group "=== Cross-Asset Beta Settings ==="
input int                      InpBetaPeriod     = 20;                       // Rolling Beta Window (Min: 3)
input double                   InpHighBetaLvl    = 1.00;                     // High-Beta Threshold (>= 1.00)
input double                   InpLowBetaLvl     = 0.25;                     // Neutral/Decoupled Beta Threshold (< 0.25)

input group "=== Cross-Asset Alpha Settings ==="
input int                      InpAlphaPeriod    = 20;                       // Rolling Alpha Window (Min: 4)
input ENUM_CA_ALPHA_SCALE_MODE InpScaleMode      = CA_ALPHA_CUM_PCT;         // Alpha Scale (Cum% / bps per obs / t-Stat IR)
input double                   InpHighAlphaLvl   = 1.00;                     // Strong Alpha Threshold (e.g., 1.00% or 2.0 tStat)
input double                   InpLowAlphaLvl    = 0.20;                     // Noise Dead-Zone Threshold (e.g., 0.20% or 0.5 tStat)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Widget Placement & Visuals (Pixels) ==="
input int                      InpTableX         = 20;                       // Widget X Offset (From Left)
input int                      InpTableY         = 30;                       // Widget Y Offset (From Bottom)
input int                      InpFontSize       = 9;                        // UI Font Size
input color                    InpHeaderBG       = clrDarkSlateGray;         // Header Background Color
input color                    InpHeaderText     = clrWhite;                 // Header Text Color
input color                    InpSymBG          = clrLightGray;             // Symbol/Bench Background Color
input color                    InpSymText        = clrBlack;                 // Symbol/Bench Text Color
input color                    InpColorNeutralBG = clrWhite;                 // Neutral Zone Background Color
input color                    InpColorNeutralTx = clrDarkGray;              // Neutral Zone Text Color
input color                    InpColorPosNorm   = clrMediumSeaGreen;        // Moderate Positive Background Color
input color                    InpColorPosHigh   = clrDodgerBlue;            // Strong Positive Background Color
input color                    InpColorNegNorm   = clrCoral;                 // Moderate Negative Background Color
input color                    InpColorNegHigh   = clrCrimson;               // Strong Negative Background Color

//--- Persistent Core Engines (Zero Heap Churn, Chan O(1) Updates) ---
CBetaCalculator  g_beta_calc;
CAlphaCalculator g_alpha_calc;

//--- Persistent Working Buffers (Chronological) ---
double   g_beta_val[],  g_beta_col[];
double   g_alpha_val[], g_alpha_col[];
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

double          g_cur_beta       = EMPTY_VALUE;
double          g_cur_alpha      = EMPTY_VALUE;

//+------------------------------------------------------------------+
//| Helper: Map Shared Beta Sync Enum to Alpha Sync Enum             |
//+------------------------------------------------------------------+
ENUM_ALPHA_SYNC_MODE MapToAlphaSyncMode(const ENUM_BETA_SYNC_MODE mode)
  {
   switch(mode)
     {
      case BETA_SYNC_COMMON_BRIDGE:
         return ALPHA_SYNC_COMMON_BRIDGE;
      case BETA_SYNC_TIME_HOLD:
         return ALPHA_SYNC_TIME_HOLD;
      case BETA_SYNC_ACTIVE_OVERLAP:
      default:
         return ALPHA_SYNC_ACTIVE_OVERLAP;
     }
  }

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
//| Render Beta Value Cell                                           |
//+------------------------------------------------------------------+
void RenderBetaCell(const double val, const int x, const int y, const int w, const int h)
  {
   string text       = "Sync...";
   color  bg_color   = InpColorNeutralBG;
   color  text_color = clrSilver;

   if(val != EMPTY_VALUE)
     {
      text = DoubleToString(val, 3);

      if(val >= InpHighBetaLvl)
        {
         bg_color   = InpColorPosHigh;
         text_color = clrWhite;
        }
      else
         if(val >= InpLowBetaLvl)
           {
            bg_color   = InpColorPosNorm;
            text_color = clrWhite;
           }
         else
            if(val <= -InpHighBetaLvl)
              {
               bg_color   = InpColorNegHigh;
               text_color = clrWhite;
              }
            else
               if(val <= -InpLowBetaLvl)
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

   UpsertCell("Beta", text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Alpha Value Cell                                          |
//+------------------------------------------------------------------+
void RenderAlphaCell(const double val, const int x, const int y, const int w, const int h)
  {
   string text       = "Sync...";
   color  bg_color   = InpColorNeutralBG;
   color  text_color = clrSilver;

   if(val != EMPTY_VALUE)
     {
      int    digits = (InpScaleMode == CA_ALPHA_TSTAT_IR) ? 2 : 3;
      string arrow  = (val > 0.0) ? "▲ " : ((val < 0.0) ? "▼ " : "■ ");
      text          = arrow + DoubleToString(val, digits);

      if(val >= InpHighAlphaLvl)
        {
         bg_color   = InpColorPosHigh;
         text_color = clrWhite;
        }
      else
         if(val >= InpLowAlphaLvl)
           {
            bg_color   = InpColorPosNorm;
            text_color = clrWhite;
           }
         else
            if(val <= -InpHighAlphaLvl)
              {
               bg_color   = InpColorNegHigh;
               text_color = clrWhite;
              }
            else
               if(val <= -InpLowAlphaLvl)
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

   UpsertCell("Alpha", text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Full Widget HUD (Header + Active Symbol Data Row)         |
//+------------------------------------------------------------------+
void RenderWidget(void)
  {
   int col_w_sym   = 105;
   int col_w_bench = 115;
   int col_w_beta  = 85;
   int col_w_alpha = 105;
   int row_h       = 22;

   int header_y = InpTableY + row_h + 2; // Y grows UPWARD from bottom-left corner
   int row_y    = InpTableY;

   string tf_str    = StringSubstr(EnumToString(g_calc_timeframe), 7);
   string bar_tag   = (InpEvalBar == CA_WIDGET_BAR_CLOSED) ? " [C]" : "";
   string sync_str  = (InpSyncMode == BETA_SYNC_ACTIVE_OVERLAP) ? "Overlap" :
                      ((InpSyncMode == BETA_SYNC_COMMON_BRIDGE) ? "Bridge" : "Hold");
   string bench_lbl = InpBenchmarkSym + (InpInvertBench ? " (Inv)" : "");
   string alpha_hdr = (InpScaleMode == CA_ALPHA_CUM_PCT) ? "Alpha (%)" :
                      ((InpScaleMode == CA_ALPHA_BPS_BAR) ? "Alpha (bps)" : "Alpha (tStat)");

   int x_sym   = InpTableX;
   int x_bench = x_sym + col_w_sym + 2;
   int x_beta  = x_bench + col_w_bench + 2;
   int x_alpha = x_beta + col_w_beta + 2;

// 1. Header Row
   UpsertCell("H_Sym",   "Symbol (" + tf_str + ")" + bar_tag, x_sym, header_y, col_w_sym, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Bench", "Bench (" + sync_str + ")", x_bench, header_y, col_w_bench, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Beta",  StringFormat("Beta (%d)", InpBetaPeriod), x_beta, header_y, col_w_beta, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Alpha", alpha_hdr, x_alpha, header_y, col_w_alpha, row_h, InpHeaderBG, InpHeaderText);

// 2. Data Row
   UpsertCell("SymLbl",   _Symbol,   x_sym,   row_y, col_w_sym,   row_h, InpSymBG, InpSymText);
   UpsertCell("BenchLbl", bench_lbl, x_bench, row_y, col_w_bench, row_h, InpSymBG, InpSymText);
   RenderBetaCell(g_cur_beta,   x_beta,  row_y, col_w_beta,  row_h);
   RenderAlphaCell(g_cur_alpha, x_alpha, row_y, col_w_alpha, row_h);

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Ensure Working Buffer Sizes with 2048 Capacity Reservation       |
//+------------------------------------------------------------------+
void EnsureCalcBuffers(const int count)
  {
   if(ArraySize(g_beta_val) != count)
     {
      ArrayResize(g_beta_val,  count, 2048);
      ArrayResize(g_beta_col,  count, 2048);
      ArrayResize(g_alpha_val, count, 2048);
      ArrayResize(g_alpha_col, count, 2048);

      ArraySetAsSeries(g_beta_val,  false);
      ArraySetAsSeries(g_beta_col,  false);
      ArraySetAsSeries(g_alpha_val, false);
      ArraySetAsSeries(g_alpha_col, false);
     }
  }

//+------------------------------------------------------------------+
//| Update Metrics from Target Timeframe (Used by HTF & Timer Sync)  |
//+------------------------------------------------------------------+
bool UpdateTargetTimeframeMetrics(void)
  {
   int required_bars = MathMax(MathMax(InpBetaPeriod, InpAlphaPeriod) + 15, 50);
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

      bool ok_b = g_beta_calc.Calculate(g_calc_timeframe, g_htf_count, 0, g_htf_time, g_htf_close, g_beta_val, g_beta_col);
      bool ok_a = g_alpha_calc.Calculate(g_calc_timeframe, g_htf_count, 0, g_htf_time, g_htf_close, g_alpha_val, g_alpha_col);

      if(!ok_b || !ok_a)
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

      g_beta_calc.Calculate(g_calc_timeframe, g_htf_count, g_htf_count, g_htf_time, g_htf_close, g_beta_val, g_beta_col);
      g_alpha_calc.Calculate(g_calc_timeframe, g_htf_count, g_htf_count, g_htf_time, g_htf_close, g_alpha_val, g_alpha_col);
     }

   int target_idx = (InpEvalBar == CA_WIDGET_BAR_LIVE) ? (g_htf_count - 1) : (g_htf_count - 2);
   if(target_idx >= 0 && target_idx < g_htf_count)
     {
      g_cur_beta  = g_beta_val[target_idx];
      g_cur_alpha = g_alpha_val[target_idx];
     }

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
   g_cur_beta       = EMPTY_VALUE;
   g_cur_alpha      = EMPTY_VALUE;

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
   if(InpBetaPeriod < 3 || InpAlphaPeriod < 4 || InpMaxBars < 200 ||
      InpLowBetaLvl < 0.0 || InpHighBetaLvl <= InpLowBetaLvl ||
      InpLowAlphaLvl < 0.0 || InpHighAlphaLvl <= InpLowAlphaLvl)
     {
      Print("Critical Error: Invalid period, max bars, or threshold parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("CAW_%I64d_%s_%s_%d_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpBenchmarkSym,
                           InpBetaPeriod,
                           InpAlphaPeriod,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

// 4. Initialize Persistent Cross-Asset Beta & Alpha Engines
   if(!g_beta_calc.Init(_Symbol, InpBenchmarkSym, InpBetaPeriod, InpSyncMode, InpInvertBench,
                        CA_BETA_COLOR_REGIME, InpHighBetaLvl, InpLowBetaLvl, InpMaxBars))
     {
      Print("Critical Error: Failed to initialize Beta engine in Widget.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!g_alpha_calc.Init(_Symbol, InpBenchmarkSym, InpAlphaPeriod, MapToAlphaSyncMode(InpSyncMode),
                         InpScaleMode, CA_ALPHA_COLOR_REGIME, InpHighAlphaLvl, InpLowAlphaLvl, InpMaxBars))
     {
      Print("Critical Error: Failed to initialize Alpha engine in Widget.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Beta/Alpha HUD (%s vs %s)", EnumToString(g_calc_timeframe), InpBenchmarkSym));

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
   int required_bars = MathMax(MathMax(InpBetaPeriod, InpAlphaPeriod) + 15, 50);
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

      bool ok_b = g_beta_calc.Calculate(g_calc_timeframe, rates_total, prev_calculated, time, close, g_beta_val, g_beta_col);
      bool ok_a = g_alpha_calc.Calculate(g_calc_timeframe, rates_total, prev_calculated, time, close, g_alpha_val, g_alpha_col);

      if(!ok_b || !ok_a)
         return (prev_calculated > 0) ? prev_calculated : 0;

      g_direct_primed = true;

      int target_idx = (InpEvalBar == CA_WIDGET_BAR_LIVE) ? (rates_total - 1) : (rates_total - 2);
      if(target_idx >= 0 && target_idx < rates_total)
        {
         g_cur_beta  = g_beta_val[target_idx];
         g_cur_alpha = g_alpha_val[target_idx];
        }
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
