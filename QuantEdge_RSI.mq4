//+------------------------------------------------------------------+
//|                                         QuantEdge_RSI.mq4           |
//|                         QuantEdge_RSI - Main Indicator File         |
//|                         Master Trading Wave Community               |
//|                                                                    |
//| Signal Detection: V9.00 proven logic                               |
//| + Adaptive angle threshold (Kaufman 1995, Ehlers 2001)            |
//| + Realistic entry price (open[i+1] / ask / bid)                   |
//| + Signal only on closed bars                                       |
//| + Multi-Entry Zone System (Dalton 1993, Van Tharp 1998)           |
//| + V11: Intermarket + Session + WalkForward + Spread                |
//+------------------------------------------------------------------+
#property description "QuantEdge RSI Signal Engine"
#property description " "
#property description "Signal Detection: V9.00 proven logic"
#property description "+ Adaptive angle threshold (Kaufman 1995, Ehlers 2001)"
#property description "+ Realistic entry price (open[i+1] / ask / bid)"
#property description "+ Signal only on closed bars"
#property description "+ Multi-Entry Zone System (Dalton 1993, Van Tharp 1998)"
#property description "+ V11: Intermarket + Session + WalkForward + Spread"
#property copyright "Jimmii"
#property link      "https://mastertradingwave.com"
#property version "10.20"
#property strict
#property indicator_separate_window
#property indicator_minimum  0
#property indicator_maximum  100
#property indicator_buffers  26
#property indicator_label1  "RSI Fast"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrLime
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2
#property indicator_label2  "Signal"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrRed
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2
#property indicator_label3  "BB Upper"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrDeepSkyBlue
#property indicator_style3  STYLE_SOLID
#property indicator_width3  1
#property indicator_label4  "BB Lower"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrDeepSkyBlue
#property indicator_style4  STYLE_SOLID
#property indicator_width4  1
#property indicator_label5  "Baseline"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrOrange
#property indicator_style5  STYLE_SOLID
#property indicator_width5  2
#property indicator_label6  "BuySignal"
#property indicator_type6   DRAW_NONE
#property indicator_label7  "SellSignal"
#property indicator_type7   DRAW_NONE
#property indicator_level1     20
#property indicator_level2     32
#property indicator_level3     50
#property indicator_level4     68
#property indicator_level5     80
#property indicator_levelcolor clrGray
#property indicator_levelstyle STYLE_DOT
#property indicator_levelwidth 1
//--- Buffers
double BufferGreen[];
double BufferRed[];
double BufferBBUpper[];
double BufferBBLower[];
double BufferOrange[];
double BufferBuySignal[];
double BufferSellSignal[];
//--- SLTP output buffers (readable by EA via iCustom)
double BufferEntry[];  // 7: entry price at signal bar
double BufferSL[];     // 8: stop loss price
double BufferTP1[];    // 9: take profit 1 price
double BufferTP2[];    // 10: take profit 2 price
//--- Probability/Recommendation output buffers (readable by EA via iCustom).
//--- Valid ONLY at closed bars where a signal fired; EMPTY_VALUE elsewhere
//--- (including the current forming bar, shift=0).
//--- EA usage: read at shift=1 (last closed bar) when a new bar is detected
//--- (Time[0] changed). Do not poll every tick ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â CalculateProbability() is only
//--- invoked when a new signal bar closes, so intra-bar reads return cached values.
double BufferProbTP1[];            // 11
double BufferProbTP2[];            // 12
double BufferProbTP3[];            // 13
double BufferProbSL[];             // 14
double BufferProbSamples[];        // 15
double BufferProbDecayedTP1[];     // 16
double BufferProbSurvivalRatio[];  // 17
double BufferProbExpiresMin[];     // 18
double BufferXGBProbTP1[];         // 19
double BufferXGBActive[];          // 20
double BufferRecLevel[];           // 21
double BufferRecConfidence[];      // 22
double BufferRecEV[];              // 23
double BufferRecSuggestedRisk[];   // 24
double BufferTP3[];                // 25: take profit 3 price
//--- Includes
#include <QuantEdge/Core/Config.mqh>
#include <QuantEdge/Core/Structs.mqh>
#include <QuantEdge/Core/Globals.mqh>
#include <QuantEdge/Core/MathUtils.mqh>
#include <QuantEdge/Analysis/Normalize.mqh>
#include <QuantEdge/Signal/CandleNormalize.mqh>
#include <QuantEdge/Signal/SignalDetector.mqh>
#include <QuantEdge/Engine/SLTP.mqh>
#include <QuantEdge/Engine/SLTPOptimizer.mqh>
#include <QuantEdge/Engine/MTFEngine.mqh>
#include <QuantEdge/Analysis/IntermarketAnalysis.mqh>
#include <QuantEdge/Analysis/SessionStatistics.mqh>
#include <QuantEdge/Engine/WalkForward.mqh>
#include <QuantEdge/Engine/ProbabilityEngine.mqh>
#include <QuantEdge/Engine/CalibrationEngine.mqh>
#include <QuantEdge/AI/XGBIntegration.mqh>
#include <QuantEdge/Display/ArrowManager.mqh>
#include <QuantEdge/Display/LineDrawing.mqh>
#include <QuantEdge/Display/PanelDrawing.mqh>
#include <QuantEdge/Display/ChartEvents.mqh>
#include <QuantEdge/Data/SignalLogger.mqh>
#include <QuantEdge/Engine/VirtualTradeTracker.mqh>
//+------------------------------------------------------------------+
// [BUILD-TAG] Bump on every meaningful indicator change and check this
// against the FIRST line printed on chart load ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â settles "is this terminal
// actually running the code I just edited" without guessing, same purpose
// as QuantEdge_EA_Template's EA_BUILD_TAG.
#include <QuantEdge/Core/GVScope.mqh>
#define IND_BUILD_TAG "2026-12-08.1-quant-review"

int OnInit()
{
   Print("[QuantEdge] Build=", IND_BUILD_TAG);

   if(InpRSIPeriod < 2 || InpFastMAPeriod < 1 || InpSignalMAPeriod < 1 || InpBBPeriod < 2)
      return(INIT_PARAMETERS_INCORRECT);
   if(InpBBDeviation <= 0 || InpSLRatio <= 0 || InpTPRatio <= 0)
      return(INIT_PARAMETERS_INCORRECT);
   SetIndexBuffer(0, BufferGreen);
   SetIndexBuffer(1, BufferRed);
   SetIndexBuffer(2, BufferBBUpper);
   SetIndexBuffer(3, BufferBBLower);
   SetIndexBuffer(4, BufferOrange);
   SetIndexBuffer(5, BufferBuySignal);
   SetIndexBuffer(6, BufferSellSignal);
   SetIndexBuffer(7, BufferEntry);
   SetIndexBuffer(8, BufferSL);
   SetIndexBuffer(9, BufferTP1);
   SetIndexBuffer(10, BufferTP2);
   SetIndexBuffer(11, BufferProbTP1);
   SetIndexBuffer(12, BufferProbTP2);
   SetIndexBuffer(13, BufferProbTP3);
   SetIndexBuffer(14, BufferProbSL);
   SetIndexBuffer(15, BufferProbSamples);
   SetIndexBuffer(16, BufferProbDecayedTP1);
   SetIndexBuffer(17, BufferProbSurvivalRatio);
   SetIndexBuffer(18, BufferProbExpiresMin);
   SetIndexBuffer(19, BufferXGBProbTP1);
   SetIndexBuffer(20, BufferXGBActive);
   SetIndexBuffer(21, BufferRecLevel);
   SetIndexBuffer(22, BufferRecConfidence);
   SetIndexBuffer(23, BufferRecEV);
   SetIndexBuffer(24, BufferRecSuggestedRisk);
   SetIndexBuffer(25, BufferTP3);
   ArraySetAsSeries(BufferGreen, false);
   ArraySetAsSeries(BufferRed, false);
   ArraySetAsSeries(BufferBBUpper, false);
   ArraySetAsSeries(BufferBBLower, false);
   ArraySetAsSeries(BufferOrange, false);
   ArraySetAsSeries(BufferBuySignal, false);
   ArraySetAsSeries(BufferSellSignal, false);
   ArraySetAsSeries(BufferEntry, false);
   ArraySetAsSeries(BufferSL, false);
   ArraySetAsSeries(BufferTP1, false);
   ArraySetAsSeries(BufferTP2, false);
   ArraySetAsSeries(BufferProbTP1, false);
   ArraySetAsSeries(BufferProbTP2, false);
   ArraySetAsSeries(BufferProbTP3, false);
   ArraySetAsSeries(BufferProbSL, false);
   ArraySetAsSeries(BufferProbSamples, false);
   ArraySetAsSeries(BufferProbDecayedTP1, false);
   ArraySetAsSeries(BufferProbSurvivalRatio, false);
   ArraySetAsSeries(BufferProbExpiresMin, false);
   ArraySetAsSeries(BufferXGBProbTP1, false);
   ArraySetAsSeries(BufferXGBActive, false);
   ArraySetAsSeries(BufferRecLevel, false);
   ArraySetAsSeries(BufferRecConfidence, false);
   ArraySetAsSeries(BufferRecEV, false);
   ArraySetAsSeries(BufferRecSuggestedRisk, false);
   ArraySetAsSeries(BufferTP3, false);
   int mb = GetMinBarsRequired();
   for(int i = 0; i < 26; i++)
   {
      SetIndexEmptyValue(i, EMPTY_VALUE);
      SetIndexDrawBegin(i, mb);
   }
   SetIndexStyle(7,  DRAW_NONE);
   SetIndexStyle(8,  DRAW_NONE);
   SetIndexStyle(9,  DRAW_NONE);
   SetIndexStyle(10, DRAW_NONE);
   SetIndexStyle(11, DRAW_NONE);
   SetIndexStyle(12, DRAW_NONE);
   SetIndexStyle(13, DRAW_NONE);
   SetIndexStyle(14, DRAW_NONE);
   SetIndexStyle(15, DRAW_NONE);
   SetIndexStyle(16, DRAW_NONE);
   SetIndexStyle(17, DRAW_NONE);
   SetIndexStyle(18, DRAW_NONE);
   SetIndexStyle(19, DRAW_NONE);
   SetIndexStyle(20, DRAW_NONE);
   SetIndexStyle(21, DRAW_NONE);
   SetIndexStyle(22, DRAW_NONE);
   SetIndexStyle(23, DRAW_NONE);
   SetIndexStyle(24, DRAW_NONE);
   SetIndexStyle(25, DRAW_NONE);
   // [Plan 1.2] Purge stale disk-persisted GVs from previous sessions before running
   CleanupSignalGV();
   IndicatorShortName("QuantEdge (" + IntegerToString(InpRSIPeriod) +
                      ") SL:" + DoubleToString(InpSLRatio, 1) +
                      " TP:" + DoubleToString(InpTPRatio, 1));
   IndicatorDigits(2);
   g_prevRatesTotal    = 0;
   g_lastAlertTime     = 0;
   g_signalCount       = 0;
   g_activeSignalIndex = -1;
   g_outcomeCount      = 0;
   ArrayResize(g_signals, 0);
   ArrayResize(g_outcomes, 0);
   InitSessionStats();
   LoadPanelPosition();
   if(!InpEAMode) ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);
   LoggerInit(false);
   InitVirtualCSV();

   // Apply auto TF config profile (scalping params per TF when InpAutoTFConfig=true)
   ApplyTFAutoConfig();

   // [GMT-FIX-B3 / Plan 1.5] Disable H4/D1 synthetic candle normalization on M1..H1
   g_gmtNormActive = ShouldNormalizeH4();
   g_gmtBrokerOffset = GetHistoricalBrokerGMTOffset(TimeCurrent());
   g_normRecalcDone = false;
   g_gmtMTFNormNeeded = (Period() >= TF_H4 && g_gmtBrokerOffset != 0);
   if(g_gmtNormActive || g_gmtMTFNormNeeded) BuildNormalizedH4Candles();

   // Restore stats on restart AND on TF/symbol switch.
   //   RECOMPILE/PARAMETERS/CHARTCHANGE: load session-stats binary (fast warm restart).
   //   Binary paths are TF-specific ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â no cross-TF contamination.
   //   Dedup in TrackSignalForSession() prevents double-count when fullRecalc re-tracks.
   int prevReason = UninitializeReason();
   if(prevReason == REASON_RECOMPILE || prevReason == REASON_PARAMETERS ||
      prevReason == REASON_CHARTCHANGE)
   {
      if(!LoadSessionStatsBinary())
         LoadSessionStatsFromOutcomesCSV();
   }
   LoadXGBModels();
   if(InpEnableXGBShadow) LoadXGBShadowModel();

   return(INIT_SUCCEEDED);
}
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   CleanupSignalGV();
   // Signals binary: always save (accumulates history across restarts).
   SaveSignalsBinary();
   // [PERF] Session stats binary: save on RECOMPILE/PARAMETERS/CHARTCHANGE for fast warm
   // restart. Binary paths are TF-specific so no cross-TF contamination.
   if(reason == REASON_RECOMPILE || reason == REASON_PARAMETERS ||
      reason == REASON_CHARTCHANGE)
   {
      SaveSessionStatsBinary();
   }
   else
   {
      FileDelete(SS_GetBinaryPath());
   }
   FlushLogQueues();
   CloseVirtualCSV();
   // [TF-FIX] Release handles on ANY deinit, including CHARTCHANGE.
   #ifdef __MQL5__
   ReleaseAllHandles();
   #endif
   SavePanelPosition();
   // [TF-FIX] Only delete chart objects on full remove/close/recompile.
   // CHARTCHANGE: fullRecalc in OnCalculate will clean up once ready,
   // preventing the blank-chart window.
   if(reason != REASON_CHARTCHANGE)
   {
      DeleteObjectsByPrefix(PREFIX_ARROW);
      DeleteObjectsByPrefix(PREFIX_OSMON);
      DeleteObjectsByPrefix(PREFIX_PANEL);
      DeleteObjectsByPrefix(PREFIX_EXPLAIN);
      DeleteObjectsByPrefix(PREFIX_LINE);
      DeleteObjectsByPrefix(PREFIX_PROB);
      DeleteObjectsByPrefix(PREFIX_ZONE);
      DeleteObjectsByPrefix(PREFIX_CLOSE);
   }
   Comment("");
   ArrayFree(g_rawRSI);
   ArrayResize(g_signals, 0);
   ArrayResize(g_outcomes, 0);
   g_signalCount    = 0;
   g_outcomeCount   = 0;
   g_prevRatesTotal = 0;
   ChartRedraw();
}
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam,
                  const double &dparam, const string &sparam)
{
   HandleChartEvent(id, lparam, dparam, sparam);
}
double QEBarSpreadPrice(const int &spread[], int idx)
{
   int sz = ArraySize(spread);
   if(idx >= 0 && idx < sz && spread[idx] > 0)
      return(spread[idx] * _Point);
   double fallback = (g_spreadRegime.avgSpread > 0.0)
                     ? g_spreadRegime.avgSpread
                     : (MarketInfo(Symbol(), MODE_SPREAD) * _Point);
   return(MathMax(0.0, fallback));
}
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   g_ratesTotal = rates_total;
   CheckXGBReload();
   if(InpEnableXGBShadow) CheckXGBShadowReload();
   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   int minBars = GetMinBarsRequired();
   if(rates_total < minBars) return(0);
   //--- Array management
   // fullRecalc only on first load or when history is shortened (bar indices would shift).
   // New bar added (rates_total increased) keeps cached signals ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â incremental path handles it.
   // [Plan 1.1 / R1-MAJ-6] Trigger fullRecalc on first load, shortened history, or LEFT-side backfill
   static datetime s_oldestBarTime = 0;
   bool leftBackfill = (s_oldestBarTime != 0 && time[0] != s_oldestBarTime);
   bool fullRecalc = (prev_calculated <= 0 || rates_total < g_prevRatesTotal ||
                      prev_calculated > rates_total || leftBackfill);
   s_oldestBarTime = time[0];
   if(fullRecalc)
   {
      g_tfGeneration++;
      ArrayResize(g_rawRSI, rates_total);
      ArrayInitialize(g_rawRSI, EMPTY_VALUE);
      if(!InpEAMode)
      {
         DeleteObjectsByPrefix(PREFIX_ARROW);
         DeleteObjectsByPrefix(PREFIX_OSMON);
         DeleteObjectsByPrefix(PREFIX_LINE);
         DeleteObjectsByPrefix(PREFIX_PANEL);
         DeleteObjectsByPrefix(PREFIX_EXPLAIN);
         DeleteObjectsByPrefix(PREFIX_PROB);
         DeleteObjectsByPrefix(PREFIX_ZONE);
      }
      g_signalCount       = 0;
      g_activeSignalIndex = -1;
      g_userSelectedSignal = false;   // [STALE-FIX2] clear any pin on full rebuild
      ArrayResize(g_signals, 0);
      LoggerInit(false);  // [PERF] do NOT wipe CSV logs on fullRecalc (was ~3s FileDelete + data loss
                          //        every TF switch). Forward-only logging below prevents dup rows.
      // [PERF] BuildNormalizedH4Candles already called in OnInit; per-tick refresh handles updates.
      MTF_InitRamBuffers();  // Rebuild MTF RAM buffers from historical iRSI data
   }
   else if(rates_total > g_prevRatesTotal)
   {
      int oldSize = ArraySize(g_rawRSI);
      ArrayResize(g_rawRSI, rates_total);
      for(int k = oldSize; k < rates_total; k++)
         g_rawRSI[k] = EMPTY_VALUE;
      // [ARROW-PRUNE-FIX] `time[]`, not the predefined `Time[]`: OnCalculate
      // set time[] to forward order above, but Time[] is always a series
      // (index 0 = newest), so Time[rates_total-1-InpMaxBars] was a bar
      // InpMaxBars from the OLDEST end. That made the prune a no-op on any
      // normal chart -- arrows past InpMaxBars were never removed -- and on
      // a chart holding InpMaxBars bars or fewer the index clamped to 0, the
      // NEWEST bar, and every arrow went on each new bar. The mq5 twin
      // already uses time[].
      int cutoffIdx = MathMax(0, rates_total - 1 - InpMaxBars);
      CleanupOldArrows(time[cutoffIdx]);
   }
   else if(ArraySize(g_rawRSI) != rates_total)
      ArrayResize(g_rawRSI, rates_total);
   g_prevRatesTotal = rates_total;
   //--- Calculation range
   int startBar;
   if(fullRecalc)
   {
      startBar = MathMax(InpRSIPeriod, rates_total - InpMaxBars);
      ArrayInitialize(BufferGreen, EMPTY_VALUE);
      ArrayInitialize(BufferRed, EMPTY_VALUE);
      ArrayInitialize(BufferBBUpper, EMPTY_VALUE);
      ArrayInitialize(BufferBBLower, EMPTY_VALUE);
      ArrayInitialize(BufferOrange, EMPTY_VALUE);
      ArrayInitialize(BufferBuySignal, EMPTY_VALUE);
      ArrayInitialize(BufferSellSignal, EMPTY_VALUE);
      ArrayInitialize(BufferEntry, EMPTY_VALUE);
      ArrayInitialize(BufferSL, EMPTY_VALUE);
      ArrayInitialize(BufferTP1, EMPTY_VALUE);
      ArrayInitialize(BufferTP2, EMPTY_VALUE);
      ArrayInitialize(BufferTP3, EMPTY_VALUE);
      ArrayInitialize(BufferProbTP1, EMPTY_VALUE);
      ArrayInitialize(BufferProbTP2, EMPTY_VALUE);
      ArrayInitialize(BufferProbTP3, EMPTY_VALUE);
      ArrayInitialize(BufferProbSL, EMPTY_VALUE);
      ArrayInitialize(BufferProbSamples, EMPTY_VALUE);
      ArrayInitialize(BufferProbDecayedTP1, EMPTY_VALUE);
      ArrayInitialize(BufferProbSurvivalRatio, EMPTY_VALUE);
      ArrayInitialize(BufferProbExpiresMin, EMPTY_VALUE);
      ArrayInitialize(BufferXGBProbTP1, EMPTY_VALUE);
      ArrayInitialize(BufferXGBActive, EMPTY_VALUE);
      ArrayInitialize(BufferRecLevel, EMPTY_VALUE);
      ArrayInitialize(BufferRecConfidence, EMPTY_VALUE);
      ArrayInitialize(BufferRecEV, EMPTY_VALUE);
      ArrayInitialize(BufferRecSuggestedRisk, EMPTY_VALUE);
   }
   else
   {
      int lb = MathMax(InpBBPeriod, MathMax(InpSwingLookback,
               MathMax(InpFastMAPeriod, InpSignalMAPeriod)));
      startBar = MathMax(InpRSIPeriod, prev_calculated - 1 - lb);
      startBar = MathMax(startBar, rates_total - InpMaxBars);
   }
   // [GMT-FIX-B3] Refresh normalized H4 candles (internal cache guard skips if no new H1 bar)
   if(g_gmtNormActive || g_gmtMTFNormNeeded) BuildNormalizedH4Candles();

   // [GMT-FIX-B3b] Force full recalc when normalization becomes ready.
   if((g_gmtNormActive || g_gmtMTFNormNeeded) && g_normRSICount > 0 && !g_normRecalcDone)
   {
      g_normRecalcDone = true;
      if(!fullRecalc) return(0);
   }

   //--- Calculate RSI lines
   if(ArraySize(spread) > 0) ArraySetAsSeries(spread, false);
   double closedSpr = (ArraySize(spread) > rates_total - 2 && rates_total >= 2 && spread[rates_total - 2] > 0)
                      ? (spread[rates_total - 2] * _Point) : 0.0;
   UpdateSpreadRegime(closedSpr, fullRecalc);
   SignalDetector_Calculate(startBar, rates_total);
   //--- Signal detection range
   int sigStart = MathMax(startBar, InpRSIPeriod + InpBBPeriod + 2);
   sigStart = MathMax(sigStart, InpRSIPeriod + InpSignalMAPeriod + 2);
   if(!fullRecalc)
   {
      while(g_signalCount > 0 && g_signals[g_signalCount-1].barIndex >= rates_total - 1)
         g_signalCount--;
      ArrayResize(g_signals, g_signalCount);
   }
   //=================================================================
   // PRE-SIGNAL: refresh MTF data so probability calc uses current data
   //=================================================================
   if(!fullRecalc && InpShowMTF)
      RefreshMTFData();

   //=================================================================
   // SIGNAL DETECTION
   //=================================================================
   int _storedIdx = 0;
   while(_storedIdx < g_signalCount && g_signals[_storedIdx].barIndex < sigStart)
      _storedIdx++;

   for(int i = sigStart; i < rates_total; i++)
   {
      BufferBuySignal[i]  = EMPTY_VALUE;
      BufferSellSignal[i] = EMPTY_VALUE;
      BufferEntry[i]      = EMPTY_VALUE;
      BufferSL[i]         = EMPTY_VALUE;
      BufferTP1[i]        = EMPTY_VALUE;
      BufferTP2[i]        = EMPTY_VALUE;
      BufferTP3[i]        = EMPTY_VALUE;
      // [PROB-FIX] Probability/recommendation are NOT persisted in SignalData, so
      // fullRecalc cannot replay them for historical bars (accepted tradeoff ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â see
      // plan). Reset to EMPTY_VALUE here; only the newest closed signal bar (below)
      // gets a fresh value.
      BufferProbTP1[i]           = EMPTY_VALUE;
      BufferProbTP2[i]           = EMPTY_VALUE;
      BufferProbTP3[i]           = EMPTY_VALUE;
      BufferProbSL[i]            = EMPTY_VALUE;
      BufferProbSamples[i]       = EMPTY_VALUE;
      BufferProbDecayedTP1[i]    = EMPTY_VALUE;
      BufferProbSurvivalRatio[i] = EMPTY_VALUE;
      BufferProbExpiresMin[i]    = EMPTY_VALUE;
      BufferXGBProbTP1[i]        = EMPTY_VALUE;
      BufferXGBActive[i]         = EMPTY_VALUE;
      BufferRecLevel[i]          = EMPTY_VALUE;
      BufferRecConfidence[i]     = EMPTY_VALUE;
      BufferRecEV[i]             = EMPTY_VALUE;
      BufferRecSuggestedRisk[i]  = EMPTY_VALUE;
      if(_storedIdx < g_signalCount && g_signals[_storedIdx].barIndex == i)
      {
         while(_storedIdx < g_signalCount && g_signals[_storedIdx].barIndex == i)
         {
            if(g_signals[_storedIdx].isBuySignal)
               BufferBuySignal[i] = (double)g_signals[_storedIdx].caseNumber;
            else
               BufferSellSignal[i] = (double)g_signals[_storedIdx].caseNumber;
            BufferEntry[i] = g_signals[_storedIdx].entryPrice;
            BufferSL[i]    = g_signals[_storedIdx].stopLoss;
            BufferTP1[i]   = g_signals[_storedIdx].takeProfit1;
            BufferTP2[i]   = g_signals[_storedIdx].takeProfit2;
            BufferTP3[i]   = g_signals[_storedIdx].takeProfit3;
            // [ARROW-FIX] Redraw arrows for stored signals after fullRecalc cleanup
            if(g_signals[_storedIdx].isBuySignal)
               CreateSignalArrow(time[i], low[i], true, g_signals[_storedIdx].caseNumber);
            else
               CreateSignalArrow(time[i], high[i], false, g_signals[_storedIdx].caseNumber);
            if(g_signals[_storedIdx].forecast.valid)
            {
               BufferProbTP1[i] = g_signals[_storedIdx].forecast.ProbTP1;
               BufferProbTP2[i] = g_signals[_storedIdx].forecast.ProbTP2;
               BufferProbTP3[i] = g_signals[_storedIdx].forecast.ProbTP3;
               BufferProbSL[i] = g_signals[_storedIdx].forecast.ProbSL;
               BufferProbSamples[i] = g_signals[_storedIdx].forecast.ProbSamples;
               BufferProbDecayedTP1[i] = g_signals[_storedIdx].forecast.ProbDecayedTP1;
               BufferProbSurvivalRatio[i] = g_signals[_storedIdx].forecast.ProbSurvivalRatio;
               BufferProbExpiresMin[i] = g_signals[_storedIdx].forecast.ProbExpiresMin;
               BufferXGBProbTP1[i] = g_signals[_storedIdx].forecast.XGBProbTP1;
               BufferXGBActive[i] = g_signals[_storedIdx].forecast.XGBActive;
               BufferRecLevel[i] = g_signals[_storedIdx].forecast.RecLevel;
               BufferRecConfidence[i] = g_signals[_storedIdx].forecast.RecConfidence;
               BufferRecEV[i] = g_signals[_storedIdx].forecast.RecEV;
               BufferRecSuggestedRisk[i] = g_signals[_storedIdx].forecast.RecSuggestedRisk;
            }
            _storedIdx++;
         }
         continue;
      }
      bool isCurrentBar = (i == rates_total - 1);

      if(!isCurrentBar) DrawOSCrossMonitor(i, time, low, high);

      SignalResult signal = SignalDetector_Detect(i, rates_total, high, low, close, time);
      if(signal.caseNumber == 0) continue;

      int buySignal  = signal.isBuy  ? signal.caseNumber : 0;
      int sellSignal = !signal.isBuy ? signal.caseNumber : 0;

      //--- Current bar: buffer + alert only
      if(isCurrentBar)
      {


         if(time[i] != g_lastAlertTime)
         {
            g_lastAlertTime = time[i];
            string alertMsg = Symbol() + " " + GetTimeframeString() + " [FORMING]: ";
            if(buySignal > 0)
               alertMsg += "BUY Case " + IntegerToString(buySignal) +
                           " (" + SignalDetector_GetCaseName(buySignal) + ")";
            if(sellSignal > 0)
               alertMsg += "SELL Case " + IntegerToString(sellSignal) +
                           " (" + SignalDetector_GetCaseName(sellSignal) + ")";
            if(InpAlertPopup) Alert(alertMsg);
            if(InpAlertSound) PlaySound(InpAlertSoundFile);
         }
         continue;
      }
      if(buySignal > 0)
      {
         BufferBuySignal[i] = (double)buySignal;
         if(!fullRecalc && i >= rates_total - 2) DeleteOppositeArrows(true);
         CreateSignalArrow(time[i], low[i], true, buySignal);
         double baseEntry = (i < rates_total - 1) ? open[i + 1] : close[i];
         double atrNow = iATR(NULL, 0, InpATRPeriod, rates_total - 1 - i);
         double entryPrice = baseEntry + QEBarSpreadPrice(spread, i + 1);
         double sl, tp1, tp2, tp3, atrVal;
         CalculateSLTP(true, i, entryPrice, high, low, rates_total,
                       sl, tp1, tp2, tp3, atrVal, buySignal);
         double slDist  = MathAbs(entryPrice - sl);
         double tp1Dist = MathAbs(tp1 - entryPrice);
         double maxSLDist = atrVal * GetActiveSLRatio();
         if(slDist > maxSLDist * 1.5) sl = entryPrice - maxSLDist;
         slDist = MathAbs(entryPrice - sl);
         if(GetActiveTPRatio() >= GetActiveSLRatio() && slDist > 0 && tp1Dist / slDist < 1.0) sl = entryPrice - tp1Dist;
         {
            double curATR = iATR(NULL, 0, InpATRPeriod, rates_total - 1 - i);
            double minSLDist = curATR * GetActiveSLRatio() * 0.3;
            slDist = MathAbs(entryPrice - sl);
            if(slDist < minSLDist) { sl = entryPrice - minSLDist; slDist = minSLDist; }
         }
         if(InpSLTPMode == SLTP_EV_OPTIMIZED)
         {
            int maxFwd = GetMaxForwardBarsForTimeframe();
            double edgeBuy = MeasureEdgeFromHistory(buySignal, true, maxFwd,
                                                     BufferOrange, BufferBBUpper, BufferBBLower, i);
            int slLB = GetNormalizedSLLookback();
            double swSL = FindNearestSwingLow(low, i, slLB, rates_total)
                          - GetNormalizedSpreadBuffer() - atrVal * 0.1;
            double vSL = ValidateSLAgainstVolume(true, sl, entryPrice,
                                                  high, low, i, GetActivePriceDistLB(), atrVal);
            SLTPOptResult optRes;
            OptimizeSLTP_EV(true, entryPrice, sl, tp1, tp2, tp3, atrVal, edgeBuy, buySignal,
                            swSL, vSL, sl, tp1, tp2, tp3, optRes);
            slDist  = MathAbs(entryPrice - sl);
            tp1Dist = MathAbs(tp1 - entryPrice);
         }
         BufferEntry[i] = entryPrice;
         BufferSL[i]    = sl;
         BufferTP1[i]   = tp1;
         BufferTP2[i]   = tp2;
         BufferTP3[i]   = tp3;
         double angleZ = signal.angleStrength;
         double curSpread = QEBarSpreadPrice(spread, i + 1);
         int sigSessBlock = GetSessionBlock(time[i]);
         StoreSignal(time[i], i, buySignal, true, entryPrice, sl, tp1, tp2, tp3, atrVal, angleZ,
                     curSpread, sigSessBlock, signal.indicatorValue);
         TrackSignalForSession(time[i], buySignal, true, entryPrice, sl, tp1, (i >= rates_total - 2));

         // [PERF] Probability/recommendation: defer fullRecalc live scoring to Pass 2
         // after LoadAndMergeSignalsBinary() & UpdateBrierMetrics() finish hydrating.
         if((i >= rates_total - 2 && !fullRecalc) || IsBacktestMode())
            QEScoreSignalAtIndex(g_signalCount - 1, time[i], rates_total, (i == rates_total - 2));
         //--- Log signal + pending ONLY for the just-closed bar (forward-only). Re-logging every
         //--- historical signal on each fullRecalc is what forced the slow CSV wipe in LoggerInit.
         if(i >= rates_total - 2)
         {
            int   _bs        = rates_total - 1 - i;
            double _atrRatio  = SL_GetATRRatio(_bs);
            double _spreadPips= SL_GetSpreadPips();
            int    _d1Trend   = SL_GetMTFTrendForTF(TF_D1);
            int    _timeInSess= SL_GetTimeInSessionMin(time[i], sigSessBlock);
            LogSignalEntry(time[i], buySignal, true, entryPrice, sl, tp1, tp2, tp3, atrVal,
                           sigSessBlock, angleZ,
                           signal.indicatorValue, _atrRatio, _spreadPips, _d1Trend,
                           GetActiveSLTPMethod(), (bool)InpAutoTFConfig, _timeInSess);
            LogOutcomePending(time[i], buySignal, true);
         }
      }
      if(sellSignal > 0)
      {
         BufferSellSignal[i] = (double)sellSignal;
         if(!fullRecalc && i >= rates_total - 2) DeleteOppositeArrows(false);
         CreateSignalArrow(time[i], high[i], false, sellSignal);
         double baseEntry = (i < rates_total - 1) ? open[i + 1] : close[i];
         double atrNow = iATR(NULL, 0, InpATRPeriod, rates_total - 1 - i);
         double entryPrice = baseEntry;
         double sl, tp1, tp2, tp3, atrVal;
         CalculateSLTP(false, i, entryPrice, high, low, rates_total,
                       sl, tp1, tp2, tp3, atrVal, sellSignal);
         double slDist  = MathAbs(sl - entryPrice);
         double tp1Dist = MathAbs(entryPrice - tp1);
         double maxSLDist = atrVal * GetActiveSLRatio();
         if(slDist > maxSLDist * 1.5) sl = entryPrice + maxSLDist;
         slDist = MathAbs(sl - entryPrice);
         if(GetActiveTPRatio() >= GetActiveSLRatio() && slDist > 0 && tp1Dist / slDist < 1.0) sl = entryPrice + tp1Dist;
         {
            double curATR = iATR(NULL, 0, InpATRPeriod, rates_total - 1 - i);
            double minSLDist = curATR * GetActiveSLRatio() * 0.3;
            slDist = MathAbs(sl - entryPrice);
            if(slDist < minSLDist) { sl = entryPrice + minSLDist; slDist = minSLDist; }
         }
         if(InpSLTPMode == SLTP_EV_OPTIMIZED)
         {
            int maxFwd = GetMaxForwardBarsForTimeframe();
            double edgeSell = MeasureEdgeFromHistory(sellSignal, false, maxFwd,
                                                      BufferOrange, BufferBBUpper, BufferBBLower, i);
            int slLB = GetNormalizedSLLookback();
            double swSL = FindNearestSwingHigh(high, i, slLB, rates_total)
                          + GetNormalizedSpreadBuffer() + atrVal * 0.1;
            double vSL = ValidateSLAgainstVolume(false, sl, entryPrice,
                                                  high, low, i, GetActivePriceDistLB(), atrVal);
            SLTPOptResult optRes;
            OptimizeSLTP_EV(false, entryPrice, sl, tp1, tp2, tp3, atrVal, edgeSell, sellSignal,
                            swSL, vSL, sl, tp1, tp2, tp3, optRes);
            slDist  = MathAbs(sl - entryPrice);
            tp1Dist = MathAbs(entryPrice - tp1);
         }
         BufferEntry[i] = entryPrice;
         BufferSL[i]    = sl;
         BufferTP1[i]   = tp1;
         BufferTP2[i]   = tp2;
         BufferTP3[i]   = tp3;
         double angleZ = signal.angleStrength;
         double curSpread = QEBarSpreadPrice(spread, i + 1);
         int sigSessBlock = GetSessionBlock(time[i]);
         StoreSignal(time[i], i, sellSignal, false, entryPrice, sl, tp1, tp2, tp3, atrVal, angleZ,
                     curSpread, sigSessBlock, signal.indicatorValue);
         TrackSignalForSession(time[i], sellSignal, false, entryPrice, sl, tp1, (i >= rates_total - 2));

         // [PERF] Probability/recommendation: defer fullRecalc live scoring to Pass 2
         if((i >= rates_total - 2 && !fullRecalc) || IsBacktestMode())
            QEScoreSignalAtIndex(g_signalCount - 1, time[i], rates_total, (i == rates_total - 2));
         // [PERF] Forward-only logging (see buy branch): log once when the bar closes.
         if(i >= rates_total - 2)
         {
            int    _bs        = rates_total - 1 - i;
            double _atrRatio  = SL_GetATRRatio(_bs);
            double _spreadPips= SL_GetSpreadPips();
            int    _d1Trend   = SL_GetMTFTrendForTF(TF_D1);
            int    _timeInSess= SL_GetTimeInSessionMin(time[i], sigSessBlock);
            LogSignalEntry(time[i], sellSignal, false, entryPrice, sl, tp1, tp2, tp3, atrVal,
                           sigSessBlock, angleZ,
                           signal.indicatorValue, _atrRatio, _spreadPips, _d1Trend,
                           GetActiveSLTPMethod(), (bool)InpAutoTFConfig, _timeInSess);
            LogOutcomePending(time[i], sellSignal, false);
         }
      }
      //--- Alert on newly closed bar
      if(i == rates_total - 2 && (buySignal > 0 || sellSignal > 0))
      {
         if(time[i] != g_lastAlertTime)
         {
            g_lastAlertTime = time[i];
            string alertMsg = Symbol() + " " + GetTimeframeString() + " QuantEdge: ";
            if(buySignal > 0)
               alertMsg += "BUY Case " + IntegerToString(buySignal) +
                           " (" + SignalDetector_GetCaseName(buySignal) + ")";
            if(sellSignal > 0)
               alertMsg += "SELL Case " + IntegerToString(sellSignal) +
                           " (" + SignalDetector_GetCaseName(sellSignal) + ")";
            if(InpAlertPopup) Alert(alertMsg);
            if(InpAlertSound) PlaySound(InpAlertSoundFile);
         }
      }
   }
   static datetime lastVirtualTime = 0;
   if(InpEnableVirtualTrades && g_signalCount > 0)
   {
      SignalData latest = g_signals[g_signalCount-1];
      if(latest.barIndex == rates_total-2 && latest.signalTime > lastVirtualTime)
      {
         if(lastVirtualTime > 0) VP_CloseAllBySignal(lastVirtualTime,MarketInfo(Symbol(), MODE_BID),MarketInfo(Symbol(), MODE_ASK));
         CalculateEntryZones(latest.isBuySignal, latest.barIndex, latest.entryPrice, latest.stopLoss,
                             latest.takeProfit1, latest.atrValue, high, low, rates_total, BufferOrange, BufferBBUpper, BufferBBLower);
         OnNewSignal(latest);
         lastVirtualTime = latest.signalTime;
      }
   }
   if(fullRecalc)
   {
      FlushLogQueues(); // Bulk flush all historical log rows to CSV
   }

   // After fullRecalc scan: load old signals from binary and merge using actual scan window start.
   if(fullRecalc)
   {
      datetime winStart = (sigStart >= 0 && sigStart < rates_total) ? time[sigStart] : time[0];
      LoadAndMergeSignalsBinary(winStart);
   }

   //=================================================================
   // V11: Update multi-source data
   //=================================================================
   static datetime s_lastBarTime = 0;
   datetime currentBarTime = iTime(NULL, 0, 0);
   bool isNewBar = (currentBarTime != s_lastBarTime);
   // Lightweight: every tick
   RefreshIntermarketData();
   RefreshUS10YData();
   RefreshADXData();
   RefreshMACDData();
   PublishADXGateState();
   PublishEconBlackoutState();
   CheckPendingOutcomes();
   CheckAndLogNewlyResolved(); // Log resolved outcomes to CSV
   if(InpEnableVirtualTrades)
      UpdateVirtualPositions_Tick(MarketInfo(Symbol(), MODE_BID), MarketInfo(Symbol(), MODE_ASK));

   // Heavy: per new bar OR right after fullRecalc so Pass 2 sees hydrated Brier/WF/Session stats
   if(isNewBar || fullRecalc)
   {
      if(isNewBar) s_lastBarTime = currentBarTime;
      FlushLogQueues(); // Flush any live-queued signals/outcomes to CSV
      if(isNewBar && InpEnableVirtualTrades)
         UpdateVirtualPositions_OnBar();
      UpdateSessionStats();
      CalculateRollingPerformance();
      CalculateWalkForwardMetrics();
      UpdateBrierMetrics();
      UpdateXGBBrierMetrics();
      if(InpEnableXGBShadow) UpdateXGBShadowBrierMetrics();
      // Memory management: cap outcomes at 500
      if(g_outcomeCount > 500)
      {
         int removeCount = g_outcomeCount - 500;
         for(int i = 0; i < 500; i++)
            g_outcomes[i] = g_outcomes[i + removeCount];
         g_outcomeCount = 500;
         ArrayResize(g_outcomes, 500);
      }
   }

   // Pass 2 (fullRecalc live): score retryable tail signals AFTER .bin merge & Brier hydration
   if(fullRecalc && !IsBacktestMode())
   {
      int tailMinBar = MathMax(0, rates_total - 2 - 5);
      for(int si = 0; si < g_signalCount; si++)
      {
         int bIdx = g_signals[si].barIndex;
         if(bIdx >= tailMinBar && bIdx <= rates_total - 2)
         {
            bool isNewestSig = (si == g_signalCount - 1);
            QEScoreSignalAtIndex(si, time[bIdx], rates_total, isNewestSig);
         }
      }
      if(InpEnableSignalLog) FlushLogQueues();
   }

   // Auto-rescore latest signal when EA writes/updates QE_BrierMinN_ or QE_BrierFloor_
   bool brierGVChanged = false;
   if(!IsBacktestMode())
   {
      string symBrier = QEGVScope();
      int curBrierMinN = GlobalVariableCheck("QE_BrierMinN_" + symBrier)
                         ? (int)GlobalVariableGet("QE_BrierMinN_" + symBrier)
                         : MathMax(0, InpBrierMinSamples);
      double curBrierFloor = GlobalVariableCheck("QE_BrierFloor_" + symBrier)
                             ? MathMax(0.0, MathMin(1.0, GlobalVariableGet("QE_BrierFloor_" + symBrier)))
                             : MathMax(0.0, MathMin(1.0, InpBrierFloorShrink));
      static int    s_lastBrierMinN  = -999;
      static double s_lastBrierFloor = -1.0;
      if(fullRecalc || s_lastBrierMinN == -999)
      {
         s_lastBrierMinN  = curBrierMinN;
         s_lastBrierFloor = curBrierFloor;
      }
      else if(curBrierMinN != s_lastBrierMinN || MathAbs(curBrierFloor - s_lastBrierFloor) > 1e-6)
      {
         s_lastBrierMinN  = curBrierMinN;
         s_lastBrierFloor = curBrierFloor;
         g_tfGeneration++;
         if(g_signalCount > 0)
         {
            int lastSigIdx = g_signalCount - 1;
            int lastBarIdx = g_signals[lastSigIdx].barIndex;
            if(lastBarIdx >= 0 && lastBarIdx <= rates_total - 2)
               QEScoreSignalAtIndex(lastSigIdx, time[lastBarIdx], rates_total, true);
         }
         brierGVChanged = true;
      }
   }
   //=================================================================
   // UPDATE DISPLAY (throttled ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â ported from MQ5)
   //=================================================================
   if(g_signalCount > 0)
   {
      static uint    s_lastDrawTick = 0;
      static double  s_lastDrawPrice = 0;
      static int     s_lastDrawSignalIdx = -1;
      static bool    s_sltpDrawn = false;
      static bool    s_zonesDrawn = false;
      static double  s_zonesCachedSL = 0;
      static datetime s_zonesCachedSignalTime = 0;
      static bool    s_lastSuppressMode = false;

      // [ZONE-FIX] Reset stale drawing state after full recalculation.
      // Static vars survive DeInit/Init ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â without this reset, zones from a
      // previous TF or signal set persist when g_activeSignalIndex coincides
      // with s_lastDrawSignalIdx by index alone.
      if(fullRecalc)
      {
         s_zonesDrawn            = false;
         s_sltpDrawn             = false;
         s_lastDrawSignalIdx     = -1;
         s_zonesCachedSL         = 0;
         s_zonesCachedSignalTime = 0;
      }

      // Auto-switch to latest signal when new signal appears
      static int s_prevSignalCount = 0;
      static datetime s_prevNewestTime = 0;
      datetime newestTime = (g_signalCount > 0) ? g_signals[g_signalCount-1].signalTime : 0;
      if((g_signalCount > s_prevSignalCount && s_prevSignalCount > 0) ||
         (newestTime > s_prevNewestTime && s_prevNewestTime > 0))
      {
         g_userSelectedSignal = false;
      }
      s_prevSignalCount = g_signalCount;
      s_prevNewestTime  = newestTime;

      double curPrice = iClose(NULL, 0, 0);

      if(!g_userSelectedSignal)
         g_activeSignalIndex = g_signalCount - 1;
      else if(g_activeSignalIndex < 0 || g_activeSignalIndex >= g_signalCount)
      {
         g_activeSignalIndex = g_signalCount - 1;
         g_userSelectedSignal = false;
      }
      if(g_activeSignalIndex != s_lastDrawSignalIdx)
      {
         s_zonesDrawn = false;
         s_sltpDrawn  = false;
         // [ZONE-FIX] Eagerly remove stale zone objects so they don't linger
         // when the new signal is suppressed (AVOID/WAIT) and DrawZoneLines
         // is skipped. Objects are recreated in the same OnCalculate call
         // if the new signal is displayable.
         DeleteObjectsByPrefix(PREFIX_ZONE);
      }
      SignalData activeSig = g_signals[g_activeSignalIndex];

      uint currentTick = GetTickCount();
      bool forceRedraw = brierGVChanged;
      if(g_activeSignalIndex != s_lastDrawSignalIdx) forceRedraw = true;
      if(isNewBar) forceRedraw = true;
      double priceDelta = MathAbs(curPrice - s_lastDrawPrice);
      if(activeSig.atrValue > 0 && priceDelta > activeSig.atrValue * 0.1) forceRedraw = true;

      if(!forceRedraw && (currentTick - s_lastDrawTick) < 200)
      {
         // Skip redraw this tick
      }
      else
      {
         s_lastDrawTick = currentTick;
         s_lastDrawPrice = curPrice;
         s_lastDrawSignalIdx = g_activeSignalIndex;

         if(InpShowMTF && (isNewBar || forceRedraw)) RefreshMTFData(activeSig.signalTime + Period() * 60);
         if(InpShowProbability) CalculateProbability(g_activeSignalIndex, BufferOrange, BufferBBUpper, BufferBBLower);
         if(g_intermarket.isAvailable)
            GetIntermarketScore(activeSig.isBuySignal);

         bool suppressDisplay = false;
         int mtfAgree = 0;
         if(InpShowMTF && g_mtfCount > 0) mtfAgree = CalculateMTFAgreement();
         double slDist  = MathAbs(activeSig.entryPrice - activeSig.stopLoss);
         double tp1Dist = MathAbs(activeSig.takeProfit1 - activeSig.entryPrice);
         int recN = (int)MathRound(g_currentProb.nEffT1 + g_currentProb.nEffT2);
         TradeRecommendation rec = GetTradeRecommendation(
            activeSig.caseNumber, activeSig.isBuySignal,
            g_currentProb.probTP1, g_currentProb.probSL,
            recN, mtfAgree,
            slDist, tp1Dist, activeSig.atrValue, activeSig.signalTime);
         // [FIX] Write back probability/recommendation buffers for EA CopyBuffer()
         int sigBarIdx = activeSig.barIndex;
         if(sigBarIdx >= 0 && sigBarIdx < rates_total)
         {





            BufferProbDecayedTP1[sigBarIdx]     = g_currentProb.decayedProbTP1;
            BufferProbSurvivalRatio[sigBarIdx]  = g_currentProb.survivalRatio;
            BufferProbExpiresMin[sigBarIdx]     = g_currentProb.expiresMinutes;
         }
         if(!InpEAMode && !IsBacktestMode() && g_activeSignalIndex == g_signalCount - 1)
         {
            string symLiveGV = QEGVScope();
            if(GlobalVariableCheck("QE_SigTime_" + symLiveGV) &&
               (datetime)GlobalVariableGet("QE_SigTime_" + symLiveGV) == activeSig.signalTime)
            {
               bool _okGV = true;
               _QESetTempGV("QE_SigDecayedTP1_" + symLiveGV, g_currentProb.decayedProbTP1, _okGV);
               _QESetTempGV("QE_SigSurvival_"   + symLiveGV, g_currentProb.survivalRatio,  _okGV);
            }
         }

         if(rec.level == REC_AVOID || rec.level == REC_COUNTER_TREND || rec.level == REC_WAIT)
            suppressDisplay = true;
         // Keep chart zone lines in sync with dashboard: dashboard hides its
         // Entry Zones section once SL is breached (PanelDrawing.mqh isInvalidated),
         // so suppress chart zone lines on the same condition.
         bool isInvalidated = false;
         if(activeSig.isBuySignal  && curPrice <= activeSig.stopLoss) isInvalidated = true;
         if(!activeSig.isBuySignal && curPrice >= activeSig.stopLoss) isInvalidated = true;
         if(isInvalidated) suppressDisplay = true;



         // Indicator's own panel/dashboard only makes sense on a live chart;
         // when driven by an EA in Strategy Tester, suppress it entirely.
         if(!IsBacktestMode())
         {
            DrawDashboard(g_activeSignalIndex);
            if(InpDashboardMode != DASHBOARD_MANUAL && InpShowProbExplain && g_activeSignalIndex >= 0)
               DrawExplainPanel();
         }

         bool modeChanged = (suppressDisplay != s_lastSuppressMode);
         s_lastSuppressMode = suppressDisplay;

         if(!s_sltpDrawn || forceRedraw || modeChanged)
         {
            DrawSLTPLines(g_activeSignalIndex, suppressDisplay);
            s_sltpDrawn = true;
         }

         // [ZONE-FIX2] Identify "same signal" by signalTime, not just entry/SL
         // proximity. Two DIFFERENT signals (e.g. a reversal firing right after
         // the prior one) can share a near-identical entry/SL by coincidence ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â
         // price/SL proximity alone then fails to detect the swap, leaving
         // g_entryZones[] (and the Z2/Z3 labels drawn from it) stale from the
         // old signal while SL/EN ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â read directly from activeSig, not cached ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â
         // update correctly. That mismatch is what shows up as "wrong zone".
         if(s_zonesDrawn && g_validZoneCount > 0 &&
            (s_zonesCachedSignalTime != activeSig.signalTime ||
             MathAbs(g_entryZones[0].price - activeSig.entryPrice) > _Point ||
             MathAbs(s_zonesCachedSL - activeSig.stopLoss) > _Point))
            s_zonesDrawn = false;
         bool needZoneRedraw = !s_zonesDrawn
                               || g_activeSignalIndex != s_lastDrawSignalIdx;

         // Virtual trade tracking must see EVERY new signal for accurate backtest
         // stats, independent of whether display is suppressed (AVOID/WAIT/COUNTER_TREND).
         if(needZoneRedraw)
         {
            CalculateEntryZones(
               activeSig.isBuySignal, activeSig.barIndex,
               activeSig.entryPrice, activeSig.stopLoss, activeSig.takeProfit1,
               activeSig.atrValue, high, low, rates_total,
               BufferOrange, BufferBBUpper, BufferBBLower);
            s_zonesCachedSL         = activeSig.stopLoss;
            s_zonesCachedSignalTime = activeSig.signalTime;
         }
         if(!suppressDisplay && needZoneRedraw)
         {
            DrawZoneLines(false);
            s_zonesDrawn = true;
         }



         if(suppressDisplay && s_zonesDrawn)
         {
            DeleteObjectsByPrefix(PREFIX_ZONE);
            s_zonesDrawn = false;
         }

         if(InpShowProbability) DrawProbabilityLabels(suppressDisplay);
         ChartRedraw();
      }
   }
   else
   {
      if(InpShowMTF) RefreshMTFData();
      if(!IsBacktestMode())
      {
         DrawDashboard(-1);
         if(InpDashboardMode != DASHBOARD_MANUAL && InpShowProbExplain)
            DeleteObjectsByPrefix(PREFIX_EXPLAIN);
      }
   }

   // Flush scoring queue immediately ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â LogScoringSnapshot() runs after both new-bar
   // and fullRecalc FlushLogQueues() calls, so scoring rows would otherwise wait
   // until the next bar. Scoring is at most 1 row per signal so disk cost is minimal.
   if(s_scoringQueueCount > 0) FlushLogQueues();

   return(rates_total);
}

//+------------------------------------------------------------------+
//| GV Signal Bridge ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â publish latest signal for EA consumption       |
//+------------------------------------------------------------------+
void _QESetTempGV(string key, double val, bool &ok)
{
   if(!GlobalVariableCheck(key)) GlobalVariableTemp(key);
   if(GlobalVariableSet(key, val) == 0) ok = false;
}

void QEScoreSignalAtIndex(int sigIdx, datetime barTime, int rates_total, bool allowSideEffects)
{
   if(sigIdx < 0 || sigIdx >= g_signalCount) return;
   int i = g_signals[sigIdx].barIndex;
   if(i < 0 || i >= rates_total - 1) return;

   if(InpShowMTF) RefreshMTFData(barTime + Period() * 60);
   CalculateProbability(sigIdx, BufferOrange, BufferBBUpper, BufferBBLower, true);

   int mtfAgree = 0;
   if(InpShowMTF && g_mtfCount > 0) mtfAgree = CalculateMTFAgreement();
   int recN = (int)MathRound(g_currentProb.nEffT1 + g_currentProb.nEffT2);
   double slDist  = MathAbs(g_signals[sigIdx].entryPrice - g_signals[sigIdx].stopLoss);
   double tp1Dist = MathAbs(g_signals[sigIdx].takeProfit1 - g_signals[sigIdx].entryPrice);
   TradeRecommendation rec = GetTradeRecommendation(
      g_signals[sigIdx].caseNumber, g_signals[sigIdx].isBuySignal,
      g_currentProb.probTP1, g_currentProb.probSL,
      recN, mtfAgree, slDist, tp1Dist, g_signals[sigIdx].atrValue, barTime);

   BufferProbTP1[i]            = g_currentProb.probTP1;
   BufferProbTP2[i]            = g_currentProb.probTP2;
   BufferProbTP3[i]            = g_currentProb.probTP3;
   BufferProbSL[i]             = g_currentProb.probSL;
   BufferProbSamples[i]        = (double)recN;
   BufferProbDecayedTP1[i]     = g_currentProb.decayedProbTP1;
   BufferProbSurvivalRatio[i]  = g_currentProb.survivalRatio;
   BufferProbExpiresMin[i]     = g_currentProb.expiresMinutes;
   BufferXGBProbTP1[i]         = g_currentProb.xgbProbTP1;
   BufferXGBActive[i]          = g_currentProb.xgbActive ? 1.0 : 0.0;
   BufferRecLevel[i]           = (double)rec.level;
   BufferRecConfidence[i]      = rec.confidence;
   BufferRecEV[i]              = rec.ev;
   BufferRecSuggestedRisk[i]   = rec.suggestedRisk;

   g_signals[sigIdx].forecast.ProbTP1           = BufferProbTP1[i];
   g_signals[sigIdx].forecast.ProbTP2           = BufferProbTP2[i];
   g_signals[sigIdx].forecast.ProbTP3           = BufferProbTP3[i];
   g_signals[sigIdx].forecast.ProbSL            = BufferProbSL[i];
   g_signals[sigIdx].forecast.ProbSamples       = BufferProbSamples[i];
   g_signals[sigIdx].forecast.ProbDecayedTP1    = BufferProbDecayedTP1[i];
   g_signals[sigIdx].forecast.ProbSurvivalRatio = BufferProbSurvivalRatio[i];
   g_signals[sigIdx].forecast.ProbExpiresMin    = BufferProbExpiresMin[i];
   g_signals[sigIdx].forecast.XGBProbTP1        = BufferXGBProbTP1[i];
   g_signals[sigIdx].forecast.XGBActive         = BufferXGBActive[i];
   g_signals[sigIdx].forecast.RecLevel          = BufferRecLevel[i];
   g_signals[sigIdx].forecast.RecConfidence     = BufferRecConfidence[i];
   g_signals[sigIdx].forecast.RecEV             = BufferRecEV[i];
   g_signals[sigIdx].forecast.RecSuggestedRisk  = BufferRecSuggestedRisk[i];
   g_signals[sigIdx].forecast.valid             = true;
   g_signals[sigIdx].predictedProb              = g_currentProb.probTP1;
   g_signals[sigIdx].xgbPredictedProb           = g_currentProb.xgbActive ? g_currentProb.xgbProbTP1 : 0;
   if(InpEnableXGBShadow) g_signals[sigIdx].xgbShadowPredictedProb = g_xgbShadowProbTP1;

   if(!allowSideEffects) return;

   if(i == rates_total - 2 && InpEnableSignalLog && g_signals[sigIdx].signalTime != s_lastLoggedScoreTime)
   {
      s_lastLoggedScoreTime = g_signals[sigIdx].signalTime;
      MqlDateTime sigDt;
      TimeToStruct(g_signals[sigIdx].signalTime, sigDt);
      int mtfAgreePctLog = CalculateMTFAgreement();
      string mtfTrendStr = (mtfAgreePctLog > 50) ? "BULL" : (mtfAgreePctLog < -50 ? "BEAR" : "NEUTRAL");
      double rrLog = (slDist > 0) ? tp1Dist / slDist : 0;
      LogScoringSnapshot(
         g_signals[sigIdx].signalTime, g_signals[sigIdx].caseNumber, g_signals[sigIdx].isBuySignal,
         rec.confidence, rec.label,
         g_currentProb.probTP1, g_currentProb.probSL, recN,
         rec.ev, rrLog, mtfAgreePctLog, mtfTrendStr,
         g_signals[sigIdx].angleStrength, sigDt.hour, sigDt.day_of_week,
         g_spreadRegime.spreadRatio, g_walkForward.isRobust,
         SL_GetMTFTrendForTF(TF_H4), SL_GetMTFTrendForTF(TF_H1),
         g_currentProb.rawCountT1, g_currentProb.rawCountT2,
         g_currentProb.countT3, g_currentProb.realPct,
         g_currentProb.xgbProbTP1,
         InpUseADXFilter ? GetADXValue(1) : 0.0,
         InpUseMACDFilter ? GetMACDHistogram(1) : 0.0,
         InpUseMACDFilter ? GetMACDHistogramSlope(1) : 0.0,
         g_us10y.isAvailable ? g_us10y.trend : 0.0);
   }
   if(!IsBacktestMode())
      PublishSignalToGV(barTime, g_signals[sigIdx].caseNumber, g_signals[sigIdx].isBuySignal,
                        g_signals[sigIdx].entryPrice, g_signals[sigIdx].stopLoss,
                        g_signals[sigIdx].takeProfit1, g_signals[sigIdx].takeProfit2, g_signals[sigIdx].takeProfit3,
                        (double)rec.level, rec.confidence, rec.ev, rec.suggestedRisk,
                        g_currentProb.probTP1, (double)recN, g_currentProb.probSL,
                        g_currentProb.decayedProbTP1, g_currentProb.survivalRatio);
}

void PublishSignalToGV(datetime barTime, int caseNum, bool isBuy, double entry, double sl, double tp1,
                       double tp2, double tp3, double recLevel, double confidence, double ev, double risk, double probTP1,
                       double probSamples = 0.0, double probSL = 0.0, double decayedTP1 = 0.0, double survival = 1.0)
{
   if(InpEAMode) return; // EA-owned instances already expose buffers directly.
   string sym = QEGVScope();
   string lock = "QE_SigSeq_" + sym;
   if(!GlobalVariableCheck(lock)) GlobalVariableTemp(lock);
   double seq = GlobalVariableGet(lock);
   if(((long)seq % 2) != 0 || !GlobalVariableSetOnCondition(lock,seq+1,seq)) return;
   bool ok = true;
   _QESetTempGV("QE_SigDir_"        + sym, isBuy ? 1.0 : -1.0, ok);
   _QESetTempGV("QE_SigCase_"       + sym, (double)caseNum, ok);
   _QESetTempGV("QE_SigTime_"       + sym, (double)barTime, ok);
   _QESetTempGV("QE_SigPubTime_"    + sym, (double)TimeCurrent(), ok);
   _QESetTempGV("QE_SigEntry_"      + sym, entry, ok);
   _QESetTempGV("QE_SigSL_"         + sym, sl, ok);
   _QESetTempGV("QE_SigTP1_"        + sym, tp1, ok);
   _QESetTempGV("QE_SigTP2_"        + sym, tp2, ok);
   _QESetTempGV("QE_SigTP3_"        + sym, tp3, ok);
   _QESetTempGV("QE_SigRecLv_"      + sym, recLevel, ok);
   _QESetTempGV("QE_SigConf_"       + sym, confidence, ok);
   _QESetTempGV("QE_SigEV_"         + sym, ev, ok);
   _QESetTempGV("QE_SigRisk_"       + sym, risk, ok);
   _QESetTempGV("QE_SigProbTP1_"    + sym, probTP1, ok);
   _QESetTempGV("QE_SigSamples_"    + sym, probSamples, ok);
   _QESetTempGV("QE_SigProbSL_"     + sym, probSL, ok);
   _QESetTempGV("QE_SigDecayedTP1_" + sym, decayedTP1, ok);
   _QESetTempGV("QE_SigSurvival_"   + sym, survival, ok);
   _QESetTempGV("QE_SigValid_"      + sym, ok ? 1.0 : 0.0, ok);
   GlobalVariableSetOnCondition(lock, seq + 2, seq + 1); // Always release odd lock
}

void CleanupSignalGV()
{
   if(InpEAMode || IsBacktestMode()) return;
   string sym = QEGVScope();
   string lock = "QE_SigSeq_" + sym;
   if(GlobalVariableCheck(lock))
   {
      double seq = GlobalVariableGet(lock);
      if(((long)seq % 2) != 0)
         GlobalVariableSet(lock, seq + 1.0); // Keep sequence monotonic across reloads
   }
   GlobalVariableDel("QE_SigValid_"      + sym);
   GlobalVariableDel("QE_SigDir_"        + sym);
   GlobalVariableDel("QE_SigCase_"       + sym);
   GlobalVariableDel("QE_SigTime_"       + sym);
   GlobalVariableDel("QE_SigPubTime_"    + sym);
   GlobalVariableDel("QE_SigEntry_"      + sym);
   GlobalVariableDel("QE_SigSL_"         + sym);
   GlobalVariableDel("QE_SigTP1_"        + sym);
   GlobalVariableDel("QE_SigTP2_"        + sym);
   GlobalVariableDel("QE_SigTP3_"        + sym);
   GlobalVariableDel("QE_SigRecLv_"      + sym);
   GlobalVariableDel("QE_SigConf_"       + sym);
   GlobalVariableDel("QE_SigEV_"         + sym);
   GlobalVariableDel("QE_SigRisk_"       + sym);
   GlobalVariableDel("QE_SigProbTP1_"    + sym);
   GlobalVariableDel("QE_SigSamples_"    + sym);
   GlobalVariableDel("QE_SigProbSL_"     + sym);
   GlobalVariableDel("QE_SigDecayedTP1_" + sym);
   GlobalVariableDel("QE_SigSurvival_"   + sym);
}
//+------------------------------------------------------------------+
