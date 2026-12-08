//+------------------------------------------------------------------+
//|                                                   Globals.mqh      |
//|                         QuantEdge - Global Variables             |
//+------------------------------------------------------------------+
#ifndef QE_GLOBALS_MQH
#define QE_GLOBALS_MQH

#include "Structs.mqh"

//+------------------------------------------------------------------+
//| Internal RSI data                                                  |
//+------------------------------------------------------------------+
double g_rawRSI[];

//+------------------------------------------------------------------+
//| State tracking                                                     |
//+------------------------------------------------------------------+
int      g_prevRatesTotal  = 0;
int      g_ratesTotal      = 0;
datetime g_lastAlertTime   = 0;
int      g_tfGeneration    = 0;   // Bumped on every fullRecalc (TF switch/history rebuild) — invalidates static caches keyed on bar-local data

//+------------------------------------------------------------------+
//| Signal storage                                                     |
//+------------------------------------------------------------------+
SignalData g_signals[];
int        g_signalCount       = 0;
int        g_activeSignalIndex = -1;
bool       g_userSelectedSignal = false;  // User clicked an arrow → don't auto-override

//+------------------------------------------------------------------+
//| MTF data                                                           |
//+------------------------------------------------------------------+
MTFStatus       g_mtfData[6];
int             g_mtfCount = 0;

//+------------------------------------------------------------------+
//| MTF RAM Buffers — per-TF RSI history in RAM, no file I/O          |
//| Slot: 0=M5 1=M15 2=M30 3=H1 4=H4 5=D1                           |
//| barIdx 0 = most recent HTF bar, higher = older                    |
//+------------------------------------------------------------------+
#define MTF_RAM_BARS 250
// [PERF] Only bar indices [0] and [2] of the MTF buffers are ever read (GetMTFTrend).
// Build just a few recent HTF bars on init instead of all MTF_RAM_BARS; the buffer still
// grows to MTF_RAM_BARS over the session via MTF_UpdateRamBuffer. Slashes per-TF-switch
// HTF iRSI reads (~1100 -> ~170) that caused a multi-second stall in MTF_InitRamBuffers.
#define MTF_INIT_BUILD_BARS 8
double   g_mtfRamGreen  [6][MTF_RAM_BARS];
double   g_mtfRamRed    [6][MTF_RAM_BARS];
double   g_mtfRamOrange [6][MTF_RAM_BARS];
datetime g_mtfRamBarTime[6][MTF_RAM_BARS];
int      g_mtfRamCount  [6];
datetime g_mtfRamLastTime[6];
bool     g_mtfRamReady  [6];

//+------------------------------------------------------------------+
//| Probability data                                                   |
//+------------------------------------------------------------------+
ProbabilityData g_currentProb;
ExplainData     g_explainData;
double          g_cachedEdge = 0.51;
BrierMetrics    g_brierMetrics;
// Per-case Brier calibration (index by caseNumber 0-9). Lets the shrink isolate
// a single case's calibration instead of pooling all cases globally.
double          g_brierCaseScore[10];   // mean squared error per case (0 = no data)
int             g_brierCaseSamples[10]; // resolved outcomes matched per case

// XGBoost integration state (V12)
double          g_xgbProbTP1       = 0.0;    // Latest XGBoost prediction (0-100)
double          g_xgbBrierScore    = 0.25;   // XGBoost Brier score (starts at random baseline)
int             g_xgbBrierSamples  = 0;      // Resolved outcomes with XGB prediction stored

// XGBoost shadow (A/B candidate) state — Sprint 4, observational only
double          g_xgbShadowProbTP1      = 0.0;    // Latest shadow model prediction (0-100)
double          g_xgbShadowBrierScore   = 0.25;   // Shadow model Brier score (starts at random baseline)
int             g_xgbShadowBrierSamples = 0;      // Resolved outcomes with shadow prediction stored

//+------------------------------------------------------------------+
//| Entry Zone data                                                    |
//+------------------------------------------------------------------+
EntryZone g_entryZones[5];
int       g_validZoneCount       = 0;
int       g_recommendedZoneCount = 0;
bool      g_forceZoneRedraw      = false;

//+------------------------------------------------------------------+
//| Panel state                                                        |
//+------------------------------------------------------------------+
int  g_panelPosX     = 20;
int  g_panelPosY     = 60;
bool g_panelDragging = false;
int  g_dragOffsetX   = 0;
int  g_dragOffsetY   = 0;

bool g_panelUserMoved = false;   // User đã drag panel → don't auto-adjust
bool g_manualPanelCollapsed = false;  // Manual Trading panel collapsed state

//+------------------------------------------------------------------+
//| Panel position persistence                                         |
//+------------------------------------------------------------------+
string PanelGVName_X() { return("QE_PanelX_" + Symbol()); }
string PanelGVName_Y() { return("QE_PanelY_" + Symbol()); }

void SavePanelPosition()
{
   GlobalVariableSet(PanelGVName_X(), (double)g_panelPosX);
   GlobalVariableSet(PanelGVName_Y(), (double)g_panelPosY);
}

void LoadPanelPosition()
{
   if(GlobalVariableCheck(PanelGVName_X()) && GlobalVariableCheck(PanelGVName_Y()))
   {
      g_panelPosX = (int)GlobalVariableGet(PanelGVName_X());
      g_panelPosY = (int)GlobalVariableGet(PanelGVName_Y());
      if(g_panelPosX < 0 || g_panelPosX > 2000) g_panelPosX = InpPanelDefaultX;
      if(g_panelPosY < 0 || g_panelPosY > 2000) g_panelPosY = InpPanelDefaultY;
      g_panelUserMoved = true;  // ← THÊM: đã có saved position = user đã move trước đó
   }
   else
   {
      g_panelPosX = InpPanelDefaultX;
      g_panelPosY = InpPanelDefaultY;
      g_panelUserMoved = false;
   }
}

//+------------------------------------------------------------------+
//| Signal storage functions                                           |
//+------------------------------------------------------------------+
void StoreSignal(datetime t, int barIdx, int caseNum, bool isBuy,
                 double entry, double sl, double tp1, double tp2, double tp3,
                 double atr, double angleZ = 0.0,
                 double spread = 0.0, int sessBlock = -1, double rsiVal = 0.0)
{
   g_signalCount++;
   ArrayResize(g_signals, g_signalCount, 128);
   int idx = g_signalCount - 1;
   ZeroMemory(g_signals[idx]);
   g_signals[idx].signalTime    = t;
   // [ISSUE #4 FIX] Compute and store UTC-normalized time at signal creation.
   // NormalizeCandleToUTC converts broker local time → UTC → snaps to standard
   // TF boundary. Stored once here so all downstream consumers (GetSessionBlock,
   // ScanStoredSignalsBoth) use consistent UTC time without re-converting each call.
   g_signals[idx].signalTimeUTC = NormalizeCandleToUTC(t, Period());
   g_signals[idx].barIndex      = barIdx;
   g_signals[idx].caseNumber    = caseNum;
   g_signals[idx].isBuySignal   = isBuy;
   g_signals[idx].entryPrice    = entry;
   g_signals[idx].stopLoss      = sl;
   g_signals[idx].takeProfit1   = tp1;
   g_signals[idx].takeProfit2   = tp2;
   g_signals[idx].takeProfit3   = tp3;
   g_signals[idx].atrValue      = atr;
   g_signals[idx].angleStrength = angleZ;
   g_signals[idx].rsiPeriod     = InpRSIPeriod;
   g_signals[idx].simCachedTP       = 99;
   g_signals[idx].simCachedBTR      = 0;
   g_signals[idx].edgeCachedOutcome = 99;
   // [S2/S3] Context fields
   g_signals[idx].spreadAtSignal = spread;
   g_signals[idx].sessionBlock   = (sessBlock >= 0) ? sessBlock : GetSessionBlock(t);
   g_signals[idx].rsiAtSignal    = rsiVal;
   g_signals[idx].predictedProb  = 0;
   g_signals[idx].xgbPredictedProb = 0;
}

int FindSignalByArrowName(string arrowName)
{
   string parts[];
   int cnt = StringSplit(arrowName, '_', parts);
   if(cnt < 5) return(-1);
   bool isBuy = (parts[2] == "BUY");
   int caseNum = (int)StringToInteger(parts[3]);
   datetime sigTime = (datetime)StringToInteger(parts[4]);
   for(int i = g_signalCount - 1; i >= 0; i--)
      if(g_signals[i].signalTime == sigTime &&
         g_signals[i].caseNumber == caseNum &&
         g_signals[i].isBuySignal == isBuy)
         return(i);
   return(-1);
}


//+------------------------------------------------------------------+
//| V11: Multi-Source + Walk-Forward data                               |
//+------------------------------------------------------------------+
IntermarketData   g_intermarket;
US10YData         g_us10y;
SessionStats      g_sessionStats;
WalkForwardData   g_walkForward;
RollingPerformance g_rollingPerf;
SpreadRegime      g_spreadRegime;
VolRegimeData     g_volRegime;
MarketStateData   g_marketState;

// [GMT-FIX-0] GMT normalization state
bool   g_gmtNormActive      = false;   // true when H4 normalization is active
int    g_gmtBrokerOffset    = 0;       // cached broker GMT offset for display
bool   g_gmtDataQualityWarn = false;   // true when Bayesian/Session guards fired
string g_gmtWarnReason      = "";      // reason text for data quality warning
bool   g_normRecalcDone     = false;   // true after first fullRecalc with normalized RSI ready
bool   g_gmtMTFNormNeeded  = false;   // true when offset != 0 — MTF H4/D1 slots use normalized RSI

//--- Signal outcome tracking for rolling performance
struct SignalOutcome
{
   datetime signalTime;
   int      caseNumber;
   bool     isBuy;
   int      sessionBlock;   // 0=Asian, 1=London, 2=Overlap, 3=LateNY
   double   entryPrice;
   double   stopLoss;
   double   takeProfit1;
   double   spreadAtSignal;  // Historical Ask approximation for SELL
   int      outcome;        // 1=TP1 hit, -1=SL hit, -2=Reversal, 0=pending
   datetime outcomeTime;
   double   mfe;            // Max Favorable Excursion from entry price
   double   mae;            // Max Adverse Excursion from entry price
   bool     loggedToFile;  // Prevent duplicate outcome logging
};

SignalOutcome g_outcomes[];
int           g_outcomeCount = 0;

//+------------------------------------------------------------------+
//| Active signal TP hit tracking (locked once touched)                |
//+------------------------------------------------------------------+
bool     g_tpHit[3]     = {false, false, false};  // TP1, TP2, TP3
datetime g_tpHitTime[3] = {0, 0, 0};
int      g_tpTrackingSigIndex = -1;                // reset when signal changes
datetime g_tpTrackingSigTime  = 0;                 // signal identity (survives index reuse after fullRecalc)

void ResetTPTracking(int newSigIndex)
{
   g_tpTrackingSigIndex = newSigIndex;
   g_tpTrackingSigTime  = (newSigIndex >= 0 && newSigIndex < g_signalCount)
                          ? g_signals[newSigIndex].signalTime : 0;
   for(int i = 0; i < 3; i++) { g_tpHit[i] = false; g_tpHitTime[i] = 0; }
}

void UpdateTPHitStatus(int sigIdx)
{
   if(sigIdx < 0 || sigIdx >= g_signalCount) return;
   // [TP-HIT-FIX] After a fullRecalc the signal array is rebuilt from scratch —
   // a DIFFERENT signal can land at the same index, so comparing the index alone
   // kept stale g_tpHit flags from the old signal. Also verify signalTime: if
   // the signal at the tracked index isn't the same one we started tracking,
   // reset to avoid false "HIT" labels.
   if(sigIdx != g_tpTrackingSigIndex ||
      g_signals[sigIdx].signalTime != g_tpTrackingSigTime)
      ResetTPTracking(sigIdx);

   SignalData sig = g_signals[sigIdx];
   double curPrice = (sig.isBuySignal)
      ? MarketInfo(Symbol(), MODE_BID)
      : MarketInfo(Symbol(), MODE_ASK);

   if(sig.isBuySignal)
   {
      if(!g_tpHit[0] && curPrice >= sig.takeProfit1) { g_tpHit[0] = true; g_tpHitTime[0] = TimeCurrent(); }
      if(!g_tpHit[1] && curPrice >= sig.takeProfit2) { g_tpHit[1] = true; g_tpHitTime[1] = TimeCurrent(); }
      if(!g_tpHit[2] && curPrice >= sig.takeProfit3) { g_tpHit[2] = true; g_tpHitTime[2] = TimeCurrent(); }
   }
   else
   {
      if(!g_tpHit[0] && curPrice <= sig.takeProfit1) { g_tpHit[0] = true; g_tpHitTime[0] = TimeCurrent(); }
      if(!g_tpHit[1] && curPrice <= sig.takeProfit2) { g_tpHit[1] = true; g_tpHitTime[1] = TimeCurrent(); }
      if(!g_tpHit[2] && curPrice <= sig.takeProfit3) { g_tpHit[2] = true; g_tpHitTime[2] = TimeCurrent(); }
   }
}

//+------------------------------------------------------------------+
//| TF Auto-Config computed globals                                    |
//| Set by ApplyTFAutoConfig() in TFConfig.mqh.                       |
//| When InpAutoTFConfig=false these mirror the manual input values.  |
//+------------------------------------------------------------------+
double g_cfgSLRatio        = 2.0;
double g_cfgTPRatio        = 4.0;
double g_cfgTP2Mult        = 1.5;
double g_cfgTP3Mult        = 2.0;
int    g_cfgSLTPMethod     = 2;   // SLTP_HYBRID
int    g_cfgSLSwingLB      = 20;
double g_cfgMinScore       = 40.0;
int    g_cfgCooldownBars   = 5;
int    g_cfgMinMTFAgree    = 40;
double g_cfgRiskPct        = 1.0;
int    g_cfgZoneCount      = 3;
int    g_cfgPriceDistLB    = 50;
bool   g_cfgCaseEnabled[10];  // index 0-9 -> Case 0-9 (Case 9 = OB/OS crossover, raw)

//+------------------------------------------------------------------+
//| Sprint 6: Virtual Trade History globals                            |
//| Fixed-size circular buffer, avoids ArrayResize at tick rate.       |
//+------------------------------------------------------------------+
#define MAX_VIRTUAL_POS 200
VirtualPosition g_virtualPositions[MAX_VIRTUAL_POS];
int             g_vpCount     = 0;   // positions currently occupying slots
int             g_vpWriteHead = 0;   // circular overwrite pointer

#endif