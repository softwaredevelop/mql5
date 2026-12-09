//+------------------------------------------------------------------+
//|                                      Previous_Highs_Lows_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.10" // Added H4 Frequency, Optional Midpoint (50%) Lines & 0-Index Support
#property description "Previous Highs, Lows & Midpoints Multi-Horizon Overlay (H1 / H4 / D1 / W1 / MN1 / Year)."
#property description "Features 0-Index Current Period Support, Gradient Levels, Percentile Zones & EA Buffers."

#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   0

//--- Included Engine & Core Sync Tools ---
#include <MyIncludes\Previous_Highs_Lows_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Previous Highs & Lows Core Settings ==="
input int                InpShowLast        = 4;               // Show Last N Closed Periods (0 = Current Only)
input ENUM_PHL_FREQUENCY InpFrequency       = PHL_FREQ_DAY;    // Period Frequency (H1 / H4 / D1 / W1 / MN1 / Year)
input double             InpAreasWidth      = 20.0;            // Percentile Areas Width (0.0 .. 100.0)
input bool               InpFilterByPos     = false;           // Filter Based On Price Position
input int                InpInstanceID      = 1;               // Unique Indicator Instance ID

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Midpoint (50%) Equilibrium Lines ==="
input bool               InpShowMidLines    = true;            // Display High-Low Midpoint (50%) Lines
input int                InpMidShowLast     = 2;               // Midpoints Depth (0 = Current Only, 1 = +Prev, ...)
input color              InpMidColor        = clrDodgerBlue;   // Midpoint Lines Color
input ENUM_LINE_STYLE    InpMidStyle        = STYLE_DOT;       // Previous Midpoints Line Style (0 = Dashed)

input group "=== Style & Visuals ==="
input bool               InpShowPrevHighs   = true;            // Display Previous Highs
input color              InpPrevHighColor   = C'242,54,69';    // Previous Highs Color
input bool               InpShowPrevLows    = true;            // Display Previous Lows
input color              InpPrevLowColor    = C'8,153,129';    // Previous Lows Color
input double             InpMinTransp       = 80.0;            // Maximum Gradient Fade % Toward Background (0..100)
input bool               InpShowVLines      = true;            // Display Vertical Period Dividers
input color              InpVLineColor      = clrGray;         // Vertical Divider Color
input bool               InpShowAreas       = true;            // Display Top/Bottom Percentile Liquidity Areas
input color              InpTopAreaColor    = C'242,54,69';    // Top Area Base Color
input color              InpBtmAreaColor    = C'8,153,129';    // Bottom Area Base Color
input double             InpAreaTransp      = 80.0;            // Area Fill Transparency % (0..100)
input int                InpLabelOffsetBars = 1;               // Label Right Offset (Bars)
input int                InpFontSize        = 8;               // Index Label Font Size

//--- Hidden EA Calculation Buffers (Non-Plotted, Chronological) ---
double BufferPrev1High[];
double BufferPrev1Low[];
double BufferTopZoneP[];
double BufferBtmZoneP[];
double BufferPrev1Mid[];

//--- Static Global Engine Instance & State ---
CPreviousHighsLowsCalculator g_calculator;
SPHLLevel                    g_levels[];
int                          g_levels_count   = 0;
int                          g_last_hl_count  = 0;
int                          g_last_mid_count = 0;
string                       g_prefix         = "";
bool                         g_data_synced    = false;
ulong                        g_last_render_ms = 0;

//+------------------------------------------------------------------+
//| Blend Foreground Color Toward Background (Gradient / Area Fill)  |
//+------------------------------------------------------------------+
color BlendColor(const color fg, const color bg, const double alpha_to_bg)
  {
   color safe_bg = (bg == clrNONE) ? clrWhite : bg;
   double a = MathMax(0.0, MathMin(1.0, alpha_to_bg));

   int r1 = (int)(fg & 0xFF);
   int g1 = (int)((fg >> 8) & 0xFF);
   int b1 = (int)((fg >> 16) & 0xFF);

   int r2 = (int)(safe_bg & 0xFF);
   int g2 = (int)((safe_bg >> 8) & 0xFF);
   int b2 = (int)((safe_bg >> 16) & 0xFF);

   int r = (int)MathRound(r1 + (r2 - r1) * a);
   int g = (int)MathRound(g1 + (g2 - g1) * a);
   int b = (int)MathRound(b1 + (b2 - b1) * a);

   return (color)((b << 16) | (g << 8) | r);
  }

//+------------------------------------------------------------------+
//| Upsert Horizontal Level Trend Line                               |
//+------------------------------------------------------------------+
void UpsertHLine(const string suffix, const datetime t1, const datetime t2, const double price,
                 const color col, const ENUM_LINE_STYLE style, const string tooltip)
  {
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
      ObjectSetInteger(0, name, OBJPROP_RAY_LEFT,   false);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT,  false);
      ObjectSetInteger(0, name, OBJPROP_BACK,       false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
      ObjectSetInteger(0, name, OBJPROP_WIDTH,      1);
     }
   ObjectMove(0, name, 0, t1, price);
   ObjectMove(0, name, 1, t2, price);
   ObjectSetInteger(0, name, OBJPROP_COLOR,   col);
   ObjectSetInteger(0, name, OBJPROP_STYLE,   style);
   ObjectSetString(0,  name, OBJPROP_TOOLTIP, tooltip);
  }

//+------------------------------------------------------------------+
//| Upsert Index Text Label with Timestamp Tooltip                   |
//+------------------------------------------------------------------+
void UpsertLabel(const string suffix, const datetime t_lbl, const double price,
                 const string text, const color col, const string tooltip)
  {
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TEXT, 0, t_lbl, price);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR,     ANCHOR_LEFT);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE,   InpFontSize);
      ObjectSetString(0,  name, OBJPROP_FONT,       "Trebuchet MS");
      ObjectSetInteger(0, name, OBJPROP_BACK,       false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, name, 0, t_lbl, price);
   ObjectSetString(0,  name, OBJPROP_TEXT,    text);
   ObjectSetInteger(0, name, OBJPROP_COLOR,   col);
   ObjectSetString(0,  name, OBJPROP_TOOLTIP, tooltip);
  }

//+------------------------------------------------------------------+
//| Upsert Vertical Period Divider Line                              |
//+------------------------------------------------------------------+
void UpsertVLine(const string suffix, const datetime t, const color col, const ENUM_LINE_STYLE style)
  {
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_VLINE, 0, t, 0.0);
      ObjectSetInteger(0, name, OBJPROP_BACK,       true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
      ObjectSetInteger(0, name, OBJPROP_WIDTH,      1);
     }
   ObjectMove(0, name, 0, t, 0.0);
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
  }

//+------------------------------------------------------------------+
//| Upsert Percentile Liquidity Zone Rectangle                       |
//+------------------------------------------------------------------+
void UpsertAreaBox(const string suffix, const datetime t1, const double p1,
                   const datetime t2, const double p2, const color fill_col)
  {
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_FILL,       true);
      ObjectSetInteger(0, name, OBJPROP_BACK,       true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
      ObjectSetInteger(0, name, OBJPROP_WIDTH,      1);
     }
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR,   fill_col);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, fill_col);
  }

//+------------------------------------------------------------------+
//| Delete Single Program-Owned Object                               |
//+------------------------------------------------------------------+
void RemoveOwnedObject(const string suffix)
  {
   string name = g_prefix + suffix;
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);
  }

//+------------------------------------------------------------------+
//| Render Levels, Midpoints, Labels, Dividers & Percentile Boxes    |
//+------------------------------------------------------------------+
void RenderChartVisuals(const datetime last_bar_time, const double cur_close,
                        const double top_max, const double top_pct,
                        const double btm_pct, const double btm_min)
  {
   if(g_levels_count <= 0)
      return;

   color chart_bg     = (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   int   tf_sec       = PeriodSeconds(_Period);
   if(tf_sec < 1)
      tf_sec = 60;

   datetime lbl_time  = last_bar_time + (datetime)(tf_sec * MathMax(0, InpLabelOffsetBars));
   double   max_fade  = MathMax(0.0, MathMin(100.0, InpMinTransp)) * 0.01;

// 1. Render Highs, Lows & Vertical Dividers over [0 .. InpShowLast]
   int    hl_count    = MathMin(g_levels_count, InpShowLast + 1);
   double denom_hl    = (double)MathMax(1, InpShowLast);

   for(int i = 0; i < hl_count; i++)
     {
      datetime t_lvl   = g_levels[i].time;
      double   h_val   = g_levels[i].high;
      double   l_val   = g_levels[i].low;
      string   idx_str = IntegerToString(i);
      string   tip_str = TimeToString(t_lvl, TIME_DATE | TIME_MINUTES);

      ENUM_LINE_STYLE l_style = (i == 0) ? STYLE_DASH : STYLE_SOLID;
      double fade_ratio       = ((double)i / denom_hl) * max_fade;

      bool draw_h = InpShowPrevHighs && (!InpFilterByPos || cur_close <= h_val);
      if(draw_h)
        {
         color c_h = BlendColor(InpPrevHighColor, chart_bg, fade_ratio);
         UpsertHLine("HL_" + idx_str, t_lvl, last_bar_time, h_val, c_h, l_style, tip_str);
         UpsertLabel("HT_" + idx_str, lbl_time, h_val, idx_str, InpPrevHighColor, tip_str);
        }
      else
        {
         RemoveOwnedObject("HL_" + idx_str);
         RemoveOwnedObject("HT_" + idx_str);
        }

      bool draw_l = InpShowPrevLows && (!InpFilterByPos || cur_close >= l_val);
      if(draw_l)
        {
         color c_l = BlendColor(InpPrevLowColor, chart_bg, fade_ratio);
         UpsertHLine("LL_" + idx_str, t_lvl, last_bar_time, l_val, c_l, l_style, tip_str);
         UpsertLabel("LT_" + idx_str, lbl_time, l_val, idx_str, InpPrevLowColor, tip_str);
        }
      else
        {
         RemoveOwnedObject("LL_" + idx_str);
         RemoveOwnedObject("LT_" + idx_str);
        }

      if(InpShowVLines)
         UpsertVLine("VL_" + idx_str, t_lvl, InpVLineColor, l_style);
      else
         RemoveOwnedObject("VL_" + idx_str);
     }

   for(int i = hl_count; i < g_last_hl_count; i++)
     {
      string idx_str = IntegerToString(i);
      RemoveOwnedObject("HL_" + idx_str);
      RemoveOwnedObject("HT_" + idx_str);
      RemoveOwnedObject("LL_" + idx_str);
      RemoveOwnedObject("LT_" + idx_str);
      RemoveOwnedObject("VL_" + idx_str);
     }
   g_last_hl_count = hl_count;

// 2. Render Independent 50% Midpoint Lines over [0 .. InpMidShowLast]
   int mid_count = InpShowMidLines ? MathMin(g_levels_count, InpMidShowLast + 1) : 0;
   double denom_mid = (double)MathMax(1, InpMidShowLast);

   for(int i = 0; i < mid_count; i++)
     {
      datetime t_lvl   = g_levels[i].time;
      double   m_val   = g_levels[i].mid;
      string   idx_str = IntegerToString(i);
      string   tip_str = "50% Mid (" + TimeToString(t_lvl, TIME_DATE | TIME_MINUTES) + ")";

      ENUM_LINE_STYLE m_style = (i == 0) ? STYLE_DASH : InpMidStyle;
      double fade_ratio       = ((double)i / denom_mid) * max_fade;
      color  c_m              = BlendColor(InpMidColor, chart_bg, fade_ratio);

      UpsertHLine("ML_" + idx_str, t_lvl, last_bar_time, m_val, c_m, m_style, tip_str);
      UpsertLabel("MT_" + idx_str, lbl_time, m_val, "M" + idx_str, InpMidColor, tip_str);
     }

   for(int i = mid_count; i < g_last_mid_count; i++)
     {
      string idx_str = IntegerToString(i);
      RemoveOwnedObject("ML_" + idx_str);
      RemoveOwnedObject("MT_" + idx_str);
     }
   g_last_mid_count = mid_count;

// 3. Render Percentile Liquidity Areas (Requires at least 2 periods)
   if(InpShowAreas && hl_count >= 2 && top_max != EMPTY_VALUE && btm_min != EMPTY_VALUE)
     {
      datetime oldest_t = g_levels[hl_count - 1].time;
      double   area_a   = MathMax(0.0, MathMin(100.0, InpAreaTransp)) * 0.01;

      color top_fill = BlendColor(InpTopAreaColor, chart_bg, area_a);
      color btm_fill = BlendColor(InpBtmAreaColor, chart_bg, area_a);

      UpsertAreaBox("AreaTop", oldest_t, top_max, last_bar_time, top_pct, top_fill);
      UpsertAreaBox("AreaBtm", oldest_t, btm_pct, last_bar_time, btm_min, btm_fill);
     }
   else
     {
      RemoveOwnedObject("AreaTop");
      RemoveOwnedObject("AreaBtm");
     }

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_levels_count   = 0;
   g_last_hl_count  = 0;
   g_last_mid_count = 0;
   g_data_synced    = false;
   g_last_render_ms = 0;

// 1. Validate Core Inputs (0 allowed for Current Period Only)
   if(InpShowLast < 0 || InpMidShowLast < 0 ||
      InpAreasWidth < 0.0 || InpAreasWidth > 100.0 ||
      InpMinTransp < 0.0 || InpMinTransp > 100.0 ||
      InpAreaTransp < 0.0 || InpAreaTransp > 100.0)
     {
      Print("Critical Error: Invalid ShowLast, MidShowLast, AreasWidth, or Transparency settings.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 2. Bind Hidden EA Calculation Buffers
   SetIndexBuffer(0, BufferPrev1High, INDICATOR_CALCULATIONS);
   SetIndexBuffer(1, BufferPrev1Low,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(2, BufferTopZoneP,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(3, BufferBtmZoneP,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(4, BufferPrev1Mid,  INDICATOR_CALCULATIONS);

   ArraySetAsSeries(BufferPrev1High, false);
   ArraySetAsSeries(BufferPrev1Low,  false);
   ArraySetAsSeries(BufferTopZoneP,  false);
   ArraySetAsSeries(BufferBtmZoneP,  false);
   ArraySetAsSeries(BufferPrev1Mid,  false);

// 3. Initialize Core Calculator & Deterministic Object Namespace
   int active_mid_depth = InpShowMidLines ? InpMidShowLast : 0;
   if(!g_calculator.Init(InpShowLast, active_mid_depth, InpFrequency, InpAreasWidth))
      return INIT_FAILED;

   g_prefix = StringFormat("PHL_%I64d_%s_%d_%d_",
                           ChartID(),
                           EnumToString(InpFrequency),
                           InpShowLast,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

   string freq_str = (InpFrequency == PHL_FREQ_HOUR)  ? "H1"   :
                     ((InpFrequency == PHL_FREQ_H4)   ? "H4"   :
                      ((InpFrequency == PHL_FREQ_DAY)  ? "D1"   :
                       ((InpFrequency == PHL_FREQ_WEEK) ? "W1"   :
                        ((InpFrequency == PHL_FREQ_MONTH)? "MN1"  : "Year"))));

   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("Prev Highs & Lows (%s, %d)", freq_str, InpShowLast));
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

// 4. Background Synchronization Daemon
   EventSetTimer(1);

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
   if(rates_total < 2)
      return 0;

   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(close, false);

   ENUM_TIMEFRAMES base_tf = g_calculator.GetBaseTimeframe();
   int req_bars = g_calculator.GetRequiredSyncBars();

   if(!CDataSync::EnsureHTFDataReady(_Symbol, base_tf, req_bars))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

   double top_max = EMPTY_VALUE, top_pct = EMPTY_VALUE, btm_pct = EMPTY_VALUE, btm_min = EMPTY_VALUE;
   if(!g_calculator.CalculateLevels(_Symbol, g_levels, g_levels_count, top_max, top_pct, btm_pct, btm_min))
      return (prev_calculated > 0) ? prev_calculated : 0;

// Update hidden EA calculation buffers on latest bar
   int last_idx = rates_total - 1;
   if(prev_calculated == 0)
     {
      for(int i = 0; i < last_idx; i++)
        {
         BufferPrev1High[i] = EMPTY_VALUE;
         BufferPrev1Low[i]  = EMPTY_VALUE;
         BufferTopZoneP[i]  = EMPTY_VALUE;
         BufferBtmZoneP[i]  = EMPTY_VALUE;
         BufferPrev1Mid[i]  = EMPTY_VALUE;
        }
     }

   BufferPrev1High[last_idx] = (g_levels_count > 1) ? g_levels[1].high : g_levels[0].high;
   BufferPrev1Low[last_idx]  = (g_levels_count > 1) ? g_levels[1].low  : g_levels[0].low;
   BufferTopZoneP[last_idx]  = top_pct;
   BufferBtmZoneP[last_idx]  = btm_pct;
   BufferPrev1Mid[last_idx]  = (g_levels_count > 1) ? g_levels[1].mid  : g_levels[0].mid;

// Throttle chart object updates to >= 250 ms (§11.6)
   ulong cur_ms = GetTickCount64();
   if(prev_calculated == 0 || (cur_ms - g_last_render_ms >= 250))
     {
      g_last_render_ms = cur_ms;
      RenderChartVisuals(time[last_idx], close[last_idx], top_max, top_pct, btm_pct, btm_min);
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization & Off-Hours Refresh) |
//+------------------------------------------------------------------+
void OnTimer()
  {
   ENUM_TIMEFRAMES base_tf = g_calculator.GetBaseTimeframe();
   int req_bars = g_calculator.GetRequiredSyncBars();

   CDataSync::OnTimerUpdate(_Symbol, base_tf, req_bars, g_data_synced);

   if(g_data_synced)
     {
      datetime t1[1];
      double   c1[1];
      if(CopyTime(_Symbol, _Period, 0, 1, t1) == 1 &&
         CopyClose(_Symbol, _Period, 0, 1, c1) == 1)
        {
         double top_max = EMPTY_VALUE, top_pct = EMPTY_VALUE, btm_pct = EMPTY_VALUE, btm_min = EMPTY_VALUE;
         if(g_calculator.CalculateLevels(_Symbol, g_levels, g_levels_count, top_max, top_pct, btm_pct, btm_min))
            RenderChartVisuals(t1[0], c1[0], top_max, top_pct, btm_pct, btm_min);
        }
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
