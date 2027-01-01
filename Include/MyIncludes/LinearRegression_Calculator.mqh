//+------------------------------------------------------------------+
//|                                 LinearRegression_Calculator.mqh  |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "4.10" // Apex Edition: Centered OLS, HA cold-start fix, zero-heap reserve
#property description "Thread-safe Linear Regression engine (Moving, Static Channel, Slope & R-Squared)."

#ifndef LINEAR_REGRESSION_CALCULATOR_MQH
#define LINEAR_REGRESSION_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//--- Shared Channel Deviation Mode Enum ---
#ifndef ENUM_CHANNEL_MODE_DEFINED
#define ENUM_CHANNEL_MODE_DEFINED
enum ENUM_CHANNEL_MODE
  {
   DEVIATION_STANDARD,   // Standard deviation residual channel (scaled by deviations)
   DEVIATION_MAXIMUM     // Maximum absolute residual envelope (unscaled)
  };
#endif

//--- Named Constants ---
#define LINREG_RESERVE_CAPACITY  2048
#define LINREG_INV_THREE         0.3333333333333333
#define LINREG_EPS_VAR           1.0e-16

//+==================================================================+
//|         CLASS 1: CLinearRegressionCalculator (Base Class)        |
//+==================================================================+
class CLinearRegressionCalculator
  {
protected:
   int               m_period;
   ENUM_CHANNEL_MODE m_channel_mode;
   double            m_deviations;

   //--- Precomputed X-axis constants (for x = 0..N-1)
   double            m_sum_x;
   double            m_sum_x2;
   double            m_denom_x;
   double            m_mean_x;
   double            m_sxx;
   double            m_inv_sxx;
   double            m_inv_period;

   //--- State tracking for ghost-free static channel cleanup
   int               m_last_static_start;

   //--- Persistent chronological price buffer
   double            m_price[];

   //--- Centered 2-pass OLS evaluation over window [win_start .. win_start + m_period - 1]
   void              EvaluateWindowOLS(const int win_start,
                                       double &out_mean_y,
                                       double &out_slope,
                                       double &out_r2,
                                       double &out_dev_offset,
                                       const bool calc_r2,
                                       const bool calc_dev) const;

   virtual bool      PreparePriceSeries(int rates_total,
                                        int start_index,
                                        ENUM_APPLIED_PRICE price_type,
                                        const double &open[],
                                        const double &high[],
                                        const double &low[],
                                        const double &close[]);

public:
                     CLinearRegressionCalculator(void);
   virtual          ~CLinearRegressionCalculator(void) {};

   //--- Reset cached internal state (call on prev_calculated == 0 or history refresh)
   virtual void      ResetState(void);

   //--- Init 1: Full (For Channels)
   bool              Init(int period, ENUM_CHANNEL_MODE mode, double deviations);

   //--- Init 2: Simple (For R2/Slope only)
   bool              Init(int period);

   //--- Method 1: Moving Regression (The "Wavy" line)
   void              CalculateMoving(int rates_total,
                                     int prev_calculated,
                                     const double &open[],
                                     const double &high[],
                                     const double &low[],
                                     const double &close[],
                                     ENUM_APPLIED_PRICE price_type,
                                     double &middle_buffer[],
                                     double &upper_buffer[],
                                     double &lower_buffer[]);

   //--- Method 2: Static Channel (The "Straight" segment for most recent N bars)
   void              CalculateStaticChannel(int rates_total,
         const double &open[],
         const double &high[],
         const double &low[],
         const double &close[],
         ENUM_APPLIED_PRICE price_type,
         double &middle_buffer[],
         double &upper_buffer[],
         double &lower_buffer[]);

   //--- Method 3: Rolling Statistics (Slope, R-Squared, Endpoint Forecast)
   void              CalculateState(int rates_total,
                                    int prev_calculated,
                                    const double &open[],
                                    const double &high[],
                                    const double &low[],
                                    const double &close[],
                                    ENUM_APPLIED_PRICE price_type,
                                    double &out_slope[],
                                    double &out_r2[],
                                    double &out_forecast[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CLinearRegressionCalculator::CLinearRegressionCalculator(void) :
   m_period(2),
   m_channel_mode(DEVIATION_STANDARD),
   m_deviations(2.0),
   m_sum_x(0.0),
   m_sum_x2(0.0),
   m_denom_x(0.0),
   m_mean_x(0.0),
   m_sxx(0.0),
   m_inv_sxx(0.0),
   m_inv_period(0.5),
   m_last_static_start(-1)
  {
   ArraySetAsSeries(m_price, false);
  }

//+------------------------------------------------------------------+
//| Reset internal dynamic state                                     |
//+------------------------------------------------------------------+
void CLinearRegressionCalculator::ResetState(void)
  {
   m_last_static_start = -1;
  }

//+------------------------------------------------------------------+
//| Init (Full)                                                      |
//+------------------------------------------------------------------+
bool CLinearRegressionCalculator::Init(int period, ENUM_CHANNEL_MODE mode, double deviations)
  {
   if(period < 2)
      return false;

   if(mode == DEVIATION_STANDARD && deviations <= 0.0)
      return false;

   m_period       = period;
   m_channel_mode = mode;
   m_deviations   = (deviations <= 0.0) ? 2.0 : deviations;
   m_inv_period   = 1.0 / (double)m_period;

// Closed-form sums & centered moments for x = 0..N-1 (overflow-safe in double)
   const double n = (double)m_period;
   m_sum_x      = n * (n - 1.0) * 0.5;
   m_sum_x2     = n * (n - 1.0) * (2.0 * n - 1.0) / 6.0;
   m_denom_x    = n * m_sum_x2 - m_sum_x * m_sum_x;

   m_mean_x     = (n - 1.0) * 0.5;
   m_sxx        = n * (n * n - 1.0) / 12.0;
   m_inv_sxx    = (m_sxx > LINREG_EPS_VAR) ? (1.0 / m_sxx) : 0.0;

   ResetState();
   return true;
  }

//+------------------------------------------------------------------+
//| Init (Simple)                                                    |
//+------------------------------------------------------------------+
bool CLinearRegressionCalculator::Init(int period)
  {
   return Init(period, DEVIATION_STANDARD, 2.0);
  }

//+------------------------------------------------------------------+
//| Centered 2-Pass OLS Kernel (Eliminates Catastrophic Cancellation)|
//+------------------------------------------------------------------+
void CLinearRegressionCalculator::EvaluateWindowOLS(const int win_start,
      double &out_mean_y,
      double &out_slope,
      double &out_r2,
      double &out_dev_offset,
      const bool calc_r2,
      const bool calc_dev) const
  {
// Pass 1: Mean of y
   double sum_y = 0.0;
   for(int k = 0; k < m_period; k++)
      sum_y += m_price[win_start + k];

   out_mean_y = sum_y * m_inv_period;

// Pass 2: Centered covariance Sxy and variance Syy
   double sxy = 0.0;
   double syy = 0.0;
   for(int k = 0; k < m_period; k++)
     {
      const double dx = (double)k - m_mean_x;
      const double dy = m_price[win_start + k] - out_mean_y;
      sxy += dx * dy;
      if(calc_r2)
         syy += dy * dy;
     }

   out_slope = (m_sxx > LINREG_EPS_VAR) ? (sxy * m_inv_sxx) : 0.0;

// Coefficient of determination (strictly clamped to [0.0, 1.0])
   if(calc_r2)
     {
      if(m_sxx > LINREG_EPS_VAR && syy > LINREG_EPS_VAR)
        {
         double r2 = (sxy * sxy) / (m_sxx * syy);
         if(r2 < 0.0)
            r2 = 0.0;
         else
            if(r2 > 1.0)
               r2 = 1.0;
         out_r2 = r2;
        }
      else
        {
         out_r2 = 0.0;
        }
     }
   else
     {
      out_r2 = 0.0;
     }

// Deviation offset computed directly from residuals (preserves accuracy even when R2 -> 1)
   if(calc_dev)
     {
      if(m_channel_mode == DEVIATION_STANDARD)
        {
         double dev_sum_sq = 0.0;
         for(int k = 0; k < m_period; k++)
           {
            const double dx  = (double)k - m_mean_x;
            const double dy  = m_price[win_start + k] - out_mean_y;
            const double res = dy - out_slope * dx;
            dev_sum_sq += res * res;
           }
         const double variance = MathMax(0.0, dev_sum_sq * m_inv_period);
         out_dev_offset = m_deviations * MathSqrt(variance);
        }
      else
        {
         // DEVIATION_MAXIMUM envelopes every residual in the window (unscaled)
         double max_dev = 0.0;
         for(int k = 0; k < m_period; k++)
           {
            const double dx  = (double)k - m_mean_x;
            const double dy  = m_price[win_start + k] - out_mean_y;
            const double dev = MathAbs(dy - out_slope * dx);
            if(dev > max_dev)
               max_dev = dev;
           }
         out_dev_offset = max_dev;
        }
     }
   else
     {
      out_dev_offset = 0.0;
     }
  }

//+------------------------------------------------------------------+
//| Method 1: Moving Regression (Wavy)                               |
//+------------------------------------------------------------------+
void CLinearRegressionCalculator::CalculateMoving(int rates_total,
      int prev_calculated,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[],
      ENUM_APPLIED_PRICE price_type,
      double &middle_buffer[],
      double &upper_buffer[],
      double &lower_buffer[])
  {
   if(rates_total < m_period)
      return;

   const bool full_recalc = (prev_calculated <= 0 || prev_calculated > rates_total);
   if(full_recalc)
     {
      ResetState();
      for(int w = 0; w < m_period - 1; w++)
        {
         middle_buffer[w] = EMPTY_VALUE;
         upper_buffer[w]  = EMPTY_VALUE;
         lower_buffer[w]  = EMPTY_VALUE;
        }
     }

   const int start_index = full_recalc ? 0 : (prev_calculated - 1);

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, LINREG_RESERVE_CAPACITY);
      ArraySetAsSeries(m_price, false);
     }

   if(!PreparePriceSeries(rates_total, start_index, price_type, open, high, low, close))
      return;

   const int loop_start = MathMax(m_period - 1, start_index);

   for(int i = loop_start; i < rates_total; i++)
     {
      const int win_start = i - m_period + 1;
      double mean_y = 0.0, slope = 0.0, r2 = 0.0, dev_offset = 0.0;
      EvaluateWindowOLS(win_start, mean_y, slope, r2, dev_offset, false, true);

      // Endpoint value at k = m_period - 1 equals mean_y + slope * m_mean_x
      const double reg_end = mean_y + slope * m_mean_x;
      middle_buffer[i] = reg_end;
      upper_buffer[i]  = reg_end + dev_offset;
      lower_buffer[i]  = reg_end - dev_offset;
     }
  }

//+------------------------------------------------------------------+
//| Method 2: Static Channel (Straight Segment for Most Recent N)    |
//+------------------------------------------------------------------+
void CLinearRegressionCalculator::CalculateStaticChannel(int rates_total,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[],
      ENUM_APPLIED_PRICE price_type,
      double &middle_buffer[],
      double &upper_buffer[],
      double &lower_buffer[])
  {
   if(rates_total < m_period)
      return;

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, LINREG_RESERVE_CAPACITY);
      ArraySetAsSeries(m_price, false);
     }

   const int start_prep = rates_total - m_period;
   if(!PreparePriceSeries(rates_total, start_prep, price_type, open, high, low, close))
      return;

// Clear any stale segment left behind when chart advances by 1 or more bars
   if(m_last_static_start >= 0 && m_last_static_start < start_prep)
     {
      const int clear_end = (start_prep < rates_total) ? start_prep : rates_total;
      for(int c = m_last_static_start; c < clear_end; c++)
        {
         middle_buffer[c] = EMPTY_VALUE;
         upper_buffer[c]  = EMPTY_VALUE;
         lower_buffer[c]  = EMPTY_VALUE;
        }
     }
   else
      if(start_prep > 0)
        {
         middle_buffer[start_prep - 1] = EMPTY_VALUE;
         upper_buffer[start_prep - 1]  = EMPTY_VALUE;
         lower_buffer[start_prep - 1]  = EMPTY_VALUE;
        }

   m_last_static_start = start_prep;

// Compute centered OLS & residual deviation for [start_prep .. rates_total - 1]
   double mean_y = 0.0, slope = 0.0, r2 = 0.0, dev_offset = 0.0;
   EvaluateWindowOLS(start_prep, mean_y, slope, r2, dev_offset, false, true);

// Render the straight regression segment and parallel channel boundaries
   for(int k = 0; k < m_period; k++)
     {
      const int    bar_index = start_prep + k;
      const double reg_val   = mean_y + slope * ((double)k - m_mean_x);

      middle_buffer[bar_index] = reg_val;
      upper_buffer[bar_index]  = reg_val + dev_offset;
      lower_buffer[bar_index]  = reg_val - dev_offset;
     }
  }

//+------------------------------------------------------------------+
//| Method 3: Rolling Statistics (Slope, R-Squared, Forecast)        |
//+------------------------------------------------------------------+
void CLinearRegressionCalculator::CalculateState(int rates_total,
      int prev_calculated,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[],
      ENUM_APPLIED_PRICE price_type,
      double &out_slope[],
      double &out_r2[],
      double &out_forecast[])
  {
   if(rates_total < m_period)
      return;

   const bool full_recalc = (prev_calculated <= 0 || prev_calculated > rates_total);
   if(full_recalc)
     {
      ResetState();
      for(int w = 0; w < m_period - 1; w++)
        {
         out_slope[w]    = EMPTY_VALUE;
         out_r2[w]       = EMPTY_VALUE;
         out_forecast[w] = EMPTY_VALUE;
        }
     }

   const int start_index = full_recalc ? 0 : (prev_calculated - 1);

   if(ArraySize(m_price) != rates_total)
     {
      ArrayResize(m_price, rates_total, LINREG_RESERVE_CAPACITY);
      ArraySetAsSeries(m_price, false);
     }

   if(!PreparePriceSeries(rates_total, start_index, price_type, open, high, low, close))
      return;

   const int loop_start = MathMax(m_period - 1, start_index);

   for(int i = loop_start; i < rates_total; i++)
     {
      const int win_start = i - m_period + 1;
      double mean_y = 0.0, slope = 0.0, r2 = 0.0, dev_offset = 0.0;
      EvaluateWindowOLS(win_start, mean_y, slope, r2, dev_offset, true, false);

      out_slope[i]    = slope;
      out_r2[i]       = r2;
      out_forecast[i] = mean_y + slope * m_mean_x;
     }
  }

//+------------------------------------------------------------------+
//| Prepare Price (Standard OHLC)                                    |
//+------------------------------------------------------------------+
bool CLinearRegressionCalculator::PreparePriceSeries(int rates_total,
      int start_index,
      ENUM_APPLIED_PRICE price_type,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[])
  {
   if(start_index < 0)
      start_index = 0;

   for(int i = start_index; i < rates_total; i++)
     {
      switch(price_type)
        {
         case PRICE_CLOSE:
            m_price[i] = close[i];
            break;
         case PRICE_OPEN:
            m_price[i] = open[i];
            break;
         case PRICE_HIGH:
            m_price[i] = high[i];
            break;
         case PRICE_LOW:
            m_price[i] = low[i];
            break;
         case PRICE_MEDIAN:
            m_price[i] = (high[i] + low[i]) * 0.5;
            break;
         case PRICE_TYPICAL:
            m_price[i] = (high[i] + low[i] + close[i]) * LINREG_INV_THREE;
            break;
         case PRICE_WEIGHTED:
            m_price[i] = (high[i] + low[i] + 2.0 * close[i]) * 0.25;
            break;
         default:
            m_price[i] = close[i];
            break;
        }
     }
   return true;
  }

//+==================================================================+
//|             CLASS 2: CLinearRegressionCalculator_HA              |
//+==================================================================+
class CLinearRegressionCalculator_HA : public CLinearRegressionCalculator
  {
private:
   CHeikinAshi_Calculator m_ha_calculator;
   double                 m_ha_open[], m_ha_high[], m_ha_low[], m_ha_close[];
   int                    m_ha_valid_bars;

protected:
   virtual bool      PreparePriceSeries(int rates_total,
                                        int start_index,
                                        ENUM_APPLIED_PRICE price_type,
                                        const double &open[],
                                        const double &high[],
                                        const double &low[],
                                        const double &close[]) override;

public:
                     CLinearRegressionCalculator_HA(void);
   virtual void      ResetState(void) override;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CLinearRegressionCalculator_HA::CLinearRegressionCalculator_HA(void) :
   m_ha_valid_bars(0)
  {
   ArraySetAsSeries(m_ha_open,  false);
   ArraySetAsSeries(m_ha_high,  false);
   ArraySetAsSeries(m_ha_low,   false);
   ArraySetAsSeries(m_ha_close, false);
  }

//+------------------------------------------------------------------+
//| Reset HA validity cursor along with base static cursor           |
//+------------------------------------------------------------------+
void CLinearRegressionCalculator_HA::ResetState(void)
  {
   CLinearRegressionCalculator::ResetState();
   m_ha_valid_bars = 0;
  }

//+------------------------------------------------------------------+
//| Prepare Price (Heikin Ashi, Cold-Start Safe)                     |
//+------------------------------------------------------------------+
bool CLinearRegressionCalculator_HA::PreparePriceSeries(int rates_total,
      int start_index,
      ENUM_APPLIED_PRICE price_type,
      const double &open[],
      const double &high[],
      const double &low[],
      const double &close[])
  {
   if(rates_total < 1)
      return false;

   if(start_index < 0)
      start_index = 0;

   const int old_ha_sz = ArraySize(m_ha_open);
   if(old_ha_sz != rates_total)
     {
      ArrayResize(m_ha_open,  rates_total, LINREG_RESERVE_CAPACITY);
      ArrayResize(m_ha_high,  rates_total, LINREG_RESERVE_CAPACITY);
      ArrayResize(m_ha_low,   rates_total, LINREG_RESERVE_CAPACITY);
      ArrayResize(m_ha_close, rates_total, LINREG_RESERVE_CAPACITY);

      ArraySetAsSeries(m_ha_open,  false);
      ArraySetAsSeries(m_ha_high,  false);
      ArraySetAsSeries(m_ha_low,   false);
      ArraySetAsSeries(m_ha_close, false);
     }

// Ensure recursive HA state is computed from bar 0 on cold start or history shrink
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
      switch(price_type)
        {
         case PRICE_CLOSE:
            m_price[i] = m_ha_close[i];
            break;
         case PRICE_OPEN:
            m_price[i] = m_ha_open[i];
            break;
         case PRICE_HIGH:
            m_price[i] = m_ha_high[i];
            break;
         case PRICE_LOW:
            m_price[i] = m_ha_low[i];
            break;
         case PRICE_MEDIAN:
            m_price[i] = (m_ha_high[i] + m_ha_low[i]) * 0.5;
            break;
         case PRICE_TYPICAL:
            m_price[i] = (m_ha_high[i] + m_ha_low[i] + m_ha_close[i]) * LINREG_INV_THREE;
            break;
         case PRICE_WEIGHTED:
            m_price[i] = (m_ha_high[i] + m_ha_low[i] + 2.0 * m_ha_close[i]) * 0.25;
            break;
         default:
            m_price[i] = m_ha_close[i];
            break;
        }
     }
   return true;
  }

#endif // LINEAR_REGRESSION_CALCULATOR_MQH
//+------------------------------------------------------------------+
