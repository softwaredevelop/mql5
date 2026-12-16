//+------------------------------------------------------------------+
//|                                               Fractal_Engine.mqh |
//|        Universal Calculation Engine for Fractal Geometry,        |
//|        Sevcik Waveform Dimension, Ehlers Box-Counting & Hurst    |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "2.10" // Unified FDI_SEVCIK_* / FDI_EHLERS_* Enum Naming & 100% Backward Compatible Aliases
#property description "Core DSP engine for Fractal Dimension, Chaos Ratio, and Hurst Exponent calculations."

#ifndef FRACTAL_ENGINE_MQH
#define FRACTAL_ENGINE_MQH

//--- Unified Method Enumeration for Fractal Dimension Scaling
#ifndef ENUM_FDI_METHOD_DEFINED
#define ENUM_FDI_METHOD_DEFINED
enum ENUM_FDI_METHOD
  {
   FDI_SEVCIK_BROWNIAN  = 0, // Sevcik Brownian (Normalized, D=1.50 Baseline)
   FDI_SEVCIK_CANONICAL = 1, // Sevcik Canonical 1998 (Original Chaos* Suite)
   FDI_SEVCIK_RETAIL    = 2, // Sevcik Retail (Legacy +ln(2) Approximation)
   FDI_EHLERS_CLASSIC   = 3  // Ehlers Classic (High/Low Dual-Segment Box Ratio)
  };

//--- Backward-Compatible Legacy Aliases (Preserves Compilation of Older Callers)
#define FDI_NORMALIZED_BROWNIAN FDI_SEVCIK_BROWNIAN
#define FDI_CANONICAL_SEVCIK    FDI_SEVCIK_CANONICAL
#define FDI_RETAIL_CLASSIC      FDI_SEVCIK_RETAIL
#endif

//+==================================================================+
//|             CLASS: CFractalEngine                                |
//+==================================================================+
class CFractalEngine
  {
private:
   int               m_period;
   int               m_eff_period;
   int               m_half_period;
   ENUM_FDI_METHOD   m_method;

   // Precalculated Sevcik ALU Invariants
   double            m_diff_x;
   double            m_diff_x_sq;
   double            m_log_denom;
   double            m_inv_log_denom;

   // Precalculated Ehlers & Shared Log ALU Invariants
   double            m_inv_eff_period;
   double            m_inv_half_period;
   double            m_ln2;
   double            m_inv_ln2;

   double            CalculatePathLengthHL(const int idx, const int length,
                                           const double &high_series[], const double &low_series[]) const;
   double            CalculateEhlersPoint1D(const int idx, const int length,
         const double &price_series[], const double prev_d) const;
   double            CalculateEhlersPointHL(const int idx, const int length,
         const double &high_series[], const double &low_series[],
         const double prev_d) const;
   double            ScaleChaos(const double fdi) const;

public:
                     CFractalEngine(void);
                    ~CFractalEngine(void) {};

   bool              Init(const int period, const ENUM_FDI_METHOD method = FDI_SEVCIK_BROWNIAN);
   int               GetPeriod(void)          const { return m_period; }
   int               GetEffectivePeriod(void) const { return m_eff_period; }
   ENUM_FDI_METHOD   GetMethod(void)          const { return m_method; }

   // Pure 1-D Series Evaluation Kernels (100% Backward Compatible)
   double            CalculatePathLength(const int idx, const int length, const double &price_series[]) const;
   double            CalculateFDIPoint(const int idx, const int length, const double &price_series[], const double prev_d = 1.0) const;
   double            CalculateChaosPoint(const int idx, const int length, const double &price_series[], const double prev_d = 1.0) const;
   double            CalculateHurstPoint(const int idx, const int length, const double &price_series[], const double prev_d = 1.0) const;

   // High/Low Dual-Series Evaluation Kernels (Native for Ehlers Box-Counting & OHLC)
   double            CalculateFDIPointHL(const int idx, const int length, const double &high_series[], const double &low_series[], const double prev_d = 1.0) const;
   double            CalculateChaosPointHL(const int idx, const int length, const double &high_series[], const double &low_series[], const double prev_d = 1.0) const;
   double            CalculateHurstPointHL(const int idx, const int length, const double &high_series[], const double &low_series[], const double prev_d = 1.0) const;

   double            GetTheoreticalRandomWalkD(void) const;
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CFractalEngine::CFractalEngine(void) :
   m_period(30),
   m_eff_period(30),
   m_half_period(15),
   m_method(FDI_SEVCIK_BROWNIAN),
   m_diff_x(1.0 / 29.0),
   m_diff_x_sq((1.0 / 29.0) * (1.0 / 29.0)),
   m_log_denom(MathLog(29.0)),
   m_inv_log_denom(1.0 / MathLog(29.0)),
   m_inv_eff_period(1.0 / 30.0),
   m_inv_half_period(1.0 / 15.0),
   m_ln2(MathLog(2.0)),
   m_inv_ln2(1.0 / MathLog(2.0))
  {
  }

//+------------------------------------------------------------------+
//| Initialization (Precomputes Coordinate Stepping & Denominators)  |
//+------------------------------------------------------------------+
bool CFractalEngine::Init(const int period, const ENUM_FDI_METHOD method)
  {
   m_method  = method;
   m_ln2     = MathLog(2.0);
   m_inv_ln2 = 1.0 / m_ln2;

   if(m_method == FDI_EHLERS_CLASSIC)
     {
      m_period      = (period < 2) ? 2 : period;
      m_eff_period  = ((m_period & 1) != 0) ? (m_period + 1) : m_period; // Must be even for dual-segment split
      m_half_period = m_eff_period / 2;
     }
   else
     {
      m_period      = (period < 5) ? 5 : period;
      m_eff_period  = m_period;
      m_half_period = m_eff_period / 2;
     }

   m_inv_eff_period  = 1.0 / (double)m_eff_period;
   m_inv_half_period = (m_half_period > 0) ? (1.0 / (double)m_half_period) : 1.0;

   m_diff_x    = 1.0 / (double)(m_eff_period - 1);
   m_diff_x_sq = m_diff_x * m_diff_x;

   if(m_method == FDI_SEVCIK_BROWNIAN)
      m_log_denom = MathLog((double)(m_eff_period - 1));
   else
      m_log_denom = MathLog(2.0 * (double)(m_eff_period - 1));

   m_inv_log_denom = (m_log_denom > 1.0e-9) ? (1.0 / m_log_denom) : 1.0;

   return true;
  }

//+------------------------------------------------------------------+
//| Theoretical Random Walk Dimension Baseline                       |
//+------------------------------------------------------------------+
double CFractalEngine::GetTheoreticalRandomWalkD(void) const
  {
   if(m_method == FDI_SEVCIK_BROWNIAN || m_method == FDI_EHLERS_CLASSIC)
      return 1.50;

   if(m_method == FDI_SEVCIK_CANONICAL)
      return 1.0 + (0.5 * MathLog((double)(m_eff_period - 1)) * m_inv_log_denom);

   return 1.0 + ((0.5 * MathLog((double)(m_eff_period - 1)) + m_ln2) * m_inv_log_denom);
  }

//+------------------------------------------------------------------+
//| Compute Waveform Path Length in the Unit Square (1-D Series)     |
//+------------------------------------------------------------------+
double CFractalEngine::CalculatePathLength(const int idx, const int length, const double &price_series[]) const
  {
   if(idx < length - 1 || length < 2)
      return 1.0;

   int win_start = idx - length + 1;
   double max_val = price_series[win_start];
   double min_val = price_series[win_start];

   for(int k = 1; k < length; k++)
     {
      double p = price_series[win_start + k];
      if(p > max_val)
         max_val = p;
      if(p < min_val)
         min_val = p;
     }

   double price_range = max_val - min_val;
   if(price_range <= 1.0e-9)
      return 1.0;

   double dx_sq     = (length == m_eff_period) ? m_diff_x_sq : ((1.0 / (double)(length - 1)) * (1.0 / (double)(length - 1)));
   double inv_range = 1.0 / price_range;
   double path_length = 0.0;

   for(int k = 1; k < length; k++)
     {
      double diff_y = (price_series[win_start + k] - price_series[win_start + k - 1]) * inv_range;
      path_length += MathSqrt(dx_sq + (diff_y * diff_y));
     }

   return (path_length > 1.0e-9) ? path_length : 1.0e-9;
  }

//+------------------------------------------------------------------+
//| Compute Waveform Path Length on Median (H+L)*0.5 (Zero-Heap)     |
//+------------------------------------------------------------------+
double CFractalEngine::CalculatePathLengthHL(const int idx, const int length,
      const double &high_series[], const double &low_series[]) const
  {
   if(idx < length - 1 || length < 2)
      return 1.0;

   int win_start = idx - length + 1;
   double p0      = (high_series[win_start] + low_series[win_start]) * 0.5;
   double max_val = p0;
   double min_val = p0;

   for(int k = 1; k < length; k++)
     {
      double p = (high_series[win_start + k] + low_series[win_start + k]) * 0.5;
      if(p > max_val)
         max_val = p;
      if(p < min_val)
         min_val = p;
     }

   double price_range = max_val - min_val;
   if(price_range <= 1.0e-9)
      return 1.0;

   double dx_sq     = (length == m_eff_period) ? m_diff_x_sq : ((1.0 / (double)(length - 1)) * (1.0 / (double)(length - 1)));
   double inv_range = 1.0 / price_range;
   double path_length = 0.0;
   double prev_p = p0;

   for(int k = 1; k < length; k++)
     {
      double cur_p  = (high_series[win_start + k] + low_series[win_start + k]) * 0.5;
      double diff_y = (cur_p - prev_p) * inv_range;
      path_length  += MathSqrt(dx_sq + (diff_y * diff_y));
      prev_p        = cur_p;
     }

   return (path_length > 1.0e-9) ? path_length : 1.0e-9;
  }

//+------------------------------------------------------------------+
//| Ehlers Dual-Segment Box-Counting Ratio (1-D Array Fallback)      |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateEhlersPoint1D(const int idx, const int length,
      const double &price_series[], const double prev_d) const
  {
   int eff_len = ((length & 1) != 0) ? (length + 1) : length;
   if(eff_len < 2 || idx < eff_len - 1)
      return MathMax(1.0, MathMin(2.0, prev_d));

   int half_len  = eff_len / 2;
   int win_start = idx - eff_len + 1;
   int mid_start = idx - half_len + 1;

   double hh1 = price_series[mid_start];
   double ll1 = price_series[mid_start];
   for(int k = mid_start + 1; k <= idx; k++)
     {
      double v = price_series[k];
      if(v > hh1)
         hh1 = v;
      if(v < ll1)
         ll1 = v;
     }

   double hh2 = price_series[win_start];
   double ll2 = price_series[win_start];
   for(int k = win_start + 1; k < mid_start; k++)
     {
      double v = price_series[k];
      if(v > hh2)
         hh2 = v;
      if(v < ll2)
         ll2 = v;
     }

   double hh3 = (hh1 > hh2) ? hh1 : hh2;
   double ll3 = (ll1 < ll2) ? ll1 : ll2;

   double inv_len  = (eff_len == m_eff_period) ? m_inv_eff_period  : (1.0 / (double)eff_len);
   double inv_half = (eff_len == m_eff_period) ? m_inv_half_period : (1.0 / (double)half_len);

   double n1 = (hh1 - ll1) * inv_half;
   double n2 = (hh2 - ll2) * inv_half;
   double n3 = (hh3 - ll3) * inv_len;

   if(n1 > 1.0e-12 && n2 > 1.0e-12 && n3 > 1.0e-12)
     {
      double raw_d = MathLog((n1 + n2) / n3) * m_inv_ln2;
      return MathMax(1.0, MathMin(2.0, raw_d));
     }

   return MathMax(1.0, MathMin(2.0, prev_d));
  }

//+------------------------------------------------------------------+
//| Ehlers Dual-Segment Box-Counting Ratio (Native High/Low Series)  |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateEhlersPointHL(const int idx, const int length,
      const double &high_series[], const double &low_series[],
      const double prev_d) const
  {
   int eff_len = ((length & 1) != 0) ? (length + 1) : length;
   if(eff_len < 2 || idx < eff_len - 1)
      return MathMax(1.0, MathMin(2.0, prev_d));

   int half_len  = eff_len / 2;
   int win_start = idx - eff_len + 1;
   int mid_start = idx - half_len + 1;

   double hh1 = high_series[mid_start];
   double ll1 = low_series[mid_start];
   for(int k = mid_start + 1; k <= idx; k++)
     {
      if(high_series[k] > hh1)
         hh1 = high_series[k];
      if(low_series[k] < ll1)
         ll1 = low_series[k];
     }

   double hh2 = high_series[win_start];
   double ll2 = low_series[win_start];
   for(int k = win_start + 1; k < mid_start; k++)
     {
      if(high_series[k] > hh2)
         hh2 = high_series[k];
      if(low_series[k] < ll2)
         ll2 = low_series[k];
     }

   double hh3 = (hh1 > hh2) ? hh1 : hh2;
   double ll3 = (ll1 < ll2) ? ll1 : ll2;

   double inv_len  = (eff_len == m_eff_period) ? m_inv_eff_period  : (1.0 / (double)eff_len);
   double inv_half = (eff_len == m_eff_period) ? m_inv_half_period : (1.0 / (double)half_len);

   double n1 = (hh1 - ll1) * inv_half;
   double n2 = (hh2 - ll2) * inv_half;
   double n3 = (hh3 - ll3) * inv_len;

   if(n1 > 1.0e-12 && n2 > 1.0e-12 && n3 > 1.0e-12)
     {
      double raw_d = MathLog((n1 + n2) / n3) * m_inv_ln2;
      return MathMax(1.0, MathMin(2.0, raw_d));
     }

   return MathMax(1.0, MathMin(2.0, prev_d));
  }

//+------------------------------------------------------------------+
//| Method-Aware Chaos Ratio Normalization [0.0, 1.0]                |
//| - Ehlers / Brownian span full [1.0, 2.0] -> (D - 1.0)            |
//| - Canonical / Retail Sevcik preserve (D - 1.0) / 0.5 legacy scale|
//+------------------------------------------------------------------+
double CFractalEngine::ScaleChaos(const double fdi) const
  {
   double chaos;
   if(m_method == FDI_EHLERS_CLASSIC || m_method == FDI_SEVCIK_BROWNIAN)
      chaos = fdi - 1.0;
   else
      chaos = (fdi - 1.0) * 2.0;

   return MathMax(0.0, MathMin(1.0, chaos));
  }

//+------------------------------------------------------------------+
//| Compute Fractal Dimension D [1.0, 2.0] (1-D Series)              |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateFDIPoint(const int idx, const int length, const double &price_series[], const double prev_d) const
  {
   if(m_method == FDI_EHLERS_CLASSIC)
      return CalculateEhlersPoint1D(idx, length, price_series, prev_d);

   double path_length = CalculatePathLength(idx, length, price_series);
   double ln_L = MathLog(path_length);

   if(m_method == FDI_SEVCIK_BROWNIAN || m_method == FDI_SEVCIK_CANONICAL)
     {
      double inv_denom = (length == m_eff_period) ? m_inv_log_denom :
                         ((m_method == FDI_SEVCIK_BROWNIAN) ? (1.0 / MathLog((double)(length - 1))) : (1.0 / MathLog(2.0 * (double)(length - 1))));
      return 1.0 + (ln_L * inv_denom);
     }

// FDI_SEVCIK_RETAIL
   double inv_denom = (length == m_eff_period) ? m_inv_log_denom : (1.0 / MathLog(2.0 * (double)(length - 1)));
   return 1.0 + ((ln_L + m_ln2) * inv_denom);
  }

//+------------------------------------------------------------------+
//| Compute Fractal Dimension D [1.0, 2.0] (High/Low Series)         |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateFDIPointHL(const int idx, const int length,
      const double &high_series[], const double &low_series[],
      const double prev_d) const
  {
   if(m_method == FDI_EHLERS_CLASSIC)
      return CalculateEhlersPointHL(idx, length, high_series, low_series, prev_d);

   double path_length = CalculatePathLengthHL(idx, length, high_series, low_series);
   double ln_L = MathLog(path_length);

   if(m_method == FDI_SEVCIK_BROWNIAN || m_method == FDI_SEVCIK_CANONICAL)
     {
      double inv_denom = (length == m_eff_period) ? m_inv_log_denom :
                         ((m_method == FDI_SEVCIK_BROWNIAN) ? (1.0 / MathLog((double)(length - 1))) : (1.0 / MathLog(2.0 * (double)(length - 1))));
      return 1.0 + (ln_L * inv_denom);
     }

   double inv_denom = (length == m_eff_period) ? m_inv_log_denom : (1.0 / MathLog(2.0 * (double)(length - 1)));
   return 1.0 + ((ln_L + m_ln2) * inv_denom);
  }

//+------------------------------------------------------------------+
//| Compute Normalized Chaos Ratio [0.0, 1.0] (1-D Series)           |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateChaosPoint(const int idx, const int length, const double &price_series[], const double prev_d) const
  {
   return ScaleChaos(CalculateFDIPoint(idx, length, price_series, prev_d));
  }

//+------------------------------------------------------------------+
//| Compute Normalized Chaos Ratio [0.0, 1.0] (High/Low Series)      |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateChaosPointHL(const int idx, const int length,
      const double &high_series[], const double &low_series[],
      const double prev_d) const
  {
   return ScaleChaos(CalculateFDIPointHL(idx, length, high_series, low_series, prev_d));
  }

//+------------------------------------------------------------------+
//| Compute Hurst Exponent H = 2.0 - D [0.0, 1.0] (1-D Series)       |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateHurstPoint(const int idx, const int length, const double &price_series[], const double prev_d) const
  {
   double fdi = CalculateFDIPoint(idx, length, price_series, prev_d);
   return MathMax(0.0, MathMin(1.0, 2.0 - fdi));
  }

//+------------------------------------------------------------------+
//| Compute Hurst Exponent H = 2.0 - D [0.0, 1.0] (High/Low Series)  |
//+------------------------------------------------------------------+
double CFractalEngine::CalculateHurstPointHL(const int idx, const int length,
      const double &high_series[], const double &low_series[],
      const double prev_d) const
  {
   double fdi = CalculateFDIPointHL(idx, length, high_series, low_series, prev_d);
   return MathMax(0.0, MathMin(1.0, 2.0 - fdi));
  }

#endif // FRACTAL_ENGINE_MQH
//+------------------------------------------------------------------+
