//+------------------------------------------------------------------+
//|                                          Symbol_Switcher_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.00" // Enterprise UI Edition: Seamless Flat Borders, 4-Corner Geometry & Dynamic Grid
#property description "Ultra-Lightweight Multi-Asset Symbol Switcher Matrix with Seamless Flat UI."
#property description "Features DirectX Raster Shields, 4-Corner Anchoring, Dynamic Grid & 1-Click Chart Switching."

#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- 4-Corner Anchor Enum
#ifndef ENUM_SWITCHER_CORNER_DEFINED
#define ENUM_SWITCHER_CORNER_DEFINED
enum ENUM_SWITCHER_CORNER
  {
   SWITCH_BOTTOM_LEFT  = CORNER_LEFT_LOWER,  // Anchor: Bottom-Left Corner
   SWITCH_TOP_LEFT     = CORNER_LEFT_UPPER,  // Anchor: Top-Left Corner
   SWITCH_BOTTOM_RIGHT = CORNER_RIGHT_LOWER, // Anchor: Bottom-Right Corner
   SWITCH_TOP_RIGHT    = CORNER_RIGHT_UPPER  // Anchor: Top-Right Corner
  };
#endif

//--- Input Parameters ---
input group "=== Asset Selection Settings ==="
input string               InpCustomSymbols  = "";                 // Custom Symbols (Comma-separated, empty = Market Watch)
input int                  InpColumns        = 3;                  // Grid Columns
input int                  InpRowsPerCol     = 9;                  // Max Rows per Column
input int                  InpInstanceID     = 1;                  // Unique Switcher Instance ID

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Placement, Header & Sizing (Pixels) ==="
input ENUM_SWITCHER_CORNER InpAnchorCorner   = SWITCH_BOTTOM_LEFT; // Anchor Corner
input int                  InpTableX         = 20;                 // Horizontal Offset (From Corner)
input int                  InpTableY         = 30;                 // Vertical Offset (From Corner)
input int                  InpButtonWidth    = 85;                 // Button Width (Pixels)
input int                  InpButtonHeight   = 22;                 // Button Height (Pixels)
input int                  InpGap            = 2;                  // Gap Between Cells (Pixels)
input int                  InpFontSize       = 9;                  // UI Font Size
input bool                 InpShowHeader     = false;              // Display Optional Header Bar
input string               InpHeaderText     = "Market Watch";     // Header Bar Title

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Visual Settings (Flat UI Palette) ==="
input color                InpHeaderBG       = clrDarkSlateGray;   // Header Background Color
input color                InpHeaderTxt      = clrWhite;           // Header Text Color
input color                InpColorActiveBg  = clrDodgerBlue;      // Active Chart Symbol Background
input color                InpColorActiveTxt = clrWhite;           // Active Chart Symbol Text
input color                InpColorIdleBg    = clrLightGray;       // Inactive Symbol Background
input color                InpColorIdleTxt   = clrBlack;           // Inactive Symbol Text

//--- Internal State
string g_symbols[];
int    g_symbols_count  = 0;
int    g_last_mw_total  = -1;
string g_prefix         = "";
string g_active_sym     = "";
ulong  g_last_check_ms  = 0;

//+------------------------------------------------------------------+
//| Parse Symbols from Custom CSV List or Active Market Watch        |
//+------------------------------------------------------------------+
void ParseSymbols(void)
  {
   ArrayFree(g_symbols);
   g_symbols_count = 0;

   int max_buttons = MathMax(1, InpColumns) * MathMax(1, InpRowsPerCol);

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
               PrintFormat("Symbol Switcher Warning: Symbol '%s' not found on broker, skipping.", sym);
              }

         if(valid_count >= max_buttons)
            break;
        }
      g_symbols_count = valid_count;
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
         if(count >= max_buttons)
            break;
        }
      g_symbols_count = count;
     }
  }

//+------------------------------------------------------------------+
//| Upsert Flat Button with DirectX Anti-Bleed Raster Shield         |
//+------------------------------------------------------------------+
void UpsertShieldedButton(const string suffix, const string text,
                          const int x, const int y, const int w, const int h,
                          const color bg_col, const color txt_col, const string tooltip)
  {
   string shield_name = g_prefix + "Shld_" + suffix;
   string btn_name    = g_prefix + "Btn_"  + suffix;

// 1. Solid Opaque Raster Shield (Z-Order 999) prevents DirectX bleed
   if(ObjectFind(0, shield_name) < 0)
     {
      ObjectCreate(0, shield_name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, shield_name, OBJPROP_CORNER, (ENUM_BASE_CORNER)InpAnchorCorner);
      ObjectSetInteger(0, shield_name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, shield_name, OBJPROP_BACK,        false);
      ObjectSetInteger(0, shield_name, OBJPROP_SELECTABLE,  false);
      ObjectSetInteger(0, shield_name, OBJPROP_HIDDEN,      true);
      ObjectSetInteger(0, shield_name, OBJPROP_ZORDER,      999);
     }
   ObjectSetInteger(0, shield_name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, shield_name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, shield_name, OBJPROP_XSIZE,     w);
   ObjectSetInteger(0, shield_name, OBJPROP_YSIZE,     h);
   ObjectSetInteger(0, shield_name, OBJPROP_BGCOLOR,   bg_col);
   ObjectSetInteger(0, shield_name, OBJPROP_COLOR,     bg_col);

// 2. Seamless Flat Button Foreground Cell (Z-Order 1000)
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
      ObjectSetInteger(0, btn_name, OBJPROP_ZORDER,      1000);
     }
   ObjectSetInteger(0, btn_name, OBJPROP_STATE,        false);
   ObjectSetInteger(0, btn_name, OBJPROP_XDISTANCE,    x);
   ObjectSetInteger(0, btn_name, OBJPROP_YDISTANCE,    y);
   ObjectSetInteger(0, btn_name, OBJPROP_XSIZE,        w);
   ObjectSetInteger(0, btn_name, OBJPROP_YSIZE,        h);
   ObjectSetString(0,  btn_name, OBJPROP_TEXT,         text);
   ObjectSetInteger(0, btn_name, OBJPROP_BGCOLOR,      bg_col);
   ObjectSetInteger(0, btn_name, OBJPROP_COLOR,        txt_col);
   ObjectSetInteger(0, btn_name, OBJPROP_BORDER_COLOR, bg_col);
   ObjectSetString(0,  btn_name, OBJPROP_TOOLTIP,      tooltip);
  }

//+------------------------------------------------------------------+
//| Render Dynamic 4-Corner Grid Matrix                              |
//+------------------------------------------------------------------+
void RenderGrid(void)
  {
   if(g_symbols_count <= 0)
      return;

   int rows_per_col = MathMax(1, InpRowsPerCol);
   int max_cols     = MathMax(1, InpColumns);
   int num_rows     = MathMin(g_symbols_count, rows_per_col);
   int num_cols     = MathMin(max_cols, (int)MathCeil((double)g_symbols_count / (double)rows_per_col));

   bool is_bottom = (InpAnchorCorner == SWITCH_BOTTOM_LEFT || InpAnchorCorner == SWITCH_BOTTOM_RIGHT);
   bool is_right  = (InpAnchorCorner == SWITCH_TOP_RIGHT   || InpAnchorCorner == SWITCH_BOTTOM_RIGHT);

   int step_x = InpButtonWidth  + InpGap;
   int step_y = InpButtonHeight + InpGap;

// 1. Optional Unified Header Bar
   int top_header_offset = 0;
   if(InpShowHeader)
     {
      int total_w  = num_cols * InpButtonWidth + (num_cols - 1) * InpGap;
      int header_x = is_right  ? (InpTableX + total_w) : InpTableX;
      int header_y = is_bottom ? (InpTableY + num_rows * step_y) : InpTableY;

      UpsertShieldedButton("Header", InpHeaderText, header_x, header_y, total_w, InpButtonHeight,
                           InpHeaderBG, InpHeaderTxt, "Symbol Switcher Matrix");

      if(!is_bottom)
         top_header_offset = step_y;
     }
   else
     {
      ObjectDelete(0, g_prefix + "Shld_Header");
      ObjectDelete(0, g_prefix + "Btn_Header");
     }

// 2. Render Symbol Buttons (Row 0 always at visual top, Col 0 always at visual left)
   g_active_sym = _Symbol;
   string tf_name = StringSubstr(EnumToString(_Period), 7);

   for(int k = 0; k < g_symbols_count; k++)
     {
      int col = k / rows_per_col;
      int row = k % rows_per_col;
      if(col >= max_cols)
         break;

      int x = is_right  ? (InpTableX + (num_cols - col) * InpButtonWidth + (num_cols - 1 - col) * InpGap)
              : (InpTableX + col * step_x);

      int y = is_bottom ? (InpTableY + (num_rows - 1 - row) * step_y)
              : (InpTableY + top_header_offset + row * step_y);

      string sym     = g_symbols[k];
      bool   active  = (sym == g_active_sym);
      color  bg_col  = active ? InpColorActiveBg  : InpColorIdleBg;
      color  txt_col = active ? InpColorActiveTxt : InpColorIdleTxt;
      string tip     = StringFormat("Switch chart to %s (%s)", sym, tf_name);

      UpsertShieldedButton(IntegerToString(k), sym, x, y, InpButtonWidth, InpButtonHeight, bg_col, txt_col, tip);
     }

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpColumns < 1 || InpRowsPerCol < 1 || InpButtonWidth < 20 || InpButtonHeight < 12)
     {
      Print("Critical Error: Invalid grid or button dimension parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_prefix        = StringFormat("SSW_%I64d_%d_", ChartID(), InpInstanceID);
   g_last_check_ms = 0;
   g_last_mw_total = -1;

   ObjectsDeleteAll(0, g_prefix);

   ParseSymbols();
   RenderGrid();

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Symbol Switcher (%dx%d)", InpColumns, InpRowsPerCol));

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, g_prefix);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Custom Indicator Calculation Loop (State & Market Watch Sync)    |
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
   if(current_ms - g_last_check_ms >= 500)
     {
      g_last_check_ms = current_ms;

      bool mw_changed = (InpCustomSymbols == "" && SymbolsTotal(true) != g_last_mw_total);
      if(mw_changed)
        {
         ObjectsDeleteAll(0, g_prefix);
         ParseSymbols();
         RenderGrid();
        }
      else
         if(g_active_sym != _Symbol)
           {
            RenderGrid();
           }
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| Interactive Chart Event Handler (1-Click Chart Switching)        |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(StringFind(sparam, g_prefix) != 0)
      return;

   string target_symbol = "";

   if(StringFind(sparam, g_prefix + "Btn_") == 0)
     {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

      if(sparam != g_prefix + "Btn_Header")
         target_symbol = ObjectGetString(0, sparam, OBJPROP_TEXT);
     }
   else
      if(StringFind(sparam, g_prefix + "Shld_") == 0)
        {
         string idx_str  = StringSubstr(sparam, StringLen(g_prefix + "Shld_"));
         string btn_name = g_prefix + "Btn_" + idx_str;
         ObjectSetInteger(0, btn_name, OBJPROP_STATE, false);

         if(idx_str != "Header")
            target_symbol = ObjectGetString(0, btn_name, OBJPROP_TEXT);
        }

   if(target_symbol != "" && target_symbol != NULL && target_symbol != _Symbol)
      ChartSetSymbolPeriod(0, target_symbol, _Period);
   else
      ChartRedraw(0);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
