//+------------------------------------------------------------------+
//|                                               VWAP_Calculator.mqh|
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "3.40" // Apex Edition: O(1) zero-heap, integer calendar resets, state-safe resizing
#property description "Institutional-grade stateful VWAP Calculator Engine with Synchronized TP Export."

#ifndef VWAP_CALCULATOR_MQH
#define VWAP_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//--- Enum for VWAP Reset Period ---
#ifndef ENUM_VWAP_PERIOD_DEFINED
#define ENUM_VWAP_PERIOD_DEFINED
enum ENUM_VWAP_PERIOD
  {
   PERIOD_SESSION,        // Reset every day (can be shifted by timezone)
   PERIOD_WEEK,           // Reset every week
   PERIOD_MONTH,          // Reset every month
   PERIOD_CUSTOM_SESSION  // Reset based on custom start/end times
  };
#endif

//--- Named Constants ---
#define VWAP_RESERVE_CAPACITY   2048
#define VWAP_INV_THREE          0.3333333333333333
#define VWAP_EPS_VOLUME         1.0e-12
#define VWAP_SECONDS_PER_DAY    86400

//+==================================================================+
//|             CLASS 1: CVWAPCalculator (Base Class)                |
//+==================================================================+
class CVWAPCalculator
  {
protected:
   ENUM_VWAP_PERIOD    m_period;
   ENUM_APPLIED_VOLUME m_volume_type;
   bool                m_enabled;
   long                m_tz_shift_seconds;
   int                 m_max_history_days;

   //--- Persistent Price Buffer
   double              m_typical_price[];

   //--- Persistent State-Safe Caches for True O(1) Incremental Processing
   double              m_cache_tpv[];
   double              m_cache_vol[];
   int                 m_cache_period_idx[];
   bool                m_cache_in_session[];

   //--- Custom Session Parameters
   int                 m_start_hour, m_start_min;
   int                 m_end_hour, m_end_min;

   //--- Internal Validation Helpers
   bool                ParseSessionTime(const string value, int &hour_out, int &min_out) const;
   void                CheckRealVolumeSupport(void);

   virtual bool        PrepareSourceData(const int rates_total, const int start_index,
                                         const double &open[], const double &high[],
                                         const double &low[], const double &close[]);

   //--- Internal Core Calculation Engine
   void                CalculateCore(const int rates_total,
                                     const int prev_calculated,
                                     const datetime &time[],
                                     const double &open[],
                                     const double &high[],
                                     const double &low[],
                                     const double &close[],
                                     const long &tick_volume[],
                                     const long &volume[],
                                     double &vwap_odd[],
                                     double &vwap_even[]);

public:
                     CVWAPCalculator(void);
   virtual            ~CVWAPCalculator(void) {};

   bool                IsTimeInSession(const datetime bar_time);

   bool                Init(ENUM_VWAP_PERIOD period, ENUM_APPLIED_VOLUME vol_type, int tz_shift_hours=0, bool enabled=true, int max_history_days=0);
   bool                Init(string start_time, string end_time, ENUM_APPLIED_VOLUME vol_type, bool enabled=true, int max_history_days=0, int tz_shift_hours=0);

   //--- Public Accessors for Synchronized Typical Price Alignment
   double              GetTypicalPrice(const int index) const;
   int                 CopyTypicalPrice(double &dest[]) const;

   //--- STRICT INTERFACE 1: Original 11-param signature (100% backward compatible)
   void                Calculate(const int rates_total,
                                 const int prev_calculated,
                                 const datetime &time[],
                                 const double &open[],
                                 const double &high[],
                                 const double &low[],
                                 const double &close[],
                                 const long &tick_volume[],
                                 const long &volume[],
                                 double &vwap_odd[],
                                 double &vwap_even[]);

   //--- STRICT INTERFACE 2: Fused 12-param signature (Exports exact TP array for Bands Engine)
   void                Calculate(const int rates_total,
                                 const int prev_calculated,
                                 const datetime &time[],
                                 const double &open[],
                                 const double &high[],
                                 const double &low[],
                                 const double &close[],
                                 const long &tick_volume[],
                                 const long &volume[],
                                 double &vwap_odd[],
                                 double &vwap_even[],
                                 double &typical_price_out[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CVWAPCalculator::CVWAPCalculator(void) :
   m_period(PERIOD_SESSION),
   m_volume_type(VOLUME_TICK),
   m_enabled(true),
   m_tz_shift_seconds(0),
   m_max_history_days(0),
   m_start_hour(9), m_start_min(30),
   m_end_hour(16), m_end_min(0)
  {
   ArraySetAsSeries(m_typical_price,    false);
   ArraySetAsSeries(m_cache_tpv,        false);
   ArraySetAsSeries(m_cache_vol,        false);
   ArraySetAsSeries(m_cache_period_idx, false);
   ArraySetAsSeries(m_cache_in_session, false);
  }

//+------------------------------------------------------------------+
//| Validate and parse HH:MM session boundary                        |
//+------------------------------------------------------------------+
bool CVWAPCalculator::ParseSessionTime(const string value, int &hour_out, int &min_out) const
  {
   string parts[];
   if(StringSplit(value, ':', parts) != 2)
      return false;

   string h_str = parts[0];
   string m_str = parts[1];
   StringTrimLeft(h_str);
   StringTrimRight(h_str);
   StringTrimLeft(m_str);
   StringTrimRight(m_str);

   if(StringLen(h_str) == 0 || StringLen(m_str) == 0)
      return false;

   int h = (int)StringToInteger(h_str);
   int m = (int)StringToInteger(m_str);
   if(h < 0 || h > 23 || m < 0 || m > 59)
      return false;

   hour_out = h;
   min_out  = m;
   return true;
  }

//+------------------------------------------------------------------+
//| Real Volume Broker Capability Verification & Warning             |
//+------------------------------------------------------------------+
void CVWAPCalculator::CheckRealVolumeSupport(void)
  {
   if(m_volume_type == VOLUME_REAL && (long)SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT) <= 0)
     {
      PrintFormat("VWAP Warning: Real Volume not available for '%s'. Falling back to Tick Volume.", _Symbol);
      m_volume_type = VOLUME_TICK;
     }
  }

//+------------------------------------------------------------------+
//| Accessor: Direct index lookup of internal typical price          |
//+------------------------------------------------------------------+
double CVWAPCalculator::GetTypicalPrice(const int index) const
  {
   if(index >= 0 && index < ArraySize(m_typical_price))
      return m_typical_price[index];
   return 0.0;
  }

//+------------------------------------------------------------------+
//| Accessor: Bulk array copy of internal typical price              |
//+------------------------------------------------------------------+
int CVWAPCalculator::CopyTypicalPrice(double &dest[]) const
  {
   int sz = ArraySize(m_typical_price);
   if(sz <= 0)
      return 0;
   if(ArraySize(dest) != sz)
     {
      ArrayResize(dest, sz, VWAP_RESERVE_CAPACITY);
      ArraySetAsSeries(dest, false);
     }
   return ArrayCopy(dest, m_typical_price, 0, 0, sz);
  }

//+------------------------------------------------------------------+
//| Init (Standard Periods)                                          |
//+------------------------------------------------------------------+
bool CVWAPCalculator::Init(ENUM_VWAP_PERIOD period, ENUM_APPLIED_VOLUME vol_type, int tz_shift_hours, bool enabled, int max_history_days)
  {
   m_enabled = enabled;
   if(!m_enabled)
      return true;

   if(tz_shift_hours < -24 || tz_shift_hours > 24)
     {
      PrintFormat("VWAP Error: Timezone shift (%d) out of allowed range [-24..24].", tz_shift_hours);
      return false;
     }

   if(max_history_days < 0)
     {
      PrintFormat("VWAP Error: max_history_days (%d) must be >= 0.", max_history_days);
      return false;
     }

   m_period           = period;
   m_volume_type      = vol_type;
   m_tz_shift_seconds = (long)tz_shift_hours * 3600;
   m_max_history_days = max_history_days;

   CheckRealVolumeSupport();
   return true;
  }

//+------------------------------------------------------------------+
//| Init (Custom Session)                                            |
//+------------------------------------------------------------------+
bool CVWAPCalculator::Init(string start_time, string end_time, ENUM_APPLIED_VOLUME vol_type, bool enabled, int max_history_days, int tz_shift_hours)
  {
   m_enabled = enabled;
   if(!m_enabled)
      return true;

   if(tz_shift_hours < -24 || tz_shift_hours > 24)
     {
      PrintFormat("VWAP Error: Timezone shift (%d) out of allowed range [-24..24].", tz_shift_hours);
      return false;
     }

   if(max_history_days < 0)
     {
      PrintFormat("VWAP Error: max_history_days (%d) must be >= 0.", max_history_days);
      return false;
     }

   int parsed_sh = 0, parsed_sm = 0, parsed_eh = 0, parsed_em = 0;
   if(!ParseSessionTime(start_time, parsed_sh, parsed_sm) ||
      !ParseSessionTime(end_time,   parsed_eh, parsed_em))
     {
      PrintFormat("VWAP Error: Invalid custom session time format (start='%s', end='%s'). Expected HH:MM.",
                  start_time, end_time);
      return false;
     }

   m_period           = PERIOD_CUSTOM_SESSION;
   m_volume_type      = vol_type;
   m_tz_shift_seconds = (long)tz_shift_hours * 3600;
   m_max_history_days = max_history_days;
   m_start_hour       = parsed_sh;
   m_start_min        = parsed_sm;
   m_end_hour         = parsed_eh;
   m_end_min          = parsed_em;

   if(m_start_hour == m_end_hour && m_start_min == m_end_min)
      PrintFormat("VWAP Info: Custom session start equals end ('%s'). Running as 24h rolling reset.", start_time);

   CheckRealVolumeSupport();
   return true;
  }

//+------------------------------------------------------------------+
//| Stateless Custom Session In-Time Check                           |
//+------------------------------------------------------------------+
bool CVWAPCalculator::IsTimeInSession(const datetime bar_time)
  {
   long shifted = (long)bar_time + m_tz_shift_seconds;
   if(shifted < 0)
      shifted = 0;

   int current_min = (int)((shifted % VWAP_SECONDS_PER_DAY) / 60);
   int start_min   = m_start_hour * 60 + m_start_min;
   int end_min     = m_end_hour * 60 + m_end_min;

   if(end_min > start_min)
      return (current_min >= start_min && current_min < end_min);
   if(end_min < start_min)
      return (current_min >= start_min || current_min < end_min);

   return true;
  }

//+------------------------------------------------------------------+
//| Protected Internal Engine Core: High-Performance O(1) Loop       |
//+------------------------------------------------------------------+
void CVWAPCalculator::CalculateCore(const int rates_total,
                                    const int prev_calculated,
                                    const datetime &time[],
                                    const double &open[],
                                    const double &high[],
                                    const double &low[],
                                    const double &close[],
                                    const long &tick_volume[],
                                    const long &volume[],
                                    double &vwap_odd[],
                                    double &vwap_even[])
  {
   if(!m_enabled || rates_total < 1)
      return;

   const bool full_recalc = (prev_calculated <= 0 || prev_calculated > rates_total);

// 1. State-safe allocation with reserve capacity (zero wipe on live expansion)
   const int old_odd_sz = ArraySize(vwap_odd);
   if(old_odd_sz != rates_total)
     {
      ArrayResize(vwap_odd,  rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(vwap_even, rates_total, VWAP_RESERVE_CAPACITY);
      ArraySetAsSeries(vwap_odd,  false);
      ArraySetAsSeries(vwap_even, false);

      const int fill_from = (full_recalc || old_odd_sz > rates_total) ? 0 : old_odd_sz;
      for(int k = fill_from; k < rates_total; k++)
        {
         vwap_odd[k]  = EMPTY_VALUE;
         vwap_even[k] = EMPTY_VALUE;
        }
     }
   else
      if(full_recalc)
        {
         ArrayInitialize(vwap_odd,  EMPTY_VALUE);
         ArrayInitialize(vwap_even, EMPTY_VALUE);
        }

   if(ArraySize(m_cache_tpv) != rates_total)
     {
      ArrayResize(m_cache_tpv,        rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(m_cache_vol,        rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(m_cache_period_idx, rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(m_cache_in_session, rates_total, VWAP_RESERVE_CAPACITY);
      ArraySetAsSeries(m_cache_tpv,        false);
      ArraySetAsSeries(m_cache_vol,        false);
      ArraySetAsSeries(m_cache_period_idx, false);
      ArraySetAsSeries(m_cache_in_session, false);
     }

   const int start_index = full_recalc ? 0 : (prev_calculated - 1);

   if(!PrepareSourceData(rates_total, start_index, open, high, low, close))
      return;

   datetime cutoff_time = 0;
   if(m_max_history_days > 0)
      cutoff_time = TimeCurrent() - (datetime)((long)m_max_history_days * VWAP_SECONDS_PER_DAY);

   const int start_min = m_start_hour * 60 + m_start_min;
   const int end_min   = m_end_hour * 60 + m_end_min;

// 2. O(1) State Seeding from previous committed closed bar
   double cum_tpv      = 0.0;
   double cum_vol      = 0.0;
   int    period_index = 0;
   bool   in_session   = false;
   long   prev_t       = 0;
   long   prev_day_id  = -1;

   if(start_index > 0)
     {
      const int base = start_index - 1;
      cum_tpv      = m_cache_tpv[base];
      cum_vol      = m_cache_vol[base];
      period_index = m_cache_period_idx[base];
      in_session   = m_cache_in_session[base];
      prev_t       = (long)time[base] + m_tz_shift_seconds;
      if(prev_t < 0)
         prev_t = 0;
      prev_day_id  = prev_t / VWAP_SECONDS_PER_DAY;
     }

// 3. True O(1) Incremental Loop (evaluates only forming/newly closed bars on live ticks)
   for(int i = start_index; i < rates_total; i++)
     {
      long curr_t = (long)time[i] + m_tz_shift_seconds;
      if(curr_t < 0)
         curr_t = 0;
      const long curr_day_id = curr_t / VWAP_SECONDS_PER_DAY;

      bool new_period = false;

      if(m_period == PERIOD_CUSTOM_SESSION)
        {
         const int curr_min  = (int)((curr_t % VWAP_SECONDS_PER_DAY) / 60);
         bool is_inside;
         if(end_min > start_min)
            is_inside = (curr_min >= start_min && curr_min < end_min);
         else
            if(end_min < start_min)
               is_inside = (curr_min >= start_min || curr_min < end_min);
            else
               is_inside = true;

         if(is_inside)
           {
            if(!in_session || i == 0)
               new_period = true;
            else
              {
               if(end_min > start_min)
                 {
                  // Guard against missing off-session bars across multi-day gaps
                  if(curr_day_id != prev_day_id)
                     new_period = true;
                 }
               else
                  if(end_min < start_min)
                    {
                     if((curr_t - prev_t) >= VWAP_SECONDS_PER_DAY)
                        new_period = true;
                    }
                  else
                    {
                     // 24h rolling custom session resets daily at start_min
                     const int prev_min = (int)((prev_t % VWAP_SECONDS_PER_DAY) / 60);
                     if((curr_t - prev_t) >= VWAP_SECONDS_PER_DAY ||
                        (curr_day_id != prev_day_id && curr_min >= start_min) ||
                        (curr_day_id == prev_day_id && prev_min < start_min && curr_min >= start_min))
                        new_period = true;
                    }
              }
           }
         in_session = is_inside;
        }
      else
        {
         in_session = true;
         if(i == 0)
           {
            new_period = true;
           }
         else
            if(curr_day_id != prev_day_id)
              {
               switch(m_period)
                 {
                  case PERIOD_SESSION:
                     new_period = true;
                     break;

                  case PERIOD_WEEK:
                    {
                     // 1970-01-01 was Thursday (day 0); offset +4 aligns Sunday open as week boundary
                     const long curr_week_id = (curr_day_id + 4) / 7;
                     const long prev_week_id = (prev_day_id + 4) / 7;
                     if(curr_week_id != prev_week_id)
                        new_period = true;
                     break;
                    }

                  case PERIOD_MONTH:
                    {
                     MqlDateTime dt_c, dt_p;
                     TimeToStruct((datetime)curr_t, dt_c);
                     TimeToStruct((datetime)prev_t, dt_p);
                     if(dt_c.mon != dt_p.mon || dt_c.year != dt_p.year)
                        new_period = true;
                     break;
                    }
                 }
              }
        }

      // Reset accumulators on new session/period boundary
      if(new_period)
        {
         cum_tpv = 0.0;
         cum_vol = 0.0;
         period_index++;
        }

      if(in_session)
        {
         long current_vol = (m_volume_type == VOLUME_REAL) ? volume[i] : tick_volume[i];
         if(current_vol < 1)
            current_vol = 1;

         const double vol_d = (double)current_vol;
         cum_tpv += m_typical_price[i] * vol_d;
         cum_vol += vol_d;

         const double vwap_val = (cum_vol > VWAP_EPS_VOLUME) ? (cum_tpv / cum_vol) : EMPTY_VALUE;
         const bool   show     = (time[i] >= cutoff_time);

         // Odd/even alternating buffers eliminate diagonal crossover artifacts across gaps
         if((period_index & 1) != 0)
           {
            vwap_odd[i]  = show ? vwap_val : EMPTY_VALUE;
            vwap_even[i] = EMPTY_VALUE;
           }
         else
           {
            vwap_even[i] = show ? vwap_val : EMPTY_VALUE;
            vwap_odd[i]  = EMPTY_VALUE;
           }
        }
      else
        {
         vwap_odd[i]  = EMPTY_VALUE;
         vwap_even[i] = EMPTY_VALUE;
        }

      // Commit persistent state to cache
      m_cache_tpv[i]        = cum_tpv;
      m_cache_vol[i]        = cum_vol;
      m_cache_period_idx[i] = period_index;
      m_cache_in_session[i] = in_session;

      prev_t      = curr_t;
      prev_day_id = curr_day_id;
     }
  }

//+------------------------------------------------------------------+
//| Interface 1: Backward Compatible 11-Parameter Signature          |
//+------------------------------------------------------------------+
void CVWAPCalculator::Calculate(const int rates_total,
                                const int prev_calculated,
                                const datetime &time[],
                                const double &open[],
                                const double &high[],
                                const double &low[],
                                const double &close[],
                                const long &tick_volume[],
                                const long &volume[],
                                double &vwap_odd[],
                                double &vwap_even[])
  {
   CalculateCore(rates_total, prev_calculated, time, open, high, low, close,
                 tick_volume, volume, vwap_odd, vwap_even);
  }

//+------------------------------------------------------------------+
//| Interface 2: Fused 12-Parameter Signature (With Synchronized TP) |
//+------------------------------------------------------------------+
void CVWAPCalculator::Calculate(const int rates_total,
                                const int prev_calculated,
                                const datetime &time[],
                                const double &open[],
                                const double &high[],
                                const double &low[],
                                const double &close[],
                                const long &tick_volume[],
                                const long &volume[],
                                double &vwap_odd[],
                                double &vwap_even[],
                                double &typical_price_out[])
  {
   CalculateCore(rates_total, prev_calculated, time, open, high, low, close,
                 tick_volume, volume, vwap_odd, vwap_even);

   if(!m_enabled || rates_total < 1)
      return;

   const int old_out_sz = ArraySize(typical_price_out);
   if(old_out_sz != rates_total)
     {
      ArrayResize(typical_price_out, rates_total, VWAP_RESERVE_CAPACITY);
      ArraySetAsSeries(typical_price_out, false);
     }

   const bool full_copy  = (prev_calculated <= 0 || prev_calculated > rates_total || old_out_sz != rates_total);
   const int  copy_start = full_copy ? 0 : (prev_calculated - 1);
   const int  tp_sz      = ArraySize(m_typical_price);
   const int  copy_end   = (tp_sz < rates_total) ? tp_sz : rates_total;

   for(int i = copy_start; i < copy_end; i++)
      typical_price_out[i] = m_typical_price[i];
  }

//+------------------------------------------------------------------+
//| Prepare Price (Standard Typical Price)                           |
//+------------------------------------------------------------------+
bool CVWAPCalculator::PrepareSourceData(const int rates_total, const int start_index,
                                        const double &open[], const double &high[],
                                        const double &low[], const double &close[])
  {
   const int old_sz = ArraySize(m_typical_price);
   if(old_sz != rates_total)
     {
      ArrayResize(m_typical_price, rates_total, VWAP_RESERVE_CAPACITY);
      ArraySetAsSeries(m_typical_price, false);
     }

   const int calc_start = (old_sz == 0) ? 0 : start_index;
   for(int i = calc_start; i < rates_total; i++)
      m_typical_price[i] = (high[i] + low[i] + close[i]) * VWAP_INV_THREE;

   return true;
  }

//+==================================================================+
//|             CLASS 2: CVWAPCalculator_HA (Heikin Ashi)            |
//+==================================================================+
class CVWAPCalculator_HA : public CVWAPCalculator
  {
private:
   CHeikinAshi_Calculator m_ha_calculator;
   double                 m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];

protected:
   virtual bool           PrepareSourceData(const int rates_total, const int start_index,
         const double &open[], const double &high[],
         const double &low[], const double &close[]) override;

public:
                     CVWAPCalculator_HA(void);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CVWAPCalculator_HA::CVWAPCalculator_HA(void)
  {
   ArraySetAsSeries(m_ha_open,  false);
   ArraySetAsSeries(m_ha_high,  false);
   ArraySetAsSeries(m_ha_low,   false);
   ArraySetAsSeries(m_ha_close, false);
  }

//+------------------------------------------------------------------+
//| Prepare Price (Heikin Ashi Typical Price)                        |
//+------------------------------------------------------------------+
bool CVWAPCalculator_HA::PrepareSourceData(const int rates_total, const int start_index,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
  {
   const int old_ha_sz = ArraySize(m_ha_open);
   if(old_ha_sz != rates_total)
     {
      ArrayResize(m_ha_open,  rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(m_ha_high,  rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(m_ha_low,   rates_total, VWAP_RESERVE_CAPACITY);
      ArrayResize(m_ha_close, rates_total, VWAP_RESERVE_CAPACITY);

      ArraySetAsSeries(m_ha_open,  false);
      ArraySetAsSeries(m_ha_high,  false);
      ArraySetAsSeries(m_ha_low,   false);
      ArraySetAsSeries(m_ha_close, false);
     }

   const int ha_start = (old_ha_sz == 0) ? 0 : start_index;

// CHeikinAshi_Calculator skips rates_total < 2; seed bar 0 directly when single bar arrives
   if(rates_total == 1)
     {
      m_ha_open[0]  = (open[0] + close[0]) * 0.5;
      m_ha_close[0] = (open[0] + high[0] + low[0] + close[0]) * 0.25;
      m_ha_high[0]  = high[0];
      m_ha_low[0]   = low[0];
     }
   else
     {
      m_ha_calculator.Calculate(rates_total, ha_start, open, high, low, close,
                                m_ha_open, m_ha_high, m_ha_low, m_ha_close);
     }

   const int old_tp_sz = ArraySize(m_typical_price);
   if(old_tp_sz != rates_total)
     {
      ArrayResize(m_typical_price, rates_total, VWAP_RESERVE_CAPACITY);
      ArraySetAsSeries(m_typical_price, false);
     }

   const int tp_start = (old_tp_sz == 0) ? 0 : ha_start;
   for(int i = tp_start; i < rates_total; i++)
      m_typical_price[i] = (m_ha_high[i] + m_ha_low[i] + m_ha_close[i]) * VWAP_INV_THREE;

   return true;
  }

#endif // VWAP_CALCULATOR_MQH
//+------------------------------------------------------------------+
