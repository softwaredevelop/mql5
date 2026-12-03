//+------------------------------------------------------------------+
//|                                FX_Beta_Alpha_Dashboard_Pro.mq5   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.00" // Enterprise Edition: Single-Pass EW-USD Benchmark, DirectX Shields & 1-Click Switcher
#property description "Multi-Asset FX Beta & FX Alpha Comparative Dashboard against Equal-Weighted G8 USD Index."
#property description "Features 5-Zone Thermal Coloring, DirectX Anti-Bleed Shields & 1-Click Symbol Switching."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Specialized FX Engines & Sync Daemon ---
#include <MyIncludes\FX_Beta_Calculator.mqh>
#include <MyIncludes\FX_Alpha_Calculator.mqh>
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

//--- Input Parameters ---
input group "=== Asset Selection & Timeframe Settings ==="
input string                InpSymbols        = "EURUSD,GBPUSD,AUDUSD,NZDUSD,USDJPY,USDCHF,USDCAD"; // Symbols (Comma-separated, empty = Market Watch)
input int                   InpMaxSymbols     = 15;                  // Maximum Symbols to Display
input ENUM_TIMEFRAMES       InpTimeframe      = PERIOD_CURRENT;      // Calculation Timeframe (Current or HTF)
input ENUM_FX_DASH_EVAL_BAR InpEvalBar        = DASH_BAR_LIVE;       // Evaluated Bar (Live vs Closed)
input int                   InpRefreshSeconds = 2;                   // Background Timer Fallback (Seconds)
input int                   InpInstanceID     = 1;                   // Unique Dashboard Instance ID

input group "=== FX Beta Settings ==="
input int                   InpBetaPeriod     = 20;                  // Rolling Beta Lookback Period (Min: 3)
input ENUM_FX_ORIENT_MODE   InpOrientMode     = FX_ORIENT_ALIGNED;   // Beta Orientation (Auto-Aligned / Raw)
input double                InpHighBetaLvl    = 1.00;                // High-Beta Threshold (>= 1.00)
input double                InpLowBetaLvl     = 0.25;                // Neutral/Decoupled Beta Threshold (< 0.25)

input group "=== FX Alpha Settings ==="
input int                   InpAlphaPeriod    = 20;                  // Rolling Alpha Lookback Period (Min: 4)
input ENUM_ALPHA_DIR_MODE   InpDirMode        = ALPHA_DIR_CHART;     // Alpha Direction (Chart / Non-USD vs USD)
input ENUM_ALPHA_SCALE_MODE InpScaleMode      = ALPHA_SCALE_CUM_PCT; // Alpha Scale (Cum% / bps per bar / t-Stat IR)
input double                InpHighAlphaLvl   = 0.25;                // Strong Alpha Threshold (e.g. 0.25% or 2.0 tStat)
input double                InpLowAlphaLvl    = 0.05;                // Noise Dead-Zone Threshold (e.g. 0.05% or 0.5 tStat)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Forex Basket Symbols (7-Pair Equal-Weighted USD) ==="
input string                InpSymbolPrefix   = "";                  // Broker Symbol Prefix (e.g. "FX:")
input string                InpSymbolSuffix   = "";                  // Broker Symbol Suffix (e.g. ".m", ".raw")
input string                InpSymEURUSD      = "EURUSD";            // EUR/USD Base Name
input string                InpSymGBPUSD      = "GBPUSD";            // GBP/USD Base Name
input string                InpSymAUDUSD      = "AUDUSD";            // AUD/USD Base Name
input string                InpSymNZDUSD      = "NZDUSD";            // NZD/USD Base Name
input string                InpSymUSDJPY      = "USDJPY";            // USD/JPY Base Name
input string                InpSymUSDCHF      = "USDCHF";            // USD/CHF Base Name
input string                InpSymUSDCAD      = "USDCAD";            // USD/CAD Base Name

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Dashboard Placement & Visuals (Pixels) ==="
input int                   InpTableX         = 20;                  // Table X Offset (From Left)
input int                   InpTableY         = 50;                  // Table Y Offset (From Top)
input int                   InpFontSize       = 9;                   // UI Font Size
input color                 InpHeaderBG       = clrDarkSlateGray;    // Header Background Color
input color                 InpHeaderText     = clrWhite;            // Header Text Color
input color                 InpActiveSymBG    = clrSteelBlue;        // Active Chart Symbol Background
input color                 InpActiveSymText  = clrWhite;            // Active Chart Symbol Text
input color                 InpSymBG          = clrLightGray;        // Inactive Symbol Background
input color                 InpSymText        = clrBlack;            // Inactive Symbol Text
input color                 InpColorNeutralBG = clrWhite;            // Neutral Zone Background Color
input color                 InpColorNeutralTx = clrDarkGray;         // Neutral Zone Text Color
input color                 InpColorPosNorm   = clrMediumSeaGreen;   // Moderate Positive Background Color
input color                 InpColorPosHigh   = clrDodgerBlue;       // Strong Positive Background Color
input color                 InpColorNegNorm   = clrCoral;            // Moderate Negative Background Color
input color                 InpColorNegHigh   = clrCrimson;          // Strong Negative Background Color

//--- Shared Single-Pass USD Index Engine ---
CUSDIndexCalculator g_usd_bench;

//--- Persistent Working Buffers (Chronological, Zero Heap Churn) ---
string   g_symbols[];
int      g_symbols_total  = 0;
datetime g_bench_time[];
double   g_bench_idx[];
double   g_bench_col[];
double   g_bench_ret[];
double   g_sym_closes[];
double   g_sym_ret[];
int      g_bench_count    = 0;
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
//| Resolve Beta Orientation Sign for Target Symbol                  |
//+------------------------------------------------------------------+
double ResolveBetaSign(const string symbol)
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
//| Resolve Alpha Output Sign for Target Symbol                      |
//+------------------------------------------------------------------+
double ResolveAlphaSign(const string symbol)
  {
   if(InpDirMode == ALPHA_DIR_CHART)
      return 1.0;

   string base   = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
   string profit = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);
   StringToUpper(base);
   StringToUpper(profit);

   if(base == "USD")
      return -1.0;
   if(profit == "USD")
      return 1.0;

   string upper_sym = symbol;
   StringToUpper(upper_sym);
   int pos = StringFind(upper_sym, "USD");
   if(pos == 0)
      return -1.0;

   return 1.0;
  }

//+------------------------------------------------------------------+
//| Compute Shared Equal-Weighted USD Index Once per Render Cycle    |
//+------------------------------------------------------------------+
bool PrepareUSDBenchmark(void)
  {
// 1. Ensure all 7 basket symbols have ready history
   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      if(!CDataSync::EnsureHTFDataReady(g_usd_bench.GetSymbol(s), g_calc_timeframe, g_lookback_bars))
         return false;
     }

// 2. Use first basket symbol (or active chart if available) as common time axis
   string ref_sym = g_usd_bench.GetSymbol(0);
   int avail = iBars(ref_sym, g_calc_timeframe);
   if(avail < g_lookback_bars)
      return false;

   g_bench_count = g_lookback_bars;

   if(ArraySize(g_bench_time) != g_bench_count)
     {
      ArrayResize(g_bench_time, g_bench_count, 512);
      ArrayResize(g_bench_idx,  g_bench_count, 512);
      ArrayResize(g_bench_col,  g_bench_count, 512);
      ArrayResize(g_bench_ret,  g_bench_count, 512);

      ArraySetAsSeries(g_bench_time, false);
      ArraySetAsSeries(g_bench_idx,  false);
      ArraySetAsSeries(g_bench_col,  false);
      ArraySetAsSeries(g_bench_ret,  false);
     }

   if(CopyTime(ref_sym, g_calc_timeframe, 0, g_bench_count, g_bench_time) != g_bench_count)
      return false;

   if(!g_usd_bench.Calculate(g_calc_timeframe, g_bench_count, 0, g_bench_time, g_bench_idx, g_bench_col))
      return false;

   g_bench_ret[0] = EMPTY_VALUE;
   for(int i = 1; i < g_bench_count; i++)
     {
      double cur  = g_bench_idx[i];
      double prev = g_bench_idx[i - 1];
      g_bench_ret[i] = (cur > 1.0e-12 && prev > 1.0e-12 && cur != EMPTY_VALUE && prev != EMPTY_VALUE) ?
                       MathLog(cur / prev) : EMPTY_VALUE;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Compute Beta & Alpha for One Symbol Against Precomputed Bench    |
//+------------------------------------------------------------------+
void ComputeSymbolBetaAlpha(const string symbol, double &out_beta, double &out_alpha)
  {
   out_beta  = EMPTY_VALUE;
   out_alpha = EMPTY_VALUE;

   int max_p = MathMax(InpBetaPeriod, InpAlphaPeriod);
   int needed = max_p + 10;

   if(!CDataSync::EnsureHTFDataReady(symbol, g_calc_timeframe, needed))
      return;

   int req = g_bench_count + 40;
   MqlRates sym_rates[];
   int copied = CopyRates(symbol, g_calc_timeframe, 0, req, sym_rates);
   if(copied < needed)
      return;

   if(ArraySize(g_sym_closes) != g_bench_count)
     {
      ArrayResize(g_sym_closes, g_bench_count, 512);
      ArrayResize(g_sym_ret,    g_bench_count, 512);
      ArraySetAsSeries(g_sym_closes, false);
      ArraySetAsSeries(g_sym_ret,    false);
     }

   int eval_idx = (InpEvalBar == DASH_BAR_LIVE) ? (g_bench_count - 1) : (g_bench_count - 2);
   int start_req = eval_idx - max_p;
   if(start_req < 1 || sym_rates[0].time > g_bench_time[start_req])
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

// 2. Build Raw Log-Return Series
   g_sym_ret[0] = EMPTY_VALUE;
   for(int i = 1; i <= eval_idx; i++)
     {
      double cur  = g_sym_closes[i];
      double prev = g_sym_closes[i - 1];
      g_sym_ret[i] = (cur > 1.0e-12 && prev > 1.0e-12 && cur != EMPTY_VALUE && prev != EMPTY_VALUE) ?
                     MathLog(cur / prev) : EMPTY_VALUE;
     }

// 3. Compute Exact 2-Pass Beta over InpBetaPeriod
   int b_start = eval_idx - InpBetaPeriod + 1;
   if(b_start >= 1)
     {
      double sx = 0.0, sy = 0.0;
      bool valid_b = true;
      for(int j = b_start; j <= eval_idx; j++)
        {
         if(g_bench_ret[j] == EMPTY_VALUE || g_sym_ret[j] == EMPTY_VALUE)
           {
            valid_b = false;
            break;
           }
         sx += g_bench_ret[j];
         sy += g_sym_ret[j];
        }

      if(valid_b)
        {
         double inv_nb = 1.0 / (double)InpBetaPeriod;
         double mx = sx * inv_nb;
         double my = sy * inv_nb;
         double sxx = 0.0, sxy = 0.0;

         for(int j = b_start; j <= eval_idx; j++)
           {
            double dx = g_bench_ret[j] - mx;
            double dy = g_sym_ret[j]   - my;
            sxx += dx * dx;
            sxy += dx * dy;
           }

         if(sxx > 1.0e-16)
            out_beta = (sxy / sxx) * ResolveBetaSign(symbol);
        }
     }

// 4. Compute Exact 2-Pass Alpha over InpAlphaPeriod
   int a_start = eval_idx - InpAlphaPeriod + 1;
   if(a_start >= 1)
     {
      double sx = 0.0, sy = 0.0;
      bool valid_a = true;
      for(int j = a_start; j <= eval_idx; j++)
        {
         if(g_bench_ret[j] == EMPTY_VALUE || g_sym_ret[j] == EMPTY_VALUE)
           {
            valid_a = false;
            break;
           }
         sx += g_bench_ret[j];
         sy += g_sym_ret[j];
        }

      if(valid_a)
        {
         double inv_na = 1.0 / (double)InpAlphaPeriod;
         double mx = sx * inv_na;
         double my = sy * inv_na;
         double sxx = 0.0, sxy = 0.0, syy = 0.0;

         for(int j = a_start; j <= eval_idx; j++)
           {
            double dx = g_bench_ret[j] - mx;
            double dy = g_sym_ret[j]   - my;
            sxx += dx * dx;
            sxy += dx * dy;
            syy += dy * dy;
           }

         if(sxx > 1.0e-16)
           {
            double beta_raw  = sxy / sxx;
            double alpha_bar = (my - beta_raw * mx) * ResolveAlphaSign(symbol);

            if(InpScaleMode == ALPHA_SCALE_CUM_PCT)
               out_alpha = alpha_bar * (double)InpAlphaPeriod * 100.0;
            else
               if(InpScaleMode == ALPHA_SCALE_BPS_BAR)
                  out_alpha = alpha_bar * 10000.0;
               else
                 {
                  double rss       = MathMax(0.0, syy - beta_raw * sxy);
                  double sigma_eps = MathSqrt(rss / (double)(InpAlphaPeriod - 2));
                  if(sigma_eps > 1.0e-12)
                     out_alpha = (alpha_bar * MathSqrt((double)InpAlphaPeriod)) / sigma_eps;
                 }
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
      int    digits = (InpScaleMode == ALPHA_SCALE_TSTAT_IR) ? 2 : 3;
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
//| Render Full Comparative Forex Dashboard                          |
//+------------------------------------------------------------------+
void RenderDashboard(void)
  {
   if(g_updating || g_symbols_total <= 0)
      return;

   g_updating = true;

   int col_w_sym   = 110;
   int col_w_beta  = 90;
   int col_w_alpha = 110;
   int row_h       = 22;

// 1. Table Header Row (Top-Left Growing Downwards)
   int header_y     = InpTableY;
   string tf_str    = StringSubstr(EnumToString(g_calc_timeframe), 7);
   string bar_tag   = (InpEvalBar == DASH_BAR_CLOSED) ? " [C]" : "";
   string alpha_hdr = (InpScaleMode == ALPHA_SCALE_CUM_PCT) ? "Alpha (%)" :
                      ((InpScaleMode == ALPHA_SCALE_BPS_BAR) ? "Alpha (bps)" : "Alpha (tStat)");

   UpsertCell("H_Sym",   "Symbol (" + tf_str + ")" + bar_tag, InpTableX, header_y, col_w_sym, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Beta",  StringFormat("FX Beta (%d)", InpBetaPeriod), InpTableX + col_w_sym + 2, header_y, col_w_beta, row_h, InpHeaderBG, InpHeaderText);
   UpsertCell("H_Alpha", alpha_hdr, InpTableX + col_w_sym + col_w_beta + 4, header_y, col_w_alpha, row_h, InpHeaderBG, InpHeaderText);

// 2. Compute Shared EW-USD Benchmark Once for All Rows
   bool bench_ready = PrepareUSDBenchmark();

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

// 2. Validate Core Inputs
   if(InpMaxSymbols < 1 || InpBetaPeriod < 3 || InpAlphaPeriod < 4 ||
      InpLowBetaLvl < 0.0 || InpHighBetaLvl <= InpLowBetaLvl ||
      InpLowAlphaLvl < 0.0 || InpHighAlphaLvl <= InpLowAlphaLvl)
     {
      Print("Critical Error: Invalid dashboard period, max symbols, or threshold parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_lookback_bars = MathMax(MathMax(InpBetaPeriod, InpAlphaPeriod) + 60, 250);

// 3. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("FAD_%I64d_%s_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

// 4. Initialize Shared 7-Pair Equal-Weighted USD Index Benchmark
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
      Print("Critical Error: Failed to initialize Shared EW-USD Benchmark for Dashboard.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 5. Parse Target Symbols & Render Initial Dashboard
   ParseSymbols();
   if(g_symbols_total <= 0)
     {
      Print("Critical Error: No valid target symbols found for Dashboard.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("FX Beta/Alpha Dashboard (%s)", EnumToString(g_calc_timeframe)));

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

// Reset button visual pressed state cleanly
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
