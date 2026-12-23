//+------------------------------------------------------------------+
//|                                   SyntheticBenchmark_Engine.mqh  |
//|        Universal Multi-Leg Synthetic Basket & Custom Symbol API  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.05" // Server-Sync Tip-Check in WaitForComponentHistory (Prevents Empty Gap Artifacts)
#property description "Reusable engine for creating, backfilling, and live-streaming Custom Symbol benchmarks."

#ifndef SYNTHETIC_BENCHMARK_ENGINE_MQH
#define SYNTHETIC_BENCHMARK_ENGINE_MQH

#define SYNTH_RECIPE_DIR "SyntheticBenchmarks"

//--- Basket Calculation Mode
#ifndef ENUM_BASKET_CALC_MODE_DEFINED
#define ENUM_BASKET_CALC_MODE_DEFINED
enum ENUM_BASKET_CALC_MODE
  {
   BASKET_GEOMETRIC_POW,    // Geometric Product: K * prod(Leg ^ Weight) (Scale-Free / Rebalanced)
   BASKET_ARITHMETIC_SUM    // Arithmetic Sum: K * sum(|Weight| * Scale * Leg) (Buy & Hold at Anchor)
  };
#endif

//--- Single Component Leg Definition
struct SSyntheticLeg
  {
   string            symbol;
   double            weight;
   bool              use_ask_for_bid; // True: Basket Bid uses leg Ask (negative weight); False: uses leg Bid
   double            leg_scale;       // Normalization factor for Arithmetic mode (1.0 / AnchorPrice)
   double            point;
   int               digits;
  };

//--- Wrapper Struct Avoiding MQL5 Jagged Arrays
struct SLegRates
  {
   MqlRates          bars[];
   int               count;
  };

//+==================================================================+
//|             CLASS: CSyntheticBenchmarkEngine                     |
//+==================================================================+
class CSyntheticBenchmarkEngine
  {
private:
   string                  m_symbol;
   string                  m_clean_path;
   string                  m_description;
   string                  m_formula_str;
   string                  m_currency;
   ENUM_BASKET_CALC_MODE   m_calc_mode;
   ENUM_SYMBOL_CALC_MODE   m_trade_calc_mode;
   double                  m_base_multiplier;
   int                     m_digits;
   double                  m_point;
   color                   m_bg_color;
   datetime                m_anchor_time;
   bool                    m_live_enabled;

   SSyntheticLeg           m_legs[];
   int                     m_leg_count;

   // Live Tick State Tracking
   double                  m_last_syn_bid;
   double                  m_last_syn_ask;
   long                    m_last_time_msc;

   string            StripCustomPrefix(const string path) const;
   bool              WaitForComponentHistory(const string symbol, const datetime start_time, const datetime end_time, const uint timeout_ms = 12000) const;
   bool              IsMarketSessionActive(const datetime srv_time) const;
   double            EvaluateDirectionalLeg(const double price, const double weight) const;
   string            BuildDynamicFormulaText(void) const;

public:
                     CSyntheticBenchmarkEngine(void);
                    ~CSyntheticBenchmarkEngine(void);

   bool              Init(const string symbol_name,
                          const string group_path = "Benchmarks",
                          const string description = "Synthetic Benchmark",
                          const ENUM_BASKET_CALC_MODE calc_mode = BASKET_GEOMETRIC_POW,
                          const ENUM_SYMBOL_CALC_MODE trade_calc_mode = SYMBOL_CALC_MODE_FOREX,
                          const double base_multiplier = 1.0,
                          const int digits = 5,
                          const color bg_color = clrNONE,
                          const string currency = "USD",
                          const string formula_text = "");

   void              ClearLegs(void);
   bool              AddLeg(const string symbol, const double weight, const bool use_ask_for_bid,
                            const double leg_scale = 1.0, const bool subscribe = true);
   bool              ValidateAllLegsExist(void) const;
   bool              SubscribeAllLegs(void);
   bool              HasActiveSession(const datetime srv_time) const { return IsMarketSessionActive(srv_time); }

   bool              EnsureCustomSymbol(const string session_origin_symbol = "");
   bool              SyncAndBuildHistory(const datetime start_time,
                                         const datetime end_time,
                                         const bool overwrite_all = false,
                                         const bool use_anchor_scaling = false,
                                         const datetime anchor_time = 0,
                                         const double base_target = 100.0);
   bool              PushLiveTick(const bool force_push = false);

   // Zero-Recompile Recipe Persistence (MQL5\Files\SyntheticBenchmarks\<Symbol>.cfg)
   bool              SaveRecipe(const bool live_enabled);
   bool              LoadRecipe(const string recipe_filename, const bool subscribe = true);

   string            GetSymbolName(void)       const { return m_symbol; }
   int               GetLegCount(void)         const { return m_leg_count; }
   bool              IsLiveEnabled(void)       const { return m_live_enabled; }
   double            GetBaseMultiplier(void)   const { return m_base_multiplier; }
   ENUM_BASKET_CALC_MODE GetCalcMode(void)     const { return m_calc_mode; }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CSyntheticBenchmarkEngine::CSyntheticBenchmarkEngine(void) :
   m_symbol("USD_EW5"),
   m_clean_path("Benchmarks"),
   m_description("Synthetic Benchmark"),
   m_formula_str(""),
   m_currency("USD"),
   m_calc_mode(BASKET_GEOMETRIC_POW),
   m_trade_calc_mode(SYMBOL_CALC_MODE_FOREX),
   m_base_multiplier(1.0),
   m_digits(5),
   m_point(0.00001),
   m_bg_color(clrNONE),
   m_anchor_time(0),
   m_live_enabled(true),
   m_leg_count(0),
   m_last_syn_bid(0.0),
   m_last_syn_ask(0.0),
   m_last_time_msc(0)
  {
   ArrayFree(m_legs);
  }

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CSyntheticBenchmarkEngine::~CSyntheticBenchmarkEngine(void)
  {
   ArrayFree(m_legs);
  }

//+------------------------------------------------------------------+
//| Helper: Normalize Custom Group Path (Avoid Custom\Custom\)       |
//+------------------------------------------------------------------+
string CSyntheticBenchmarkEngine::StripCustomPrefix(const string path) const
  {
   string res = path;
   StringTrimLeft(res);
   StringTrimRight(res);

   if(StringFind(res, "Custom\\") == 0)
      res = StringSubstr(res, 7);
   else
      if(StringFind(res, "Custom/") == 0)
         res = StringSubstr(res, 7);

   return res;
  }

//+------------------------------------------------------------------+
//| Helper: Directional Value for Arithmetic Mode                    |
//+------------------------------------------------------------------+
double CSyntheticBenchmarkEngine::EvaluateDirectionalLeg(const double price, const double weight) const
  {
   if(price <= 1.0e-12)
      return 0.0;
   return (weight < 0.0) ? (1.0 / price) : price;
  }

//+------------------------------------------------------------------+
//| Helper: Generate Formula Representation Matching Active Mode     |
//+------------------------------------------------------------------+
string CSyntheticBenchmarkEngine::BuildDynamicFormulaText(void) const
  {
   if(m_leg_count < 1)
      return m_formula_str;

   if(m_calc_mode == BASKET_GEOMETRIC_POW)
     {
      string f = DoubleToString(m_base_multiplier, 6);
      for(int k = 0; k < m_leg_count; k++)
        {
         string leg_expr = m_legs[k].use_ask_for_bid ? ("ask(" + m_legs[k].symbol + ")") : m_legs[k].symbol;
         f += StringFormat("*pow(%s,%.5f)", leg_expr, m_legs[k].weight);
        }
      return f;
     }

   string f = DoubleToString(m_base_multiplier, 4) + "*(";
   for(int k = 0; k < m_leg_count; k++)
     {
      if(k > 0)
         f += "+";
      double coef = MathAbs(m_legs[k].weight) * m_legs[k].leg_scale;
      string leg_expr = m_legs[k].use_ask_for_bid ? ("ask(" + m_legs[k].symbol + ")") : m_legs[k].symbol;
      if(m_legs[k].weight < 0.0)
         f += StringFormat("%.6f/%s", coef, leg_expr);
      else
         f += StringFormat("%.6f*%s", coef, leg_expr);
     }
   f += ")";
   return f;
  }

//+------------------------------------------------------------------+
//| Helper: Check Active Quote Session for Current Server Time       |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::IsMarketSessionActive(const datetime srv_time) const
  {
   MqlDateTime dt;
   TimeToStruct(srv_time, dt);
   ENUM_DAY_OF_WEEK dow = (ENUM_DAY_OF_WEEK)dt.day_of_week;
   int sec_of_day = dt.hour * 3600 + dt.min * 60 + dt.sec;

   datetime s_from = 0, s_to = 0;
   bool has_any_session = false;

   for(uint idx = 0; idx < 8; idx++)
     {
      if(!SymbolInfoSessionQuote(m_symbol, dow, idx, s_from, s_to))
         break;

      has_any_session = true;
      int from_sec = (int)(s_from % 86400);
      int to_sec   = (int)(s_to   % 86400);
      if(s_to > s_from && to_sec == 0)
         to_sec = 86400;

      if(from_sec <= to_sec)
        {
         if(sec_of_day >= from_sec && sec_of_day <= to_sec)
            return true;
        }
      else
        {
         if(sec_of_day >= from_sec || sec_of_day <= to_sec)
            return true;
        }
     }

   return !has_any_session;
  }

//+------------------------------------------------------------------+
//| Initialize Basket Specification                                  |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::Init(const string symbol_name,
                                     const string group_path,
                                     const string description,
                                     const ENUM_BASKET_CALC_MODE calc_mode,
                                     const ENUM_SYMBOL_CALC_MODE trade_calc_mode,
                                     const double base_multiplier,
                                     const int digits,
                                     const color bg_color,
                                     const string currency,
                                     const string formula_text)
  {
   if(symbol_name == "" || base_multiplier <= 0.0 || digits < 0 || digits > 8)
      return false;

   m_symbol          = symbol_name;
   m_clean_path      = StripCustomPrefix(group_path);
   m_description     = (StringLen(description) > 63) ? StringSubstr(description, 0, 63) : description;
   m_calc_mode       = calc_mode;
   m_trade_calc_mode = trade_calc_mode;
   m_base_multiplier = base_multiplier;
   m_digits          = digits;
   m_point           = MathPow(10.0, -(double)m_digits);
   m_bg_color        = bg_color;
   m_currency        = (currency == "") ? "USD" : currency;
   m_formula_str     = formula_text;
   m_anchor_time     = 0;
   m_live_enabled    = true;

   m_last_syn_bid    = 0.0;
   m_last_syn_ask    = 0.0;
   m_last_time_msc   = 0;

   ClearLegs();
   return true;
  }

//+------------------------------------------------------------------+
//| Clear Component Legs                                             |
//+------------------------------------------------------------------+
void CSyntheticBenchmarkEngine::ClearLegs(void)
  {
   ArrayFree(m_legs);
   m_leg_count = 0;
  }

//+------------------------------------------------------------------+
//| Add Component Leg (Optional Deferred Market Watch Subscription)  |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::AddLeg(const string symbol, const double weight,
                                       const bool use_ask_for_bid, const double leg_scale,
                                       const bool subscribe)
  {
   if(symbol == "" || weight == 0.0)
      return false;

   if(!SymbolInfoInteger(symbol, SYMBOL_EXIST))
     {
      if(subscribe)
         PrintFormat("SyntheticEngine Error: Component symbol '%s' does not exist on this broker.", symbol);
      return false;
     }

   if(subscribe)
     {
      if(!SymbolSelect(symbol, true))
        {
         PrintFormat("SyntheticEngine Error: Failed to select component symbol '%s' in Market Watch.", symbol);
         return false;
        }
     }

   double pt = SymbolInfoDouble(symbol, SYMBOL_POINT);
   int    dg = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(pt <= 0.0)
      pt = MathPow(10.0, -(double)dg);

   m_leg_count++;
   ArrayResize(m_legs, m_leg_count);

   m_legs[m_leg_count - 1].symbol          = symbol;
   m_legs[m_leg_count - 1].weight          = weight;
   m_legs[m_leg_count - 1].use_ask_for_bid = use_ask_for_bid;
   m_legs[m_leg_count - 1].leg_scale       = (leg_scale > 0.0) ? leg_scale : 1.0;
   m_legs[m_leg_count - 1].point           = pt;
   m_legs[m_leg_count - 1].digits          = dg;

   return true;
  }

//+------------------------------------------------------------------+
//| Verify All Configured Legs Exist on Current Broker               |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::ValidateAllLegsExist(void) const
  {
   if(m_leg_count < 1)
      return false;

   for(int k = 0; k < m_leg_count; k++)
     {
      if(!SymbolInfoInteger(m_legs[k].symbol, SYMBOL_EXIST))
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Subscribe All Legs to Market Watch & Refresh Point/Digits Cache  |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::SubscribeAllLegs(void)
  {
   if(m_leg_count < 1)
      return false;

   for(int k = 0; k < m_leg_count; k++)
     {
      if(!SymbolInfoInteger(m_legs[k].symbol, SYMBOL_EXIST))
         return false;

      if(!SymbolSelect(m_legs[k].symbol, true))
        {
         PrintFormat("SyntheticEngine Error: Failed to select component symbol '%s' in Market Watch.", m_legs[k].symbol);
         return false;
        }

      double pt = SymbolInfoDouble(m_legs[k].symbol, SYMBOL_POINT);
      int    dg = (int)SymbolInfoInteger(m_legs[k].symbol, SYMBOL_DIGITS);
      if(pt <= 0.0)
         pt = MathPow(10.0, -(double)dg);

      m_legs[k].point  = pt;
      m_legs[k].digits = dg;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Create / Configure Non-Tradable Analysis Custom Symbol           |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::EnsureCustomSymbol(const string session_origin_symbol)
  {
   if(!SubscribeAllLegs())
      return false;

   string origin = (session_origin_symbol != "") ? session_origin_symbol : m_legs[0].symbol;

   bool exists = (bool)SymbolInfoInteger(m_symbol, SYMBOL_EXIST);
   if(exists)
     {
      bool is_custom = (bool)SymbolInfoInteger(m_symbol, SYMBOL_CUSTOM);
      if(!is_custom)
        {
         PrintFormat("SyntheticEngine Critical Error: '%s' exists as a native broker symbol!", m_symbol);
         return false;
        }
     }
   else
     {
      ResetLastError();
      if(!CustomSymbolCreate(m_symbol, m_clean_path, origin))
        {
         PrintFormat("SyntheticEngine Error: CustomSymbolCreate('%s', '%s', '%s') failed. Err=%d",
                     m_symbol, m_clean_path, origin, GetLastError());
         return false;
        }
     }

   if(!SymbolSelect(m_symbol, true))
     {
      PrintFormat("SyntheticEngine Error: Failed to select custom symbol '%s'. Err=%d", m_symbol, GetLastError());
      return false;
     }

   CustomSymbolSetInteger(m_symbol, SYMBOL_DIGITS,             m_digits);
   CustomSymbolSetInteger(m_symbol, SYMBOL_SPREAD,             0);
   CustomSymbolSetInteger(m_symbol, SYMBOL_SPREAD_FLOAT,       true);
   CustomSymbolSetInteger(m_symbol, SYMBOL_TRADE_CALC_MODE,    m_trade_calc_mode);
   CustomSymbolSetInteger(m_symbol, SYMBOL_TRADE_MODE,         SYMBOL_TRADE_MODE_DISABLED);
   CustomSymbolSetInteger(m_symbol, SYMBOL_CHART_MODE,         SYMBOL_CHART_MODE_BID);
   CustomSymbolSetInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL,  0);
   CustomSymbolSetInteger(m_symbol, SYMBOL_TRADE_FREEZE_LEVEL, 0);
   CustomSymbolSetInteger(m_symbol, SYMBOL_BACKGROUND_COLOR, (long)m_bg_color);

   double contract = (m_trade_calc_mode == SYMBOL_CALC_MODE_FOREX) ? 100000.0 : 1.0;
   CustomSymbolSetDouble(m_symbol, SYMBOL_POINT,               m_point);
   CustomSymbolSetDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE,     m_point);
   CustomSymbolSetDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE,    1.0);
   CustomSymbolSetDouble(m_symbol, SYMBOL_TRADE_CONTRACT_SIZE, contract);
   CustomSymbolSetDouble(m_symbol, SYMBOL_VOLUME_MIN,          0.01);
   CustomSymbolSetDouble(m_symbol, SYMBOL_VOLUME_STEP,         0.01);
   CustomSymbolSetDouble(m_symbol, SYMBOL_VOLUME_MAX,          100.0);

   ResetLastError();
   if(!CustomSymbolSetString(m_symbol, SYMBOL_DESCRIPTION, m_description))
      PrintFormat("SyntheticEngine Warning: Failed to set SYMBOL_DESCRIPTION (Err=%d).", GetLastError());

   CustomSymbolSetString(m_symbol, SYMBOL_CURRENCY_BASE,   m_currency);
   CustomSymbolSetString(m_symbol, SYMBOL_CURRENCY_PROFIT, m_currency);
   CustomSymbolSetString(m_symbol, SYMBOL_CURRENCY_MARGIN, m_currency);

   if(m_formula_str == "")
      m_formula_str = BuildDynamicFormulaText();
   CustomSymbolSetString(m_symbol, SYMBOL_FORMULA, m_formula_str);

   return true;
  }

//+------------------------------------------------------------------+
//| Helper: Wait Until Component M1 History Reaches end_time Tip     |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::WaitForComponentHistory(const string symbol, const datetime start_time,
      const datetime end_time, const uint timeout_ms) const
  {
   uint     t0           = GetTickCount();
   datetime prev_last_t  = 0;
   int      prev_count   = -1;
   int      stable_ticks = 0;

   MqlRates probe[];
   ArraySetAsSeries(probe, false);

   while(GetTickCount() - t0 < timeout_ms)
     {
      ArraySetAsSeries(probe, false);
      int copied = CopyRates(symbol, PERIOD_M1, start_time, end_time, probe);
      if(copied > 0)
        {
         ArraySetAsSeries(probe, false);
         datetime last_t = probe[copied - 1].time;

         // History tip reached current server time (within 3 minutes)
         if(last_t >= end_time - 180)
            return true;

         // If server is closed (weekend / off-hours), exit cleanly once tip stabilizes for 2s
         if(copied == prev_count && last_t == prev_last_t)
           {
            stable_ticks++;
            if(stable_ticks >= 8 && (GetTickCount() - t0 >= 2000))
               return true;
           }
         else
           {
            stable_ticks = 0;
            prev_count   = copied;
            prev_last_t  = last_t;
           }
        }

      if(IsStopped())
         return false;

      Sleep(250);
     }
   return (prev_count > 0);
  }

//+------------------------------------------------------------------+
//| Build / Update Synchronized M1 Historical Bars                   |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::SyncAndBuildHistory(const datetime start_time,
      const datetime end_time,
      const bool overwrite_all,
      const bool use_anchor_scaling,
      const datetime anchor_time,
      const double base_target)
  {
   if(m_leg_count < 1 || end_time <= start_time)
      return false;

   if(overwrite_all)
     {
      ResetLastError();
      int del = CustomRatesDelete(m_symbol, 0, end_time + 86400);
      if(del < 0)
         PrintFormat("SyntheticEngine Warning: CustomRatesDelete returned %d (Err=%d).", del, GetLastError());
     }

// 1. Copy M1 History for All Legs (Ensuring Fresh Tip Synchronization)
   SLegRates leg_data[];
   ArrayResize(leg_data, m_leg_count);

   datetime common_start = 0;
   int      ref_leg_idx  = 0;
   int      max_bars     = 0;

   for(int k = 0; k < m_leg_count; k++)
     {
      WaitForComponentHistory(m_legs[k].symbol, start_time, end_time, 12000);

      ArraySetAsSeries(leg_data[k].bars, false);
      int copied = CopyRates(m_legs[k].symbol, PERIOD_M1, start_time, end_time, leg_data[k].bars);
      if(copied <= 0)
        {
         PrintFormat("SyntheticEngine Error: Failed to copy M1 history for '%s' (copied=%d, Err=%d).",
                     m_legs[k].symbol, copied, GetLastError());
         return false;
        }
      ArraySetAsSeries(leg_data[k].bars, false);
      leg_data[k].count = copied;

      datetime first_t = leg_data[k].bars[0].time;
      if(first_t > common_start)
         common_start = first_t;

      if(copied > max_bars)
        {
         max_bars    = copied;
         ref_leg_idx = k;
        }
     }

   if(max_bars < 1)
      return false;

   int ref_start_pos = 0;
   while(ref_start_pos < leg_data[ref_leg_idx].count && leg_data[ref_leg_idx].bars[ref_start_pos].time < common_start)
      ref_start_pos++;

   int out_capacity = leg_data[ref_leg_idx].count - ref_start_pos;
   if(out_capacity <= 0)
      return false;

// 2. Calibrate Anchor Scaling (Required Always for Arithmetic Mode to Equalize Units)
   bool need_calibration = (use_anchor_scaling && base_target > 0.0) ||
                           (m_calc_mode == BASKET_ARITHMETIC_SUM && overwrite_all);

   if(need_calibration)
     {
      datetime req_anchor = use_anchor_scaling ? anchor_time : common_start;
      datetime eff_anchor = (req_anchor > common_start) ? req_anchor : common_start;
      double   eff_target = (use_anchor_scaling && base_target > 0.0) ? base_target : m_base_multiplier;

      if(use_anchor_scaling && anchor_time > 0 && anchor_time < common_start)
         PrintFormat("SyntheticEngine [%s]: Requested anchor (%s) precedes common history (%s). Using common start.",
                     m_symbol, TimeToString(anchor_time), TimeToString(common_start));

      int a_pos = ref_start_pos;
      while(a_pos + 1 < leg_data[ref_leg_idx].count && leg_data[ref_leg_idx].bars[a_pos].time < eff_anchor)
         a_pos++;

      datetime t_anchor = leg_data[ref_leg_idx].bars[a_pos].time;
      m_anchor_time = t_anchor;

      if(m_calc_mode == BASKET_GEOMETRIC_POW)
        {
         double raw_prod = 1.0;
         for(int k = 0; k < m_leg_count; k++)
           {
            int p = 0;
            while(p + 1 < leg_data[k].count && leg_data[k].bars[p + 1].time <= t_anchor)
               p++;

            MqlRates r = leg_data[k].bars[p];
            double ask_offset = (r.spread > 0) ? ((double)r.spread * m_legs[k].point) : 0.0;
            double leg_bid_c  = m_legs[k].use_ask_for_bid ? (r.close + ask_offset) : r.close;
            if(leg_bid_c > 1.0e-12)
               raw_prod *= MathPow(leg_bid_c, m_legs[k].weight);
            m_legs[k].leg_scale = 1.0;
           }
         m_base_multiplier = (raw_prod > 1.0e-12) ? (eff_target / raw_prod) : 1.0;
        }
      else
        {
         for(int k = 0; k < m_leg_count; k++)
           {
            int p = 0;
            while(p + 1 < leg_data[k].count && leg_data[k].bars[p + 1].time <= t_anchor)
               p++;

            MqlRates r = leg_data[k].bars[p];
            double ask_offset = (r.spread > 0) ? ((double)r.spread * m_legs[k].point) : 0.0;
            double leg_bid_c  = m_legs[k].use_ask_for_bid ? (r.close + ask_offset) : r.close;
            double dir_val    = EvaluateDirectionalLeg(leg_bid_c, m_legs[k].weight);
            m_legs[k].leg_scale = (dir_val > 1.0e-12) ? (1.0 / dir_val) : 1.0;
           }
         m_base_multiplier = eff_target;
        }

      m_formula_str = BuildDynamicFormulaText();
      CustomSymbolSetString(m_symbol, SYMBOL_FORMULA, m_formula_str);

      PrintFormat("SyntheticEngine [%s]: Calibrated Base=%.4f at Anchor %s (Mode=%s, Multiplier=%.8f).",
                  m_symbol, eff_target, TimeToString(t_anchor, TIME_DATE | TIME_MINUTES),
                  EnumToString(m_calc_mode), m_base_multiplier);
     }
   else
      if(overwrite_all)
        {
         PrintFormat("SyntheticEngine [%s]: Using Manual Multiplier=%.8f (Mode=%s, CommonStart=%s).",
                     m_symbol, m_base_multiplier, EnumToString(m_calc_mode),
                     TimeToString(leg_data[ref_leg_idx].bars[ref_start_pos].time, TIME_DATE | TIME_MINUTES));
        }

// 3. Two-Pointer Chronological Alignment & Synthetic M1 Construction
   MqlRates syn_rates[];
   ArrayResize(syn_rates, out_capacity);
   ArraySetAsSeries(syn_rates, false);

   int ptr[];
   ArrayResize(ptr, m_leg_count);
   ArrayInitialize(ptr, 0);

   int out_count = 0;

   for(int i = ref_start_pos; i < leg_data[ref_leg_idx].count; i++)
     {
      datetime t = leg_data[ref_leg_idx].bars[i].time;

      double val_bid_open  = (m_calc_mode == BASKET_GEOMETRIC_POW) ? m_base_multiplier : 0.0;
      double val_bid_close = (m_calc_mode == BASKET_GEOMETRIC_POW) ? m_base_multiplier : 0.0;
      double val_ask_close = (m_calc_mode == BASKET_GEOMETRIC_POW) ? m_base_multiplier : 0.0;
      long   sum_tick_vol  = 0;
      bool   valid_bar     = true;

      for(int k = 0; k < m_leg_count; k++)
        {
         int cnt = leg_data[k].count;
         int p   = ptr[k];

         while(p + 1 < cnt && leg_data[k].bars[p + 1].time <= t)
            p++;
         ptr[k] = p;

         MqlRates r = leg_data[k].bars[p];
         double ask_offset = (r.spread > 0) ? ((double)r.spread * m_legs[k].point) : 0.0;

         double leg_bid_o, leg_bid_c, leg_ask_c;
         if(m_legs[k].use_ask_for_bid)
           {
            leg_bid_o = r.open  + ask_offset;
            leg_bid_c = r.close + ask_offset;
            leg_ask_c = r.close;
           }
         else
           {
            leg_bid_o = r.open;
            leg_bid_c = r.close;
            leg_ask_c = r.close + ask_offset;
           }

         if(leg_bid_o <= 1.0e-12 || leg_bid_c <= 1.0e-12 || leg_ask_c <= 1.0e-12)
           {
            valid_bar = false;
            break;
           }

         double w = m_legs[k].weight;
         if(m_calc_mode == BASKET_GEOMETRIC_POW)
           {
            val_bid_open  *= MathPow(leg_bid_o, w);
            val_bid_close *= MathPow(leg_bid_c, w);
            val_ask_close *= MathPow(leg_ask_c, w);
           }
         else
           {
            double coef = MathAbs(w) * m_legs[k].leg_scale;
            val_bid_open  += coef * EvaluateDirectionalLeg(leg_bid_o, w);
            val_bid_close += coef * EvaluateDirectionalLeg(leg_bid_c, w);
            val_ask_close += coef * EvaluateDirectionalLeg(leg_ask_c, w);
           }

         sum_tick_vol += r.tick_volume;
        }

      if(!valid_bar)
         continue;

      if(m_calc_mode == BASKET_ARITHMETIC_SUM)
        {
         val_bid_open  *= m_base_multiplier;
         val_bid_close *= m_base_multiplier;
         val_ask_close *= m_base_multiplier;
        }

      double syn_o = NormalizeDouble(val_bid_open,  m_digits);
      double syn_c = NormalizeDouble(val_bid_close, m_digits);
      double syn_h = (syn_o > syn_c) ? syn_o : syn_c;
      double syn_l = (syn_o < syn_c) ? syn_o : syn_c;

      int syn_spread = (int)MathMax(0, MathRound((val_ask_close - val_bid_close) / m_point));
      long avg_vol   = MathMax(1, sum_tick_vol / m_leg_count);

      syn_rates[out_count].time        = t;
      syn_rates[out_count].open        = syn_o;
      syn_rates[out_count].high        = syn_h;
      syn_rates[out_count].low         = syn_l;
      syn_rates[out_count].close       = syn_c;
      syn_rates[out_count].tick_volume = avg_vol;
      syn_rates[out_count].spread      = syn_spread;
      syn_rates[out_count].real_volume = 0;
      out_count++;
     }

   if(out_count <= 0)
      return false;

   if(out_count != out_capacity)
      ArrayResize(syn_rates, out_count);

// 4. Chunked Push via CustomRatesUpdate (50,000 bars per batch)
   const int batch_size = 50000;
   int total_updated = 0;

   for(int offset = 0; offset < out_count; offset += batch_size)
     {
      int chunk_len = MathMin(batch_size, out_count - offset);
      MqlRates batch[];
      ArrayResize(batch, chunk_len);
      ArraySetAsSeries(batch, false);

      ArrayCopy(batch, syn_rates, 0, offset, chunk_len);

      ResetLastError();
      int res = CustomRatesUpdate(m_symbol, batch, chunk_len);
      if(res < 0)
        {
         PrintFormat("SyntheticEngine Error: CustomRatesUpdate failed at offset %d (Err=%d).", offset, GetLastError());
         return false;
        }
      total_updated += res;
     }

   PrintFormat("SyntheticEngine [%s]: Synchronized %d M1 bars (%s -> %s).",
               m_symbol,
               total_updated,
               TimeToString(syn_rates[0].time, TIME_DATE | TIME_MINUTES),
               TimeToString(syn_rates[out_count - 1].time, TIME_DATE | TIME_MINUTES));

   return true;
  }

//+------------------------------------------------------------------+
//| Push Real-Time Synthetic Bid/Ask Tick (Session & Staleness Safe) |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::PushLiveTick(const bool force_push)
  {
   if(m_leg_count < 1)
      return false;

   datetime srv_now = TimeCurrent();
   if(!force_push && srv_now > 0 && !IsMarketSessionActive(srv_now))
      return true;

   double val_bid = (m_calc_mode == BASKET_GEOMETRIC_POW) ? m_base_multiplier : 0.0;
   double val_ask = (m_calc_mode == BASKET_GEOMETRIC_POW) ? m_base_multiplier : 0.0;
   datetime latest_time = 0;
   long     latest_msc  = 0;

   for(int k = 0; k < m_leg_count; k++)
     {
      MqlTick leg_tick;
      if(!SymbolInfoTick(m_legs[k].symbol, leg_tick))
         return false;

      if(leg_tick.bid <= 1.0e-12 || leg_tick.ask <= 1.0e-12)
         return false;

      double leg_bid_side = m_legs[k].use_ask_for_bid ? leg_tick.ask : leg_tick.bid;
      double leg_ask_side = m_legs[k].use_ask_for_bid ? leg_tick.bid : leg_tick.ask;

      double w = m_legs[k].weight;
      if(m_calc_mode == BASKET_GEOMETRIC_POW)
        {
         val_bid *= MathPow(leg_bid_side, w);
         val_ask *= MathPow(leg_ask_side, w);
        }
      else
        {
         double coef = MathAbs(w) * m_legs[k].leg_scale;
         val_bid += coef * EvaluateDirectionalLeg(leg_bid_side, w);
         val_ask += coef * EvaluateDirectionalLeg(leg_ask_side, w);
        }

      if(leg_tick.time > latest_time)
         latest_time = leg_tick.time;
      if(leg_tick.time_msc > latest_msc)
         latest_msc = leg_tick.time_msc;
     }

   if(m_calc_mode == BASKET_ARITHMETIC_SUM)
     {
      val_bid *= m_base_multiplier;
      val_ask *= m_base_multiplier;
     }

   if(!force_push && srv_now > 0 && (long)srv_now - (long)latest_time > 180)
      return true;

   double syn_bid = NormalizeDouble(val_bid, m_digits);
   double syn_ask = NormalizeDouble(val_ask, m_digits);
   if(syn_ask < syn_bid)
      syn_ask = syn_bid;

   if(!force_push &&
      MathAbs(syn_bid - m_last_syn_bid) < (m_point * 0.5) &&
      MathAbs(syn_ask - m_last_syn_ask) < (m_point * 0.5))
      return true;

   if(latest_msc <= m_last_time_msc)
      latest_msc = m_last_time_msc + 1;

   MqlTick out_tick[1];
   out_tick[0].time        = latest_time;
   out_tick[0].time_msc    = latest_msc;
   out_tick[0].bid         = syn_bid;
   out_tick[0].ask         = syn_ask;
   out_tick[0].last        = 0.0;
   out_tick[0].volume      = 0;
   out_tick[0].volume_real = 0.0;
   out_tick[0].flags       = TICK_FLAG_BID | TICK_FLAG_ASK;

   ResetLastError();
   if(CustomTicksAdd(m_symbol, out_tick, 1) <= 0)
      return false;

   m_last_syn_bid  = syn_bid;
   m_last_syn_ask  = syn_ask;
   m_last_time_msc = latest_msc;

   return true;
  }

//+------------------------------------------------------------------+
//| Save Zero-Recompile Recipe to MQL5\Files\SyntheticBenchmarks\    |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::SaveRecipe(const bool live_enabled)
  {
   m_live_enabled = live_enabled;

   if(!FolderCreate(SYNTH_RECIPE_DIR))
      ResetLastError();

   string filename = SYNTH_RECIPE_DIR + "\\" + m_symbol + ".cfg";
   int fh = FileOpen(filename, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(fh == INVALID_HANDLE)
     {
      PrintFormat("SyntheticEngine Error: Failed to save recipe '%s' (Err=%d).", filename, GetLastError());
      return false;
     }

   FileWriteString(fh, "Enabled="        + (live_enabled ? "true" : "false") + "\r\n");
   FileWriteString(fh, "Symbol="         + m_symbol + "\r\n");
   FileWriteString(fh, "GroupPath="      + m_clean_path + "\r\n");
   FileWriteString(fh, "Description="    + m_description + "\r\n");
   FileWriteString(fh, "Currency="       + m_currency + "\r\n");
   FileWriteString(fh, "CalcMode="       + IntegerToString((int)m_calc_mode) + "\r\n");
   FileWriteString(fh, "TradeCalcMode="  + IntegerToString((int)m_trade_calc_mode) + "\r\n");
   FileWriteString(fh, "Digits="         + IntegerToString(m_digits) + "\r\n");
   FileWriteString(fh, "BaseMultiplier=" + DoubleToString(m_base_multiplier, 10) + "\r\n");
   FileWriteString(fh, "BgColor="        + IntegerToString((long)m_bg_color) + "\r\n");
   FileWriteString(fh, "AnchorTime="     + IntegerToString((long)m_anchor_time) + "\r\n");
   FileWriteString(fh, "Formula="        + m_formula_str + "\r\n");
   FileWriteString(fh, "LegCount="       + IntegerToString(m_leg_count) + "\r\n");

   for(int k = 0; k < m_leg_count; k++)
     {
      string line = StringFormat("Leg%d=%s|%.10f|%d|%.10f\r\n",
                                 k,
                                 m_legs[k].symbol,
                                 m_legs[k].weight,
                                 m_legs[k].use_ask_for_bid ? 1 : 0,
                                 m_legs[k].leg_scale);
      FileWriteString(fh, line);
     }

   FileClose(fh);
   PrintFormat("SyntheticEngine [%s]: Saved recipe '%s' (Live=%s).",
               m_symbol, filename, live_enabled ? "ON" : "OFF");
   return true;
  }

//+------------------------------------------------------------------+
//| Load Zero-Recompile Recipe (Optional Market Watch Subscribe)     |
//+------------------------------------------------------------------+
bool CSyntheticBenchmarkEngine::LoadRecipe(const string recipe_filename, const bool subscribe)
  {
   string path = recipe_filename;
   if(StringFind(path, SYNTH_RECIPE_DIR) != 0)
      path = SYNTH_RECIPE_DIR + "\\" + recipe_filename;

   int fh = FileOpen(path, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(fh == INVALID_HANDLE)
      return false;

   bool                  live_en    = true;
   string                sym        = "";
   string                grp        = "Benchmarks";
   string                desc       = "Synthetic Benchmark";
   string                curr       = "USD";
   ENUM_BASKET_CALC_MODE cmode      = BASKET_GEOMETRIC_POW;
   ENUM_SYMBOL_CALC_MODE tmode      = SYMBOL_CALC_MODE_FOREX;
   int                   digs       = 5;
   double                mult       = 1.0;
   color                 bg         = clrNONE;
   datetime              anc        = 0;
   string                form       = "";

   string leg_lines[];
   int    leg_lines_cnt = 0;

   while(!FileIsEnding(fh))
     {
      string line = FileReadString(fh);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(line == "")
         continue;

      int eq = StringFind(line, "=");
      if(eq <= 0)
         continue;

      string key = StringSubstr(line, 0, eq);
      string val = StringSubstr(line, eq + 1);

      if(key == "Enabled")
         live_en = (val == "true" || val == "1");
      else
         if(key == "Symbol")
            sym = val;
         else
            if(key == "GroupPath")
               grp = val;
            else
               if(key == "Description")
                  desc = val;
               else
                  if(key == "Currency")
                     curr = val;
                  else
                     if(key == "CalcMode")
                        cmode = (ENUM_BASKET_CALC_MODE)StringToInteger(val);
                     else
                        if(key == "TradeCalcMode")
                           tmode = (ENUM_SYMBOL_CALC_MODE)StringToInteger(val);
                        else
                           if(key == "Digits")
                              digs = (int)StringToInteger(val);
                           else
                              if(key == "BaseMultiplier")
                                 mult = StringToDouble(val);
                              else
                                 if(key == "BgColor")
                                    bg = (color)StringToInteger(val);
                                 else
                                    if(key == "AnchorTime")
                                       anc = (datetime)StringToInteger(val);
                                    else
                                       if(key == "Formula")
                                          form = val;
                                       else
                                          if(StringFind(key, "Leg") == 0 && key != "LegCount")
                                            {
                                             leg_lines_cnt++;
                                             ArrayResize(leg_lines, leg_lines_cnt);
                                             leg_lines[leg_lines_cnt - 1] = val;
                                            }
     }

   FileClose(fh);

   if(sym == "" || leg_lines_cnt < 1)
      return false;

   if(!Init(sym, grp, desc, cmode, tmode, mult, digs, bg, curr, form))
      return false;

   m_anchor_time  = anc;
   m_live_enabled = live_en;

   for(int i = 0; i < leg_lines_cnt; i++)
     {
      string parts[];
      int n = StringSplit(leg_lines[i], '|', parts);
      if(n < 3)
         return false;

      string l_sym   = parts[0];
      double l_w     = StringToDouble(parts[1]);
      bool   l_ask   = (StringToInteger(parts[2]) != 0);
      double l_scale = (n >= 4) ? StringToDouble(parts[3]) : 1.0;

      if(!AddLeg(l_sym, l_w, l_ask, l_scale, subscribe))
         return false;
     }

   return true;
  }

#endif // SYNTHETIC_BENCHMARK_ENGINE_MQH
//+------------------------------------------------------------------+
