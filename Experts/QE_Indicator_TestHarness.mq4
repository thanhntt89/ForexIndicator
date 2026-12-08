//+------------------------------------------------------------------+
//|                                     QE_Indicator_TestHarness.mq4 |
//|     QuantEdge_RSI Automated 26-Buffer Dumper & Prefix Harness    |
//|     Pure read-only iCustom verifier (no trading / no EA logic)   |
//+------------------------------------------------------------------+
#property strict

input string InpIndicatorName = "QuantEdge_RSI";
input string InpDumpTag       = "run";
input int    InpMaxDumpBars   = 5000;
// 8 core ABI inputs matching Config.mqh lines 73-80
input int    InpRSIPeriod     = 14;
input int    InpFastMAPeriod  = 2;
input int    InpSignalMAPeriod= 7;
input int    InpBBPeriod      = 34;
input double InpBBDeviation   = 1.6185;
input ENUM_APPLIED_PRICE InpPrice = PRICE_CLOSE;

int      g_fh = INVALID_HANDLE;
datetime g_lastClosedBar = 0;
int      g_dumpedBars = 0;
int      g_shift0Violations = 0;
int      g_tp3OrderViolations = 0;

bool IsValidPrice(double v)
{
   return(v > 0.0 && v < (double)INT_MAX && MathIsValidNumber(v));
}

double ReadIndBuf(int bufIdx, int shift)
{
   return(iCustom(Symbol(), Period(), InpIndicatorName,
                  "=== Core ===",
                  InpRSIPeriod, InpFastMAPeriod, InpSignalMAPeriod,
                  InpBBPeriod, InpBBDeviation, InpPrice, true,
                  bufIdx, shift));
}

int OnInit()
{
   string fn = "QE_Harness_" + Symbol() + "_" + IntegerToString(Period()) + "_" + InpDumpTag + ".csv";
   g_fh = FileOpen(fn, FILE_WRITE | FILE_CSV | FILE_COMMON | FILE_ANSI, ',');
   if(g_fh == INVALID_HANDLE)
   {
      Print("[QE-HARNESS] Failed to open CSV: ", fn, " err=", GetLastError());
      return(INIT_FAILED);
   }
   FileWrite(g_fh,
             "BAR_TIME", "BUY_CASE", "SELL_CASE",
             "ENTRY", "SL", "TP1", "TP2", "TP3",
             "PROB_TP1", "PROB_TP2", "PROB_TP3", "PROB_SL", "PROB_SAMPLES",
             "DECAYED_TP1", "SURVIVAL", "EXPIRES_MIN",
             "XGB_PROB", "XGB_ACTIVE",
             "REC_LEVEL", "REC_CONF", "REC_EV", "REC_RISK");
   g_lastClosedBar = 0;
   g_dumpedBars = 0;
   g_shift0Violations = 0;
   g_tp3OrderViolations = 0;
   return(INIT_SUCCEEDED);
}

void OnTick()
{
   // 1. Non-repaint check on shift=0 (forming bar must NEVER emit signal buffers)
   double b0 = ReadIndBuf(5, 0);
   double s0 = ReadIndBuf(6, 0);
   if((b0 != EMPTY_VALUE && b0 > 0.0 && b0 < (double)INT_MAX) ||
      (s0 != EMPTY_VALUE && s0 > 0.0 && s0 < (double)INT_MAX))
   {
      g_shift0Violations++;
   }

   datetime t1 = iTime(Symbol(), Period(), 1);
   if(t1 <= 0 || t1 == g_lastClosedBar) return;
   g_lastClosedBar = t1;
   if(g_dumpedBars >= InpMaxDumpBars) return;

   double buyCase  = ReadIndBuf(5,  1);
   double sellCase = ReadIndBuf(6,  1);
   double entry    = ReadIndBuf(7,  1);
   double sl       = ReadIndBuf(8,  1);
   double tp1      = ReadIndBuf(9,  1);
   double tp2      = ReadIndBuf(10, 1);
   double tp3      = ReadIndBuf(25, 1);

   bool hasBuy  = (buyCase  != EMPTY_VALUE && buyCase  > 0.0 && buyCase  < (double)INT_MAX);
   bool hasSell = (sellCase != EMPTY_VALUE && sellCase > 0.0 && sellCase < (double)INT_MAX);

   if(hasBuy)
   {
      if(!IsValidPrice(tp3) || !(tp3 > tp2 && tp2 > tp1 && tp1 > entry && entry > sl))
         g_tp3OrderViolations++;
   }
   else if(hasSell)
   {
      if(!IsValidPrice(tp3) || !(tp3 < tp2 && tp2 < tp1 && tp1 < entry && entry < sl))
         g_tp3OrderViolations++;
   }
   else
   {
      if(tp3 != EMPTY_VALUE) g_tp3OrderViolations++;
   }

   if(hasBuy || hasSell)
   {
      FileWrite(g_fh,
                TimeToString(t1, TIME_DATE | TIME_MINUTES),
                hasBuy ? DoubleToString(buyCase, 0) : "",
                hasSell ? DoubleToString(sellCase, 0) : "",
                DoubleToString(entry, Digits),
                DoubleToString(sl, Digits),
                DoubleToString(tp1, Digits),
                DoubleToString(tp2, Digits),
                DoubleToString(tp3, Digits),
                DoubleToString(ReadIndBuf(11, 1), 6),
                DoubleToString(ReadIndBuf(12, 1), 6),
                DoubleToString(ReadIndBuf(13, 1), 6),
                DoubleToString(ReadIndBuf(14, 1), 6),
                DoubleToString(ReadIndBuf(15, 1), 2),
                DoubleToString(ReadIndBuf(16, 1), 6),
                DoubleToString(ReadIndBuf(17, 1), 6),
                DoubleToString(ReadIndBuf(18, 1), 2),
                DoubleToString(ReadIndBuf(19, 1), 6),
                DoubleToString(ReadIndBuf(20, 1), 0),
                DoubleToString(ReadIndBuf(21, 1), 0),
                DoubleToString(ReadIndBuf(22, 1), 4),
                DoubleToString(ReadIndBuf(23, 1), 6),
                DoubleToString(ReadIndBuf(24, 1), 4));
   }
   g_dumpedBars++;
}

void OnDeinit(const int reason)
{
   if(g_fh != INVALID_HANDLE) FileClose(g_fh);
   Print("[QE-HARNESS] Done. bars=", g_dumpedBars,
         " shift0Violations=", g_shift0Violations,
         " tp3OrderViolations=", g_tp3OrderViolations);
}
//+------------------------------------------------------------------+
