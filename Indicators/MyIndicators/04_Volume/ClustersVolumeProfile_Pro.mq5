//+------------------------------------------------------------------+
//|                                     ClustersVolumeProfile_Pro.mq5|
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.01" // Exposed POC Line Style & Width Inputs; Retained In-Code 10-Cluster Palette
#property description "Clusters Volume Profile with Volume-Weighted K-Means Regime Segmentation."
#property description "Features In-Place GUI Updates, Data Window Active Cluster/POC Buffers, HA Routing & MTF Fast-Path."

#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

//--- Hidden Data Window & EA Buffers (Zero Chart Clutter) ---
#property indicator_label1  "Active Cluster ID"
#property indicator_type1   DRAW_NONE

#property indicator_label2  "Active Cluster POC"
#property indicator_type2   DRAW_NONE

#include <MyIncludes\ClustersVolumeProfile_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Dot Size Enumeration
#ifndef ENUM_DOT_SIZE_DEFINED
#define ENUM_DOT_SIZE_DEFINED
enum ENUM_DOT_SIZE
  {
   DOT_TINY   = 1, // Tiny
   DOT_SMALL  = 2, // Small
   DOT_NORMAL = 3, // Normal
   DOT_LARGE  = 4, // Large
   DOT_HUGE   = 5  // Huge
  };
#endif

//--- Input Parameters: Timeframe Settings
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe      = PERIOD_CURRENT;         // Calculation Timeframe (Current or HTF)
input int                       InpInstanceID     = 1;                      // Unique Indicator Instance ID

//--- Input Parameters: Clustering Settings
input group "=== Clustering Settings ==="
input int                       InpLookback       = 200;                    // Lookback Period (Bars, 10-1000)
input int                       InpClusters       = 5;                      // Number of Clusters (k: 2-10)
input int                       InpIterations     = 50;                     // Max K-Means Iterations (5-100)
input ENUM_APPLIED_PRICE_HA_ALL InpPriceSource    = PRICE_MEDIAN_STD;       // Price Source (Standard / Heikin Ashi)

//--- Input Parameters: Volume Profile Settings
input group "=== Volume Profile Settings ==="
input int                       InpRows           = 20;                     // Rows per Cluster VP (Vertical Bins)
input int                       InpVPWidth        = 40;                     // Max VP Width (Bars)
input int                       InpVPOffset       = 10;                     // VP Offset (Bars to the right of live bar)
input bool                      InpShowDots       = true;                   // Highlight Price Dots on Bars
input ENUM_DOT_SIZE             InpDotSize        = DOT_SMALL;              // Price Dot Size
input bool                      InpShowPOCLine    = true;                   // Draw POC Horizontal Ray Lines
input ENUM_LINE_STYLE           InpPOCLineStyle   = STYLE_DASH;             // POC Line Style
input int                       InpPOCLineWidth   = 1;                      // POC Line Width
input bool                      InpShowLabels     = true;                   // Display Volume Labels
input bool                      InpLiveUpdate     = false;                  // Live-Tick Recalculation (false = On Bar Close)

//--- Symmetrical 10-Color Institutional Palette (In-Code Management)
const color PALETTE[10] =
  {
   clrDodgerBlue,
   clrCrimson,
   clrMediumSeaGreen,
   clrOrange,
   clrDarkOrchid,
   clrDarkTurquoise,
   clrGold,
   clrDeepPink,
   clrChocolate,
   clrSlateGray
  };

//--- Hidden Data Window & EA Buffers (Chronological)
double BufferClusterID[];
double BufferClusterPOC[];

//--- Stack Global Engine & State Management (Zero Heap Overhead)
CClustersVolumeProfile_Calculator g_engine;
string                            g_prefix         = "";
datetime                          g_last_calc_time = 0;
ulong                             g_last_tick_ms   = 0;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
bool            g_use_real_vol  = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

//--- In-Place Object Counts for Zero-Flicker Updates
int g_prev_dots   = 0;
int g_prev_boxes  = 0;
int g_prev_lines  = 0;
int g_prev_lbls   = 0;

//--- Internal HTF Data Caches (Chronological Arrays)
double   h_open[], h_high[], h_low[], h_close[];
long     h_tick_vol[], h_real_vol[];
datetime h_time[];

//+------------------------------------------------------------------+
//| Format Volume Utility (e.g., 1.25M, 45.20K)                      |
//+------------------------------------------------------------------+
string FormatVolume(const double vol)
  {
   if(vol >= 1.0e9)
      return StringFormat("%.2fB", vol / 1.0e9);
   if(vol >= 1.0e6)
      return StringFormat("%.2fM", vol / 1.0e6);
   if(vol >= 1.0e3)
      return StringFormat("%.2fK", vol / 1.0e3);
   return StringFormat("%.0f", vol);
  }

//+------------------------------------------------------------------+
//| Blend Color with Background (clrNONE Safe)                       |
//+------------------------------------------------------------------+
color BlendColor(const color fg, const color bg, const double alpha)
  {
   color safe_bg = (bg == clrNONE) ? clrWhite : bg;
   double a      = MathMax(0.0, MathMin(1.0, alpha));

   int r_fg = (int)(fg & 0xFF);
   int g_fg = (int)((fg >> 8) & 0xFF);
   int b_fg = (int)((fg >> 16) & 0xFF);

   int r_bg = (int)(safe_bg & 0xFF);
   int g_bg = (int)((safe_bg >> 8) & 0xFF);
   int b_bg = (int)((safe_bg >> 16) & 0xFF);

   int r = (int)MathRound(r_fg * (1.0 - a) + r_bg * a);
   int g = (int)MathRound(g_fg * (1.0 - a) + g_bg * a);
   int b = (int)MathRound(b_fg * (1.0 - a) + b_bg * a);

   return (color)(r | (g << 8) | (b << 16));
  }

//+------------------------------------------------------------------+
//| In-Place Upsert Helpers (Zero-Flicker Graphical Rendering)       |
//+------------------------------------------------------------------+
void UpsertDot(const int idx, const datetime t, const double price, const color col)
  {
   string name = g_prefix + "DOT_" + IntegerToString(idx);
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_ARROW, 0, t, price);
      ObjectSetInteger(0, name, OBJPROP_ARROWCODE,  159);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED,   false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
      ObjectSetInteger(0, name, OBJPROP_BACK,       false);
     }
   ObjectMove(0, name, 0, t, price);
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, (int)InpDotSize);
  }

//+------------------------------------------------------------------+
void UpsertBox(const int idx, const datetime t1, const double p1, const datetime t2, const double p2,
               const color border_col, const color fill_col)
  {
   string name = g_prefix + "BOX_" + IntegerToString(idx);
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_FILL,       true);
      ObjectSetInteger(0, name, OBJPROP_BACK,       true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED,   false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR,   border_col);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, fill_col);
  }

//+------------------------------------------------------------------+
void UpsertPOCLine(const int idx, const datetime t1, const datetime t2, const double price, const color col)
  {
   string name = g_prefix + "POCLN_" + IntegerToString(idx);
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
      ObjectSetInteger(0, name, OBJPROP_RAY_LEFT,   false);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT,  false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED,   false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, name, 0, t1, price);
   ObjectMove(0, name, 1, t2, price);
   ObjectSetInteger(0, name, OBJPROP_STYLE, InpPOCLineStyle);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, MathMax(1, InpPOCLineWidth));
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
  }

//+------------------------------------------------------------------+
void UpsertVolumeLabel(const int idx, const datetime t, const double price, const string text,
                       const color col, const ENUM_ANCHOR_POINT anchor)
  {
   string name = g_prefix + "LBL_" + IntegerToString(idx);
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
      ObjectSetString(0,  name, OBJPROP_FONT,       "Trebuchet MS");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE,   8);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED,   false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
     }
   ObjectMove(0, name, 0, t, price);
   ObjectSetString(0,  name, OBJPROP_TEXT,   text);
   ObjectSetInteger(0, name, OBJPROP_COLOR,  col);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
  }

//+------------------------------------------------------------------+
//| Delete Only Trailing Objects Beyond Current Render Count         |
//+------------------------------------------------------------------+
void TrimTrailingObjects(const string tag, const int cur_cnt, int &prev_cnt)
  {
   for(int i = cur_cnt; i < prev_cnt; i++)
     {
      string name = g_prefix + tag + IntegerToString(i);
      if(ObjectFind(0, name) >= 0)
         ObjectDelete(0, name);
     }
   prev_cnt = cur_cnt;
  }

//+------------------------------------------------------------------+
//| Render Clusters & Volume Profile In-Place (Zero-Flicker)         |
//+------------------------------------------------------------------+
void RenderClusterProfiles(const datetime &ltf_time[], const int ltf_rates_total)
  {
   color chartBg   = (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   int   periodSec = PeriodSeconds();
   if(periodSec < 1)
      periodSec = 60;

   int n = g_engine.GetLookbackProcessed();
   int k = g_engine.GetClusterCount();

   if(n < 10 || k < 2)
     {
      TrimTrailingObjects("DOT_",   0, g_prev_dots);
      TrimTrailingObjects("BOX_",   0, g_prev_boxes);
      TrimTrailingObjects("POCLN_", 0, g_prev_lines);
      TrimTrailingObjects("LBL_",   0, g_prev_lbls);
      return;
     }

   datetime calcStartTime = g_engine.GetBarTime(n - 1);
   datetime vpStartTime   = ltf_time[ltf_rates_total - 1] + (datetime)(InpVPOffset * periodSec);

   int cnt_dots  = 0;
   int cnt_boxes = 0;
   int cnt_lines = 0;
   int cnt_lbls  = 0;

// 1. Render Cluster Price Dots (Bounded safely to <= n engine nodes in both Direct & MTF modes!)
   if(InpShowDots)
     {
      for(int i = 0; i < n; i++)
        {
         int cluster_id = g_engine.GetBarAssignment(i);
         if(cluster_id < 0)
            continue;

         color dot_col = PALETTE[cluster_id % 10];
         UpsertDot(cnt_dots++, g_engine.GetBarTime(i), g_engine.GetBarPrice(i), dot_col);
        }
     }

// 2. Render Per-Cluster Volume Profiles & POC Lines
   for(int c_id = 0; c_id < k; c_id++)
     {
      SClusterData cluster;
      if(!g_engine.GetClusterData(c_id, cluster) || cluster.member_count == 0)
         continue;

      color  cluster_col = PALETTE[c_id % 10];
      double max_bin_vol = cluster.poc_volume;
      int    bin_count   = ArraySize(cluster.bins);

      for(int b_idx = 0; b_idx < bin_count; b_idx++)
        {
         double vol = cluster.bins[b_idx].volume;
         if(vol <= 0.0)
            continue;

         double b_bottom = cluster.bins[b_idx].bottom_price;
         double b_top    = cluster.bins[b_idx].top_price;
         bool   is_poc   = cluster.bins[b_idx].is_poc;

         int b_width = (max_bin_vol > 0.0) ? (int)MathRound((vol / max_bin_vol) * (double)InpVPWidth) : 1;
         if(b_width < 1)
            b_width = 1;

         datetime binEndTime = vpStartTime + (datetime)(b_width * periodSec);
         color    b_color    = is_poc ? cluster_col : BlendColor(cluster_col, chartBg, 0.75);

         UpsertBox(cnt_boxes++, vpStartTime, b_top, binEndTime, b_bottom,
                   is_poc ? cluster_col : b_color, b_color);

         if(is_poc)
           {
            double poc_y = cluster.poc_price;

            if(InpShowPOCLine)
               UpsertPOCLine(cnt_lines++, calcStartTime, vpStartTime, poc_y, cluster_col);

            if(InpShowLabels)
              {
               UpsertVolumeLabel(cnt_lbls++, calcStartTime, poc_y, FormatVolume(vol) + " ", cluster_col, ANCHOR_RIGHT);
               UpsertVolumeLabel(cnt_lbls++, binEndTime, poc_y, " Total: " + FormatVolume(cluster.total_volume), cluster_col, ANCHOR_LEFT);
              }
           }
        }
     }

   TrimTrailingObjects("DOT_",   cnt_dots,  g_prev_dots);
   TrimTrailingObjects("BOX_",   cnt_boxes, g_prev_boxes);
   TrimTrailingObjects("POCLN_", cnt_lines, g_prev_lines);
   TrimTrailingObjects("LBL_",   cnt_lbls,  g_prev_lbls);

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Update Data Window Analytics Buffers                             |
//+------------------------------------------------------------------+
void UpdateDataWindowBuffers(const int rates_total, const int prev_calculated)
  {
   int last_idx = rates_total - 1;
   if(prev_calculated == 0)
     {
      for(int i = 0; i < last_idx; i++)
        {
         BufferClusterID[i]  = EMPTY_VALUE;
         BufferClusterPOC[i] = EMPTY_VALUE;
        }
     }

   int cur_cid = g_engine.GetBarAssignment(0);
   if(cur_cid >= 0)
     {
      SClusterData cl;
      if(g_engine.GetClusterData(cur_cid, cl))
        {
         BufferClusterID[last_idx]  = (double)cur_cid;
         BufferClusterPOC[last_idx] = cl.poc_price;
         return;
        }
     }

   BufferClusterID[last_idx]  = EMPTY_VALUE;
   BufferClusterPOC[last_idx] = EMPTY_VALUE;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_last_calc_time = 0;
   g_last_tick_ms   = 0;
   g_data_ready     = false;
   g_data_synced    = false;
   g_htf_count      = 0;
   g_last_htf_time  = 0;
   g_prev_dots      = 0;
   g_prev_boxes     = 0;
   g_prev_lines     = 0;
   g_prev_lbls      = 0;

// 1. Validate Core Inputs
   if(InpLookback < 10 || InpClusters < 2 || InpClusters > 10 ||
      InpIterations < 5 || InpIterations > 100 || InpRows < 2 || InpVPWidth < 5)
     {
      Print("Critical Error: Invalid Lookback, Clusters, Iterations, Rows, or VPWidth parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }

// 2. Resolve Timeframe and Direction Guard
   g_calc_timeframe = InpTimeframe;
   if(g_calc_timeframe == PERIOD_CURRENT)
      g_calc_timeframe = (ENUM_TIMEFRAMES)Period();

   if(g_calc_timeframe < Period())
     {
      PrintFormat("Critical Error: Target timeframe (%s) must be >= current timeframe (%s).",
                  EnumToString(g_calc_timeframe), EnumToString(Period()));
      return INIT_PARAMETERS_INCORRECT;
     }
   g_is_mtf_mode  = (g_calc_timeframe > Period());
   g_use_real_vol = ((long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) > 0);

// 3. Bind Data Window Analytics Buffers
   SetIndexBuffer(0, BufferClusterID,  INDICATOR_DATA);
   SetIndexBuffer(1, BufferClusterPOC, INDICATOR_DATA);

   ArraySetAsSeries(BufferClusterID,  false);
   ArraySetAsSeries(BufferClusterPOC, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetString(0, PLOT_LABEL, "Active Cluster ID");
   PlotIndexSetString(1, PLOT_LABEL, "Active Cluster POC");

   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

// 4. Deterministic Multi-Instance Object Namespace
   g_prefix = StringFormat("CVP_%I64d_%s_%d_%d_",
                           ChartID(),
                           EnumToString(g_calc_timeframe),
                           InpClusters,
                           InpInstanceID);

   ObjectsDeleteAll(0, g_prefix);

   string tf_str = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   string ha_str = (InpPriceSource <= PRICE_HA_CLOSE) ? " HA" : "";
   string short_name = StringFormat("Clusters VP%s%s(k=%d, N=%d, iter=%d)",
                                    ha_str, tf_str, InpClusters, InpLookback, InpIterations);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);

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
   if(rates_total < InpLookback || InpLookback < 10)
      return 0;

   ArraySetAsSeries(time,        false);
   ArraySetAsSeries(open,        false);
   ArraySetAsSeries(high,        false);
   ArraySetAsSeries(low,         false);
   ArraySetAsSeries(close,       false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume,      false);

//===================================================================
// MODE 1: Direct Current Timeframe Calculation
//===================================================================
   if(!g_is_mtf_mode)
     {
      datetime current_live_bar = time[rates_total - 1];
      if(!InpLiveUpdate && prev_calculated > 0 && current_live_bar == g_last_calc_time)
         return rates_total;

      ulong current_ms = GetTickCount64();
      if(InpLiveUpdate && prev_calculated > 0 && (current_ms - g_last_tick_ms < 250))
         return rates_total;

      g_last_calc_time = current_live_bar;
      g_last_tick_ms   = current_ms;

      long zero_vol[];
      if(!g_use_real_vol)
        {
         ArrayResize(zero_vol, rates_total, 2048);
         ArrayInitialize(zero_vol, 0);
        }

      bool ok = g_use_real_vol ?
                g_engine.Execute(rates_total, InpLookback, InpClusters, InpIterations, InpRows,
                                 InpPriceSource, time, open, high, low, close, tick_volume, volume) :
                g_engine.Execute(rates_total, InpLookback, InpClusters, InpIterations, InpRows,
                                 InpPriceSource, time, open, high, low, close, tick_volume, zero_vol);

      if(!ok)
         return (prev_calculated > 0) ? prev_calculated : 0;

      UpdateDataWindowBuffers(rates_total, prev_calculated);
      RenderClusterProfiles(time, rates_total);
      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   int required_bars = InpLookback + 10;
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, required_bars))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic bulk history sync
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      g_htf_count = MathMin(htf_bars, 2000);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,     g_htf_count, 2048);
         ArrayResize(h_open,     g_htf_count, 2048);
         ArrayResize(h_high,     g_htf_count, 2048);
         ArrayResize(h_low,      g_htf_count, 2048);
         ArrayResize(h_close,    g_htf_count, 2048);
         ArrayResize(h_tick_vol, g_htf_count, 2048);
         ArrayResize(h_real_vol, g_htf_count, 2048);

         ArraySetAsSeries(h_time,     false);
         ArraySetAsSeries(h_open,     false);
         ArraySetAsSeries(h_high,     false);
         ArraySetAsSeries(h_low,      false);
         ArraySetAsSeries(h_close,    false);
         ArraySetAsSeries(h_tick_vol, false);
         ArraySetAsSeries(h_real_vol, false);
        }

      MqlRates htf_bulk_rates[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk_rates) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]     = htf_bulk_rates[i].time;
         h_open[i]     = htf_bulk_rates[i].open;
         h_high[i]     = htf_bulk_rates[i].high;
         h_low[i]      = htf_bulk_rates[i].low;
         h_close[i]    = htf_bulk_rates[i].close;
         h_tick_vol[i] = htf_bulk_rates[i].tick_volume;
         h_real_vol[i] = g_use_real_vol ? (long)htf_bulk_rates[i].real_volume : 0;
        }

      if(!g_engine.Execute(g_htf_count, InpLookback, InpClusters, InpIterations, InpRows,
                           InpPriceSource, h_time, h_open, h_high, h_low, h_close, h_tick_vol, h_real_vol))
         return (prev_calculated > 0) ? prev_calculated : 0;

      g_data_ready = true;
      UpdateDataWindowBuffers(rates_total, prev_calculated);
      RenderClusterProfiles(time, rates_total);
      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH (MTF Intra-Bar Throttled Update)
   if(InpLiveUpdate)
     {
      ulong current_ms = GetTickCount64();
      if(current_ms - g_last_tick_ms < 250)
         return rates_total;
      g_last_tick_ms = current_ms;

      int live_idx = g_htf_count - 1;
      if(live_idx >= required_bars)
        {
         MqlRates htf_rate[1];
         if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate) == 1)
           {
            h_time[live_idx]     = htf_rate[0].time;
            h_open[live_idx]     = htf_rate[0].open;
            h_high[live_idx]     = htf_rate[0].high;
            h_low[live_idx]      = htf_rate[0].low;
            h_close[live_idx]    = htf_rate[0].close;
            h_tick_vol[live_idx] = htf_rate[0].tick_volume;
            h_real_vol[live_idx] = g_use_real_vol ? (long)htf_rate[0].real_volume : 0;

            if(g_engine.Execute(g_htf_count, InpLookback, InpClusters, InpIterations, InpRows,
                                InpPriceSource, h_time, h_open, h_high, h_low, h_close, h_tick_vol, h_real_vol))
              {
               UpdateDataWindowBuffers(rates_total, prev_calculated);
               RenderClusterProfiles(time, rates_total);
              }
           }
        }
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   int required_bars = InpLookback + 10;
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, required_bars, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
