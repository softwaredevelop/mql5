//+------------------------------------------------------------------+
//|                                       Build_Equity_Benchmark.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.03" // Aligned Default YTD Anchor Date to 2026.01.01 (Auto-Snaps to First Market Open)
#property description "Creates MAG7_EW or EQ_EW9 under Custom\\Benchmarks\\ (Inherits Stock Trading Hours)"
#property description "Supports Geometric Rebalanced and Arithmetic Buy-and-Hold Modes + Zero-Recompile Recipes."
#property script_show_inputs

#include <MyIncludes\SyntheticBenchmark_Engine.mqh>

//--- Equity Benchmark Preset Selector
enum ENUM_EQ_BENCHMARK_PRESET
  {
   EQ_PRESET_MAG7_EW,    // MAG7_EW (AAPL, MSFT, GOOGL, AMZN, META, NVDA, TSLA)
   EQ_PRESET_EQ_EW9      // EQ_EW9 (MAG7 + JPM.NYSE, BAC.NYSE)
  };

//--- Script Inputs
input group "=== Equity Preset & Symbol Settings ==="
input ENUM_EQ_BENCHMARK_PRESET InpPreset             = EQ_PRESET_MAG7_EW;    // Select Equity Basket Preset
input string                   InpCustomSymbolName   = "";                   // Custom Symbol Name (Empty = Use Preset Name)
input string                   InpGroupPath          = "Benchmarks";         // Subfolder under Custom\
input color                    InpSymbolColor        = clrTeal;              // Market Watch Symbol Color (clrNONE = Default)
input int                      InpDigits             = 2;                    // Price Digits (2 = Index Standard)

input group "=== Calculation & Base-100 Anchor Scaling ==="
input ENUM_BASKET_CALC_MODE    InpCalcMode           = BASKET_ARITHMETIC_SUM;// Basket Method (Arithmetic = Buy & Hold)
input bool                     InpUseAnchorScaling   = true;                 // Normalize Index to Target Value on Anchor Date
input datetime                 InpAnchorDate         = D'2026.01.01 00:00';  // YTD Anchor Date (Snaps to Year's First Open Bar)
input double                   InpBaseTarget         = 100.0;                // Target Index Value at Anchor Date
input double                   InpManualMultiplier   = 1.0;                  // Multiplier (Used Only if Anchor Scaling = false)

input group "=== Historical M1 Backfill & Service ==="
input int                      InpHistoryDays        = 730;                  // M1 History Depth in Days (0 = Max Broker History)
input bool                     InpOverwriteAll       = true;                 // Delete & Rebuild Existing M1 History
input bool                     InpEnableLiveService  = true;                 // Register for Benchmarks_LiveService

input group "=== Post-Build Action ==="
input bool                     InpOpenChart          = true;                 // Open Chart Automatically After Build

//+------------------------------------------------------------------+
//| Script Program Start Function                                    |
//+------------------------------------------------------------------+
void OnStart()
  {
   string target_sym = InpCustomSymbolName;
   StringTrimLeft(target_sym);
   StringTrimRight(target_sym);

   string desc = "";
   if(InpPreset == EQ_PRESET_MAG7_EW)
     {
      if(target_sym == "")
         target_sym = "MAG7_EW";
      desc = "MAG7 Equal-Weight Benchmark (Analysis)";
     }
   else
     {
      if(target_sym == "")
         target_sym = "EQ_EW9";
      desc = "EQ EW9 Stock Benchmark (Analysis)";
     }

   CSyntheticBenchmarkEngine engine;
   if(!engine.Init(target_sym, InpGroupPath, desc, InpCalcMode, SYMBOL_CALC_MODE_CFD,
                   InpManualMultiplier, InpDigits, InpSymbolColor, "USD", ""))
     {
      Print("Critical Error: Failed to initialize SyntheticBenchmarkEngine.");
      return;
     }

   int count = (InpPreset == EQ_PRESET_MAG7_EW) ? 7 : 9;
   double w  = 1.0 / (double)count;

   bool legs_ok = engine.AddLeg("AAPL.NAS",  w, false) &&
                  engine.AddLeg("MSFT.NAS",  w, false) &&
                  engine.AddLeg("GOOGL.NAS", w, false) &&
                  engine.AddLeg("AMZN.NAS",  w, false) &&
                  engine.AddLeg("META.NAS",  w, false) &&
                  engine.AddLeg("NVDA.NAS",  w, false) &&
                  engine.AddLeg("TSLA.NAS",  w, false);

   if(legs_ok && InpPreset == EQ_PRESET_EQ_EW9)
     {
      legs_ok = legs_ok &&
                engine.AddLeg("JPM.NYSE", w, false) &&
                engine.AddLeg("BAC.NYSE", w, false);
     }

   if(!legs_ok)
     {
      PrintFormat("Critical Error: One or more equity symbols missing for '%s' on this broker.", target_sym);
      return;
     }

// Inherit stock exchange quote/trade sessions directly from AAPL.NAS
   if(!engine.EnsureCustomSymbol("AAPL.NAS"))
      return;

   datetime end_time = TimeCurrent();
   if(end_time <= 0)
      end_time = TimeTradeServer();

   datetime start_time = (InpHistoryDays > 0) ? (end_time - (datetime)InpHistoryDays * 86400) : D'2015.01.01 00:00:00';
   if(InpUseAnchorScaling && InpAnchorDate > 0 && InpAnchorDate < start_time)
      start_time = InpAnchorDate - 86400;

   if(!engine.SyncAndBuildHistory(start_time, end_time, InpOverwriteAll,
                                  InpUseAnchorScaling, InpAnchorDate, InpBaseTarget))
     {
      PrintFormat("Build_Equity_Benchmark Error: Backfill failed for '%s'.", target_sym);
      return;
     }

   engine.SaveRecipe(InpEnableLiveService);
   engine.PushLiveTick(true);

   PrintFormat("=== Build_Equity_Benchmark [%s] Complete! M1: %d | H1: %d | D1: %d (YTD Annual Anchor) ===",
               target_sym,
               Bars(target_sym, PERIOD_M1),
               Bars(target_sym, PERIOD_H1),
               Bars(target_sym, PERIOD_D1));

   if(InpOpenChart)
     {
      long cid = ChartOpen(target_sym, PERIOD_CURRENT);
      if(cid > 0)
         ChartRedraw(cid);
     }
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
