# QuantEdge EA & Indicator Contract — Lịch sử thay đổi

File này ghi nhận các bản sửa đổi của `QuantEdge_EA_Template` (MT4 + MT5) và hợp đồng đồng bộ Indicator ↔ EA.

---

## Indicator Build `2026-12-09.2-panel-conf-sync` (2026-12-09)

- **Nguyên nhân đã phát hiện:** `LineDrawing.mqh` khóa nhãn `SL`/`EN`/`TP1` theo `sig.forecast.RecConfidence` lúc vào kèo (`Conf:16`), trong khi `PanelDrawing.mqh` (`DrawInfoPanel` / `DrawManualPanel`) vẫn tính lại `GetTradeRecommendation()` theo `g_currentProb` đã suy giảm theo thời gian và trạng thái live (`5/100`), gây lệch ngay trên cùng 1 chart.
- **Thay đổi:**
  - `Include/QuantEdge/Display/PanelDrawing.mqh`: thêm `ApplyFrozenForecastToRec()`, đồng bộ `rec.confidence`, `rec.ev`, `rec.level`, `rec.label`, `rec.reason` và dòng `EZ_R2` của Dashboard + Manual Panel với `sig.forecast` khi `sig.forecast.valid == true`.
  - `QuantEdge_RSI.mq4` & `QuantEdge_RSI.mq5`: dùng chung `ApplyFrozenForecastToRec()` cho `suppressDisplay` và nâng `IND_BUILD_TAG` lên `"2026-12-09.2-panel-conf-sync"`.

---

## Indicator Build `2026-12-09.1-evscore-smooth` (2026-12-09)

- `Include/QuantEdge/Analysis/Normalize.mqh`: đổi hằng số bão hòa `evScore` từ `0.06` → `0.15` (`55 * ev / (ev + 0.15)`) để giảm nhạy quá mức quanh vùng hòa vốn (`EV = 0..+0.03R`) giữa các sàn khác spread; nâng `IND_BUILD_TAG` lên `"2026-12-09.1-evscore-smooth"`.

---

## Indicator Build `2026-12-08.2-sltp-gmt-fix` (2026-12-08)

### Khắc phục lệch SL/TP lịch sử & múi giờ giữa 2 sàn (`ThinkMarkets-Demo` vs `Exness-Trial9`)
- **Nguyên nhân đã phát hiện:**
  1. `OptimizeSLTP_EV()` trong `SLTPOptimizer.mqh` cho phép `structSLDist` mở rộng theo swing/volume pivot mà không khóa trần, đẩy SL/TP một số tín hiệu cũ lên `$68–$108` (`5x–9x ATR`) và đảo ngược kết quả mô phỏng lịch sử giữa 2 sàn (`43/86` tín hiệu lệch).
  2. `GetMinSLDistance()` và `GetNormalizedSpreadBuffer()` trong `Normalize.mqh` đọc `iATR(..., 1)` của nến hiện tại thay vì ATR của chính cây nến tín hiệu (look-ahead bias).
  3. `GetBrokerGMTOffset()` dùng chia nguyên cắt cụt `offsetSeconds / 3600` (`7198s / 3600 = 1`), khiến broker GMT+2 hiển thị sai thành `GMT+1` khi tick trễ 1–2s.
- **Thay đổi:**
  - `Include/QuantEdge/Engine/SLTPOptimizer.mqh`: khóa trần `structSLDist` theo `maxStructSL = MathMin(slMax, MathMax(slSearchHi, atrVal * GetActiveSLRatio() * 1.5))`.
  - `Include/QuantEdge/Analysis/Normalize.mqh`, `Include/QuantEdge/Engine/SLTP.mqh`, `QuantEdge_RSI.mq4`, `QuantEdge_RSI.mq5`: truyền `barATR` của chính cây nến tín hiệu vào `GetNormalizedSpreadBuffer(barATR)` và `GetMinSLDistance(barATR)`; đổi `GetBrokerGMTOffset()` sang `MathRound(offsetSeconds / 3600.0)`; nâng `IND_BUILD_TAG` lên `"2026-12-08.2-sltp-gmt-fix"`.
  - `Include/QuantEdge/Analysis/SessionStatistics.mqh`: nâng `SIG_BINARY_MAGIC` lên `0x52534905` để tự động xóa và rebuild lại các file `.bin` cũ có record SL `$68–$108`.

---

## Build `2026-12-08.4-brier-seq-sync` (2026-12-08)

### Khắc phục triệt để lệch `Conf=30, Prob=46.10%` vs `Conf=41, Prob=48.10%` khi reload & retry
- **Nguyên nhân đã phát hiện từ `QuantEdge_SIG_XAUUSD_M30.bin` (`22:21:30`):**
  1. EA `OnDeinit()` xóa `QE_BrierMinN_` / `QE_BrierFloor_` ở mọi `reason` (kể cả khi reload/recompile/đổi khung), khiến Indicator khởi động sau đó rơi về mặc định `BrierMinSamples=20, FloorShrink=0.5` và làm co `48.1% -> 46.1%`, `Conf=41 -> 30`.
  2. Watcher `brierGVChanged` của Indicator bỏ qua lượt `fullRecalc` nên nuốt mất chuyển trạng thái `20 -> 0` khi EA vừa ghi `QE_BrierMinN_=0`.
  3. `CleanupSignalGV()` của Indicator xóa luôn `QE_SigSeq_` (reset về `2`), trong khi retry của EA chỉ cập nhật khi `curSeq > g_sigGVSeq` (`2 > 2` bị bỏ qua).
  4. Gate 3 trong `TryExecuteSignal()` vẫn gọi `ReadSignalBuffer(BUF_PROB_SURVIVAL)` thay vì `ReadSignalSurvival()`, `s_lastGateKey` bỏ qua biến động `Conf`/`RecLevel`, và `g_sigEV = MathMin(g_sigEV, evFillNow)` tự khóa giảm một chiều khi không có `g_sigBaseEV`.
- **Thay đổi:**
  - `QuantEdge_RSI.mq4` & `QuantEdge_RSI.mq5`:
    - Ghi nhận `s_lastBrierMinN` / `s_lastBrierFloor` ngay cả trên lượt `fullRecalc` và tách `g_signalCount > 0` vào nhánh rescore để không bỏ lỡ thay đổi Brier GV.
    - `CleanupSignalGV()` giữ nguyên `QE_SigSeq_` tăng đơn điệu qua các lần reload (chỉ nhả khóa lẻ nếu đang bị kẹt), vẫn xóa `QE_SigValid_` và các GV payload.
  - `QuantEdge_EA_Template.mq4` & `QuantEdge_EA_Template.mq5`:
    - Nâng `EA_BUILD_TAG` lên `"2026-12-08.4-brier-seq-sync"`, thêm `g_sigGVPubTime` và `g_sigBaseEV`.
    - Chỉ xóa `QE_BrierMinN_` / `QE_BrierFloor_` trong `OnDeinit()` khi `reason == REASON_REMOVE || reason == REASON_CHARTCLOSE`.
    - Retry resync kiểm tra `curSeq != g_sigGVSeq || curPub != g_sigGVPubTime`, cập nhật `g_sigBaseEV`, log `[QuantEdge EA] GV resynced from chart`, và tính `g_sigEV = MathMin(baseEV, evFillNow)` thay vì khóa giảm vĩnh viễn.
    - Gate 3 dùng `ReadSignalSurvival()` đồng nhất với Gate 14; `s_lastGateKey` theo dõi cả `RecLevel` và `Conf`.

---

## Build `2026-12-08.3-live-gv-sync` (2026-12-08)

### Đồng bộ live GV `Conf`, `Edge%` & Brier override giữa Indicator chart và EA
- **Nguyên nhân đã phát hiện (`XAUUSD, M30`):** Indicator trên chart phát GV cũ (`Conf=9, Edge=100%`) trước khi EA gắn lên chart ghi `QE_BrierMinN_=0`; khi EA gắn vào thì đọc snapshot GV cũ, sau đó dù Indicator tính lại (`Conf=41, Edge=81%`) thì:
  1. Nhánh Indicator không theo dõi thay đổi của `QE_BrierMinN_` / `QE_BrierFloor_` để tự rescore + phát lại `QE_SigSeq_`.
  2. Nhánh Display của Indicator không cập nhật `QE_SigSurvival_` / `QE_SigDecayedTP1_` ra GV khi `Edge` decay.
  3. Nhánh Retry của EA không theo dõi `QE_SigSeq_` mới hơn từ Chart Indicator và đọc `BUF_PROB_SURVIVAL` từ instance `iCustom` riêng thay vì `QE_SigSurvival_` sống trên chart.
- **Thay đổi:**
  - `QuantEdge_RSI.mq4` & `QuantEdge_RSI.mq5`:
    - Tự động gọi `QEScoreSignalAtIndex(...)` và ép redraw chart ngay khi phát hiện `QE_BrierMinN_` hoặc `QE_BrierFloor_` thay đổi.
    - Cập nhật liên tục `QE_SigDecayedTP1_` và `QE_SigSurvival_` theo từng nhịp vẽ Display cho tín hiệu mới nhất.
  - `QuantEdge_EA_Template.mq4` & `QuantEdge_EA_Template.mq5`:
    - Lưu `g_sigGVSeq` khi nhận tín hiệu qua GV bridge; ở mỗi tick retry tự đồng bộ lại `RecLevel`, `Conf`, `EV`, `Risk`, `ProbTP1` nếu `QE_SigSeq_` tăng lên cho cùng bar (`g_sigBarTime`), và khóa nhánh đọc lại buffer `iCustom` riêng khi đang dùng GV (`g_sigGVSeq > 0`).
    - Thêm `ReadSignalSurvival()` ưu tiên đọc `QE_SigSurvival_` sống trên chart cho `IsSignalStillValid()`, Gate 3 và Gate 14.

---

## Build `2026-12-08.2-gate14-conf-sync` (2026-12-08)

### 1. Đồng bộ tuyệt đối `Conf` và chống repaint MTF ở nhánh Display
- **Nguyên nhân đã phát hiện:** Nhánh Display trong `QuantEdge_RSI` gọi `RefreshMTFData()` không truyền `asOfTime`, dẫn tới việc dùng bối cảnh MTF tương lai sau khi giá chạy vượt TP1/TP2, làm `ProbTP1` và `Conf` trên chart nhảy từ `30` lên `47` trong khi EA giữ snapshot đóng băng `Conf=30` lúc vào lệnh (`t=0`).
- **Thay đổi:**
  - `QuantEdge_RSI.mq4` (`OnCalculate` Display) & `QuantEdge_RSI.mq5`: truyền `RefreshMTFData(activeSig.signalTime + Period() * 60)` để khóa đúng bối cảnh MTF tại thời điểm xuất hiện tín hiệu.
  - `Include/QuantEdge/Display/LineDrawing.mqh` (`DrawProbabilityLabels`): `SL`, `EN`, và `TP1` ưu tiên hiển thị `sig.forecast.RecConfidence` khi `sig.forecast.valid == true` để khớp tuyệt đối `0` sai lệch với `BufferRecConfidence` / log Gate 2 của EA.

### 2. Hiển thị `Conf` cho từng mức trên chart
- `Include/QuantEdge/Display/LineDrawing.mqh`: gắn thêm `Conf:<0..100>` cho `SL`, `EN` (`| Conf:X`), `TP1`, `TP2`, và `TP3` theo từng mức khoảng giá (`tp1Dist`, `tp2Dist`, `tp3Dist`) và xác suất tương ứng.

### 3. Thêm Gate 14: Signal Edge% (`G14`) cho EA
- **Files:** `Experts/QuantEdge_EA_Template.mq4`, `Experts/QuantEdge_EA_Template.mq5`
- **Inputs mới:**
  - `InpUseGate14Edge = true` (`[G14] Enable signal Edge% (survival) check`)
  - `InpMinEdgePct = 50.0` (`[G14] Minimum signal Edge% (0-100%)`)
- **Hành vi:**
  - Đọc `BUF_PROB_SURVIVAL` (`survivalRatio`), fallback sang GV `QE_SigSurvival_<scope>`, quy đổi `Edge = survivalRatio * 100%` (khớp với `Edge:X%` cạnh TP1 trên chart).
  - Kiểm tra `[0, 100]%` trong `OnInit`, ghi trong `SETTINGS DUMP`, log `Gate 14 FAIL` khi thấp hơn ngưỡng, và hiển thị `Edge=<X>%` + `G14:PASS/FAIL/OFF` trên dòng tổng hợp các gate.
- Đồng bộ thêm **Gate 13 (`InpUseGate13ProbTP1`, `InpMinProbTP1Pct`)** sang bản `QuantEdge_EA_Template.mq5`.

### 4. Làm tròn lên khối lượng lệnh (`CalculateLotFromRisk`)
- `QuantEdge_EA_Template.mq4` / `.mq5`: chuyển từ `MathFloor` sang `MathCeil` theo `lotStep` và áp mức sàn tối thiểu **`0.01 lot`** (tôn trọng `MINLOT`/`MAXLOT` của sàn và `InpMinLotSize`/`InpMaxLotSize`), tránh trả `0` chặn lệnh khi SL rộng trên H1/H4.

### 5. Hợp nhất hợp đồng Gate 1 / Gate 2 & Retry (3-Round Converged Fix)
- **GV Scope & Lease đa-instance:**
  - `Include/QuantEdge/Core/GVScope.mqh`: bỏ `ChartID()` khỏi `QEGVScope()` (`Symbol_TF`) để Indicator và EA khác chart giao tiếp GV chuẩn; thêm `QEIsPrimaryWriter()` (`QE_BinOwner_<Sym>_<TF>`) để Indicator chart giữ quyền ghi `.bin`/CSV/Gate 8–9 GV còn `InpEAMode` chạy read-only (fallback sau 1200s không heartbeat).
- **EA `OnInit`, Gate 1 & Retry:**
  - `QuantEdge_EA_Template.mq4` / `.mq5`: ghi `QE_BrierMinN_` & `QE_BrierFloor_` **trước** `ReadBuffer` / `iCustom` để loại race condition `OnInit` gây shrink Brier sai ở lượt tính đầu tiên.
  - `ReadSignalFromGV()`: kiểm tra `QE_SigValid_` (cùng cơ chế seqlock nhả `seq + 2` kể cả khi `!ok`).
  - Gate 1: chỉ cho phép cold-start bypass (`REC_WAIT`) khi chạy Tester/Optimization (`IsTesting() || IsOptimization()` / `MQL_TESTER || MQL_OPTIMIZATION`), fallback đọc `QE_SigSamples_`.
  - Retry: gỡ khóa cứng `g_sigConfidence == 0`, cập nhật `pRetry = min(P_0, P_decayed)` và `evFillNow` theo `RR_fill(t)` thực tế tại giá thị trường hiện tại (`g_sigEV = min(g_sigEV, evFillNow)`).
- **Indicator Pipeline & Scoring Contract:**
  - `QuantEdge_RSI.mq4` / `.mq5`: 2-Pass Pipeline trên `fullRecalc` (`Pass 1 StoreSignal` → `LoadAndMergeSignalsBinary(windowStartTime)` + `UpdateBrierMetrics()` → `Pass 2` chấm điểm đuôi qua `QEScoreSignalAtIndex`), xuất thống nhất `recN = round(nEffT1 + nEffT2)` vào `BufferProbSamples` và `QE_SigSamples_`.
  - `Include/QuantEdge/Engine/ProbabilityEngine.mqh`: thêm `ResolveSignalBarShift()` (`iBarShift(..., exact=true)`) chặn OOB `barIndex == -1`, kiểm tra nhân quả bằng timestamp trong `ScanStoredSignalsBoth`, sửa `barsAgo = max(0, rawShift - 1)`, giữ `BufferProbTP1` bất biến tại `P_0` và khóa `ApplyTimeDecay()` đơn điệu không tăng.
  - `Include/QuantEdge/Analysis/Normalize.mqh`: trừ chi phí thực thi `cExecR` theo `SYMBOL_TRADE_TICK_VALUE` / `SYMBOL_TRADE_TICK_SIZE`, dùng `evScore = 55*ev/(ev+0.06)`, `dataScore = 25*min(1, sqrt(n/minReq))`, context tâm `0` (không có Missing-Data Bonus khi thiếu DXY), trần EV nhiễu `< 0.05R`, và phân tầng mẫu `n < 20` (`WAIT`, `Conf <= 45`) / `20..N_full` (`CAUTION_ENTRY`).
