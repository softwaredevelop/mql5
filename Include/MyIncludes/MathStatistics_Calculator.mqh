//+------------------------------------------------------------------+
//|                                    MathStatistics_Calculator.mqh |
//|      Engine for Financial Statistics (Beta, Alpha, Correlation). |
//|      VERSION 2.00: Include Guard, ALU Multiplication, NaN/Zero   |
//|                    Division Guards & 100% Backward Compatibility |
//|                                        Copyright 2026, xxxxxxxx  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "2.00"

#ifndef MATH_STATISTICS_CALCULATOR_MQH
#define MATH_STATISTICS_CALCULATOR_MQH

//+==================================================================+
//| CLASS: CMathStatisticsCalculator                                 |
//+==================================================================+
class CMathStatisticsCalculator
  {
public:
                     CMathStatisticsCalculator(void) {};
                    ~CMathStatisticsCalculator(void) {};

   //--- Calculate Beta (Sensitivity to Benchmark): Cov(Asset, Bench) / Var(Bench)
   double            CalculateBeta(const double &asset_returns[], const double &bench_returns[])
     {
      int n = MathMin(ArraySize(asset_returns), ArraySize(bench_returns));
      if(n < 2)
         return 0.0;

      double mean_asset = Mean(asset_returns, n);
      double mean_bench = Mean(bench_returns, n);

      double cov = Covariance(asset_returns, mean_asset, bench_returns, mean_bench, n);
      double var = Variance(bench_returns, mean_bench, n);

      if(var <= 1.0e-16)
         return 0.0;
      return cov / var;
     }

   //--- Calculate Alpha (Excess Return)
   double            CalculateAlpha(double asset_total_return, double bench_total_return, double beta)
     {
      return asset_total_return - (beta * bench_total_return);
     }

   //--- Helpers
   double            Mean(const double &arr[], int n)
     {
      if(n <= 0)
         return 0.0;

      double sum = 0.0;
      for(int i = 0; i < n; i++)
         sum += arr[i];
      return sum / (double)n;
     }

   double            Variance(const double &arr[], double mean, int n)
     {
      if(n < 2)
         return 0.0;

      double sum_sq_diff = 0.0;
      for(int i = 0; i < n; i++)
        {
         double d = arr[i] - mean;
         sum_sq_diff += d * d;
        }
      return sum_sq_diff / (double)(n - 1); // Sample Variance
     }

   double            Covariance(const double &arr1[], double mean1, const double &arr2[], double mean2, int n)
     {
      if(n < 2)
         return 0.0;

      double sum_prod = 0.0;
      for(int i = 0; i < n; i++)
         sum_prod += (arr1[i] - mean1) * (arr2[i] - mean2);
      return sum_prod / (double)(n - 1);
     }

   //--- Helper to compute log returns from price array (size = price_size - 1)
   void              ComputeReturns(const double &prices[], double &out_returns[])
     {
      int total = ArraySize(prices);
      if(total < 2)
        {
         ArrayResize(out_returns, 0);
         return;
        }

      ArrayResize(out_returns, total - 1);
      for(int i = 1; i < total; i++)
        {
         if(prices[i] > 1.0e-12 && prices[i - 1] > 1.0e-12)
            out_returns[i - 1] = MathLog(prices[i] / prices[i - 1]);
         else
            out_returns[i - 1] = 0.0;
        }
     }

   //--- Calculate Pearson Correlation Coefficient: Cov(X,Y) / (StdDev(X) * StdDev(Y))
   double            CalculateCorrelation(const double &x[], const double &y[])
     {
      int n = MathMin(ArraySize(x), ArraySize(y));
      if(n < 2)
         return 0.0;

      double mean_x = Mean(x, n);
      double mean_y = Mean(y, n);

      double cov   = Covariance(x, mean_x, y, mean_y, n);
      double var_x = Variance(x, mean_x, n);
      double var_y = Variance(y, mean_y, n);

      if(var_x <= 1.0e-16 || var_y <= 1.0e-16)
         return 0.0;

      double denom = MathSqrt(var_x * var_y);
      if(denom <= 1.0e-16)
         return 0.0;

      double r = cov / denom;
      if(r > 1.0)
         r = 1.0;
      else
         if(r < -1.0)
            r = -1.0;

      return r;
     }
  };

#endif // MATH_STATISTICS_CALCULATOR_MQH
//+------------------------------------------------------------------+
