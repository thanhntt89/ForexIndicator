# Graph Report - RSI_Advanced  (2026-12-09)

## Corpus Check
- 67 files · ~407,861 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 30 file(s) not represented in the graph (top: .set 20, (none) 3, .bak-1794622549 2)

## Summary
- 1484 nodes · 3479 edges · 70 communities (67 shown, 3 thin omitted)
- Extraction: 81% EXTRACTED · 19% INFERRED · 0% AMBIGUOUS · INFERRED: 655 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `bf937246`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- xgb_service.py
- document/generate_pdf.py
- sys
- model_registry.py
- signal_edge.py
- quantedge_xgboost_train.py
- backtest_analyzer.py
- zone_edge.py
- document/generate_html.py
- dukascopy_fxt.py
- qe_math_oracle.py
- QuantEdge_EA_Template.mq5
- QuantEdge_EA_Template.mq4
- SLTP.mqh
- SessionStatistics.mqh
- iTime
- XGBModel.mqh
- DrawInfoPanel
- SignalCases.mqh
- ExplainData
- ProbabilityData
- VirtualPosition
- SignalData
- XGBModelShadow.mqh
- WalkForward.mqh
- OnCalculate
- MathUtils.mqh
- EntryForecast
- QEScoreSignalAtIndex
- SignalOutcome
- Globals.mqh
- LineDrawing.mqh
- ENUM_INSTRUMENT_TYPE
- WalkForwardData
- VirtualPerfMetrics
- TradeRecommendation
- SpreadRegime
- EntryZone
- SignalScore
- MTFStatus
- SignalLogger.mqh
- SLTPOptResult
- export_model_binary
- argparse
- MarketStateData
- Normalize.mqh
- SessionStats
- json
- ENUM_REC_LEVEL
- ENUM_REC_LEVEL
- VirtualTradeTracker.mqh
- PanelDrawing.mqh
- RollingPerformance
- QE_Indicator_TestHarness.mq4
- IntermarketData
- US10YData
- string
- replay_live_win.py
- ADXAnalysis.mqh
- IntermarketAnalysis.mqh
- EconCalendar.mqh
- TradeSummary
- HandleChartEvent
- QuantEdge_RSI.mq4
- QuantEdge_RSI.mq5
- US10YAnalysis.mqh
- iVolume

## God Nodes (most connected - your core abstractions)
1. `OnCalculate()` - 80 edges
2. `OnCalculate()` - 78 edges
3. `DrawInfoPanel()` - 52 edges
4. `iTime()` - 40 edges
5. `SignalData` - 37 edges
6. `CalculateProbability()` - 37 edges
7. `ProbabilityData` - 35 edges
8. `ExplainData` - 35 edges
9. `iATR()` - 33 edges
10. `VirtualPosition` - 31 edges

## Surprising Connections (you probably didn't know these)
- `OnInit()` --calls--> `iATR()`  [INFERRED]
  Experts/QuantEdge_EA_Template.mq5 → Include/QuantEdge/Core/MQLCompat.mqh
- `OnInit()` --calls--> `iTime()`  [INFERRED]
  Experts/QuantEdge_EA_Template.mq5 → Include/QuantEdge/Core/MQLCompat.mqh
- `OnTick()` --calls--> `iBarShift()`  [INFERRED]
  Experts/QuantEdge_EA_Template.mq5 → Include/QuantEdge/Core/MQLCompat.mqh
- `OnTick()` --calls--> `iTime()`  [INFERRED]
  Experts/QuantEdge_EA_Template.mq5 → Include/QuantEdge/Core/MQLCompat.mqh
- `ReadSignalBuffer()` --calls--> `iBarShift()`  [INFERRED]
  Experts/QuantEdge_EA_Template.mq5 → Include/QuantEdge/Core/MQLCompat.mqh

## Import Cycles
- None detected.

## Communities (70 total, 3 thin omitted)

### Community 0 - "xgb_service.py"
Cohesion: 0.06
Nodes (22): acquire_lock(), archive_newly_trained(), assemble_multi_model(), create_icon_image(), get_data_dirs(), get_status_text(), headless_loop(), load_config() (+14 more)

### Community 1 - "document/generate_pdf.py"
Cohesion: 0.08
Nodes (28): B(), BL(), build_story(), G(), GR(), HR(), make_styles(), on_page() (+20 more)

### Community 2 - "sys"
Cohesion: 0.14
Nodes (16): build_trades(), classify_magic(), group_baskets(), main(), normalise(), parse_delimited(), parse_mt4_html(), parse_time() (+8 more)

### Community 3 - "model_registry.py"
Cohesion: 0.14
Nodes (15): all_keys(), archive_version(), assemble_role_binary(), get_champion(), get_shadow(), _key_dir(), list_versions(), _load_manifest() (+7 more)

### Community 4 - "signal_edge.py"
Cohesion: 0.11
Nodes (20): analyze(), auc(), calibration(), clustered(), dump(), fcell(), fwd_summary(), hlabel() (+12 more)

### Community 5 - "quantedge_xgboost_train.py"
Cohesion: 0.18
Nodes (11): engineer_features(), export_single_model(), inventory_signals(), load_and_merge(), load_csvs(), main(), save_calibration_plot(), train_and_validate() (+3 more)

### Community 6 - "backtest_analyzer.py"
Cohesion: 0.17
Nodes (11): compute_summary(), fig_to_base64(), find_csvs(), generate_html_report(), main(), plot_drawdown(), plot_entry_type_comparison(), plot_equity_curve() (+3 more)

### Community 7 - "zone_edge.py"
Cohesion: 0.14
Nodes (8): Bucket, find(), _fmt(), fnum(), load_csv(), main(), print_table(), zone_of()

### Community 8 - "document/generate_html.py"
Cohesion: 0.18
Nodes (10): build(), case_card(), step(), table(), tr(), build(), case_card(), step() (+2 more)

### Community 10 - "dukascopy_fxt.py"
Cohesion: 0.14
Nodes (9): Bar, bar_ts(), bi5_path(), decode_bi5(), download_hour(), main(), flush_bar(), make_fxt_header() (+1 more)

### Community 11 - "qe_math_oracle.py"
Cohesion: 0.19
Nodes (11): check_config_abi(), compare_prefix_csv(), guess_eu_eet_offset(), guess_us_nyclose_offset(), main(), test_bootstrap_fpr(), test_dst_vs_iana(), test_lattice_vs_mc() (+3 more)

### Community 12 - "QuantEdge_EA_Template.mq5"
Cohesion: 0.05
Nodes (90): AutoFixMissingTP(), CloseEntireBasket(), CloseNegDCABasket(), EnsurePositionTP(), ActivateRecoveryMode(), ApplyDCABackstopSL(), ApplyRecoveryMultiplier(), BasketLossCapMoney() (+82 more)

### Community 13 - "QuantEdge_EA_Template.mq4"
Cohesion: 0.06
Nodes (89): CanIncreaseBasket(), ActivateRecoveryMode(), ApplyDCABackstopSL(), ApplyRecoveryMultiplier(), BasketLossCapMoney(), CalculateBasketAvgEntry(), CalculateBasketPnL(), CalculateLotFromRisk() (+81 more)

### Community 14 - "SLTP.mqh"
Cohesion: 0.13
Nodes (34): GetMinSLDistance(), GetActiveCaseEnabled(), GetActiveCooldownBars(), GetActiveSLRatio(), GetActiveSLSwingLB(), GetActiveTP2Mult(), GetActiveTP3Mult(), GetActiveTPRatio() (+26 more)

### Community 15 - "SessionStatistics.mqh"
Cohesion: 0.06
Nodes (65): LoadXGBModels(), ReadFixedString(), LoadXGBShadowModel(), GetBrokerGMTOffset(), GetHistoricalBrokerGMTOffset(), GetSessionQualityNormalized(), GetUTCDatetime(), GetUTCHour() (+57 more)

### Community 16 - "iTime"
Cohesion: 0.15
Nodes (25): MeasureEdgeFromHistory(), CheckPendingOutcomes(), DeleteObjectsByPrefix(), GetCachedIndicatorHandle(), HandleCacheEntry, handle, key, iBars() (+17 more)

### Community 17 - "XGBModel.mqh"
Cohesion: 0.10
Nodes (20): EvalTree(), XGBFindModel(), XGBModelMeta, nFeatures, oosAuc, oosBrier, period, symbol (+12 more)

### Community 18 - "DrawInfoPanel"
Cohesion: 0.13
Nodes (13): GetIntermarketColor(), GetIntermarketDisplayText(), FormatPL(), GetCleanSymbolName(), PriceToNormalizedPips(), PriceToRMultiple(), GetUS10YColor(), GetUS10YDisplayText() (+5 more)

### Community 19 - "SignalCases.mqh"
Cohesion: 0.10
Nodes (32): GetNormalizedAngleThreshold(), SignalResult, angleStrength, caseNumber, confidence, indicatorValue, isBuy, RSI_Calculate() (+24 more)

### Community 20 - "ExplainData"
Cohesion: 0.06
Nodes (35): ExplainData, baseEdge, brierShrink, confirmHit, edgeADX, edgeAngle, edgeInter, edgeMktSt (+27 more)

### Community 21 - "ProbabilityData"
Cohesion: 0.06
Nodes (35): ProbabilityData, avgBarsToSL, avgBarsToTP1, bayesianWeight, countT3, decayedProbSL, decayedProbTP1, elapsedBars (+27 more)

### Community 22 - "VirtualPosition"
Cohesion: 0.07
Nodes (26): VirtualPosition, activationBar, activationTime, closePrice, entryPrice, entryType, finalOutcome, historyDrawn (+18 more)

### Community 23 - "SignalData"
Cohesion: 0.07
Nodes (28): SignalData, angleStrength, atrValue, barIndex, caseNumber, edgeCachedOutcome, entryPrice, forecast (+20 more)

### Community 24 - "XGBModelShadow.mqh"
Cohesion: 0.10
Nodes (20): EvalShadowTree(), XGBFindShadowModel(), XGBPredictShadow(), XGBShadowModelMeta, nFeatures, oosAuc, oosBrier, period (+12 more)

### Community 25 - "WalkForward.mqh"
Cohesion: 0.16
Nodes (15): CalculateInformationCoefficient(), CalculateKellyFraction(), CalculatePermutationPValue(), CalculateRollingWalkForward(), CalculateWalkForwardMetrics(), CheckRegimeStability(), GetRegimeColor(), GetRollingPerfColor() (+7 more)

### Community 26 - "OnCalculate"
Cohesion: 0.14
Nodes (29): CheckXGBReload(), CheckXGBShadowReload(), GetNormalizedSLLookback(), GetNormalizedSpreadBuffer(), StoreSignal(), GetMaxForwardBarsForTimeframe(), iATR(), InvalidatePriceCache() (+21 more)

### Community 27 - "MathUtils.mqh"
Cohesion: 0.21
Nodes (9): CalculateSMA(), CalculateStdDev(), DeleteObjectsByPrefix(), GetConfidenceText(), GetEffectiveProbMaxBars(), GetMaxLookbackForTimeframe(), GetMinSamplesForTimeframe(), GetTimeframeString() (+1 more)

### Community 28 - "EntryForecast"
Cohesion: 0.12
Nodes (16): EntryForecast, ProbDecayedTP1, ProbExpiresMin, ProbSamples, ProbSL, ProbSurvivalRatio, ProbTP1, ProbTP2 (+8 more)

### Community 29 - "QEScoreSignalAtIndex"
Cohesion: 0.15
Nodes (17): CombineXGBWithBayesian(), UpdateXGBBrierMetrics(), UpdateXGBShadowBrierMetrics(), XGBGetPrediction(), XGBGetShadowPrediction(), XGBIsReady(), XGBModeLabel(), GetMACDConfidenceModifier() (+9 more)

### Community 30 - "SignalOutcome"
Cohesion: 0.13
Nodes (14): SignalOutcome, caseNumber, entryPrice, isBuy, loggedToFile, mae, mfe, outcome (+6 more)

### Community 31 - "Globals.mqh"
Cohesion: 0.06
Nodes (45): CalculateAngleStrength(), GetAdaptiveAngleThreshold(), GetSessionQuality(), GetATRState(), GetBBWidthPercentile(), GetVolatilityConfirmation(), ENUM_DASHBOARD_MODE, DASHBOARD_FULL (+37 more)

### Community 32 - "LineDrawing.mqh"
Cohesion: 0.30
Nodes (10): GetTimeFromBarPlusPixels(), CreateHistoryLine(), CreateHorizontalLine(), CreatePriceTag(), CreateProbLabel(), DrawSLTPLines(), DrawZoneLines(), GetCachedATROffset() (+2 more)

### Community 33 - "ENUM_INSTRUMENT_TYPE"
Cohesion: 0.18
Nodes (12): DetectInstrumentType(), _DetectInstrumentTypeImpl(), ENUM_INSTRUMENT_TYPE, INST_CRYPTO, INST_FOREX_CROSS, INST_FOREX_MAJOR, INST_GOLD, INST_INDEX (+4 more)

### Community 34 - "WalkForwardData"
Cohesion: 0.14
Nodes (14): WalkForwardData, icSamples, infoCoeff, isRobust, isSamples, isWinRate, kellyFraction, medianRatio (+6 more)

### Community 35 - "VirtualPerfMetrics"
Cohesion: 0.15
Nodes (13): VirtualPerfMetrics, avgRR, evPerTradeR, losses, marketWinRate, maxDrawdownPct, profitFactor, pullbackWinRate (+5 more)

### Community 36 - "TradeRecommendation"
Cohesion: 0.12
Nodes (16): ENUM_RECOMMENDATION, REC_AVOID, REC_CAUTION_ENTRY, REC_COUNTER_TREND, REC_ENTRY, REC_STRONG_ENTRY, REC_WAIT, TradeRecommendation (+8 more)

### Community 37 - "SpreadRegime"
Cohesion: 0.33
Nodes (6): SpreadRegime, avgSpread, currentSpread, isExtreme, isSpike, spreadRatio

### Community 38 - "EntryZone"
Cohesion: 0.17
Nodes (12): EntryZone, expectedValue, isRecommended, isValid, price, probReach, probTP1, riskShare (+4 more)

### Community 39 - "SignalScore"
Cohesion: 0.17
Nodes (11): SignalScore, adxScore, mtfScore, quality, qualityColor, rsiScore, sessionScore, srScore (+3 more)

### Community 40 - "MTFStatus"
Cohesion: 0.17
Nodes (12): MTFStatus, bbLower, bbUpper, greenValue, lastSignalCase, lastSignalIsBuy, orangeValue, redValue (+4 more)

### Community 41 - "SignalLogger.mqh"
Cohesion: 0.21
Nodes (26): QEIsPrimaryWriter(), AppendVirtualTradeLog(), FlushLogQueues(), FlushPendingCSVLogs(), InitVirtualCSV(), LoggerInit(), LogOutcomePending(), LogOutcomeResolved() (+18 more)

### Community 42 - "SLTPOptResult"
Cohesion: 0.18
Nodes (11): SLTPOptResult, evImprovement, gridCalls, initialEV, kellyFraction, optEV, optProbTP, optRR (+3 more)

### Community 43 - "export_model_binary"
Cohesion: 0.20
Nodes (7): build_tree_nodes(), dfs(), export_model_binary(), resolve_feature(), serialize_model_block(), tree_to_mql(), recurse()

### Community 44 - "argparse"
Cohesion: 0.39
Nodes (5): cap_neg(), group_baskets(), main(), pnl_at(), stats()

### Community 45 - "MarketStateData"
Cohesion: 0.13
Nodes (15): BrierMetrics, brierScore, calibrationGap, isReliable, samples, ENUM_MARKET_STATE, STATE_MEAN_REVERT, STATE_TRANSITION (+7 more)

### Community 46 - "Normalize.mqh"
Cohesion: 0.24
Nodes (12): CalculateGamblersRuin(), CalculateRealMarketProbTP(), CombineTheoreticalHistorical(), GetFatTailPenalty(), GetSpreadDrag(), GetVolClusterPenalty(), ApplyTimeDecay(), CalculateProbability() (+4 more)

### Community 47 - "SessionStats"
Cohesion: 0.22
Nodes (9): SessionStats, losses, lossesPerCase, totalPerCase, totalPerSession, winRate, winRatePerCase, wins (+1 more)

### Community 48 - "json"
Cohesion: 0.25
Nodes (5): base_margin(), build_tree_args(), export_multi_model(), gen_model_block(), save_shap_report()

### Community 49 - "ENUM_REC_LEVEL"
Cohesion: 0.25
Nodes (8): ENUM_REC_LEVEL, REC_ANY, REC_AVOID, REC_CAUTION_ENTRY, REC_COUNTER_TREND, REC_ENTRY, REC_STRONG_ENTRY, REC_WAIT

### Community 50 - "ENUM_REC_LEVEL"
Cohesion: 0.25
Nodes (8): ENUM_REC_LEVEL, REC_ANY, REC_AVOID, REC_CAUTION_ENTRY, REC_COUNTER_TREND, REC_ENTRY, REC_STRONG_ENTRY, REC_WAIT

### Community 51 - "VirtualTradeTracker.mqh"
Cohesion: 0.26
Nodes (9): OnNewSignal(), UpdateVirtualPositions_Tick(), VP_AddPosition(), VP_CheckActivation(), VP_CheckSLTP(), VP_CloseAllBySignal(), VP_GetOutcomeColor(), VP_HitTP() (+1 more)

### Community 52 - "PanelDrawing.mqh"
Cohesion: 0.33
Nodes (13): ApplyFrozenForecastToRec(), CalculateTradeSummary(), CalculateVirtualPerf(), CreateCloseButton(), CreateRectangleLabel(), CreateTextLabel(), DrawAttributionBar(), DrawConfidenceMeter() (+5 more)

### Community 53 - "RollingPerformance"
Cohesion: 0.29
Nodes (7): RollingPerformance, allTimeWR, isDecreasing, last10WR, last20WR, last50WR, totalTracked

### Community 54 - "QE_Indicator_TestHarness.mq4"
Cohesion: 0.47
Nodes (3): IsValidPrice(), OnTick(), ReadIndBuf()

### Community 55 - "IntermarketData"
Cohesion: 0.33
Nodes (6): IntermarketData, correlationScore, dxyPrice, dxyTrend, isAvailable, sourceSymbol

### Community 56 - "US10YData"
Cohesion: 0.33
Nodes (6): US10YData, correlationScore, isAvailable, price, sourceSymbol, trend

### Community 57 - "string"
Cohesion: 0.20
Nodes (9): ENUM_VOL_REGIME, VOL_EVENT, VOL_NORMAL, VOL_QUIET, VOL_TRENDING, VolRegimeData, atrRatio, label (+1 more)

### Community 58 - "replay_live_win.py"
Cohesion: 0.12
Nodes (26): Bar, compute_calibration_buckets(), evaluate_bar_h_with_live_ticks(), evaluate_bars_and_signals(), evaluate_dataset(), evaluate_signal_path_ohlc(), first_passage_prob(), _fmt_ci() (+18 more)

### Community 59 - "ADXAnalysis.mqh"
Cohesion: 0.29
Nodes (11): GetADXDisplayColor(), GetADXDisplayText(), GetADXEdgeAdjustment(), GetADXScore(), GetADXValue(), GetEfficiencyRatio(), GetRSquared(), IsADXGatePassed() (+3 more)

### Community 60 - "IntermarketAnalysis.mqh"
Cohesion: 0.48
Nodes (6): CalculateIntermarketTrend(), DetectIntermarketSymbol(), GetIntermarketEdgeAdjustment(), GetIntermarketScore(), IsEURUSDProxy(), RefreshIntermarketData()

### Community 61 - "EconCalendar.mqh"
Cohesion: 0.39
Nodes (5): GetEconCalendarDisplayColor(), GetEconCalendarDisplayText(), IsEconGatePassed(), IsInEconBlackout(), PublishEconBlackoutState()

### Community 62 - "TradeSummary"
Cohesion: 0.40
Nodes (5): TradeSummary, avgEV, losses, winRate, wins

### Community 63 - "HandleChartEvent"
Cohesion: 0.33
Nodes (5): GetTradeRecommendation(), HandleChartEvent(), DrawProbabilityLabels(), DrawDashboard(), CalculateMTFAgreement()

### Community 64 - "QuantEdge_RSI.mq4"
Cohesion: 0.17
Nodes (10): RSI_GetCaseName(), RSI_GetSourceName(), SignalDetector_Calculate(), SignalDetector_GetCaseName(), SignalDetector_GetSourceName(), OnChartEvent(), PublishSignalToGV(), QEBarSpreadPrice() (+2 more)

### Community 65 - "QuantEdge_RSI.mq5"
Cohesion: 0.33
Nodes (5): UpdateBrierMetrics(), OnChartEvent(), PublishSignalToGV(), QEScoreSignalAtIndex(), _QESetTempGV()

### Community 66 - "US10YAnalysis.mqh"
Cohesion: 0.53
Nodes (5): CalculateUS10YTrend(), DetectUS10YSymbol(), GetUS10YEdgeAdjustment(), GetUS10YScore(), RefreshUS10YData()

### Community 67 - "iVolume"
Cohesion: 0.53
Nodes (5): GetVolumeConfirmation(), GetVolumeRatio(), GetVolumeTrend(), iVolume(), AnalyzePriceDistribution()

## Knowledge Gaps
- **363 isolated node(s):** `TP_DEFAULT`, `TP_DYNAMIC`, `TP_USE_TP2`, `TP_USE_TP3`, `TP_DEFAULT` (+358 more)
  These have ≤1 connection - possible missing edges. (Counts symbols only; 524 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **3 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `OnCalculate()` connect `OnCalculate` to `QuantEdge_EA_Template.mq5`, `SLTP.mqh`, `SessionStatistics.mqh`, `iTime`, `WalkForward.mqh`, `MathUtils.mqh`, `QEScoreSignalAtIndex`, `Globals.mqh`, `LineDrawing.mqh`, `SignalLogger.mqh`, `Normalize.mqh`, `VirtualTradeTracker.mqh`, `PanelDrawing.mqh`, `ADXAnalysis.mqh`, `IntermarketAnalysis.mqh`, `EconCalendar.mqh`, `HandleChartEvent`, `QuantEdge_RSI.mq4`, `QuantEdge_RSI.mq5`, `US10YAnalysis.mqh`?**
  _High betweenness centrality (0.040) - this node is a cross-community bridge._
- **Are the 75 inferred relationships involving `OnCalculate()` (e.g. with `UpdateXGBBrierMetrics()` and `UpdateXGBShadowBrierMetrics()`) actually correct?**
  _`OnCalculate()` has 75 INFERRED edges - model-reasoned connections that need verification._
- **What connects `TP_DEFAULT`, `TP_DYNAMIC`, `TP_USE_TP2` to the rest of the system?**
  _363 weakly-connected nodes found - possible missing edges._
- **Should `xgb_service.py` be split into smaller, more focused modules?**
  _Cohesion score 0.06397306397306397 - nodes in this community are weakly interconnected._
- **Why does `OnCalculate()` connect `OnCalculate` to `QuantEdge_EA_Template.mq5`, `SLTP.mqh`, `SessionStatistics.mqh`, `iTime`, `WalkForward.mqh`, `MathUtils.mqh`, `QEScoreSignalAtIndex`, `Globals.mqh`, `LineDrawing.mqh`, `SignalLogger.mqh`, `Normalize.mqh`, `VirtualTradeTracker.mqh`, `PanelDrawing.mqh`, `ADXAnalysis.mqh`, `IntermarketAnalysis.mqh`, `EconCalendar.mqh`, `HandleChartEvent`, `QuantEdge_RSI.mq4`, `QuantEdge_RSI.mq5`, `US10YAnalysis.mqh`?**
  _High betweenness centrality (0.039) - this node is a cross-community bridge._
- **Are the 73 inferred relationships involving `OnCalculate()` (e.g. with `UpdateXGBBrierMetrics()` and `UpdateXGBShadowBrierMetrics()`) actually correct?**
  _`OnCalculate()` has 73 INFERRED edges - model-reasoned connections that need verification._
- **Should `document/generate_pdf.py` be split into smaller, more focused modules?**
  _Cohesion score 0.07751937984496124 - nodes in this community are weakly interconnected._