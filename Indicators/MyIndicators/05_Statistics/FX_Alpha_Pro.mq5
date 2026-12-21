//+------------------------------------------------------------------+
//|                                                 FX_Alpha_Pro.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.00" // Dual Benchmark Source: Custom/Synthetic Symbol (e.g. USD_EW5) or Built-In EW7
#property description "FX-Specific Rolling Alpha Oscillator against Synthetic/Custom USD Benchmark or Built-In EW7."
#property description "Supports Cum%, bps/bar, and Residual t-Stat scales with Chart/USD perspectives & MTF Fast-Path."

#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- Plot 0: Rolling FX Alpha (5-Zone Colored Line / Histogram) ---
#property indicator_label1  "FX Alpha"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDarkGray, clrMediumSeaGreen, clrDodgerBlue, clrCoral, clrCrimson
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Included Engines & Core Tools ---
#include <MyIncludes\FX_Alpha_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Visual Plot Style Enum
#ifndef ENUM_ALPHA_PLOT_STYLE_DEFINED
#define ENUM_ALPHA_PLOT_STYLE_DEFINED
enum ENUM_ALPHA_PLOT_STYLE
  {
   ALPHA_PLOT_LINE,       // Colored Line
   ALPHA_PLOT_HISTOGRAM   // Colored Histogram (Zero-Centered)
  };
#endif

//--- Input Parameters ---
input group "=== Timeframe & History Settings ==="
input ENUM_TIMEFRAMES       InpTimeframe       = PERIOD_CURRENT;        // Calculation Timeframe (Current or HTF)
input int                   InpMaxBars         = 3000;                  // Maximum Calculation Bars

input group "=== FX Alpha & Benchmark Settings ==="
input int                   InpAlphaPeriod     = 20;                    // Rolling Regression Window (Min: 4)
input ENUM_ALPHA_DIR_MODE   InpDirMode         = ALPHA_DIR_CHART;       // Direction Perspective (Chart / Non-USD vs USD)
input ENUM_ALPHA_SCALE_MODE InpScaleMode       = ALPHA_SCALE_CUM_PCT;   // Output Scale (Cum% / bps per bar / t-Stat IR)
input ENUM_FX_BENCH_SOURCE  InpBenchSource     = FX_BENCH_CUSTOM_SYMBOL;// Benchmark Source (Custom Symbol / EW7 Basket)
input string                InpBenchmarkSymbol = "USD_EW5";             // Custom/Synthetic Benchmark Symbol Name

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
input group "=== Built-In EW7 Basket Symbols (Only if EW7_INTERNAL) ==="
input string                InpSymbolPrefix    = "";                    // Broker Symbol Prefix (e.g. "FX:")
input string                InpSymbolSuffix    = "";                    // Broker Symbol Suffix (e.g. ".m", ".raw")
input string                InpSymEURUSD       = "EURUSD";              // EUR/USD Base Name
input string                InpSymGBPUSD       = "GBPUSD";              // GBP/USD Base Name
input string                InpSymAUDUSD       = "AUDUSD";              // AUD/USD Base Name
input string                InpSymNZDUSD       = "NZDUSD";              // NZD/USD Base Name
input string                InpSymUSDJPY       = "USDJPY";              // USD/JPY Base Name
input string                InpSymUSDCHF       = "USDCHF";              // USD/CHF Base Name
input string                InpSymUSDCAD       = "USDCAD";              // USD/CAD Base Name

input group "=== Visual Settings - Alpha Curve ==="
input ENUM_ALPHA_PLOT_STYLE InpPlotStyle       = ALPHA_PLOT_HISTOGRAM;  // Plot Type (Line / Zero-Centered Histogram)
input ENUM_ALPHA_COLOR_MODE InpColorMode       = ALPHA_COLOR_REGIME;    // Color Logic (5-Zone / Sign / Single)
input double                InpHighAlphaLvl    = 0.25;                  // Strong Alpha Threshold (e.g., 0.25% or 2.0 tStat)
input double                InpLowAlphaLvl     = 0.05;                  // Noise Dead-Zone Threshold (e.g., 0.05% or 0.5 tStat)
input ENUM_LINE_STYLE       InpLineStyle       = STYLE_SOLID;           // Line Style (Line Mode)
input int                   InpLineWidth       = 2;                     // Line / Histogram Width
input color                 InpColorSingle     = clrDodgerBlue;         // Single-Color Mode Color
input color                 InpColorNeutral    = clrDarkGray;           // Zone Color: Equilibrium / Noise
input color                 InpColorPosNorm    = clrMediumSeaGreen;     // Zone Color: Positive Normal Alpha
input color                 InpColorPosHigh    = clrDodgerBlue;         // Zone Color: Strong Positive Alpha
input color                 InpColorNegNorm    = clrCoral;              // Zone Color: Negative Normal Alpha
input color                 InpColorNegHigh    = clrCrimson;            // Zone Color: Strong Negative Alpha

input group "=== Reference Level Lines ==="
input bool                  InpShowRefLevels   = true;                  // Display +High, 0.0, -High Reference Levels
input color                 InpLevelColor      = clrDarkGray;           // Reference Levels Color
input ENUM_LINE_STYLE       InpLevelStyle      = STYLE_DOT;             // Reference Levels Style

//--- Indicator Output Buffers ---
double BufferAlpha[];
double BufferAlphaColor[];

//--- Internal HTF Data Caches (Chronological Arrays) ---
double   h_close[];
double   h_res_alpha[], h_res_col[];
datetime h_time[];

//--- Static Global Engine Instance (Zero Heap Allocation) ---
CFXAlphaCalculator g_calculator;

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
   if(InpAlphaPeriod < 4 || InpLowAlphaLvl < 0.0 || InpHighAlphaLvl <= InpLowAlphaLvl)
     {
      Print("Critical Error: Invalid Alpha period or thresholds (require Period >= 4 and 0.0 <= Low < High).");
      return INIT_PARAMETERS_INCORRECT;
     }

// 3. Bind Output Buffers (Invariant 2-Buffer Layout across Line & Histogram)
   SetIndexBuffer(0, BufferAlpha,      INDICATOR_DATA);
   SetIndexBuffer(1, BufferAlphaColor, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(BufferAlpha,      false);
   ArraySetAsSeries(BufferAlphaColor, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 4. Dynamic Visual Styling
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, (InpPlotStyle == ALPHA_PLOT_HISTOGRAM) ? DRAW_COLOR_HISTOGRAM : DRAW_COLOR_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_COLOR_INDEXES, 5);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, (InpColorMode == ALPHA_COLOR_SINGLE) ? InpColorSingle : InpColorNeutral);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorPosNorm);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 2, InpColorPosHigh);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 3, InpColorNegNorm);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 4, InpColorNegHigh);

   int draw_begin = g_is_mtf_mode ? 0 : (InpAlphaPeriod + 1);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, draw_begin);
   IndicatorSetInteger(INDICATOR_DIGITS, (InpScaleMode == ALPHA_SCALE_TSTAT_IR) ? 2 : 3);

// 5. Reference Levels (+High, 0.0, -High) Managed Cleanly in OnInit
   if(InpShowRefLevels)
     {
      bool show_zero_line = (InpPlotStyle == ALPHA_PLOT_LINE);
      if(show_zero_line)
        {
         IndicatorSetInteger(INDICATOR_LEVELS, 3);
         double ref_vals[3];
         ref_vals[0] = InpHighAlphaLvl;
         ref_vals[1] = 0.0;
         ref_vals[2] = -InpHighAlphaLvl;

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
         IndicatorSetInteger(INDICATOR_LEVELS, 2);
         IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, InpHighAlphaLvl);
         IndicatorSetInteger(INDICATOR_LEVELCOLOR, 0, InpLevelColor);
         IndicatorSetInteger(INDICATOR_LEVELSTYLE, 0, InpLevelStyle);
         IndicatorSetInteger(INDICATOR_LEVELWIDTH, 0, 1);

         IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, -InpHighAlphaLvl);
         IndicatorSetInteger(INDICATOR_LEVELCOLOR, 1, InpLevelColor);
         IndicatorSetInteger(INDICATOR_LEVELSTYLE, 1, InpLevelStyle);
         IndicatorSetInteger(INDICATOR_LEVELWIDTH, 1, 1);
        }
     }
   else
     {
      IndicatorSetInteger(INDICATOR_LEVELS, 0);
     }

// 6. Initialize Specialized FX Alpha Calculator (Custom Symbol or Built-In EW7)
   bool init_ok = false;
   if(InpBenchSource == FX_BENCH_CUSTOM_SYMBOL)
     {
      string clean_bench = InpBenchmarkSymbol;
      StringTrimLeft(clean_bench);
      StringTrimRight(clean_bench);

      init_ok = g_calculator.Init(_Symbol, clean_bench,
                                  InpAlphaPeriod, InpDirMode, InpScaleMode, InpColorMode,
                                  InpHighAlphaLvl, InpLowAlphaLvl, InpMaxBars);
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
                                  InpAlphaPeriod, InpDirMode, InpScaleMode, InpColorMode,
                                  InpHighAlphaLvl, InpLowAlphaLvl, InpMaxBars);
     }

   if(!init_ok)
     {
      Print("Critical Error: Failed to initialize FX Alpha Calculator.");
      return INIT_PARAMETERS_INCORRECT;
     }

   string dir_str   = (InpDirMode == ALPHA_DIR_CHART) ? "Chart" : "vsUSD";
   string scale_str = (InpScaleMode == ALPHA_SCALE_CUM_PCT) ? "Cum%" :
                      ((InpScaleMode == ALPHA_SCALE_BPS_BAR) ? "bps" : "tStat");
   string bench_str = g_calculator.GetBenchmarkSymbol();
   string tf_str    = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";

   string short_name = StringFormat("FX Alpha(%d | %s | %s %s)%s",
                                    InpAlphaPeriod, bench_str, dir_str, scale_str, tf_str);

   IndicatorSetString(INDICATOR_SHORTNAME, short_name);
   PlotIndexSetString(0, PLOT_LABEL, "FX Alpha");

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
   int required_bars = MathMax(InpAlphaPeriod + 15, 50);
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
                                 BufferAlpha, BufferAlphaColor))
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
         ArrayResize(h_time,      g_htf_count, 2048);
         ArrayResize(h_close,     g_htf_count, 2048);
         ArrayResize(h_res_alpha, g_htf_count, 2048);
         ArrayResize(h_res_col,   g_htf_count, 2048);

         ArraySetAsSeries(h_time,      false);
         ArraySetAsSeries(h_close,     false);
         ArraySetAsSeries(h_res_alpha, false);
         ArraySetAsSeries(h_res_col,   false);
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
                                 h_res_alpha, h_res_col))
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
            BufferAlpha[i]      = EMPTY_VALUE;
            BufferAlphaColor[i] = 0.0;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferAlpha[i]      = h_res_alpha[htf_ptr];
         BufferAlphaColor[i] = h_res_col[htf_ptr];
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
                                   h_res_alpha, h_res_col))
           {
            int first_bar_of_forming_htf = ArrayBsearch(time, htf_time_current);
            if(first_bar_of_forming_htf < 0)
               first_bar_of_forming_htf = 0;
            if(time[first_bar_of_forming_htf] < htf_time_current && first_bar_of_forming_htf < rates_total - 1)
               first_bar_of_forming_htf++;

            int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
            if(start > first_bar_of_forming_htf)
               start = first_bar_of_forming_htf;

            double val_alpha = h_res_alpha[live_idx];
            double val_col   = h_res_col[live_idx];

            for(int i = start; i < rates_total; i++)
              {
               BufferAlpha[i]      = val_alpha;
               BufferAlphaColor[i] = val_col;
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
      int required_bars = MathMax(InpAlphaPeriod + 20, 60);
      if(EnsureAllDataReady(g_calc_timeframe, required_bars))
        {
         g_data_synced = true;
         ChartRedraw(0);
        }
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
