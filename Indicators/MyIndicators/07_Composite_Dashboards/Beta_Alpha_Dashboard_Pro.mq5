//+------------------------------------------------------------------+
//|                                   Beta_Alpha_Dashboard_Pro.mq5   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Universal Cross-Asset Edition: Single-Pass Benchmark, Overlap/Bridge/Hold & 1-Click Switcher
#property description "Multi-Asset Cross-Asset Beta & Alpha Comparative Scanner against Benchmark (US500, VIX, BTC, etc.)."
#property description "Handles asynchronous sessions with DirectX Anti-Bleed Shields & 1-Click Chart Switching."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Universal Engines & Sync Daemon ---
#include <MyIncludes\Beta_Calculator.mqh>
#include <MyIncludes\Alpha_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Dashboard Bar Evaluation Mode Enum
#ifndef ENUM_CA_DASH_EVAL_BAR_DEFINED
#define ENUM_CA_DASH_EVAL_BAR_DEFINED
enum ENUM_CA_DASH_EVAL_BAR
  {
   CA_DASH_BAR_LIVE,       // Live Forming Bar (Real-Time Scanner)
   CA_DASH_BAR_CLOSED      // Last Finalized Closed Bar (Non-Repainting)
  };
#endif

//--- Input Parameters ---
input group "=== Asset Selection & Timeframe Settings ==="
input string                   InpSymbols        = "";                       // Symbols (Comma-separated, empty = Market Watch)
input int                      InpMaxSymbols     = 15;                       // Maximum Symbols to Display
input ENUM_TIMEFRAMES          InpTimeframe      = PERIOD_CURRENT;           // Calculation Timeframe (Current or HTF)
input ENUM_CA_DASH_EVAL_BAR    InpEvalBar        = CA_DASH_BAR_LIVE;         // Evaluated Bar (Live vs Closed)
input int                      InpRefreshSeconds = 2;                        // Background Timer Fallback (Seconds)
input int                      InpInstanceID     = 1;                        // Unique Dashboard Instance ID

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
input group "=== Dashboard Placement & Visuals (Pixels) ==="
input int                      InpTableX         = 20;                       // Table X Offset (From Left)
input int                      InpTableY         = 50;                       // Table Y Offset (From Top)
input int                      InpFontSize       = 9;                        // UI Font Size
input color                    InpHeaderBG       = clrDarkSlateGray;         // Header Background Color
input color                    InpHeaderText     = clrWhite;                 // Header Text Color
input color                    InpActiveSymBG    = clrSteelBlue;             // Active Chart Symbol Background
input color                    InpActiveSymText  = clrWhite;                 // Active Chart Symbol Text
input color                    InpSymBG          = clrLightGray;             // Inactive Symbol Background
input color                    InpSymText        = clrBlack;                 // Inactive Symbol Text
input color                    InpColorNeutralBG = clrWhite;                 // Neutral Zone Background Color
input color                    InpColorNeutralTx = clrDarkGray;              // Neutral Zone Text Color
input color                    InpColorPosNorm   = clrMediumSeaGreen;        // Moderate Positive Background Color
input color                    InpColorPosHigh   = clrDodgerBlue;            // Strong Positive Background Color
input color                    InpColorNegNorm   = clrCoral;                 // Moderate Negative Background Color
input color                    InpColorNegHigh   = clrCrimson;               // Strong Negative Background Color

//--- Persistent Working Buffers (Chronological, Zero Heap Churn) ---
string   g_symbols[];
int      g_symbols_total  = 0;
MqlRates g_bench_rates[];
int      g_bench_count    = 0;
double   g_obs_x[];
double   g_obs_y[];

//--- Dashboard State ---
string          g_prefix         = "";
ENUM_TIMEFRAMES g_calc_timeframe = PERIOD_CURRENT;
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
//| Fetch Shared Benchmark History Once per Render Cycle             |
//+------------------------------------------------------------------+
bool PrepareBenchmarkHistory(void)
  {
   int max_p       = MathMax(InpBetaPeriod, InpAlphaPeriod);
   int min_needed  = max_p + 10;
   int bench_req   = MathMax(max_p * 6 + 100, 600);

   if(!CDataSync::EnsureHTFDataReady(InpBenchmarkSym, g_calc_timeframe, min_needed))
      return false;

   int avail = iBars(InpBenchmarkSym, g_calc_timeframe);
   if(avail < min_needed)
      return false;

   int to_copy = MathMin(avail, bench_req);
   g_bench_count = CopyRates(InpBenchmarkSym, g_calc_timeframe, 0, to_copy, g_bench_rates);
   if(g_bench_count < min_needed)
      return false;

   ArraySetAsSeries(g_bench_rates, false);
   return true;
  }

//+------------------------------------------------------------------+
//| Compute Beta & Alpha for One Symbol with Async Session Sync      |
//+------------------------------------------------------------------+
void ComputeSymbolBetaAlpha(const string symbol, double &out_beta, double &out_alpha)
  {
   out_beta  = EMPTY_VALUE;
   out_alpha = EMPTY_VALUE;

   int max_p  = MathMax(InpBetaPeriod, InpAlphaPeriod);
   int needed = max_p + 10;

   if(!CDataSync::EnsureHTFDataReady(symbol, g_calc_timeframe, needed))
      return;

   int sym_req = MathMax(max_p * 3 + 60, 250);
   MqlRates sym_rates[];
   int sym_copied = CopyRates(symbol, g_calc_timeframe, 0, sym_req, sym_rates);
   if(sym_copied < needed)
      return;

   ArraySetAsSeries(sym_rates, false);

   int eval_end = (InpEvalBar == CA_DASH_BAR_LIVE) ? (sym_copied - 1) : (sym_copied - 2);
   if(eval_end < max_p)
      return;

   int tf_sec = PeriodSeconds(g_calc_timeframe);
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

   datetime oldest_b          = g_bench_rates[0].time;
   int      b_ptr             = 0;
   int      obs_count         = 0;
   bool     has_anchor        = false;
   datetime last_active_time  = 0;
   double   last_active_bench = 0.0;
   double   last_active_sym   = 0.0;

// 1. Build Paired Observation Stream (Raw Benchmark Returns X vs Target Returns Y)
   for(int i = 0; i <= eval_end; i++)
     {
      datetime t        = sym_rates[i].time;
      double   target_c = sym_rates[i].close;

      if(t < oldest_b)
         continue;

      while(b_ptr + 1 < g_bench_count && g_bench_rates[b_ptr + 1].time <= t)
         b_ptr++;

      datetime b_time  = g_bench_rates[b_ptr].time;
      double   b_close = g_bench_rates[b_ptr].close;
      bool     bench_active = (t >= b_time && (t - b_time) < tf_sec);

      if(InpSyncMode != BETA_SYNC_TIME_HOLD && !bench_active)
         continue;

      if(!has_anchor)
        {
         has_anchor        = true;
         last_active_time  = t;
         last_active_bench = b_close;
         last_active_sym   = target_c;
         continue;
        }

      bool valid_obs = true;
      if(InpSyncMode == BETA_SYNC_ACTIVE_OVERLAP && (t - last_active_time) > max_gap_sec)
         valid_obs = false;

      if(valid_obs)
        {
         double rx = (b_close > 1.0e-12 && last_active_bench > 1.0e-12) ? MathLog(b_close / last_active_bench) : 0.0;
         double ry = (target_c > 1.0e-12 && last_active_sym > 1.0e-12) ? MathLog(target_c / last_active_sym) : 0.0;

         g_obs_x[obs_count] = rx;
         g_obs_y[obs_count] = ry;
         obs_count++;
        }

      last_active_time  = t;
      last_active_bench = b_close;
      last_active_sym   = target_c;
     }

// 2. Compute Exact 2-Pass Beta over Latest InpBetaPeriod Observations
   if(obs_count >= InpBetaPeriod)
     {
      int b_start = obs_count - InpBetaPeriod;
      double sx = 0.0, sy = 0.0;
      for(int j = b_start; j < obs_count; j++)
        {
         sx += g_obs_x[j];
         sy += g_obs_y[j];
        }

      double inv_nb = 1.0 / (double)InpBetaPeriod;
      double mx = sx * inv_nb;
      double my = sy * inv_nb;
      double sxx = 0.0, sxy = 0.0;

      for(int j = b_start; j < obs_count; j++)
        {
         double dx = g_obs_x[j] - mx;
         double dy = g_obs_y[j] - my;
         sxx += dx * dx;
         sxy += dx * dy;
        }

      if(sxx > 1.0e-16)
        {
         double bench_sign = InpInvertBench ? -1.0 : 1.0;
         out_beta = (sxy / sxx) * bench_sign;
        }
     }

// 3. Compute Exact 2-Pass Alpha over Latest InpAlphaPeriod Observations
   if(obs_count >= InpAlphaPeriod)
     {
      int a_start = obs_count - InpAlphaPeriod;
      double sx = 0.0, sy = 0.0;
      for(int j = a_start; j < obs_count; j++)
        {
         sx += g_obs_x[j];
         sy += g_obs_y[j];
        }

      double inv_na = 1.0 / (double)InpAlphaPeriod;
      double mx = sx * inv_na;
      double my = sy * inv_na;
      double sxx = 0.0, sxy = 0.0, syy = 0.0;

      for(int j = a_start; j < obs_count; j++)
        {
         double dx = g_obs_x[j] - mx;
         double dy = g_obs_y[j] - my;
         sxx += dx * dx;
         sxy += dx * dy;
         syy += dy * dy;
        }

      if(sxx > 1.0e-16)
        {
         double beta_raw  = sxy / sxx;
         double alpha_obs = my - beta_raw * mx;

         if(InpScaleMode == CA_ALPHA_CUM_PCT)
            out_alpha = alpha_obs * (double)InpAlphaPeriod * 100.0;
         else
            if(InpScaleMode == CA_ALPHA_BPS_BAR)
               out_alpha = alpha_obs * 10000.0;
            else
              {
               double rss       = MathMax(0.0, syy - beta_raw * sxy);
               double sigma_eps = MathSqrt(rss / (double)(InpAlphaPeriod - 2));
               if(sigma_eps > 1.0e-12)
                  out_alpha = (alpha_obs * MathSqrt((double)InpAlphaPeriod)) / sigma_eps;
              }
        }
     }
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
//| Render Beta Cell for a Row                                       |
//+------------------------------------------------------------------+
void RenderBetaCell(const string symbol, const double val, const int x, const int y, const int w, const int h)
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

   UpsertCell("Beta_" + symbol, text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Alpha Cell for a Row                                      |
//+------------------------------------------------------------------+
void RenderAlphaCell(const string symbol, const double val, const int x, const int y, const int w, const int h)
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

   UpsertCell("Alpha_" + symbol, text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Full Comparative Cross-Asset Dashboard                    |
//+------------------------------------------------------------------+
void RenderDashboard(void)
  {
   if(g_updating || g_symbols_total <= 0)
      return;

   g_updating = true;

   int col_w_sym   = 115;
   int col_w_beta  = 115;
   int col_w_alpha = 120;
   int row_h       = 22;

// 1. Table Header Row (Top-Left Growing Downwards)
   int    header_y  = InpTableY;
   string tf_str    = StringSubstr(EnumToString(g_calc_timeframe), 7);
   string bar_tag   = (InpEvalBar == CA_DASH_BAR_CLOSED) ? " [C]" : "";
   string sync_str  = (InpSyncMode == BETA_SYNC_ACTIVE_OVERLAP) ? "Overlap" :
                      ((InpSyncMode == BETA_SYNC_COMMON_BRIDGE) ? "Bridge" : "Hold");
   string scale_str = (InpScaleMode == CA_ALPHA_CUM_PCT) ? "%" :
                      ((InpScaleMode == CA_ALPHA_BPS_BAR) ? "bps" : "tStat");
   string bench_hdr = StringFormat("Beta (%s%s)", InpBenchmarkSym, InpInvertBench ? " Inv" : "");
   string alpha_hdr = StringFormat("Alpha (%s %s)", sync_str, scale_str);

   UpsertCell("H_Sym",   "Symbol (" + tf_str + ")" + bar_tag, InpTableX, header_y, col_w_sym, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Beta",  bench_hdr, InpTableX + col_w_sym + 2, header_y, col_w_beta, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Alpha", alpha_hdr, InpTableX + col_w_sym + col_w_beta + 4, header_y, col_w_alpha, row_h, InpHeaderBG, InpHeaderText);

// 2. Fetch Shared Benchmark History Once for All Rows
   bool bench_ready = PrepareBenchmarkHistory();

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

      double beta_val  = EMPTY_VALUE;
      double alpha_val = EMPTY_VALUE;

      if(bench_ready)
         ComputeSymbolBetaAlpha(sym, beta_val, alpha_val);

      RenderBetaCell(sym,  beta_val,  InpTableX + col_w_sym + 2, row_y, col_w_beta,  row_h);
      RenderAlphaCell(sym, alpha_val, InpTableX + col_w_sym + col_w_beta + 4, row_y, col_w_alpha, row_h);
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
   g_bench_count    = 0;

// 1. Timeframe Resolution
   g_calc_timeframe = InpTimeframe;
   if(g_calc_timeframe == PERIOD_CURRENT)
      g_calc_timeframe = (ENUM_TIMEFRAMES)Period();

// 2. Validate Core Inputs & Benchmark Existence
   if(InpMaxSymbols < 1 || InpBetaPeriod < 3 || InpAlphaPeriod < 4 ||
      InpLowBetaLvl < 0.0 || InpHighBetaLvl <= InpLowBetaLvl ||
      InpLowAlphaLvl < 0.0 || InpHighAlphaLvl <= InpLowAlphaLvl)
     {
      Print("Critical Error: Invalid dashboard period, max symbols, or threshold parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!SymbolInfoInteger(InpBenchmarkSym, SYMBOL_EXIST))
     {
      PrintFormat("Critical Error: Benchmark symbol '%s' does not exist on broker.", InpBenchmarkSym);
      return INIT_PARAMETERS_INCORRECT;
     }
   SymbolSelect(InpBenchmarkSym, true);

// 3. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("CAD_%I64d_%s_%s_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpBenchmarkSym,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

// 4. Parse Target Symbols & Render Initial Dashboard
   ParseSymbols();
   if(g_symbols_total <= 0)
     {
      Print("Critical Error: No valid target symbols found for Cross-Asset Dashboard.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Beta/Alpha Dashboard (%s vs %s)", EnumToString(g_calc_timeframe), InpBenchmarkSym));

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
