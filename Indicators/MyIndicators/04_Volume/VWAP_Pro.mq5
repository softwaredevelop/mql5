//+------------------------------------------------------------------+
//|                                                    VWAP_Pro.mq5  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.40" // Apex Edition: Atomic CopyRates, O(N+M) Two-Pointer MTF, zero-heap
#property description "Volume Weighted Average Price (VWAP) with unified Native & MTF support."
#property description "Features odd/even gapped lines, custom session hours, and Heikin Ashi pricing."

#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

//--- Plot 1: VWAP Line (Odd Periods)
#property indicator_label1  "VWAP"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrOrange
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- Plot 2: VWAP Line (Even Periods)
#property indicator_label2  ""
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

//--- Included Engines & Core Tools
#include <MyIncludes\VWAP_Calculator.mqh>
#include <MyIncludes\DataSync_Tools.mqh>

//--- Named Constants ---
#define VWAP_PRO_MIN_HTF_BARS      10
#define VWAP_PRO_MAX_HTF_BARS      3000
#define VWAP_PRO_RESERVE_CAPACITY  2048

//--- Enum for selecting the candle source ---
#ifndef ENUM_CANDLE_SOURCE_DEFINED
#define ENUM_CANDLE_SOURCE_DEFINED
enum ENUM_CANDLE_SOURCE
  {
   CANDLE_STANDARD,      // Use standard OHLC data
   CANDLE_HEIKIN_ASHI    // Use Heikin Ashi smoothed data
  };
#endif

//--- Input Parameters (order/types preserved for full template & iCustom compatibility) ---
input group "=== Timeframe Settings ==="
input ENUM_TIMEFRAMES           InpTimeframe            = PERIOD_CURRENT;    // Calculation Timeframe (Current or HTF)

input group "=== Period Settings ==="
input ENUM_VWAP_PERIOD          InpResetPeriod          = PERIOD_SESSION;    // Reset Period
input int                       InpSessionTimezoneShift = 0;                 // Timezone shift in hours vs Broker Time
input string                    InpCustomSessionStart   = "09:30";           // Start time (HH:MM) for Custom Session
input string                    InpCustomSessionEnd     = "16:00";           // End time (HH:MM) for Custom Session

input group "=== Calculation Settings ==="
input ENUM_APPLIED_VOLUME       InpVolumeType           = VOLUME_TICK;       // Volume Type
input ENUM_CANDLE_SOURCE        InpCandleSource         = CANDLE_STANDARD;   // Candle Source

input group "=== Visual Settings ==="
input color                     InpColorVWAP            = clrOrange;         // Line Color
input ENUM_LINE_STYLE           InpStyleVWAP            = STYLE_SOLID;       // Line Style
input int                       InpWidthVWAP            = 2;                 // Line Width

//--- Indicator Buffers ---
double    BufferVWAP_Odd[];
double    BufferVWAP_Even[];

//--- Internal HTF Data Caches (Chronological Arrays, instance-scoped) ---
MqlRates  h_rates[];
double    h_open[], h_high[], h_low[], h_close[];
long      h_tick_vol[], h_vol[];
double    h_res_odd[], h_res_even[];
datetime  h_time[];

//--- Global Objects & State Management ---
CVWAPCalculator *g_calculator          = NULL;

bool            g_is_mtf_mode          = false;
ENUM_TIMEFRAMES g_calc_timeframe       = PERIOD_CURRENT;
bool            g_data_ready           = false;
bool            g_data_synced          = false;
bool            g_use_real_vol         = false;
int             g_htf_count            = 0;
datetime        g_last_htf_time        = 0;
string          g_indicator_shortname  = "";

//+------------------------------------------------------------------+
//| Helper: Ensure HTF cache arrays hold required size with reserve  |
//+------------------------------------------------------------------+
void EnsureHTFCacheCapacity(const int count)
  {
   if(ArraySize(h_time) != count)
     {
      ArrayResize(h_time,     count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_open,     count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_high,     count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_low,      count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_close,    count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_tick_vol, count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_vol,      count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_res_odd,  count, VWAP_PRO_RESERVE_CAPACITY);
      ArrayResize(h_res_even, count, VWAP_PRO_RESERVE_CAPACITY);

      ArraySetAsSeries(h_time,     false);
      ArraySetAsSeries(h_open,     false);
      ArraySetAsSeries(h_high,     false);
      ArraySetAsSeries(h_low,      false);
      ArraySetAsSeries(h_close,    false);
      ArraySetAsSeries(h_tick_vol, false);
      ArraySetAsSeries(h_vol,      false);
      ArraySetAsSeries(h_res_odd,  false);
      ArraySetAsSeries(h_res_even, false);
     }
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

// 1. Validate Inputs & Resolve Timeframe
   if(InpSessionTimezoneShift < -24 || InpSessionTimezoneShift > 24)
     {
      PrintFormat("Critical Error: Timezone shift (%d) must be within [-24..24].", InpSessionTimezoneShift);
      return INIT_PARAMETERS_INCORRECT;
     }

   if(InpWidthVWAP < 1 || InpWidthVWAP > 5)
     {
      PrintFormat("Critical Error: Line width (%d) must be within [1..5].", InpWidthVWAP);
      return INIT_PARAMETERS_INCORRECT;
     }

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

   const bool broker_has_real_vol = ((long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) > 0);
   g_use_real_vol = (InpVolumeType == VOLUME_REAL && broker_has_real_vol);

// 2. Bind Buffers (chronological ordering enforced)
   SetIndexBuffer(0, BufferVWAP_Odd,  INDICATOR_DATA);
   SetIndexBuffer(1, BufferVWAP_Even, INDICATOR_DATA);

   ArraySetAsSeries(BufferVWAP_Odd,  false);
   ArraySetAsSeries(BufferVWAP_Even, false);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

// 3. Configure Visual Styling
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, InpColorVWAP);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpStyleVWAP);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpWidthVWAP);

   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorVWAP);
   PlotIndexSetInteger(1, PLOT_LINE_STYLE, InpStyleVWAP);
   PlotIndexSetInteger(1, PLOT_LINE_WIDTH, InpWidthVWAP);
   PlotIndexSetString(1,  PLOT_LABEL, "VWAP (Segment)");

   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, 0);
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, 0);
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

// 4. Initialize Core Calculator Engine
   if(InpCandleSource == CANDLE_HEIKIN_ASHI)
      g_calculator = new CVWAPCalculator_HA();
   else
      g_calculator = new CVWAPCalculator();

   if(CheckPointer(g_calculator) == POINTER_INVALID || g_calculator == NULL)
     {
      Print("Critical Error: Failed to allocate VWAP Calculator object.");
      return INIT_FAILED;
     }

   bool init_success = false;
   if(InpResetPeriod == PERIOD_CUSTOM_SESSION)
      init_success = g_calculator.Init(InpCustomSessionStart, InpCustomSessionEnd, InpVolumeType, true, 0, InpSessionTimezoneShift);
   else
      init_success = g_calculator.Init(InpResetPeriod, InpVolumeType, InpSessionTimezoneShift, true, 0);

   if(!init_success)
     {
      Print("Critical Error: Failed to initialize VWAP Calculator logic.");
      delete g_calculator;
      g_calculator = NULL;
      return INIT_PARAMETERS_INCORRECT;
     }

   string ha_tag = (InpCandleSource == CANDLE_HEIKIN_ASHI) ? " HA" : "";
   string tf_str = g_is_mtf_mode ? (" [" + EnumToString(g_calc_timeframe) + "]") : "";
   g_indicator_shortname = StringFormat("VWAP%s%s(%s)", ha_tag, tf_str, EnumToString(InpResetPeriod));
   IndicatorSetString(INDICATOR_SHORTNAME, g_indicator_shortname);
   PlotIndexSetString(0, PLOT_LABEL, g_indicator_shortname);

// 5. Initialize Background Synchronization Timer (Only for MTF mode)
   if(g_is_mtf_mode)
     {
      ArraySetAsSeries(h_rates, false);
      EventSetTimer(1);
     }

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Custom Indicator Deinitialization                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_is_mtf_mode)
      EventKillTimer();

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
   if(rates_total < 2 || CheckPointer(g_calculator) == POINTER_INVALID || g_calculator == NULL)
      return 0;

// Chronological alignment enforcement before any loop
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
      g_calculator.Calculate(rates_total, prev_calculated, time, open, high, low, close,
                             tick_volume, volume, BufferVWAP_Odd, BufferVWAP_Even);
      return rates_total;
     }

//===================================================================
// MODE 2: Multi-Timeframe Fast-Path Engine
//===================================================================
   if(!CDataSync::EnsureHTFDataReady(_Symbol, g_calc_timeframe, VWAP_PRO_MIN_HTF_BARS))
     {
      g_data_synced = false;
      return (prev_calculated > 0) ? prev_calculated : 0;
     }

   g_data_synced = true;

   datetime htf_time_current = iTime(_Symbol, g_calc_timeframe, 0);
   if(htf_time_current <= 0)
      return (prev_calculated > 0) ? prev_calculated : 0;

   const bool htf_updated = (htf_time_current != g_last_htf_time);

// A) Mode 2A: HTF Bar Closure / Cold Start — Single Atomic CopyRates + Two-Pointer Sweep
   if(htf_updated || prev_calculated == 0 || !g_data_ready)
     {
      int htf_bars = iBars(_Symbol, g_calc_timeframe);
      if(htf_bars < VWAP_PRO_MIN_HTF_BARS)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      int request_count = MathMin(htf_bars, VWAP_PRO_MAX_HTF_BARS);
      if(ArraySize(h_rates) != request_count)
        {
         ArrayResize(h_rates, request_count, VWAP_PRO_RESERVE_CAPACITY);
         ArraySetAsSeries(h_rates, false);
        }

      // Single atomic OHLCV query (guarantees aligned bars across all fields)
      int copied = CopyRates(_Symbol, g_calc_timeframe, 0, request_count, h_rates);
      if(copied < VWAP_PRO_MIN_HTF_BARS)
        {
         g_data_ready = false;
         return (prev_calculated > 0) ? prev_calculated : 0;
        }

      g_htf_count = copied;
      EnsureHTFCacheCapacity(g_htf_count);

      for(int k = 0; k < g_htf_count; k++)
        {
         h_time[k]     = h_rates[k].time;
         h_open[k]     = h_rates[k].open;
         h_high[k]     = h_rates[k].high;
         h_low[k]      = h_rates[k].low;
         h_close[k]    = h_rates[k].close;
         h_tick_vol[k] = h_rates[k].tick_volume;
         h_vol[k]      = g_use_real_vol ? h_rates[k].real_volume : h_rates[k].tick_volume;
        }

      // Compute full HTF VWAP history once on HTF bar closure
      g_calculator.Calculate(g_htf_count, 0, h_time, h_open, h_high, h_low, h_close,
                             h_tick_vol, h_vol, h_res_odd, h_res_even);

      // Commit sync markers strictly after full calculation succeeds
      g_last_htf_time = h_time[g_htf_count - 1];
      g_data_ready    = true;

      // Two-Pointer Chronological Sweep: O(N + M), zero iBarShift() calls
      int htf_ptr = 0;
      const datetime oldest_htf = h_time[0];

      for(int i = 0; i < rates_total; i++)
        {
         const datetime t = time[i];
         if(t < oldest_htf)
           {
            BufferVWAP_Odd[i]  = EMPTY_VALUE;
            BufferVWAP_Even[i] = EMPTY_VALUE;
            continue;
           }

         while(htf_ptr + 1 < g_htf_count && h_time[htf_ptr + 1] <= t)
            htf_ptr++;

         BufferVWAP_Odd[i]  = h_res_odd[htf_ptr];
         BufferVWAP_Even[i] = h_res_even[htf_ptr];
        }

      return rates_total;
     }

// B) Mode 2B: Live Tick Fast-Path — RAM Mocking + O(log N) Binary Snap
   const int live_idx = g_htf_count - 1;
   if(live_idx >= 0 && g_htf_count >= VWAP_PRO_MIN_HTF_BARS)
     {
      MqlRates htf_rate[1];
      if(CopyRates(_Symbol, g_calc_timeframe, 0, 1, htf_rate) == 1)
        {
         // Only overwrite forming slot when timestamp matches cached HTF bar
         if(htf_rate[0].time == h_time[live_idx])
           {
            h_open[live_idx]     = htf_rate[0].open;
            h_high[live_idx]     = htf_rate[0].high;
            h_low[live_idx]      = htf_rate[0].low;
            h_close[live_idx]    = htf_rate[0].close;
            h_tick_vol[live_idx] = htf_rate[0].tick_volume;
            h_vol[live_idx]      = g_use_real_vol ? htf_rate[0].real_volume : htf_rate[0].tick_volume;

            g_calculator.Calculate(g_htf_count, g_htf_count, h_time, h_open, h_high, h_low, h_close,
                                   h_tick_vol, h_vol, h_res_odd, h_res_even);
           }
        }
     }
   else
     {
      return (prev_calculated > 0) ? prev_calculated : 0;
     }

// O(log N) binary search for start of the forming HTF block (zero iBarShift API calls)
   int first_bar_of_forming_htf = ArrayBsearch(time, g_last_htf_time);
   if(first_bar_of_forming_htf < 0)
      first_bar_of_forming_htf = 0;
   if(time[first_bar_of_forming_htf] < g_last_htf_time && first_bar_of_forming_htf < rates_total - 1)
      first_bar_of_forming_htf++;

   int start = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   if(start > first_bar_of_forming_htf)
      start = first_bar_of_forming_htf;

   const double odd_val  = h_res_odd[live_idx];
   const double even_val = h_res_even[live_idx];

   for(int i = start; i < rates_total; i++)
     {
      BufferVWAP_Odd[i]  = odd_val;
      BufferVWAP_Even[i] = even_val;
     }

   return rates_total;
  }

//+------------------------------------------------------------------+
//| OnTimer Event Handler (Data Synchronization Daemon)              |
//+------------------------------------------------------------------+
void OnTimer()
  {
   CDataSync::OnTimerUpdate(_Symbol, g_calc_timeframe, VWAP_PRO_MIN_HTF_BARS, g_data_synced);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
