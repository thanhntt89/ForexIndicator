---
title: "QuantEdge_RSI — Kế Hoạch Kỹ Thuật Xử Lý 34 Bugs + 4 Rủi Ro M1 Mới (v2.2 Converged)"
version: "2.2-converged-3rounds"
date: "2026-12-08"
status: "CONVERGED (3/3 vòng phản biện, 0 lỗi nội tại còn lại) — Sẵn sàng chốt để chạy Pha 0"
primary_target: "MT4 — XAUUSD M1 Intraday Scalping"
mt5_policy: "FROZEN until Phase 5 port (giữ kỷ luật MQLCompat.mqh trong Include/QuantEdge/*.mqh)"
audit_reference: "Quant Report/QuantEdge_RSI_Algorithm_Quant_Review_2026-12-07.md"
critique_reference: "Quant Report/QuantEdge_RSI_Plan_Critique_2026-12-08.md"
baseline:
  ind_build_tag: "2026-10-01.1-arrowprune"
  ea_build_tag: "2026-09-30.2-research"
  git_head: "684dcd6 (plus 21 modified files + GVScope.mqh from partial working-tree pass)"
scope:
  critical: 14
  major: 20
  new_m1_signal_guards: 4
  total: 38
build_command: "powershell -ExecutionPolicy Bypass -File make.ps1 -MT4BuildOnly"
---

# Kế Hoạch Triển Khai Sửa Lỗi Hệ Thống `QuantEdge_RSI` — Phiên Bản v2.0 (MT4 XAUUSD M1 First)

> **Tài liệu nguồn & Phản biện:** [QuantEdge_RSI_Algorithm_Quant_Review_2026-12-07.md](./QuantEdge_RSI_Algorithm_Quant_Review_2026-12-07.md) · [QuantEdge_RSI_Plan_Critique_2026-12-08.md](./QuantEdge_RSI_Plan_Critique_2026-12-08.md)  
> **Phạm vi:** Chỉ báo `QuantEdge_RSI` trên MT4 (`XAUUSD` khung `M1`), đường tín hiệu gốc, SL/TP đơn lệnh, xác suất/EV đơn lệnh, 26 buffers, hợp đồng `iCustom`/`QE_*`, log CSV/binary và XGBoost. Không can thiệp nghiệp vụ giao dịch/quản lý vốn của EA.  
> **Thay đổi cốt lõi ở v2.0:** Sắp xếp lại lộ trình thành **`Pha 0 → Pha 1 → Pha 2 → Pha 3 → Pha 4 → Pha 5`**, đôn các lỗi quyết định tập tín hiệu gốc M1 (`3.4`, `3.5`, `3.7`, `2.6`, `NEW-M1-01..04`) lên **Pha 1**; xử lý toàn bộ 9 lỗi kỹ thuật của bản v1 (tọa độ Series/Non-Series, treo CPU MT4, US NY-Close DST, đệ quy `ConfirmedCrossUp`, `^TNX > 25`, `ATR != sigma` & chi phí ròng M1, `Cold-start recN`, `GOLDm`).

---

## 0. Nguyên Tắc Bảo Toàn & Ràng Buộc Kỹ Thuật (Guardrails v2.0)

1. **Thứ tự thực thi nghiêm ngặt (`Pha 0 → Pha 1 → Pha 2 → Pha 3 → Pha 4 → Pha 5`):**
   - **Không** sửa công thức xác suất/SLTP (Pha 2) trước khi khóa tập tín hiệu gốc M1, khóa hợp đồng `iCustom`/GV và triệt tiêu 100% look-ahead/repaint (Pha 1).
   - **Không** retrain hoặc deploy bất kỳ mô hình XGBoost nào (Pha 4) trước khi Pha 1–3 vượt toàn bộ cổng kiểm định tự động và sinh lại log CSV sạch.
2. **Chiến lược MT4-First, đóng băng `.mq5`, cấm auto-deploy bản dở dang:**
   - Trong suốt Pha 1–4, **đóng băng** [QuantEdge_RSI.mq5](../QuantEdge_RSI.mq5) và [QuantEdge_EA_Template.mq5](../Experts/QuantEdge_EA_Template.mq5).
   - **Bắt buộc** chạy kiểm dịch biên dịch sau mỗi pha bằng `powershell -ExecutionPolicy Bypass -File make.ps1 -MT4BuildOnly` (build cô lập vào `Build/MT4_*`, `< 1s`, **không** ghi đè vào 5 terminal live). Cấm chạy `make.ps1` trần cho tới Pha 5 (`-Deploy`).
   - Mọi chỉnh sửa trong `Include/QuantEdge/**/*.mqh` (vốn dùng chung qua Directory Junction với MT5) **phải** tuân thủ chuẩn tương thích [MQLCompat.mqh](../Include/QuantEdge/Core/MQLCompat.mqh) hoặc bọc `#ifdef __MQL5__`, không gọi API MQL4-only trần ngoài wrapper.
3. **Bảo toàn chữ ký `iCustom()` & nhất quán mặc định M1:**
   - Trong [Include/QuantEdge/Core/Config.mqh](../Include/QuantEdge/Core/Config.mqh#L73-L80), **tuyệt đối giữ nguyên thứ tự và kiểu dữ liệu của 8 input đầu tiên** (`inp_grp_core`, `InpRSIPeriod`, `InpFastMAPeriod`, `InpSignalMAPeriod`, `InpBBPeriod`, `InpBBDeviation`, `InpPrice`, `InpEAMode`). Mọi input mới thêm vào **cuối** `Config.mqh`.
   - Đảm bảo giá trị mặc định compile-time cho profile M1 trong `Config.mqh` + [TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh#L79-L98) là bộ chuẩn duy nhất để instance `iCustom` của EA (chỉ truyền 8 tham số đầu) khớp 100% với chart.
4. **Định danh khung thời gian & cô lập kênh GV đa chart:**
   - Dùng helper `QETFMinutes()` (nếu `PeriodSeconds(PERIOD_CURRENT) >= 60` trả `PeriodSeconds()/60`, fallback `Period()` trên MT4).
   - Tên khóa GV bắt buộc gắn hậu tố kênh `<Ch4>` (mặc định FNV-1a 4-hex của 8 input lõi, hoặc `InpBridgeChannel` do người dùng đặt): `QE_<Tag>_<Symbol>_<TFMin>_<Ch4>` để mở 2 chart `XAUUSD M1` khác input không va chạm.
5. **Chính sách Single Source of Truth cho đọc tín hiệu:**
   - Đặt **`iCustom` tại `shift = 1` (`ReadBufferAt`) làm nguồn sự thật chính duy nhất** cho cả Live lẫn Strategy Tester; cầu nối GV giữ vai trò phụ trợ (`InpPreferGVBridge = false` mặc định) với `GlobalVariableTemp()` và kiểm tra độ tươi nghiêm ngặt.

---

## 1. Chi Tiết Triển Khai Theo Lộ Trình 6 Pha (`Pha 0 → Pha 5`)

### PHA 0: Đối Soát Working Tree, Tách `-Deploy` & Xây Bộ Nghiệm Thu Tự Động
**Mục tiêu:** Đối soát sạch 21 file đã sửa dở trên working tree và có thước đo tự động (Prefix Invariance Test + Python Reference Oracle + Pre-Fix Baseline) trước khi sửa logic tiếp.

- **0.0. Đối soát & dọn xung đột của 21 file đang sửa trên Working Tree:**
  - Kiểm tra các patch đã có sẵn trên đĩa (`Structs.mqh` đã thêm `struct EntryForecast`, `MTFEngine.mqh` đã dùng `b + 1`, `Globals.mqh` đã thêm `spreadAtSignal` trong `SignalOutcome`). Tái sử dụng `struct EntryForecast` thay vì tạo trùng 9 trường `entry*` rời.
  - Sửa lỗi kiến trúc trong file mới [Include/QuantEdge/Core/GVScope.mqh](../Include/QuantEdge/Core/GVScope.mqh): hiện đang ghép `ChartID()` vào tên khóa GV → làm đứt cầu nối khi Indicator và EA gắn trên 2 chart khác nhau và vẫn dùng GV bền đĩa! Thay bằng `QETFMinutes()` + `Core8Hash4` (`InpBridgeChannel`) + `GlobalVariableTemp()`.
- **0.A. Cô lập lệnh build trong [make.ps1](../make.ps1):**
  - Thêm cờ `-Deploy` vào [make.ps1](../make.ps1): chạy không tham số hoặc `-MT4BuildOnly` chỉ compile staging, **không** copy đè sang `%APPDATA%\MetaQuotes\Terminal` trừ khi truyền `-Deploy`.
- **0.B. Đóng băng Baseline Working Tree (`Build/working_tree_prefix.patch` & `Build/baseline_pre_fix_M1.csv`):**
  - Lưu diff working tree hiện tại; tạo EA kiểm thử thuần đọc [Experts/QE_Indicator_TestHarness.mq4](../Experts/QE_Indicator_TestHarness.mq4) (chỉ gọi `iCustom` đọc 26 buffers tại `shift = 1` và kiểm tra `Buffer[5..6]` tại `shift = 0`, xuất CSV) và chụp baseline trên 1 tháng chuẩn `XAUUSD M1`.
- **0.C. Tạo Oracle Toán Học Python (`tools/qe_math_oracle.py`):**
  - Cài đặt tham chiếu độc lập: lịch DST IANA (`America/New_York` / `Europe/Athens`), Wilder's RSI + As-Of HTF RSI, rào đối xứng $\pm 1\text{ ATR}$ trên 50.000 nến GBM $\mu = 0$, công thức $\text{EV}_{\text{net}}(a,b,H)$ có chi phí $C_{\text{rt}}$, khoảng tin cậy Wilson 90%, Circular Block-Bootstrap `xorshift64*`, và trình đối chiếu `EvalTree` `float32`.

---

### PHA 1: Chất Lượng Tín Hiệu Gốc M1, Hợp Đồng Buffer/GV, Triệt Tiêu Repaint & Look-Ahead
**Mục tiêu:** Cố định tập tín hiệu gốc `g_signals[]` trên M1 (`Case 6` chính, lọc gap CME, bỏ `Case 7` âm, không repaint `shift=0`), khóa bất biến snapshot `t=0`, xóa sạch 100% look-ahead với con trỏ tăng dần `O(1)` (`<= 50ms` trên 500 nến M1).  
**Hạng mục:** `1.1`, `1.2`, `1.3`, `3.4`, `3.5`, `3.7`, `2.6`, `1.4`, `1.5 (cắt M1/hoãn)`, `1.6`, `1.7`, `1.8`, `NEW-M1-01..04`.

#### 1.1. `[CRIT-M10-1]` Sửa thứ tự series, khởi tạo `BufferTP3` & Bắt Backfill M1
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L163-L212), [L379-L409](../QuantEdge_RSI.mq4#L379-L409), [Experts/QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4#L3195-L3196).
- **Thay đổi kỹ thuật:**
  1. Đặt `ArraySetAsSeries(BufferTP3, false);` **ngay sau** `SetIndexBuffer(25, BufferTP3);` (bên dưới dòng 188, vì `SetIndexBuffer` reset về series `true`). Khẳng định `Assert(!ArrayGetAsSeries(BufferTP3))`.
  2. Mở rộng vòng lặp dòng 190 thành `for(int i = 0; i < 26; i++)` (`SetIndexEmptyValue(25, EMPTY_VALUE)` & `SetIndexDrawBegin(25, mb)`), thêm `SetIndexStyle(25, DRAW_NONE);` và `ArrayInitialize(BufferTP3, EMPTY_VALUE);` trong `fullRecalc`.
  3. Tại dòng 379, mở rộng điều kiện `fullRecalc` **chỉ bắt backfill bên trái** (khi `s_oldestBarTime != 0 && curOldest != s_oldestBarTime`, tránh bắt nhầm `rates_total - prev_calculated > 1` khi reconnect/mở cửa bổ sung 2–3 nến mới bên phải vốn không làm dịch `barIndex`):
     `bool fullRecalc = (prev_calculated == 0 || rates_total < g_prevRatesTotal || prev_calculated > rates_total || (s_oldestBarTime != 0 && iTime(NULL, 0, rates_total - 1) != s_oldestBarTime));`
  4. Chuẩn hóa helper `IsValidPriceBuf(double v)` kiểm tra `v > 0.0 && v < (double)INT_MAX && MathIsValidNumber(v)`.
- **Kiểm chứng:** Harness trên 5.000 nến M1: nến không tín hiệu `TP3 == EMPTY_VALUE`; nến có tín hiệu `IsValidPriceBuf(TP3)` và đúng trật tự `TP3 > TP2 > TP1 > Entry > SL` (hoặc ngược lại).

#### 1.2. `[CRIT-M10-2]` Hợp đồng `iCustom` Chính & Cầu Nối GV Cô Lập Kênh (`GlobalVariableTemp` + Seqlock + Freshness)
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L582-L611), [L1050-L1090](../QuantEdge_RSI.mq4#L1050-L1090), [ADXAnalysis.mqh](../Include/QuantEdge/Analysis/ADXAnalysis.mqh#L254-L258), [EconCalendar.mqh](../Include/QuantEdge/Analysis/EconCalendar.mqh#L96-L100), [ChartEvents.mqh](../Include/QuantEdge/Display/ChartEvents.mqh#L41-L42), [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1684-L1685), [QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4#L549-L591), [L2264-L2310](../Experts/QuantEdge_EA_Template.mq4#L2264-L2310), [L2588-L2597](../Experts/QuantEdge_EA_Template.mq4#L2588-L2597), [L3111-L3149](../Experts/QuantEdge_EA_Template.mq4#L3111-L3149).
- **Thay đổi kỹ thuật:**
  1. Trên hợp đồng đọc tín hiệu chính: đặt `iCustom` (`ReadBufferAt` tại `shift = 1`) làm nguồn sự thật chính (`InpPreferGVBridge = false` mặc định) để đảm bảo **100% Live/Backtest Parity**.
  2. Helper `QEGVKey(string tag)` sinh `QE_<tag>_<Symbol>_<QETFMinutes()>_<Core8Hash4>`.
  3. Trong `OnInit()` của indicator: gọi `CleanupSignalGV()` xóa rác đĩa từ phiên trước, rồi tạo trước toàn bộ khóa bằng **`GlobalVariableTemp(key)`** (không ghi bền xuống `gvariables.dat`).
  4. Gộp `PublishSignalToGV` + `PublishProbToGV` thành `PublishSignalSnapshotToGV(...)` với `QE_SigSeq` (lẻ khi bắt đầu ghi → ghi 13 payload + `QE_SigPubTime` → chẵn khi xong), **chỉ phát khi `i == rates_total - 2`** (`shift == 1`, cấm `shift == 0`).
  5. Phía đọc GV (nếu bật): kiểm tra `seq1 > 0 && (seq1 % 2 == 0) && seq1 == seq2`, `iBarShift(..., exact = true)`, và độ tươi: `sigShift == 1` lúc đóng nến (hoặc `1 <= sigShift <= scanLimit` && `TimeCurrent() - pubTime <= scanLimit * PeriodSeconds()` lúc startup).
- **Kiểm chứng:** Test 2 chart `XAUUSD M1` (`InpRSIPeriod = 14` vs `9`) không va chạm; tiêm GV giả `seq = 4` cũ từ phiên trước → `OnInit()` tự xóa sạch; kết quả đọc `iCustom` vs `ReadSignalFromGV` khớp `100%`.

#### 1.3. `[MAJ-M10-3]` Cố Định Snapshot Tại `t=0`, `ZeroMemory` Struct & Bump Magic Ngay Ở Pha 1
- **Files:** [Structs.mqh](../Include/QuantEdge/Core/Structs.mqh#L6-L49), [Globals.mqh](../Include/QuantEdge/Core/Globals.mqh#L131-L165), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L478-L499), [L585-L611](../QuantEdge_RSI.mq4#L585-L611), [L683-L709](../QuantEdge_RSI.mq4#L683-L709), [L873-L916](../QuantEdge_RSI.mq4#L873-L916), [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L770-L816).
- **Thay đổi kỹ thuật:**
  1. Gọi **`ZeroMemory(g_signals[g_signalCount]);`** ngay đầu `StoreSignal()` (`Globals.mqh:139`) để xóa rác RAM ở các trường chưa gán; tái sử dụng `EntryForecast forecast;` đã có trong `SignalData` (`Structs.mqh`) và bổ sung `int simResolveBar` + `datetime simResolveTime`.
  2. **Bump `SIG_BINARY_MAGIC` lên `0x5145534A` ngay ở Pha 1.3** (không đợi `2.9`).
  3. Giải quyết phụ thuộc ngược `1.3 ← 2.11`: tạo `int GetEffectiveSignalSamples(const ProbabilityResult &p)` trả **`(int)MathRound(p.nEffT1 + p.nEffT2)`** (chỉ đếm mẫu tín hiệu độc lập Tier 1+2, không dùng `totalSamples` bị Tier 3 thổi phồng), áp thống nhất ở cả đóng nến lẫn UI panel.
  4. Tại `i == rates_total - 2`, `IsBacktestMode()`, và cho ít nhất **10 tín hiệu cuối cùng trên Live `fullRecalc`** (trong phạm vi `scanLimit` của EA), tính và khóa snapshot `entry*` vào `g_signals[]` và buffers `11..24` (`decayedProbTP1(t=0) = probTP1`). Khối redraw UI chỉ cập nhật `BufferProbDecayedTP1`, `BufferProbSurvivalRatio`, `BufferProbExpiresMin`; khôi phục đầy đủ buffers `11..24` từ `entry*` khi `fullRecalc`.
- **Kiểm chứng:** `BufferProbTP1[sigBarIdx]` và `BufferRecLevel[sigBarIdx]` lúc ở `shift = 1` == ở `shift = 6` == sau `fullRecalc` (`0.000000` sai số); cold-start (`g_signalCount == 1`) bắt buộc `recN < 50` và `REC_WAIT`.

#### 3.4 (Đôn lên Pha 1). `[MAJ-M03-1]` Cổng Phiên Case 6 Trước Chuỗi Ưu Tiên
- **Files:** [RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh#L54-L107).
- **Thay đổi kỹ thuật:** Tính `bool case6SessionAllowed = !((InpHardCase6Asian && _sb == 0) || (InpHardCase6LateNY && _sb == 3));` trước dòng 54, ghép vào `if(GetActiveCaseEnabled(6) && case6SessionAllowed && buySignal == 0 && sellSignal == 0)` và xóa khối hủy muộn ở dòng 100–106.
- **Kiểm chứng:** Bar phiên Á thỏa đồng thời Case 6 và Case 2 xuất ra `caseNumber == 2`.

#### 3.5 (Đôn lên Pha 1 & Sửa đệ quy). `[MAJ-M03-2]` Nhánh Xác Nhận Trễ Case 8/9 & Chuẩn Hóa Góc 2-Bar (`3.1` phần angleZ)
- **Files:** [RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh#L43), [L89-L98](../Include/QuantEdge/Signal/RSIStrategy.mqh#L89-L98), [SignalCases.mqh](../Include/QuantEdge/Signal/SignalCases.mqh#L248-L301), [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L296-L312).
- **Thay đổi kỹ thuật:**
  1. Bỏ `greenCrossUp &&` / `greenCrossDown &&` thừa ngoài `CheckCase8_*` và `CheckCase9_*` trong `RSIStrategy.mqh`.
  2. **Không** gọi đệ quy `!ConfirmedCrossUp(i - 1)` trong `SignalCases.mqh` (gây tràn stack MQL4 và giết chính vector `[40, 41.2, 46.5]`). Giữ `ConfirmedCrossUp(int i)` không đệ quy; để chặn bắn trùng 2 nến liền khi `cooldown <= 1`, kiểm tra tại `RSIStrategy.mqh`:
     `bool sameDirJustFired = (g_signalCount > 0 && g_signals[g_signalCount - 1].barIndex == i - 1 && g_signals[g_signalCount - 1].isBuySignal == isBuy);`
  3. *(Phần `angleZ` từ `3.1`):* Chuẩn hóa `GetAdaptiveAngleThreshold` theo độ lệch chuẩn 2 nến $\text{SD}(\Delta_2 G_k)$ với $\Delta_2 G_k = G_k - G_{k-2}$ để khớp đúng tử số `|Green[i] - Green[i-2]|`.
- **Kiểm chứng:** Vector `Green = [40.0, 41.2, 46.5]`, `Red = [41.0, 41.0, 42.0]` kích hoạt đúng `Case 8 BUY` tại bar `i` với 0 đệ quy; $\text{SD}(\text{angleZ}) \approx 1.0$.

#### 3.7 (Đôn lên Pha 1) + `[NEW-M1-01, NEW-M1-02]`. `[MAJ-M03-4]` Cooldown Theo Thời Gian, Không Ghi `shift = 0`, Lọc Gap CME & Tắt `Case 7` Trên M1
- **Files:** [SignalDetector.mqh](../Include/QuantEdge/Signal/SignalDetector.mqh#L28-L37), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L510-L529), [TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh#L79-L98).
- **Thay đổi kỹ thuật:**
  1. Trong `SignalDetector_Detect`: dùng `(int)((time[i] - g_signals[g_signalCount-1].signalTime) / MathMax(PeriodSeconds(PERIOD_CURRENT), 60)) < _cooldown`, bỏ điều kiện neo `InpMaxBars > 500`.
  2. Trên nến đang hình thành `i == rates_total - 1` (`shift = 0`): vẫn phát Popup/Sound `[FORMING]` nếu user bật Alert, nhưng **tuyệt đối ghi `EMPTY_VALUE`** cho `BufferBuySignal[0]`, `BufferSellSignal[0]` và mọi buffer `7..25` ở `shift = 0`.
  3. **`[NEW-M1-01]` Gap Warmup Guard:** Theo dõi `barsSinceGap`: hễ `time[i] - time[i-1] > 5 * MathMax(PeriodSeconds(PERIOD_CURRENT), 60)` (nghỉ bảo trì CME `22:00–23:00 UTC` hoặc cuối tuần), khóa phát tín hiệu mới trong `InpGapCooldownBars = 5` nến M1 đầu tiên sau gap.
  4. **`[NEW-M1-02]` Profile M1 `TFConfig.mqh:97`:** Đặt mặc định `g_cfgCase[7] = false;` trên nhánh `tf <= TF_M1` (chỉ giữ `Case 6` mặc định trên M1; `Case 7/8/9` kiểm định bằng ablation).
- **Kiểm chứng:** `BufferBuySignal[0] == EMPTY_VALUE && BufferSellSignal[0] == EMPTY_VALUE` ở `100%` tick; `InpMaxBars = 500` vs `1500` trùng $\ge 99\%$ tập tín hiệu 450 nến cuối; 5 nến M1 đầu sau gap 60m không phát tín hiệu nhiễu.

#### 2.6 (Đôn lên Pha 1). `[CRIT-M05-1]` Winsorized EWMA `UpdateSpreadRegime()` Chịu Spike Nội Nến M1
- **Files:** [WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L636-L690), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L761-L776).
- **Thay đổi kỹ thuật:**
  1. Theo dõi đỉnh spread nội nến trên Live (`!IsBacktestMode()`) qua `s_barMaxTickSpread = MathMax(s_barMaxTickSpread, MarketInfo(Symbol(), MODE_SPREAD) * _Point)` (reset khi sang nến mới). Tại thời điểm xét trên Live đặt `currentSpread = MathMax(liveSpread, 0.7 * s_barMaxTickSpread)` (trong Tester dùng `liveSpread` để tránh bất đối xứng với chế độ Open prices).
  2. Trên `fullRecalc`: khởi tạo `s_emaSpread` bằng trung vị/trung bình cắt tỉa 50 nến `spread[rates_total - 2 - k] * _Point` hợp lệ gần nhất.
  3. Trên mỗi nến mới đóng: dùng Winsorized EWMA với **đúng half-life `3` giờ (`180` nến M1, có hệ số $\ln 2 \approx 0.69314718$)**:
     `double alpha = 1.0 - MathExp(-0.69314718 * (double)MathMax(PeriodSeconds(PERIOD_CURRENT), 60) / 10800.0);` (`≈ 0.003843` trên M1)
     `double cappedIn = MathMin(closedSpread, 1.35 * s_emaSpread);`
     `s_emaSpread = (1.0 - alpha) * s_emaSpread + alpha * cappedIn;`
     Nhờ kẹp trần `1.35x`, giai đoạn giãn spread tin tức/rollover dài 40–60 phút không tự đẩy đường nền lên mức cao!
- **Kiểm chứng:** Spread nhảy `4.0x` liên tục suốt `40` nến M1 → ở nến thứ `40`, `spreadRatio >= 3.5` (`EXTREME`); ATR tăng `3x` khi spread giữ nguyên → `spreadRatio ≈ 1.0`.

#### 1.4. `[MAJ-M01-2]` Hỗ Trợ Lịch US NY-Close DST + EU DST & Cross-Check `TimeCurrent() - TimeGMT()`
- **Files:** [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L124-L213).
- **Thay đổi kỹ thuật:**
  1. Thêm `input ENUM_DST_SCHEDULE InpDSTSchedule = DST_AUTO;` (`DST_AUTO`, `DST_US_NYCLOSE`, `DST_EU_EET`, `DST_NONE_FIXED`).
  2. Cài chuẩn cả 2 lịch theo giờ server `localTime`:
     - **`GuessUSNYCloseOffset(dt)`** (`UTC+2` đông / `UTC+3` hè Mỹ): Chủ nhật thứ 2 tháng 3 → Chủ nhật đầu tiên tháng 11 (đây là chuẩn của ThinkMarkets, IC Markets, Pepperstone, FTMO...).
     - **`GuessEUBrokerOffset(dt)`**: Chủ nhật cuối tháng 3 `hour >= 3` server (`01:00 UTC`) → Chủ nhật cuối tháng 10 `hour < 4` server (`01:00 UTC`).
  3. Với nhóm EET (`thinkmarket`, `icmarket`, `pepperstone`, `ftmo`, `vantage`...) khi `DST_AUTO` mặc định chọn `GuessUSNYCloseOffset(dt)`. Khi chạy Live (`!IsBacktestMode()`), phát hiện tick tươi bằng `static datetime s_lastServerTime = 0; bool isFreshTick = (TimeCurrent() > s_lastServerTime);` (không dùng `TimeGMT() - TimeCurrent() < 300` vì bị sai dấu ở múi giờ `UTC+3` và `UTC-5`!). Chỉ khi `isFreshTick == true` mới tính `actualLiveOff = (int)MathRound((double)(TimeCurrent() - TimeGMT()) / 3600.0)` để đối chiếu ở tuần giao mùa tháng 3/11 và tự hiệu chỉnh nếu broker theo EU DST.
  4. Cả `GetUTCHour(t)` và `GetUTCDatetime(t)` đều gọi chung `GetHistoricalBrokerGMTOffset(t)`.
- **Kiểm chứng (Không Tautology):** Đối chiếu output MQL4 2020–2026 với bảng vector Ground-Truth độc lập từ Python `zoneinfo` (`America/New_York` & `Europe/Athens`), `0` sai lệch qua các tuần giữa tháng 3 & đầu tháng 11 trên `ThinkMarkets-Demo\XAUUSD*.hst`.

#### 1.5. `[CRIT-M01-1]` Cắt `CandleNormalize` Khỏi Pipeline M1 & Hoãn Sửa Sâu H4/D1
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L237-L238), [L418](../QuantEdge_RSI.mq4#L418), [CandleNormalize.mqh](../Include/QuantEdge/Signal/CandleNormalize.mqh).
- **Quyết định kỹ thuật:** **CẮT đường gọi trên M1 / HOÃN sửa sâu H4/D1.** Khi `Period() < TF_H4` (bao gồm M1), cố định `g_gmtNormActive = false;` và `g_gmtMTFNormNeeded = false;`, cho `MTFEngine` đọc nến H4/D1 native nhân quả qua `1.6` (vừa xóa sạch look-ahead 2–12h, vừa tránh `PeriodSeconds(PERIOD_CURRENT) == 60` trên M1 làm lệch `GetNormH4Shift`, vừa giữ chuẩn phiên CME không bị nến Chủ nhật 2 giờ làm méo RSI D1). Chỉ sửa sâu `CandleNormalize.mqh` nếu sau này phát triển chiến lược chart H4/D1.
- **Kiểm chứng:** Trên M1, `BuildNormalizedH4Candles()` không chạy và `MTF_H4_TREND`/`D1_TREND` vượt qua Prefix Invariance Test sai số `0`.

#### 1.6. `[CRIT-M05-2]` Sửa Đóng Băng `MTFEngine` & Hỗ Trợ Ablation `Closed-Bar` vs `Causal As-Of`
- **Files:** [MTFEngine.mqh](../Include/QuantEdge/Engine/MTFEngine.mqh#L59-L273), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L441-L443), [L588-L593](../QuantEdge_RSI.mq4#L588-L593), [L873](../QuantEdge_RSI.mq4#L873).
- **Thay đổi kỹ thuật:**
  1. Sửa `MTF_UpdateRamBuffer` chỉ lưu trạng thái HTF đã đóng `shift >= 1` vào `[1], [2]`, không đóng băng `b = 0`.
  2. Xây dựng **`RefreshMTFDataAsOf(datetime asOfCloseTime, double asOfM1Close)`** gọi tại từng tín hiệu trong `fullRecalc`, Backtest và Live `i == rates_total - 2`, với 2 chế độ điều khiển bởi `input ENUM_MTF_CAUSAL_MODE InpMTFCausalMode`:
     - `MTF_CLOSED_BAR` (`0`): tìm `htfShift` có `iTime(NULL, tf, htfShift) + tf * 60 <= asOfCloseTime` (`100%` HTF đã đóng).
     - `MTF_ASOF_CLOSE` (`1`): khởi tạo Wilder `(avgGain, avgLoss)` trên tối thiểu **`100` nến HTF đã đóng** (giảm sai số dư khởi tạo xuống $(13/14)^{100} = 0.06\%$, chạy 1 lần lúc `fullRecalc` tốn `< 0.2 ms`) + 1 bước cập nhật Wilder nhân quả theo `asOfM1Close` (zero look-ahead, zero repaint trên nến M1 đóng, loại độ trễ 60–239 phút khi vàng bứt phá tin tức).
  3. Dùng ablation sau chi phí trên M1 để quyết định giữ `MTF_CLOSED_BAR`, `MTF_ASOF_CLOSE`, hoặc đặt trọng số MTF edge về `0`.
- **Kiểm chứng:** Prefix Causality Test cho cả 2 chế độ tại `08:17` (cắt `08:18` vs chạy tới `16:00`) cho `CalculateMTFAgreement()` và `probTP1` khớp `0.000000`.

#### 1.7 & 1.8. `[CRIT-M04-2, CRIT-M07-2]` Con Trỏ Tăng Dần `O(1)` Non-Series Khóa `asOfBar` (Ngân Sách CPU `<= 50ms`)
- **Files:** [SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L470-L785), [L1144-L1185](../Include/QuantEdge/Engine/SLTP.mqh#L1144-L1185), [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L498-L611), [L858-L1033](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L858-L1033), [L1456-L1491](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1456-L1491), [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L499-L658).
- **Thay đổi kỹ thuật (Sửa lỗi trộn tọa độ Series/Non-Series và chống treo MT4 của v1):**
  1. **Thống nhất 1 hệ tọa độ duy nhất Non-Series (`0..rates_total-1`):** Tiền tính 1 lần mỗi cây nến mới vào các mảng phẳng tách chiều: `g_barMFE_Buy[k]`, `g_barMFE_Sell[k]` (cắt tại `GetActiveSLRatio()`, chỉ rebuild nếu `SLTP_DYNAMIC` đổi `slRatio` lệch `> 10%`), `g_barSymHit[k]`, `g_barSymResolveIdx[k]` (chỉ hợp lệ khi `k + maxFwd < rates_total`).
  2. **Con trỏ tăng dần nhân quả không thiên lệch tốc độ (Cohort-Complete Admission `origin + maxFwd <= barIndex`):** Khi chấm điểm cho tín hiệu ở `barIndex`, chỉ đẩy vào ring trượt các mẫu có **`k + maxFwd <= barIndex`** (để 100% mẫu thuộc cùng nhóm gốc đã hoàn tất đủ chân trời, tránh selection/speed bias khi các lệnh chạm SL nhanh giải quyết sớm hơn lệnh thắng!).
  3. **Tier 1/2 (`ScanStoredSignalsBoth`) chống cả Right-Censoring lẫn Speed Bias:** Dùng điều kiện **`g_signals[s].barIndex + timeBasedMax <= curSig.barIndex`** (cohort hoàn tất) thay vì nhận sớm các lệnh vừa mở mới chạm SL trong khi lệnh thắng song song vẫn đang mở.
  4. **Tier 3 (`ScanHistoricalATRBased`):** Duyệt tối đa `200` ứng viên có `k + maxFwd <= curSig.barIndex` để nhân trọng số $S_1..S_5$ (~`3 µs`/tín hiệu, không có vòng 40-bar lồng bên trong).
  5. **Khớp `outcomeOverride`:** Tìm kiếm nhị phân theo `signalTime` và đối chiếu đủ 4 trường `(signalTime, caseNumber, isBuy, outcomeTime <= curSig.signalTime)` với `outcome ∈ {+1, -1}`.
  6. **Tách Step 5.5 (`1-Bar Price Confirmation`):** Cấm gọi trong dự báo gốc `t=0`; chỉ áp lên `decayedProbTP1` khi `barsAgo >= 1`.
  7. **Ngân sách CPU cứng M1 MT4:** `fullRecalc` (`500` nến) **$\le 50\text{ ms}$**; đóng nến M1 mới **$\le 2.0\text{ ms}$**; tick trong nến **$\le 0.2\text{ ms}$**; Tester M1 1 năm **$\le 45\text{ s}$**.
- **Kiểm chứng:** Prefix Invariance Test $T$ vs $T+3000$ cho mọi buffer khớp `0.000000`; Macro assert `CAUSAL_BAR_ACCESS` ghi nhận `0` vi phạm; Burst Censorship Test pass; Benchmark `5.000` nến `fullRecalc < 150 ms`.

---

### PHA 2: Chi Phí Ròng M1, SL/TP, Toán Xác Suất & Kiểm Định Walk-Forward
**Mục tiêu:** Triệt tiêu drift giả `0.60`, hạch toán đầy đủ chi phí spread+slippage vàng M1 (`0.25R–0.45R`), sửa competing-risk MFE, sửa đếm bậc hai, khử chồng lấn Tier 3, và khôi phục Walk-Forward / Bootstrap / Wilson CI.

#### 2.1. `[CRIT-M07-1]` Khử Drift Giả Bằng Rào Cản Đối Xứng $\pm 1.0\text{ ATR}$ Trong `MeasureEdgeFromHistory`
- **Files:** [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L564-L580), [L629-L648](../Include/QuantEdge/Analysis/Normalize.mqh#L629-L648).
- **Thay đổi kỹ thuật:** Đo drift vật lý thuần của giá trên Bid-to-Bid `open[k+1] ± atr` ở cả BUY và SELL (tách phần trừ chi phí spread sang công thức EV/SLTP để không tạo bất đối xứng BUY vs SELL khi đo drift). Trên nến chạm cả hai biên trong cùng 1 phút, xử lý đối xứng tuyệt đối **`+0.5` vào tử số thắng và `+1.0` vào mẫu số** (hoặc bỏ qua), đảm bảo $\mathbb{E}[\hat{p} \mid \mu = 0] \equiv 0.50$.
- **Kiểm chứng:** Test Python/MQL trên **50.000 nến** GBM $\mu = 0$ (thu được $N_{\text{events}} \ge 5.000$ sự kiện không chồng lấn): kiểm định z chính xác $|z| = \frac{|\hat{p} - 0.50|}{0.5 / \sqrt{N_{\text{events}}}} < 2.58$ ($\alpha = 0.01$) cho cả BUY và SELL.

#### 2.2. `[CRIT-M04-1]` Sửa Hàm Mục Tiêu EV Hữu Hạn Sau Chi Phí & **HOÃN Bật Mặc Định Trên M1**
- **Files:** [SLTPOptimizer.mqh](../Include/QuantEdge/Engine/SLTPOptimizer.mqh#L16-L91), [L167-L270](../Include/QuantEdge/Engine/SLTPOptimizer.mqh#L167-L270), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L555-L570), [Config.mqh](../Include/QuantEdge/Core/Config.mqh).
- **Thay đổi kỹ thuật:**
  1. **Mặc định trên M1 đặt `InpSLTPMode = SLTP_FIXED`** (trạng thái `SLTP_EV_OPTIMIZED`: **HOÃN** kích hoạt cho tới khi thắng `SLTP_FIXED` qua ablation OOS có trừ phí).
  2. Sửa lại toán học của `_ComputeEV` (bỏ hẳn `FindOptimalTP_Newton`):
     - Quy đổi bước đi Brownian thực tế theo Parkinson / thực nghiệm M1: $\kappa = \text{Clamp}(\text{SD}_{100}(\Delta\text{Close})/\text{ATR}, 0.50, 0.85)$ (mặc định `0.65`), $\tilde{a} = \frac{\text{slDist}}{\kappa\,\text{ATR}}$, $\tilde{b} = \frac{\text{tpDist}}{\kappa\,\text{ATR}}$, $\tilde{\mu} = 2\,\text{edge} - 1$.
     - **Tính chính xác xác suất dừng 2 rào hữu hạn tách biệt $P_{\text{TP}}(H)$, $P_{\text{SL}}(H)$ và kỳ vọng trạng thái còn mở $\mathbb{E}[X_H \mathbf{1}_{\tau > H}]$** bằng **mạng tam phân 1D (1D Trinomial Lattice)** trên `M = 21` nút không gian trên $[-\tilde{a}, +\tilde{b}]$ lặp qua $H \le 60$ bước (tốn `< 0.05 ms`, sai số `< 0.5%` trên mọi tổ hợp bất đối xứng $\tilde{a} \neq \tilde{b}$ và mọi $H$, tránh hoàn toàn lỗi nhân chung một $P_{\text{hit}}$ hay lỗi thứ nguyên $\sqrt{H}$ của công thức xấp xỉ đơn giản!).
     - Công thức **EV ròng sau chi phí khứ hồi** $C_{\text{rt}} = \text{curSpread} + \text{commPrice} + 2\cdot\text{slipPrice}$ cho một tín hiệu đơn:
       $$\text{EV}_{\text{net}}(a,b,H) = P_{\text{TP}}(H)\cdot\frac{b}{a} - P_{\text{SL}}(H)\cdot 1.0 + \frac{\mathbb{E}[X_H \mathbf{1}_{\tau > H}]}{\tilde{a}} - \frac{C_{\text{rt}}}{a\cdot\text{ATR}}$$
  3. **Tìm kiếm 2 bước:** Quét lưới thô `9` điểm trên `[tpSearchLo, tpSearchHi]` lấy đỉnh `k*`, rồi chạy `6` bước Golden-Section trên `[grid[k*-1], grid[k*+1]]`, áp lại trần an toàn `maxSLDist`/`minSLDist`/`_SCALP-HARD-CAP`.
- **Kiểm chứng:** `_ComputeEV` khớp Monte Carlo 100.000 quỹ đạo sai số $< 5\%$; khi tăng chi phí $C_{\text{rt}}$, `optTPDist` dịch chuyển hợp lý thay vì co về TP nhỏ thua phí.

#### 2.3. `[MAJ-M04-3]` Khắc Phục Sụp Đổ Phân Vị Competing-Risk MFE Trong `MeasureOptimalTPRatios`
- **Files:** [SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L555-L626).
- **Thay đổi kỹ thuật:**
  1. Kiểm tra chạm `SL` trước khi cập nhật `maxFav`; ghi nhận tất cả mẫu kể cả `maxFav == 0` cùng cờ `hitSL`.
  2. **Sửa lỗi rơi xuống đuôi SL của phân vị 0.35:** Với **`TP1`**, không lấy phân vị vô điều kiện cố định `0.35` (sẽ rơi vào nhóm lệnh thua SL sớm có `MFE ≈ 0.15 ATR`), mà chọn `tp1Ratio` trên lưới `r ∈ {0.6, 0.7, 0.8, 0.9, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0}` cực đại hóa $\widehat{\text{EV}}(r)$ thực nghiệm sau trừ chi phí $c_R$.
  3. Với **`TP2` và `TP3`**: tính phân vị có điều kiện (`0.50` và `0.75`) trên **tập con các mẫu đã đạt `m_k >= tp1Ratio`**, bảo đảm `tp1Ratio < tp2Ratio < tp3Ratio`.
- **Kiểm chứng:** Tập mẫu trộn 50% thua SL sớm (`mfe < 0.25`) + 50% thắng (`mfe ∈ [0.8, 2.5]`): chọn `tp1Ratio >= 0.8`, không bị sụp xuống `< 0.3 ATR`.

#### 2.4. `[MAJ-M04-4]` Entry Đối Xứng Có Chi Phí Lịch Sử & Bỏ Cưỡng Bức `slDist = tp1Dist` Đè `TFConfig`
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L535-L577), [L633-L652](../QuantEdge_RSI.mq4#L633-L652), [SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L623).
- **Thay đổi kỹ thuật:**
  1. Lấy spread đúng tại thời điểm tín hiệu: lịch sử dùng `(spread[i+1] > 0) ? spread[i+1]*_Point : g_spreadRegime.avgSpread`; nến vừa đóng dùng `MarketInfo(Symbol(), MODE_SPREAD)*_Point` (thay cho lỗi `MarketInfo` ở dòng 577 áp ngược quá khứ!).
  2. Entry đối xứng cho vàng M1 với micro-slippage `double slip = InpSimSlippageATR * atrNow` (mặc định `0.05`): `BUY = open[i+1] + barSpread + slip`, `SELL = open[i+1] - slip`.
  3. **Xóa hoàn toàn dòng bóp `slDist = tp1Dist`** ở `QuantEdge_RSI.mq4:548, 646` và `SLTP.mqh:623`; thay toàn bộ `InpSLRatio` ở `maxSLDist`/`minSLDist` bằng `GetActiveSLRatio()`.
- **Kiểm chứng:** `SLTP_FIXED` trên M1 `Case 6` trả đúng `slDist/ATR = 0.88`, `tp1Dist/ATR = 1.0`; `Case 7` tắt mặc định.

#### 2.5. `[MAJ-M04-5]` Bỏ Ép Multi-Zone Có EV Âm & **HOÃN/CẮT Pullback Zones Trên M1**
- **Files:** [SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L470-L473), [L630-L638](../Include/QuantEdge/Engine/SLTP.mqh#L630-L638), [L1395-L1425](../Include/QuantEdge/Engine/SLTP.mqh#L1395-L1425).
- **Thay đổi kỹ thuật:** Xóa vòng ép `if(g_recommendedZoneCount < 2)` (dòng 1395–1405); lưu `outMoveCount`/`outLevel` vào cache. Khi `Period() <= TF_M1`, mặc định tắt tính toán Pullback Multi-Zone (`InpShowEntryZones = false`, giữ `Zone 0 = Market` với `riskShare[0] = 1.0`) để tránh adverse selection và tiết kiệm CPU.
- **Kiểm chứng:** Khi chỉ `Zone 0` hợp lệ, `g_recommendedZoneCount == 1`, `riskShare[0] == 1.0`, `riskShare[1..4] == 0.0`.

#### 2.7. `[CRIT-M06-1]` Reset 2D `PerCase[][]` & Header 12-Byte Cho `SESS` Binary
- **Files:** [SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L89-L98), [L557-L578](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L557-L578).
- **Thay đổi kỹ thuật:** Reset toàn bộ mảng 2D `PerCase[4][CASE_COUNT]` trong `InitSessionStats()`; ghi header 12 bytes (`uint magic = 0x53455302`, `uint structBytes = sizeof(SessionStats)`, `uint configHash = ComputeActiveConfigHash()`); khi nạp kiểm tra `FileSize(fh) == 12 + sizeof(SessionStats)` trước khi đọc magic/hash — sai thì `FileDelete` và rebuild từ `outcomes_*.csv`.

#### 2.8. `[MAJ-M06-2]` Xử Lý Nến M1 Chạm Kép, Đồng Bộ Timeout & Tách `barsToTP1`
- **Files:** [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L258-L493), [SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L266-L318).
- **Thay đổi kỹ thuật:** Tách riêng `barsToTP1` tại lần chạm TP1 đầu tiên; đồng bộ horizon timeout; trong `CheckPendingOutcomes` lịch sử OHLC dùng `SL-first (-1)` kèm gắn cờ `isAmbiguousBar`; trong `SimulateSignalOutcome` giữ kiểu trả về `int` rời rạc với mã mới **`+2` (chạm kép cùng nến SL & TP1)** (tương thích hoàn toàn `int simCachedTP`!), để `ScanStoredSignalsBoth` cộng trọng số bảo thủ `double ambWeight = 0.35` cho mã `+2` và theo dõi `ambiguousCount` (phạt confidence khi `WR_TPfirst - WR_SLfirst > 0.12`).

#### 2.9. `[MAJ-M06-3]` Cô Lập Binary Khỏi Tester, `simResolveTime` & `ComputeActiveConfigHash()` 22 Tham Số
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L444-L450), [L751-L752](../QuantEdge_RSI.mq4#L751-L752), [SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L590-L710).
- **Thay đổi kỹ thuật:**
  1. **Không gọi `LoadAndMergeSignalsBinary()` khi `IsBacktestMode()`** (Tester không dính file `.bin` live trong `FILE_COMMON`).
  2. Dùng `simResolveTime` kiểm tra `simResolveTime > 0 && simResolveTime <= curSig.signalTime` cho mọi tín hiệu nạp từ `.bin`.
  3. Mở rộng `ComputeActiveConfigHash()` (FNV-1a 32-bit) băm đủ **22 tham số** (`8 core` + `InpAutoTFConfig` + bitmask `Case 1..9` + `activeCooldown` + `activeAngle*100` + `SwingDepth/Lookback` + `HardCase6Asian/LateNY` + `activeSLRatio/TPRatio/Method/Mode`).

#### 2.10. `[MAJ-M07-3]` Sửa `barIndex = 0` Trong `UpdateMarketState` & Kẹp Đối Xứng `[1 - edgeCeiling, edgeCeiling]`
- **Files:** [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L685-L730), [L1306-L1327](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1306-L1327).
- **Thay đổi kỹ thuật:** Truyền `curSig.barIndex` vào `UpdateMarketState`; thay công thức kẹp bất đối xứng `[0.48, edgeCeiling]` bằng kẹp đối xứng quanh `0.50`: `adjustedEdge = Clamp(0.50 + (adjustedEdge - 0.50) * mult, 1.0 - edgeCeiling, edgeCeiling)` (`[0.44, 0.56]` trên M1); gỡ bỏ hàm rỗng `GetVolRegimeEdgeAdjustment()`.

#### 2.11. `[MAJ-M07-4]` Góc Tier 3 Theo $\text{SD}(\Delta_2\text{RSI})$, Chiết Khấu Chồng Lấn $N_{\text{eff}}$ & Test `×100 / ×0.0005`
- **Files:** [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L573-L585), [L1000-L1033](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1000-L1033), [L1145-L1218](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1145-L1218).
- **Thay đổi kỹ thuật:** Chuẩn hóa góc Tier 3 theo $\text{SD}_{20}(\Delta_2\text{RSI})$ (đồng nhất `3.5`); lấy mẫu Tier 3 không chồng lấn chân trời (`nextOrigin >= prevResolveBar`) hoặc chiết khấu $N_{\text{eff, T3}}$ theo $\overline{\text{resolveSpan}}/\overline{\Delta\text{bar}}$; `t2_to -= t1_to;`; kiểm thử bất biến tỷ lệ kép **`×100.0`** và **`×0.0005`**.

#### 2.12. `[CRIT-M08-1]` Chia IS/OOS Trên `g_outcomes[]` Kèm Purge Biên Thời Gian
- **Files:** [WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L29-L46), [L89-L173](../Include/QuantEdge/Engine/WalkForward.mqh#L89-L173).
- **Thay đổi kỹ thuật:** Tính `splitTime` từ mảng chỉ số đã resolved của `g_outcomes[]`; áp purge chặt: `IS = (signalTime < splitTime && outcomeTime > 0 && outcomeTime <= splitTime)`, `OOS = (signalTime >= splitTime)` (bỏ các lệnh vắt qua `splitTime` vào vùng đệm `purgedCount`).

#### 2.13. `[MAJ-M08-2]` `xorshift64*`, `B = 1000` Circular Block-Bootstrap (`blockLen = 8..12`) & Seed Tất Định
- **Files:** [WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L297-L343).
- **Thay đổi kỹ thuật:** Dùng `xorshift64*`, nâng lên **`B = 1000`** lượt rút (tốn `< 0.8 ms` cho `N <= 500`) với Circular Block Bootstrap `blockLen = MathMax(8, (int)MathCeil(MathPow(resolvedCount, 1.0/3.0) * 1.5))`, hiệu chỉnh Davison–Hinkley `(exceed + 1.0) / (B + 1.0)`, và khởi tạo `seed` tất định từ `(lastResolvedSignalTime, resolvedCount)`.

#### 2.14. `[MAJ-M08-3]` Ngưỡng `oosSamples >= 30`, Cận Dưới Wilson 90% & Brier Skill Score
- **Files:** [WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L204-L210), [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L871-L890), [CalibrationEngine.mqh](../Include/QuantEdge/Engine/CalibrationEngine.mqh#L32-L81), [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1678-L1716).
- **Thay đổi kỹ thuật:** Nâng tối thiểu **`oosSamples >= 30`** (`< 30` → `wfScore = 0`); tính lợi nhuận ròng thực tế theo từng lệnh $R_i^{\text{net}} = R_i^{\text{gross}} - \frac{\text{spreadAtSignal}_i + 2\cdot\text{slip}_i}{\text{slDist}_i}$ (xử lý đúng trường hợp `RR` và `spread` biến thiên theo phiên trên M1!), dùng cận dưới/trên **khoảng tin cậy Block-Bootstrap 90% của $\bar{R}_{\text{OOS}}^{\text{net}}$** (từ `2.13`): cộng `+5` khi cận dưới `> 0`, trừ `-10` khi cận trên `< 0` (hoặc `BSS_OOS < -0.02`); giữ nguyên sàn `BS_clim = MathMax(yBar * (1.0 - yBar), 0.05)` và co rút theo `BSS = 1 - BS / BS_clim`.

- **Cổng Chuyển Pha (Bắt buộc trước Pha 3 & 4):** Chạy `tools/signal_edge.py` kiểm định độ lợi thế ròng sau chi phí (`spread + slippage`) của `Case 6` M1 sạch lỗi Pha 1–2.

---

### PHA 3: Bộ Lọc Phụ Trợ, Proxy Sốc Tin Tức MT4 & Ablation Sau Chi Phí
**Mục tiêu:** Sửa các module bối cảnh mà không làm nhiễu hoặc chặn ngầm tín hiệu M1 chưa qua kiểm định sau chi phí.

#### 3.1. `[MAJ-M02-1]` Tách `ComputeMarketRegime()` Khỏi `InpUseRegimeFilter` (Kèm Ablation M1)
- **Files:** [MarketRegime.mqh](../Include/QuantEdge/Analysis/MarketRegime.mqh#L14-L100), [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L296-L312). *(Ghi chú: phần Z-score góc 2-bar đã thực hiện ở Pha 1.3.5).*
- **Thay đổi kỹ thuật:** Tách `ComputeMarketRegime(barIndex, ...)` khỏi cổng `InpUseRegimeFilter`, đồng thời bổ sung cổng kiểm soát `InpUseRegimeProbWeight = false` mặc định cho M1 cho tới khi ablation trên `signal_edge.py` chứng minh `STATE_TRENDING (1.05x)` và `70/30` cải thiện `OOS Brier` và `OOS net EV` trên M1.

#### 3.2. `[MAJ-M05-3]` Sửa `US10Y` (`TNX` vs `Bond Price`) & `IntermarketAnalysis` — **HOÃN / Tắt Mặc Định Trên M1**
- **Files:** [US10YAnalysis.mqh](../Include/QuantEdge/Analysis/US10YAnalysis.mqh#L41-L130), [IntermarketAnalysis.mqh](../Include/QuantEdge/Analysis/IntermarketAnalysis.mqh#L64-L169), [TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh).
- **Quyết định kỹ thuật:** Trên profile M1 vàng, đặt mặc định **`InpUseIntermarket = false; InpUseUS10Y = false;`** (HOÃN kích hoạt trên M1 vì `SMA20` trên M1 dài 20 phút nhiều nhiễu/đứt tick CFD và tương quan safe-haven vàng–USD dễ đảo dấu).
- **Sửa lỗi khi bật thủ công / dùng cho HTF:**
  1. Không dùng heuristic `price > 25.0` (gây đảo ngược dấu sai trên **`TNX = 43.50`**, vốn là `Yield × 10`!): chỉ đảo dấu cho giá trái phiếu tường minh (`ZN`, `USTBOND`, `TNOTE`, `BUND` hoặc `price >= 65.0 && price <= 160.0 && !Contains("TNX") && !Contains("YIELD")`).
  2. Khóa nhân quả theo `asOfTime` trên khung **`H1` đã đóng** (thay cho `iClose(..., 0)` / `iATR(..., 0)`).
  3. Đo tương quan trượt 60 nến H1 đã đóng $r_{60}(\Delta\ln\text{XAU}, \Delta\ln\text{DXY})$: chỉ áp chỉnh xác suất khi $|r_{60}| \ge 0.25$ theo dấu thực nghiệm (tắt về `0` khi vàng & USD đồng biến trú ẩn).

#### 3.3. `[MAJ-M05-4]` Sửa ADX $R^2$/ER, Cache 4-Slot, Proxy Sốc Tin Tức MT4 & Kiểm Định MACD
- **Files:** [MACDAnalysis.mqh](../Include/QuantEdge/Analysis/MACDAnalysis.mqh#L19-L81), [ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1500-L1508), [ADXAnalysis.mqh](../Include/QuantEdge/Analysis/ADXAnalysis.mqh#L19-L115), [EconCalendar.mqh](../Include/QuantEdge/Analysis/EconCalendar.mqh#L56-L101).
- **Thay đổi kỹ thuật:**
  1. Sửa vòng lặp `GetRSquared` (`i = 0; i < period; i++`) & `GetEfficiencyRatio` (`barShift .. barShift + period`); nâng cache ADX/MACD lên **cache vòng 4 slot khóa theo `(tf, barTime)`**.
  2. `GetMACDConfidenceModifier(caseNum, isBuy, shift)`: giữ trung tính `1.0` cho tới khi kiểm định bảng 2×2 trên `tools/signal_edge.py` xác định rõ Case nào thực sự suy giảm EV ròng khi MACD ngược chiều (tránh phạt nhầm Case đảo chiều `1, 2, 5` theo giả định chủ quan).
  3. Trên MT4 (`#else` của `EconCalendar.mqh`): không phát GV `QE_EconBlackout_* = 0.0` giả và hiển thị `"Econ Calendar: N/A (MT4 — Shock Guard)"`; đồng thời bổ sung **Microstructure News-Shock Proxy**: khi `g_spreadRegime.spreadRatio >= 2.5` hoặc `(high[i] - low[i]) >= 3.5 * atr50` thì đặt cờ `isVolatilityShock = true` ép `REC_WAIT` trong 3 nến M1 kế tiếp.

#### 3.6. `[MAJ-M03-3]` Đấu Nối `InpMinMTFAgreement` & `InpStrictDuplicate` (Mặc Định TẮT) + Deprecate 6 Input `SignalEngine`
- **Files:** [Config.mqh](../Include/QuantEdge/Core/Config.mqh#L97-L115), [TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh#L90), [SignalDetector.mqh](../Include/QuantEdge/Signal/SignalDetector.mqh#L27-L42), [SignalEngine.mqh](../Include/QuantEdge/Engine/SignalEngine.mqh#L75).
- **Thay đổi kỹ thuật:**
  1. Đấu nối code thật cho `InpMinMTFAgreement` (đơn vị **phần trăm `0..100`**, đối chiếu với `MathAbs(CalculateMTFAgreement())`) và `InpStrictDuplicate`, nhưng đặt mặc định trên profile M1 là **`g_cfgMinMTFAgree = 0`**, **`InpMinMTFAgreement = 0`**, **`InpStrictDuplicate = false`** (ngăn việc bật ngầm bộ lọc chưa kiểm chứng như `g_cfgMinMTFAgree = 55` đang có ở `TFConfig.mqh:90`). Chạy ablation sau chi phí trên lưới `minMTFAgree ∈ {0, 40, 55, 70}`% trước khi bật mặc định.
  2. Gắn nhãn `[DEPRECATED - UNUSED]` ở cuối `Config.mqh` cho 6 input mồ côi của `SignalEngine` (bảo toàn 8 input đầu).

#### 3.8. `[MAJ-M10-4]` Tách `VirtualTradeTracker` Khỏi UI Click (Mặc Định TẮT Trên M1)
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L580-L585), [L986-L1016](../QuantEdge_RSI.mq4#L986-L1016), [VirtualTradeTracker.mqh](../Include/QuantEdge/Engine/VirtualTradeTracker.mqh#L42-L92).
- **Thay đổi kỹ thuật:** Đặt mặc định `InpEnableVirtualTrades = false` trên M1; chuyển `VP_CloseAllBySignal` & `OnNewSignal` sang theo dõi duy nhất `g_signals[g_signalCount - 1]` độc lập hoàn toàn với `ChartEvents` click mũi tên; sửa `for(int z = 0; z < 5; z++)` ở dòng 50 và gán đủ `takeProfit1..3`.

---

### PHA 4: Khôi Phục Pipeline ML / XGBoost Sau Khi Có Log Sạch Từ Pha 1–3
**Điều kiện tiên quyết:** Pha 1–3 vượt 100% cổng nghiệm thu; đã xóa/cô lập file `XGBModels*.bin` v1 lỗi; thu thập lại log CSV hoàn toàn mới sau khi sửa xong Pha 1–3.

#### 4.1. `[CRIT-M09-3]` Train–Serve Parity, Chuyển Slot Spread Sang `SPREAD_ATR` & Chuẩn Hóa Symbol `GOLDm`
- **Files:** [XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh#L24-L112), [XGBModel.mqh](../Include/QuantEdge/AI/XGBModel.mqh#L285-L301), [SignalLogger.mqh](../Include/QuantEdge/Data/SignalLogger.mqh#L114-L132), [L366-L428](../Include/QuantEdge/Data/SignalLogger.mqh#L366-L428), [Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L98-L114).
- **Thay đổi kỹ thuật:**
  1. Gom vào hàm duy nhất `BuildXGBFeatureVector(const SignalData &sig, ..., XGBFeatureVec &out)` dùng chung cho cả logger lẫn inference (`ATR_RATIO`, `MTF_AGREE_PCT`, `D1_TREND` nhân quả tại `sig.signalTime`).
  2. Thay slot spread đưa vào vector model bằng tỷ số dừng bất biến theo biến động **`SPREAD_ATR = sig.spreadAtSignal / MathMax(sig.atrAtSignal, _Point)`** (tránh lỗi không dừng của `SPREAD_PIPS` danh nghĩa giữa giai đoạn vàng `\$1.800` và `\$3.000`).
  3. Thay `GetCleanSymbolName()` bằng **`CanonicalizeTradingSymbol(sym)`**: khớp chính xác `(rawSym, tf)` trước, rồi mới chuẩn hóa bóc hậu tố `.a`, `_i`, `pro`, `raw`, `ecn`, `c`/`m` (chỉ bóc `c/m` khi phần gốc là `GOLD`, `SILVER`, hoặc 6 chữ cái ISO — sửa dứt điểm lỗi `GOLDm` `len == 5 <= 6` mà vẫn giữ riêng `XAUEUR`), ánh xạ đồng nghĩa `GOLD ↔ XAUUSD`.

#### 4.2 & 4.3. `[CRIT-M09-1, CRIT-M09-2]` Sửa `feature_index = -1`, `base_logit`, Ép `float32` & Từ Chối Cứng `v1`
- **Files:** [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py#L242-L288), [L406-L445](../tools/quantedge_xgboost_train.py#L406-L445), [L618-L775](../tools/quantedge_xgboost_train.py#L618-L775), [tools/xgb_service.py](../tools/xgb_service.py), [tools/model_registry.py](../tools/model_registry.py), [XGBModel.mqh](../Include/QuantEdge/AI/XGBModel.mqh#L12-L48), [L120-L203](../Include/QuantEdge/AI/XGBModel.mqh#L120-L203), [L393-L402](../Include/QuantEdge/AI/XGBModel.mqh#L393-L402) & `XGBModelShadow.mqh`.
- **Thay đổi kỹ thuật:**
  1. Giữ tên cột DataFrame `df[feature_cols]`, sửa ánh xạ nút `"ID"` + kiểm tra cứng `fi < 0` làm ném ngoại lệ ngay trong Python.
  2. Đặt **`XGB_BIN_VERSION = 2`** với `double base_logit = log(bs / (1 - bs))` đọc từ `booster.save_config()`. Trong `XGBLoadModels()`, **từ chối cứng mọi file `version != 2`** (không tương thích ngược v1 vốn 100% nút lỗi).
  3. **Parity IEEE-754 `float32` ↔ MQL4:** Xuất ngưỡng tách chính xác ở dạng `float(np.float32(split_cond))` và trong `EvalTree()` ép `(float)features[fi]` trước khi so sánh với `(float)node.splitValue`. Chạy test end-to-end 200 vector biên qua cả `booster.predict` lẫn script MQL4 gọi `XGBPredict()` thực tế (`0` mẫu lật nhánh, `max_abs_diff < 1e-6`).

#### 4.4. `[MAJ-M09-4]` Lọc `PENDING`, Time-Purge + Embargo 60m & 4 Cổng OOS Sau Chi Phí
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L614-L627), [L928-L951](../QuantEdge_RSI.mq4#L928-L951), [XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh#L178-L235), [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py#L153-L347), [L900-L950](../tools/quantedge_xgboost_train.py#L900-L950).
- **Thay đổi kỹ thuật:**
  1. Ghi `LogScoringSnapshot` ngay tại `i >= rates_total - 2` cùng lượt `LogSignalEntry`, sửa `CalculateMTFAgreement()` có dấu cho nhãn `"BEAR"`; lọc `outcome == 1 || outcome == -1` trong `UpdateXGB*BrierMetrics`.
  2. Trong `quantedge_xgboost_train.py`: lọc bỏ `PENDING` **trước** `drop_duplicates`; purge `train.OUTCOME_TIME + 3600 <= val_start_signal_time` (**Time-Purge + Embargo 60 phút** trên M1).
  3. **4 Cổng bắt buộc trong `validate_model()`** trên $\ge 5$ walk-forward folds ($N_{\text{OOS}} \ge 500$):
     - Cận dưới **Bootstrap 90% của Pooled OOS AUC `> 0.52`**.
     - $\ge 4/5$ folds có `fold_AUC > 0.51` và `fold_BSS > 0.0` (không có fold `< -0.03`).
     - Pooled `OOS BSS >= +0.015` và `ECE (5 bins) <= 0.06`.
     - Nhóm `Top-30%` điểm dự báo đạt **$\overline{R}_{\text{net, OOS}} > +0.05R$/lệnh sau trừ spread + slippage thực tế** và lớn hơn trung bình toàn OOS.

---

### PHA 5: Mở Băng Port Sang MT5 & Deploy Chính Thức
- **Mục tiêu:** Chuyển toàn bộ thay đổi đã vượt kiểm định trên MT4 sang [QuantEdge_RSI.mq5](../QuantEdge_RSI.mq5) và [QuantEdge_EA_Template.mq5](../Experts/QuantEdge_EA_Template.mq5).
- **Kiểm chứng:** `powershell -ExecutionPolicy Bypass -File make.ps1 -Deploy` đạt **0 errors** cho cả 4 artifact `.ex4/.ex5`; Prefix Invariance Test & bảng đối chiếu 26 buffers MT4 ↔ MT5 khớp `< 1e-6`; chạy `graphify update .`.

---

## 2. Ma Trận Sắp Xếp Lại, Phán Quyết & Tệp Đích

| File Đích | Các Hạng Mục Liên Quan (Theo Lộ Trình v2.0) |
|:--|:--|
| `make.ps1`, `Experts/QE_Indicator_TestHarness.mq4`, `tools/qe_math_oracle.py` | **P0:** `-Deploy`, Harness 26-buffer + Prefix Invariance, Oracle Python |
| `QuantEdge_RSI.mq4` | **P1:** `1.1`, `1.2`, `1.3`, `3.7`, `2.6`, `1.5 (tắt M1)`, `1.6`, `NEW-M1-03` · **P2:** `2.4`, `2.9` · **P3:** `3.8` · **P4:** `4.4` |
| `Experts/QuantEdge_EA_Template.mq4` | **P1:** `1.1 (IsValidPriceBuf)`, `1.2 (iCustom primary, QEGVKey, seqlock+freshness)` |
| `Include/QuantEdge/Core/Structs.mqh`, `Globals.mqh`, `Config.mqh`, `TFConfig.mqh` | **P1:** `1.3 (ZeroMemory + magic)`, `NEW-M1-02 (tắt Case 7 M1)` · **P2:** `2.2 (SLTP_FIXED default)`, `2.4` · **P3:** `3.2/3.6/3.8 defaults` |
| `Include/QuantEdge/Signal/RSIStrategy.mqh`, `SignalCases.mqh`, `SignalDetector.mqh` | **P1:** `3.4`, `3.5 (không đệ quy + angleZ 2-bar)`, `3.7 (cooldown + shift 0 empty)`, `NEW-M1-01 (Gap Guard)` · **P3:** `3.6` |
| `Include/QuantEdge/Signal/CandleNormalize.mqh` | **P1:** Cắt đường gọi trên M1 (**HOÃN** sửa sâu chart H4/D1) |
| `Include/QuantEdge/Analysis/Normalize.mqh` | **P1:** `1.3`, `1.4 (US + EU DST)`, `3.5 (angleZ)` · **P2:** `2.1`, `2.14` · **P3:** `3.1` · **P4:** `4.1 (CanonicalizeTradingSymbol)` |
| `Include/QuantEdge/Engine/MTFEngine.mqh` | **P1:** `1.6 (RefreshMTFDataAsOf Closed vs As-Of)` |
| `Include/QuantEdge/Engine/SLTP.mqh`, `SLTPOptimizer.mqh` | **P1:** `1.7 (con trỏ Non-Series O(1))` · **P2:** `2.2 (HOÃN EV opt, sửa công thức)`, `2.3`, `2.4`, `2.5 (HOÃN multi-zone M1)` |
| `Include/QuantEdge/Engine/ProbabilityEngine.mqh`, `WalkForward.mqh`, `CalibrationEngine.mqh` | **P1:** `1.8 (con trỏ Non-Series O(1), simResolveBar)`, `2.6 (Winsorized EWMA 3h)` · **P2:** `2.8`, `2.10`, `2.11`, `2.12`, `2.13`, `2.14` · **P3:** `3.3` |
| `Include/QuantEdge/Analysis/SessionStatistics.mqh` | **P1:** `1.3 (magic)` · **P2:** `2.7`, `2.8`, `2.9 (disable merge in Tester + 22-param hash)` |
| `Include/QuantEdge/Analysis/MarketRegime.mqh`, `ADXAnalysis.mqh`, `MACDAnalysis.mqh`, `EconCalendar.mqh`, `US10YAnalysis.mqh`, `IntermarketAnalysis.mqh`, `VirtualTradeTracker.mqh` | **P3:** `3.1`, `3.2 (HOÃN/tắt M1)`, `3.3 (Proxy sốc tin tức MT4 + 4-slot cache)`, `3.8 (mặc định tắt M1)` |
| `Include/QuantEdge/AI/XGB*.mqh`, `SignalLogger.mqh`, `tools/quantedge_xgboost_train.py` | **P4:** `4.1 (SPREAD_ATR)`, `4.2`, `4.3 (float32 parity + reject v1)`, `4.4 (purge+embargo + 4 cổng OOS)` |
| `QuantEdge_RSI.mq5`, `Experts/QuantEdge_EA_Template.mq5` | **ĐÓNG BĂNG tới Pha 5** |

---

## 3. Ba Quyết Định Chốt Trước Khi Bắt Đầu Pha 0 (Đã Cập Nhật Sau Phản Biện)

1. **Dữ liệu lịch sử & cấu hình chi phí chuẩn cho bài kiểm định M1 XAUUSD:**
   - Dùng dữ liệu lịch sử broker **ThinkMarkets-Demo (`US NY-Close UTC+2/+3`)** sẵn có trong `Build/` hay bộ dữ liệu broker khác, và chốt mức chi phí mô phỏng mặc định cho `signal_edge.py` (`spread ≈ \$0.20` + commission/slippage)?
2. **Xác nhận chỉnh profile mặc định M1 trong [TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh#L79-L98):**
   - Đồng ý **tắt `Case 7`** (`g_cfgCase[7] = false`, giữ `Case 6` chính) và đặt `g_cfgMinMTFAgree = 0`, `InpSLTPMode = SLTP_FIXED`, tắt `US10Y/Intermarket/VirtualTrades/MultiZone` trên M1 cho tới khi thắng ablation sau chi phí?
3. **Phê duyệt lộ trình v2.0 (`Pha 0 → Pha 1 → Pha 2 → Pha 3 → Pha 4 → Pha 5`):**
   - Thực thi từng pha trên MT4 (`.\make.ps1 -MT4BuildOnly`), bắt buộc vượt Prefix Invariance Test & Python Oracle sau từng pha trước khi mở băng port sang MT5 ở Pha 5?
