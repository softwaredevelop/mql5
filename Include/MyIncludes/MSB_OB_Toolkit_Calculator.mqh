//+------------------------------------------------------------------+
//|                                  MSB_OB_Toolkit_Calculator.mqh   |
//|      Quantitative Engine for Market Structure Break &            |
//|      Order Block Probability Scoring Toolkit                     |
//|      VERSION 1.20: Added Single-Pass Synthetic Heikin Ashi &     |
//|                    Unified Applied Price Routing                 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, xxxxxxxx"
#property version   "1.20"

#ifndef MSB_OB_TOOLKIT_CALCULATOR_MQH
#define MSB_OB_TOOLKIT_CALCULATOR_MQH

#include <MyIncludes\HeikinAshi_Tools.mqh>

//--- OB Display Mode Enum
#ifndef ENUM_OB_DISPLAY_MODE_DEFINED
#define ENUM_OB_DISPLAY_MODE_DEFINED
enum ENUM_OB_DISPLAY_MODE
  {
   OB_MODE_HISTORICAL,    // Historical (Keep Mitigated Blocks in Neutral Gray)
   OB_MODE_PRESENT        // Present (Delete Mitigated Blocks Immediately)
  };
#endif

//--- Order Block Record Struct
struct SOrderBlock
  {
   int               id;
   datetime          start_time;
   double            top;
   double            bottom;
   double            poc;
   double            quality_score;
   bool              is_bull;
   bool              is_hpz;
   bool              mitigated;
   int               mitigation_bar;
   datetime          mitigation_time;
  };

//--- Market Structure Break Line/Label Struct
struct SMSBEvent
  {
   int               id;
   datetime          t1;
   datetime          t2;
   datetime          t_mid;
   double            price;
   bool              is_bull;
  };

//+==================================================================+
//| CLASS: CMSBOBToolkitCalculator                                   |
//+==================================================================+
class CMSBOBToolkitCalculator
  {
private:
   //--- Configuration Parameters
   int                       m_pivot_len;
   double                    m_msb_zscore;
   ENUM_APPLIED_PRICE_HA_ALL m_source_price;
   ENUM_OB_DISPLAY_MODE      m_display_mode;
   int                       m_max_obs;
   int                       m_max_msbs;
   bool                      m_extend_broken;
   bool                      m_hide_overlaps;
   bool                      m_use_real_vol;

   //--- Statistical Lookbacks
   int                       m_mom_len;
   int                       m_vol_len;

   //--- Embedded Heikin Ashi Engine
   CHeikinAshi_Calculator    m_ha_engine;

   //--- Instance-Scoped Candle & Statistical Buffers (Chronological)
   double                    m_src_open[], m_src_high[], m_src_low[], m_src_close[];
   double                    m_src_price[];
   double                    m_price_chg[];
   double                    m_vol_arr[];
   double                    m_mom_z[];
   double                    m_vol_pct[];

   //--- State Machine Registers
   double                    m_last_ph;
   double                    m_last_pl;
   int                       m_last_ph_idx;
   int                       m_last_pl_idx;
   int                       m_total_obs;
   int                       m_total_mitigated;
   int                       m_next_ob_id;
   int                       m_next_msb_id;

   //--- Active Collections
   SOrderBlock               m_obs[];
   SMSBEvent                 m_msbs[];
   int                       m_removed_ob_ids[];
   int                       m_removed_msb_ids[];

   int                       m_last_processed_bar;
   int                       m_last_rates_total;
   datetime                  m_first_bar_time;
   bool                      m_is_primed;
   bool                      m_did_reset;

   void                      ResetState(void);
   void                      QueueRemovedOB(const int ob_id);
   void                      QueueRemovedMSB(const int msb_id);
   void                      PrepareSourceSeries(const int rates_total, const int start_idx,
         const double &open[], const double &high[],
         const double &low[], const double &close[]);
   void                      ProcessClosedBar(const int i, const datetime &time[],
         double &buf_rel[], double &buf_hpz[],
         double &buf_active[], double &buf_momz[]);

public:
                     CMSBOBToolkitCalculator(void);
                    ~CMSBOBToolkitCalculator(void) {}

   bool                      Init(const int pivot_len,
                                  const double msb_zscore,
                                  const ENUM_APPLIED_PRICE_HA_ALL price_source,
                                  const ENUM_OB_DISPLAY_MODE display_mode,
                                  const int max_obs,
                                  const int max_msbs,
                                  const bool extend_broken,
                                  const bool hide_overlaps,
                                  const bool use_real_vol);

   bool                      Calculate(const int rates_total,
                                       const int prev_calculated,
                                       const datetime &time[],
                                       const double &open[],
                                       const double &high[],
                                       const double &low[],
                                       const double &close[],
                                       const long &tick_volume[],
                                       const long &real_volume[],
                                       double &buf_rel[],
                                       double &buf_hpz[],
                                       double &buf_active[],
                                       double &buf_momz[]);

   //--- Read-Only Accessors for Chart Renderer
   int                       GetOBCount(void)        const { return ArraySize(m_obs); }
   int                       GetMSBCount(void)       const { return ArraySize(m_msbs); }
   SOrderBlock               GetOB(const int idx)    const { return m_obs[idx]; }
   SMSBEvent                 GetMSB(const int idx)   const { return m_msbs[idx]; }
   int                       GetLastClosedBar(void)  const { return m_last_processed_bar; }

   bool                      ConsumeResetFlag(void)
     {
      bool r = m_did_reset;
      m_did_reset = false;
      return r;
     }

   void                      ConsumeRemovedIDs(int &out_ob_ids[], int &out_msb_ids[]);
  };

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CMSBOBToolkitCalculator::CMSBOBToolkitCalculator(void) : m_pivot_len(7),
   m_msb_zscore(0.5),
   m_source_price(PRICE_CLOSE_STD),
   m_display_mode(OB_MODE_HISTORICAL),
   m_max_obs(10),
   m_max_msbs(50),
   m_extend_broken(false),
   m_hide_overlaps(false),
   m_use_real_vol(false),
   m_mom_len(50),
   m_vol_len(100),
   m_did_reset(false)
  {
   ArraySetAsSeries(m_src_open,  false);
   ArraySetAsSeries(m_src_high,  false);
   ArraySetAsSeries(m_src_low,   false);
   ArraySetAsSeries(m_src_close, false);
   ArraySetAsSeries(m_src_price, false);
   ArraySetAsSeries(m_price_chg, false);
   ArraySetAsSeries(m_vol_arr,   false);
   ArraySetAsSeries(m_mom_z,     false);
   ArraySetAsSeries(m_vol_pct,   false);
   ResetState();
  }

//+------------------------------------------------------------------+
//| Reset Internal State Machine                                     |
//+------------------------------------------------------------------+
void CMSBOBToolkitCalculator::ResetState(void)
  {
   m_last_ph            = EMPTY_VALUE;
   m_last_pl            = EMPTY_VALUE;
   m_last_ph_idx        = -1;
   m_last_pl_idx        = -1;
   m_total_obs          = 0;
   m_total_mitigated    = 0;
   m_next_ob_id         = 1;
   m_next_msb_id        = 1;
   m_last_processed_bar = -1;
   m_last_rates_total   = 0;
   m_first_bar_time     = 0;
   m_is_primed          = false;
   m_did_reset          = true;

   ArrayFree(m_obs);
   ArrayFree(m_msbs);
   ArrayFree(m_removed_ob_ids);
   ArrayFree(m_removed_msb_ids);
  }

//+------------------------------------------------------------------+
//| Queue Deleted Object IDs for Wrapper Cleanup                     |
//+------------------------------------------------------------------+
void CMSBOBToolkitCalculator::QueueRemovedOB(const int ob_id)
  {
   int sz = ArraySize(m_removed_ob_ids);
   ArrayResize(m_removed_ob_ids, sz + 1, 64);
   m_removed_ob_ids[sz] = ob_id;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CMSBOBToolkitCalculator::QueueRemovedMSB(const int msb_id)
  {
   int sz = ArraySize(m_removed_msb_ids);
   ArrayResize(m_removed_msb_ids, sz + 1, 64);
   m_removed_msb_ids[sz] = msb_id;
  }

//+------------------------------------------------------------------+
//| Transfer Removed IDs to Wrapper and Clear Queues                 |
//+------------------------------------------------------------------+
void CMSBOBToolkitCalculator::ConsumeRemovedIDs(int &out_ob_ids[], int &out_msb_ids[])
  {
   int n_ob  = ArraySize(m_removed_ob_ids);
   int n_msb = ArraySize(m_removed_msb_ids);

   ArrayResize(out_ob_ids, n_ob);
   if(n_ob > 0)
      ArrayCopy(out_ob_ids, m_removed_ob_ids, 0, 0, n_ob);

   ArrayResize(out_msb_ids, n_msb);
   if(n_msb > 0)
      ArrayCopy(out_msb_ids, m_removed_msb_ids, 0, 0, n_msb);

   ArrayFree(m_removed_ob_ids);
   ArrayFree(m_removed_msb_ids);
  }

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
bool CMSBOBToolkitCalculator::Init(const int pivot_len,
                                   const double msb_zscore,
                                   const ENUM_APPLIED_PRICE_HA_ALL price_source,
                                   const ENUM_OB_DISPLAY_MODE display_mode,
                                   const int max_obs,
                                   const int max_msbs,
                                   const bool extend_broken,
                                   const bool hide_overlaps,
                                   const bool use_real_vol)
  {
   m_pivot_len     = MathMax(1, pivot_len);
   m_msb_zscore    = MathMax(0.01, msb_zscore);
   m_source_price  = price_source;
   m_display_mode  = display_mode;
   m_max_obs       = MathMax(1, MathMin(100, max_obs));
   m_max_msbs      = MathMax(5, MathMin(200, max_msbs));
   m_extend_broken = extend_broken;
   m_hide_overlaps = hide_overlaps;
   m_use_real_vol  = use_real_vol;

   ResetState();
   return true;
  }

//+------------------------------------------------------------------+
//| Single-Pass Preparation of Standard / HA Candles & Applied Price |
//+------------------------------------------------------------------+
void CMSBOBToolkitCalculator::PrepareSourceSeries(const int rates_total, const int start_idx,
      const double &open[], const double &high[],
      const double &low[], const double &close[])
  {
   bool is_ha = (m_source_price <= PRICE_HA_CLOSE);

   if(is_ha)
     {
      m_ha_engine.Calculate(rates_total, start_idx, open, high, low, close,
                            m_src_open, m_src_high, m_src_low, m_src_close);

      for(int i = start_idx; i < rates_total; i++)
        {
         switch(m_source_price)
           {
            case PRICE_HA_OPEN:
               m_src_price[i] = m_src_open[i];
               break;
            case PRICE_HA_HIGH:
               m_src_price[i] = m_src_high[i];
               break;
            case PRICE_HA_LOW:
               m_src_price[i] = m_src_low[i];
               break;
            case PRICE_HA_MEDIAN:
               m_src_price[i] = (m_src_high[i] + m_src_low[i]) * 0.5;
               break;
            case PRICE_HA_TYPICAL:
               m_src_price[i] = (m_src_high[i] + m_src_low[i] + m_src_close[i]) * 0.3333333333333333;
               break;
            case PRICE_HA_WEIGHTED:
               m_src_price[i] = (m_src_high[i] + m_src_low[i] + 2.0 * m_src_close[i]) * 0.25;
               break;
            case PRICE_HA_CLOSE:
            default:
               m_src_price[i] = m_src_close[i];
               break;
           }
        }
     }
   else
     {
      for(int i = start_idx; i < rates_total; i++)
        {
         m_src_open[i]  = open[i];
         m_src_high[i]  = high[i];
         m_src_low[i]   = low[i];
         m_src_close[i] = close[i];

         switch(m_source_price)
           {
            case PRICE_OPEN_STD:
               m_src_price[i] = open[i];
               break;
            case PRICE_HIGH_STD:
               m_src_price[i] = high[i];
               break;
            case PRICE_LOW_STD:
               m_src_price[i] = low[i];
               break;
            case PRICE_MEDIAN_STD:
               m_src_price[i] = (high[i] + low[i]) * 0.5;
               break;
            case PRICE_TYPICAL_STD:
               m_src_price[i] = (high[i] + low[i] + close[i]) * 0.3333333333333333;
               break;
            case PRICE_WEIGHTED_STD:
               m_src_price[i] = (high[i] + low[i] + 2.0 * close[i]) * 0.25;
               break;
            case PRICE_CLOSE_STD:
            default:
               m_src_price[i] = close[i];
               break;
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Process Single Closed Bar (Non-Repainting State Machine Step)    |
//+------------------------------------------------------------------+
void CMSBOBToolkitCalculator::ProcessClosedBar(const int i, const datetime &time[],
      double &buf_rel[], double &buf_hpz[],
      double &buf_active[], double &buf_momz[])
  {
// 1. Compute Price Change, Momentum Z-Score (50) & Volume Percentrank (100)
   m_price_chg[i] = (i > 0) ? (m_src_price[i] - m_src_price[i - 1]) : 0.0;

   double mom_z = 0.0;
   if(i >= m_mom_len)
     {
      double sum = 0.0;
      for(int k = 0; k < m_mom_len; k++)
         sum += m_price_chg[i - k];
      double mean = sum / (double)m_mom_len;

      double var_sum = 0.0;
      for(int k = 0; k < m_mom_len; k++)
        {
         double d = m_price_chg[i - k] - mean;
         var_sum += d * d;
        }
      double stdev = MathSqrt(var_sum / (double)m_mom_len);
      if(stdev > 1.0e-12)
         mom_z = (m_price_chg[i] - mean) / stdev;
     }
   m_mom_z[i] = mom_z;

   double vol_pct = 50.0;
   if(i >= m_vol_len)
     {
      double cur_v    = m_vol_arr[i];
      int    count_le = 0;
      for(int k = 1; k <= m_vol_len; k++)
        {
         if(m_vol_arr[i - k] <= cur_v)
            count_le++;
        }
      vol_pct = (double)count_le * (100.0 / (double)m_vol_len);
     }
   m_vol_pct[i] = vol_pct;

// 2. Pivot Detection (Confirmed at i, located at p_idx = i - m_pivot_len)
   if(i >= 2 * m_pivot_len)
     {
      int    p_idx  = i - m_pivot_len;
      double cand_h = m_src_high[p_idx];
      double cand_l = m_src_low[p_idx];
      bool   is_ph  = true;
      bool   is_pl  = true;

      for(int k = 1; k <= m_pivot_len; k++)
        {
         if(m_src_high[p_idx - k] > cand_h || m_src_high[p_idx + k] >= cand_h)
            is_ph = false;
         if(m_src_low[p_idx - k]  < cand_l || m_src_low[p_idx + k]  <= cand_l)
            is_pl = false;
         if(!is_ph && !is_pl)
            break;
        }

      if(is_ph)
        {
         m_last_ph     = cand_h;
         m_last_ph_idx = p_idx;
        }
      if(is_pl)
        {
         m_last_pl     = cand_l;
         m_last_pl_idx = p_idx;
        }
     }

// 3. Market Structure Break (MSB) Evaluation on Selected Source Price
   bool is_msb_bull = (i > 0 && m_last_ph != EMPTY_VALUE &&
                       m_src_price[i] > m_last_ph && m_src_price[i - 1] <= m_last_ph &&
                       mom_z > m_msb_zscore);

   bool is_msb_bear = (i > 0 && m_last_pl != EMPTY_VALUE &&
                       m_src_price[i] < m_last_pl && m_src_price[i - 1] >= m_last_pl &&
                       mom_z < -m_msb_zscore);

   if(is_msb_bull && m_last_ph_idx >= 0)
     {
      SMSBEvent msb;
      msb.id      = m_next_msb_id++;
      msb.t1      = time[m_last_ph_idx];
      msb.t2      = time[i];
      msb.t_mid   = time[(m_last_ph_idx + i) / 2];
      msb.price   = m_last_ph;
      msb.is_bull = true;

      int cnt = ArraySize(m_msbs);
      ArrayResize(m_msbs, cnt + 1, 64);
      m_msbs[cnt] = msb;
      if(ArraySize(m_msbs) > m_max_msbs)
        {
         QueueRemovedMSB(m_msbs[0].id);
         for(int s = 0; s < ArraySize(m_msbs) - 1; s++)
            m_msbs[s] = m_msbs[s + 1];
         ArrayResize(m_msbs, ArraySize(m_msbs) - 1, 64);
        }
     }

   if(is_msb_bear && m_last_pl_idx >= 0)
     {
      SMSBEvent msb;
      msb.id      = m_next_msb_id++;
      msb.t1      = time[m_last_pl_idx];
      msb.t2      = time[i];
      msb.t_mid   = time[(m_last_pl_idx + i) / 2];
      msb.price   = m_last_pl;
      msb.is_bull = false;

      int cnt = ArraySize(m_msbs);
      ArrayResize(m_msbs, cnt + 1, 64);
      m_msbs[cnt] = msb;
      if(ArraySize(m_msbs) > m_max_msbs)
        {
         QueueRemovedMSB(m_msbs[0].id);
         for(int s = 0; s < ArraySize(m_msbs) - 1; s++)
            m_msbs[s] = m_msbs[s + 1];
         ArrayResize(m_msbs, ArraySize(m_msbs) - 1, 64);
        }
     }

// 4. Mitigation Check on Existing Active Order Blocks
   int cur_ob_count = ArraySize(m_obs);
   for(int idx = cur_ob_count - 1; idx >= 0; idx--)
     {
      if(!m_obs[idx].mitigated)
        {
         bool mit = m_obs[idx].is_bull ? (m_src_low[i] < m_obs[idx].bottom) : (m_src_high[i] > m_obs[idx].top);
         if(mit)
           {
            m_obs[idx].mitigated       = true;
            m_obs[idx].mitigation_bar  = i;
            m_obs[idx].mitigation_time = time[i];
            m_total_mitigated++;
           }
        }
     }

// 5. Create New Order Block on MSB
   if(is_msb_bull || is_msb_bear)
     {
      m_total_obs++;

      bool dir_bull = is_msb_bull;
      int  ob_bar   = i;
      int  max_look = MathMin(10, i);

      for(int k = 1; k <= max_look; k++)
        {
         int c_idx = i - k;
         if((dir_bull && m_src_close[c_idx] < m_src_open[c_idx]) ||
            (!dir_bull && m_src_close[c_idx] > m_src_open[c_idx]))
           {
            ob_bar = c_idx;
            break;
           }
        }

      double ob_top = m_src_high[ob_bar];
      double ob_btm = m_src_low[ob_bar];
      double ob_poc = (ob_top + ob_btm) * 0.5;
      double score  = MathMin(100.0, (MathAbs(mom_z) * 20.0) + (vol_pct * 0.5));
      bool   is_hpz = (score > 80.0);

      bool overlapping = false;
      if(m_hide_overlaps)
        {
         int sz = ArraySize(m_obs);
         for(int o = 0; o < sz; o++)
           {
            if(!m_obs[o].mitigated)
              {
               if((ob_top <= m_obs[o].top && ob_top >= m_obs[o].bottom) ||
                  (ob_btm <= m_obs[o].top && ob_btm >= m_obs[o].bottom) ||
                  (m_obs[o].top <= ob_top && m_obs[o].top >= ob_btm))
                 {
                  overlapping = true;
                  break;
                 }
              }
           }
        }

      if(!overlapping)
        {
         SOrderBlock new_ob;
         new_ob.id              = m_next_ob_id++;
         new_ob.start_time      = time[ob_bar];
         new_ob.top             = ob_top;
         new_ob.bottom          = ob_btm;
         new_ob.poc             = ob_poc;
         new_ob.quality_score   = score;
         new_ob.is_bull         = dir_bull;
         new_ob.is_hpz          = is_hpz;
         new_ob.mitigated       = false;
         new_ob.mitigation_bar  = 0;
         new_ob.mitigation_time = 0;

         int sz = ArraySize(m_obs);
         ArrayResize(m_obs, sz + 1, 64);
         m_obs[sz] = new_ob;

         if(ArraySize(m_obs) > m_max_obs)
           {
            QueueRemovedOB(m_obs[0].id);
            for(int s = 0; s < ArraySize(m_obs) - 1; s++)
               m_obs[s] = m_obs[s + 1];
            ArrayResize(m_obs, ArraySize(m_obs) - 1, 64);
           }
        }

      if(is_msb_bull)
         m_last_ph = EMPTY_VALUE;
      if(is_msb_bear)
         m_last_pl = EMPTY_VALUE;
     }

// 6. Populate Data Window Buffers at Closed Bar i
   int active_obs = 0;
   int active_hpz = 0;
   int sz_final   = ArraySize(m_obs);

   for(int o = 0; o < sz_final; o++)
     {
      if(!m_obs[o].mitigated)
        {
         active_obs++;
         if(m_obs[o].is_hpz)
            active_hpz++;
        }
     }

   buf_rel[i]    = (m_total_obs > 0) ? ((double)m_total_mitigated / (double)m_total_obs) * 100.0 : 0.0;
   buf_hpz[i]    = (double)active_hpz;
   buf_active[i] = (double)active_obs;
   buf_momz[i]   = mom_z;
  }

//+------------------------------------------------------------------+
//| Main Incremental Dispatcher (Processes Closed Bars Only)         |
//+------------------------------------------------------------------+
bool CMSBOBToolkitCalculator::Calculate(const int rates_total,
                                        const int prev_calculated,
                                        const datetime &time[],
                                        const double &open[],
                                        const double &high[],
                                        const double &low[],
                                        const double &close[],
                                        const long &tick_volume[],
                                        const long &real_volume[],
                                        double &buf_rel[],
                                        double &buf_hpz[],
                                        double &buf_active[],
                                        double &buf_momz[])
  {
   if(rates_total < 4)
      return false;

   if(ArraySize(m_price_chg) != rates_total)
     {
      ArrayResize(m_src_open,  rates_total, 2048);
      ArrayResize(m_src_high,  rates_total, 2048);
      ArrayResize(m_src_low,   rates_total, 2048);
      ArrayResize(m_src_close, rates_total, 2048);
      ArrayResize(m_src_price, rates_total, 2048);
      ArrayResize(m_price_chg, rates_total, 2048);
      ArrayResize(m_vol_arr,   rates_total, 2048);
      ArrayResize(m_mom_z,     rates_total, 2048);
      ArrayResize(m_vol_pct,   rates_total, 2048);

      ArraySetAsSeries(m_src_open,  false);
      ArraySetAsSeries(m_src_high,  false);
      ArraySetAsSeries(m_src_low,   false);
      ArraySetAsSeries(m_src_close, false);
      ArraySetAsSeries(m_src_price, false);
      ArraySetAsSeries(m_price_chg, false);
      ArraySetAsSeries(m_vol_arr,   false);
      ArraySetAsSeries(m_mom_z,     false);
      ArraySetAsSeries(m_vol_pct,   false);
     }

   bool full_recalc = (!m_is_primed ||
                       prev_calculated == 0 ||
                       time[0] != m_first_bar_time ||
                       rates_total < m_last_rates_total);

   if(full_recalc)
      ResetState();

   int prep_start = full_recalc ? 0 : MathMax(0, m_last_processed_bar);
   PrepareSourceSeries(rates_total, prep_start, open, high, low, close);

   for(int i = prep_start; i < rates_total; i++)
      m_vol_arr[i] = m_use_real_vol ? (double)real_volume[i] : (double)tick_volume[i];

// Advance state machine strictly over newly closed bars [.. rates_total - 2]
   int target_closed = rates_total - 2;
   int start_bar     = full_recalc ? 0 : (m_last_processed_bar + 1);

   for(int i = start_bar; i <= target_closed; i++)
     {
      ProcessClosedBar(i, time, buf_rel, buf_hpz, buf_active, buf_momz);
      m_last_processed_bar = i;
     }

// Mirror latest finalized metrics onto forming live bar [rates_total - 1]
   int live_idx = rates_total - 1;
   if(target_closed >= 0)
     {
      buf_rel[live_idx]    = buf_rel[target_closed];
      buf_hpz[live_idx]    = buf_hpz[target_closed];
      buf_active[live_idx] = buf_active[target_closed];
      buf_momz[live_idx]   = buf_momz[target_closed];
     }

   m_last_rates_total = rates_total;
   m_first_bar_time   = time[0];
   m_is_primed        = true;

   return true;
  }

#endif // MSB_OB_TOOLKIT_CALCULATOR_MQH
//+------------------------------------------------------------------+
