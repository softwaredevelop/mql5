//+------------------------------------------------------------------+
//|                                    Ehlers_Squeeze_Calculator.mqh |
//|      DSP Engine for Ehlers Volatility Squeeze & Momentum         |
//|      VERSION 1.11: Clean-Slate 11-Param API & Independent Band   |
//|                    Period, Pure Ehlers Composition & O(1) Tick   |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.11"

#ifndef EHLERS_SQUEEZE_CALCULATOR_MQH
#define EHLERS_SQUEEZE_CALCULATOR_MQH

#include <MyIncludes\Ehlers_Bands_Calculator.mqh>
#include <MyIncludes\Ehlers_Channel_Calculator.mqh>

//--- Ehlers Squeeze Momentum Method Enum
#ifndef ENUM_EHLERS_SQZ_MOM_TYPE_DEFINED
#define ENUM_EHLERS_SQZ_MOM_TYPE_DEFINED
enum ENUM_EHLERS_SQZ_MOM_TYPE
  {
   SQZ_MOM_SUPERSMOOTHER,     // Ehlers SuperSmoother (Zero-Aliasing)
   SQZ_MOM_ULTIMATESMOOTHER,  // Ehlers UltimateSmoother (Zero-Lag)
   SQZ_MOM_LINREG             // Classical Linear Regression Endpoint
  };
#endif

//+==================================================================+
//| HELPER CLASS: CEhlersBandsSqueezeAccessor                        |
//| Purpose: Exposes O(1) read access to single-pass prepared price  |
//|          and Synthetic HA candles without altering               |
//|          Ehlers_Bands_Calculator.mqh or running a 2nd HA pass.   |
//+==================================================================+
class CEhlersBandsSqueezeAccessor : public CEhlersBandsCalculator
  {
public:
   double            GetPriceAt(const int index) const
     {
      if(index < 0 || index >= ArraySize(m_price))
         return EMPTY_VALUE;
      return m_price[index];
     }

   double            GetHAHighAt(const int index) const
     {
      if(index < 0 || index >= ArraySize(m_ha_high))
         return EMPTY_VALUE;
      return m_ha_high[index];
     }

   double            GetHALowAt(const int index) const
     {
      if(index < 0 || index >= ArraySize(m_ha_low))
         return EMPTY_VALUE;
      return m_ha_low[index];
     }

   double            GetHACloseAt(const int index) const
     {
      if(index < 0 || index >= ArraySize(m_ha_close))
         return EMPTY_VALUE;
      return m_ha_close[index];
     }
  };

//+==================================================================+
//| CLASS: CEhlersSqueezeCalculator                                  |
//+==================================================================+
class CEhlersSqueezeCalculator
  {
private:
   //--- Embedded Stack Composition Engines
   CEhlersBandsSqueezeAccessor m_eb_calc;
   CEhlersChannelCalculator    m_ec_calc;
   CEhlersSmootherCalculator   m_mom_smoother;

   //--- Core Configuration
   ENUM_SMOOTHER_TYPE          m_smoother_type;
   int                         m_period;
   ENUM_EHLERS_BANDS_MODE      m_bands_mode;
   int                         m_band_period;
   double                      m_eb_mult;
   int                         m_atr_period;
   double                      m_ec_mult;
   ENUM_ATR_SOURCE             m_atr_source;
   ENUM_APPLIED_PRICE_HA_ALL   m_source_price;
   ENUM_EHLERS_SQZ_MOM_TYPE    m_mom_type;
   int                         m_mom_period;

   //--- Precomputed Linear Regression Constants (Calculated ONCE in Init)
   double                      m_half_len;
   double                      m_inv_mom_period;
   double                      m_inv_sum_xx;

   //--- Persistent State Buffers (Instance-Scoped)
   double                      m_eb_up[], m_eb_lo[], m_eb_mid[];
   double                      m_ec_up[], m_ec_lo[], m_ec_mid[];
   double                      m_delta[];
   double                      m_mom_state[];

   double                      CalculateLinRegEndPoint(const int bar_idx, const double &src_array[]) const;

public:
                     CEhlersSqueezeCalculator(void);
                    ~CEhlersSqueezeCalculator(void) {}

   bool                      Init(const ENUM_SMOOTHER_TYPE smoother_type,
                                  const int period,
                                  const ENUM_EHLERS_BANDS_MODE bands_mode,
                                  const int band_period,
                                  const double eb_mult,
                                  const int atr_period,
                                  const double ec_mult,
                                  const ENUM_ATR_SOURCE atr_source,
                                  const ENUM_EHLERS_SQZ_MOM_TYPE mom_type,
                                  const int mom_period,
                                  const ENUM_APPLIED_PRICE_HA_ALL price_source);

   void                      Calculate(const int rates_total, const int prev_calculated,
                                       const double &open[], const double &high[],
                                       const double &low[], const double &close[],
                                       double &out_mom[], double &out_mom_color[],
                                       double &out_sqz_val[], double &out_sqz_color[]);

   int                       GetRequiredWarmup(void) const
     {
      int channel_warmup = MathMax(MathMax(m_period, m_band_period), m_atr_period);
      return MathMax(channel_warmup, m_period + m_mom_period);
     }
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CEhlersSqueezeCalculator::CEhlersSqueezeCalculator(void) : m_smoother_type(SUPERSMOOTHER),
   m_period(20),
   m_bands_mode(BANDS_CLASSIC_STDEV),
   m_band_period(20),
   m_eb_mult(2.0),
   m_atr_period(20),
   m_ec_mult(1.5),
   m_atr_source(ATR_SOURCE_STANDARD),
   m_source_price(PRICE_CLOSE_STD),
   m_mom_type(SQZ_MOM_SUPERSMOOTHER),
   m_mom_period(20),
   m_half_len(9.5),
   m_inv_mom_period(0.05),
   m_inv_sum_xx(12.0 / (20.0 * 399.0))
  {
   ArraySetAsSeries(m_eb_up,    false);
   ArraySetAsSeries(m_eb_lo,    false);
   ArraySetAsSeries(m_eb_mid,   false);
   ArraySetAsSeries(m_ec_up,    false);
   ArraySetAsSeries(m_ec_lo,    false);
   ArraySetAsSeries(m_ec_mid,   false);
   ArraySetAsSeries(m_delta,    false);
   ArraySetAsSeries(m_mom_state,false);
  }

//+------------------------------------------------------------------+
//| Clean-Slate Unified Initialization                               |
//+------------------------------------------------------------------+
bool CEhlersSqueezeCalculator::Init(const ENUM_SMOOTHER_TYPE smoother_type,
                                    const int period,
                                    const ENUM_EHLERS_BANDS_MODE bands_mode,
                                    const int band_period,
                                    const double eb_mult,
                                    const int atr_period,
                                    const double ec_mult,
                                    const ENUM_ATR_SOURCE atr_source,
                                    const ENUM_EHLERS_SQZ_MOM_TYPE mom_type,
                                    const int mom_period,
                                    const ENUM_APPLIED_PRICE_HA_ALL price_source)
  {
   m_smoother_type = smoother_type;
   m_period        = MathMax(5, period);
   m_bands_mode    = bands_mode;
   m_band_period   = MathMax(2, band_period);
   m_eb_mult       = (eb_mult <= 0.0) ? 2.0 : eb_mult;
   m_atr_period    = MathMax(1, atr_period);
   m_ec_mult       = (ec_mult <= 0.0) ? 1.5 : ec_mult;
   m_atr_source    = atr_source;
   m_mom_type      = mom_type;
   m_mom_period    = MathMax(2, mom_period);
   m_source_price  = price_source;

// 1. Precompute Linear Regression Constants (Used when m_mom_type == SQZ_MOM_LINREG)
   double len       = (double)m_mom_period;
   m_half_len       = (len - 1.0) * 0.5;
   m_inv_mom_period = 1.0 / len;
   double sum_xx    = len * (len * len - 1.0) / 12.0;
   m_inv_sum_xx     = (sum_xx > 1.0e-9) ? (1.0 / sum_xx) : 0.0;

// 2. Initialize Ehlers Bands Engine (Independent Smooth & Band Periods)
   if(!m_eb_calc.Init(m_period, m_band_period, m_eb_mult, m_smoother_type, m_bands_mode, m_source_price))
      return false;

// 3. Initialize Ehlers Channel Engine (Independent ATR Period & Source)
   if(!m_ec_calc.Init(m_period, m_smoother_type, m_atr_period, m_ec_mult, m_atr_source, m_source_price))
      return false;

// 4. Initialize Ehlers Momentum Smoother (When Ehlers Momentum mode is active)
   if(m_mom_type != SQZ_MOM_LINREG)
     {
      ENUM_SMOOTHER_TYPE mom_smoother_type = (m_mom_type == SQZ_MOM_ULTIMATESMOOTHER) ? ULTIMATESMOOTHER : SUPERSMOOTHER;
      if(!m_mom_smoother.Init(m_mom_period, mom_smoother_type, SOURCE_PRICE, PRICE_CLOSE_STD))
         return false;
     }

   return true;
  }

//+------------------------------------------------------------------+
//| Division-Free Closed-Form Linear Regression Endpoint             |
//+------------------------------------------------------------------+
double CEhlersSqueezeCalculator::CalculateLinRegEndPoint(const int bar_idx, const double &src_array[]) const
  {
   if(bar_idx < m_mom_period - 1)
      return 0.0;

   double sum_y  = 0.0;
   double sum_xy = 0.0;

   for(int k = 0; k < m_mom_period; k++)
     {
      int idx  = bar_idx - (m_mom_period - 1 - k);
      double y = src_array[idx];
      double x = (double)k - m_half_len;

      sum_y  += y;
      sum_xy += x * y;
     }

   double slope     = sum_xy * m_inv_sum_xx;
   double intercept = sum_y * m_inv_mom_period;

   return intercept + slope * m_half_len;
  }

//+------------------------------------------------------------------+
//| Main Incremental Ehlers Squeeze & Momentum Calculation Loop      |
//+------------------------------------------------------------------+
void CEhlersSqueezeCalculator::Calculate(const int rates_total, const int prev_calculated,
      const double &open[], const double &high[],
      const double &low[], const double &close[],
      double &out_mom[], double &out_mom_color[],
      double &out_sqz_val[], double &out_sqz_color[])
  {
   int warmup = GetRequiredWarmup();
   if(rates_total <= warmup)
      return;

// Ensure capacity of internal working registers without wiping recursive state
   if(ArraySize(m_eb_up) != rates_total)
     {
      ArrayResize(m_eb_up,     rates_total, 2048);
      ArrayResize(m_eb_lo,     rates_total, 2048);
      ArrayResize(m_eb_mid,    rates_total, 2048);
      ArrayResize(m_ec_up,     rates_total, 2048);
      ArrayResize(m_ec_lo,     rates_total, 2048);
      ArrayResize(m_ec_mid,    rates_total, 2048);
      ArrayResize(m_delta,     rates_total, 2048);
      ArrayResize(m_mom_state, rates_total, 2048);

      ArraySetAsSeries(m_eb_up,     false);
      ArraySetAsSeries(m_eb_lo,     false);
      ArraySetAsSeries(m_eb_mid,    false);
      ArraySetAsSeries(m_ec_up,     false);
      ArraySetAsSeries(m_ec_lo,     false);
      ArraySetAsSeries(m_ec_mid,    false);
      ArraySetAsSeries(m_delta,     false);
      ArraySetAsSeries(m_mom_state, false);
     }

// 1. Run Ehlers Bands Engine (Argument order: upper, lower, middle)
   m_eb_calc.Calculate(rates_total, prev_calculated, open, high, low, close,
                       m_eb_up, m_eb_lo, m_eb_mid);

// 2. Run Ehlers Channel Engine (Argument order: middle, upper, lower)
   m_ec_calc.Calculate(rates_total, prev_calculated, open, high, low, close,
                       m_ec_mid, m_ec_up, m_ec_lo);

   int start_index = (prev_calculated > 0) ? (prev_calculated - 1) : 0;
   bool is_ha      = (m_source_price <= PRICE_HA_CLOSE);

   int delta_start = MathMax(m_period - 1, start_index);

// Sanitize pre-delta elements strictly on cold start (protects Ehlers Smoother seeding at 0..2)
   if(prev_calculated == 0)
     {
      int pre_delta = MathMin(delta_start, rates_total);
      for(int i = 0; i < pre_delta; i++)
         m_delta[i] = 0.0;
     }

// 3. Compute Ehlers Delta Series: Price - Avg(DonchianMid + EhlersMidline)
   for(int i = delta_start; i < rates_total; i++)
     {
      double highest_h = is_ha ? m_eb_calc.GetHAHighAt(i)  : high[i];
      double lowest_l  = is_ha ? m_eb_calc.GetHALowAt(i)   : low[i];
      double c_price   = is_ha ? m_eb_calc.GetHACloseAt(i) : close[i];

      if(highest_h == EMPTY_VALUE)
         highest_h = high[i];
      if(lowest_l == EMPTY_VALUE)
         lowest_l = low[i];
      if(c_price == EMPTY_VALUE)
         c_price = close[i];

      for(int k = 1; k < m_period; k++)
        {
         int idx = i - k;
         if(idx < 0)
            break;

         double h_val = is_ha ? m_eb_calc.GetHAHighAt(idx) : high[idx];
         double l_val = is_ha ? m_eb_calc.GetHALowAt(idx)  : low[idx];

         if(h_val != EMPTY_VALUE && h_val > highest_h)
            highest_h = h_val;
         if(l_val != EMPTY_VALUE && l_val < lowest_l)
            lowest_l  = l_val;
        }

      double mid_val = m_eb_mid[i];
      if(mid_val == EMPTY_VALUE)
         mid_val = c_price;

      double donchian_mid = (highest_h + lowest_l) * 0.5;
      double avg_baseline = (donchian_mid + mid_val) * 0.5;
      m_delta[i]          = c_price - avg_baseline;
     }

// 4. If Ehlers Smoother Momentum is active, smooth m_delta[] into isolated m_mom_state[]
   if(m_mom_type != SQZ_MOM_LINREG)
      m_mom_smoother.Calculate(rates_total, prev_calculated, m_delta, m_delta, m_delta, m_delta, m_mom_state);

   int channel_warmup = MathMax(MathMax(m_period, m_band_period), m_atr_period);
   int mom_start      = MathMax(start_index, MathMax(channel_warmup, m_period + m_mom_period - 1));

// Clean pre-warmup zones strictly on fresh calculation
   if(prev_calculated == 0)
     {
      int clear_limit = MathMin(mom_start, rates_total);
      for(int i = 0; i < clear_limit; i++)
        {
         out_mom[i]       = 0.0;
         out_mom_color[i] = 0.0;
         out_sqz_val[i]   = EMPTY_VALUE;
         out_sqz_color[i] = 0.0;
        }
     }

// 5. Output Squeeze State & 4-Color Momentum Histogram
   for(int i = mom_start; i < rates_total; i++)
     {
      // --- A. Squeeze Condition (Ehlers Bands strictly inside Ehlers Channel) ---
      bool is_squeeze = (m_eb_up[i] != EMPTY_VALUE && m_eb_lo[i] != EMPTY_VALUE &&
                         m_ec_up[i] != EMPTY_VALUE && m_ec_lo[i] != EMPTY_VALUE) &&
                        (m_eb_up[i] < m_ec_up[i]) && (m_eb_lo[i] > m_ec_lo[i]);

      out_sqz_val[i]   = 0.0;
      out_sqz_color[i] = is_squeeze ? 1.0 : 0.0; // 0 = Lime (Fired), 1 = Red (Squeeze Active)

      // --- B. Momentum Value ---
      double cur_mom = (m_mom_type == SQZ_MOM_LINREG) ? CalculateLinRegEndPoint(i, m_delta) : m_mom_state[i];
      out_mom[i] = cur_mom;

      // --- C. 4-Color Thermal Momentum Classification ---
      double prev_mom = (i > mom_start) ? out_mom[i - 1] : 0.0;

      if(cur_mom >= 0.0)
         out_mom_color[i] = (cur_mom >= prev_mom) ? 0.0 : 1.0; // 0 = Expanding Bull, 1 = Decelerating Bull
      else
         out_mom_color[i] = (cur_mom <= prev_mom) ? 2.0 : 3.0; // 2 = Expanding Bear, 3 = Decelerating Bear
     }
  }

#endif // EHLERS_SQUEEZE_CALCULATOR_MQH
//+------------------------------------------------------------------+