//+------------------------------------------------------------------+
//|                                           Build_FX_Benchmark.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.04" // 2026 BBDXY Weights with Official 7.00% CNH Exposure Cap Enforced
#property description "Creates USD_EW5, USD_EW6, USD_EW7, or USD_BBDXY under Custom\\Benchmarks\\"
#property description "Note: BBDXY 2026 weights take effect after 2026.06.30 close; re-check annual Bloomberg rebalance each June."
#property script_show_inputs

#include <MyIncludes\SyntheticBenchmark_Engine.mqh>

//--- FX Benchmark Preset Selector
enum ENUM_FX_BENCHMARK_PRESET
  {
   FX_PRESET_USD_EW5,    // USD_EW5 (5 Portfolio FX Pairs, Equal Weight 0.20)
   FX_PRESET_USD_EW6,    // USD_EW6 (6 Majors incl. USDCAD, Equal Weight 1/6)
   FX_PRESET_USD_EW7,    // USD_EW7 (7 G8 Pairs incl. NZDUSD & USDCAD, Weight 1/7)
   FX_PRESET_USD_BBDXY   // USD_BBDXY (2026 10-Pair Proxy with 7% CNH Cap)
  };

//--- Script Inputs
input group "=== Benchmark Preset & Symbol Settings ==="
input ENUM_FX_BENCHMARK_PRESET InpPreset             = FX_PRESET_USD_EW5;    // Select FX USD Benchmark Preset
input string                   InpCustomSymbolName   = "";                   // Custom Symbol Name (Empty = Use Preset Name)
input string                   InpGroupPath          = "Benchmarks";         // Subfolder under Custom\
input color                    InpSymbolColor        = clrSteelBlue;         // Market Watch Symbol Color (clrNONE = Default)
input int                      InpDigits             = 5;                    // Price Digits

input group "=== Calculation & Base-100 Anchor Scaling ==="
input ENUM_BASKET_CALC_MODE    InpCalcMode           = BASKET_GEOMETRIC_POW; // Basket Calculation Method
input bool                     InpUseAnchorScaling   = true;                 // Normalize Index to Target Value on Anchor Date
input datetime                 InpAnchorDate         = D'2026.07.01 00:00';  // Rebalance Anchor (Effective Post-Close 2026.06.30)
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

   switch(InpPreset)
     {
      case FX_PRESET_USD_EW6:
         if(target_sym == "")
            target_sym = "USD_EW6";
         desc = "USD EW6 Synthetic Benchmark (Analysis)";
         break;
      case FX_PRESET_USD_EW7:
         if(target_sym == "")
            target_sym = "USD_EW7";
         desc = "USD EW7 G8 Synthetic Benchmark (Analysis)";
         break;
      case FX_PRESET_USD_BBDXY:
         if(target_sym == "")
            target_sym = "USD_BBDXY";
         desc = "USD BBDXY 2026 Proxy Benchmark (Analysis)";
         break;
      case FX_PRESET_USD_EW5:
      default:
         if(target_sym == "")
            target_sym = "USD_EW5";
         desc = "USD EW5 Portfolio Benchmark (Analysis)";
         break;
     }

   CSyntheticBenchmarkEngine engine;
   if(!engine.Init(target_sym, InpGroupPath, desc, InpCalcMode, SYMBOL_CALC_MODE_FOREX,
                   InpManualMultiplier, InpDigits, InpSymbolColor, "USD", ""))
     {
      Print("Critical Error: Failed to initialize SyntheticBenchmarkEngine.");
      return;
     }

   bool legs_ok = true;
   if(InpPreset == FX_PRESET_USD_EW5)
     {
      legs_ok = engine.AddLeg("EURUSD", -0.2, true)  &&
                engine.AddLeg("GBPUSD", -0.2, true)  &&
                engine.AddLeg("AUDUSD", -0.2, true)  &&
                engine.AddLeg("USDJPY",  0.2, false) &&
                engine.AddLeg("USDCHF",  0.2, false);
     }
   else
      if(InpPreset == FX_PRESET_USD_EW6)
        {
         double w = 1.0 / 6.0;
         legs_ok = engine.AddLeg("EURUSD", -w, true)  &&
                   engine.AddLeg("GBPUSD", -w, true)  &&
                   engine.AddLeg("AUDUSD", -w, true)  &&
                   engine.AddLeg("USDJPY",  w, false) &&
                   engine.AddLeg("USDCAD",  w, false) &&
                   engine.AddLeg("USDCHF",  w, false);
        }
      else
         if(InpPreset == FX_PRESET_USD_EW7)
           {
            double w = 1.0 / 7.0;
            legs_ok = engine.AddLeg("EURUSD", -w, true)  &&
                      engine.AddLeg("GBPUSD", -w, true)  &&
                      engine.AddLeg("AUDUSD", -w, true)  &&
                      engine.AddLeg("NZDUSD", -w, true)  &&
                      engine.AddLeg("USDJPY",  w, false) &&
                      engine.AddLeg("USDCAD",  w, false) &&
                      engine.AddLeg("USDCHF",  w, false);
           }
         else
           {
            // Bloomberg BBDXY 2026 Annual Rebalance (Effective after close of June 30, 2026):
            // CNH capped strictly at 7.00% per Bloomberg methodology; remaining 9 available currencies
            // (87.36% without INR 3.14% & TWD 2.50%) re-normalized to 93.00% -> sum(|w|) = 1.00000.
            // Update annually after each June rebalance.
            legs_ok = engine.AddLeg("EURUSD", -0.30883, true)  &&
                      engine.AddLeg("USDJPY",  0.13626, false) &&
                      engine.AddLeg("USDCAD",  0.11721, false) &&
                      engine.AddLeg("USDMXN",  0.10465, false) &&
                      engine.AddLeg("GBPUSD", -0.09560, true)  &&
                      engine.AddLeg("USDCNH",  0.07000, false) &&
                      engine.AddLeg("USDCHF",  0.05759, false) &&
                      engine.AddLeg("AUDUSD", -0.04652, true)  &&
                      engine.AddLeg("USDKRW",  0.03428, false) &&
                      engine.AddLeg("USDSGD",  0.02906, false);
           }

   if(!legs_ok)
     {
      PrintFormat("Critical Error: One or more component symbols missing for '%s' on this broker.", target_sym);
      return;
     }

   if(!engine.EnsureCustomSymbol("EURUSD"))
      return;

   datetime end_time = TimeCurrent();
   if(end_time <= 0)
      end_time = TimeTradeServer();

   datetime start_time = (InpHistoryDays > 0) ? (end_time - (datetime)InpHistoryDays * 86400) : D'2010.01.01 00:00:00';
   if(InpUseAnchorScaling && InpAnchorDate > 0 && InpAnchorDate < start_time)
      start_time = InpAnchorDate - 86400;

   if(!engine.SyncAndBuildHistory(start_time, end_time, InpOverwriteAll,
                                  InpUseAnchorScaling, InpAnchorDate, InpBaseTarget))
     {
      PrintFormat("Build_FX_Benchmark Error: Backfill failed for '%s'.", target_sym);
      return;
     }

   engine.SaveRecipe(InpEnableLiveService);
   engine.PushLiveTick(true);

   PrintFormat("=== Build_FX_Benchmark [%s] Complete! M1: %d | H1: %d | D1: %d (Anchor Cycle: 2026.07.01, Annual June Rebalance) ===",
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
