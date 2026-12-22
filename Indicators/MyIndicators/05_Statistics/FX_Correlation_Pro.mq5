//+------------------------------------------------------------------+
//|                                           FX_Correlation_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.00" // Dual Benchmark Source: Custom/Synthetic Symbol (e.g. USD_EW5) or Built-In EW7
#property description "FX-Specific Rolling Pearson Correlation against Synthetic/Custom USD Benchmark or Built-In EW7."
#property description "Features Auto USD Base/Quote Orientation Alignment, Chan O(1) Live-Tick Math & MTF Fast-Path."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- Plot 0: Rolling FX Correlation (5-Zone Colored Line) ---
#property indicator_label1  "FX Corr"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDarkGray, clrMediumSeaGreen, clrDodgerBlue, clrCoral, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\FX_Correlation_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Input Parameters ---
input group "=== Timeframe & History Settings ==="
input ENUM_TIMEFRAMES         InpTimeframe       = PERIOD_CURRENT;        // Calculation Timeframe (Current or HTF)
input int                     InpMaxBars         = 3000;                  // Maximum Calculation Bars

input group "=== FX Correlation & Benchmark Settings ==="
input int                     InpCorrPeriod      = 20;                    // Rolling Correlation Window (Min: 3)
input ENUM_FX_CORR_DATA_MODE  InpDataMode        = FX_CORR_LOG_RETURNS;   // Series Mode (Log-Returns vs Raw Prices)
input ENUM_FX_ORIENT_MODE     InpOrientMode      = FX_ORIENT_ALIGNED;     // Pair Orientation (Auto-Aligned / Raw Chart)
input ENUM_FX_BENCH_SOURCE    InpBenchSource     = FX_BENCH_CUSTOM_SYMBOL;// Benchmark Source (Custom Symbol / EW7 Basket)
input string                  InpBenchmarkSymbol = "USD_EW5";             // Custom/Synthetic Benchmark Symbol Name

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Built-In EW7 Basket Symbols (Only if EW7_INTERNAL) ==="
input string                  InpSymbolPrefix    = "";                    // Broker Symbol Prefix (e.g. "FX:")
input string                  InpSymbolSuffix    = "";                    // Broker Symbol Suffix (e.g. ".m", ".raw")
input string                  InpSymEURUSD       = "EURUSD";              // EUR/USD Base Name
input string                  InpSymGBPUSD       = "GBPUSD";              // GBP/USD Base Name
input string                  InpSymAUDUSD       = "AUDUSD";              // AUD/USD Base Name
input string                  InpSymNZDUSD       = "NZDUSD";              // NZD/USD Base Name
input string                  InpSymUSDJPY       = "USDJPY";              // USD/JPY Base Name
input string                  InpSymUSDCHF       = "USDCHF";              // USD/CHF Base Name
input string                  InpSymUSDCAD       = "USDCAD";              // USD/CAD Base Name

input group "=== Visual Settings - Correlation Curve ==="
input bool                    InpFixScale        = true;                  // Lock Window Scale to [-1.05 .. +1.05]
input ENUM_FX_CORR_COLOR_MODE InpColorMode       = FX_CORR_COLOR_REGIME;  // Color Logic (5-Zone / Sign / Single)
input double                  InpStrongLevel     = 0.70;                  // Strong Correlation Threshold (0.10 .. 1.00)
input double                  InpWeakLevel       = 0.30;                  // Uncorrelated Dead-Zone Threshold (0.00 .. Strong)
input ENUM_LINE_STYLE         InpLineStyle       = STYLE_SOLID;           // Line Style
input int                     InpLineWidth       = 2;                     // Line Width
input color                   InpColorSingle     = clrDodgerBlue;         // Single-Color Mode Color
input color                   InpColorNeutral    = clrDarkGray;           // Zone Color: Uncorrelated (-Weak .. +Weak)
input color                   InpColorPosNorm    = clrMediumSeaGreen;     // Zone Color: Positive Moderate
input color                   InpColorPosStrong  = clrDodgerBlue;         // Zone Color: Positive Strong (>= +Strong)
input color                   InpColorNegNorm    = clrCoral;              // Zone Color: Negative Moderate
input color                   InpColorNegStrong  = clrCrimson;            // Zone Color: Negative Strong (<= -Strong)

input group "=== Reference Level Lines ==="
input bool                    InpShowRefLevels   = true;                  // Display +Strong, 0.0, -Strong Level Lines
input color                   InpLevelColor      = clrDarkGray;           // Reference Levels Color
input ENUM_LINE_STYLE         InpLevelStyle      = STYLE_DOT;             // Reference Levels Style

//--- Indicator Output Buffers ---
double BufferCorr[];
double BufferCorrColor[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_close[];
double   h_res_corr[], h_res_col[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation) ---
CFXCorrelationCalculator g_calculator;

bool            g_is_mtf_mode   = false;
ENUM_TIMEFRAMES g_calc_timeframe;
bool            g_data_ready    = false;
bool            g_data_synced   = false;
int             g_htf_count     = 0;
datetime        g_last_htf_time = 0;

//+------------------------------------------------------------------+
//| Helper: Check Data Readiness for Active Benchmark & Target       |
//+------------------------------------------------------------------+
bool EnsureAllDataReady(const ENUM_TIMEFRAMES tf, const int required_bars)
  {
   if(g_is_mtf_mode && !CDataSync::EnsureHTFDataReady(_Symbol, tf, required_bars))
      return false;

   return g_calculator.EnsureDataReady(tf, required_bars);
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

// 2. Validate Thresholds
   if(InpCorrPeriod < 3 || InpWeakLevel < 0.0 || InpStrongLevel < 0.10 || InpStrongLevel > 1.0 || InpWeakLevel > InpStrongLevel)
     {
      Print("Critical Error: Invalid Correlation period or thresholds (require Period >= 3 and 0.0 <= Weak <= Strong <= 1.0).");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers
   SetIndexBuffer(0, BufferCorr,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferCorrColor, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(BufferCorr,      false);
   ArraySetAsSeries(BufferCorrColor, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Dynamic Visual Styling & Fixed Bounds
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 5);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, (InpColorMode == FX_CORR_COLOR_SINGLE) ? InpColorSingle : InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorPosNorm);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorPosStrong);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 3, InpColorNegNorm);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 4, InpColorNegStrong);

   int draw_begin = g_is_mtf_mode ? 0 : (InpCorrPeriod + 1);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, draw_begin);
   IndicatorSetInteger(INDICATOR_DIGITS, 3);

   if(InpFixScale)
     {
      IndicatorSetDouble(INDICATOR_MINIMUM, -1.05);
      IndicatorSetDouble(INDICATOR_MAXIMUM,  1.05);
     }

// 5. Reference Levels (+Strong, 0.0, -Strong) Managed Cleanly in OnInit
   if(InpShowRefLevels)
     {
      IndicatorSetInteger(INDICATOR_LEVELS, 3);
      double ref_vals[3];
      ref_vals[0] = InpStrongLevel;
      ref_vals[1] = 0.0;
      ref_vals[2] = -InpStrongLevel;

      for(int i = 0; i < 3; i++)
        {
         IndicatorSetDouble(INDICATOR_LEVELVALUE, i, ref_vals[i]);
         IndicatorSetInteger(INDICATOR_LEVELCOLOR, i, InpLevelColor);
         IndicatorSetInteger(INDICATOR_LEVELSTYLE, i, InpLevelStyle);
         IndicatorSetInteger(INDICATOR_LEVELWIDTH, i, 1);
        }
     }
   else
     {
      IndicatorSetInteger(INDICATOR_LEVELS, 0);
     }

// 6. Initialize Specialized FX Correlation Calculator (Custom Symbol or Built-In EW7)
   bool init_ok = false;
   if(InpBenchSource == FX_BENCH_CUSTOM_SYMBOL)
     {
      string clean_bench = InpBenchmarkSymbol;
      StringTrimLeft(clean_bench);
      StringTrimRight(clean_bench);

      init_ok = g_calculator.Init(_Symbol, clean_bench,
                                  InpCorrPeriod, InpDataMode, InpOrientMode, InpColorMode,
                                  InpStrongLevel, InpWeakLevel, InpMaxBars);
     }
   else
     {
      string s0 = InpSymbolPrefix + InpSymEURUSD + InpSymbolSuffix;
      string s1 = InpSymbolPrefix + InpSymGBPUSD + InpSymbolSuffix;
      string s2 = InpSymbolPrefix + InpSymAUDUSD + InpSymbolSuffix;
      string s3 = InpSymbolPrefix + InpSymNZDUSD + InpSymbolSuffix;
      string s4 = InpSymbolPrefix + InpSymUSDJPY + InpSymbolSuffix;
      string s5 = InpSymbolPrefix + InpSymUSDCHF + InpSymbolSuffix;
      string s6 = InpSymbolPrefix + InpSymUSDCAD + InpSymbolSuffix;

      init_ok = g_calculator.Init(_Symbol, s0, s1, s2, s3, s4, s5, s6,
                                  InpCorrPeriod, InpDataMode, InpOrientMode, InpColorMode,
                                  InpStrongLevel, InpWeakLevel, InpMaxBars);
     }

   if(!init_ok)
     {
      Print("Critical Error: Failed to initialize FX Correlation Calculator.");
      return INIT_PARAMETERS_INCORRECT;
     }

   string orient_str = (InpOrientMode == FX_ORIENT_ALIGNED) ? "Aligned" : "Raw";
   string data_str   = (InpDataMode == FX_CORR_LOG_RETURNS) ? "Ret" : "Price";
   string bench_str  = g_calculator.GetBenchmarkSymbol();
   string tf_str     = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("FX Corr(%d | %s | %s %s)%s", InpCorrPeriod, bench_str, orient_str, data_str, tf_str);
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "FX Corr");

// 7. Background Multi-Symbol Synchronization Daemon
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
   int required_bars = MathMax(InpCorrPeriod + 15, 50);
   if(rates_total < required_bars)
      return 0;

   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(close, false);

   if(!EnsureAllDataReady(g_calc_timeframe, required_bars))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }
   g_data_synced = true;

//===================================================================
// MODE 1: Direct Current Timeframe Calculation (Zero-Lag O(1))
//===================================================================
   if(!g_is_mtf_mode)
     {
      if(!g_calculator.Calculate(g_calc_timeframe, rates_total, prev_calculated, time, close,
                                 BufferCorr, BufferCorrColor))
         return (prev_calculated > 0) ? prev_calculated : 0;

      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Engine (High-Performance Fast-Path)
//===================================================================
   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   bool htf_updated = (htf_time_current != g_last_htf_time);

// A) HTF Bar Closure / Startup: Perform atomic HTF sync & sweep
   if(htf_updated || prev_calculated == 0)
     {
      g_last_htf_time = htf_time_current;

      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < required_bars)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      g_htf_count = MathMin(htf_bars, InpMaxBars);

      if(ArraySize(h_time) != g_htf_count)
        {
         ArrayResize(h_time,     g_htf_count, 2048);
         ArrayResize(h_close,    g_htf_count, 2048);
         ArrayResize(h_res_corr, g_htf_count, 2048);
         ArrayResize(h_res_col,  g_htf_count, 2048);

         ArraySetAsSeries(h_time,     false);
         ArraySetAsSeries(h_close,    false);
         ArraySetAsSeries(h_res_corr, false);
         ArraySetAsSeries(h_res_col,  false);
        }

      MqlRates htf_bulk[];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, g_htf_count, htf_bulk) != g_htf_count)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      for(int i = 0; i < g_htf_count; i++)
        {
         h_time[i]  = htf_bulk[i].time;
         h_close[i] = htf_bulk[i].close;
        }

      if(!g_calculator.Calculate(g_calc_timeframe, g_htf_count, 0, h_time, h_close,
                                 h_res_corr, h_res_col))
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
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
            BufferCorr[i]      = EMPTY_VALUE;
            BufferCorrColor[i] = 0.0;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferCorr[i]      = h_res_corr[htf_ptr];
         BufferCorrColor[i] = h_res_col[htf_ptr];
        }

      return rates_total;
     }

   if(!g_data_ready)
      return (prev_calculated > 0) ? prev_calculated : 0;

// B) LIVE TICK FAST-PATH: Update strictly forming HTF candle in RAM (O(1))
   int live_idx = g_htf_count - 1;
   if(live_idx >= required_bars)
     {
      MqlRates htf_rate[1];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate) == 1)
        {
         h_time[live_idx]  = htf_rate[0].time;
         h_close[live_idx] = htf_rate[0].close;

         if(g_calculator.Calculate(g_calc_timeframe, g_htf_count, g_htf_count, h_time, h_close,
                                   h_res_corr, h_res_col))
           {
            int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
            if(first_bar_of_forming_htf < 0)
               first_bar_of_forming_htf = 0;
            if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
               first_bar_of_forming_htf++;

            int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
            if(start > first_bar_of_forming_htf)
               start = first_bar_of_forming_htf;

            double val_corr = h_res_corr[live_idx];
            double val_col  = h_res_col[live_idx];

            for(int i = start; i < rates_total; i++)
              {
               BufferCorr[i]      = val_corr;
               BufferCorrColor[i] = val_col;
              }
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
      int required_bars = MathMax(InpCorrPeriod + 20, 60);
      if(EnsureAllDataReady(g_calc_timeframe, required_bars))
        {
         g_data_synced = true;
         ChartRedraw(0);
        }
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
