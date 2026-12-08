//+------------------------------------------------------------------+
//|                                            ChartEvents.mqh         |
//|                         QuantEdge - Chart Event Handling         |
//+------------------------------------------------------------------+
#ifndef QE_CHARTEVENTS_MQH
#define QE_CHARTEVENTS_MQH

#include "../Core/Config.mqh"
#include "../Core/Globals.mqh"
#include "../Core/MathUtils.mqh"
#include "../Engine/SignalEngine.mqh"
#include "../Engine/MTFEngine.mqh"
#include "../Engine/ProbabilityEngine.mqh"
#include "PanelDrawing.mqh"
#include "LineDrawing.mqh"

//+------------------------------------------------------------------+
void HandleChartEvent(const int id, const long &lparam,
                      const double &dparam, const string &sparam)
{
   // Close button click (Manual Trading panel)
   if(id == CHARTEVENT_OBJECT_CLICK && InpDashboardMode == DASHBOARD_MANUAL)
   {
      if(StringFind(sparam, PREFIX_CLOSE) == 0)
      {
         int criteria = -1;
         string btnLabel = "";
         if(sparam == PREFIX_CLOSE+"Profit")    { criteria = 0; btnLabel = "all profitable"; }
         else if(sparam == PREFIX_CLOSE+"Loss")  { criteria = 1; btnLabel = "all losing"; }
         else if(sparam == PREFIX_CLOSE+"BuyP")  { criteria = 2; btnLabel = "Buy profitable"; }
         else if(sparam == PREFIX_CLOSE+"SellP") { criteria = 3; btnLabel = "Sell profitable"; }
         else if(sparam == PREFIX_CLOSE+"All")   { criteria = 4; btnLabel = "ALL"; }

         if(criteria >= 0)
         {
            // NOTE: MessageBox() is not usable from a custom indicator's
            // OnChartEvent on MQL5 (silently fails, short-circuiting the
            // command before it's sent) — fire the close command directly,
            // same as QuantEdge_EA_Template's own panel buttons.
            ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
            string gvName = "QE_CloseCmd_" + QEGVScope();
            GlobalVariableSet(gvName, (double)(criteria + 1));
            Print("[ManualPanel] Close command sent: criteria=", criteria, " (", btnLabel, ")");
         }
         return;
      }

      // Manual panel collapse toggle (click on header area).
      // [COLLAPSE-CLICK-FIX] "1_C"/"1_T"/"1_B" are only the small text glyphs
      // (collapse-button "[-]"/"[+]", title, and a "1_B" that no drawing code
      // actually creates) — clicking the much larger header/bar BACKGROUND
      // rectangle around them missed every check, which is most of the
      // visible clickable area. Added "0_TB" (the dedicated title-bar strip
      // drawn in expanded mode) unconditionally, and "0_BG" only while
      // collapsed — in that state "0_BG" IS the whole mini-bar (so the whole
      // bar should expand it), but in expanded mode "0_BG" spans the ENTIRE
      // panel body, and must NOT collapse the panel on every click inside it.
      if(sparam == PREFIX_PANEL+"1_C" || sparam == PREFIX_PANEL+"1_T"
         || sparam == PREFIX_PANEL+"1_B" || sparam == PREFIX_PANEL+"0_TB"
         || (g_manualPanelCollapsed && sparam == PREFIX_PANEL+"0_BG"))
      {
         // [DOUBLE-CLICK-FIX] "0_BG"/"0_TB"/"1_T" can overlap the same pixels
         // (the title text sits on top of the title-bar/background
         // rectangle), and MT4/5 can deliver a separate CHARTEVENT_OBJECT_CLICK
         // for EACH object under the cursor for a single physical click — so
         // toggling unconditionally here could fire twice in a row (once per
         // object), flipping g_manualPanelCollapsed back to where it started
         // and making the click appear to do nothing. Debounce: only the
         // first of a burst of near-simultaneous click events actually toggles.
         static uint s_lastToggleTick = 0;
         uint nowTick = GetTickCount();
         if(nowTick - s_lastToggleTick < 150) return;
         s_lastToggleTick = nowTick;

         g_manualPanelCollapsed = !g_manualPanelCollapsed;
         DrawDashboard(g_activeSignalIndex, true);
         return;
      }
   }

   // Arrow click
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(StringFind(sparam, PREFIX_ARROW) == 0)
      {
         int sigIdx = FindSignalByArrowName(sparam);
         if(sigIdx >= 0)
         {
            if(g_activeSignalIndex == sigIdx && g_userSelectedSignal)
            {
               DeleteObjectsByPrefix(PREFIX_PANEL);
               DeleteObjectsByPrefix(PREFIX_LINE);
               DeleteObjectsByPrefix(PREFIX_PROB);
               DeleteObjectsByPrefix(PREFIX_ZONE);
               g_activeSignalIndex = g_signalCount - 1;
               g_userSelectedSignal = false;
            }
            else
            {
               g_activeSignalIndex = sigIdx;
               g_userSelectedSignal = true;
               if(InpShowMTF) RefreshMTFData();
               if(InpShowProbability) CalculateProbability(sigIdx, BufferOrange, BufferBBUpper, BufferBBLower);
               DrawDashboard(sigIdx, true);
               DrawSLTPLines(sigIdx);
               if(InpShowProbability) DrawProbabilityLabels();
            }
         }
         return;
      }
   }

   // Panel drag
   if(id == CHARTEVENT_MOUSE_MOVE)
   {
      if(!InpShowPanel || g_activeSignalIndex < 0) return;
      int mouseX = (int)lparam;
      int mouseY = (int)dparam;
      int mouseFlags = (int)StringToInteger(sparam);
      bool leftDown = ((mouseFlags & 1) == 1);

      if(g_panelDragging)
      {
         if(leftDown)
         {
            int newX = mouseX - g_dragOffsetX;
            int newY = mouseY - g_dragOffsetY;
            if(newX < 0) newX = 0;
            if(newY < 0) newY = 0;
            if(newX != g_panelPosX || newY != g_panelPosY)
            {
               g_panelPosX = newX;
               g_panelPosY = newY;
               static uint s_lastDrag = 0;
               uint now = GetTickCount();
               if(now - s_lastDrag > 40)
               {
                  s_lastDrag = now;
                  DrawDashboard(g_activeSignalIndex, true);
               }
            }
         }         
         else
         {
            g_panelDragging = false;
            ChartSetInteger(0, CHART_MOUSE_SCROLL, true);
            SavePanelPosition();
            g_panelUserMoved = true;
            DrawDashboard(g_activeSignalIndex, true);
         }
      }
      else if(leftDown)
      {
         int titleH = InpPanelFontSize + 14;
         if(mouseX >= g_panelPosX && mouseX <= g_panelPosX + InpPanelWidth &&
            mouseY >= g_panelPosY && mouseY <= g_panelPosY + titleH)
         {
            g_panelDragging = true;
            g_dragOffsetX = mouseX - g_panelPosX;
            g_dragOffsetY = mouseY - g_panelPosY;
            ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
         }
      }
      if(!g_panelDragging && !leftDown)
         ChartSetInteger(0, CHART_MOUSE_SCROLL, true);
   }
}

#endif