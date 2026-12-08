#ifndef QE_GVSCOPE_MQH
#define QE_GVSCOPE_MQH
string QEGVScope()
{
   return(Symbol() + "_" + IntegerToString(PeriodSeconds(PERIOD_CURRENT)/60));
}

// Primary-writer lease so Chart indicator (!eaMode) owns .bin/CSV/Gate 8-9 GVs,
// while headless EA iCustom (eaMode==true) operates read-only unless no Chart
// indicator has refreshed its heartbeat within 20 minutes (1200s).
bool QEIsPrimaryWriter(bool eaMode)
{
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION))
      return(true);
   string ownerKey = "QE_BinOwner_" + QEGVScope();
   double nowTs = (double)TimeCurrent();
   if(!eaMode)
   {
      if(!GlobalVariableCheck(ownerKey)) GlobalVariableTemp(ownerKey);
      GlobalVariableSet(ownerKey, nowTs);
      return(true);
   }
   if(!GlobalVariableCheck(ownerKey)) return(true);
   double lastBeat = GlobalVariableGet(ownerKey);
   return((nowTs - lastBeat) > 1200.0);
}
#endif
