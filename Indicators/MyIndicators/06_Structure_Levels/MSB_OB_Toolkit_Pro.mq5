//+------------------------------------------------------------------+
//|                                         MSB_OB_Toolkit_Pro.mq5   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.20" // Added Synthetic Heikin Ashi / Price Source Selector, Symmetric MSB Label Spacing & +2 Bar Broken Label Offset
#property description "Market Structure Break & Order Block Probability Toolkit (Non-Repainting & MTF Fast-Path)."
#property description "Supports Standard & Synthetic HA Candles, Applied Prices, Dotted POC Lines & Data Window Analytics."

#property indicator_chart_window
#property indicator_buffers 4
#property indicator_plots   4

//--- Hidden Data Window Analytics Plots (Zero Chart Clutter, Full EA & Data Window Visibility) ---
#property indicator_label1  "Reliability (%)"
#property indicator_type1   DRAW_NONE

#property indicator_label2  "HP-OB Count"
#property indicator_type2   DRAW_NONE

#property indicator_label3  "Active OBs"
#property indicator_type3   DRAW_NONE

#property indicator_label4  "Momentum Z"
#property indicator_type4   DRAW_NONE

//--- Included Engine & Sync Daemon ---
#include <MyIncludes\MSB_OB_Toolkit_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe       = PERIOD_CURRENT;      // Calculation Timeframe (Current or HTF)
input int                       InpMaxHTFBars      = 3000;                // Maximum HTF History Bars (MTF Mode)

input group "=== Market Structure ==="
input int                       InpPivotLen        = 7;                   // Pivot Lookback (Left/Right)
input double                    InpMSBZScore       = 0.5;                 // MSB Momentum Z-Score Threshold
input ENUM_APPLIED_PRICE_HA_ALL InpSourcePrice     = PRICE_CLOSE_STD;     // Price & Candle Source (Standard / Synthetic HA)

input group "=== Visuals ==="
input ENUM_OB_DISPLAY_MODE      InpDisplayMode     = OB_MODE_HISTORICAL;  // Display Mode (Historical / Present)
input int                       InpExtendRightBars = 15;                  // Active OB Right Extension (Chart Bars)
input int                       InpMaxMSBLines     = 40;                  // Max Historical MSB Lines on Chart
input int                       InpInstanceID      = 1;                   // Unique Indicator Instance ID

input group "=== Order Blocks ==="
input int                       InpMaxOBs          = 10;                  // Max Tracked OBs (1 .. 100)
input bool                      InpExtendBroken    = false;               // Extend Broken OBs (Latest <= 2 within 50 Bars)
input bool                      InpHideOverlaps    = false;               // Hide Overlapping OBs

input group "=== Colors & Styling ==="
input color                     InpBullColor       = C'8,153,129';        // Bullish MSB & Standard OB Color
input color                     InpBearColor       = C'242,54,69';        // Bearish MSB & Standard OB Color
input color                     InpHPZBullColor    = C'29,233,182';       // Bullish High-Probability Zone (HPZ) Color
input color                     InpHPZBearColor    = C'255,82,82';        // Bearish High-Probability Zone (HPZ) Color
input color                     InpNeutralColor    = clrGray;             // Mitigated Historical OB Color
input ENUM_LINE_STYLE           InpPOCStyle        = STYLE_DOT;           // OB Midline (POC) Line Style
input int                       InpPOCWidth        = 1;                   // OB Midline (POC) Line Width
input int                       InpLabelFontSize   = 8;                   // OB Quality & MSB Label Font Size

//--- Data Window Buffers (Chronological) ---
double BufferReliability[];
double BufferHPZCount[];
double BufferActiveOBs[];
double BufferMomentumZ[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_open[], h_high[], h_low[], h_close[];
long     h_tick_vol[], h_real_vol[];
datetime h_time[];
double   h_res_rel[], h_res_hpz[], h_res_act[], h_res_momz[];

//--- Static Global Engine Instance & State ---
CMSBOBToolkitCalculator g_calculator;
string                  g_prefix         = "";
ENUM_TIMEFRAMES         g_calc_timeframe = PERIOD_CURRENT;
bool                    g_is_mtf_mode    = false;
bool                    g_data_ready     = false;
bool                    g_data_synced    = false;
int                     g_htf_count      = 0;
datetime                g_last_htf_time  = 0;
int                     g_last_closed    = -1;
ulong                   g_last_render_ms = 0;

//+------------------------------------------------------------------+
//| Blend Foreground Color Toward Background (Theme-Adaptive Fill)   |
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
//| Compute Clean Pixel-to-Price Padding for MSB Labels              |
//+------------------------------------------------------------------+
double GetPixelPaddingPrice(const double pixels)
  {
   double p_max = ChartGetDouble(0, CHART_PRICE_MAX, 0);
   double p_min = ChartGetDouble(0, CHART_PRICE_MIN, 0);
   long   h_px  = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);

   if(h_px > 0 && p_max > p_min)
      return ((p_max - p_min) / (double)h_px) * pixels;

   return _Point * 10.0;
  }

//+------------------------------------------------------------------+
//| Remove All Graphical Objects Owned by One Order Block ID         |
//+------------------------------------------------------------------+
void DeleteOBObjects(const int ob_id)
  {
   string id_str = IntegerToString(ob_id);
   string box_n  = g_prefix + "OB_B_" + id_str;
   string poc_n  = g_prefix + "OB_P_" + id_str;
   string lbl_n  = g_prefix + "OB_L_" + id_str;

   if(ObjectFind(0, box_n) >= 0)
      ObjectDelete(0, box_n);
   if(ObjectFind(0, poc_n) >= 0)
      ObjectDelete(0, poc_n);
   if(ObjectFind(0, lbl_n) >= 0)
      ObjectDelete(0, lbl_n);
  }

//+------------------------------------------------------------------+
//| Remove All Graphical Objects Owned by One MSB Event ID           |
//+------------------------------------------------------------------+
void DeleteMSBObjects(const int msb_id)
  {
   string id_str = IntegerToString(msb_id);
   string line_n = g_prefix + "MSB_L_" + id_str;
   string lbl_n  = g_prefix + "MSB_T_" + id_str;

   if(ObjectFind(0, line_n) >= 0)
      ObjectDelete(0, line_n);
   if(ObjectFind(0, lbl_n) >= 0)
      ObjectDelete(0, lbl_n);
  }

//+------------------------------------------------------------------+
//| Upsert Order Block Rectangle, Dotted POC Line & Score Label      |
//+------------------------------------------------------------------+
void UpsertOBVisuals(const SOrderBlock &ob, const datetime t_right, const datetime t_lbl,
                     const color border_col, const color fill_col, const color poc_col, const color lbl_col)
  {
   string id_str = IntegerToString(ob.id);
   string box_n  = g_prefix + "OB_B_" + id_str;
   string poc_n  = g_prefix + "OB_P_" + id_str;
   string lbl_n  = g_prefix + "OB_L_" + id_str;

   string tip = StringFormat("%s %s | Score: %.0f%% | %.5f - %.5f",
                             ob.is_bull ? "Bull" : "Bear",
                             ob.is_hpz ? "HPZ OB" : "OB",
                             ob.quality_score, ob.bottom, ob.top);

// 1. OB Rectangle Box
   if(ObjectFind(0, box_n) < 0)
     {
      ObjectCreate(0, box_n, OBJ_RECTANGLE, 0, ob.start_time, ob.top, t_right, ob.bottom);
      ObjectSetInteger(0, box_n, OBJPROP_FILL,       true);
      ObjectSetInteger(0, box_n, OBJPROP_BACK,       true);
      ObjectSetInteger(0, box_n, OBJPROP_STYLE,      STYLE_DASH);
      ObjectSetInteger(0, box_n, OBJPROP_WIDTH,      1);
      ObjectSetInteger(0, box_n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, box_n, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, box_n, 0, ob.start_time, ob.top);
   ObjectMove(0, box_n, 1, t_right, ob.bottom);
   ObjectSetInteger(0, box_n, OBJPROP_COLOR,   border_col);
   ObjectSetInteger(0, box_n, OBJPROP_BGCOLOR, fill_col);
   ObjectSetString(0,  box_n, OBJPROP_TOOLTIP, tip);

// 2. POC (50%) Dotted Midline (Contrasted & Crisp)
   if(ObjectFind(0, poc_n) < 0)
     {
      ObjectCreate(0, poc_n, OBJ_TREND, 0, ob.start_time, ob.poc, t_right, ob.poc);
      ObjectSetInteger(0, poc_n, OBJPROP_RAY_LEFT,   false);
      ObjectSetInteger(0, poc_n, OBJPROP_RAY_RIGHT,  false);
      ObjectSetInteger(0, poc_n, OBJPROP_BACK,       false);
      ObjectSetInteger(0, poc_n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, poc_n, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, poc_n, 0, ob.start_time, ob.poc);
   ObjectMove(0, poc_n, 1, t_right, ob.poc);
   ObjectSetInteger(0, poc_n, OBJPROP_STYLE,   InpPOCStyle);
   ObjectSetInteger(0, poc_n, OBJPROP_WIDTH,   InpPOCWidth);
   ObjectSetInteger(0, poc_n, OBJPROP_COLOR,   poc_col);
   ObjectSetString(0,  poc_n, OBJPROP_TOOLTIP, tip);

// 3. Quality Score Label
   if(ObjectFind(0, lbl_n) < 0)
     {
      ObjectCreate(0, lbl_n, OBJ_TEXT, 0, t_lbl, ob.poc);
      ObjectSetInteger(0, lbl_n, OBJPROP_ANCHOR,     ANCHOR_LEFT);
      ObjectSetInteger(0, lbl_n, OBJPROP_FONTSIZE,   InpLabelFontSize);
      ObjectSetString(0,  lbl_n, OBJPROP_FONT,       "Trebuchet MS");
      ObjectSetInteger(0, lbl_n, OBJPROP_BACK,       false);
      ObjectSetInteger(0, lbl_n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, lbl_n, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, lbl_n, 0, t_lbl, ob.poc);
   ObjectSetString(0,  lbl_n, OBJPROP_TEXT,    StringFormat("%.0f%%", ob.quality_score));
   ObjectSetInteger(0, lbl_n, OBJPROP_COLOR,   lbl_col);
   ObjectSetString(0,  lbl_n, OBJPROP_TOOLTIP, tip);
  }

//+------------------------------------------------------------------+
//| Upsert MSB Structural Breakout Line & Symmetric Label            |
//+------------------------------------------------------------------+
void UpsertMSBVisuals(const SMSBEvent &msb, const double pad_bull, const double pad_bear)
  {
   string id_str = IntegerToString(msb.id);
   string line_n = g_prefix + "MSB_L_" + id_str;
   string lbl_n  = g_prefix + "MSB_T_" + id_str;
   color  col    = msb.is_bull ? InpBullColor : InpBearColor;

   if(ObjectFind(0, line_n) < 0)
     {
      ObjectCreate(0, line_n, OBJ_TREND, 0, msb.t1, msb.price, msb.t2, msb.price);
      ObjectSetInteger(0, line_n, OBJPROP_RAY_LEFT,   false);
      ObjectSetInteger(0, line_n, OBJPROP_RAY_RIGHT,  false);
      ObjectSetInteger(0, line_n, OBJPROP_BACK,       false);
      ObjectSetInteger(0, line_n, OBJPROP_STYLE,      STYLE_SOLID);
      ObjectSetInteger(0, line_n, OBJPROP_WIDTH,      1);
      ObjectSetInteger(0, line_n, OBJPROP_COLOR,      col);
      ObjectSetInteger(0, line_n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, line_n, OBJPROP_HIDDEN,     true);
     }

   double lbl_price = msb.is_bull ? (msb.price + pad_bull) : (msb.price - pad_bear);

   if(ObjectFind(0, lbl_n) < 0)
     {
      ObjectCreate(0, lbl_n, OBJ_TEXT, 0, msb.t_mid, lbl_price);
      ObjectSetString(0,  lbl_n, OBJPROP_TEXT,       "MSB");
      ObjectSetInteger(0, lbl_n, OBJPROP_ANCHOR,     msb.is_bull ? ANCHOR_BOTTOM : ANCHOR_TOP);
      ObjectSetInteger(0, lbl_n, OBJPROP_FONTSIZE,   InpLabelFontSize);
      ObjectSetString(0,  lbl_n, OBJPROP_FONT,       "Trebuchet MS");
      ObjectSetInteger(0, lbl_n, OBJPROP_COLOR,      col);
      ObjectSetInteger(0, lbl_n, OBJPROP_BACK,       false);
      ObjectSetInteger(0, lbl_n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, lbl_n, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, lbl_n, 0, msb.t_mid, lbl_price);
  }

//+------------------------------------------------------------------+
//| Render Active MSB & Order Block Objects                          |
//+------------------------------------------------------------------+
void RenderChartObjects(const datetime last_bar_time)
  {
   if(g_calculator.ConsumeResetFlag())
      ObjectsDeleteAll(0, g_prefix);

// 1. Delete objects whose records were shifted out of bounded history
   int rm_obs[], rm_msbs[];
   g_calculator.ConsumeRemovedIDs(rm_obs, rm_msbs);

   for(int i = 0; i < ArraySize(rm_obs); i++)
      DeleteOBObjects(rm_obs[i]);
   for(int i = 0; i < ArraySize(rm_msbs); i++)
      DeleteMSBObjects(rm_msbs[i]);

   color  chart_bg = (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   double pad_bull = GetPixelPaddingPrice(5.0);
   double pad_bear = GetPixelPaddingPrice(2.5); // Halved to compensate for font top-ascender spacing
   int    tf_sec   = PeriodSeconds(_Period);
   if(tf_sec < 1)
      tf_sec = 60;

   datetime t_ext_box = last_bar_time + (datetime)(tf_sec * MathMax(1, InpExtendRightBars));
   datetime t_ext_lbl = last_bar_time + (datetime)(tf_sec * (MathMax(1, InpExtendRightBars) + 3));

// 2. Render MSB Structural Lines & Symmetric Labels
   int msb_cnt = g_calculator.GetMSBCount();
   for(int i = 0; i < msb_cnt; i++)
     {
      SMSBEvent msb = g_calculator.GetMSB(i);
      UpsertMSBVisuals(msb, pad_bull, pad_bear);
     }

// 3. Render Order Blocks (Iterate newest to oldest to track ExtendBroken <= 2 limit)
   int ob_cnt      = g_calculator.GetOBCount();
   int closed_bar  = g_calculator.GetLastClosedBar();
   int mit_ext_cnt = 0;

   for(int i = ob_cnt - 1; i >= 0; i--)
     {
      SOrderBlock ob = g_calculator.GetOB(i);

      if(!ob.mitigated)
        {
         color base_col   = ob.is_hpz ? (ob.is_bull ? InpHPZBullColor : InpHPZBearColor) :
                            (ob.is_bull ? InpBullColor    : InpBearColor);
         color border_col = BlendColor(base_col, chart_bg, ob.is_hpz ? 0.35 : 0.55);
         color fill_col   = BlendColor(base_col, chart_bg, ob.is_hpz ? 0.80 : 0.85);
         color poc_col    = BlendColor(base_col, chart_bg, ob.is_hpz ? 0.10 : 0.25);

         UpsertOBVisuals(ob, t_ext_box, t_ext_lbl, border_col, fill_col, poc_col, base_col);
        }
      else
        {
         if(InpDisplayMode == OB_MODE_PRESENT)
           {
            DeleteOBObjects(ob.id);
            continue;
           }

         mit_ext_cnt++;
         bool should_extend = InpExtendBroken && (mit_ext_cnt <= 2) && ((closed_bar - ob.mitigation_bar) <= 50);

         datetime r_time = should_extend ? t_ext_box : ob.mitigation_time;
         datetime l_time = should_extend ? t_ext_lbl : (ob.mitigation_time + (datetime)(tf_sec * 2)); // +2 bars clear separation

         color border_col = BlendColor(InpNeutralColor, chart_bg, 0.65);
         color fill_col   = BlendColor(InpNeutralColor, chart_bg, 0.88);
         color poc_col    = BlendColor(InpNeutralColor, chart_bg, 0.35);
         color lbl_col    = BlendColor(InpNeutralColor, chart_bg, 0.35);

         UpsertOBVisuals(ob, r_time, l_time, border_col, fill_col, poc_col, lbl_col);
        }
     }

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_data_ready     = false;
   g_data_synced    = false;
   g_htf_count      = 0;
   g_last_htf_time  = 0;
   g_last_closed    = -1;
   g_last_render_ms = 0;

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
   if(InpPivotLen < 1 || InpMSBZScore < 0.01 || InpMaxOBs < 1 || InpMaxOBs > 100 || InpMaxHTFBars < 200)
     {
      Print("Critical Error: Invalid PivotLen, MSBZScore, MaxOBs, or MaxHTFBars parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Data Window Analytics Buffers
   SetIndexBuffer(0, BufferReliability, INDICATOR_DATA);
   SetIndexBuffer(1, BufferHPZCount,    INDICATOR_DATA);
   SetIndexBuffer(2, BufferActiveOBs,   INDICATOR_DATA);
   SetIndexBuffer(3, BufferMomentumZ,   INDICATOR_DATA);

   ArraySetAsSeries(BufferReliability, false);
   ArraySetAsSeries(BufferHPZCount,    false);
   ArraySetAsSeries(BufferActiveOBs,   false);
   ArraySetAsSeries(BufferMomentumZ,   false);

   for(int p = 0; p < 4; p++)
     {
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
      PlotIndexSetInteger(p, PLOT_DRAW_BEGIN, g_is_mtf_mode ? 0 : 100);
     }

   PlotIndexSetString(0, PLOT_LABEL, "Reliability (%)");
   PlotIndexSetString(1, PLOT_LABEL, "HP-OB Count");
   PlotIndexSetString(2, PLOT_LABEL, "Active OBs");
   PlotIndexSetString(3, PLOT_LABEL, "Momentum Z");

   IndicatorSetInteger(INDICATOR_DIGITS, 2);

// 4. Detect Real vs Tick Volume (§10.5) & Initialize Engine
   bool use_real_vol = ((long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) > 0);

   if(!g_calculator.Init(InpPivotLen, InpMSBZScore, InpSourcePrice, InpDisplayMode,
                         InpMaxOBs, InpMaxMSBLines, InpExtendBroken, InpHideOverlaps, use_real_vol))
     {
      Print("Critical Error: Failed to initialize MSB & OB Toolkit Calculator.");
      return INIT_FAILED;
     }

// 5. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("MSB_%I64d_%s_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpPivotLen,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

   string ha_tag = (InpSourcePrice <= PRICE_HA_CLOSE) ? " HA" : "";
   string tf_str = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   IndicatorSetString(INDICATOR_SHORTNAME, StringFormat("MSB & OB%s%s(P%d, Z%.1f)", ha_tag, tf_str, InpPivotLen, InpMSBZScore));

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
  }

//+------------------------------------------------------------------+
//| Custom Indicator Calculation Loop (Direct O(1) & MTF Fast-Path)  |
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
   int min_bars = 105;
   if(rates_total < min_bars)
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
      if(prev_calculated == 0)
        {
         ObjectsDeleteAll(0, g_prefix);
         g_last_closed = -1;
        }

      if(!g_calculator.Calculate(rates_total, prev_calculated,
                                 time, open, high, low, close, tick_volume, volume,
                                 BufferReliability, BufferHPZCount, BufferActiveOBs, BufferMomentumZ))
         return (prev_calculated > 0) ? prev_calculated : 0;

      int cur_closed = g_calculator.GetLastClosedBar();
      ulong cur_ms   = GetTickCount64();

      if(prev_calculated == 0 || cur_closed != g_last_closed || (cur_ms - g_last_render_ms >= 250))
        {
         g_last_closed    = cur_closed;
         g_last_render_ms = cur_ms;
         RenderChartObjects(time[rates_total - 1]);
        }

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (Two-Pointer Fast-Path)
//===================================================================
   int req_bars_mtf = 120;
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, req_bars_mtf))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic HTF sync & Two-Pointer sweep
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < req_bars_mtf)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      int prev_htf_cnt = g_htf_count;
      g_htf_count = MathMin(htf_bars, InpMaxHTFBars);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,     g_htf_count, 2048);
         ArrayResize(h_open,     g_htf_count, 2048);
         ArrayResize(h_high,     g_htf_count, 2048);
         ArrayResize(h_low,      g_htf_count, 2048);
         ArrayResize(h_close,    g_htf_count, 2048);
         ArrayResize(h_tick_vol, g_htf_count, 2048);
         ArrayResize(h_real_vol, g_htf_count, 2048);
         ArrayResize(h_res_rel,  g_htf_count, 2048);
         ArrayResize(h_res_hpz,  g_htf_count, 2048);
         ArrayResize(h_res_act,  g_htf_count, 2048);
         ArrayResize(h_res_momz, g_htf_count, 2048);

         ArraySetAsSeries(h_time,     false);
         ArraySetAsSeries(h_open,     false);
         ArraySetAsSeries(h_high,     false);
         ArraySetAsSeries(h_low,      false);
         ArraySetAsSeries(h_close,    false);
         ArraySetAsSeries(h_tick_vol, false);
         ArraySetAsSeries(h_real_vol, false);
         ArraySetAsSeries(h_res_rel,  false);
         ArraySetAsSeries(h_res_hpz,  false);
         ArraySetAsSeries(h_res_act,  false);
         ArraySetAsSeries(h_res_momz, false);
        }

      MqlRates htf_bulk[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]     = htf_bulk[i].time;
         h_open[i]     = htf_bulk[i].open;
         h_high[i]     = htf_bulk[i].high;
         h_low[i]      = htf_bulk[i].low;
         h_close[i]    = htf_bulk[i].close;
         h_tick_vol[i] = htf_bulk[i].tick_volume;
         h_real_vol[i] = htf_bulk[i].real_volume;
        }

      int htf_prev_calc = (prev_calculated > 0 && prev_htf_cnt > 0) ? prev_htf_cnt : 0;
      if(!g_calculator.Calculate(g_htf_count, htf_prev_calc,
                                 h_time, h_open, h_high, h_low, h_close, h_tick_vol, h_real_vol,
                                 h_res_rel, h_res_hpz, h_res_act, h_res_momz))
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }
      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (Data Window Buffers)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferReliability[i] = EMPTY_VALUE;
            BufferHPZCount[i]    = EMPTY_VALUE;
            BufferActiveOBs[i]   = EMPTY_VALUE;
            BufferMomentumZ[i]   = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferReliability[i] = h_res_rel[htf_ptr];
         BufferHPZCount[i]    = h_res_hpz[htf_ptr];
         BufferActiveOBs[i]   = h_res_act[htf_ptr];
         BufferMomentumZ[i]   = h_res_momz[htf_ptr];
        }

      g_last_render_ms = GetTickCount64();
      RenderChartObjects(time[rates_total - 1]);

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH (LTF Bars within Forming HTF Candle)
   int live_idx = g_htf_count - 1;
   int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
   if(first_bar_of_forming_htf < 0)
      first_bar_of_forming_htf = 0;
   if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
      first_bar_of_forming_htf++;

   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   if(start > first_bar_of_forming_htf)
      start = first_bar_of_forming_htf;

   double v_rel = h_res_rel[live_idx];
   double v_hpz = h_res_hpz[live_idx];
   double v_act = h_res_act[live_idx];
   double v_mom = h_res_momz[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufferReliability[i] = v_rel;
      BufferHPZCount[i]    = v_hpz;
      BufferActiveOBs[i]   = v_act;
      BufferMomentumZ[i]   = v_mom;
     }

   ulong cur_ms = GetTickCount64();
   if(cur_ms - g_last_render_ms >= 250)
     {
      g_last_render_ms = cur_ms;
      RenderChartObjects(time[rates_total - 1]);
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (MTF Data Synchronization Daemon)          |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int req_bars = 125;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, req_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
