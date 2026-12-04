//+------------------------------------------------------------------+
//|                                    Correlation_Dashboard_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Dual-Horizon Cross-Asset Correlation Scanner with Overlap/Bridge/Hold Sync & DirectX Shields
#property description "Multi-Asset Dual-Timeframe Rolling Pearson Correlation Scanner against Benchmark (US500, VIX, BTC, etc.)."
#property description "Features 5-Zone Thermal Matrix, DirectX Anti-Bleed Shields & 1-Click Chart Symbol Switching."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Universal Correlation Engine & Sync Daemon ---
#include <MyIncludes\Correlation_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Dashboard Bar Evaluation Mode Enum
#ifndef ENUM_CORR_DASH_EVAL_BAR_DEFINED
#define ENUM_CORR_DASH_EVAL_BAR_DEFINED
enum ENUM_CORR_DASH_EVAL_BAR
  {
   CORR_DASH_BAR_LIVE,     // Live Forming Bar (Real-Time Scanner)
   CORR_DASH_BAR_CLOSED    // Last Finalized Closed Bar (Non-Repainting)
  };
#endif

//--- Input Parameters ---
input group "=== Asset Selection & General Settings ==="
input string                   InpSymbols        = "";                       // Symbols (Comma-separated, empty = Market Watch)
input int                      InpMaxSymbols     = 15;                       // Maximum Symbols to Display
input ENUM_CORR_DASH_EVAL_BAR  InpEvalBar        = CORR_DASH_BAR_LIVE;       // Evaluated Bar (Live vs Closed)
input int                      InpRefreshSeconds = 2;                        // Background Timer Fallback (Seconds)
input int                      InpInstanceID     = 1;                        // Unique Dashboard Instance ID

input group "=== Benchmark & Session Sync Settings ==="
input string                   InpBenchmarkSym   = "US500";                  // Benchmark Symbol (e.g., US500, USTEC, VIX, BTCUSD)
input ENUM_CORR_SYNC_MODE      InpSyncMode       = CORR_SYNC_ACTIVE_OVERLAP; // Session Sync Mode (Overlap / Bridge / Hold)
input ENUM_CA_CORR_DATA_MODE   InpDataMode       = CA_CORR_LOG_RETURNS;      // Series Mode (Log-Returns vs Raw Prices)
input bool                     InpInvertBench    = false;                    // Invert Benchmark Sign (e.g., for VIX)

input group "=== Slot 1: Tactical Correlation Horizon ==="
input string                   InpSlot1Label     = "Tact";                   // Slot 1 Header Prefix
input ENUM_TIMEFRAMES          InpSlot1TF        = PERIOD_CURRENT;           // Slot 1 Timeframe
input int                      InpSlot1Period    = 20;                       // Slot 1 Correlation Window (Min: 3)

input group "=== Slot 2: Strategic Correlation Horizon ==="
input bool                     InpShowSlot2      = true;                     // Display Strategic Slot 2 Column
input string                   InpSlot2Label     = "Macro";                  // Slot 2 Header Prefix
input ENUM_TIMEFRAMES          InpSlot2TF        = PERIOD_D1;                // Slot 2 Timeframe
input int                      InpSlot2Period    = 20;                       // Slot 2 Correlation Window (Min: 3)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Thresholds, Placement & Visuals (Pixels) ==="
input double                   InpStrongLevel    = 0.70;                     // Strong Correlation Threshold (0.10 .. 1.00)
input double                   InpWeakLevel      = 0.30;                     // Uncorrelated Dead-Zone Threshold (0.00 .. Strong)
input int                      InpTableX         = 20;                       // Table X Offset (From Left)
input int                      InpTableY         = 50;                       // Table Y Offset (From Top)
input int                      InpFontSize       = 9;                        // UI Font Size
input color                    InpHeaderBG       = clrDarkSlateGray;         // Header Background Color
input color                    InpHeaderText     = clrWhite;                 // Header Text Color
input color                    InpActiveSymBG    = clrSteelBlue;             // Active Chart Symbol Background
input color                    InpActiveSymText  = clrWhite;                 // Active Chart Symbol Text
input color                    InpSymBG          = clrLightGray;             // Inactive Symbol Background
input color                    InpSymText        = clrBlack;                 // Inactive Symbol Text
input color                    InpColorNeutralBG = clrWhite;                 // Uncorrelated Background Color
input color                    InpColorNeutralTx = clrDarkGray;              // Uncorrelated Text Color
input color                    InpColorPosNorm   = clrMediumSeaGreen;        // Moderate Positive Background Color
input color                    InpColorPosStrong = clrDodgerBlue;            // Strong Positive Background Color
input color                    InpColorNegNorm   = clrCoral;                 // Moderate Negative Background Color
input color                    InpColorNegStrong = clrCrimson;               // Strong Negative Background Color

//--- Persistent Working Buffers (Chronological, Zero Heap Churn) ---
string   g_symbols[];
int      g_symbols_total  = 0;
MqlRates g_bench_s1[];
int      g_bench_s1_cnt   = 0;
MqlRates g_bench_s2[];
int      g_bench_s2_cnt   = 0;
double   g_obs_x[];
double   g_obs_y[];

//--- Dashboard State ---
string          g_prefix         = "";
ENUM_TIMEFRAMES g_tf1            = PERIOD_CURRENT;
ENUM_TIMEFRAMES g_tf2            = PERIOD_D1;
bool            g_updating       = false;
ulong           g_last_render_ms = 0;

//+------------------------------------------------------------------+
//| Parse Target Symbol List (Custom CSV or Market Watch)            |
//+------------------------------------------------------------------+
void ParseSymbols(void)
  {
   ArrayFree(g_symbols);
   g_symbols_total = 0;

   if(InpSymbols != "" && InpSymbols != NULL)
     {
      string temp[];
      int split = StringSplit(InpSymbols, ',', temp);
      int valid = 0;

      for(int i = 0; i < split; i++)
        {
         string sym = temp[i];
         StringTrimLeft(sym);
         StringTrimRight(sym);

         if(sym != "" && SymbolInfoInteger(sym, SYMBOL_EXIST))
           {
            SymbolSelect(sym, true);
            ArrayResize(g_symbols, valid + 1);
            g_symbols[valid] = sym;
            valid++;
           }
         else
            if(sym != "")
              {
               PrintFormat("Dashboard Warning: Symbol '%s' not found on broker, skipping.", sym);
              }

         if(valid >= InpMaxSymbols)
            break;
        }
      g_symbols_total = valid;
     }
   else
     {
      int total = SymbolsTotal(true);
      int count = 0;
      for(int i = 0; i < total; i++)
        {
         string sym = SymbolName(i, true);
         if(sym != "" && sym != NULL)
           {
            ArrayResize(g_symbols, count + 1);
            g_symbols[count] = sym;
            count++;
           }
         if(count >= InpMaxSymbols)
            break;
        }
      g_symbols_total = count;
     }
  }

//+------------------------------------------------------------------+
//| Fetch Shared Benchmark History Once per Slot                     |
//+------------------------------------------------------------------+
bool PrepareSlotBenchmark(const ENUM_TIMEFRAMES tf, const int period, MqlRates &bench_arr[], int &out_cnt)
  {
   out_cnt = 0;
   int min_needed = period + 10;
   int bench_req  = MathMax(period * 6 + 100, 600);

   if(!CDataSync::EnsureHTFDataReady(InpBenchmarkSym, tf, min_needed))
      return false;

   int avail = iBars(InpBenchmarkSym, tf);
   if(avail < min_needed)
      return false;

   int to_copy = MathMin(avail, bench_req);
   out_cnt = CopyRates(InpBenchmarkSym, tf, 0, to_copy, bench_arr);
   if(out_cnt < min_needed)
      return false;

   ArraySetAsSeries(bench_arr, false);
   return true;
  }

//+------------------------------------------------------------------+
//| Compute Pearson Correlation for One Symbol on One Slot           |
//+------------------------------------------------------------------+
double ComputeSymbolSlotCorrelation(const string symbol, const ENUM_TIMEFRAMES tf, const int period,
                                    const MqlRates &bench_arr[], const int bench_cnt)
  {
   if(bench_cnt < period + 5)
      return EMPTY_VALUE;

   int needed = period + 10;
   if(!CDataSync::EnsureHTFDataReady(symbol, tf, needed))
      return EMPTY_VALUE;

   int sym_req = MathMax(period * 3 + 60, 250);
   MqlRates sym_rates[];
   int sym_copied = CopyRates(symbol, tf, 0, sym_req, sym_rates);
   if(sym_copied < needed)
      return EMPTY_VALUE;

   ArraySetAsSeries(sym_rates, false);

   int eval_end = (InpEvalBar == CORR_DASH_BAR_LIVE) ? (sym_copied - 1) : (sym_copied - 2);
   if(eval_end < period)
      return EMPTY_VALUE;

   int tf_sec = PeriodSeconds(tf);
   if(tf_sec < 1)
      tf_sec = 60;
   int max_gap_sec = (tf_sec >= 86400) ? 100000000 : (int)(tf_sec * 1.5);

   if(ArraySize(g_obs_x) < sym_copied)
     {
      ArrayResize(g_obs_x, sym_copied, 512);
      ArrayResize(g_obs_y, sym_copied, 512);
      ArraySetAsSeries(g_obs_x, false);
      ArraySetAsSeries(g_obs_y, false);
     }

   datetime oldest_b          = bench_arr[0].time;
   int      b_ptr             = 0;
   int      obs_count         = 0;
   bool     has_anchor        = false;
   datetime last_active_time  = 0;
   double   last_active_bench = 0.0;
   double   last_active_sym   = 0.0;
   double   bench_sign        = InpInvertBench ? -1.0 : 1.0;

// 1. Build Paired Observation Stream per SyncMode & DataMode
   for(int i = 0; i <= eval_end; i++)
     {
      datetime t        = sym_rates[i].time;
      double   target_c = sym_rates[i].close;

      if(t < oldest_b)
         continue;

      while(b_ptr + 1 < bench_cnt && bench_arr[b_ptr + 1].time <= t)
         b_ptr++;

      datetime b_time  = bench_arr[b_ptr].time;
      double   b_close = bench_arr[b_ptr].close;
      bool     bench_active = (t >= b_time && (t - b_time) < tf_sec);

      if(InpSyncMode != CORR_SYNC_TIME_HOLD && !bench_active)
         continue;

      if(InpDataMode == CA_CORR_RAW_PRICE)
        {
         g_obs_x[obs_count] = bench_sign * b_close;
         g_obs_y[obs_count] = target_c;
         obs_count++;
         continue;
        }

      if(!has_anchor)
        {
         has_anchor        = true;
         last_active_time  = t;
         last_active_bench = b_close;
         last_active_sym   = target_c;
         continue;
        }

      bool valid_obs = true;
      if(InpSyncMode == CORR_SYNC_ACTIVE_OVERLAP && (t - last_active_time) > max_gap_sec)
         valid_obs = false;

      if(valid_obs)
        {
         double rx = (b_close > 1.0e-12 && last_active_bench > 1.0e-12) ?
                     (bench_sign * MathLog(b_close / last_active_bench)) : 0.0;
         double ry = (target_c > 1.0e-12 && last_active_sym > 1.0e-12) ?
                     MathLog(target_c / last_active_sym) : 0.0;

         g_obs_x[obs_count] = rx;
         g_obs_y[obs_count] = ry;
         obs_count++;
        }

      last_active_time  = t;
      last_active_bench = b_close;
      last_active_sym   = target_c;
     }

   if(obs_count < period)
      return EMPTY_VALUE;

// 2. Exact 2-Pass Centered Pearson Correlation over Latest 'period' Observations
   int start = obs_count - period;
   double sx = 0.0, sy = 0.0;
   for(int j = start; j < obs_count; j++)
     {
      sx += g_obs_x[j];
      sy += g_obs_y[j];
     }

   double inv_n = 1.0 / (double)period;
   double mx    = sx * inv_n;
   double my    = sy * inv_n;

   double sxx = 0.0, sxy = 0.0, syy = 0.0;
   for(int j = start; j < obs_count; j++)
     {
      double dx = g_obs_x[j] - mx;
      double dy = g_obs_y[j] - my;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   if(sxx <= 1.0e-16 || syy <= 1.0e-16)
      return EMPTY_VALUE;

   double denom = MathSqrt(sxx * syy);
   if(denom <= 1.0e-16)
      return EMPTY_VALUE;

   double r = sxy / denom;
   if(r > 1.0)
      r = 1.0;
   else
      if(r < -1.0)
         r = -1.0;

   return r;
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
      ObjectSetInteger(0, shield_name, OBJPROP_CORNER,      CORNER_LEFT_UPPER);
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
      ObjectSetInteger(0, btn_name, OBJPROP_CORNER,      CORNER_LEFT_UPPER);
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
//| Render Correlation Cell for a Row & Slot                         |
//+------------------------------------------------------------------+
void RenderCorrCell(const string symbol, const string slot_tag, const double val,
                    const int x, const int y, const int w, const int h)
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

   UpsertCell(slot_tag + "_" + symbol, text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Full Dual-Horizon Correlation Dashboard                   |
//+------------------------------------------------------------------+
void RenderDashboard(void)
  {
   if(g_updating || g_symbols_total <= 0)
      return;

   g_updating = true;

   int col_w_sym  = 115;
   int col_w_corr = 115;
   int row_h      = 22;

// 1. Table Header Row (Top-Left Growing Downwards)
   int    header_y = InpTableY;
   string tf1_str  = StringSubstr(EnumToString(g_tf1), 7);
   string tf2_str  = StringSubstr(EnumToString(g_tf2), 7);
   string bar_tag  = (InpEvalBar == CORR_DASH_BAR_CLOSED) ? " [C]" : "";
   string inv_tag  = InpInvertBench ? " Inv" : "";
   string sym_hdr  = StringFormat("vs %s%s%s", InpBenchmarkSym, inv_tag, bar_tag);
   string s1_hdr   = StringFormat("%s (%s %d)", InpSlot1Label, tf1_str, InpSlot1Period);
   string s2_hdr   = StringFormat("%s (%s %d)", InpSlot2Label, tf2_str, InpSlot2Period);

   UpsertCell("H_Sym", sym_hdr, InpTableX, header_y, col_w_sym, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_S1",  s1_hdr,  InpTableX + col_w_sym + 2, header_y, col_w_corr, row_h, InpHeaderBG, InpHeaderText);
   if(InpShowSlot2)
      UpsertCell("H_S2", s2_hdr, InpTableX + col_w_sym + col_w_corr + 4, header_y, col_w_corr, row_h, InpHeaderBG, InpHeaderText);

// 2. Fetch Shared Benchmark History Once per Slot
   bool s1_ready = PrepareSlotBenchmark(g_tf1, InpSlot1Period, g_bench_s1, g_bench_s1_cnt);

   bool s2_ready = false;
   bool reuse_s1 = false;
   if(InpShowSlot2)
     {
      if(g_tf2 == g_tf1 && InpSlot2Period <= InpSlot1Period && s1_ready)
        {
         s2_ready = true;
         reuse_s1 = true;
        }
      else
        {
         s2_ready = PrepareSlotBenchmark(g_tf2, InpSlot2Period, g_bench_s2, g_bench_s2_cnt);
        }
     }

// 3. Render Each Asset Row
   for(int r = 0; r < g_symbols_total; r++)
     {
      string sym   = g_symbols[r];
      int    row_y = InpTableY + row_h + 2 + (r * (row_h + 2));

      bool  is_active = (sym == _Symbol);
      color s_bg      = is_active ? InpActiveSymBG   : InpSymBG;
      color s_tx      = is_active ? InpActiveSymText : InpSymText;

      // Clickable Symbol Switcher Button (Prefix *_SymBtn_* per §15.5)
      UpsertCell("_SymBtn_" + sym, sym, InpTableX, row_y, col_w_sym, row_h, s_bg, s_tx);

      double val_s1 = s1_ready ? ComputeSymbolSlotCorrelation(sym, g_tf1, InpSlot1Period, g_bench_s1, g_bench_s1_cnt) : EMPTY_VALUE;
      RenderCorrCell(sym, "S1", val_s1, InpTableX + col_w_sym + 2, row_y, col_w_corr, row_h);

      if(InpShowSlot2)
        {
         double val_s2 = EMPTY_VALUE;
         if(s2_ready)
           {
            if(reuse_s1)
               val_s2 = ComputeSymbolSlotCorrelation(sym, g_tf1, InpSlot2Period, g_bench_s1, g_bench_s1_cnt);
            else
               val_s2 = ComputeSymbolSlotCorrelation(sym, g_tf2, InpSlot2Period, g_bench_s2, g_bench_s2_cnt);
           }
         RenderCorrCell(sym, "S2", val_s2, InpTableX + col_w_sym + col_w_corr + 4, row_y, col_w_corr, row_h);
        }
     }

   ChartRedraw(0);
   g_updating = false;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_updating       = false;
   g_last_render_ms = 0;
   g_bench_s1_cnt   = 0;
   g_bench_s2_cnt   = 0;

// 1. Timeframe Resolution
   g_tf1 = (InpSlot1TF == PERIOD_CURRENT) ? (ENUM_TIMEFRAMES)Period() : InpSlot1TF;
   g_tf2 = (InpSlot2TF == PERIOD_CURRENT) ? (ENUM_TIMEFRAMES)Period() : InpSlot2TF;

// 2. Validate Core Inputs & Benchmark Existence
   if(InpMaxSymbols < 1 || InpSlot1Period < 3 || InpSlot2Period < 3 ||
      InpWeakLevel < 0.0 || InpStrongLevel < 0.10 || InpStrongLevel > 1.0 || InpWeakLevel > InpStrongLevel)
     {
      Print("Critical Error: Invalid dashboard period, max symbols, or correlation threshold parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!SymbolInfoInteger(InpBenchmarkSym, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Benchmark symbol '%s' does not exist on broker.", InpBenchmarkSym);
      return INIT_PARAMETERS_INCORRECT;
     }
   SymbolSelect(InpBenchmarkSym, true);

// 3. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("CDW_%I64d_%s_%d_",
                           ChartID(),
                           InpBenchmarkSym,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

// 4. Parse Target Symbols & Render Initial Dashboard
   ParseSymbols();
   if(g_symbols_total <= 0)
     {
      Print("Critical Error: No valid target symbols found for Correlation Dashboard.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Correlation Dashboard (vs %s)", InpBenchmarkSym));

   RenderDashboard();
   EventSetTimer(MathMax(1, InpRefreshSeconds));

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, g_prefix);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Custom Indicator Calculation Loop (Throttled >= 250 ms)          |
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
   ulong current_ms = GetTickCount64();
   if(prev_calculated == 0 || (current_ms - g_last_render_ms >= 250))
     {
      g_last_render_ms = current_ms;
      RenderDashboard();
     }
   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Background Sync & Off-Hours Refresh)      |
//+------------------------------------------------------------------+
void OnTimer()
  {
   g_last_render_ms = GetTickCount64();
   RenderDashboard();
  }

//+------------------------------------------------------------------+
//| OnChartEvent (Interactive 1-Click Chart Symbol Switcher)         |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(StringFind(sparam, g_prefix) != 0)
      return;

   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

   if(StringFind(sparam, "_SymBtn_") != -1)
     {
      string symbol = ObjectGetString(0, sparam, OBJPROP_TEXT);
      if(symbol != "" && symbol != NULL && symbol != _Symbol)
        {
         ChartSetSymbolPeriod(0, symbol, _Period);
        }
      else
        {
         ChartRedraw(0);
        }
     }
   else
     {
      ChartRedraw(0);
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
