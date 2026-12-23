//+------------------------------------------------------------------+
//|                                       Benchmarks_LiveService.mq5 |
//|                                          Copyright 2026, xxxxxxxx|
//+------------------------------------------------------------------+
#property service
#property copyright   "Copyright 2026, xxxxxxxx"
#property version     "1.04" // Self-Healing Gap Sync on Startup, Reconnect & Sleep Wake-Up
#property description "Dynamically loads enabled recipes from MQL5\\Files\\SyntheticBenchmarks\\ and streams live ticks."

#include <MyIncludes\SyntheticBenchmark_Engine.mqh>

//--- Service Inputs
input group "=== Selective Execution Filter ==="
input string InpActiveSymbols     = "";   // Whitelist (Comma-Separated e.g. "USD_EW5,MAG7_EW"; Empty = All Enabled)

input group "=== Synchronization & Feed Settings ==="
input int    InpStartupGapDays    = 7;    // Startup Full M1 Gap-Heal Window (Days)
input int    InpPollIntervalMs    = 100;  // Tick Poll Interval (ms, recommended 100-250)
input int    InpReloadIntervalSec = 900;  // Auto-Scan Recipe Folder Interval (sec, 900 = 15 min, 0 = Startup Only)

//--- Pointer-Safe Slot Wrapping Engine Instance
struct SBenchmarkSlot
  {
   CSyntheticBenchmarkEngine *engine;
   string                     recipe_file;
   long                       file_mod_time;
  };

SBenchmarkSlot g_slots[];
int            g_slot_count = 0;

//+------------------------------------------------------------------+
//| Helper: Wait for Terminal Server Connection Before Backfill      |
//+------------------------------------------------------------------+
bool WaitForBrokerConnection(const uint timeout_ms = 30000)
  {
   uint t0 = GetTickCount();
   while(!IsStopped() && (GetTickCount() - t0 < timeout_ms))
     {
      if(TerminalInfoInteger(TERMINAL_CONNECTED) && TimeCurrent() > 0)
        {
         Sleep(1500); // Allow initial quote/history handshake to settle
         return true;
        }
      Sleep(250);
     }
   return (bool)TerminalInfoInteger(TERMINAL_CONNECTED);
  }

//+------------------------------------------------------------------+
//| Helper: Safely Free All Allocated Engine Slots                   |
//+------------------------------------------------------------------+
void ClearSlots(void)
  {
   for(int i = 0; i < g_slot_count; i++)
     {
      if(CheckPointer(g_slots[i].engine) != POINTER_INVALID && g_slots[i].engine != NULL)
        {
         delete g_slots[i].engine;
         g_slots[i].engine = NULL;
        }
     }
   ArrayFree(g_slots);
   g_slot_count = 0;
  }

//+------------------------------------------------------------------+
//| Helper: Check Whitelist Filter                                   |
//+------------------------------------------------------------------+
bool IsSymbolAllowedByFilter(const string symbol_name, const string &whitelist[], const int wl_count)
  {
   if(wl_count <= 0)
      return true;

   for(int i = 0; i < wl_count; i++)
     {
      if(whitelist[i] == symbol_name)
         return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Scan MQL5\Files\SyntheticBenchmarks\*.cfg & Synchronize Slots    |
//+------------------------------------------------------------------+
void LoadAndSyncAllRecipes(const string &whitelist[], const int wl_count)
  {
   ClearSlots();

   string found_file = "";
   long search_h = FileFindFirst(SYNTH_RECIPE_DIR + "\\*.cfg", found_file);
   if(search_h == INVALID_HANDLE)
      return;

   string files[];
   int    file_cnt = 0;
   do
     {
      file_cnt++;
      ArrayResize(files, file_cnt);
      files[file_cnt - 1] = found_file;
     }
   while(FileFindNext(search_h, found_file));
   FileFindClose(search_h);

   datetime end_time = TimeCurrent();
   if(end_time <= 0)
      end_time = TimeTradeServer();

   int gap_days = MathMax(1, InpStartupGapDays);

   for(int i = 0; i < file_cnt; i++)
     {
      CSyntheticBenchmarkEngine *eng = new CSyntheticBenchmarkEngine();
      if(CheckPointer(eng) == POINTER_INVALID || eng == NULL)
         continue;

      if(!eng.LoadRecipe(files[i], false))
        {
         PrintFormat("Benchmarks_LiveService Warning: Skipping invalid or missing-leg recipe '%s'.", files[i]);
         delete eng;
         continue;
        }

      string sym = eng.GetSymbolName();
      if(!eng.IsLiveEnabled())
        {
         PrintFormat("Benchmarks_LiveService Info: Recipe '%s' is disabled (Enabled=false).", sym);
         delete eng;
         continue;
        }

      if(!IsSymbolAllowedByFilter(sym, whitelist, wl_count))
        {
         PrintFormat("Benchmarks_LiveService Info: Recipe '%s' skipped by InpActiveSymbols filter.", sym);
         delete eng;
         continue;
        }

      if(!eng.ValidateAllLegsExist())
        {
         PrintFormat("Benchmarks_LiveService Warning: Missing broker symbols for '%s'. Skipping.", sym);
         delete eng;
         continue;
        }

      if(!eng.EnsureCustomSymbol())
        {
         delete eng;
         continue;
        }

      // Heal entire recent M1 window (catches any mid-history gaps even if a newer live tick exists)
      datetime gap_start = end_time - (datetime)gap_days * 86400;
      if(end_time > gap_start)
         eng.SyncAndBuildHistory(gap_start, end_time, false, false, 0, 100.0);

      eng.PushLiveTick(true);

      g_slot_count++;
      ArrayResize(g_slots, g_slot_count);
      int idx = g_slot_count - 1;

      g_slots[idx].engine        = eng;
      g_slots[idx].recipe_file   = files[i];
      g_slots[idx].file_mod_time = (long)FileGetInteger(SYNTH_RECIPE_DIR + "\\" + files[i], FILE_MODIFY_DATE);

      PrintFormat("Benchmarks_LiveService: Activated live stream for '%s'.", sym);
     }
  }

//+------------------------------------------------------------------+
//| Self-Healing: Patch Gaps After Reconnect or OS Sleep Wake-Up     |
//+------------------------------------------------------------------+
void HealActiveSlotGaps(const datetime gap_start, const datetime end_time)
  {
   if(end_time <= gap_start || g_slot_count <= 0)
      return;

   for(int i = 0; i < g_slot_count; i++)
     {
      if(CheckPointer(g_slots[i].engine) != POINTER_INVALID && g_slots[i].engine != NULL)
        {
         g_slots[i].engine.SyncAndBuildHistory(gap_start, end_time, false, false, 0, 100.0);
         g_slots[i].engine.PushLiveTick(true);
        }
     }
  }

//+------------------------------------------------------------------+
//| Helper: Detect Actionable Recipe Additions / Modifications       |
//+------------------------------------------------------------------+
bool HaveRecipesChanged(const string &whitelist[], const int wl_count)
  {
   string found_file = "";
   long search_h = FileFindFirst(SYNTH_RECIPE_DIR + "\\*.cfg", found_file);
   if(search_h == INVALID_HANDLE)
      return (g_slot_count > 0);

   int active_matched = 0;
   bool changed = false;

   do
     {
      long mtime = (long)FileGetInteger(SYNTH_RECIPE_DIR + "\\" + found_file, FILE_MODIFY_DATE);
      bool found_in_slots = false;

      for(int s = 0; s < g_slot_count; s++)
        {
         if(g_slots[s].recipe_file == found_file)
           {
            found_in_slots = true;
            active_matched++;
            if(g_slots[s].file_mod_time != mtime)
               changed = true;
            break;
           }
        }

      if(!found_in_slots)
        {
         CSyntheticBenchmarkEngine check;
         if(check.LoadRecipe(found_file, false) &&
            check.IsLiveEnabled() &&
            IsSymbolAllowedByFilter(check.GetSymbolName(), whitelist, wl_count) &&
            check.ValidateAllLegsExist())
           {
            changed = true;
           }
        }
     }
   while(!changed && FileFindNext(search_h, found_file));

   FileFindClose(search_h);

   if(active_matched != g_slot_count)
      changed = true;

   return changed;
  }

//+------------------------------------------------------------------+
//| Service Program Start Function                                   |
//+------------------------------------------------------------------+
void OnStart()
  {
   WaitForBrokerConnection(30000);

   string whitelist[];
   int    wl_count = 0;

   if(InpActiveSymbols != "")
     {
      string raw_parts[];
      int n = StringSplit(InpActiveSymbols, ',', raw_parts);
      for(int i = 0; i < n; i++)
        {
         StringTrimLeft(raw_parts[i]);
         StringTrimRight(raw_parts[i]);
         if(raw_parts[i] != "")
           {
            wl_count++;
            ArrayResize(whitelist, wl_count);
            whitelist[wl_count - 1] = raw_parts[i];
           }
        }
     }

   LoadAndSyncAllRecipes(whitelist, wl_count);

   int   poll_ms       = MathMax(25, MathMin(5000, InpPollIntervalMs));
   ulong last_scan_ms  = GetTickCount64();
   ulong reload_ms     = (InpReloadIntervalSec > 0) ? ((ulong)InpReloadIntervalSec * 1000) : 0;

   bool     was_connected = (bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   datetime prev_srv_time = TimeCurrent();
   ulong    prev_tick_ms  = GetTickCount64();

   PrintFormat("Benchmarks_LiveService Running: %d active benchmark(s), Poll=%d ms, StartupGap=%d days, ReloadCheck=%d sec.",
               g_slot_count, poll_ms, InpStartupGapDays, InpReloadIntervalSec);

   while(!IsStopped())
     {
      bool     is_connected = (bool)TerminalInfoInteger(TERMINAL_CONNECTED);
      datetime cur_srv_time = TimeCurrent();
      ulong    now_ms       = GetTickCount64();

      // Detect Network Reconnect or OS Sleep Wake-Up (> 120s jump)
      bool reconnected = (!was_connected && is_connected);
      bool time_jumped = (is_connected && prev_srv_time > 0 && cur_srv_time > prev_srv_time &&
                          ((long)(cur_srv_time - prev_srv_time) > 120 || (now_ms - prev_tick_ms) > 120000));

      if(reconnected || time_jumped)
        {
         if(WaitForBrokerConnection(15000))
           {
            datetime heal_end   = TimeCurrent();
            datetime heal_start = (prev_srv_time > 0) ? (prev_srv_time - 3600) : (heal_end - 86400);
            PrintFormat("Benchmarks_LiveService: Connection/wake gap detected (%s -> %s). Healing M1 history...",
                        TimeToString(heal_start, TIME_DATE | TIME_MINUTES),
                        TimeToString(heal_end,   TIME_DATE | TIME_MINUTES));
            HealActiveSlotGaps(heal_start, heal_end);
            cur_srv_time = TimeCurrent();
           }
        }

      was_connected = is_connected;
      if(cur_srv_time > 0)
         prev_srv_time = cur_srv_time;
      prev_tick_ms = now_ms;

      if(is_connected)
        {
         for(int i = 0; i < g_slot_count; i++)
           {
            if(CheckPointer(g_slots[i].engine) != POINTER_INVALID && g_slots[i].engine != NULL)
               g_slots[i].engine.PushLiveTick(false);
           }
        }

      if(reload_ms > 0 && (now_ms - last_scan_ms >= reload_ms))
        {
         last_scan_ms = now_ms;
         if(HaveRecipesChanged(whitelist, wl_count))
           {
            Print("Benchmarks_LiveService: Actionable recipe change detected, hot-reloading...");
            LoadAndSyncAllRecipes(whitelist, wl_count);
           }
        }

      Sleep(poll_ms);
     }

   ClearSlots();
   Print("Benchmarks_LiveService stopped cleanly.");
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
