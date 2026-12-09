//+------------------------------------------------------------------+
//|                                   VScore_Dual_Dashboard_Pro.mq5  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "4.00" // Enterprise UI Edition: 4-Corner Geometry, Optional Group Title, 1-Row Widget Mode & Shields
#property description "Multi-Asset Dual-Horizon Volume-Weighted Z-Score (V-Score) Thermal Scanner."
#property description "Supports 4-Corner Anchoring, Group Title Header, Single-Row Active Chart Mode & 1-Click Switching."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Included Engines & Core Tools
#include <MyIncludes\VScore_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Candle Source Enum Guard
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE
  {
   CANDLE_STANDARD,      // Use Standard OHLC Data
   CANDLE_HEIKIN_ASHI    // Use Heikin Ashi Smoothed Data
  };
#endif

//--- 4-Corner Anchor Enum
#ifndef ENUM_VSD_CORNER_DEFINED
#define ENUM_VSD_CORNER_DEFINED
enum ENUM_VSD_CORNER
  {
   VSD_TOP_LEFT     = CORNER_LEFT_UPPER,   // Anchor: Top-Left Corner
   VSD_BOTTOM_LEFT  = CORNER_LEFT_LOWER,   // Anchor: Bottom-Left Corner
   VSD_TOP_RIGHT    = CORNER_RIGHT_UPPER,  // Anchor: Top-Right Corner
   VSD_BOTTOM_RIGHT = CORNER_RIGHT_LOWER   // Anchor: Bottom-Right Corner
  };
#endif

//--- Input Parameters ---
input group "=== Asset Selection Settings ==="
input string              InpCustomSymbols      = "";              // Custom Symbols (CSV; Empty & Max=1 -> Current Chart Widget)
input int                 InpMaxSymbols         = 15;              // Maximum Displayed Rows (1 = Widget Mode if CSV Empty)
input int                 InpRefreshSeconds     = 3;               // Background Timer Fallback (Seconds)
input int                 InpInstanceID         = 1;               // Unique Dashboard Instance ID

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Slot 1: Tactical Flow (e.g. Daily / M15) ==="
input string              InpSlot1Label         = "Daily";         // Slot 1 Custom Label
input ENUM_TIMEFRAMES     InpSlot1TF            = PERIOD_M15;      // Slot 1 Timeframe
input ENUM_VWAP_PERIOD    InpSlot1Reset         = PERIOD_SESSION;  // Slot 1 VWAP Anchor Reset
input int                 InpSlot1Period        = 20;              // Slot 1 Volatility Period (Sigma)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Slot 2: Strategic Context (e.g. Weekly / H1) ==="
input string              InpSlot2Label         = "Weekly";        // Slot 2 Custom Label
input ENUM_TIMEFRAMES     InpSlot2TF            = PERIOD_H1;       // Slot 2 Timeframe
input ENUM_VWAP_PERIOD    InpSlot2Reset         = PERIOD_WEEK;     // Slot 2 VWAP Anchor Reset
input int                 InpSlot2Period        = 20;              // Slot 2 Volatility Period (Sigma)

input group "=== Calculation & Session Settings ==="
input ENUM_APPLIED_VOLUME InpVolumeType         = VOLUME_TICK;     // Volume Type
input ENUM_CANDLE_SOURCE  InpCandleSource       = CANDLE_STANDARD; // Candle Source
input int                 InpTzShift            = 0;               // Timezone Shift (Hours vs Broker Time)
input string              InpCustomSessionStart = "09:30";         // Custom Session Start (HH:MM)
input string              InpCustomSessionEnd   = "16:00";         // Custom Session End (HH:MM)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Indicator Levels (Sigma Units) ==="
input double              InpLevelFlowHigh      =  1.5;            // High Warning Level (Bullish Flow)
input double              InpLevelFlowLow       = -1.5;            // Low Warning Level (Bearish Flow)
input double              InpLevelClimaxHigh    =  2.0;            // High Climax Level (Bullish Climax)
input double              InpLevelClimaxLow     = -2.0;            // Low Climax Level (Bearish Climax)
input double              InpLevelExtremeHigh   =  2.5;            // High Extreme Level (Bullish Exhaustion)
input double              InpLevelExtremeLow    = -2.5;            // Low Extreme Level (Bearish Exhaustion)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Placement, Group Header & Sizing (Pixels) ==="
input ENUM_VSD_CORNER     InpAnchorCorner       = VSD_TOP_LEFT;    // Dashboard Anchor Corner
input int                 InpTableX             = 20;              // Horizontal Offset (From Corner)
input int                 InpTableY             = 50;              // Vertical Offset (From Corner)
input int                 InpColSymWidth        = 100;             // Symbol Column Width (Pixels)
input int                 InpColValWidth        = 95;              // V-Score Columns Width (Pixels)
input int                 InpRowHeight          = 22;              // Row Height (Pixels)
input int                 InpGap                = 2;               // Gap Between Cells (Pixels)
input int                 InpFontSize           = 9;               // UI Font Size
input int                 InpDecimals           = 3;               // Value Display Decimals (2 or 3)
input bool                InpShowTitleHeader    = false;           // Display Optional Group Header Bar Above Table
input string              InpTitleText          = "V-Score Group"; // Group Header Bar Title

input group "=== Visual Theme Colors ==="
input color               InpTitleBG            = clrMidnightBlue; // Group Header Background Color
input color               InpTitleTextCol       = clrWhite;        // Group Header Text Color
input color               InpHeaderBG           = clrDarkSlateGray;// Column Header Background Color
input color               InpHeaderTextCol      = clrWhite;        // Column Header Text Color
input color               InpActiveSymBG        = clrSteelBlue;    // Active Chart Symbol Background
input color               InpActiveSymText      = clrWhite;        // Active Chart Symbol Text
input color               InpSymBG              = clrLightGray;    // Inactive Symbol Background
input color               InpSymText            = clrBlack;        // Inactive Symbol Text

//--- Global State
string g_symbols[];
int    g_symbols_total  = 0;
int    g_last_mw_total  = -1;
string g_active_sym     = "";
string g_prefix         = "";
bool   g_updating       = false;
ulong  g_last_update_ms = 0;

//+------------------------------------------------------------------+
//| Heap-Free Multi-Asset V-Score Calculation Engine                 |
//+------------------------------------------------------------------+
double GetVScoreValue(const string symbol, const ENUM_TIMEFRAMES tf, const ENUM_VWAP_PERIOD reset, const int period)
  {
// 1. Dynamic Lookback Scaling
   int tf_sec = PeriodSeconds(tf);
   if(tf_sec < 1)
      tf_sec = 60;

   int anchor_bars = 100;
   switch(reset)
     {
      case PERIOD_SESSION:
         anchor_bars = (int)(86400 / tf_sec) + 20;
         break;
      case PERIOD_WEEK:
         anchor_bars = (int)(7 * 86400 / tf_sec) + 50;
         break;
      case PERIOD_MONTH:
         anchor_bars = (int)(31 * 86400 / tf_sec) + 100;
         break;
      case PERIOD_CUSTOM_SESSION:
         anchor_bars = (int)(86400 / tf_sec) + 20;
         break;
     }

   int required_bars = MathMin(period + anchor_bars, 3000);

// 2. Data Readiness Check
   if(!CDataSync::EnsureHTFDataReady(symbol, tf, required_bars))
      return EMPTY_VALUE;

   int htf_bars = iBars(symbol, tf);
   if(htf_bars < required_bars)
      return EMPTY_VALUE;

   int count = MathMin(htf_bars, required_bars);

// 3. Fetch Price & Volume Data (Chronological)
   double   h_open[], h_high[], h_low[], h_close[];
   long     h_tick_vol[], h_vol[];
   datetime h_time[];

   ArrayResize(h_open,     count);
   ArraySetAsSeries(h_open,     false);
   ArrayResize(h_high,     count);
   ArraySetAsSeries(h_high,     false);
   ArrayResize(h_low,      count);
   ArraySetAsSeries(h_low,      false);
   ArrayResize(h_close,    count);
   ArraySetAsSeries(h_close,    false);
   ArrayResize(h_tick_vol, count);
   ArraySetAsSeries(h_tick_vol, false);
   ArrayResize(h_vol,      count);
   ArraySetAsSeries(h_vol,      false);
   ArrayResize(h_time,     count);
   ArraySetAsSeries(h_time,     false);

   if(CopyTime(symbol,       tf, 0, count, h_time)     != count ||
      CopyOpen(symbol,       tf, 0, count, h_open)     != count ||
      CopyHigh(symbol,       tf, 0, count, h_high)     != count ||
      CopyLow(symbol,        tf, 0, count, h_low)      != count ||
      CopyClose(symbol,      tf, 0, count, h_close)    != count ||
      CopyTickVolume(symbol, tf, 0, count, h_tick_vol) != count)
     {
      return EMPTY_VALUE;
     }

   long vol_limit = (long)SymbolInfoDouble(symbol, SYMBOL_VOLUME_LIMIT);
   if(vol_limit <= 0 || CopyRealVolume(symbol, tf, 0, count, h_vol) != count)
      ArrayCopy(h_vol, h_tick_vol, 0, 0, count);

// 4. Heap-Free Stack Calculator Execution
   CVScoreCalculator calc;
   bool is_ha   = (InpCandleSource == CANDLE_HEIKIN_ASHI);
   bool init_ok = false;

   if(reset == PERIOD_CUSTOM_SESSION)
      init_ok = calc.Init(period, InpCustomSessionStart, InpCustomSessionEnd, InpVolumeType, InpTzShift, is_ha, period * 5);
   else
      init_ok = calc.Init(period, reset, InpVolumeType, InpTzShift, is_ha, period * 5);

   if(!init_ok)
      return EMPTY_VALUE;

   double h_res[];
   ArrayResize(h_res, count);
   ArraySetAsSeries(h_res, false);
   ArrayInitialize(h_res, 0.0);

   calc.Calculate(count, 0, h_time, h_open, h_high, h_low, h_close, h_tick_vol, h_vol, h_res);

   return h_res[count - 1];
  }

//+------------------------------------------------------------------+
//| Parse Symbols (CSV, Market Watch, or 1-Row Active Chart Widget)  |
//+------------------------------------------------------------------+
void ParseSymbols(void)
  {
   ArrayFree(g_symbols);
   g_symbols_total = 0;

   int max_rows = MathMax(1, InpMaxSymbols);

   if(InpCustomSymbols != "" && InpCustomSymbols != NULL)
     {
      string temp[];
      int split = StringSplit(InpCustomSymbols, ',', temp);
      int valid_count = 0;

      for(int i = 0; i < split; i++)
        {
         string sym = temp[i];
         StringTrimLeft(sym);
         StringTrimRight(sym);

         if(sym != "" && SymbolInfoInteger(sym, SYMBOL_EXIST))
           {
            SymbolSelect(sym, true);
            ArrayResize(g_symbols, valid_count + 1);
            g_symbols[valid_count] = sym;
            valid_count++;
           }
         else
            if(sym != "")
              {
               PrintFormat("VScore Dashboard Warning: Symbol '%s' not found on broker, skipping.", sym);
              }

         if(valid_count >= max_rows)
            break;
        }
      g_symbols_total = valid_count;
     }
   else
      if(max_rows == 1)
        {
         // Single-Row Widget Mode: Lock automatically to active chart symbol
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
//| RenderCell (7-Zone Super-Thermal Palette)                        |
//+------------------------------------------------------------------+
void RenderCell(const string symbol, const double val, const string slot_tag,
                const int x, const int y, const int w, const int h)
  {
   string text       = "Sync...";
   color  bg_color   = clrWhite;
   color  text_color = clrSilver;

   if(val != EMPTY_VALUE)
     {
      int digits = MathMax(0, MathMin(5, InpDecimals));
      text = DoubleToString(val, digits);

      // Symmetrical 7-Zone Super-Thermal Matrix (§15.3)
      if(val >= InpLevelExtremeHigh)
        {
         bg_color   = clrMidnightBlue;
         text_color = clrWhite;
        }
      else
         if(val >= InpLevelClimaxHigh)
           {
            bg_color   = clrDeepSkyBlue;
            text_color = clrWhite;
           }
         else
            if(val >= InpLevelFlowHigh)
              {
               bg_color   = clrLightSkyBlue;
               text_color = clrBlack;
              }
            else
               if(val <= InpLevelExtremeLow)
                 {
                  bg_color   = clrDarkRed;
                  text_color = clrWhite;
                 }
               else
                  if(val <= InpLevelClimaxLow)
                    {
                     bg_color   = clrOrangeRed;
                     text_color = clrWhite;
                    }
                  else
                     if(val <= InpLevelFlowLow)
                       {
                        bg_color   = clrCoral;
                        text_color = clrBlack;
                       }
                     else
                       {
                        bg_color   = clrWhiteSmoke;
                        text_color = clrDarkGray;
                       }
     }

   UpsertCell(slot_tag + "_" + symbol, text, x, y, w, h, bg_color, text_color);
  }

//+------------------------------------------------------------------+
//| RenderDashboard (4-Corner Dual-Horizon Layout Engine)            |
//+------------------------------------------------------------------+
void RenderDashboard(void)
  {
   if(g_updating || g_symbols_total <= 0)
      return;

   g_updating   = true;
   g_active_sym = _Symbol;

   int col_w_sym = MathMax(40, InpColSymWidth);
   int col_w_vs  = MathMax(40, InpColValWidth);
   int row_h     = MathMax(14, InpRowHeight);
   int gap       = MathMax(0,  InpGap);
   int step_y    = row_h + gap;
   int total_w   = col_w_sym + col_w_vs + col_w_vs + 2 * gap;

   bool is_bottom = (InpAnchorCorner == VSD_BOTTOM_LEFT || InpAnchorCorner == VSD_BOTTOM_RIGHT);
   bool is_right  = (InpAnchorCorner == VSD_TOP_RIGHT   || InpAnchorCorner == VSD_BOTTOM_RIGHT);

   int x_sym = is_right ? (InpTableX + total_w)                       : InpTableX;
   int x_s1  = is_right ? (InpTableX + col_w_vs + gap + col_w_vs)     : (InpTableX + col_w_sym + gap);
   int x_s2  = is_right ? (InpTableX + col_w_vs)                      : (InpTableX + col_w_sym + col_w_vs + 2 * gap);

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

// 1. Optional Group Title Header Bar (Sits above Column Header)
   if(InpShowTitleHeader)
     {
      UpsertCell("TitleHeader", InpTitleText, x_sym, title_y, total_w, row_h, InpTitleBG, InpTitleTextCol);
     }
   else
     {
      ObjectDelete(0, g_prefix + "S_TitleHeader");
      ObjectDelete(0, g_prefix + "B_TitleHeader");
     }

// 2. Static Column Header Bar
   string s1_tf = StringSubstr(EnumToString(InpSlot1TF), 7);
   string s2_tf = StringSubstr(EnumToString(InpSlot2TF), 7);
   string s1_header = InpSlot1Label + " (" + s1_tf + ")";
   string s2_header = InpSlot2Label + " (" + s2_tf + ")";

   UpsertCell("H_Sym", "Symbol",  x_sym, col_hdr_y, col_w_sym, row_h, InpHeaderBG, InpHeaderTextCol);
   UpsertCell("H_S1",  s1_header, x_s1,  col_hdr_y, col_w_vs,  row_h, InpHeaderBG, InpHeaderTextCol);
   UpsertCell("H_S2",  s2_header, x_s2,  col_hdr_y, col_w_vs,  row_h, InpHeaderBG, InpHeaderTextCol);

// 3. Render Asset Rows (Row 0 always visually beneath Column Header)
   for(int r = 0; r < g_symbols_total; r++)
     {
      string sym   = g_symbols[r];
      int    row_y = is_bottom ? (InpTableY + (g_symbols_total - 1 - r) * step_y)
                     : (col_hdr_y + step_y + r * step_y);

      bool  is_active = (sym == _Symbol);
      color s_bg      = is_active ? InpActiveSymBG   : InpSymBG;
      color s_tx      = is_active ? InpActiveSymText : InpSymText;

      // Clickable Symbol Switcher Button (Prefix *_SymBtn_* per §15.5)
      UpsertCell("_SymBtn_" + sym, sym, x_sym, row_y, col_w_sym, row_h, s_bg, s_tx);

      double vs_slot1 = GetVScoreValue(sym, InpSlot1TF, InpSlot1Reset, InpSlot1Period);
      double vs_slot2 = GetVScoreValue(sym, InpSlot2TF, InpSlot2Reset, InpSlot2Period);

      RenderCell(sym, vs_slot1, "Slot1", x_s1, row_y, col_w_vs, row_h);
      RenderCell(sym, vs_slot2, "Slot2", x_s2, row_y, col_w_vs, row_h);
     }

   ChartRedraw(0);
   g_updating = false;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpMaxSymbols < 1 || InpSlot1Period < 2 || InpSlot2Period < 2 ||
      InpColSymWidth < 40 || InpColValWidth < 40 || InpRowHeight < 14)
     {
      Print("Critical Error: Invalid dashboard sizing, max symbols, or period parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_updating       = false;
   g_last_update_ms = 0;
   g_last_mw_total  = -1;
   g_prefix         = StringFormat("VSD_%I64d_%d_", ChartID(), InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

   ParseSymbols();
   if(g_symbols_total <= 0)
     {
      Print("Critical Error: No valid symbols found for V-Score Dashboard.");
      return INIT_PARAMETERS_INCORRECT;
     }

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("V-Score Dual Dashboard (ID:%d)", InpInstanceID));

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
   if(prev_calculated == 0 || (current_ms - g_last_update_ms >= 250))
     {
      g_last_update_ms = current_ms;

      int max_rows = MathMax(1, InpMaxSymbols);
      bool mw_changed     = (InpCustomSymbols == "" && max_rows > 1 && SymbolsTotal(true) != g_last_mw_total);
      bool widget_changed = (InpCustomSymbols == "" && max_rows == 1 && g_active_sym != _Symbol);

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
//| OnTimer Event Handler                                            |
//+------------------------------------------------------------------+
void OnTimer()
  {
   g_last_update_ms = GetTickCount64();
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
