//+------------------------------------------------------------------+
//|                               Previous_Highs_Lows_Calculator.mqh |
//|      Quantitative Engine for Multi-Horizon Highs, Lows &         |
//|      Percentile Liquidity Zones (Hour / Day / Week / Month / Yr) |
//|      VERSION 1.00: 2026 Enterprise Edition (Zero-Leak Stack DSP) |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.00"

#ifndef PREVIOUS_HIGHS_LOWS_CALCULATOR_MQH
#define PREVIOUS_HIGHS_LOWS_CALCULATOR_MQH

#include <MyIncludes\DataSync_Tools.mqh>

//--- Frequency Horizon Enum
#ifndef ENUM_PHL_FREQUENCY_DEFINED
#define ENUM_PHL_FREQUENCY_DEFINED
enum ENUM_PHL_FREQUENCY
  {
   PHL_FREQ_HOUR,     // Hourly Highs & Lows (H1)
   PHL_FREQ_DAY,      // Daily Highs & Lows (D1)
   PHL_FREQ_WEEK,     // Weekly Highs & Lows (W1)
   PHL_FREQ_MONTH,    // Monthly Highs & Lows (MN1)
   PHL_FREQ_YEAR      // Yearly Highs & Lows (12M Aggregated from MN1)
  };
#endif

//--- Single Period High/Low Coordinate Struct
struct SPHLLevel
  {
   datetime          time;
   double            high;
   double            low;
  };

//+==================================================================+
//| CLASS: CPreviousHighsLowsCalculator                              |
//+==================================================================+
class CPreviousHighsLowsCalculator
  {
private:
   int                m_show_last;
   ENUM_PHL_FREQUENCY m_frequency;
   double             m_areas_width;

   //--- Instance-Scoped Scratch Arrays (Zero Static Collision)
   double             m_sort_h[];
   double             m_sort_l[];

   double             CalcPercentileSorted(const double &sorted_arr[], const int count, const double pct) const;
   bool               AggregateYearlyLevels(const string symbol, const int target_count,
         SPHLLevel &out_levels[], int &out_count);

public:
                     CPreviousHighsLowsCalculator(void);
                    ~CPreviousHighsLowsCalculator(void) {}

   bool               Init(const int show_last, const ENUM_PHL_FREQUENCY freq, const double areas_width);

   ENUM_TIMEFRAMES    GetBaseTimeframe(void) const;
   int                GetRequiredSyncBars(void) const;

   bool               CalculateLevels(const string symbol,
                                      SPHLLevel &out_levels[],
                                      int &out_count,
                                      double &out_top_max,
                                      double &out_top_pct,
                                      double &out_btm_pct,
                                      double &out_btm_min);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPreviousHighsLowsCalculator::CPreviousHighsLowsCalculator(void) : m_show_last(4),
   m_frequency(PHL_FREQ_DAY),
   m_areas_width(20.0)
  {
   ArraySetAsSeries(m_sort_h, false);
   ArraySetAsSeries(m_sort_l, false);
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CPreviousHighsLowsCalculator::Init(const int show_last, const ENUM_PHL_FREQUENCY freq, const double areas_width)
  {
   m_show_last   = MathMax(1, show_last);
   m_frequency   = freq;
   m_areas_width = MathMax(0.0, MathMin(100.0, areas_width));
   return true;
  }

//+------------------------------------------------------------------+
//| Map Frequency to Base MT5 Timeframe                              |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES CPreviousHighsLowsCalculator::GetBaseTimeframe(void) const
  {
   switch(m_frequency)
     {
      case PHL_FREQ_HOUR:
         return PERIOD_H1;
      case PHL_FREQ_DAY:
         return PERIOD_D1;
      case PHL_FREQ_WEEK:
         return PERIOD_W1;
      case PHL_FREQ_MONTH:
      case PHL_FREQ_YEAR:
      default:
         return PERIOD_MN1;
     }
  }

//+------------------------------------------------------------------+
//| Required Bars for DataSync Readiness Check                       |
//+------------------------------------------------------------------+
int CPreviousHighsLowsCalculator::GetRequiredSyncBars(void) const
  {
   if(m_frequency == PHL_FREQ_YEAR)
      return MathMin(24, (m_show_last + 1) * 12);

   return m_show_last + 1;
  }

//+------------------------------------------------------------------+
//| Exact Linear-Interpolation Percentile on Sorted Ascending Array  |
//+------------------------------------------------------------------+
double CPreviousHighsLowsCalculator::CalcPercentileSorted(const double &sorted_arr[], const int count, const double pct) const
  {
   if(count <= 0)
      return EMPTY_VALUE;
   if(count == 1)
      return sorted_arr[0];

   double p   = MathMax(0.0, MathMin(100.0, pct));
   double pos = (p * 0.01) * (double)(count - 1);
   int    lo  = (int)MathFloor(pos);
   int    hi  = (int)MathCeil(pos);

   if(lo < 0)
      lo = 0;
   if(hi >= count)
      hi = count - 1;
   if(lo == hi)
      return sorted_arr[lo];

   double frac = pos - (double)lo;
   return sorted_arr[lo] + frac * (sorted_arr[hi] - sorted_arr[lo]);
  }

//+------------------------------------------------------------------+
//| Aggregate Monthly Candles into Exact Yearly Highs & Lows         |
//+------------------------------------------------------------------+
bool CPreviousHighsLowsCalculator::AggregateYearlyLevels(const string symbol, const int target_count,
      SPHLLevel &out_levels[], int &out_count)
  {
   out_count = 0;
   int avail = iBars(symbol, PERIOD_MN1);
   if(avail < 1)
      return false;

   int req_months = MathMin(avail, (target_count + 2) * 12);
   MqlRates mn_rates[];
   int copied = CopyRates(symbol, PERIOD_MN1, 0, req_months, mn_rates);
   if(copied < 1)
      return false;

   ArraySetAsSeries(mn_rates, false);

   if(ArraySize(out_levels) < target_count)
      ArrayResize(out_levels, target_count);

   MqlDateTime dt;
   int    cur_year   = -1;
   double yr_high    = -DBL_MAX;
   double yr_low     =  DBL_MAX;
   datetime yr_start = 0;

// Iterate backwards from newest month (0 = forming current year, 1.. = previous years)
   for(int k = copied - 1; k >= 0; k--)
     {
      TimeToStruct(mn_rates[k].time, dt);

      if(cur_year == -1)
        {
         cur_year = dt.year;
         yr_high  = mn_rates[k].high;
         yr_low   = mn_rates[k].low;
         yr_start = mn_rates[k].time;
        }
      else
         if(dt.year == cur_year)
           {
            if(mn_rates[k].high > yr_high)
               yr_high = mn_rates[k].high;
            if(mn_rates[k].low < yr_low)
               yr_low  = mn_rates[k].low;
            yr_start = mn_rates[k].time;
           }
         else
           {
            out_levels[out_count].time = yr_start;
            out_levels[out_count].high = yr_high;
            out_levels[out_count].low  = yr_low;
            out_count++;

            if(out_count >= target_count)
               return true;

            cur_year = dt.year;
            yr_high  = mn_rates[k].high;
            yr_low   = mn_rates[k].low;
            yr_start = mn_rates[k].time;
           }
     }

   if(out_count < target_count && cur_year != -1)
     {
      out_levels[out_count].time = yr_start;
      out_levels[out_count].high = yr_high;
      out_levels[out_count].low  = yr_low;
      out_count++;
     }

   return (out_count > 0);
  }

//+------------------------------------------------------------------+
//| Main Calculation: Extract Levels & Percentile Liquidity Areas    |
//+------------------------------------------------------------------+
bool CPreviousHighsLowsCalculator::CalculateLevels(const string symbol,
      SPHLLevel &out_levels[],
      int &out_count,
      double &out_top_max,
      double &out_top_pct,
      double &out_btm_pct,
      double &out_btm_min)
  {
   out_count   = 0;
   out_top_max = EMPTY_VALUE;
   out_top_pct = EMPTY_VALUE;
   out_btm_pct = EMPTY_VALUE;
   out_btm_min = EMPTY_VALUE;

   int target_count = m_show_last + 1; // index 0 = current period, 1..showLast = previous periods

   if(m_frequency == PHL_FREQ_YEAR)
     {
      if(!AggregateYearlyLevels(symbol, target_count, out_levels, out_count))
         return false;
     }
   else
     {
      ENUM_TIMEFRAMES tf = GetBaseTimeframe();
      int avail = iBars(symbol, tf);
      if(avail < 2)
         return false;

      int to_copy = MathMin(avail, target_count);
      MqlRates rates[];
      int copied = CopyRates(symbol, tf, 0, to_copy, rates);
      if(copied < 1)
         return false;

      ArraySetAsSeries(rates, false);
      if(ArraySize(out_levels) < copied)
         ArrayResize(out_levels, copied);

      // Map chronologically descending into out_levels[0 = newest .. copied-1 = oldest]
      for(int idx = 0; idx < copied; idx++)
        {
         int src = copied - 1 - idx;
         out_levels[idx].time = rates[src].time;
         out_levels[idx].high = rates[src].high;
         out_levels[idx].low  = rates[src].low;
        }
      out_count = copied;
     }

   if(out_count <= 0)
      return false;

// Compute Percentile Liquidity Zone Boundaries (Pine: percentile_linear_interpolation)
   if(ArraySize(m_sort_h) != out_count)
     {
      ArrayResize(m_sort_h, out_count, 64);
      ArrayResize(m_sort_l, out_count, 64);
      ArraySetAsSeries(m_sort_h, false);
      ArraySetAsSeries(m_sort_l, false);
     }

   for(int i = 0; i < out_count; i++)
     {
      m_sort_h[i] = out_levels[i].high;
      m_sort_l[i] = out_levels[i].low;
     }

   ArraySort(m_sort_h);
   ArraySort(m_sort_l);

   out_top_max = m_sort_h[out_count - 1];
   out_top_pct = CalcPercentileSorted(m_sort_h, out_count, 100.0 - m_areas_width);
   out_btm_pct = CalcPercentileSorted(m_sort_l, out_count, m_areas_width);
   out_btm_min = m_sort_l[0];

   return true;
  }

#endif // PREVIOUS_HIGHS_LOWS_CALCULATOR_MQH
//+------------------------------------------------------------------+
