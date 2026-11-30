//+------------------------------------------------------------------+
//|                                                USD_Index_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.10" // Streamlined Pure Reference Benchmark (No Signal Line, 3-Digit Precision)
#property description "Equal-Weighted G8 USD Index eliminating DXY EUR-overweight bias."
#property description "Features Timestamp-Aligned 7-Pair Basket, 3-Digit Precision & Two-Pointer MTF Fast-Path."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- Plot 0: Equal-Weighted USD Index (Colored Line) ---
#property indicator_label1  "USD Index"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDarkGray, clrDodgerBlue, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\USD_Index_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Timeframe & History Settings ==="
input ENUM_TIMEFRAMES      InpTimeframe      = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)
input int                  InpMaxBars        = 3000;              // Maximum Calculation Bars

input group "=== USD Index Core Settings ==="
input ENUM_USDX_CALC_MODE  InpCalcMode       = USDX_MODE_INDEX_100; // Index Mode (Base-100 vs Cumulative %)
input ENUM_USDX_COLOR_MODE InpColorMode      = USDX_COLOR_SLOPE;  // Color Logic (Slope / Single)

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Forex Basket Symbols (7-Pair Equal-Weighted USD) ==="
input string               InpSymbolPrefix   = "";                // Broker Symbol Prefix (e.g. "FX:")
input string               InpSymbolSuffix   = "";                // Broker Symbol Suffix (e.g. ".m", ".raw")
input string               InpSymEURUSD      = "EURUSD";          // EUR/USD Base Name
input string               InpSymGBPUSD      = "GBPUSD";          // GBP/USD Base Name
input string               InpSymAUDUSD      = "AUDUSD";          // AUD/USD Base Name
input string               InpSymNZDUSD      = "NZDUSD";          // NZD/USD Base Name
input string               InpSymUSDJPY      = "USDJPY";          // USD/JPY Base Name
input string               InpSymUSDCHF      = "USDCHF";          // USD/CHF Base Name
input string               InpSymUSDCAD      = "USDCAD";          // USD/CAD Base Name

input group "=== Visual Settings - USD Index Curve ==="
input ENUM_LINE_STYLE      InpLineStyle      = STYLE_SOLID;       // Index Line Style
input int                  InpLineWidth      = 2;                 // Index Line Width
input color                InpColorSingle    = clrDodgerBlue;     // Single-Color Mode Color
input color                InpColorNeutral   = clrDarkGray;       // Neutral / Flat Color
input color                InpColorBull      = clrDodgerBlue;     // USD Strengthening Color
input color                InpColorBear      = clrCrimson;        // USD Weakening Color

//--- Indicator Output Buffers ---
double BufferIndex[];
double BufferIndexColor[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_res_idx[], h_res_col[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation) ---
CUSDIndexCalculator g_calculator;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

//+------------------------------------------------------------------+
//| Helper: Check Data Readiness for All 7 Basket Symbols            |
//+------------------------------------------------------------------+
bool EnsureBasketDataReady(const ENUM_TIMEFRAMES tf, const int required_bars)
  {
   for(int s = 0; s < USD_BASKET_SIZE; s++)
     {
      string sym = g_calculator.GetSymbol(s);
      if(!CDataSync::EnsureHTFDataReady(sym, tf, required_bars))
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Initialization                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_data_ready    = false;
   g_data_synced   = false;
   g_htf_count     = 0;
   g_last_htf_time = 0;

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

// 2. Bind Output Buffers
   SetIndexBuffer(0, BufferIndex,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferIndexColor, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(BufferIndex,      false);
   ArraySetAsSeries(BufferIndexColor, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 3. Dynamic Visual Styling
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 3);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, (InpColorMode == USDX_COLOR_SINGLE) ? InpColorSingle : InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorBull);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorBear);

   IndicatorSetInteger(INDICATOR_DIGITS, 3);

// 4. Reference Baseline (100.0 for Base-100 Index, 0.0 for Cumulative %)
   IndicatorSetInteger(INDICATOR_LEVELS, 1);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, (InpCalcMode == USDX_MODE_INDEX_100) ? 100.0 : 0.0);
   IndicatorSetInteger(INDICATOR_LEVELCOLOR, 0, clrDarkGray);
   IndicatorSetInteger(INDICATOR_LEVELSTYLE, 0, STYLE_DOT);
   IndicatorSetInteger(INDICATOR_LEVELWIDTH, 0, 1);

// 5. Initialize Core 7-Pair USD Index Calculator
   string s0 = InpSymbolPrefix + InpSymEURUSD + InpSymbolSuffix;
   string s1 = InpSymbolPrefix + InpSymGBPUSD + InpSymbolSuffix;
   string s2 = InpSymbolPrefix + InpSymAUDUSD + InpSymbolSuffix;
   string s3 = InpSymbolPrefix + InpSymNZDUSD + InpSymbolSuffix;
   string s4 = InpSymbolPrefix + InpSymUSDJPY + InpSymbolSuffix;
   string s5 = InpSymbolPrefix + InpSymUSDCHF + InpSymbolSuffix;
   string s6 = InpSymbolPrefix + InpSymUSDCAD + InpSymbolSuffix;

   if(!g_calculator.Init(s0, s1, s2, s3, s4, s5, s6, InpCalcMode, InpColorMode, InpMaxBars))
     {
      Print("Critical Error: Failed to initialize Equal-Weighted USD Index Calculator.");
      return INIT_PARAMETERS_INCORRECT;
     }

   string mode_str = (InpCalcMode == USDX_MODE_INDEX_100) ? "100" : "%";
   string tf_str   = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("EW USD Index (%s)%s", mode_str, tf_str);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "USD Index");

// 6. Background Basket Synchronization Daemon (Handles initial multi-symbol server download)
   EventSetTimer(1);

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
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
   int required_bars = 50;
   if(rates_total < required_bars)
      return 0;

// Enforce chronological indexing (0 = oldest bar)
   ArraySetAsSeries(time, false);

// Verify all 7 basket symbols are synchronized for the target timeframe
   if(!EnsureBasketDataReady(g_calc_timeframe, required_bars))
     {
      g_data_synced = false;
      return 0;
     }
   g_data_synced = true;

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      if(!g_calculator.Calculate(g_calc_timeframe, rates_total, prev_calculated, time,
                                 BufferIndex, BufferIndexColor))
         return 0;

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic HTF basket sync & sweep
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars)
        {
         g_data_ready = false;
         return 0;
        }

      g_htf_count = MathMin(htf_bars, InpMaxBars);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,    g_htf_count, 2048);
         ArrayResize(h_res_idx, g_htf_count, 2048);
         ArrayResize(h_res_col, g_htf_count, 2048);

         ArraySetAsSeries(h_time,    false);
         ArraySetAsSeries(h_res_idx, false);
         ArraySetAsSeries(h_res_col, false);
        }

      if(CopyTime(_Symbol, g_calc_timeframe, 0, g_htf_count, h_time) != g_htf_count)
        {
         g_data_ready = false;
         return 0;
        }

      if(!g_calculator.Calculate(g_calc_timeframe, g_htf_count, 0, h_time,
                                 h_res_idx, h_res_col))
        {
         g_data_ready = false;
         return 0;
        }
      g_data_ready = true;

      // TWO-POINTER CHRONOLOGICAL SWEEP (Zero API calls!)
      int htf_ptr = 0;
      datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferIndex[i]      = EMPTY_VALUE;
            BufferIndexColor[i] = 0.0;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferIndex[i]      = h_res_idx[htf_ptr];
         BufferIndexColor[i] = h_res_col[htf_ptr];
        }

      return rates_total;
     }

   if(!g_data_ready)
      return 0;

// B) LIVE TICK FAST-PATH: Update strictly forming HTF candle in RAM (O(1))
   int live_idx = g_htf_count - 1;
   if(live_idx >= required_bars)
     {
      if(g_calculator.Calculate(g_calc_timeframe, g_htf_count, g_htf_count, h_time,
                                h_res_idx, h_res_col))
        {
         // Binary Search for forming bar block start
         int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
         if(first_bar_of_forming_htf < 0)
            first_bar_of_forming_htf = 0;
         if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
            first_bar_of_forming_htf++;

         int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
         if(start > first_bar_of_forming_htf)
            start = first_bar_of_forming_htf;

         double val_idx = h_res_idx[live_idx];
         double val_col = h_res_col[live_idx];

         for(int i = start; i < rates_total; i++)
           {
            BufferIndex[i]      = val_idx;
            BufferIndexColor[i] = val_col;
           }
        }
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Multi-Symbol Synchronization Daemon)      |
//+------------------------------------------------------------------+
void OnTimer()
  {
   if(!g_data_synced)
     {
      int required_bars = 60;
      if(EnsureBasketDataReady(g_calc_timeframe, required_bars))
        {
         g_data_synced = true;
         ChartRedraw(0);
        }
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
