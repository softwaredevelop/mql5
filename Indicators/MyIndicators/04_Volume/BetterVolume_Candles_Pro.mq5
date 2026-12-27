//+------------------------------------------------------------------+
//|                                     BetterVolume_Candles_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.10" // True Heikin Ashi Candle Geometry in HA Mode (Native & MTF Compatible)
#property description "Better Volume Main-Chart Candle Coloring (Climax Up/Down, Churn, Climax Churn & Low Volume)."
#property description "Draws exact Standard or Heikin Ashi candle shapes with Strong/Weak shading & MTF Fast-Path."

#property indicator_chart_window
#property indicator_buffers 10
#property indicator_plots   6

//--- Plot 0: Colored VSA Candles (Buffers 0..4: O, H, L, C, ColorIndex) ---
#property indicator_label1  "BV Open;BV High;BV Low;BV Close"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  clrDimGray, clrMediumSeaGreen, clrCrimson, clrDarkOrange, clrOrangeRed, clrGainsboro, clrTeal, clrMaroon, clrPeru, clrSienna, clrGray
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

//--- Plots 1..5: Data Window & EA Diagnostic Buffers (DRAW_NONE) ---
#property indicator_label2  "Classification (0-5)"
#property indicator_type2   DRAW_NONE

#property indicator_label3  "Grade (0=N,1=W,2=S)"
#property indicator_type3   DRAW_NONE

#property indicator_label4  "Volume"
#property indicator_type4   DRAW_NONE

#property indicator_label5  "Volume x Range"
#property indicator_type5   DRAW_NONE

#property indicator_label6  "Volume / Range"
#property indicator_type6   DRAW_NONE

//--- Included Engines & Core Tools ---
#include <MyIncludes\BetterVolume_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Candle Display Mode Enum ---
#ifndef ENUM_BV_CANDLE_MODE_DEFINED
#define ENUM_BV_CANDLE_MODE_DEFINED
enum ENUM_BV_CANDLE_MODE
  {
   BV_CANDLES_SIGNALS_ONLY, // Paint Classified Bars Only (Neutral Bars Keep Chart Colors)
   BV_CANDLES_ALL_BARS      // Paint All Bars (Neutral Bars Recede to Neutral Color)
  };
#endif

//--- Volume Source Routing Enum ---
#ifndef ENUM_BV_VOLUME_SOURCE_DEFINED
#define ENUM_BV_VOLUME_SOURCE_DEFINED
enum ENUM_BV_VOLUME_SOURCE
  {
   BV_VOL_AUTO,    // Auto (Real Volume if Broker Supports, Else Tick Volume)
   BV_VOL_TICK,    // Force Tick Volume
   BV_VOL_REAL     // Force Real Volume (Mute & Alert if Unavailable)
  };
#endif

//--- Dashboard Corner Enum ---
#ifndef ENUM_BV_CORNER_DEFINED
#define ENUM_BV_CORNER_DEFINED
enum ENUM_BV_CORNER
  {
   BV_TOP_RIGHT    = CORNER_RIGHT_UPPER, // Top Right
   BV_TOP_LEFT     = CORNER_LEFT_UPPER,  // Top Left
   BV_BOTTOM_RIGHT = CORNER_RIGHT_LOWER, // Bottom Right
   BV_BOTTOM_LEFT  = CORNER_LEFT_LOWER   // Bottom Left
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe & Instance Settings ==="
input ENUM_TIMEFRAMES       InpTimeframe       = PERIOD_CURRENT;          // Calculation Timeframe (Current or HTF)
input int                   InpInstanceID      = 1;                       // Unique Indicator Instance ID

input group "=== Classification Settings ==="
input int                   InpLookback        = 20;                      // Main Lookback Window (2 - 500)
input bool                  InpGradeWeak       = true;                    // Grade Weak Prints (Shorter Window)
input int                   InpWeakLookback    = 10;                      // Weak Print Lookback Window (2 - 500)
input ENUM_CANDLE_SOURCE    InpCandleSource    = CANDLE_STANDARD;         // Candle Source (Standard / Heikin Ashi)
input ENUM_BV_VOLUME_SOURCE InpVolumeSource    = BV_VOL_AUTO;             // Volume Source (Auto / Tick / Real)
input ENUM_BV_CANDLE_MODE   InpCandleMode      = BV_CANDLES_SIGNALS_ONLY; // Candle Coloring Mode

input group "=== Main-Chart Dashboard Settings ==="
input bool                  InpShowDashboard   = false;                   // Show Optional VSA Legend Dashboard on Chart
input ENUM_BV_CORNER        InpDashCorner      = BV_TOP_RIGHT;            // Dashboard Corner Position
input int                   InpDashX           = 12;                      // Horizontal Offset (Pixels)
input int                   InpDashY           = 30;                      // Vertical Offset (Pixels)
input int                   InpDashFontSize    = 8;                       // Dashboard Font Size
input color                 InpDashBG          = C'22,22,22';             // Dashboard Background Color
input color                 InpDashHeaderCol   = C'128,128,128';          // Dashboard Header / Inactive Text Color
input color                 InpDashTextCol     = C'219,219,219';          // Dashboard Active Text Color

input group "=== Visual Settings - Classification Colors ==="
input color                 InpColorClimaxUp   = C'8,153,129';            // Climax Up Color (Strong)
input color                 InpColorClimaxDown = C'242,54,69';            // Climax Down Color (Strong)
input color                 InpColorChurn      = C'255,152,0';            // Churn Color (Strong)
input color                 InpColorClimChurn  = C'230,81,0';             // Climax Churn Color (Strong)
input color                 InpColorLowVol     = C'219,219,219';          // Low Volume Color (Strong)
input color                 InpColorNeutral    = C'90,94,104';            // Neutral Bar Color (All-Bars Mode)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Alerts (Closed Bar Only) ==="
input bool                  InpEnableAlerts    = false;                   // Print Alert on Closed Bar Classification

//--- Indicator Output Buffers ---
double BufferOpen[];
double BufferHigh[];
double BufferLow[];
double BufferClose[];
double BufferColor[];
double BufferState[];
double BufferGrade[];
double BufferVolume[];
double BufferVTR[];
double BufferVPR[];

//--- LTF Heikin Ashi Shape Cache (Used Only in MTF + CANDLE_HEIKIN_ASHI Mode) ---
CHeikinAshi_Calculator g_ltf_ha_calc;
double                 g_ltf_ha_open[], g_ltf_ha_high[], g_ltf_ha_low[], g_ltf_ha_close[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
long     h_vol[];
double   h_res_vol[], h_res_state[], h_res_grade[], h_res_vtr[], h_res_vpr[];
datetime h_time[];

//--- Global Calculator & State Management ---
CBetterVolumeCalculator *g_calculator = NULL;

string          g_prefix          = "";
bool            g_is_mtf_mode     = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_use_real_vol    = false;
bool            g_vol_muted       = false;
bool            g_data_ready      = false;
bool            g_data_synced     = false;
int             g_htf_count       = 0;
datetime        g_last_htf_time   = 0;
datetime        g_last_alert_time = 0;
ulong           g_last_dash_ms    = 0;

//+------------------------------------------------------------------+
//| Helper: Blend Two Colors (Reproduces Pine Weak Transparency)     |
//+------------------------------------------------------------------+
color BlendColor(const color fg_col, const color bg_col, const double fg_weight)
  {
   int r1 = (int)(fg_col & 0xFF);
   int g1 = (int)((fg_col >> 8)  & 0xFF);
   int b1 = (int)((fg_col >> 16) & 0xFF);

   int r2 = (int)(bg_col & 0xFF);
   int g2 = (int)((bg_col >> 8)  & 0xFF);
   int b2 = (int)((bg_col >> 16) & 0xFF);

   double bg_w = 1.0 - fg_weight;
   int r = MathMax(0, MathMin(255, (int)MathRound(r1 * fg_weight + r2 * bg_w)));
   int g = MathMax(0, MathMin(255, (int)MathRound(g1 * fg_weight + g2 * bg_w)));
   int b = MathMax(0, MathMin(255, (int)MathRound(b1 * fg_weight + b2 * bg_w)));

   return (color)((b << 16) | (g << 8) | r);
  }

//+------------------------------------------------------------------+
//| Helper: Resolve Color Index (0=Neut, 1..5=Strong, 6..10=Weak)    |
//+------------------------------------------------------------------+
double ResolveColorIndex(const double state_d, const double grade_d)
  {
   int st = (int)state_d;
   if(st <= BV_NEUTRAL || st > BV_LOW_VOLUME)
      return 0.0;

   if((int)grade_d == BV_GRADE_WEAK)
      return (double)(st + 5);

   return (double)st;
  }

//+------------------------------------------------------------------+
//| Helper: Assign Candle Buffers According to Display Mode          |
//+------------------------------------------------------------------+
void AssignCandleBar(const int idx, const double o, const double h, const double l, const double c,
                     const double state_d, const double grade_d)
  {
   int st = (int)state_d;
   if(state_d == EMPTY_VALUE || o == EMPTY_VALUE || (InpCandleMode == BV_CANDLES_SIGNALS_ONLY && st == BV_NEUTRAL))
     {
      BufferOpen[idx]  = EMPTY_VALUE;
      BufferHigh[idx]  = EMPTY_VALUE;
      BufferLow[idx]   = EMPTY_VALUE;
      BufferClose[idx] = EMPTY_VALUE;
      BufferColor[idx] = 0.0;
     }
   else
     {
      BufferOpen[idx]  = o;
      BufferHigh[idx]  = h;
      BufferLow[idx]   = l;
      BufferClose[idx] = c;
      BufferColor[idx] = ResolveColorIndex(state_d, grade_d);
     }
  }

//+------------------------------------------------------------------+
//| Helper: Sync LTF Heikin Ashi Shapes in MTF + HA Mode             |
//+------------------------------------------------------------------+
void EnsureLTFHeikinAshi(const int rates_total, const int prev_calculated,
                         const double &open[], const double &high[],
                         const double &low[], const double &close[])
  {
   bool resized = (ArraySize(g_ltf_ha_open) != rates_total);
   if(resized)
     {
      ArrayResize(g_ltf_ha_open,  rates_total, 2048);
      ArrayResize(g_ltf_ha_high,  rates_total, 2048);
      ArrayResize(g_ltf_ha_low,   rates_total, 2048);
      ArrayResize(g_ltf_ha_close, rates_total, 2048);

      ArraySetAsSeries(g_ltf_ha_open,  false);
      ArraySetAsSeries(g_ltf_ha_high,  false);
      ArraySetAsSeries(g_ltf_ha_low,   false);
      ArraySetAsSeries(g_ltf_ha_close, false);
     }

   int ha_start = (resized || prev_calculated == 0) ? 0 : (prev_calculated - 1);
   g_ltf_ha_calc.Calculate(rates_total, ha_start, open, high, low, close,
                           g_ltf_ha_open, g_ltf_ha_high, g_ltf_ha_low, g_ltf_ha_close);
  }

//+------------------------------------------------------------------+
//| Helper: Classification Display Name & Color                      |
//+------------------------------------------------------------------+
string GetStateName(const int st)
  {
   switch(st)
     {
      case BV_CLIMAX_UP:
         return "Climax Up";
      case BV_CLIMAX_DOWN:
         return "Climax Down";
      case BV_CHURN:
         return "Churn";
      case BV_CLIMAX_CHURN:
         return "Climax Churn";
      case BV_LOW_VOLUME:
         return "Low Volume";
      default:
         return "Neutral";
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
color GetStateColor(const int st)
  {
   switch(st)
     {
      case BV_CLIMAX_UP:
         return InpColorClimaxUp;
      case BV_CLIMAX_DOWN:
         return InpColorClimaxDown;
      case BV_CHURN:
         return InpColorChurn;
      case BV_CLIMAX_CHURN:
         return InpColorClimChurn;
      case BV_LOW_VOLUME:
         return InpColorLowVol;
      default:
         return InpColorNeutral;
     }
  }

//+------------------------------------------------------------------+
//| Helper: Upsert DirectX-Shielded Flat Button on Main Chart (0)    |
//+------------------------------------------------------------------+
void UpsertDashCell(const string suffix, const string text,
                    const int x, const int y, const int w, const int h,
                    const color bg_col, const color txt_col)
  {
   string shield_name = g_prefix + "S_" + suffix;
   string btn_name    = g_prefix + "B_" + suffix;

   if(ObjectFind(0, shield_name) < 0)
     {
      ObjectCreate(0, shield_name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, shield_name, OBJPROP_CORNER, (ENUM_BASE_CORNER)InpDashCorner);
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
   ObjectSetInteger(0, shield_name, OBJPROP_BGCOLOR,   bg_col);
   ObjectSetInteger(0, shield_name, OBJPROP_COLOR,     bg_col);

   if(ObjectFind(0, btn_name) < 0)
     {
      ObjectCreate(0, btn_name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, btn_name, OBJPROP_CORNER, (ENUM_BASE_CORNER)InpDashCorner);
      ObjectSetInteger(0, btn_name, OBJPROP_FONTSIZE,    InpDashFontSize);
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
   ObjectSetInteger(0, btn_name, OBJPROP_BGCOLOR,      bg_col);
   ObjectSetInteger(0, btn_name, OBJPROP_COLOR,        txt_col);
   ObjectSetInteger(0, btn_name, OBJPROP_BORDER_COLOR, bg_col);
  }

//+------------------------------------------------------------------+
//| Render Optional 3x6 VSA Legend Dashboard on Main Chart           |
//+------------------------------------------------------------------+
void RenderChartDashboard(const int total_bars, const double &state_arr[], const double &grade_arr[])
  {
   if(!InpShowDashboard || total_bars < InpLookback)
      return;

   int live_idx  = total_bars - 1;
   int cur_state = (int)state_arr[live_idx];
   int cur_grade = (int)grade_arr[live_idx];

   int last_seen[5] = {-1, -1, -1, -1, -1};
   int found_cnt    = 0;
   int scan_limit   = MathMax(0, live_idx - 1000);

   for(int i = live_idx; i >= scan_limit && found_cnt < 5; i--)
     {
      int st = (int)state_arr[i];
      if(st >= BV_CLIMAX_UP && st <= BV_LOW_VOLUME && last_seen[st - 1] < 0)
        {
         last_seen[st - 1] = i;
         found_cnt++;
        }
     }

   int f_sz    = MathMax(7, MathMin(14, InpDashFontSize));
   int row_h   = f_sz + 9;
   int col_w0  = (f_sz <= 8) ? 92 : 112;
   int col_w1  = (f_sz <= 8) ? 132 : 156;
   int col_w2  = (f_sz <= 8) ? 62 : 74;
   int gap     = 1;
   int step_y  = row_h + gap;
   int total_w = col_w0 + col_w1 + col_w2 + 2 * gap;

   bool is_bottom = (InpDashCorner == BV_BOTTOM_LEFT || InpDashCorner == BV_BOTTOM_RIGHT);
   bool is_right  = (InpDashCorner == BV_TOP_RIGHT   || InpDashCorner == BV_BOTTOM_RIGHT);

   int x0 = is_right ? (InpDashX + total_w)                 : InpDashX;
   int x1 = is_right ? (InpDashX + col_w2 + gap + col_w1)   : (InpDashX + col_w0 + gap);
   int x2 = is_right ? (InpDashX + col_w2)                  : (InpDashX + col_w0 + col_w1 + 2 * gap);

   string grade_txt = (cur_state == BV_NEUTRAL) ? "-" : ((cur_grade == BV_GRADE_WEAK) ? "Weak" : "Strong");
   color  cur_col   = (cur_state == BV_NEUTRAL) ? InpDashHeaderCol : GetStateColor(cur_state);

   int y_hdr = is_bottom ? (InpDashY + 5 * step_y) : InpDashY;
   UpsertDashCell("H0", "Better Volume",         x0, y_hdr, col_w0, row_h, InpDashBG, InpDashHeaderCol);
   UpsertDashCell("H1", GetStateName(cur_state), x1, y_hdr, col_w1, row_h, InpDashBG, cur_col);
   UpsertDashCell("H2", grade_txt,               x2, y_hdr, col_w2, row_h, InpDashBG, InpDashTextCol);

   string rules[5];
   rules[0] = "Vol x range high, up";
   rules[1] = "Vol x range high, down";
   rules[2] = "Vol / range high";
   rules[3] = "Climax + churn";
   rules[4] = "Lowest volume";

   for(int k = 0; k < 5; k++)
     {
      int    cls_id    = k + 1;
      bool   is_active = (cur_state == cls_id);
      color  row_col   = GetStateColor(cls_id);
      color  info_col  = is_active ? InpDashTextCol : InpDashHeaderCol;

      string since_txt = "-";
      if(last_seen[k] >= 0)
        {
         int diff = live_idx - last_seen[k];
         since_txt = (diff == 0) ? "now" : StringFormat("%d %s", diff, (diff == 1) ? "bar" : "bars");
        }

      int row_y = is_bottom ? (InpDashY + (4 - k) * step_y) : (InpDashY + (k + 1) * step_y);
      string tag = IntegerToString(k);

      UpsertDashCell("L0_" + tag, GetStateName(cls_id), x0, row_y, col_w0, row_h, InpDashBG, row_col);
      UpsertDashCell("L1_" + tag, rules[k],             x1, row_y, col_w1, row_h, InpDashBG, info_col);
      UpsertDashCell("L2_" + tag, since_txt,            x2, row_y, col_w2, row_h, InpDashBG, info_col);
     }
  }

//+------------------------------------------------------------------+
//| Helper: Check & Alert on Newly Closed Bar Classification         |
//+------------------------------------------------------------------+
void CheckClosedBarAlert(const datetime closed_time, const int closed_state, const int closed_grade)
  {
   if(!InpEnableAlerts || closed_state == BV_NEUTRAL || closed_time <= g_last_alert_time)
      return;

   g_last_alert_time = closed_time;
   string grade_s = (closed_grade == BV_GRADE_WEAK) ? "Weak" : "Strong";
   PrintFormat("BetterVolume Candles Alert [%s %s]: %s (%s) at %s.",
               _Symbol, EnumToString(g_calc_timeframe),
               GetStateName(closed_state), grade_s,
               TimeToString(closed_time, TIME_DATE | TIME_MINUTES));
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_data_ready      = false;
   g_data_synced     = false;
   g_vol_muted       = false;
   g_htf_count       = 0;
   g_last_htf_time   = 0;
   g_last_alert_time = 0;
   g_last_dash_ms    = 0;

   ArraySetAsSeries(g_ltf_ha_open,  false);
   ArraySetAsSeries(g_ltf_ha_high,  false);
   ArraySetAsSeries(g_ltf_ha_low,   false);
   ArraySetAsSeries(g_ltf_ha_close, false);

// 1. Resolve Timeframe & Validate Direction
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
   if(InpLookback < 2 || InpLookback > 500 || InpWeakLookback < 2 || InpWeakLookback > 500 || InpInstanceID < 1)
     {
      Print("Critical Error: Invalid lookback window (require 2..500) or InpInstanceID (>= 1).");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Volume Source Arbitration & Real-Volume Protocol (§10.7)
   long vol_limit = (long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(InpVolumeSource == BV_VOL_REAL)
     {
      g_use_real_vol = true;
      if(vol_limit <= 0)
        {
         Alert(StringFormat("BetterVolume_Candles_Pro [%s]: Real Volume forced, but broker SYMBOL_VOLUME_LIMIT <= 0. Output muted.", _Symbol));
         g_vol_muted = true;
        }
     }
   else
      if(InpVolumeSource == BV_VOL_TICK)
        {
         g_use_real_vol = false;
        }
      else // BV_VOL_AUTO
        {
         g_use_real_vol = (vol_limit > 0);
        }

// 4. Bind Output Buffers (Buffers 0..4 = DRAW_COLOR_CANDLES, Buffers 5..9 = DRAW_NONE Diagnostics)
   SetIndexBuffer(0, BufferOpen,   INDICATOR_DATA);
   SetIndexBuffer(1, BufferHigh,   INDICATOR_DATA);
   SetIndexBuffer(2, BufferLow,    INDICATOR_DATA);
   SetIndexBuffer(3, BufferClose,  INDICATOR_DATA);
   SetIndexBuffer(4, BufferColor,  INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufferState,  INDICATOR_DATA);
   SetIndexBuffer(6, BufferGrade,  INDICATOR_DATA);
   SetIndexBuffer(7, BufferVolume, INDICATOR_DATA);
   SetIndexBuffer(8, BufferVTR,    INDICATOR_DATA);
   SetIndexBuffer(9, BufferVPR,    INDICATOR_DATA);

   ArraySetAsSeries(BufferOpen,   false);
   ArraySetAsSeries(BufferHigh,   false);
   ArraySetAsSeries(BufferLow,    false);
   ArraySetAsSeries(BufferClose,  false);
   ArraySetAsSeries(BufferColor,  false);
   ArraySetAsSeries(BufferState,  false);
   ArraySetAsSeries(BufferGrade,  false);
   ArraySetAsSeries(BufferVolume, false);
   ArraySetAsSeries(BufferVTR,    false);
   ArraySetAsSeries(BufferVPR,    false);

   for(int p = 0; p < 6; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 5. Configure Visual Attributes & 11-Color Strong/Weak Candle Palette
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   long  bg_raw   = ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   color chart_bg = (bg_raw >= 0) ? (color)bg_raw : clrBlack;

   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,     DRAW_COLOR_CANDLES);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 11);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0,  InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1,  InpColorClimaxUp);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2,  InpColorClimaxDown);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 3,  InpColorChurn);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 4,  InpColorClimChurn);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 5,  InpColorLowVol);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 6,  BlendColor(InpColorClimaxUp,   chart_bg, 0.45));
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 7,  BlendColor(InpColorClimaxDown, chart_bg, 0.45));
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 8,  BlendColor(InpColorChurn,      chart_bg, 0.45));
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 9,  BlendColor(InpColorClimChurn,  chart_bg, 0.45));
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 10, BlendColor(InpColorLowVol,     chart_bg, 0.45));

   for(int p = 1; p <= 5; p++)
      PlotIndexSetInteger(p, PLOT_DRAW_TYPE, DRAW_NONE);

// 6. Initialize Core VSA Calculator
   if(InpCandleSource == CANDLE_HEIKIN_ASHI)
      g_calculator = new CBetterVolumeCalculator_HA();
   else
      g_calculator = new CBetterVolumeCalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID ||
      !g_calculator.Init(InpLookback, InpGradeWeak, InpWeakLookback))
     {
      Print("Critical Error: Failed to initialize BetterVolume Calculator.");
      return INIT_FAILED;
     }

   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : g_calculator.GetWarmupBars());

// 7. Deterministic Multi-Instance Shortname & Object Prefix
   string ha_tag   = (InpCandleSource == CANDLE_HEIKIN_ASHI) ? " HA" : "";
   string tf_str   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   string inst_str = (InpInstanceID > 1) ? StringFormat(" #%d", InpInstanceID) : "";
   string shortname = StringFormat("Better Volume Candles%s%s(%d)%s", ha_tag, tf_str, InpLookback, inst_str);
   IndicatorSetString(INDICATOR_SHORTNAME, shortname);

   PlotIndexSetString(0, PLOT_LABEL, "BV Open;BV High;BV Low;BV Close");
   PlotIndexSetString(1, PLOT_LABEL, "Classification (0-5)");
   PlotIndexSetString(2, PLOT_LABEL, "Grade (0=N,1=W,2=S)");
   PlotIndexSetString(3, PLOT_LABEL, "Volume");
   PlotIndexSetString(4, PLOT_LABEL, "Volume x Range");
   PlotIndexSetString(5, PLOT_LABEL, "Volume / Range");

   g_prefix = StringFormat("BVC_%I64d_%s_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpLookback,
                           InpInstanceID);
   ObjectsDeleteAll(0, g_prefix);

// 8. Background MTF Sync Daemon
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

   ObjectsDeleteAll(0, g_prefix);
   ChartRedraw(0);

   if(CheckPointer(g_calculator) != POINTER_INVALID && g_calculator != NULL)
     {
      delete g_calculator;
      g_calculator = NULL;
     }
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
   if(CheckPointer(g_calculator) == POINTER_INVALID || g_vol_muted)
      return 0;

   int required_bars = InpLookback + 5;
   if(rates_total < required_bars)
      return 0;

   ArraySetAsSeries(time,        false);
   ArraySetAsSeries(open,        false);
   ArraySetAsSeries(high,        false);
   ArraySetAsSeries(low,         false);
   ArraySetAsSeries(close,       false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume,      false);

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      if(g_use_real_vol)
         g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, volume,
                                BufferVolume, BufferState, BufferGrade, BufferVTR, BufferVPR);
      else
         g_calculator.Calculate(rates_total, prev_calculated, open, high, low, close, tick_volume,
                                BufferVolume, BufferState, BufferGrade, BufferVTR, BufferVPR);

      int start_col = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
      for(int i = start_col; i < rates_total; i++)
        {
         AssignCandleBar(i,
                         g_calculator.GetCandleOpen(i),
                         g_calculator.GetCandleHigh(i),
                         g_calculator.GetCandleLow(i),
                         g_calculator.GetCandleClose(i),
                         BufferState[i],
                         BufferGrade[i]);
        }

      if(InpEnableAlerts && rates_total >= 2)
         CheckClosedBarAlert(time[rates_total - 2], (int)BufferState[rates_total - 2], (int)BufferGrade[rates_total - 2]);

      ulong now_ms = GetTickCount64();
      if(InpShowDashboard && (prev_calculated == 0 || (now_ms - g_last_dash_ms >= 250)))
        {
         g_last_dash_ms = now_ms;
         RenderChartDashboard(rates_total, BufferState, BufferGrade);
        }

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   int required_bars_mtf = InpLookback + 15;
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, required_bars_mtf))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

   bool use_ha_candles = (InpCandleSource == CANDLE_HEIKIN_ASHI);
   if(use_ha_candles)
      EnsureLTFHeikinAshi(rates_total, prev_calculated, open, high, low, close);

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic bulk history sync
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
         ArrayResize(h_time,      g_htf_count, 2048);
         ArrayResize(h_open,      g_htf_count, 2048);
         ArrayResize(h_high,      g_htf_count, 2048);
         ArrayResize(h_low,       g_htf_count, 2048);
         ArrayResize(h_close,     g_htf_count, 2048);
         ArrayResize(h_vol,       g_htf_count, 2048);
         ArrayResize(h_res_vol,   g_htf_count, 2048);
         ArrayResize(h_res_state, g_htf_count, 2048);
         ArrayResize(h_res_grade, g_htf_count, 2048);
         ArrayResize(h_res_vtr,   g_htf_count, 2048);
         ArrayResize(h_res_vpr,   g_htf_count, 2048);

         ArraySetAsSeries(h_time,      false);
         ArraySetAsSeries(h_open,      false);
         ArraySetAsSeries(h_high,      false);
         ArraySetAsSeries(h_low,       false);
         ArraySetAsSeries(h_close,     false);
         ArraySetAsSeries(h_vol,       false);
         ArraySetAsSeries(h_res_vol,   false);
         ArraySetAsSeries(h_res_state, false);
         ArraySetAsSeries(h_res_grade, false);
         ArraySetAsSeries(h_res_vtr,   false);
         ArraySetAsSeries(h_res_vpr,   false);
        }

      MqlRates htf_bulk_rates[];
      ArraySetAsSeries(htf_bulk_rates, false);
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }
      ArraySetAsSeries(htf_bulk_rates, false);

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk_rates[i].time;
         h_open[i]  = htf_bulk_rates[i].open;
         h_high[i]  = htf_bulk_rates[i].high;
         h_low[i]   = htf_bulk_rates[i].low;
         h_close[i] = htf_bulk_rates[i].close;
         h_vol[i]   = g_use_real_vol ? (long)htf_bulk_rates[i].real_volume : htf_bulk_rates[i].tick_volume;
        }

      g_calculator.Calculate(g_htf_count, 0, h_open, h_high, h_low, h_close, h_vol,
                             h_res_vol, h_res_state, h_res_grade, h_res_vtr, h_res_vpr);
      g_data_ready = true;

      if(InpEnableAlerts && g_htf_count >= 2)
         CheckClosedBarAlert(h_time[g_htf_count - 2], (int)h_res_state[g_htf_count - 2], (int)h_res_grade[g_htf_count - 2]);

      // TWO-POINTER CHRONOLOGICAL SWEEP (Colors LTF Standard or HA Candles by HTF VSA Regime)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         double c_o = use_ha_candles ? g_ltf_ha_open[i]  : open[i];
         double c_h = use_ha_candles ? g_ltf_ha_high[i]  : high[i];
         double c_l = use_ha_candles ? g_ltf_ha_low[i]   : low[i];
         double c_c = use_ha_candles ? g_ltf_ha_close[i] : close[i];

         datetime t = time[i];
         if(t < oldest_htf)
           {
            AssignCandleBar(i, c_o, c_h, c_l, c_c, EMPTY_VALUE, 0.0);
            BufferState[i]  = EMPTY_VALUE;
            BufferGrade[i]  = EMPTY_VALUE;
            BufferVolume[i] = EMPTY_VALUE;
            BufferVTR[i]    = EMPTY_VALUE;
            BufferVPR[i]    = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         double st = h_res_state[htf_ptr];
         double gr = h_res_grade[htf_ptr];

         AssignCandleBar(i, c_o, c_h, c_l, c_c, st, gr);
         BufferState[i]  = st;
         BufferGrade[i]  = gr;
         BufferVolume[i] = h_res_vol[htf_ptr];
         BufferVTR[i]    = h_res_vtr[htf_ptr];
         BufferVPR[i]    = h_res_vpr[htf_ptr];
        }

      if(InpShowDashboard)
         RenderChartDashboard(g_htf_count, h_res_state, h_res_grade);

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH: Update forming HTF candle strictly in RAM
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
         h_vol[live_idx]   = g_use_real_vol ? (long)htf_rate[0].real_volume : htf_rate[0].tick_volume;

         g_calculator.Calculate(g_htf_count, g_htf_count, h_open, h_high, h_low, h_close, h_vol,
                                h_res_vol, h_res_state, h_res_grade, h_res_vtr, h_res_vpr);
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

   double v_val   = h_res_vol[live_idx];
   double s_val   = h_res_state[live_idx];
   double g_val   = h_res_grade[live_idx];
   double vtr_val = h_res_vtr[live_idx];
   double vpr_val = h_res_vpr[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      double c_o = use_ha_candles ? g_ltf_ha_open[i]  : open[i];
      double c_h = use_ha_candles ? g_ltf_ha_high[i]  : high[i];
      double c_l = use_ha_candles ? g_ltf_ha_low[i]   : low[i];
      double c_c = use_ha_candles ? g_ltf_ha_close[i] : close[i];

      AssignCandleBar(i, c_o, c_h, c_l, c_c, s_val, g_val);
      BufferState[i]  = s_val;
      BufferGrade[i]  = g_val;
      BufferVolume[i] = v_val;
      BufferVTR[i]    = vtr_val;
      BufferVPR[i]    = vpr_val;
     }

   ulong now_ms = GetTickCount64();
   if(InpShowDashboard && (now_ms - g_last_dash_ms >= 250))
     {
      g_last_dash_ms = now_ms;
      RenderChartDashboard(g_htf_count, h_res_state, h_res_grade);
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars_mtf = InpLookback + 15;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars_mtf, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
