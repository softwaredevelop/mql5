//+------------------------------------------------------------------+
//|                                 FX_Correlation_Dashboard_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Enterprise 2-Column Scanner: Custom/EW7 Benchmark, 4-Corner UI, Widget Mode & Shields
#property description "Multi-Asset FX Rolling Pearson Correlation Scanner against Custom/Synthetic Benchmark or EW7."
#property description "Supports 4-Corner Anchoring, Group Title Header, Single-Row Active Chart Mode & 1-Click Switching."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Specialized FX Engine & Sync Daemon ---
#include <MyIncludes\FX_Correlation_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Dashboard Bar Evaluation Mode Enum
#ifndef ENUM_FX_DASH_EVAL_BAR_DEFINED
#define ENUM_FX_DASH_EVAL_BAR_DEFINED
enum ENUM_FX_DASH_EVAL_BAR
  {
   DASH_BAR_LIVE,          // Live Forming Bar (Real-Time Scanner)
   DASH_BAR_CLOSED         // Last Finalized Closed Bar (Non-Repainting)
  };
#endif

//--- 4-Corner Anchor Enum
#ifndef ENUM_FXD_CORNER_DEFINED
#define ENUM_FXD_CORNER_DEFINED
enum ENUM_FXD_CORNER
  {
   FXD_TOP_LEFT     = CORNER_LEFT_UPPER,   // Anchor: Top-Left Corner
   FXD_BOTTOM_LEFT  = CORNER_LEFT_LOWER,   // Anchor: Bottom-Left Corner
   FXD_TOP_RIGHT    = CORNER_RIGHT_UPPER,  // Anchor: Top-Right Corner
   FXD_BOTTOM_RIGHT = CORNER_RIGHT_LOWER   // Anchor: Bottom-Right Corner
  };
#endif

//--- Input Parameters ---
input group "=== Asset Selection & Timeframe Settings ==="
input string                 InpSymbols         = "EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"; // Symbols (CSV; Empty & Max=1 -> Widget)
input int                    InpMaxSymbols      = 15;                     // Maximum Displayed Rows (1 = Widget Mode if CSV Empty)
input ENUM_TIMEFRAMES        InpTimeframe       = PERIOD_CURRENT;         // Calculation Timeframe (Current or HTF)
input ENUM_FX_DASH_EVAL_BAR  InpEvalBar         = DASH_BAR_LIVE;          // Evaluated Bar (Live vs Closed)
input int                    InpRefreshSeconds  = 2;                      // Background Timer Fallback (Seconds)
input int                    InpInstanceID      = 1;                      // Unique Dashboard Instance ID

input group "=== Benchmark Source Settings ==="
input ENUM_FX_BENCH_SOURCE   InpBenchSource     = FX_BENCH_CUSTOM_SYMBOL; // Benchmark Source (Custom Symbol / EW7 Basket)
input string                 InpBenchmarkSymbol = "USD_EW5";              // Custom/Synthetic Benchmark Symbol Name

input group "=== FX Correlation Settings ==="
input int                    InpCorrPeriod      = 20;                     // Rolling Correlation Window (Min: 3)
input ENUM_FX_CORR_DATA_MODE InpDataMode        = FX_CORR_LOG_RETURNS;    // Series Mode (Log-Returns vs Raw Prices)
input ENUM_FX_ORIENT_MODE    InpOrientMode      = FX_ORIENT_ALIGNED;      // Pair Orientation (Auto-Aligned / Raw Chart)
input double                 InpStrongLevel     = 0.70;                   // Strong Correlation Threshold (0.10 .. 1.00)
input double                 InpWeakLevel       = 0.30;                   // Uncorrelated Dead-Zone Threshold (0.00 .. Strong)

input group "=== Built-In EW7 & Target Symbol Affix Settings ==="
input string                 InpSymbolPrefix    = "";                     // Broker Symbol Prefix (Applied to CSV Targets / EW7)
input string                 InpSymbolSuffix    = "";                     // Broker Symbol Suffix (Applied to CSV Targets / EW7)
input string                 InpSymEURUSD       = "EURUSD";               // EW7 EUR/USD Base Name (Only if EW7_INTERNAL)
input string                 InpSymGBPUSD       = "GBPUSD";               // EW7 GBP/USD Base Name (Only if EW7_INTERNAL)
input string                 InpSymAUDUSD       = "AUDUSD";               // EW7 AUD/USD Base Name (Only if EW7_INTERNAL)
input string                 InpSymNZDUSD       = "NZDUSD";               // EW7 NZD/USD Base Name (Only if EW7_INTERNAL)
input string                 InpSymUSDJPY       = "USDJPY";               // EW7 USD/JPY Base Name (Only if EW7_INTERNAL)
input string                 InpSymUSDCHF       = "USDCHF";               // EW7 USD/CHF Base Name (Only if EW7_INTERNAL)
input string                 InpSymUSDCAD       = "USDCAD";               // EW7 USD/CAD Base Name (Only if EW7_INTERNAL)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Placement, Group Header & Sizing (Pixels) ==="
input ENUM_FXD_CORNER        InpAnchorCorner    = FXD_TOP_LEFT;           // Dashboard Anchor Corner
input int                    InpTableX          = 20;                     // Horizontal Offset (From Corner)
input int                    InpTableY          = 50;                     // Vertical Offset (From Corner)
input int                    InpColSymWidth     = 110;                    // Symbol Column Width (Pixels)
input int                    InpColCorrWidth    = 100;                    // FX Correlation Column Width (Pixels)
input int                    InpRowHeight       = 22;                     // Row Height (Pixels)
input int                    InpGap             = 2;                      // Gap Between Cells (Pixels)
input int                    InpFontSize        = 9;                      // UI Font Size
input bool                   InpShowTitleHeader = false;                  // Display Optional Group Header Bar Above Table
input string                 InpTitleText       = "FX Correlation";       // Group Header Bar Title

input group "=== Visual Theme Colors ==="
input color                  InpTitleBG         = clrMidnightBlue;        // Group Header Background Color
input color                  InpTitleTextCol    = clrWhite;               // Group Header Text Color
input color                  InpHeaderBG        = clrDarkSlateGray;       // Column Header Background Color
input color                  InpHeaderText      = clrWhite;               // Column Header Text Color
input color                  InpActiveSymBG     = clrSteelBlue;           // Active Chart Symbol Background
input color                  InpActiveSymText   = clrWhite;               // Active Chart Symbol Text
input color                  InpSymBG           = clrLightGray;           // Inactive Symbol Background
input color                  InpSymText         = clrBlack;               // Inactive Symbol Text
input color                  InpColorNeutralBG  = clrWhite;               // Uncorrelated Zone Background Color
input color                  InpColorNeutralTx  = clrDarkGray;            // Uncorrelated Zone Text Color
input color                  InpColorPosNorm    = clrMediumSeaGreen;      // Moderate Positive Background Color
input color                  InpColorPosStrong  = clrDodgerBlue;          // Strong Positive Background Color
input color                  InpColorNegNorm    = clrCoral;               // Moderate Negative Background Color
input color                  InpColorNegStrong  = clrCrimson;             // Strong Negative Background Color

//--- Shared Single-Pass EW7 USD Index Engine (Used when InpBenchSource = FX_BENCH_EW7_INTERNAL) ---
CUSDIndexCalculator g_usd_bench;

//--- Persistent Working Buffers (Chronological, Zero Heap Churn) ---
string   g_symbols[];
int      g_symbols_total  = 0;
int      g_last_mw_total  = -1;
string   g_active_sym     = "";
string   g_bench_symbol   = "";
datetime g_bench_time[];
double   g_bench_idx[];
double   g_bench_col[];
double   g_bench_obs[];
double   g_sym_closes[];
double   g_sym_obs[];
int      g_bench_count    = 0;
int      g_min_req_bars   = 30;
int      g_lookback_bars  = 250;

//--- Dashboard State ---
string          g_prefix         = "";
ENUM_TIMEFRAMES g_calc_timeframe = PERIOD_CURRENT;
bool            g_updating       = false;
ulong           g_last_render_ms = 0;

//+------------------------------------------------------------------+
//| Helper: Apply Broker Prefix/Suffix Safely if Not Already Present |
//+------------------------------------------------------------------+
string ApplyAffixes(const string raw_sym)
  {
   string s = raw_sym;
   StringTrimLeft(s);
   StringTrimRight(s);
   if(s == "")
      return "";

   if(InpSymbolPrefix != "" && StringFind(s, InpSymbolPrefix) != 0)
      s = InpSymbolPrefix + s;

   int s_len   = StringLen(s);
   int suf_len = StringLen(InpSymbolSuffix);
   if(suf_len > 0)
     {
      if(s_len < suf_len || StringSubstr(s, s_len - suf_len) != InpSymbolSuffix)
         s = s + InpSymbolSuffix;
     }
   return s;
  }

//+------------------------------------------------------------------+
//| Parse Symbols (CSV, Market Watch, or 1-Row Active Chart Widget)  |
//+------------------------------------------------------------------+
void ParseSymbols(void)
  {
   ArrayFree(g_symbols);
   g_symbols_total = 0;

   int max_rows = MathMax(1, InpMaxSymbols);

   if(InpSymbols != "" && InpSymbols != NULL)
     {
      string temp[];
      int split = StringSplit(InpSymbols, ',', temp);
      int valid = 0;

      for(int i = 0; i < split; i++)
        {
         string sym = ApplyAffixes(temp[i]);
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
               PrintFormat("FX Correlation Dashboard Warning: Symbol '%s' not found on broker, skipping.", sym);
              }

         if(valid >= max_rows)
            break;
        }
      g_symbols_total = valid;
     }
   else
      if(max_rows == 1)
        {
         ArrayResize(g_symbols, 1);
         g_symbols[0]    = _Symbol;
         g_symbols_total = 1;
        }
      else
        {
         int total = SymbolsTotal(true);
         g_last_mw_total = total;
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
            if(count >= max_rows)
               break;
           }
         g_symbols_total = count;
        }
  }

//+------------------------------------------------------------------+
//| Resolve USD Base/Quote Orientation Sign for Target FX Pair       |
//+------------------------------------------------------------------+
double ResolveCorrSign(const string symbol)
  {
   if(InpOrientMode == FX_ORIENT_RAW)
      return 1.0;

   string base   = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
   string profit = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);
   StringToUpper(base);
   StringToUpper(profit);

   if(base == "USD")
      return 1.0;
   if(profit == "USD")
      return -1.0;

   string upper_sym = symbol;
   StringToUpper(upper_sym);
   int pos = StringFind(upper_sym, "USD");
   if(pos == 0)
      return 1.0;
   if(pos > 0)
      return -1.0;

   return 1.0;
  }

//+------------------------------------------------------------------+
//| Compute Shared Benchmark Once per Render Cycle (Custom or EW7)   |
//+------------------------------------------------------------------+
bool PrepareBenchmark(void)
  {
   if(InpBenchSource == FX_BENCH_CUSTOM_SYMBOL)
     {
      if(!CDataSync::EnsureHTFDataReady(g_bench_symbol, g_calc_timeframe, g_min_req_bars))
         return false;

      int avail = iBars(g_bench_symbol, g_calc_timeframe);
      if(avail < g_min_req_bars)
         return false;

      g_bench_count = MathMin(avail, g_lookback_bars);

      if(ArraySize(g_bench_time) != g_bench_count)
        {
         ArrayResize(g_bench_time, g_bench_count, 512);
         ArrayResize(g_bench_idx,  g_bench_count, 512);
         ArrayResize(g_bench_obs,  g_bench_count, 512);

         ArraySetAsSeries(g_bench_time, false);
         ArraySetAsSeries(g_bench_idx,  false);
         ArraySetAsSeries(g_bench_obs,  false);
        }

      MqlRates bench_rates[];
      ArraySetAsSeries(bench_rates, false);
      if(CopyRates(g_bench_symbol, g_calc_timeframe, 0, g_bench_count, bench_rates) != g_bench_count)
         return false;
      ArraySetAsSeries(bench_rates, false);

      for(int i = 0; i < g_bench_count; i++)
        {
         g_bench_time[i] = bench_rates[i].time;
         g_bench_idx[i]  = bench_rates[i].close;
        }
     }
   else
     {
      for(int s = 0; s < USD_BASKET_SIZE; s++)
        {
         if(!CDataSync::EnsureHTFDataReady(g_usd_bench.GetSymbol(s), g_calc_timeframe, g_min_req_bars))
            return false;
        }

      string ref_sym = g_usd_bench.GetSymbol(0);
      int avail = iBars(ref_sym, g_calc_timeframe);
      if(avail < g_min_req_bars)
         return false;

      g_bench_count = MathMin(avail, g_lookback_bars);

      if(ArraySize(g_bench_time) != g_bench_count)
        {
         ArrayResize(g_bench_time, g_bench_count, 512);
         ArrayResize(g_bench_idx,  g_bench_count, 512);
         ArrayResize(g_bench_col,  g_bench_count, 512);
         ArrayResize(g_bench_obs,  g_bench_count, 512);

         ArraySetAsSeries(g_bench_time, false);
         ArraySetAsSeries(g_bench_idx,  false);
         ArraySetAsSeries(g_bench_col,  false);
         ArraySetAsSeries(g_bench_obs,  false);
        }

      if(CopyTime(ref_sym, g_calc_timeframe, 0, g_bench_count, g_bench_time) != g_bench_count)
         return false;

      if(!g_usd_bench.Calculate(g_calc_timeframe, g_bench_count, 0, g_bench_time, g_bench_idx, g_bench_col))
         return false;
     }

   if(InpDataMode == FX_CORR_LOG_RETURNS)
     {
      g_bench_obs[0] = EMPTY_VALUE;
      for(int i = 1; i < g_bench_count; i++)
        {
         double cur  = g_bench_idx[i];
         double prev = g_bench_idx[i - 1];
         g_bench_obs[i] = (cur > 1.0e-12 && prev > 1.0e-12 && cur != EMPTY_VALUE && prev != EMPTY_VALUE) ?
                          MathLog(cur / prev) : EMPTY_VALUE;
        }
     }
   else
     {
      for(int i = 0; i < g_bench_count; i++)
         g_bench_obs[i] = g_bench_idx[i];
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Compute Rolling Pearson Correlation Against Precomputed Bench    |
//+------------------------------------------------------------------+
void ComputeSymbolCorrelation(const string symbol, double &out_corr)
  {
   out_corr = EMPTY_VALUE;

   int needed = InpCorrPeriod + 5;
   if(!CDataSync::EnsureHTFDataReady(symbol, g_calc_timeframe, needed))
      return;

   int req = g_bench_count + 40;
   MqlRates sym_rates[];
   int copied = CopyRates(symbol, g_calc_timeframe, 0, req, sym_rates);
   if(copied < needed)
      return;

   ArraySetAsSeries(sym_rates, false);

   if(ArraySize(g_sym_closes) != g_bench_count)
     {
      ArrayResize(g_sym_closes, g_bench_count, 512);
      ArrayResize(g_sym_obs,    g_bench_count, 512);
      ArraySetAsSeries(g_sym_closes, false);
      ArraySetAsSeries(g_sym_obs,    false);
     }

   int eval_idx  = (InpEvalBar == DASH_BAR_LIVE) ? (g_bench_count - 1) : (g_bench_count - 2);
   int need_prev = (InpDataMode == FX_CORR_LOG_RETURNS) ? 1 : 0;
   int c_start   = eval_idx - InpCorrPeriod + 1;
   int start_req = c_start - need_prev;

   if(start_req < 0 || sym_rates[0].time > g_bench_time[start_req])
      return;

// 1. Align symbol closes to shared benchmark time axis via Two-Pointer Sweep
   int ptr = 0;
   for(int i = 0; i < g_bench_count; i++)
     {
      datetime t = g_bench_time[i];
      if(t < sym_rates[0].time)
        {
         g_sym_closes[i] = EMPTY_VALUE;
         continue;
        }
      while(ptr + 1 < copied && sym_rates[ptr + 1].time <= t)
         ptr++;
      g_sym_closes[i] = sym_rates[ptr].close;
     }

// 2. Build Aligned Observation Series (Log-Returns or Raw Prices with Orientation Sign)
   double sign = ResolveCorrSign(symbol);

   if(InpDataMode == FX_CORR_LOG_RETURNS)
     {
      g_sym_obs[0] = EMPTY_VALUE;
      for(int i = MathMax(1, c_start); i <= eval_idx; i++)
        {
         double cur  = g_sym_closes[i];
         double prev = g_sym_closes[i - 1];
         g_sym_obs[i] = (cur > 1.0e-12 && prev > 1.0e-12 && cur != EMPTY_VALUE && prev != EMPTY_VALUE) ?
                        (sign * MathLog(cur / prev)) : EMPTY_VALUE;
        }
     }
   else
     {
      for(int i = c_start; i <= eval_idx; i++)
        {
         double cur = g_sym_closes[i];
         g_sym_obs[i] = (cur != EMPTY_VALUE) ? (sign * cur) : EMPTY_VALUE;
        }
     }

// 3. Compute Exact 2-Pass Centered Pearson Correlation
   double sx = 0.0, sy = 0.0;
   for(int j = c_start; j <= eval_idx; j++)
     {
      if(g_bench_obs[j] == EMPTY_VALUE || g_sym_obs[j] == EMPTY_VALUE)
         return;
      sx += g_bench_obs[j];
      sy += g_sym_obs[j];
     }

   double inv_n = 1.0 / (double)InpCorrPeriod;
   double mx = sx * inv_n;
   double my = sy * inv_n;

   double sxx = 0.0, sxy = 0.0, syy = 0.0;
   for(int j = c_start; j <= eval_idx; j++)
     {
      double dx = g_bench_obs[j] - mx;
      double dy = g_sym_obs[j]   - my;
      sxx += dx * dx;
      sxy += dx * dy;
      syy += dy * dy;
     }

   if(sxx <= 1.0e-16 || syy <= 1.0e-16)
      return;

   double denom = MathSqrt(sxx * syy);
   if(denom <= 1.0e-16)
      return;

   double r = sxy / denom;
   if(r > 1.0)
      r = 1.0;
   else
      if(r < -1.0)
         r = -1.0;

   out_corr = r;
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

// 1. Solid Opaque Raster Shield (Z-Order 99) prevents DirectX bleed
   if(ObjectFind(0, shield_name) < 0)
     {
      ObjectCreate(0, shield_name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, shield_name, OBJPROP_CORNER, (ENUM_BASE_CORNER)InpAnchorCorner);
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

// 2. Seamless Flat Button Foreground Cell (Z-Order 100)
   if(ObjectFind(0, btn_name) < 0)
     {
      ObjectCreate(0, btn_name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, btn_name, OBJPROP_CORNER, (ENUM_BASE_CORNER)InpAnchorCorner);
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
//| Render Correlation Cell for a Row                                |
//+------------------------------------------------------------------+
void RenderCorrCell(const string symbol, const double val, const int x, const int y, const int w, const int h)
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

   UpsertCell("Corr_" + symbol, text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| Render Full 4-Corner 2-Column FX Correlation Dashboard / Widget  |
//+------------------------------------------------------------------+
void RenderDashboard(void)
  {
   if(g_updating || g_symbols_total <= 0)
      return;

   g_updating   = true;
   g_active_sym = _Symbol;

   int col_w_sym  = MathMax(40, InpColSymWidth);
   int col_w_corr = MathMax(40, InpColCorrWidth);
   int row_h      = MathMax(14, InpRowHeight);
   int gap        = MathMax(0,  InpGap);
   int step_y     = row_h + gap;
   int total_w    = col_w_sym + gap + col_w_corr;

   bool is_bottom = (InpAnchorCorner == FXD_BOTTOM_LEFT || InpAnchorCorner == FXD_BOTTOM_RIGHT);
   bool is_right  = (InpAnchorCorner == FXD_TOP_RIGHT   || InpAnchorCorner == FXD_BOTTOM_RIGHT);

   int x_sym  = is_right ? (InpTableX + total_w)    : InpTableX;
   int x_corr = is_right ? (InpTableX + col_w_corr) : (InpTableX + col_w_sym + gap);

   int title_y   = 0;
   int col_hdr_y = 0;

   if(is_bottom)
     {
      col_hdr_y = InpTableY + g_symbols_total * step_y;
      title_y   = InpTableY + (g_symbols_total + 1) * step_y;
     }
   else
     {
      title_y   = InpTableY;
      col_hdr_y = InpShowTitleHeader ? (InpTableY + step_y) : InpTableY;
     }

// 1. Optional Group Title Header Bar (Sits above Column Headers)
   if(InpShowTitleHeader)
     {
      UpsertCell("TitleHeader", InpTitleText, x_sym, title_y, total_w, row_h, InpTitleBG, InpTitleTextCol);
     }
   else
     {
      ObjectDelete(0, g_prefix + "S_TitleHeader");
      ObjectDelete(0, g_prefix + "B_TitleHeader");
     }

// 2. Static Column Header Row
   string tf_str   = StringSubstr(EnumToString(g_calc_timeframe), 7);
   string bar_tag  = (InpEvalBar == DASH_BAR_CLOSED) ? " [C]" : "";
   string data_tag = (InpDataMode == FX_CORR_RAW_PRICE) ? " P" : "";

   UpsertCell("H_Sym",  "Symbol (" + tf_str + ")" + bar_tag, x_sym, col_hdr_y, col_w_sym, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Corr", StringFormat("FX Corr (%d%s)", InpCorrPeriod, data_tag), x_corr, col_hdr_y, col_w_corr, row_h, InpHeaderBG, InpHeaderText);

// 3. Compute Shared Benchmark Once for All Rows
   bool bench_ready = PrepareBenchmark();

// 4. Render Each Asset Row
   for(int r = 0; r < g_symbols_total; r++)
     {
      string sym   = g_symbols[r];
      int    row_y = is_bottom ? (InpTableY + (g_symbols_total - 1 - r) * step_y)
                     : (col_hdr_y + step_y + r * step_y);

      bool  is_active = (sym == _Symbol);
      color s_bg      = is_active ? InpActiveSymBG   : InpSymBG;
      color s_tx      = is_active ? InpActiveSymText : InpSymText;

      UpsertCell("_SymBtn_" + sym, sym, x_sym, row_y, col_w_sym, row_h, s_bg, s_tx);

      double corr_val = EMPTY_VALUE;
      if(bench_ready)
         ComputeSymbolCorrelation(sym, corr_val);

      RenderCorrCell(sym, corr_val, x_corr, row_y, col_w_corr, row_h);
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
   g_last_mw_total  = -1;
   g_bench_count    = 0;

// 1. Timeframe Resolution
   g_calc_timeframe = InpTimeframe;
   if(g_calc_timeframe == PERIOD_CURRENT)
      g_calc_timeframe = (ENUM_TIMEFRAMES)Period();

// 2. Validate Core Inputs & Sizing
   if(InpMaxSymbols < 1 || InpCorrPeriod < 3 ||
      InpColSymWidth < 40 || InpColCorrWidth < 40 || InpRowHeight < 14 ||
      InpWeakLevel < 0.0 || InpStrongLevel < 0.10 || InpStrongLevel > 1.0 || InpWeakLevel > InpStrongLevel)
     {
      Print("Critical Error: Invalid FX Correlation Dashboard sizing, period, max symbols, or threshold parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_min_req_bars  = InpCorrPeriod + 5;
   g_lookback_bars = MathMax(g_min_req_bars + 40, 250);

// 3. Deterministic Multi-Instance Object Namespace (Distinct FCD_ Prefix)
   g_prefix = StringFormat("FCD_%I64d_%s_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

// 4. Initialize Benchmark Source (Custom/Synthetic Symbol or Built-In EW7)
   string bench_label = "EW7-USD";
   if(InpBenchSource == FX_BENCH_CUSTOM_SYMBOL)
     {
      g_bench_symbol = InpBenchmarkSymbol;
      StringTrimLeft(g_bench_symbol);
      StringTrimRight(g_bench_symbol);

      if(g_bench_symbol == "" || !SymbolInfoInteger(g_bench_symbol, SYMBOL_EXIST))
        {
         PrintFormat("Critical Error: Benchmark symbol '%s' does not exist on broker/Market Watch.", g_bench_symbol);
         return INIT_PARAMETERS_INCORRECT;
        }
      SymbolSelect(g_bench_symbol, true);
      bench_label = g_bench_symbol;
     }
   else
     {
      g_bench_symbol = "";
      string s0 = InpSymbolPrefix + InpSymEURUSD + InpSymbolSuffix;
      string s1 = InpSymbolPrefix + InpSymGBPUSD + InpSymbolSuffix;
      string s2 = InpSymbolPrefix + InpSymAUDUSD + InpSymbolSuffix;
      string s3 = InpSymbolPrefix + InpSymNZDUSD + InpSymbolSuffix;
      string s4 = InpSymbolPrefix + InpSymUSDJPY + InpSymbolSuffix;
      string s5 = InpSymbolPrefix + InpSymUSDCHF + InpSymbolSuffix;
      string s6 = InpSymbolPrefix + InpSymUSDCAD + InpSymbolSuffix;

      if(!g_usd_bench.Init(s0, s1, s2, s3, s4, s5, s6,
                           USDX_MODE_INDEX_100, USDX_COLOR_SINGLE, g_lookback_bars))
        {
         Print("Critical Error: Failed to initialize Shared EW-USD Benchmark for Correlation Dashboard.");
         return INIT_PARAMETERS_INCORRECT;
        }
     }

// 5. Parse Target Symbols & Render Initial Dashboard
   ParseSymbols();
   if(g_symbols_total <= 0)
     {
      Print("Critical Error: No valid target symbols found for FX Correlation Dashboard.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME,
                      StringFormat("FX Corr Dash (%s | %s | ID:%d)",
                                   bench_label, EnumToString(g_calc_timeframe), InpInstanceID));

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

      int max_rows = MathMax(1, InpMaxSymbols);
      bool mw_changed     = (InpSymbols == "" && max_rows > 1 && SymbolsTotal(true) != g_last_mw_total);
      bool widget_changed = (InpSymbols == "" && max_rows == 1 && g_active_sym != _Symbol);

      if(mw_changed || widget_changed)
        {
         ObjectsDeleteAll(0, g_prefix);
         ParseSymbols();
        }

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

   string target_symbol = "";

   if(StringFind(sparam, g_prefix + "B__SymBtn_") == 0)
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      target_symbol = ObjectGetString(0, sparam, OBJPROP_TEXT);
     }
   else
      if(StringFind(sparam, g_prefix + "S__SymBtn_") == 0)
        {
         string sym_suffix = StringSubstr(sparam, StringLen(g_prefix + "S_"));
         string btn_name   = g_prefix + "B_" + sym_suffix;
         ObjectSetInteger(0, btn_name, OBJPROP_STATE, false);
         target_symbol = ObjectGetString(0, btn_name, OBJPROP_TEXT);
        }
      else
         if(StringFind(sparam, g_prefix + "B_") == 0)
           {
            ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
           }

   if(target_symbol != "" && target_symbol != NULL && target_symbol != _Symbol)
      ChartSetSymbolPeriod(0, target_symbol, _Period);
   else
      ChartRedraw(0);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
