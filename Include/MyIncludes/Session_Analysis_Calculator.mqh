//+------------------------------------------------------------------+
//|                                 Session_Analysis_Calculator.mqh  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.40" // Apex Edition: Centered OLS, gap-safe state machine, price-change guard
#property description "Thread-safe session box, mean, and linear regression analyzer with flicker-free GDI guards."

#ifndef SESSION_ANALYSIS_CALCULATOR_MQH
#define SESSION_ANALYSIS_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//--- Named Constants ---
#define SESS_RESERVE_CAPACITY   2048
#define SESS_INV_THREE          0.3333333333333333
#define SESS_EPS_VAR            1.0e-16
#define SESS_SECONDS_PER_DAY    86400

//+==================================================================+
//|           CLASS 1: CSessionAnalyzer (Base Class)                 |
//+==================================================================+
class CSessionAnalyzer
  {
protected:
   int               m_start_hour, m_start_min;
   int               m_end_hour, m_end_min;
   color             m_color;
   string            m_prefix;
   bool              m_enabled;
   bool              m_fill_box;
   bool              m_show_mean;
   bool              m_show_linreg;
   int               m_max_history_days;

   //--- Persistent chronological source buffers
   double            m_src_high[], m_src_low[], m_src_price[];

   //--- Persistent state for incremental session tracking
   bool              m_in_session;
   int               m_session_start_bar;
   datetime          m_session_start_time;
   long              m_session_day_id;

   //--- GDI object change guards (prevents redundant ObjectMove/Set calls)
   long              m_last_drawn_session_id;
   double            m_last_drawn_high;
   double            m_last_drawn_low;
   double            m_last_drawn_price;
   int               m_last_drawn_end_bar;

   bool              ParseSessionTime(const string value, int &hour_out, int &min_out) const;
   bool              IsTimeInSession(const int current_min) const;
   void              ResetDrawGuards(void);

   virtual bool      PrepareSourceData(int rates_total,
                                       int start_index,
                                       const double &open[],
                                       const double &high[],
                                       const double &low[],
                                       const double &close[],
                                       ENUM_APPLIED_PRICE price_type);

   bool              DrawSession(int start_bar, int end_bar, long session_id, const datetime &time[]);

public:
                     CSessionAnalyzer(void);
   virtual          ~CSessionAnalyzer(void) {};

   bool              Init(bool enabled,
                          string start_time,
                          string end_time,
                          color box_color,
                          bool fill_box,
                          bool show_mean,
                          bool show_linreg,
                          string prefix,
                          int max_history_days);

   bool              Update(int rates_total,
                            int prev_calculated,
                            const datetime &time[],
                            const double &open[],
                            const double &high[],
                            const double &low[],
                            const double &close[],
                            ENUM_APPLIED_PRICE price_type);

   void              Cleanup(void);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CSessionAnalyzer::CSessionAnalyzer(void) :
   m_start_hour(9),
   m_start_min(30),
   m_end_hour(16),
   m_end_min(0),
   m_color(clrSlateBlue),
   m_prefix(""),
   m_enabled(false),
   m_fill_box(false),
   m_show_mean(false),
   m_show_linreg(false),
   m_max_history_days(0),
   m_in_session(false),
   m_session_start_bar(-1),
   m_session_start_time(0),
   m_session_day_id(-1),
   m_last_drawn_session_id(-1),
   m_last_drawn_high(0.0),
   m_last_drawn_low(0.0),
   m_last_drawn_price(0.0),
   m_last_drawn_end_bar(-1)
  {
   ArraySetAsSeries(m_src_high,  false);
   ArraySetAsSeries(m_src_low,   false);
   ArraySetAsSeries(m_src_price, false);
  }

//+------------------------------------------------------------------+
//| Reset object change-detection guards                             |
//+------------------------------------------------------------------+
void CSessionAnalyzer::ResetDrawGuards(void)
  {
   m_last_drawn_session_id = -1;
   m_last_drawn_high       = 0.0;
   m_last_drawn_low        = 0.0;
   m_last_drawn_price      = 0.0;
   m_last_drawn_end_bar    = -1;
  }

//+------------------------------------------------------------------+
//| Validate and parse HH:MM boundary                                |
//+------------------------------------------------------------------+
bool CSessionAnalyzer::ParseSessionTime(const string value, int &hour_out, int &min_out) const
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
//| Init                                                             |
//+------------------------------------------------------------------+
bool CSessionAnalyzer::Init(bool enabled,
                            string start_time,
                            string end_time,
                            color box_color,
                            bool fill_box,
                            bool show_mean,
                            bool show_linreg,
                            string prefix,
                            int max_history_days)
  {
   m_enabled          = enabled;
   m_prefix           = prefix;
   m_color            = box_color;
   m_fill_box         = fill_box;
   m_show_mean        = show_mean;
   m_show_linreg      = show_linreg;
   m_max_history_days = (max_history_days < 0) ? 0 : max_history_days;

   m_in_session         = false;
   m_session_start_bar  = -1;
   m_session_start_time = 0;
   m_session_day_id     = -1;
   ResetDrawGuards();

   if(!m_enabled)
      return true;

   int sh = 0, sm = 0, eh = 0, em = 0;
   if(!ParseSessionTime(start_time, sh, sm) || !ParseSessionTime(end_time, eh, em))
     {
      PrintFormat("SessionAnalyzer Error: Invalid session time format (start='%s', end='%s'). Expected HH:MM.",
                  start_time, end_time);
      return false;
     }

   m_start_hour = sh;
   m_start_min  = sm;
   m_end_hour   = eh;
   m_end_min    = em;
   return true;
  }

//+------------------------------------------------------------------+
//| Stateless session-window membership check (minutes since 00:00)  |
//+------------------------------------------------------------------+
bool CSessionAnalyzer::IsTimeInSession(const int current_min) const
  {
   const int start_min = m_start_hour * 60 + m_start_min;
   const int end_min   = m_end_hour * 60 + m_end_min;

   if(end_min > start_min)
      return (current_min >= start_min && current_min < end_min);
   if(end_min < start_min)
      return (current_min >= start_min || current_min < end_min);

   return true;
  }

//+------------------------------------------------------------------+
//| Cleanup (deletes strictly program-owned prefixed objects)        |
//+------------------------------------------------------------------+
void CSessionAnalyzer::Cleanup(void)
  {
   if(m_prefix != "")
      ObjectsDeleteAll(0, m_prefix);
  }

//+------------------------------------------------------------------+
//| Update: O(1) Incremental Gap-Safe Session State Machine          |
//| Returns true strictly when chart objects were created or moved.  |
//+------------------------------------------------------------------+
bool CSessionAnalyzer::Update(int rates_total,
                              int prev_calculated,
                              const datetime &time[],
                              const double &open[],
                              const double &high[],
                              const double &low[],
                              const double &close[],
                              ENUM_APPLIED_PRICE price_type)
  {
   if(!m_enabled || rates_total < 2)
      return false;

   const bool full_recalc = (prev_calculated <= 0 || prev_calculated > rates_total);
   int start_index = 0;

   if(full_recalc)
     {
      m_in_session         = false;
      m_session_start_bar  = -1;
      m_session_start_time = 0;
      m_session_day_id     = -1;
      ResetDrawGuards();
      start_index          = 0;
     }
   else
     {
      start_index = prev_calculated - 1;
     }

   if(ArraySize(m_src_high) != rates_total)
     {
      ArrayResize(m_src_high,  rates_total, SESS_RESERVE_CAPACITY);
      ArrayResize(m_src_low,   rates_total, SESS_RESERVE_CAPACITY);
      ArrayResize(m_src_price, rates_total, SESS_RESERVE_CAPACITY);

      ArraySetAsSeries(m_src_high,  false);
      ArraySetAsSeries(m_src_low,   false);
      ArraySetAsSeries(m_src_price, false);
     }

   if(!PrepareSourceData(rates_total, start_index, open, high, low, close, price_type))
      return false;

   datetime cutoff_time = 0;
   if(m_max_history_days > 0)
      cutoff_time = TimeCurrent() - (datetime)((long)m_max_history_days * SESS_SECONDS_PER_DAY);

   const int start_min = m_start_hour * 60 + m_start_min;
   const int end_min   = m_end_hour * 60 + m_end_min;

   bool drew_any = false;

   for(int i = start_index; i < rates_total; i++)
     {
      long curr_t = (long)time[i];
      if(curr_t < 0)
         curr_t = 0;

      const long curr_day_id = curr_t / SESS_SECONDS_PER_DAY;
      const int  curr_min    = (int)((curr_t % SESS_SECONDS_PER_DAY) / 60);
      const bool is_inside   = IsTimeInSession(curr_min);

      if(is_inside && !m_in_session)
        {
         m_in_session         = true;
         m_session_start_bar  = i;
         m_session_start_time = time[i];
         m_session_day_id     = curr_day_id;
         ResetDrawGuards();
        }
      else
         if(is_inside && m_in_session)
           {
            // Guard against merging distinct sessions when off-session bars are missing
            bool forced_rollover = false;
            if(end_min > start_min)
              {
               if(curr_day_id != m_session_day_id)
                  forced_rollover = true;
              }
            else
               if(end_min < start_min)
                 {
                  if((curr_t - (long)m_session_start_time) >= SESS_SECONDS_PER_DAY)
                     forced_rollover = true;
                 }
               else
                 {
                  if((curr_t - (long)m_session_start_time) >= SESS_SECONDS_PER_DAY ||
                     (i > 0 && curr_day_id != m_session_day_id && curr_min >= start_min))
                     forced_rollover = true;
                 }

            if(forced_rollover)
              {
               if(i > 0 && time[i - 1] >= cutoff_time)
                 {
                  const long prev_session_id = (long)m_session_start_time / SESS_SECONDS_PER_DAY;
                  if(DrawSession(m_session_start_bar, i - 1, prev_session_id, time))
                     drew_any = true;
                 }

               m_session_start_bar  = i;
               m_session_start_time = time[i];
               m_session_day_id     = curr_day_id;
               ResetDrawGuards();
              }
           }
         else
            if(!is_inside && m_in_session)
              {
               m_in_session = false;

               if(i > 0 && time[i - 1] >= cutoff_time)
                 {
                  const long closed_session_id = (long)m_session_start_time / SESS_SECONDS_PER_DAY;
                  if(DrawSession(m_session_start_bar, i - 1, closed_session_id, time))
                     drew_any = true;
                 }

               m_session_start_bar  = -1;
               m_session_start_time = 0;
               m_session_day_id     = -1;
               ResetDrawGuards();
              }

      // Live update of active forming session
      if(m_in_session && time[i] >= cutoff_time)
        {
         const long active_session_id = (long)m_session_start_time / SESS_SECONDS_PER_DAY;
         if(DrawSession(m_session_start_bar, i, active_session_id, time))
            drew_any = true;
        }
     }

   return drew_any;
  }

//+------------------------------------------------------------------+
//| DrawSession: Flicker-free Object Upsert + Centered 2-Pass OLS    |
//+------------------------------------------------------------------+
bool CSessionAnalyzer::DrawSession(int start_bar, int end_bar, long session_id, const datetime &time[])
  {
   if(start_bar < 0 || end_bar < start_bar)
      return false;

   const int count    = end_bar - start_bar + 1;
   const int high_idx = ArrayMaximum(m_src_high, start_bar, count);
   const int low_idx  = ArrayMinimum(m_src_low,  start_bar, count);
   if(high_idx < 0 || low_idx < 0)
      return false;

   const double session_high = m_src_high[high_idx];
   const double session_low  = m_src_low[low_idx];
   const double live_price   = m_src_price[end_bar];

   const bool session_changed    = (session_id != m_last_drawn_session_id);
   const bool boundaries_changed = (session_changed ||
                                    session_high != m_last_drawn_high ||
                                    session_low  != m_last_drawn_low  ||
                                    end_bar      != m_last_drawn_end_bar);
   const bool stats_changed      = (boundaries_changed || live_price != m_last_drawn_price);

   bool modified = false;

// 1. Session Range Rectangle
   const string box_name = m_prefix + "Box_" + (string)session_id;
   if(ObjectFind(0, box_name) < 0)
     {
      if(ObjectCreate(0, box_name, OBJ_RECTANGLE, 0, time[start_bar], session_high, time[end_bar], session_low))
        {
         ObjectSetInteger(0, box_name, OBJPROP_COLOR, m_color);
         ObjectSetInteger(0, box_name, OBJPROP_STYLE, STYLE_SOLID);
         ObjectSetInteger(0, box_name, OBJPROP_BACK, true);
         ObjectSetInteger(0, box_name, OBJPROP_FILL, m_fill_box);
         ObjectSetInteger(0, box_name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, box_name, OBJPROP_HIDDEN, true);
         modified = true;
        }
     }
   else
      if(boundaries_changed)
        {
         ObjectMove(0, box_name, 0, time[start_bar], session_high);
         ObjectMove(0, box_name, 1, time[end_bar],   session_low);
         modified = true;
        }

// 2. Mean & Centered 2-Pass OLS Linear Regression Trendline (only when price/bounds change)
   if((m_show_mean || m_show_linreg) && stats_changed)
     {
      // Pass 1: Exact arithmetic mean
      double sum_y = 0.0;
      for(int i = start_bar; i <= end_bar; i++)
         sum_y += m_src_price[i];

      const double inv_n  = 1.0 / (double)count;
      const double mean_y = sum_y * inv_n;

      if(m_show_mean)
        {
         const string mean_name = m_prefix + "Mean_" + (string)session_id;
         if(ObjectFind(0, mean_name) < 0)
           {
            if(ObjectCreate(0, mean_name, OBJ_TREND, 0, time[start_bar], mean_y, time[end_bar], mean_y))
              {
               ObjectSetInteger(0, mean_name, OBJPROP_COLOR, m_color);
               ObjectSetInteger(0, mean_name, OBJPROP_STYLE, STYLE_SOLID);
               ObjectSetInteger(0, mean_name, OBJPROP_WIDTH, 1);
               ObjectSetInteger(0, mean_name, OBJPROP_SELECTABLE, false);
               ObjectSetInteger(0, mean_name, OBJPROP_HIDDEN, true);
               ObjectSetInteger(0, mean_name, OBJPROP_RAY_RIGHT, false);
               ObjectSetInteger(0, mean_name, OBJPROP_RAY_LEFT, false);
               modified = true;
              }
           }
         else
           {
            ObjectMove(0, mean_name, 0, time[start_bar], mean_y);
            ObjectMove(0, mean_name, 1, time[end_bar],   mean_y);
            modified = true;
           }
        }

      if(m_show_linreg && count > 1)
        {
         // Pass 2: Centered covariance Sxy with closed-form Sxx (eliminates cancellation)
         const double n      = (double)count;
         const double mean_x = (n - 1.0) * 0.5;
         const double sxx    = n * (n * n - 1.0) / 12.0;

         if(sxx > SESS_EPS_VAR)
           {
            double sxy = 0.0;
            for(int k = 0; k < count; k++)
              {
               const double dx = (double)k - mean_x;
               const double dy = m_src_price[start_bar + k] - mean_y;
               sxy += dx * dy;
              }

            const double slope       = sxy / sxx;
            const double start_price = mean_y - slope * mean_x;
            const double end_price   = mean_y + slope * mean_x;

            const string lr_name = m_prefix + "LinReg_" + (string)session_id;
            if(ObjectFind(0, lr_name) < 0)
              {
               if(ObjectCreate(0, lr_name, OBJ_TREND, 0, time[start_bar], start_price, time[end_bar], end_price))
                 {
                  ObjectSetInteger(0, lr_name, OBJPROP_COLOR, m_color);
                  ObjectSetInteger(0, lr_name, OBJPROP_STYLE, STYLE_SOLID);
                  ObjectSetInteger(0, lr_name, OBJPROP_WIDTH, 1);
                  ObjectSetInteger(0, lr_name, OBJPROP_SELECTABLE, false);
                  ObjectSetInteger(0, lr_name, OBJPROP_HIDDEN, true);
                  ObjectSetInteger(0, lr_name, OBJPROP_RAY_RIGHT, false);
                  ObjectSetInteger(0, lr_name, OBJPROP_RAY_LEFT, false);
                  modified = true;
                 }
              }
            else
              {
               ObjectMove(0, lr_name, 0, time[start_bar], start_price);
               ObjectMove(0, lr_name, 1, time[end_bar],   end_price);
               modified = true;
              }
           }
        }
     }

   m_last_drawn_session_id = session_id;
   m_last_drawn_high       = session_high;
   m_last_drawn_low        = session_low;
   m_last_drawn_price      = live_price;
   m_last_drawn_end_bar    = end_bar;

   return modified;
  }

//+------------------------------------------------------------------+
//| Prepare Source Data (Standard OHLC)                              |
//+------------------------------------------------------------------+
bool CSessionAnalyzer::PrepareSourceData(int rates_total,
      int start_index,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[],
      ENUM_APPLIED_PRICE price_type)
  {
   if(start_index < 0)
      start_index = 0;

   for(int i = start_index; i < rates_total; i++)
     {
      m_src_high[i] = high[i];
      m_src_low[i]  = low[i];

      switch(price_type)
        {
         case PRICE_OPEN:
            m_src_price[i] = open[i];
            break;
         case PRICE_HIGH:
            m_src_price[i] = high[i];
            break;
         case PRICE_LOW:
            m_src_price[i] = low[i];
            break;
         case PRICE_MEDIAN:
            m_src_price[i] = (high[i] + low[i]) * 0.5;
            break;
         case PRICE_TYPICAL:
            m_src_price[i] = (high[i] + low[i] + close[i]) * SESS_INV_THREE;
            break;
         case PRICE_WEIGHTED:
            m_src_price[i] = (high[i] + low[i] + 2.0 * close[i]) * 0.25;
            break;
         default:
            m_src_price[i] = close[i];
            break;
        }
     }
   return true;
  }

//+==================================================================+
//|             CLASS 2: CSessionAnalyzer_HA (Heikin Ashi)           |
//+==================================================================+
class CSessionAnalyzer_HA : public CSessionAnalyzer
  {
private:
   CHeikinAshi_Calculator m_ha_calculator;
   double                 m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];
   int                    m_ha_valid_bars;

protected:
   virtual bool      PrepareSourceData(int rates_total,
                                       int start_index,
                                       const double &open[],
                                       const double &high[],
                                       const double &low[],
                                       const double &close[],
                                       ENUM_APPLIED_PRICE price_type) override;

public:
                     CSessionAnalyzer_HA(void);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CSessionAnalyzer_HA::CSessionAnalyzer_HA(void) :
   m_ha_valid_bars(0)
  {
   ArraySetAsSeries(m_ha_open,  false);
   ArraySetAsSeries(m_ha_high,  false);
   ArraySetAsSeries(m_ha_low,   false);
   ArraySetAsSeries(m_ha_close, false);
  }

//+------------------------------------------------------------------+
//| Prepare Source Data (Heikin Ashi, Cold-Start Safe)               |
//+------------------------------------------------------------------+
bool CSessionAnalyzer_HA::PrepareSourceData(int rates_total,
      int start_index,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[],
      ENUM_APPLIED_PRICE price_type)
  {
   if(rates_total < 1)
      return false;

   if(start_index < 0)
      start_index = 0;

   const int old_ha_sz = ArraySize(m_ha_open);
   if(old_ha_sz != rates_total)
     {
      ArrayResize(m_ha_open,  rates_total, SESS_RESERVE_CAPACITY);
      ArrayResize(m_ha_high,  rates_total, SESS_RESERVE_CAPACITY);
      ArrayResize(m_ha_low,   rates_total, SESS_RESERVE_CAPACITY);
      ArrayResize(m_ha_close, rates_total, SESS_RESERVE_CAPACITY);

      ArraySetAsSeries(m_ha_open,  false);
      ArraySetAsSeries(m_ha_high,  false);
      ArraySetAsSeries(m_ha_low,   false);
      ArraySetAsSeries(m_ha_close, false);
     }

   int ha_start = start_index;
   if(old_ha_sz == 0 || m_ha_valid_bars <= 0 || rates_total < m_ha_valid_bars)
      ha_start = 0;
   else
      if(ha_start >= m_ha_valid_bars)
         ha_start = m_ha_valid_bars - 1;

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

   m_ha_valid_bars = rates_total;

   const int copy_start = MathMin(start_index, ha_start);
   for(int i = copy_start; i < rates_total; i++)
     {
      m_src_high[i] = m_ha_high[i];
      m_src_low[i]  = m_ha_low[i];

      switch(price_type)
        {
         case PRICE_OPEN:
            m_src_price[i] = m_ha_open[i];
            break;
         case PRICE_HIGH:
            m_src_price[i] = m_ha_high[i];
            break;
         case PRICE_LOW:
            m_src_price[i] = m_ha_low[i];
            break;
         case PRICE_MEDIAN:
            m_src_price[i] = (m_ha_high[i] + m_ha_low[i]) * 0.5;
            break;
         case PRICE_TYPICAL:
            m_src_price[i] = (m_ha_high[i] + m_ha_low[i] + m_ha_close[i]) * SESS_INV_THREE;
            break;
         case PRICE_WEIGHTED:
            m_src_price[i] = (m_ha_high[i] + m_ha_low[i] + 2.0 * m_ha_close[i]) * 0.25;
            break;
         default:
            m_src_price[i] = m_ha_close[i];
            break;
        }
     }
   return true;
  }

#endif // SESSION_ANALYSIS_CALCULATOR_MQH
//+------------------------------------------------------------------+
