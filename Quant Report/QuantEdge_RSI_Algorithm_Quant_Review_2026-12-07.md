---
title: "QuantEdge_RSI Algorithm & Pipeline Quant Audit Report"
date: "2026-12-07"
build_tag: "2026-10-01.1-arrowprune"
scope:
  - "QuantEdge_RSI.mq4"
  - "QuantEdge_RSI.mq5"
  - "Include/QuantEdge/**/*"
  - "tools/quantedge_xgboost_train.py"
  - "Experts/QuantEdge_EA_Template.mq4"
findings_summary:
  critical: 14
  major: 20
  total: 34
  overall_score: "3.6 / 10"
execution_order:
  - "Phase 1: Causality & Data Contract (Buffers/GVs, Look-ahead removal, MTF/CandleNormalize)"
  - "Phase 2: Probability Math, EV Optimizer, SessionStats & Walk-Forward"
  - "Phase 3: Intermarket/Macro Context, Signal Filters & VirtualTradeTracker"
  - "Phase 4: ML/XGBoost Pipeline Parity, Time-Purge & Retrain"
agent_handoff_rules:
  - "Execute fixes strictly in Phase 1 -> Phase 2 -> Phase 3 -> Phase 4 order."
  - "Do NOT retrain or deploy XGBoost models until Phases 1-3 pass their quantitative acceptance gates."
  - "Delete existing XGBModels.bin and XGBModels_shadow.bin before Phase 4 retrain (all deployed trees have feature_index == -1 at internal splits)."
---

# Báo Cáo Kiểm Định Định Lượng (Quant Audit Report): Thuật Toán Indicator `QuantEdge_RSI`

- **Phạm vi kiểm định:** Toàn bộ pipeline của indicator [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4) / [QuantEdge_RSI.mq5](../QuantEdge_RSI.mq5), tất cả các module trong `Include/QuantEdge/*`, pipeline huấn luyện/xuất mô hình [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py), các file binary đã deploy (`XGBModels.bin`, `XGBModels_shadow.bin`), và hợp đồng giao tiếp sang [Experts/QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4).
- **Phương pháp & Nguyên tắc:** Truy vết mã nguồn tĩnh 100% theo đường thực thi (static execution trace), chứng minh giải tích đối với các công thức xác suất/tối ưu hóa, và kiểm chứng thực nghiệm bằng Python trên dữ liệu/binary thực tế trên máy. **Không suy đoán; mọi kết luận đều gắn với bằng chứng dòng lệnh cụ thể.**

---

## 1. Tổng Quan Điều Hành (Executive Summary) & Bảng Chấm Điểm Hệ Thống

### 1.1. Nhận định dưới góc độ Quant Trading
1. **Tầng toán học RSI cơ sở (M02) sạch và bảo toàn tính nhân quả (causal):** Các phép tính SMA nhanh/chậm/baseline, độ lệch chuẩn Bollinger và thuật toán tìm đỉnh/đáy phân kỳ Fractal đều chỉ đọc cửa sổ quá khứ (`idx <= barIndex`), không bị look-ahead trên các khung thời gian gốc (`< H4`).
2. **Tuy nhiên, từ tầng chuẩn hóa nến GMT, ước lượng SL/TP, đo Edge, tính xác suất Bayesian/Gambler's Ruin, kiểm định Walk-Forward, suy luận XGBoost cho đến truyền tín hiệu sang EA đều chứa các lỗi hệ thống cấp Critical (14 lỗi Critical, 20 lỗi Major):**
   - **Ngụy tạo lợi thế dương (Fabricated Positive Drift) ngay trên nhiễu trắng:** Hàm đo lợi thế lịch sử dùng rào cản bất đối xứng ($+1.0\text{ ATR}$ so với $-2.0\text{ ATR}$, xác suất chạm tự nhiên trên bước đi ngẫu nhiên là $66.7\%$) nhưng lại đưa thẳng tỷ lệ thắng này vào công thức Gambler's Ruin đối xứng ($\mu = 2p - 1$), biến thị trường $\text{EV}=0$ thành tín hiệu có $\text{edge} \approx 60\%$ ($\text{EV} \approx +0.41R$).
   - **Hàm mục tiêu tối ưu hóa EV (`SLTPOptimizer`) bị suy biến toán học:** Hàm $\text{EV}(b)$ tăng đơn điệu và lồi chặt tới $+\infty$ theo khoảng cách TP $b$, khiến bước lặp Newton `-dEV / d2EV` đi ngược về cực tiểu (`TP -> SL`).
   - **Rò rỉ tương lai (Look-ahead Bias) đa tầng:** Chuẩn hóa nến H4/D1 lấy trước 2–3 giờ giá tương lai; bộ lấy mẫu Tier 1/2, Dynamic TP/SL và bộ xác nhận nến kế tiếp (Step 5.5) đều đọc dữ liệu sau thời điểm ra quyết định khi chạy lịch sử/backtest.
   - **Toàn bộ mô hình XGBoost đang deploy bị tê liệt 100% ở nút gốc:** Kiểm tra trực tiếp binary `XGBModels.bin` và `XGBModels_shadow.bin` trên máy cho thấy **0/194 nút rẽ nhánh nội bộ** có chỉ số đặc trưng hợp lệ (`feature_index == -1` toàn bộ), cộng thêm thiếu `base_score` logit và sai lệch đơn vị/ý nghĩa của 3 feature giữa lúc train và inference.
   - **Đứt gãy hợp đồng dữ liệu sang EA:** `BufferTP3` (buffer 25) trên MT4 thiếu `ArraySetAsSeries(..., false)` nên ghi giá TP3 vào nến cũ nhất trên chart thay vì nến tín hiệu; cầu nối `GlobalVariable` không định danh Timeframe và không nguyên tử (non-atomic).

### 1.2. Thang chấm điểm Quant & Bảng tổng hợp 10 Modules
- **Thang điểm (0–10):** Đánh giá theo 5 trục định lượng: *(1) Tính đúng đắn thuật toán, (2) An toàn nhân quả / chống look-ahead & repaint, (3) Tính hợp lệ thống kê, (4) Độ bền vận hành & biên dữ liệu, (5) Khả năng kiểm chứng độc lập*.
  - `8.0 – 10.0`: Đạt chuẩn production quant, không có lỗi logic/thống kê trọng yếu.
  - `5.0 – 7.9`: Cơ sở đúng nhưng có sai lệch biên, xung đột tham số hoặc dead-code gây hiểu nhầm.
  - `3.0 – 4.9`: Có lỗi Critical/Major làm sai lệch phân phối xác suất, nhãn outcome hoặc kiểm định.
  - `0.0 – 2.9`: Hỏng cơ chế toán học cốt lõi hoặc hỏng hoàn toàn đầu ra thực tế.

| Mã | Tên Module & File Cốt Lõi | Critical | Major | Điểm (/10) | Đánh giá tóm tắt theo vai trò Quant |
|:--|:--|:-:|:-:|:-:|:--|
| **M01** | **Lấy mẫu, Timezone & Chuẩn hóa Nến GMT**<br>[Include/QuantEdge/Signal/CandleNormalize.mqh](../Include/QuantEdge/Signal/CandleNormalize.mqh), [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L15-L291) | 1 | 1 | **4.0** | Ý tưởng chuẩn hóa H4/D1 về UTC rất tốt nhưng ánh xạ `+3h`/`+12h` làm lộ 2–3h tương lai và repaint nến đã đóng; công thức DST EU sai các ngày Thứ Hai–Thứ Bảy tuần cuối tháng 3 & 10. |
| **M02** | **Toán học RSI Cốt lõi, Swing & Angle/Regime**<br>[Include/QuantEdge/Signal/RSICore.mqh](../Include/QuantEdge/Signal/RSICore.mqh), [Include/QuantEdge/Core/MathUtils.mqh](../Include/QuantEdge/Core/MathUtils.mqh), [Include/QuantEdge/Signal/SwingDetection.mqh](../Include/QuantEdge/Signal/SwingDetection.mqh), [Include/QuantEdge/Analysis/MarketRegime.mqh](../Include/QuantEdge/Analysis/MarketRegime.mqh) | 0 | 1 | **7.5** | Tầng sạch nhất hệ thống: SMA, StdDev, Fractal Swing đều nhân quả chặt. Trừ điểm do bất nhất 2 công thức ngưỡng góc RSI và `InpUseRegimeFilter=false` âm thầm tắt nhận diện regime toàn cục. |
| **M03** | **Phát hiện Tín hiệu, Phân loại Case 1–9 & Bộ lọc**<br>[Include/QuantEdge/Signal/SignalDetector.mqh](../Include/QuantEdge/Signal/SignalDetector.mqh), [Include/QuantEdge/Signal/RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh), [Include/QuantEdge/Signal/SignalCases.mqh](../Include/QuantEdge/Signal/SignalCases.mqh), [Include/QuantEdge/Engine/SignalEngine.mqh](../Include/QuantEdge/Engine/SignalEngine.mqh) | 0 | 4 | **5.5** | Veto phiên chạy *sau* chuỗi ưu tiên làm Case 6 che khuất tín hiệu hợp lệ khác; nhánh xác nhận 2 nến của Case 8/9 bị vô hiệu; toàn bộ `SignalEngine` + 8 input lọc chất lượng là dead-code giả dược. |
| **M04** | **Giá Entry, SL/TP, EV Optimizer & Entry Zones**<br>[Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh), [Include/QuantEdge/Engine/SLTPOptimizer.mqh](../Include/QuantEdge/Engine/SLTPOptimizer.mqh), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L535-L575) | 2 | 3 | **2.5** | Hàm EV không có cực đại hữu hạn (Newton đi ngược về min); ngược phân vị MFE (`0.78` = 22% hit-rate thay vì 78%); rò rỉ tương lai khi quét MFE/MAE; ép khuyến nghị vùng Pullback có $\text{EV} \le 0$. |
| **M05** | **Bối cảnh Đa nguồn (MTF, DXY, US10Y, ADX, MACD, Spread, Econ)**<br>[Include/QuantEdge/Engine/MTFEngine.mqh](../Include/QuantEdge/Engine/MTFEngine.mqh), [Include/QuantEdge/Analysis/IntermarketAnalysis.mqh](../Include/QuantEdge/Analysis/IntermarketAnalysis.mqh), [Include/QuantEdge/Analysis/US10YAnalysis.mqh](../Include/QuantEdge/Analysis/US10YAnalysis.mqh), [Include/QuantEdge/Analysis/ADXAnalysis.mqh](../Include/QuantEdge/Analysis/ADXAnalysis.mqh) | 2 | 2 | **3.0** | `spreadRatio` bị triệt tiêu đại số thành `curATR/avgATR`; RAM MTF đóng băng tại tick mở cửa nến HTF suốt cả ngày; đảo dấu lợi suất vs giá trái phiếu `US10Y` (`ZN`/`USTBOND10Y`); Econ MT4 luôn báo Clear. |
| **M06** | **Mô phỏng Outcome, Thống kê Phiên & Lưu trữ Binary**<br>[Include/QuantEdge/Analysis/SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh), [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L258-L493) | 1 | 2 | **3.5** | `InitSessionStats()` quên xóa mảng 2D `totalPerCase[][]` gây cộng dồn bậc hai; hai bộ giải quyết va chạm SL/TP cùng nến mâu thuẫn nhau; `avgBarsToTP1` đếm tràn tới tận TP3/timeout. |
| **M07** | **Động cơ Xác suất (3-Tier Kernel, Gambler's Ruin, Decay)**<br>[Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh), [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L401-L739) | 2 | 2 | **2.5** | Rào cản bất đối xứng $+1/-2\text{ ATR}$ bơm drift giả $\mu=+0.20$ vào Gambler's Ruin; rò rỉ outcome tương lai ở Tier 1/2 & Step 5.5; `UpdateMarketState` truyền `barIndex=0` làm chết 2/4 trạng thái; Tier 3 phóng đại $N_{\text{eff}}$. |
| **M08** | **Hiệu chuẩn Brier & Kiểm định Walk-Forward**<br>[Include/QuantEdge/Engine/CalibrationEngine.mqh](../Include/QuantEdge/Engine/CalibrationEngine.mqh), [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh) | 1 | 2 | **3.0** | Khi `g_signalCount >= 625`, lỗi so sánh chỉ số `splitIndex >= g_outcomeCount` (cap 500) tắt vĩnh viễn Walk-Forward & IC; LCG `seed % 2` luân phiên `0,1,0,1` làm hỏng p-value; thưởng `+5` điểm khi mẫu OOS quá nhỏ. |
| **M09** | **AI / XGBoost Inference, Logger CSV & Python Trainer**<br>[Include/QuantEdge/AI/XGBModel.mqh](../Include/QuantEdge/AI/XGBModel.mqh), [Include/QuantEdge/AI/XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh), [Include/QuantEdge/Data/SignalLogger.mqh](../Include/QuantEdge/Data/SignalLogger.mqh), [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py) | 3 | 1 | **1.5** | 100% nút split trong `XGBModels.bin` có `feature_index = -1` (trả về `0.0` ngay tại gốc); thiếu `base_score` logit (lệch ~20 điểm %); 3 feature bị tráo nghĩa/đơn vị giữa train và serve; purge theo hàng thay vì thời gian đóng nhãn. |
| **M10** | **Khuyến nghị Giao dịch, Virtual Tracker & Giao tiếp EA**<br>[Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L770-L970), [Include/QuantEdge/Engine/VirtualTradeTracker.mqh](../Include/QuantEdge/Engine/VirtualTradeTracker.mqh), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L873-L1090) | 2 | 2 | **3.0** | `BufferTP3` trên MT4 ngược chiều series làm EA luôn đọc `TP3 = 0` qua `iCustom`; GV thiếu Timeframe & ghi rời rạc 13 biến; truyền hai cỡ mẫu khác nhau (`totalSamples` vs `nEffT1+nEffT2`) làm EA vào lệnh nhưng Panel báo `WAIT`; click mũi tên cũ phá dữ liệu Virtual Tracker. |
| **TỔNG** | **Điểm Trung Bình Toàn Pipeline (Weighted Quant Readiness)** | **14** | **20** | **3.6 / 10** | **Chưa đủ điều kiện tin cậy thống kê để phân bổ vốn dựa trên xác suất/EV/XGB hiện tại; cần khóa và sửa tính nhân quả + hợp đồng dữ liệu trước.** |

---

## 2. Kiến Trúc Luồng Dữ Liệu & Ma Trận Lan Truyền Lỗi (In/Out Propagation)

### 2.1. Sơ đồ luồng tín hiệu và điểm phát tán lỗi giữa các module

```mermaid
flowchart TD
    M01["M01: Sampling & GMT Norm<br/>(OHLC, Time, NormH4/D1)"] -->|"CRIT: Lộ 2-3h tương lai H4/D1<br/>MAJ: Sai DST lệch phiên"| M02["M02: RSICore & Swings<br/>(g_rawRSI, Green/Red/Orange/BB)"]
    M02 -->|"MAJ: InpUseRegimeFilter=false<br/>tắt DetectMarketRegime"| M03["M03: SignalDetector & Cases 1-9<br/>(caseNumber, isBuy, angleZ)"]
    M03 -->|"MAJ: Veto Case 6 che mất case khác<br/>Cooldown phụ thuộc InpMaxBars"| M04["M04: Entry, SL/TP, EV-Opt & Zones<br/>(entry, sl, tp1..3, g_entryZones)"]
    M05["M05: Context (MTF, DXY, US10Y,<br/>ADX, MACD, SpreadRegime)"] -->|"CRIT: spreadRatio = curATR/avgATR<br/>CRIT: MTF đóng băng ở tick mở HTF"| M07["M07: ProbabilityEngine<br/>(probTP1..3, probSL, nEff, survival)"]
    M04 -->|"CRIT: SL/TP mang thông tin tương lai<br/>& ngược phân vị MFE 22%"| M06["M06: Outcome Sim & SessionStats<br/>(g_outcomes, g_sessionStats, .bin)"]
    M04 -->|"slDist, tp1Dist quyết định R:R"| M07
    M06 -->|"CRIT: totalPerCase cộng dồn bậc 2<br/>MAJ: avgBarsToTP1 tràn tới 59 bars"| M07
    M06 -->|"g_outcomes (cap 500)"| M08["M08: Calibration & WalkForward<br/>(Brier, isRobust, IC, p-value)"]
    M08 -->|"CRIT: Tắt WF & IC khi sig >= 625<br/>MAJ: Thưởng +5 điểm khi OOS < 15"| M07
    M07 -->|"CRIT: Drift giả +1/-2 ATR<br/>MAJ: Tier 3 thổi phồng totalSamples"| M10["M10: Recommendation, Buffers 5..25,<br/>GV Bridge & VirtualTracker -> EA"]
    M05 -->|"CRIT: Sai nghĩa MTF/D1/Spread"| M09["M09: SignalLogger & XGBoost<br/>(CSV, XGBModels.bin, xgbProb)"]
    M09 -->|"CRIT: fi=-1 tại gốc & thiếu base_score"| M07
    M08 -->|"wfScore (+5 / -10)"| M10
```

### 2.2. Bảng ma trận ảnh hưởng In/Out liên module (Cross-Module Dependency Impact)

| Module Nguồn | Đầu ra bị nhiễm lỗi (Corrupted Output) | Module Đích Tiêu Thụ | Mức Độ Ảnh Hưởng | Cơ chế gây hại tại Module Đích |
|:--|:--|:--|:--:|:--|
| **M01** | `g_normRSI[]`, `g_normD1RSI[]`, `GetUTCHour()`, `GetUTCDatetime()` | **M02, M03, M05, M06, M07, M09** | **CRITICAL** | Làm `g_rawRSI` trên H4/D1 và slot MTF H4/D1 chứa giá đóng cửa của 2–3 giờ tương lai; phân loại nhầm `sessionBlock` trong tuần chuyển giao DST khiến cổng chặn phiên Case 6 và trọng số tương đồng phiên (`S5`) sai lệch. |
| **M02** | `DetectMarketRegime() -> 0` (do mặc định `InpUseRegimeFilter=false`), `angleStrength` | **M04, M07, M09** | **MAJOR** | Vô hiệu hóa phân tầng Trend/Range trong `MeasureEdgeFromHistory` (Phase 1), khóa chết `STATE_TRENDING` trong `UpdateMarketState`, và làm feature `D1_TREND` đưa vào XGBoost tại MQL luôn bằng `0`. |
| **M03** | Chuỗi sự kiện `SignalResult` (`g_signals[]`) | **M04, M06, M07, M08, M09, M10** | **MAJOR** | Veto phiên đặt sau chuỗi `if-else` ưu tiên làm biến mất các mẫu Case 2/4/1/5/7/8 khi trùng điều kiện Case 6 ở phiên Á/LateNY, gây thiên lệch chọn mẫu (selection bias) cho toàn bộ thống kê Tier 1/2 và CSV train. |
| **M04** | `entryPrice`, `stopLoss`, `takeProfit1..3`, `g_entryZones[]` | **M06, M07, M09, M10, EA** | **CRITICAL** | Mức SL/TP là biên định nghĩa nhãn thắng/thua (`OUTCOME`), tỷ lệ $R:R$, kỳ vọng toán học $\text{EV}$, cỡ lot theo rủi ro và vùng DCA/Pullback. Khi SL/TP bị tối ưu sai và rò rỉ MFE tương lai, mọi nhãn huấn luyện và xác suất phía sau đều mất giá trị thực thi. |
| **M05** | `g_spreadRegime.spreadRatio`, `g_mtfData[]`, `g_intermarket`, `g_us10y`, `IsInEconBlackout()` | **M07, M09, M10, EA** | **CRITICAL** | `spreadRatio` giả hiệu (`curATR/avgATR`) ép `g_marketState` sang `STATE_VOLATILE` (nhân `0.80` vào `adjustedEdge`), trừ oan điểm `GetTradeRecommendation` khi có nến breakout và ghi sai feature `SPREAD_RATIO` vào CSV/XGB. `US10Y` CFD trái phiếu bơm ngược dấu $\pm 2\%$ edge. |
| **M06** | `g_sessionStats.totalPerCase[][]`, `simCachedTP/BTR`, `g_outcomes[]`, file `.bin` | **M04, M07, M08, M09** | **CRITICAL** | `totalPerCase` cộng dồn bậc hai kích hoạt sớm Step 5.6; `btr` đếm lố tới 59 nến làm tham số $\lambda_{\text{TP}}$ của phân rã Weibull (Step 5.7) sai gấp 3–10 lần; hai quy tắc SL/TP cùng nến tạo hai bộ nhãn trái ngược giữa Tier 1/2 và Brier/Session/CSV. |
| **M07** | `g_currentProb.probTP1..3`, `totalSamples`, `nEffT1/T2`, `MeasureEdgeFromHistory()` | **M04, M08, M09, M10, EA** | **CRITICAL** | `MeasureEdgeFromHistory` cấp `edge ≈ 0.60` giả cho cả `SLTPOptimizer` (M04), `CalculateEntryZones` (M04) và `theoTP1` (M07). `totalSamples` bị bơm phồng bởi các nến chồng lấn ở Tier 3 giúp tín hiệu vượt rào cản `minReqSamples` lúc khởi tạo. |
| **M08** | `g_walkForward.isRobust`, `oosSamples`, `infoCoeff`, `g_brierCaseScore[]` | **M07, M09, M10** | **CRITICAL** | Khi `g_signalCount >= 625`, `CalculateWalkForwardMetrics` thoát sớm với `isRobust = true, infoCoeff = 0`, tắt hoàn toàn cảnh báo overfit (`-10` điểm), tắt điều chỉnh góc IC ở M07 và ghi `WF_ROBUST=1` sai sự thật vào dữ liệu train M09. |
| **M09** | `XGBModels.bin`, `xgbProbTP1`, `signals/scoring/outcomes_*.csv` | **M07, M10, EA** | **CRITICAL** | Khi bật `PROB_XGBOOST` hoặc `PROB_ENSEMBLE`, mô hình bị cụt ở nút gốc (`fi = -1`) và thiếu `base_score` trả về xác suất sai lệch hoàn toàn, trực tiếp làm hỏng `probTP1`, `EV`, `RecLevel` và quyết định vào lệnh của EA. |
| **M10** | `BufferTP3` (buf 25), `BufferRec*`, `QE_Sig*` GVs, `g_virtualPositions[]` | **EA, Nghiên cứu Backtest** | **CRITICAL** | EA trên MT4 đọc `BufferTP3` qua `iCustom` luôn nhận `0`; chạy đa chart cùng symbol trên live làm EA khung M15 khớp nhầm tín hiệu/SL/TP của khung M5 qua GV; click chuột lên mũi tên cũ phá hủy thống kê `virtual_trades_*.csv`. |

---

## 3. Phân Tích Chi Tiết Từng Module (Code Evidence, Cơ Chế & Giải Pháp Đo Lường Được)

---

### Module M01: Lấy Mẫu Dữ Liệu, Timezone & Chuẩn Hóa Nến GMT (Điểm: **4.0 / 10**)
- **Files:** [Include/QuantEdge/Signal/CandleNormalize.mqh](../Include/QuantEdge/Signal/CandleNormalize.mqh), [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L15-L291), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L233-L239)
- **Hợp đồng In/Out:**
  - *Input:* Dữ liệu H1 qua `CopyRates(_Symbol, TFPeriod(TF_H1), 0, h1Count, h1r)`, `TimeCurrent()`, `TimeGMT()`, `AccountServer()`, `InpGMTNormalize`, `InpForceGMTOffset`.
  - *Output:* Chuỗi nến tổng hợp `g_normH4[]`, `g_normRSI[]`, `g_normD1[]`, `g_normD1RSI[]`, giờ UTC `GetUTCHour()`, `GetUTCDatetime()`, `NormalizeCandleToUTC()`.

#### [CRIT-M01-1] Rò rỉ tương lai 2–3 giờ & Repaint trên nến đã đóng khi chuẩn hóa H4/D1 về GMT+0
- **Code Evidence:**
  - [Include/QuantEdge/Signal/CandleNormalize.mqh](../Include/QuantEdge/Signal/CandleNormalize.mqh#L258): `datetime target = GetGMT0_H4Boundary(brokerBarTime + 3*3600, gmtOff);`
  - [Include/QuantEdge/Signal/CandleNormalize.mqh](../Include/QuantEdge/Signal/CandleNormalize.mqh#L404-L405): `datetime utcTime = brokerBarTime + 12*3600 - gmtOff * 3600; datetime target = utcTime - (utcTime % 86400);`
  - [Include/QuantEdge/Signal/CandleNormalize.mqh](../Include/QuantEdge/Signal/CandleNormalize.mqh#L106) & [L145-L184](../Include/QuantEdge/Signal/CandleNormalize.mqh#L145-L184): Dùng một `gmtOff` tĩnh hiện tại cho toàn bộ ~2.080 nến H1 lịch sử (~120 ngày), kể cả nến H1 đang chạy `i = 0`.
  - Điểm tiêu thụ: [Include/QuantEdge/Signal/RSICore.mqh](../Include/QuantEdge/Signal/RSICore.mqh#L28-L41) và [Include/QuantEdge/Engine/MTFEngine.mqh](../Include/QuantEdge/Engine/MTFEngine.mqh#L87).
- **Cơ chế toán học & Ví dụ số:**
  - Xét broker chuẩn EET mùa đông (`gmtOff = +2`). Nến H4 của broker mở lúc `00:00` giờ server (`22:00 UTC` hôm trước) và **đóng lúc `04:00` giờ server (`02:00 UTC`)**. Tín hiệu phát sinh và khớp lệnh tại `open[i+1]` lúc `04:00` giờ server (`02:00 UTC`).
  - Khi tính `g_rawRSI[i]` cho nến H4 `00:00` vừa đóng, `GetNormH4Shift(00:00)` cộng `+3h` thành `03:00` server (`01:00 UTC`), rồi làm tròn xuống boundary **`00:00 UTC`**.
  - Thế nhưng nến H4 chuẩn hóa `00:00 UTC` trong `g_normH4[]` được gộp từ 4 cây nến H1: `00:00, 01:00, 02:00, 03:00 UTC` — tức là **`02:00 -> 06:00` giờ server**!
  - Hệ quả kép:
    1. **Khi backtest hoặc `fullRecalc` lịch sử:** Giá đóng cửa của nến `00:00 UTC` là giá lúc **`06:00` giờ server — nhìn trước tương lai đúng 2 tiếng** (hoặc 1–3 tiếng tùy `gmtOff`) sau khi lệnh đã vào lúc `04:00`! Tương tự trên D1, `brokerBarTime + 12h - 2h` ánh xạ nến D1 `[22:00 UTC trước -> 22:00 UTC nay]` vào nến UTC `[00:00 -> 24:00 UTC nay]`, nhìn trước **2 tiếng tương lai (`22:00 -> 24:00 UTC`)**.
    2. **Khi chạy live:** Tại thời điểm `04:00` server (`02:00 UTC`), nến `00:00 UTC` mới chỉ có 2 cây H1 (`00:00` và `01:00 UTC`). Hai tiếng sau (lúc `06:00` server), 2 cây H1 tiếp theo hoàn tất sẽ thay đổi `g_normH4[].close` và **repaint lại giá trị RSI của cây nến H4 đã đóng**!
- **Giải pháp:**
  - Tại thời điểm đóng của bất kỳ nến broker `brokerBarClose = brokerBarTime + Period() * 60`, chỉ được phép đọc cây nến chuẩn hóa UTC **đã đóng hoàn toàn** tại hoặc trước `brokerBarClose`, hoặc tính chuỗi Wilder RSI trượt theo từng bước H1 (`rolling 4-bar H1 synthetic close` kết thúc đúng tại `brokerBarClose - 3600`) để vừa đồng nhất giữa mọi broker tại cùng mốc UTC vừa đảm bảo 100% không nhìn trước tương lai và không repaint.
  - Tính `gmtOff` theo từng mốc lịch sử `h1Time` thay vì dùng một hằng số `GetBrokerGMTOffset()` hiện tại cho 120 ngày.
- **Kiểm chứng đo lường được:**
  - *Causality Replay Test:* Cắt chuỗi H1 tại đúng `T = 04:00` server, ghi nhận `g_rawRSI[rates_total-2]`. Nạp thêm 2 cây H1 (`04:00`, `05:00` server) và gọi `fullRecalc`. Sai số tuyệt đối của `g_rawRSI` tại bar `00:00` server phải bằng `0.000000` (hiện tại lệch tới vài điểm RSI khi giá biến động mạnh trong 2h sau đó).

#### [MAJ-M01-2] Sai công thức lịch DST Châu Âu và xung đột giữa hai hàm đổi giờ UTC
- **Code Evidence:**
  - [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L135-L141):
    ```mql4
    if(month == 3 && day >= 25 && dow == 0) return(3);
    if(month == 10 && day < 25)             return(3);
    if(month == 10 && day >= 25 && dow > 0) return(3);
    ```
  - [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L193-L213): `GetUTCHour()` trừ `GetBrokerGMTOffset()` (offset của thời điểm *hiện tại*), trong khi `GetUTCDatetime()` luôn trừ `GuessEUBrokerOffset(localTime)` (bỏ qua cả `InpForceGMTOffset` lẫn các sàn GMT+0 như Exness/OANDA!).
- **Cơ chế lỗi:**
  - Giả sử Chủ nhật cuối tháng 3 rơi vào ngày `25/03` (`dow = 0`, đổi sang `UTC+3`). Sang Thứ Hai `26/03` đến Thứ Bảy `31/03` (`day >= 25`, `dow = 1..6`), điều kiện `dow == 0` **sai**, hàm trả về `2` (giờ mùa đông!) rồi tới `01/04` mới nhảy lại lên `3`.
  - Ngược lại vào tháng 10: Chủ nhật `25/10` (`dow = 0`) trả về `2` (đã hết DST), nhưng từ Thứ Hai `26/10` đến Thứ Bảy `31/10` (`dow > 0`), dòng 139 lại trả về `3` (bật ngược lại DST!).
  - Trên sàn Exness (`GMT+0`), `GetUTCHour()` trả giờ đúng (`offset = 0`), nhưng `StoreSignal` gọi `NormalizeCandleToUTC` -> `GetUTCDatetime` lại trừ cứng `2` hoặc `3` tiếng!
- **Giải pháp:**
  - Ngày Chủ nhật cuối cùng của tháng 3/tháng 10 có công thức chính xác theo ngày và thứ: `int lastSunday = 31 - ((dow + 31 - day) % 7);`. Trong tháng 3: DST bật khi `day > lastSunday || (day == lastSunday && hour >= 2)`. Trong tháng 10: DST bật khi `day < lastSunday || (day == lastSunday && hour < 3)`.
  - Hợp nhất `GetUTCHour()` và `GetUTCDatetime()` qua cùng một hàm `GetHistoricalBrokerGMTOffset(datetime dt)` tôn trọng `InpForceGMTOffset` và loại timezone của broker (`GMT+0` vs `EET` vs `US DST`).
- **Kiểm chứng đo lường được:**
  - Unit test toàn bộ 24h × 365 ngày cho cả năm nhuận và năm thường (ví dụ 2024, 2025, 2026): `GetUTCHour(t)` phải khớp 100% với `TimeHour(GetUTCDatetime(t))` ở mọi giờ trong năm (0/8.760 giờ bất nhất).

---

### Module M02: Toán Học RSI Cốt Lõi, Swing & Angle/Regime (Điểm: **7.5 / 10**)
- **Files:** [Include/QuantEdge/Signal/RSICore.mqh](../Include/QuantEdge/Signal/RSICore.mqh), [Include/QuantEdge/Core/MathUtils.mqh](../Include/QuantEdge/Core/MathUtils.mqh#L24-L52), [Include/QuantEdge/Signal/SwingDetection.mqh](../Include/QuantEdge/Signal/SwingDetection.mqh), [Include/QuantEdge/Analysis/MarketRegime.mqh](../Include/QuantEdge/Analysis/MarketRegime.mqh)
- **Hợp đồng In/Out:**
  - *Input:* `g_rawRSI[]` (Wilder RSI 14), `high[]`, `low[]` (forward-indexed `0..rates_total-1`).
  - *Output:* `BufferGreen` ($\text{SMA}_2$), `BufferRed` ($\text{SMA}_7$), `BufferOrange` ($\text{SMA}_{34}$), `BufferBBUpper/Lower` ($\text{Orange} \pm 1.685 \cdot \sigma_{34}$, kẹp trong $[0,100]$), cặp chỉ số `swingNew/swingOld`, `angleStrength`, `DetectMarketRegime()`.
- **Điểm mạnh đã xác minh bằng code:** `CalculateSMA` ([Include/QuantEdge/Core/MathUtils.mqh](../Include/QuantEdge/Core/MathUtils.mqh#L24-L35)), `CalculateStdDev` ([L40-L52](../Include/QuantEdge/Core/MathUtils.mqh#L40-L52)) và `FindTwoSwingLows/Highs` ([Include/QuantEdge/Signal/SwingDetection.mqh](../Include/QuantEdge/Signal/SwingDetection.mqh#L16-L72)) hoàn toàn không nhìn trước tương lai (`searchEnd = barIndex - depth`, nhánh phải `right = i + d <= barIndex`).

#### [MAJ-M02-1] Hai công thức ngưỡng góc thích nghi bất nhất & Cờ `InpUseRegimeFilter=false` âm thầm tắt nhận diện Regime toàn hệ thống
- **Code Evidence:**
  - [Include/QuantEdge/Signal/RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh#L43) lọc tín hiệu bằng `GetNormalizedAngleThreshold` ([Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L296-L312)): `0.7 * MathMax(sd * 1.5, 2.0) + 0.3 * InpAngleThreshold`.
  - [Include/QuantEdge/Signal/RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh#L112) tính feature `angleZ` bằng `CalculateAngleStrength` ([Include/QuantEdge/Analysis/MarketRegime.mqh](../Include/QuantEdge/Analysis/MarketRegime.mqh#L50-L100)): chia biến thiên **2 nến** `|Green[i] - Green[i-2]|` cho `GetAdaptiveAngleThreshold` = `MathMax(stddev * 1.5, 2.0)` (trong đó `stddev` là độ lệch chuẩn biến thiên **1 nến** `green[idx] - green[idx-1]`, không nhân $\sqrt{2}$ và không pha `0.3 * InpAngleThreshold`).
  - [Include/QuantEdge/Core/Config.mqh](../Include/QuantEdge/Core/Config.mqh#L102): `input bool InpUseRegimeFilter = false;` kết hợp với [Include/QuantEdge/Analysis/MarketRegime.mqh](../Include/QuantEdge/Analysis/MarketRegime.mqh#L16): `if(!InpUseRegimeFilter) return(0);`.
- **Cơ chế & Tác động lan truyền:**
  - Vì `InpUseRegimeFilter` nằm trong nhóm `"Signal Quality"` (vốn là nhóm input lọc tín hiệu cũ đã chết) và mặc định bằng `false`, hàm `DetectMarketRegime()` **luôn trả về `0` ở mọi nơi gọi nó**: làm tê liệt hoàn toàn nhánh phân tách Trend/Range của `MeasureEdgeFromHistory` Phase 1 ([Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L514)), khóa chết `STATE_TRENDING` trong `UpdateMarketState` ([Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L698)), và làm slot feature 13 của XGBoost ([Include/QuantEdge/AI/XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh#L53)) luôn bằng `0`!
  - Trong `CalculateAngleStrength`, chia `|Green[i] - Green[i-2]|` cho `1.5 * sd_1bar` làm giá trị "Z-score" không phải Z-score chuẩn ($\sigma_{2\text{-bar}} \approx \sqrt{2..4}\,\sigma_{1\text{-bar}}$ do `Green` là $\text{SMA}_2$ có tự tương quan bậc 1 dương), làm lệch ngưỡng `Z >= 1.5` ở Tier 3 và Step 3.
- **Giải pháp:**
  - Tách riêng hàm đo trạng thái thị trường `ComputeMarketRegime(...)` (luôn hoạt động cho thống kê/feature) khỏi cờ cổng lọc tín hiệu `InpUseRegimeFilter`.
  - Chuẩn hóa Z-score góc bằng đúng độ lệch chuẩn mẫu của biến thiên 2 nến $\Delta_2 G_t = G_t - G_{t-2}$ trên cửa sổ 20–50 nến: $Z_t = |\Delta_2 G_t| / \max(\hat{\sigma}_{\Delta_2 G}, \epsilon)$, dùng thống nhất cho cả cổng lọc góc và feature `angleStrength`.
- **Kiểm chứng đo lường được:**
  - Trên chuỗi 5.000 nến M15, kiểm tra phân phối $Z_t$ phải có trung vị và độ lệch chuẩn ổn định ($\text{SD}(Z) \approx 1.0$ trên toàn bộ các nến giao cắt), và `ComputeMarketRegime` phải trả tỷ lệ nến `trend != 0` khác 0% ngay cả khi `InpUseRegimeFilter = false`.

---

### Module M03: Phát Hiện Tín Hiệu, Phân Loại Case 1–9 & Bộ Lọc Chất Lượng (Điểm: **5.5 / 10**)
- **Files:** [Include/QuantEdge/Signal/SignalDetector.mqh](../Include/QuantEdge/Signal/SignalDetector.mqh), [Include/QuantEdge/Signal/RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh), [Include/QuantEdge/Signal/SignalCases.mqh](../Include/QuantEdge/Signal/SignalCases.mqh), [Include/QuantEdge/Core/TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh), [Include/QuantEdge/Engine/SignalEngine.mqh](../Include/QuantEdge/Engine/SignalEngine.mqh), [Include/QuantEdge/Analysis/VolumeAnalysis.mqh](../Include/QuantEdge/Analysis/VolumeAnalysis.mqh), [Include/QuantEdge/Analysis/VolatilityAnalysis.mqh](../Include/QuantEdge/Analysis/VolatilityAnalysis.mqh), [Include/QuantEdge/Analysis/SessionFilter.mqh](../Include/QuantEdge/Analysis/SessionFilter.mqh)
- **Hợp đồng In/Out:**
  - *Input:* `BufferGreen/Red/Orange/BBUpper/BBLower`, `high[]`, `low[]`, `time[]`, `g_cfgCaseEnabled[]`, `g_cfgCooldownBars`.
  - *Output:* `SignalResult` (`caseNumber` 0..9, `isBuy`, `indicatorValue`, `angleStrength`, `confidence`).

#### [MAJ-M03-1] Cổng chặn phiên của Case 6 đặt *sau* chuỗi ưu tiên làm che khuất (masking) các Case hợp lệ khác
- **Code Evidence:** [Include/QuantEdge/Signal/RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh#L54-L106).
- **Cơ chế lỗi:**
  - Chuỗi ưu tiên xét `6 → 2 → 4 → 3 → 1 → 5 → 7 → 8 → 9` với điều kiện `buySignal == 0 && sellSignal == 0` ở mỗi nhánh.
  - Tại phiên Asian (`_sb == 0`) hoặc LateNY (`_sb == 3`), nếu nến `i` thỏa đồng thời **Case 6** (ưu tiên 1) và **Case 2 (Phân kỳ)** hoặc **Case 8 (Giao cắt góc mạnh)**, dòng 56 gán `buySignal = 6`, khiến tất cả các nhánh Case 2..9 phía dưới bị bỏ qua. Sau đó dòng 101–106 kiểm tra `InpHardCase6Asian` và xóa `buySignal = 0; sellSignal = 0` — **hủy luôn tín hiệu Case 2/8 lẽ ra hoàn toàn hợp lệ trong phiên đó**.
- **Giải pháp:** Đưa điều kiện phiên vào ngay cổng kích hoạt của Case 6 trước khi xét chuỗi ưu tiên:
  `bool case6Allowed = !((InpHardCase6Asian && _sb == 0) || (InpHardCase6LateNY && _sb == 3));` rồi xét `if(GetActiveCaseEnabled(6) && case6Allowed && ...)`.
- **Kiểm chứng đo lường được:** Quét lại lịch sử XAUUSD M15 1 năm với log bitmask 9 cases độc lập trước và sau dispatcher; đếm số bar có `(mask & (1<<6)) != 0` trong phiên Asian/LateNY đồng thời có `(mask & ~(1<<6)) != 0` — sau khi sửa, 100% các bar này phải rơi xuống đúng case ưu tiên kế tiếp thay vì trả về `0`.

#### [MAJ-M03-2] Điều kiện giao cắt kép làm chết nhánh xác nhận trễ 2 nến của `ConfirmedCrossUp/Down` (Case 8 & Case 9)
- **Code Evidence:** [Include/QuantEdge/Signal/RSIStrategy.mqh](../Include/QuantEdge/Signal/RSIStrategy.mqh#L36-L37), [L91-L97](../Include/QuantEdge/Signal/RSIStrategy.mqh#L91-L97) kết hợp với [Include/QuantEdge/Signal/SignalCases.mqh](../Include/QuantEdge/Signal/SignalCases.mqh#L248-L264).
- **Cơ chế lỗi:** `ConfirmedCrossUp(i)` kiểm tra `(BufferGreen[i-1] <= BufferRed[i-1]) || (BufferGreen[i-2] <= BufferRed[i-2])` để bắt nến xác nhận thứ 2 sau giao cắt. Nhưng `RSIStrategy.mqh:91,96` lại chặn ngoài bằng `if(greenCrossUp && ...)` (bắt buộc `BufferGreen[i-1] <= BufferRed[i-1]` và `BufferGreen[i] > BufferRed[i]`), biến vế `BufferGreen[i-2] <= BufferRed[i-2]` (khi bar `i-1` đã vượt nhẹ nhưng chưa đủ góc, đến bar `i` mới bứt phá đủ `strongAngleUp`) thành **dead-branch không bao giờ chạy được**.
- **Giải pháp:** Bỏ điều kiện `greenCrossUp` thừa ở ngoài nhánh Case 8/9 trong `RSIStrategy.mqh` (vì `ConfirmedCrossUp` đã kiểm tra giao cắt + tăng tốc `Green[i] > Green[i-1]`), đồng thời kiểm tra `!ConfirmedCrossUp(i-1)` hoặc dựa vào cooldown để không bắn trùng 2 nến liên tiếp.
- **Kiểm chứng đo lường được:** Tạo vector test tổng hợp gồm chuỗi `Green = [40, 41.2, 46.5]`, `Red = [41, 41.0, 42.0]` (bar `i-1` vượt 0.2 điểm chưa đủ góc, bar `i` tăng vọt +5.3 điểm đủ `strongAngleUp`): Case 8 phải bắt được tín hiệu tại bar `i`.

#### [MAJ-M03-3] Toàn bộ `SignalEngine.mqh` và 8 tham số Input lọc chất lượng là Dead-Code ("Placebo Inputs")
- **Code Evidence:**
  - Kiểm tra tham chiếu trên toàn bộ mã nguồn: `InpMinSignalScore` (0 nơi đọc), `InpEnableCase0` (0 nơi đọc), `InpStrictDuplicate` (0 nơi đọc), `InpMinMTFAgreement` (0 nơi đọc); `GetActiveMinScore()` và `GetActiveMinMTFAgree()` trong [Include/QuantEdge/Core/TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh#L238-L240) được tinh chỉnh tỉ mỉ theo từng khung (`55.0`, `50.0`, `45.0`...) nhưng **0 nơi gọi**.
  - `CalculateSignalScore` trong [Include/QuantEdge/Engine/SignalEngine.mqh](../Include/QuantEdge/Engine/SignalEngine.mqh#L21) (cùng `VolumeAnalysis.mqh`, `SessionFilter.mqh`, `GetVolatilityConfirmation` và các cờ `InpUseVolumeFilter`, `InpUseVolatFilter`, `InpUseSessionFilter`) **không bao giờ được gọi** (bản thân dòng 75 của `SignalEngine.mqh` còn truyền nhầm non-series `barIndex` vào `GetADXScore(barShift)`!).
- **Tác động Quant:** Gây rủi ro nghiêm trọng trong nghiên cứu & tối ưu hóa (backtest/walk-forward optimization): trader hoặc script tối ưu thay đổi `InpMinSignalScore`, `InpMinMTFAgreement`, `InpUseVolumeFilter`... tưởng rằng đang lọc tín hiệu nhưng thực chất chạy lại những bản backtest giống hệt nhau 100%.
- **Giải pháp:** Xóa hoặc ẩn hoàn toàn các input không đấu nối khỏi `Config.mqh` / `TFConfig.mqh`; nếu muốn giữ cổng lọc MTF tối thiểu hoặc lọc trùng chiều (`InpStrictDuplicate`), phải đấu nối trực tiếp vào `SignalDetector_Detect` hoặc `GetTradeRecommendation` và viết test xác nhận thay đổi số lượng tín hiệu.
- **Kiểm chứng đo lường được:** Mọi `input` khai báo trong `Config.mqh` (trừ chuỗi tiêu đề nhóm `inp_grp_*`) phải có $\ge 1$ đường thực thi sống (reachable call graph từ `OnInit`/`OnCalculate`/`OnChartEvent`) và có ít nhất 1 test A/B chứng minh đầu ra thay đổi khi bật/tắt input đó.

#### [MAJ-M03-4] Độ nhạy pha Cooldown theo `InpMaxBars` & Repaint Buffer trên nến đang hình thành (`shift = 0`)
- **Code Evidence:** [Include/QuantEdge/Signal/SignalDetector.mqh](../Include/QuantEdge/Signal/SignalDetector.mqh#L28-L37) và [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L511-L529).
- **Cơ chế lỗi:**
  - Tại `SignalDetector.mqh:33`, điều kiện neo ổn định `if(InpMaxBars > 500 && ...)` **không bao giờ kích hoạt ở cấu hình mặc định** (`InpMaxBars = 500` tại `Config.mqh:86`). Khi cửa sổ quét dịch đi 1 nến lúc `fullRecalc` (ví dụ đổi TF rồi quay lại), điểm bắt đầu `sigStart` dịch chuyển làm lệch pha chuỗi `i - lastBar < _cooldown`, có thể làm cả một chuỗi tín hiệu gần nhau đảo vị trí nến phát sinh!
  - Tại `QuantEdge_RSI.mq4:513-514`, nến chưa đóng `isCurrentBar` (`i == rates_total - 1`, tức `shift = 0`) vẫn được ghi `BufferBuySignal[i]` / `BufferSellSignal[i]` — nếu một EA bên ngoài đọc `shift = 0`, tín hiệu sẽ repaint liên tục trong nến.
- **Giải pháp:** Neo pha cooldown theo mốc thời gian cố định hoặc chỉ reset khi khoảng cách thời gian vượt ngưỡng độc lập với `InpMaxBars`; thêm tùy chọn tách riêng cảnh báo `[FORMING]` mà không ghi vào `BufferBuySignal[rates_total-1]` (hoặc ghi rõ trong tài liệu buffer 5/6 chỉ hợp lệ tại `shift >= 1`).
- **Kiểm chứng đo lường được:** Chạy `fullRecalc` với `InpMaxBars = 500` và `InpMaxBars = 1500` trên cùng lịch sử; tập tín hiệu trong 450 nến cuối cùng phải trùng khớp $\ge 99\%$ timestamp.

---

### Module M04: Giá Entry, Động Cơ SL/TP, EV Optimizer & Hệ Thống Entry Zones (Điểm: **2.5 / 10**)
- **Files:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L535-L575), [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh), [Include/QuantEdge/Engine/SLTPOptimizer.mqh](../Include/QuantEdge/Engine/SLTPOptimizer.mqh)
- **Hợp đồng In/Out:**
  - *Input:* `open[i+1]`, `close[i]`, `high[]`, `low[]`, `iATR`, `edge` từ `MeasureEdgeFromHistory`, `g_outcomes[].mae`, cấu hình `TFConfig`.
  - *Output:* `BufferEntry` (7), `BufferSL` (8), `BufferTP1` (9), `BufferTP2` (10), `BufferTP3` (25), `SignalData.{entryPrice, stopLoss, takeProfit1..3}`, `g_entryZones[0..4]`.

#### [CRIT-M04-1] Hàm mục tiêu EV trong `SLTPOptimizer` không bị chặn trên, lồi chặt (Strictly Convex) và làm thuật toán Newton bước ngược về Cực Tiểu
- **Code Evidence:**
  - Mặc định bật sẵn: `InpSLTPMode = SLTP_EV_OPTIMIZED` ([Include/QuantEdge/Core/Config.mqh](../Include/QuantEdge/Core/Config.mqh#L150)).
  - [Include/QuantEdge/Engine/SLTPOptimizer.mqh](../Include/QuantEdge/Engine/SLTPOptimizer.mqh#L16-L21) & [L40-L64](../Include/QuantEdge/Engine/SLTPOptimizer.mqh#L40-L64):
    ```mql4
    double p = CalculateRealMarketProbTP(edge, slDist, tpDist, atrVal);
    double rr = tpDist / MathMax(slDist, atrVal * 0.01);
    return(p * rr - (1.0 - p));
    ...
    double step = -dEV / d2EV;
    tDist += step;
    ```
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L555-L570): Gọi `OptimizeSLTP_EV` *sau* tất cả các bước kẹp `maxSLDist`, `minSLDist` và `_SCALP-HARD-CAP`.
- **Chứng minh toán học:**
  - Đặt $a = \text{slDist}/\text{ATR} > 0$, $b = \text{tpDist}/\text{ATR} > 0$, $\mu = 2\cdot\text{edge} - 1 > 0$ (nhánh tối ưu chạy khi `edge >= 0.50`, và thực tế `MeasureEdgeFromHistory` luôn trả `~0.55–0.60`), hệ số phạt thị trường $c = (1-\text{ftp})(1-\text{vcp})(1-\text{drag}) \in (0,1]$ không phụ thuộc vào $a, b$.
  - Khi đó hàm mục tiêu `_ComputeEV` có dạng đóng chính xác:
    $$\text{EV}(a, b) = c \cdot \frac{1 - e^{-2\mu a}}{a} \cdot \frac{a + b}{1 - e^{-2\mu(a+b)}} - 1$$
  - Xét hàm $f(x) = \frac{x}{1 - e^{-kx}}$ với $x = a + b > 0, k = 2\mu > 0$:
    $$f'(x) = \frac{e^{kx} - (1 + kx)}{e^{kx}(1 - e^{-kx})^2} > 0 \quad \forall x > 0, \qquad f''(x) = \frac{k e^{kx}\big[(kx - 2)e^{kx} + (kx + 2)\big]}{(e^{kx} - 1)^3} > 0 \quad \forall x > 0$$
  - **Kết luận giải tích:**
    1. Với mọi `edge > 0.50`, $\text{EV}(a, b)$ **tăng đơn điệu ngặt tới $+\infty$ khi $b \to +\infty$** (vì công thức Gambler's Ruin giả định chân trời thời gian vô hạn $T = \infty$, bỏ qua xác suất hết hạn nến!): **không tồn tại cực đại nội tại nào theo TP**.
    2. Vì đạo hàm bậc nhất $\text{dEV} > 0$ **VÀ** đạo hàm bậc hai $\text{d2EV} > 0$ (hàm **lồi**, không phải hàm lõm!), bước cập nhật Newton `step = -dEV / d2EV` **luôn mang dấu ÂM**, đẩy `tDist` lùi ngược về biên dưới `slDist` ($R:R = 1:1$, tức điểm **cực tiểu** EV trên miền $[a, 8a]$)! Đặc biệt ở nhánh `structurallyClipped` ([dòng 230–236](../Include/QuantEdge/Engine/SLTPOptimizer.mqh#L230-L236)), không có lưới nhân `1.15`, nên TP bị kéo thẳng về sát `1.08 * SL` đồng thời phá bỏ mọi trần `_SCALP-HARD-CAP` và `maxSLDist` đã kẹp trước đó!
- **Giải pháp:**
  - Thay xác suất chạm vô hạn `CalculateGamblersRuin` bằng **xác suất chạm trong chân trời hữu hạn $H$ nến** $P(\tau_{+b} < \min(\tau_{-a}, H))$ (dùng công thức chuỗi phản xạ Brownian hữu hạn $T = H$ với phương sai mỗi nến $\sigma^2 \approx \text{ATR}^2$, hoặc đường cong sinh tồn thực nghiệm $P_{\text{hit}}(b, H)$ từ MFE lịch sử). Khi có chân trời hữu hạn $H$, khi $b \gg \sqrt{H}\text{ATR}$ thì $P(\tau_{+b} \le H) \to 0$ nhanh như Gaussian $\exp(-b^2 / 2H)$, tạo ra **cực đại toàn cục lõm duy nhất và hữu hạn** cho $\text{EV}(b)$!
  - Thay Newton không ràng buộc độ cong bằng tìm kiếm Golden-Section / Brent trên đoạn bị chặn `[tpLoBound, tpHiBound]` (chỉ tốn ~12 lần gọi hàm, hội tụ đảm bảo 100% bất kể lồi/lõm), và áp lại trần an toàn `maxSLDist` / `_SCALP-HARD-CAP` sau bước tối ưu.
- **Kiểm chứng đo lường được:**
  - Viết unit test kiểm tra với mọi `edge` $\in [0.51, 0.65]$ và `slDist` $\in [0.5, 2.5]\text{ ATR}$: nghiệm `optTPDist` của bộ tối ưu phải thỏa $\text{EV}(\text{optTPDist}) \ge \max_{m \in \{0.5, 0.75, \dots, 3.0\}} \text{EV}(m \cdot \text{slDist}) - 10^{-4}$ (hiện tại `FindOptimalTP_Newton` thua điểm biên phải `tpHiBound` trong 100% trường hợp khi $c$ đủ lớn!).

#### [CRIT-M04-2] Rò rỉ thông tin tương lai trong ước lượng TP/SL động (`MeasureOptimalTPRatios` & `MeasureOptimalSLRatio`)
- **Code Evidence:**
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L480-L508): Comment thừa nhận `the barIndex arg is unused`, cache tĩnh `s_tpValid[]` chỉ phụ thuộc `(tf, totalBars)`.
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L533-L536): Quét mọi tín hiệu `s < splitIdx` miễn là `g_signals[s].barIndex + timeBasedMax < Bars` (không kiểm tra `< barIndex` của tín hiệu đang tính!), và Phase 2 ([L575-L583](../Include/QuantEdge/Engine/SLTP.mqh#L575-L583)) dùng `TimeCurrent()` & `Bars - InpMaxBars`.
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L671-L695): `MeasureOptimalSLRatio` quét toàn bộ `g_outcomes[]` không lọc `outcomeTime <= signalTime`.
- **Tác động lan truyền:** Khi tái tính lịch sử hoặc chạy backtest, một tín hiệu tại bar `i = 600` (trên chart 1.000 bars) được đặt mức SL/TP dựa trên phân phối MFE/MAE của các giao dịch xảy ra ở các bar `601..800` trong tương lai — sau đó chính mức SL/TP mang thông tin tương lai này lại được dùng để chấm thắng/thua cho bar `600` ở M06/M07!
- **Giải pháp:** Truyền mốc `asOfBar = barNS` vào cả `MeasureOptimalTPRatios` và `MeasureOptimalSLRatio`; chỉ cho phép mẫu `s` tham gia nếu `g_signals[s].barIndex + timeBasedMax <= barNS` (hoặc cắt ngang excursion tại `b < barNS`) và `g_outcomes[i].outcomeTime <= time[barNS]`.
- **Kiểm chứng đo lường được:** Tính `BufferSL[i], BufferTP1[i]` cho tín hiệu tại bar `T` khi chart kết thúc ở `T+1` so với khi chart có thêm 400 nến sau `T`: chênh lệch SL và TP1..3 phải bằng `0` point.

#### [MAJ-M04-3] Ngược chiều phân vị MFE (chọn mục tiêu xác suất trúng 22% nhưng tưởng là 78%) & Nhiễm MFE sau khi đã chạm SL
- **Code Evidence:**
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L614-L621):
    ```mql4
    ArraySort(moveRatios);
    tgt[0] = MathMax(0, MathMin((int)(moveCount*0.78), moveCount-1)); // was 0.50 (median) -> ~78% historical hit-rate
    tgt[1] = MathMax(0, MathMin((int)(moveCount*0.88), moveCount-1));
    tgt[2] = MathMax(0, MathMin((int)(moveCount*0.95), moveCount-1));
    ```
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L560-L571) & [L598-L608](../Include/QuantEdge/Engine/SLTP.mqh#L598-L608): Cập nhật `if(fav > maxFav) maxFav = fav;` *trước* khi kiểm tra `if(isBuy && bL <= sigSL) break;` trên cùng nến, và loại bỏ mọi mẫu có `maxFav == 0` (`if(maxFav > 0)`).
- **Cơ chế lỗi:**
  - `ArraySort(moveRatios)` trong MQL sắp xếp **tăng dần** (`moveRatios[0]` nhỏ nhất, `moveRatios[N-1]` lớn nhất). Để có **78% tỷ lệ chạm lịch sử** ($P(\text{MFE} \ge \text{TP}_1) = 0.78$), phải lấy **phân vị thứ 22** (`index = 0.22 * moveCount`)! Việc lấy `0.78 * moveCount` chọn **phân vị thứ 78** — nghĩa là **78% số lệnh lịch sử KHÔNG chạm tới TP1 (chỉ 22% chạm TP1, 12% chạm TP2, 5% chạm TP3)** — ngược hoàn toàn với comment ngay trên dòng đó!
  - Việc cộng `bH - sigEntry` trên chính cây nến đã quét qua `sigSL` cộng cả biên độ hồi phục *sau khi lệnh đã bị cắt lỗ*, đồng thời `if(maxFav > 0)` vứt bỏ các lệnh đi ngược chiều ngay lập tức (survivorship bias), càng đẩy phân vị TP ra xa phi thực tế.
- **Giải pháp:** Giữ cả mẫu `maxFav == 0`; trên nến chạm SL (`bL <= sigSL`), không cộng `bH` của nến đó vào `maxFav` (trừ khi dùng dữ liệu dưới khung/tick xác nhận High xảy ra trước Low); nếu mục tiêu thiết kế là tỷ lệ chạm $h \in (0,1)$ thì chỉ số mảng sau `ArraySort` tăng dần phải là `(int)((1.0 - h) * moveCount)`.
- **Kiểm chứng đo lường được:** Trên một mảng MFE thử nghiệm `moveRatios = {0, 1, 2, ..., 99}` (100 mẫu), tỷ lệ phần tử trong mảng `>= tp1Ratio` phải xấp xỉ $78\%$ (`tp1Ratio ≈ 22`), không phải $22\%$ (`tp1Ratio = 78`).

#### [MAJ-M04-4] Xung đột hậu xử lý SL/TP phá vỡ cấu hình Scalping của `TFConfig` & Slippage giả định `0.15 * ATR` làm méo giá Entry
- **Code Evidence:**
  - [Include/QuantEdge/Core/TFConfig.mqh](../Include/QuantEdge/Core/TFConfig.mqh#L103-L104) (M5: `SL = 1.0 ATR, TP1 = 0.7 ATR`) và [L126-L127](../Include/QuantEdge/Core/TFConfig.mqh#L126-L127) (M15: `SL = 1.0 ATR, TP1 = 0.8 ATR`).
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L535-L554) (BUY) & [L633-L652](../QuantEdge_RSI.mq4#L633-L652) (SELL):
    - Dòng 537–539: cộng cứng `maxSlippage = atrNow * 0.15` vào `open[i+1]` cho mọi lệnh BUY (và trừ `0.15 * ATR` cho mọi lệnh SELL).
    - Dòng 545 & 551: dùng cứng `InpSLRatio` (`= 2.0`) thay vì `GetActiveSLRatio()` (`= 0.8` hoặc `1.0`).
    - Dòng 548: `if(slDist > 0 && tp1Dist / slDist < 1.0) sl = entryPrice - tp1Dist;` (cùng [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L623) `MathMax(tp1Ratio, GetActiveSLRatio())`) **cưỡng bức $R:R \ge 1.0$**, bóp nghẹt SL của M5/M15 từ `1.0 ATR` xuống còn `0.7 / 0.8 ATR` trái hoàn toàn với thiết kế quick-scalp trong `TFConfig.mqh`!
- **Ví dụ số:** Trên XAUUSD M15 với $\text{ATR} = \$8.00$ và spread thực $\$0.25$: `entryPrice` BUY bị cộng khống $0.15 \times \$8.00 = \$1.20$ (gấp **4.8 lần spread thực**!), trong khi trên M1 ($\text{ATR} = \$0.80$), $0.15 \times \$0.80 = \$0.12$ lại **nhỏ hơn một nửa spread thực**!
- **Giải pháp:** Đặt `entryPrice` BUY tại `open[i+1] + spreadPrice` (cộng buffer trượt giá thực tế theo pip/spread thay vì `15% ATR`), SELL tại `open[i+1]` (vì nến MT4 là giá Bid); thay toàn bộ `InpSLRatio` ở dòng 545/551/643/649 bằng `GetActiveSLRatio()`; chỉ ép `tp1Dist / slDist >= 1.0` khi `GetActiveTPRatio() >= GetActiveSLRatio()`.
- **Kiểm chứng đo lường được:** Trên M5/M15 với `InpAutoTFConfig = true` và `InpSLTPMode = SLTP_FIXED`, kiểm tra `slDist / atrVal` và `tp1Dist / atrVal` xuất ra `BufferSL`/`BufferTP1` phải khớp đúng `(1.0 * caseMult, 0.7)` trên M5 và `(1.0 * caseMult, 0.8)` trên M15.

#### [MAJ-M04-5] Ép khuyến nghị vùng Pullback có $\text{EV} \le 0$, Credibility dùng cỡ mẫu giả và Dead-Clamp `adaptiveMax`
- **Code Evidence:**
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L831-L835): `MeasureOptimalTPRatios` không trả về `moveCount` hay `level` thực tế; `CalculateSLTP` gán cứng `minSamp = _TPRatioMinSamples(1, tf)` để tính trọng số co rút Bayesian.
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L1290-L1293): `if(atrRatio > 1.5) adaptiveMax = MathMin(maxZones + 1, 5);` ngay sau đó dòng 1293 `adaptiveMax = MathMin(adaptiveMax, maxZones);` triệt tiêu hoàn toàn việc mở rộng vùng.
  - [Include/QuantEdge/Engine/SLTP.mqh](../Include/QuantEdge/Engine/SLTP.mqh#L1395-L1405): Khi chỉ có Zone 1 (`Market`) được khuyến nghị (`g_recommendedZoneCount < 2`) vì **mọi vùng Pullback đều có `expectedValue <= 0`**, vòng lặp này vẫn **cưỡng bức bật `g_entryZones[1].isRecommended = true`** và chia ~33%–40% tổng rủi ro tài khoản (`riskShare`) vào một vùng có kỳ vọng toán học âm!
- **Giải pháp:** Trả `outSampleCount` và `outLevel` thật từ `MeasureOptimalTPRatios` để tính credibility; bỏ khối ép `g_recommendedZoneCount >= 2` (nếu vùng Pullback có $\text{EV} \le 0$, giữ `100% riskShare` ở Zone 0 hoặc giảm tổng rủi ro thay vì ép đặt limit vào vùng EV âm).
- **Kiểm chứng đo lường được:** Với kịch bản mọi pullback zone có `expectedValue = -0.15R`, tổng `riskShare` phân bổ cho các zone có `expectedValue <= 0` (ngoài `z=0`) phải bằng `0.0`.

---

### Module M05: Bối Cảnh Thị Trường Đa Nguồn — MTF, Intermarket, US10Y, ADX, MACD, Spread & Econ (Điểm: **3.0 / 10**)
- **Files:** [Include/QuantEdge/Engine/MTFEngine.mqh](../Include/QuantEdge/Engine/MTFEngine.mqh), [Include/QuantEdge/Analysis/IntermarketAnalysis.mqh](../Include/QuantEdge/Analysis/IntermarketAnalysis.mqh), [Include/QuantEdge/Analysis/US10YAnalysis.mqh](../Include/QuantEdge/Analysis/US10YAnalysis.mqh), [Include/QuantEdge/Analysis/ADXAnalysis.mqh](../Include/QuantEdge/Analysis/ADXAnalysis.mqh), [Include/QuantEdge/Analysis/MACDAnalysis.mqh](../Include/QuantEdge/Analysis/MACDAnalysis.mqh), [Include/QuantEdge/Analysis/EconCalendar.mqh](../Include/QuantEdge/Analysis/EconCalendar.mqh), [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L636-L690)
- **Hợp đồng In/Out:**
  - *Input:* Dữ liệu đa khung `iRSI`/`iTime`, giá DXY/EURUSD, US10Y, `iADX`, `iMACD`, `MODE_SPREAD`, lịch kinh tế MT5.
  - *Output:* `g_mtfData[]`, `g_intermarket`, `g_us10y`, `g_spreadRegime`, điều chỉnh edge ở M07, điểm thành phần ở M10, GVs `QE_ADXGatePassed_*` & `QE_EconBlackout_*` cho EA.

#### [CRIT-M05-1] Đẳng thức tự triệt tiêu trong `UpdateSpreadRegime()`: `spreadRatio` thực chất là `curATR / avgATR`, hoàn toàn mù trước Spread thật
- **Code Evidence:**
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L773-L775): `UpdateSpreadRegime()` **chỉ được gọi bên trong `if(isNewBar)`** (không bao giờ chạy ở các tick giữa nến!).
  - [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L671-L685):
    ```mql4
    double normalizedSpread = g_spreadRegime.currentSpread * (avgATR / curATR);
    g_spreadRegime.avgSpread = normalizedSpread;
    ...
    g_spreadRegime.spreadRatio = g_spreadRegime.currentSpread / g_spreadRegime.avgSpread;
    ```
- **Chứng minh đại số:**
  $$\text{spreadRatio} = \frac{\text{currentSpread}}{\text{currentSpread} \times \frac{\text{avgATR}}{\text{curATR}}} \equiv \frac{\text{curATR}}{\text{avgATR}}$$
  Biến `currentSpread` bị **giản ước hoàn toàn khỏi cả tử lẫn mẫu** mỗi khi sang nến mới! Hơn nữa `curATR` đọc tại `iATR(NULL, 0, 14, 0)` ngay tick đầu tiên của nến mới (`High - Low = 0`).
  - *Hệ quả 1 (Bỏ lọt giãn spread thật):* Lúc giao phiên 00:00 (ATR thấp: `curATR / avgATR = 0.5`), dù sàn giãn spread gấp **10 lần** (từ 20 lên 200 points), hệ thống vẫn báo `spreadRatio = 0.5x` (`NORMAL`)!
  - *Hệ quả 2 (Báo giả spread spike khi breakout):* Giữa phiên Âu–Mỹ thanh khoản dày (spread giữ nguyên 15 points), chỉ cần có nến biến động `curATR = 2.1 * avgATR` là `spreadRatio = 2.1x` bật cờ `isSpike = true` -> kích hoạt `STATE_VOLATILE` (`probMultiplier = 0.80` ở M07), trừ điểm khuyến nghị ở M10 và ghi nhiễu `SPREAD_RATIO` vào CSV huấn luyện XGBoost!
- **Giải pháp:** Duy trì bộ trung bình trượt hàm mũ (EWMA) thật của `currentSpread` theo tick/nến (`s_emaSpread = 0.98 * s_emaSpread + 0.02 * curSpread`, cập nhật `currentSpread` mỗi tick và cập nhật baseline `s_emaSpread` mỗi nến đóng bằng `spread[rates_total-2]` hoặc trung bình spread trong nến), khi đó `spreadRatio = currentSpread / s_emaSpread`.
- **Kiểm chứng đo lường được:** Giả lập chuỗi 100 nến có `ATR` không đổi nhưng nến thứ 101 có `spread` tăng gấp 4 lần: `spreadRatio` phải báo $\approx 4.0$ (`EXTREME`). Ngược lại, giữ `spread` cố định 20 points và tăng biên độ nến gấp 3 lần: `spreadRatio` phải giữ nguyên $\approx 1.0$ (`NORMAL`).

#### [CRIT-M05-2] Bộ đệm RAM của `MTFEngine` đóng băng tại tick mở cửa nến khung lớn và dịch giá trị mở cửa chưa đóng vào lịch sử
- **Code Evidence:** [Include/QuantEdge/Engine/MTFEngine.mqh](../Include/QuantEdge/Engine/MTFEngine.mqh#L115-L156) và [L198-L209](../Include/QuantEdge/Engine/MTFEngine.mqh#L198-L209).
- **Cơ chế lỗi:**
  - Trong `MTF_UpdateRamBuffer(slot, tf)`: dòng 119–120 kiểm tra `datetime newBarTime = iTime(NULL, tf, 0); if(newBarTime == g_mtfRamLastTime[slot]) return;`.
  - Xét chart M15 theo dõi slot `D1` (`tf = 1440`) và `H4` (`tf = 240`):
    1. Đúng `00:00:01` (tick đầu tiên khi nến D1 mới vừa mở, giá `Close[0] == Open[0]`), `newBarTime` đổi nên hàm chạy 1 lần, ghi `g_mtfRamGreen[5][0]` tại tick `00:00:01` và khóa `g_mtfRamLastTime[5] = newBarTime`.
    2. Trong suốt **23 giờ 59 phút tiếp theo**, dù XAUUSD tăng hay sập \$100 trong ngày, `newBarTime == g_mtfRamLastTime[5]` luôn đúng nên hàm **`return` ngay lập tức**, giữ `g_mtfRamGreen[5][0]` đóng băng ở giá trị lúc `00:00:01`!
    3. Nghiêm trọng hơn: sang `00:00:01` ngày hôm sau, vòng lặp dịch mảng (dòng 124–130) copy thẳng `g_mtfRamGreen[slot][0]` (giá trị cũ lúc `00:00:01` hôm trước, **chưa bao giờ được cập nhật bằng giá đóng cửa thực của nến D1 hôm trước!**) sang `[1]` rồi sang `[2]`, nơi `GetMTFTrend()` (dòng 204) đọc để tính `greenDelta = gv - greenOld`!
  - Ngoài ra, `g_mtfData[]` chỉ lưu trạng thái thời điểm hiện tại của chart, nên khi chấm xác suất cho tín hiệu lịch sử (backtest), MTF bị rò rỉ trạng thái cuối chart.
- **Giải pháp:**
  - Để chống repaint và đảm bảo tính nhân quả giữa các khung thời gian: chỉ số `[0]` của MTF phải đọc **nến HTF đã đóng gần nhất (`shift = 1` đối với mốc thời gian `asOfTime` của tín hiệu: `htfShift = iBarShift(NULL, tf, signalCloseTime - 1, false)` và lấy nến đã đóng trước `signalCloseTime`)**! Khi một nến HTF mới mở, tính lại đúng giá trị đóng cửa cuối cùng của nến HTF vừa đóng (`shift = 1`) trước khi đẩy vào lịch sử RAM.
- **Kiểm chứng đo lường được:** So sánh `g_mtfData[slot].greenValue` sau khi chạy liên tục qua 3 nến H4 với giá trị tính trực tiếp từ `MTF_BuildRamBuffer` gọi mới từ đầu trên các nến H4 đã đóng (`shift >= 1`): sai số phải bằng `0.000000`.

#### [MAJ-M05-3] Đảo ngược dấu Lợi suất (Yield) vs Giá Trái phiếu (Bond Price) trong `US10YAnalysis` & Cố định tương quan Vàng trong `IntermarketAnalysis`
- **Code Evidence:**
  - [Include/QuantEdge/Analysis/US10YAnalysis.mqh](../Include/QuantEdge/Analysis/US10YAnalysis.mqh#L42-L43): `string us10ySymbols[] = {"US10Y", "US10Ym", "US10YR", "TNX", "USTBOND10Y", "US10Y.", "US10Yc", "ZN", "US10YR.F", "US10Y.F"};` và [L112-L115](../Include/QuantEdge/Analysis/US10YAnalysis.mqh#L112-L115): `if(isBuyGold) correlationScore = -g_us10y.trend;`.
  - [Include/QuantEdge/Analysis/IntermarketAnalysis.mqh](../Include/QuantEdge/Analysis/IntermarketAnalysis.mqh#L136-L150): Tham số hàm đặt tên cứng `isBuyGold` và luôn lấy `-g_intermarket.dxyTrend` cho lệnh BUY bất kể symbol trên chart là gì.
- **Cơ chế lỗi tài chính:**
  - Trong tài chính định lượng, `TNX` / `US10YR` là **lợi suất** trái phiếu 10 năm (quanh mốc `3.5 – 5.0`), trong khi `ZN`, `USTBOND10Y`, `US10Y.F` (và phần lớn mã CFD `US10Y` trên các sàn MT4/MT5) là **giá hợp đồng tương lai Trái phiếu kho bạc 10 năm (T-Note price, quanh mốc `105 – 115`)**. **Giá trái phiếu biến thiên NGƯỢC CHIỀU với lợi suất!** Khi lợi suất tăng (xấu cho Vàng), giá `ZN`/`USTBOND10Y` **giảm** (`trend < 0`), làm `US10YAnalysis` kết luận `"Yields FALLING"` và **cộng nhầm `+2%` edge cho BUY XAUUSD**!
  - Nếu gắn indicator lên `USDJPY`, `USDCAD`, `USDCHF` (nơi USD là đồng yết giá cơ sở: USD mạnh -> cặp tiền tăng), `IntermarketAnalysis` vẫn đảo dấu như Vàng, phạt lệnh BUY `USDJPY` khi DXY tăng! Nếu gắn lên chính `EURUSD`, module tự lấy `EURUSD` làm proxy rồi tự cộng `+10` điểm tương quan với chính nó.
- **Giải pháp:**
  - Trong `US10YAnalysis`: tự động phát hiện loại hợp đồng theo tên (`ZN`, `BOND`, `.F`) kết hợp miền giá (`g_us10y.price > 25.0` là Bond Price -> đảo dấu `trend = -trend` để quy chuẩn về chiều của Yield).
  - Trong `IntermarketAnalysis` & `US10YAnalysis`: kiểm tra loại tài sản từ `DetectInstrumentType()` và vị trí đồng `USD` (base currency vs quote currency); tắt `US10Y` trên các cặp không liên quan hoặc đảo chiều đúng cho `USDxxx`, và tắt `EURUSD` proxy khi chart hiện tại chính là `EURUSD`.
- **Kiểm chứng đo lường được:** Test với hai chuỗi giả lập: `TNX` tăng `4.00 -> 4.25` và `ZN` giảm tương ứng `112.0 -> 109.5` — cả hai phải cho cùng dấu `g_us10y.trend > 0` ("Yields RISING") và cùng `GetUS10YEdgeAdjustment(true) < 0` trên XAUUSD.

#### [MAJ-M05-4] Phạt nhầm MACD trên các Case Pullback, Lệch cửa sổ `barShift` trong ADX $R^2$/ER & Báo `"Clear"` giả trên Lịch Kinh tế MT4
- **Code Evidence:**
  - [Include/QuantEdge/Analysis/MACDAnalysis.mqh](../Include/QuantEdge/Analysis/MACDAnalysis.mqh#L65-L81) + [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1500-L1508): Comment viết phạt tín hiệu đảo chiều giả (*"RSI signals a reversal (OB/OS)"*), nhưng code gọi không phân biệt `caseNumber`, phạt `×0.90` cả **Case 6 (Trend Continuation pullback)** và **Case 3 (Hidden Divergence)** — hai mẫu hình mà theo định nghĩa nhịp hồi ngược xu hướng chính luôn làm MACD histogram đang giảm khi chạm điểm mua!
  - [Include/QuantEdge/Analysis/ADXAnalysis.mqh](../Include/QuantEdge/Analysis/ADXAnalysis.mqh#L64-L66) & [L105-L110](../Include/QuantEdge/Analysis/ADXAnalysis.mqh#L105-L110): Vòng lặp `i = 1..period` đọc `barShift + i` (tức `shift = 2..15` khi `barShift = 1`), **bỏ sót chính cây nến tín hiệu `barShift`**! Đồng thời `IsFakeTrend` gọi `GetADXValue(barShift) - GetADXValue(barShift+1)` và `GetMACDHistogramSlope` gọi `GetMACDHistogram(barShift) - GetMACDHistogram(barShift+1)` trên biến cache tĩnh 1-slot khiến cache bị ghi đè liên tục (cache thrashing).
  - [Include/QuantEdge/Analysis/EconCalendar.mqh](../Include/QuantEdge/Analysis/EconCalendar.mqh#L58-L82) & [L96-L100](../Include/QuantEdge/Analysis/EconCalendar.mqh#L96-L100): Trên MT4, khi người dùng bật `InpUseEconCalendar = true`, `IsInEconBlackout()` luôn trả `false`, vẽ lên Panel chữ xanh lá `"Econ Calendar: Clear"` và xuất `QE_EconBlackout_<Sym> = 0.0` ngay giữa tin NFP/FOMC!
- **Giải pháp:** Chỉ áp dụng `GetMACDConfidenceModifier` cho nhóm đảo chiều (`caseNum` $\in \{1, 2, 5, 9\}$); đổi vòng lặp `GetRSquared`/`GetEfficiencyRatio` về `i = 0..period-1` (`barShift + i`); trên MT4 khi không có feed lịch ngoài, hiển thị rõ `"Econ Calendar: N/A on MT4"` (màu xám/cam) và không ghi `QE_EconBlackout_* = 0.0` giả hiệu.
- **Kiểm chứng đo lường được:** Với tín hiệu BUY Case 6 có `MACD hist < 0, slope < 0`, `macdConfModifier` phải bằng `1.0`; trên MT4 với `InpUseEconCalendar = true`, `GlobalVariableCheck("QE_EconBlackout_" + Symbol())` không được báo trạng thái an toàn giả.

---

### Module M06: Mô Phỏng Outcome, Thống Kê Phiên & Lưu Trữ Binary (Điểm: **3.5 / 10**)
- **Files:** [Include/QuantEdge/Analysis/SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh), [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L258-L493), [Include/QuantEdge/Core/Globals.mqh](../Include/QuantEdge/Core/Globals.mqh#L204-L224)
- **Hợp đồng In/Out:**
  - *Input:* `g_signals[]`, giá Bid/Ask hiện tại và OHLC lịch sử, file `outcomes_*.csv`, `QuantEdge_SIG_*.bin`, `QuantEdge_SESS_*.bin`.
  - *Output:* `g_outcomes[]`, `g_sessionStats`, `SignalData.{simCachedTP, simCachedBTR}` và dữ liệu lịch sử nạp lại sau restart.

#### [CRIT-M06-1] `InitSessionStats()` quên xóa mảng 2 chiều `PerCase[][]`, gây cộng dồn bậc hai (Quadratic Accumulation)
- **Code Evidence:**
  - [Include/QuantEdge/Analysis/SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L89-L98):
    ```mql4
    void InitSessionStats()
    {
       for(int i = 0; i < 4; i++)
       {
          g_sessionStats.wins[i] = 0;
          g_sessionStats.losses[i] = 0;
          g_sessionStats.winRate[i] = 0;
          g_sessionStats.totalPerSession[i] = 0;
       }
    }
    ```
  - Kiểm chứng toàn bộ codebase (`Select-String totalPerCase|winsPerCase`): **không có bất kỳ dòng code nào khác reset `totalPerCase`, `winsPerCase`, `lossesPerCase` về 0**!
  - [Include/QuantEdge/Analysis/SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L117-L141): Mỗi lần có thêm 1 lệnh kết thúc (`resolvedNow != s_lastProcessedCount`), `UpdateSessionStats()` gọi `InitSessionStats()` rồi quét lại từ `i = 0` đến `g_outcomeCount - 1` và cộng dồn `g_sessionStats.totalPerCase[block][ci]++`!
- **Cơ chế & Ví dụ số:**
  - Giả sử một cặp `(session, case)` lần lượt có `1, 2, ..., 10` lệnh hoàn tất qua 10 cây nến khác nhau. Thay vì `totalPerCase = 10`, giá trị thực trong bộ nhớ vọt lên $\sum_{k=1}^{10} k = \mathbf{55 \ge 50}$!
  - Chỉ với **10 lệnh thực**, bộ đếm giả `55` đã phá thủng cổng chống overfit `totalPerCase[block][ci] >= 50` ở [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1571) (Step 5.6), đồng thời lệnh đầu tiên bị đếm **gấp 10 lần** lệnh thứ 10, và còn được ghi xuống đĩa qua `SaveSessionStatsBinary()` để mang sang phiên làm việc sau!
- **Giải pháp:** Trong `InitSessionStats()`, thêm vòng lặp trong `for(int c = 0; c < CASE_COUNT; c++)` reset toàn bộ `winsPerCase[i][c] = 0; lossesPerCase[i][c] = 0; totalPerCase[i][c] = 0; winRatePerCase[i][c] = -1.0;`, đồng thời xóa các file `QuantEdge_SESS_*.bin` cũ bị nhiễm số đếm bậc hai (tăng magic header cho `SESS` binary giống `SIG` binary).
- **Kiểm chứng đo lường được:** Sau mỗi lần gọi `UpdateSessionStats()`, kiểm tra bất biến $\forall b \in \{0..3\}: \sum_{c=0}^{8} \text{totalPerCase}[b][c] == \text{totalPerSession}[b]$ (hiện tại vế trái lớn gấp nhiều lần vế phải!).

#### [MAJ-M06-2] Ba quy tắc gán nhãn Outcome mâu thuẫn nhau & `barsToResult` đếm tràn tới tận TP3 / hết chân trời
- **Code Evidence:**
  - *Va chạm SL & TP1 trong cùng 1 cây nến OHLC:*
    1. `SimulateSignalOutcome` ([Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L313-L326)): Nếu `distToSL > distToTP * 1.2` (khoảng cách từ `Open` của nến đó tới TP1 gần hơn SL) thì chấm **Thắng TP1 (`+1/+2/+3`)**.
    2. `CheckPendingOutcomes` ([Include/QuantEdge/Analysis/SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L307-L315)) & `MeasureEdgeFromHistory` ([Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L571-L572)): Luôn chấm **Thua SL (`-1`)** không xét `Open`.
  - *Chân trời hết hạn (Horizon Expiry):* `SimulateSignalOutcome` dừng ở `maxBarsForward - 1` nến (`j < signalBar + maxBarsForward`), trong khi `CheckPendingOutcomes` **không có giới hạn số nến tối đa**, giữ lệnh treo hàng trăm nến đến tận khi chạm mức.
  - *Sai số thời gian chạm TP1 (`barsToResult`):* Trong `SimulateSignalOutcome` ([Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L303), [L334-L338](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L334-L338), [L376](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L376)), khi giá chạm `TP1` ở ngay nến thứ 2 (`tp1Hit = true`), vòng lặp **không lưu thời điểm chạm TP1** mà tiếp tục chạy hết 59 nến để chờ `TP2` và `TP3`, tăng `barsToResult++` ở mọi nến! Nếu không chạm `TP3`, hàm trả về `out = 1` kèm `barsToResult = 59` — đẩy `avgBarsToTP1` (tham số $\lambda_{\text{TP}}$ của mô hình phân rã Weibull ở Step 5.7) tăng giả tạo gấp **5–15 lần**!
- **Giải pháp:** Hợp nhất thành một hàm `ResolveBarrierOutcome()` duy nhất có cùng horizon $H$ (`j <= signalBar + maxBarsForward`), cùng chính sách xử lý va chạm cùng nến (ưu tiên dữ liệu M1/tick khi sẵn có, mặc định thận trọng SL-first khi chỉ có OHLC cùng khung và ghi cờ `ambiguous`), và tách biến riêng `barsToTP1` (ghi lại đúng tại nến đầu tiên `tp1Hit` chuyển từ `false -> true`).
- **Kiểm chứng đo lường được:** Dựng chuỗi nến test: chạm `TP1` ở bar +2, đi ngang đến bar +60 không chạm `TP3` hay `SL` -> `barsToTP1` phải bằng `2` (hiện tại trả `59`), và nhãn của `SimulateSignalOutcome` phải khớp 100% với `CheckPendingOutcomes`.

#### [MAJ-M06-3] `LoadAndMergeSignalsBinary()` chạy *sau* vòng lặp chấm xác suất & Thiếu mã băm cấu hình (Config Fingerprint)
- **Code Evidence:** [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L585-L611) chạy trong vòng lặp `for(i = sigStart..rates_total-1)`, còn `if(fullRecalc) LoadAndMergeSignalsBinary();` nằm ở tận [dòng 752](../QuantEdge_RSI.mq4#L752)! File binary ([Include/QuantEdge/Analysis/SessionStatistics.mqh](../Include/QuantEdge/Analysis/SessionStatistics.mqh#L549-L552)) chỉ định danh theo `Symbol_TF`, không lưu hash cấu hình `SLRatio/TPRatio/SLTPMethod/RSIPeriod`.
- **Tác động:** Ngay khi khởi động hoặc đổi TF (`fullRecalc`), nếu cây nến vừa đóng (`rates_total - 2`) có tín hiệu, xác suất đẩy qua `PublishProbToGV` cho EA ở dòng 609 được tính khi **chưa nạp kho tín hiệu binary lịch sử**, trong khi 1 mili-giây sau ở dòng 874 Panel lại tính lại xác suất *đã có* kho binary! Ngoài ra nếu người dùng đổi `InpSLRatio` hoặc `InpAutoTFConfig`, file `.bin` cũ vẫn nạp nguyên các nhãn `simCachedTP` đã mô phỏng bằng SL/TP cũ vào Tier 1/2.
- **Giải pháp:** Lưu `configHash` (CRC32 của các tham số RSI & SL/TP active) vào header binary (khác hash thì bỏ qua cache `simCachedTP`); nạp dữ liệu lịch sử cũ trước mốc `sigStart` *ngay trước* khi chạy xác suất cho nến đóng cuối cùng.
- **Kiểm chứng đo lường được:** Giá trị `QE_SigProbTP1_<Sym>_<TF>` xuất ra GV ngay tại `fullRecalc` phải bằng chính xác `BufferProbTP1[rates_total-2]` sau khi hoàn tất `OnCalculate`.

---

### Module M07: Động Cơ Xác Suất — 3-Tier Kernel, Gambler's Ruin & Weibull Time-Decay (Điểm: **2.5 / 10**)
- **Files:** [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh), [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L401-L739)
- **Hợp đồng In/Out:**
  - *Input:* `g_signals[]`, `g_outcomes[]`, các bộ đệm RSI/BB, dữ liệu bối cảnh từ M05/M06/M08/M09.
  - *Output:* `g_currentProb` (`probTP1..3`, `probSL`, `totalSamples`, `nEffT1/T2`, `decayedProbTP1`, `survivalRatio`, `expiresMinutes`) và `g_explainData`.

#### [CRIT-M07-1] Ngụy tạo Drift dương ($\text{edge} \approx 60\%$) từ rào cản bất đối xứng $+1\text{ ATR}$ vs $-2\text{ ATR}$ đưa vào Gambler's Ruin đối xứng
- **Code Evidence:**
  - [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L478-L485) (`CalculateGamblersRuin`):
    ```mql4
    double slU = slDist / atrVal, tpU = tpDist / atrVal;
    double mu = 2.0 * edge - 1.0;
    double r = MathExp(-2.0 * mu);
    return((1.0 - MathPow(r, slU)) / (1.0 - MathPow(r, slU + tpU)));
    ```
  - [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L631-L647) (`MeasureEdgeFromHistory` Phase 2, quét tới `2.000` mẫu nên áp đảo hoàn toàn Phase 1):
    ```mql4
    double sl = isBuy ? entry - atr*InpSLRatio : entry + atr*InpSLRatio; // InpSLRatio = 2.0!
    ...
    if(bL<=sl)        { outcome=-1; break; } // -2.0 ATR
    if(bH>=entry+atr) { outcome= 1; break; } // +1.0 ATR
    ```
- **Chứng minh toán học:**
  - Trong công thức Gambler's Ruin của chuyển động Brown có drift $dX_t = \mu\,dt + \sigma\,dW_t$ (chuẩn hóa $\sigma = 1\text{ ATR}$), hệ thức $\mu = 2p - 1$ chỉ đúng khi $p$ là xác suất thắng trên **hai rào cản ĐỐI XỨNG $\pm 1\text{ ATR}$** (nơi bước đi ngẫu nhiên không drift $\mu = 0$ có $p_0 = \frac{1}{1+1} = 50\%$).
  - Thế nhưng Phase 2 của `MeasureEdgeFromHistory` lại đặt mục tiêu thắng ở **$+1.0\text{ ATR}$** còn cắt lỗ ở **$-\text{InpSLRatio}\cdot\text{ATR} = -2.0\text{ ATR}$** (và cả Phase 1 dòng 571–572 cũng so `+1.0 ATR` với `sl` thực tế thường là `1.5–2.0 ATR`)!
  - Trên một **chuỗi giá bước đi ngẫu nhiên thuần túy không hề có bất kỳ lợi thế nào ($\mu = 0$)**, xác suất chạm $+1.0\text{ ATR}$ trước $-2.0\text{ ATR}$ theo định lý dừng tùy ý (Optional Stopping Theorem) là:
    $$p_{\text{random}} = \frac{2.0}{2.0 + 1.0} = \frac{2}{3} \approx 66.67\%$$
  - Với 2.000 mẫu Phase 2, sau co rút nhẹ $50/2050$, giá trị `edge` bị đẩy kịch trần `edgeCeil = 0.60` (trên M15) hoặc `0.65` (trên H4+). Đưa `edge = 0.60` vào `CalculateGamblersRuin` tạo ra drift giả $\mu = +0.20/\text{ATR}$: với kèo $R:R = 2:1$ (`SL = 1 ATR, TP = 2 ATR`), thay vì xác suất thực $33.3\%$ ($\text{EV} = 0$), công thức xuất ra xác suất lý thuyết **$47.2\%$ ($\text{EV} = +0.415R$)** từ hư không!
- **Giải pháp:**
  - Khi đo `edge` định hướng để cấp cho `mu = 2 * edge - 1`, **bắt buộc dùng rào cản đối xứng tuyệt đối** $\pm 1.0\text{ ATR}$ (và cộng spread thực cho chiều tương ứng: BUY xuất phát từ `entry + spread`, kiểm tra chạm `(entry + spread) + 1.0*ATR` trước `(entry + spread) - 1.0*ATR`). Nếu muốn giữ rào cản bất đối xứng $(a, b)$, phải giải phương trình ngược $P_{\text{obs}} = \frac{1 - e^{-2\mu a}}{1 - e^{-2\mu(a+b)}}$ để tìm $\mu$ (khi $P_{\text{obs}} = \frac{a}{a+b} = \frac{2}{3}$ với $a=2, b=1$, nghiệm giải ra đúng $\mu = 0.0$, $\text{edge} = 0.50$!).
- **Kiểm chứng đo lường được:** Sinh 20.000 nến Geometric Brownian Motion không drift ($\mu = 0$): giá trị trung bình của `MeasureEdgeFromHistory` phải hội tụ về $0.500 \pm 0.015$ (hiện tại hội tụ thẳng lên trần `0.60` trên M15!).

#### [CRIT-M07-2] Rò rỉ Outcome tương lai trong Tier 1/2 (`ScanStoredSignalsBoth`) và trong Xác nhận Nến Kế tiếp (Step 5.5)
- **Code Evidence:**
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L914): `if(g_signals[s].barIndex + timeBasedMax >= Bars) continue;` (so với cuối chart `Bars` thay vì `curSig.barIndex`!).
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L883-L893): Ghép `outcomeOverride[s]` chỉ khớp `signalTime` (thiếu `caseNumber`, `isBuy`, thiếu điều kiện `outcomeTime <= curSig.signalTime`) và ở [dòng 943](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L943) biến cả lệnh đóng do đảo chiều (`outcome == -2`) thành thua SL (`out = -1`).
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1458-L1489) (Step 5.5 — 1-Bar Price Confirmation):
    ```mql4
    if(curSig.barIndex < Bars - 2) {
       int nextBarShift = Bars - 1 - (curSig.barIndex + 1);
       ...
       if(curSig.isBuySignal) confirmed = (nextHigh > sigHigh);
       if(!confirmed) g_currentProb.probTP1 *= reductionFactor; // 0.85..0.97
    }
    ```
- **Cơ chế lỗi:**
  1. Trên M15, `timeBasedMax = 96` nến (24 giờ). Khi chấm xác suất tại nến `curSig.barIndex = 800` (trên chart 1.000 nến), mọi tín hiệu mở tại bar `705..799` đều vượt qua kiểm tra `barIndex + 96 < 1000`, cho phép `SimulateSignalOutcome` nhìn xuyên qua bar `800` tới tận bar `895` để biết các lệnh đó sẽ thắng hay thua *sau thời điểm của `curSig`*!
  2. Ở Step 5.5: Ngay tại thời điểm tín hiệu vừa đóng nến để vào lệnh live (`curSig.barIndex == Bars - 2`), điều kiện `curSig.barIndex < Bars - 2` **luôn FALSE** (vì cây nến kế tiếp `i+1` mới vừa mở cửa!), nên xác suất ban đầu **không bị nhân phạt `0.85–0.97`**. Nhưng chỉ **1 cây nến sau** (hoặc trên toàn bộ các nến lịch sử đầu backtest), điều kiện bật sang `TRUE`, hàm đọc `nextHigh`/`nextLow` của cây nến *sau điểm vào lệnh* và ghi đè lùi lại vào `BufferProbTP1[sigBarIdx]` ([QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L902))!
- **Giải pháp:**
  - Trong `ScanStoredSignalsBoth` (và `ScanHistoricalATRBased` / `MeasureEdgeFromHistory`): truyền `asOfBar = curSig.barIndex`; chỉ dùng kết quả đã giải quyết **trước hoặc tại `asOfBar`** (`simEndBar = curSig.barIndex`, nếu chưa chạm TP/SL trước `curSig.barIndex` thì tại thời điểm đó lệnh vẫn đang mở/censored, không được lấy kết quả tương lai!). Trong `outcomeOverride`, bắt buộc khớp đủ `(signalTime, caseNumber, isBuy)` và `outcomeTime <= curSig.signalTime` và chỉ override với `outcome` $\in \{+1, -1\}$.
  - Không áp dụng Step 5.5 (`nextBar`) vào xác suất tại thời điểm phát tín hiệu (`t = 0`); chỉ áp dụng trong nhánh cập nhật động theo tuổi tín hiệu (`barsAgo >= 1`) sang buffer riêng, không ghi đè forecast gốc.
- **Kiểm chứng đo lường được:** Kiểm tra bất biến nhân quả trên 500 tín hiệu liên tiếp: xác suất gốc `probTP1(t=0)` của tín hiệu thứ $k$ tính khi chart dừng ở `curSig.barIndex + 1` phải bằng chính xác `probTP1(t=0)` khi chart nạp thêm 500 nến tương lai (0 mẫu nào có `resolveBar > curSig.barIndex`).

#### [MAJ-M07-3] Lỗi truyền `barIndex = 0` làm chết 2/4 trạng thái của `UpdateMarketState` & Nhân trực tiếp `probMultiplier` vào `adjustedEdge` chưa trừ tâm `0.50`
- **Code Evidence:**
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L698-L699):
    ```mql4
    int trend = DetectMarketRegime(0, orange, bbUp, bbLo);
    double bbPct = GetBBWidthPercentile(0, 50, bbUp, bbLo);
    ```
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L685-L688): `GetVolRegimeEdgeAdjustment()` luôn `return(0.0);` trái hẳn với comment ở dòng 1304–1305.
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1326): `adjustedEdge = MathMax(0.48, MathMin(edgeCeiling, adjustedEdge * g_marketState.probMultiplier));`
- **Cơ chế lỗi:**
  - Các mảng `orange`, `bbUp`, `bbLo` có `ArraySetAsSeries(..., false)` nên chỉ số `0` là **cây nến cổ nhất ở tận đầu bên trái chart** (nơi giá trị luôn là `EMPTY_VALUE`, và `0 < 20`)! Do đó `trend` luôn bằng `0` và `bbPct` luôn rơi về fallback `50.0`. Hệ quả: hai nhánh `STATE_MEAN_REVERT` (`bbPct < 30`) và `STATE_TRENDING` (`trend != 0 && bbPct > 40`) **chết 100%, không bao giờ có thể đạt tới**!
  - Toàn bộ hệ thống chỉ còn rơi vào `STATE_TRANSITION` (`probMultiplier = 0.95`) hoặc `STATE_VOLATILE` (`probMultiplier = 0.80`). Khi nhân thẳng `adjustedEdge * 0.80` (thay vì co độ lệch quanh mốc trung tính `0.50 + (adjustedEdge - 0.50) * mult`), ngay cả một tín hiệu có `adjustedEdge = 0.60` cũng bị nhân `0.60 * 0.80 = 0.48`, đập thẳng xuống sàn `0.48` (tạo drift âm $\mu = -0.04$)!
- **Giải pháp:** Truyền đúng `curSig.barIndex` vào `UpdateMarketState(..., int barIndex)` -> `DetectMarketRegime(barIndex, ...)` và `GetBBWidthPercentile(barIndex, 50, ...)`; sửa phép nhân thành co giãn lợi thế vượt trên mốc ngẫu nhiên: `adjustedEdge = 0.50 + (adjustedEdge - 0.50) * g_marketState.probMultiplier;`.
- **Kiểm chứng đo lường được:** Chạy trên 1.000 nến XAUUSD M15: cả 4 trạng thái `VOLATILE`, `MEAN_REVERT`, `TRENDING`, `TRANSITION` đều phải xuất hiện với tần suất $> 0\%$; khi `adjustedEdge = 0.50` (trung tính), nhân `probMultiplier` ở mọi trạng thái phải giữ nguyên `0.50`.

#### [MAJ-M07-4] Phóng đại cỡ mẫu hiệu dụng $N_{\text{eff}}$ từ các nến chồng lấn ở Tier 3, Sai thứ nguyên đơn vị góc Tier 3 & Bỏ qua xác suất Timeout
- **Code Evidence:**
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L579): `histAngle = MathAbs(rsi - rsiPrev2) / MathMax(atr * 0.5, 0.01);` rồi so `histAngle >= 1.5` với `curSig.angleStrength >= 1.5`!
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1145-L1156): Cộng trực tiếp `totalSumW += (double)t3_t; totalSumW2 += (double)t3_t;` (trọng số `1.0` cho mỗi nến Tier 3 dù `w3` đã bị chặn ở `0.5`!).
  - [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1000), [L1023-L1032](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1023-L1032), [L1196-L1203](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1196-L1203), [L1217](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1217).
- **Cơ chế lỗi:**
  1. **Sai thứ nguyên vật lý (Dimensional Inconsistency):** Tử số `|rsi - rsiPrev2|` có đơn vị là **điểm RSI** (`0..100`), còn mẫu số `atr * 0.5` có đơn vị là **giá của tài sản**! Trên EURUSD M15 ($\text{ATR} \approx 0.0010$), `5.0 / 0.01 = 500 >= 1.5` (luôn `histStrong = true`!); trên BTCUSD M15 ($\text{ATR} \approx \$400$), `5.0 / 200 = 0.025 < 1.5` (luôn `histStrong = false`!)!
  2. **Phóng đại $N_{\text{eff}}$:** Tier 3 quét từng nến liên tiếp có `15 < RSI < 50` mà không có khoảng cách cooldown; 200 nến liên tiếp thực chất có cửa sổ tương lai 60 nến chồng lấn tới ~95% (chỉ tương đương ~3–5 quan sát độc lập), nhưng dòng 1149–1155 tính ra `nEff = 200^2 / 200 = 200`, áp đảo trọng số Wilson SE ở `CombineTheoreticalHistorical` và mở toang cổng `minReqSamples` lúc khởi tạo tín hiệu!
  3. **Bỏ qua Timeout & Đếm trùng `timeoutCount`:** Dòng 1000 cộng `t2_to++` cho mọi case nhưng dòng 1023 quên `t2_to -= t1_to`, rồi dòng 1217 lại tính `t1_to + t2_to` (đếm gấp đôi mọi timeout của Tier 1!). Dòng 1199 chuẩn hóa `histTP1 = rTP1 / (rTP1 + rSL) * 100`, xóa sổ hoàn toàn tỷ lệ không chạm biên (timeout) trước khi tính EV.
- **Giải pháp:** Chuẩn hóa góc ở Tier 3 bằng độ lệch chuẩn $\Delta\text{RSI}$ (cùng thứ nguyên điểm RSI, bất biến theo mệnh giá tài sản); áp bước nhảy không chồng lấn hoặc chia $N_{\text{eff}}$ của Tier 3 cho hệ số chồng lấn $\approx \text{avgBTR}$ và nhân đúng tỷ trọng `w3 / tw` thay vì cộng thô `t3_t`; thêm `t2_to -= t1_to` và giữ hạng mục `probTimeout` khi tính EV thực.
- **Kiểm chứng đo lường được:** Nhân toàn bộ chuỗi giá OHLC với hằng số `100.0` (mô phỏng đổi mệnh giá tài sản): tập mẫu Tier 3 được chọn và `wrT3` phải bất biến 100%; tổng `rawCountT1 + rawCountT2 + countT3` cộng số timeout không trùng phải khớp đúng tổng số mẫu đã xét.

---

### Module M08: Hiệu Chuẩn Brier & Kiểm Định Walk-Forward (Điểm: **3.0 / 10**)
- **Files:** [Include/QuantEdge/Engine/CalibrationEngine.mqh](../Include/QuantEdge/Engine/CalibrationEngine.mqh), [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh), [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1678-L1722)
- **Hợp đồng In/Out:**
  - *Input:* `g_signals[].predictedProb`, `g_outcomes[]`, `InpOOSPercent`, `InpBrierMinSamples`.
  - *Output:* `g_brierMetrics`, `g_brierCaseScore[0..9]`, `g_walkForward` (`isRobust`, `overfitRatio`, `infoCoeff`, `permPValue`, `kellyFraction`), `g_rollingPerf`.

#### [CRIT-M08-1] Xung đột không gian chỉ số `splitIndex >= g_outcomeCount` tắt vĩnh viễn Walk-Forward & IC khi `g_signalCount >= 625`
- **Code Evidence:**
  - [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L35): `int splitIndex = (int)(g_signalCount * (100.0 - oosPercent) / 100.0);` (mặc định `0.80 * g_signalCount` — là chỉ số của mảng **`g_signals[]`**, mảng này tăng tới `5.000+` sau khi ghép binary ở M06!).
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L787-L794): Cắt cứng mảng **`g_outcomes[]` tối đa `500` phần tử** (`g_outcomeCount <= 500`).
  - [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L132) & [L143-L144](../Include/QuantEdge/Engine/WalkForward.mqh#L143-L144):
    ```mql4
    g_walkForward.isRobust = true;
    ...
    int splitIndex = GetTrainingSplitIndex();
    if(splitIndex >= g_outcomeCount) return;
    ```
- **Cơ chế lỗi:** Ngay khi `g_signalCount >= 625` (`625 * 0.80 = 500 >= g_outcomeCount`), hoặc bất cứ khi nào số tín hiệu nạp từ binary lớn hơn `1.25 * g_outcomeCount`, dòng 144 **luôn luôn thoát sớm**, để lại `g_walkForward.isRobust = true`, `oosSamples = 0`, `infoCoeff = 0.0`! Toàn bộ kiểm định Walk-Forward và cổng IC cho góc RSI bị vô hiệu hóa vĩnh viễn đúng vào lúc hệ thống tích lũy được nhiều dữ liệu nhất!
- **Giải pháp:** Thay điều kiện sai `if(splitIndex >= g_outcomeCount) return;` bằng `if(splitIndex >= g_signalCount) return;`, hoặc chuẩn xác hơn: thực hiện phân chia IS/OOS theo phân vị `1 - oosPercent` trực tiếp trên mảng các phần tử đã phân giải của `g_outcomes[]` (đã sắp xếp theo `signalTime`).
- **Kiểm chứng đo lường được:** Với `g_signalCount = 1.500` (từ binary merge) và `g_outcomeCount = 500` đã phân giải, `CalculateWalkForwardMetrics()` phải tính ra `isSamples + oosSamples == 500` (`isSamples ≈ 400, oosSamples ≈ 100`) thay vì `0`.

#### [MAJ-M08-2] Bộ sinh số giả ngẫu nhiên LCG lấy `seed % 2` bị suy biến tuần hoàn chu kỳ 2 (`0, 1, 0, 1...`) làm hỏng hoàn toàn Permutation p-value
- **Code Evidence:** [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L329-L340):
  ```mql4
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
  if((seed % 2) == 0) shuffledWins++;
  ```
- **Chứng minh số học modulo:** Vì hệ số nhân `1103515245` là số lẻ ($\equiv 1 \pmod 2$), số cộng `12345` là số lẻ ($\equiv 1 \pmod 2$) và mặt nạ `& 0x7FFFFFFF` giữ nguyên bit thấp nhất (bit 0), nên:
  $$s_{k+1} \equiv 1 \cdot s_k + 1 = s_k + 1 \pmod 2$$
  Bit cuối cùng **đảo chiều tất định `0, 1, 0, 1, 0, 1...` ở mọi bước lặp**! Với `total = 100` lệnh, cả 100 phép thử đều ra **đúng `shuffledWins = 50` (`50.0%`) không lệch 1 đơn vị**! Chỉ cần chiến lược thắng `51/100` lệnh (ngẫu nhiên hoàn toàn, p-value nhị thức thật $= 0.46$), hàm báo `countBetter = 0 -> permPValue = 1/101 = 0.0099 < 0.01` ("có ý nghĩa thống kê cao")! Ngoài ra, so sánh win-rate với mốc `50%` là sai bản chất khi $R:R \neq 1:1$ (với $R:R = 0.7$ trên M5, win-rate hòa vốn là $58.8\%$; thắng $54\%$ là đang **lỗ** nhưng hàm vẫn báo p-value $< 0.01$!).
- **Giải pháp:** Kiểm định giả thuyết không $H_0: E[R] \le 0$ bằng bootstrap theo khối thời gian (block bootstrap trên chuỗi lợi nhuận thực tế tính theo bội số $R_i \in \{+\text{RR}_i, -1\}$) dùng các bit cao của LCG (`(seed >> 16) & 0x7FFF`) hoặc thuật toán `xorshift64*`.
- **Kiểm chứng đo lường được:** Chạy 1.000 chuỗi Bernoulli độc lập $p = 0.50, N = 100, R:R = 1:1$: phân phối `permPValue` phải xấp xỉ phân phối đều $\text{Uniform}(0,1)$ với tỷ lệ báo động giả ở ngưỡng $\alpha = 0.05$ nằm trong $[3.5\%, 6.5\%]$ (hiện tại tỷ lệ báo động giả là **~46%**!).

#### [MAJ-M08-3] Thưởng điểm `"WF robust"` khi mẫu OOS quá nhỏ (`3..14` mẫu) & Ngưỡng Brier tuyệt đối `0.20/0.25` không đo kỹ năng so với Base Rate
- **Code Evidence:**
  - [Include/QuantEdge/Engine/WalkForward.mqh](../Include/QuantEdge/Engine/WalkForward.mqh#L208-L209): `bool enoughOOS = (g_walkForward.oosSamples >= 15); g_walkForward.isRobust = !enoughOOS || ...;` kết hợp với [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L872-L883): khi `3 <= oosSamples < 15`, `isRobust` mặc định bằng `true` và cộng thưởng **`+5` điểm `"WF robust"`** dù thực chất chưa đủ mẫu kiểm định!
  - [Include/QuantEdge/Engine/CalibrationEngine.mqh](../Include/QuantEdge/Engine/CalibrationEngine.mqh#L80) & [Include/QuantEdge/Engine/ProbabilityEngine.mqh](../Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1694-L1705): Co rút Brier dùng ngưỡng cứng `brier > 0.20` thay vì Brier Skill Score so với climatology $\text{BS}_{\text{clim}} = \bar{y}(1 - \bar{y})$. Ví dụ ở khung có $R:R = 2.5:1$ với win-rate thực $\bar{y} = 25\%$, dự báo vô kỹ năng luôn nói $25\%$ có $\text{Brier} = 0.25 \times 0.75 = 0.1875 < 0.20$, vượt qua cổng mà không bị co rút! Thêm vào đó, `g_signals[].predictedProb` chỉ được ghi trong khối vẽ UI bị throttle 200ms ([QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L876-L877)), có thể ghi nhầm xác suất đã qua `ApplyTimeDecay` thay vì dự báo gốc lúc mở lệnh.
- **Giải pháp:** Chỉ cộng `+5` điểm WF trong `GetTradeRecommendation` khi `oosSamples >= 15 && isRobust`; ghi `predictedProb` và `xgbPredictedProb` bất biến ngay tại lúc tạo tín hiệu (`barsAgo == 0`); tính co rút dựa trên $\text{BSS} = 1 - \text{BS} / \max(\bar{y}(1-\bar{y}), 0.05)$ (co rút về xác suất hòa vốn $1/(1+\text{RR})$ khi $\text{BSS} \le 0$).
- **Kiểm chứng đo lường được:** Với `oosSamples = 8, isWinRate = 70%, oosWinRate = 12.5%`, `wfScore` phải bằng `0` (insufficient OOS), không được cộng `+5` `"WF robust"`.

---

### Module M09: AI / XGBoost Inference, CSV Logger & Python Training Pipeline (Điểm: **1.5 / 10**)
- **Files:** [Include/QuantEdge/AI/XGBModel.mqh](../Include/QuantEdge/AI/XGBModel.mqh), [Include/QuantEdge/AI/XGBModelShadow.mqh](../Include/QuantEdge/AI/XGBModelShadow.mqh), [Include/QuantEdge/AI/XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh), [Include/QuantEdge/Data/SignalLogger.mqh](../Include/QuantEdge/Data/SignalLogger.mqh), [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py)
- **Hợp đồng In/Out:**
  - *Input:* 3 tệp CSV (`signals_*.csv`, `scoring_*.csv`, `outcomes_*.csv`), file binary `Common\Files\QuantEdge_RSI\XGBModels.bin` & `XGBModels_shadow.bin`, 25 biến feature runtime.
  - *Output:* `g_xgbProbTP1`, `BufferXGBProbTP1` (19), `BufferXGBActive` (20), trọng số trộn ensemble với Bayesian ở M07.

#### [CRIT-M09-1] 100% Nút rẽ nhánh nội bộ trong `XGBModels.bin` xuất ra `feature_index = -1`, làm cụt toàn bộ cây quyết định ngay tại nút gốc (Đã xác minh trên Binary thực tế)
- **Code Evidence & Bằng chứng thực nghiệm:**
  - [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py#L243) & [L287](../tools/quantedge_xgboost_train.py#L287): Huấn luyện trên mảng NumPy vô danh `X = df[feature_cols].values; final_model.fit(X, y)` -> `booster.trees_to_dataframe()["Feature"]` sinh tên cột mặc định là `"f0", "f1", ..., "f24"`.
  - [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py#L671-L682):
    ```python
    feat_name = node["Feature"]                  # = "f0", "f13", ... (KHÔNG PHẢI tên cột!)
    fi = FEATURE_INDEX_MAP.get(feat_name, -1)    # -> -1
    if fi < 0 and feat_name in feature_cols:     # -> False ("f13" không nằm trong feature_cols!)
        fi = feature_cols.index(feat_name)
    ```
  - [Include/QuantEdge/AI/XGBModel.mqh](../Include/QuantEdge/AI/XGBModel.mqh#L316-L317): `if(g_xgbNodes[absIdx].featureIndex < 0) return(g_xgbNodes[absIdx].leafValue);` (mà nút nội bộ được ghi `leaf_value = 0.0`!).
  - **Kết quả đọc trực tiếp 2 file binary đang deploy tại `%APPDATA%\MetaQuotes\Terminal\Common\Files\QuantEdge_RSI\`:**
    - `XGBModels.bin` (3 models: `XAUUSDc M30`, `XAUUSDc M5`, `BTCUSD M15`, 150 cây): **`internal(fi >= 0) = 0`, `internal(fi == -1) = 89`!** Riêng `BTCUSD M15` có 50/50 cây trả về `0.0` ngay tại gốc; 2 model `XAUUSDc` chỉ khác `0` ở những cây suy biến 1 nút lá duy nhất (0 lần rẽ nhánh)!
    - `XGBModels_shadow.bin` (3 models, 150 cây): **`internal(fi >= 0) = 0`, `internal(fi == -1) = 105`!**
    - (Nhánh xuất `.mqh` cũ `tree_to_mql` ở [dòng 418–434](../tools/quantedge_xgboost_train.py#L418-L434) cũng hỏng hoàn toàn: `node_map` dùng khóa số nguyên `row["Node"]` `0, 1` nhưng `recurse(node["Yes"])` truyền chuỗi `"0-1"` gây `KeyError`!).
- **Giải pháp:** Huấn luyện trực tiếp bằng `pd.DataFrame(X, columns=feature_cols)` (hoặc `xgb.DMatrix(X, feature_names=feature_cols)`), đồng thời trong `build_tree_nodes` thêm parser cho `"f<k>"`: nếu `feat_name.startswith("f") and feat_name[1:].isdigit()` thì ánh xạ `col_name = feature_cols[int(feat_name[1:])]` rồi tra `FEATURE_INDEX_MAP[col_name]`; nếu `fi < 0` ở bất kỳ nút không phải `Leaf` nào, **phải `raise ValueError` chặn không cho xuất binary hỏng**!
- **Kiểm chứng đo lường được:** Trong `export_model_binary`, chạy assertion bắt buộc: nạp lại chính file `.bin` vừa ghi bằng bộ giải mã giả lập MQL trong Python và đối chiếu trên toàn bộ ma trận `X_train_full`: $\max_i |p_{\text{MQL\_sim}}(x_i) - p_{\text{xgb\_python}}(x_i)| < 10^{-6}$, đồng thời 100% nút không phải lá phải có `0 <= feature_index < 25`.

#### [CRIT-M09-2] Thiếu `base_score` (Prior Logit Offset) trong `XGBPredict()` làm lệch xác suất ~15–23 điểm phần trăm
- **Code Evidence:** [Include/QuantEdge/AI/XGBModel.mqh](../Include/QuantEdge/AI/XGBModel.mqh#L393-L401) khởi tạo `double logit = 0.0;` rồi cộng giá trị lá của các cây và lấy `1.0 / (1.0 + MathExp(-logit))`.
- **Chứng minh thực nghiệm (đã chạy trên XGBoost 3.3.0 của môi trường dự án):**
  - Từ XGBoost $\ge 2.0$, `XGBClassifier(objective="binary:logistic")` tự động gán `base_score` bằng tỷ lệ thắng trung bình của tập huấn luyện $\bar{y}$ (ví dụ khi $\bar{y} = 0.715$, `base_score = 0.715`, tương ứng $\text{logit}_0 = \ln\frac{0.715}{0.285} = +0.920$). Giá trị lá của các cây chỉ là phần bù $\Delta\text{logit}$ quanh $\text{logit}_0$.
  - Vì `XGBModel.mqh` đặt `logit = 0.0` (ngầm giả định `base_score = 0.50`), kết quả kiểm tra thực tế cho thấy dự báo đúng `[63.37%, 70.21%, 74.06%]` bị kéo tụt xuống **`[40.81%, 48.44%, 53.23%]` (sai lệch hơn 21 điểm phần trăm!)**.
- **Giải pháp:** Hoặc cố định `"base_score": 0.5` rõ ràng trong `XGB_PARAMS` khi huấn luyện, hoặc trích xuất `base_score` từ `json.loads(booster.save_config())["learner"]["learner_model_param"]["base_score"]`, ghi `base_logit = math.log(bs / (1 - bs))` vào trường `reserved` (8-byte `double`) hoặc header mỗi model trong `.bin` và khởi tạo `double logit = g_xgbModels[modelIdx].baseLogit;`.
- **Kiểm chứng đo lường được:** Kiểm tra parity Python vs MQL trên tập dữ liệu có base-rate lệch xa 50% (ví dụ $\bar{y} = 0.25$ và $\bar{y} = 0.75$): sai số xác suất tối đa $< 10^{-5}$.

#### [CRIT-M09-3] Tráo đổi ý nghĩa và đơn vị của 3 Feature giữa Huấn luyện (CSV) và Suy luận (MQL) & Khớp hậu tố Symbol một chiều
- **Code Evidence:** Đối chiếu trực tiếp [Include/QuantEdge/Data/SignalLogger.mqh](../Include/QuantEdge/Data/SignalLogger.mqh) / [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L617-L624), [L933-L950](../QuantEdge_RSI.mq4#L933-L950) với [Include/QuantEdge/AI/XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh#L40-L63):

| Slot MQL | Tên Feature | Giá trị ghi vào CSV lúc Train | Giá trị truyền vào `XGBPredict` lúc Inference | Độ lệch / Hậu quả |
|:-:|:--|:--|:--|:--|
| `6` | `SPREAD_PIPS` | `SL_GetSpreadPips()` = `spreadPrice / 0.1` (đơn vị **pip chuẩn**, VD `2.5` trên XAUUSD) ([SignalLogger.mqh:127-132](../Include/QuantEdge/Data/SignalLogger.mqh#L127-L132)) | `sig.spreadAtSignal / MODE_POINT` (đơn vị **point**, VD `25` trên sàn 2 số lẻ hoặc `250` trên sàn 3 số lẻ!) ([XGBIntegration.mqh:46](../Include/QuantEdge/AI/XGBIntegration.mqh#L46)) | **Gấp 10x – 100x** lúc inference; luôn đi sai nhánh split của cây. |
| `8` | `MTF_AGREE_PCT` | `(int)(rec.mtfAlignRatio * 100)` $\in [0, 100]$ (% khung thời gian đồng thuận) ([QuantEdge_RSI.mq4:933](../QuantEdge_RSI.mq4#L933)) | `(int)(100.0 * g_intermarket.correlationScore)` $\in [-100, +100]$ (**điểm tương quan DXY/EURUSD!**) ([XGBIntegration.mqh:54](../Include/QuantEdge/AI/XGBIntegration.mqh#L54)) | **Tráo hoàn toàn sang biến khác** (DXY thay vì MTF!). |
| `13` | `D1_TREND` | `SL_GetMTFTrendForTF(TF_D1)` $\in \{-1, 0, +1\}$ (xu hướng khung D1) ([QuantEdge_RSI.mq4:619](../QuantEdge_RSI.mq4#L619)) | `DetectMarketRegime(Bars - 1, ...)` (regime khung hiện tại ở cuối chart, luôn `= 0` ở mặc định!) ([XGBIntegration.mqh:53](../Include/QuantEdge/AI/XGBIntegration.mqh#L53)) | **Sai cả khung thời gian lẫn hàm tính** và bị rò rỉ `Bars - 1`. |

- Ngoài ra tại [XGBModel.mqh:295-299](../Include/QuantEdge/AI/XGBModel.mqh#L295-L299), `StringFind(symbol, g_xgbModels[i].symbol) == 0` chỉ khớp khi tên model ngắn hơn tên symbol trên chart. Trong chính file `XGBModels.bin` đang deploy trên máy, tên model là `"XAUUSDc"` — nếu gắn lên chart `"XAUUSD"` hoặc `"XAUUSDm"`, `XGBFindModel` trả về `-1` (không tìm thấy model)!
- **Giải pháp:** Gom việc trích xuất toàn bộ 25 đặc trưng vào **một struct & hàm duy nhất `BuildFeatureVector(sig, outFeatures[])`** dùng chung cho cả `LogSignalEntry`/`LogScoringSnapshot`, `XGBGetPrediction` và `XGBGetShadowPrediction`; chuẩn hóa tên symbol bằng `GetCleanSymbolName()` ở cả hai phía Python và `XGBFindModel`.
- **Kiểm chứng đo lường được:** Ghi thêm file kiểm toán `xgb_feature_audit.csv` từ MQL cho 100 tín hiệu thực và chạy `engineer_features()` của Python trên CSV log của cùng 100 tín hiệu đó: 25/25 cột feature phải khớp nhau trong sai số làm tròn CSV ($\le 10^{-4}$).

#### [MAJ-M09-4] Mất/Thiếu dữ liệu khi ghép CSV, Rò rỉ thời gian đóng nhãn qua `PURGE_BARS` theo hàng, Xuất cưỡng bức Model kém chất lượng & Lệch tập mẫu Brier
- **Code Evidence:**
  - [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py#L154-L162): `outcomes.drop_duplicates(subset=["SIGNAL_ID"], keep="last")` chạy *trước* khi lọc `OUTCOME != "PENDING"` (nếu một phiên mới ghi đè dòng `PENDING` xuống cuối, nhãn đã giải quyết trước đó bị xóa!); `signals.merge(scoring, how="left")` điền `0` cho toàn bộ cột `scoring` bị thiếu (trên log thực tế của máy, 44.65% tín hiệu thiếu dòng `scoring` vì `LogScoringSnapshot` chỉ ghi cho `activeSig` trên nhánh UI redraw!).
  - [tools/quantedge_xgboost_train.py](../tools/quantedge_xgboost_train.py#L229-L239): `PURGE_BARS = 20` thực chất bỏ qua **20 hàng tín hiệu**, không kiểm tra `OUTCOME_TIME` của tập train phải nhỏ hơn `SIGNAL_TIME` đầu tiên của tập validation; và các model trong `XGBModels.bin` thực tế có `OOS AUC = 0.3798, 0.3869, 0.4704` và `Brier = 0.2643` (rớt toàn bộ cổng `validate_model`!) nhưng vẫn được xuất ra binary!
  - [Include/QuantEdge/AI/XGBIntegration.mqh](../Include/QuantEdge/AI/XGBIntegration.mqh#L180) tính Brier của XGB trên cả `outcome == -2` (Reversal = thua), trong khi [Include/QuantEdge/Engine/CalibrationEngine.mqh](../Include/QuantEdge/Engine/CalibrationEngine.mqh#L34) chỉ tính Brier của Bayesian trên `outcome` $\in \{+1, -1\}$, rồi `CombineXGBWithBayesian` lại đem hai điểm Brier trên hai mẫu số khác nhau để chia trọng số ensemble!
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L934): Ghi `MTF_TREND` vào `scoring_*.csv` bằng `(mtfAgreePctLog > 50) ? "BULL" : (mtfAgreePctLog < -50 ? "BEAR" : "NEUTRAL")` trong khi `mtfAgreePctLog` $\in [0, 100]$ là tỷ lệ đồng thuận theo hướng lệnh — khiến tín hiệu **SELL có 100% khung thời gian giảm bị ghi nhãn `"BULL"`**, còn nhãn `"BEAR"` chết vĩnh viễn!
- **Giải pháp:** Lọc `OUTCOME != "PENDING"` trước khi dedup; gộp các cột `scoring` ghi ngay cùng thời điểm với `LogSignalEntry` (1 bảng feature nguyên tử duy nhất khi nến tín hiệu đóng); purge tập train theo điều kiện thời gian thực `train.OUTCOME_TIME < val_start.SIGNAL_TIME`; cấm xuất vào `XGBModels.bin` chính thức khi `validate_model()` thất bại (`AUC <= 0.55` hoặc `Brier >= BS_clim`); thống nhất điều kiện lọc `outcome` $\in \{+1, -1\}$ giữa hai hàm tính Brier.
- **Kiểm chứng đo lường được:** Kiểm tra tập fold huấn luyện: `0` dòng train nào có `OUTCOME_TIME >= min(val.SIGNAL_TIME)`; tỷ lệ thiếu feature scoring trên log mới bằng `0%`; không có model nào trong `XGBModels.bin` có `oos_auc <= 0.55`.

---

### Module M10: Khuyến Nghị Giao Dịch, Virtual Trade Tracker & Hợp Đồng Giao Tiếp Sang EA (Điểm: **3.0 / 10**)
- **Files:** [Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L770-L970), [Include/QuantEdge/Engine/VirtualTradeTracker.mqh](../Include/QuantEdge/Engine/VirtualTradeTracker.mqh), [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L138-L212), [L582-L611](../QuantEdge_RSI.mq4#L582-L611), [L873-L1090](../QuantEdge_RSI.mq4#L873-L1090), [Experts/QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4#L411-L591), [L3111-L3224](../Experts/QuantEdge_EA_Template.mq4#L3111-L3224)
- **Hợp đồng In/Out:**
  - *Input:* Xác suất từ M07, SL/TP từ M04, bối cảnh MTF/Intermarket/Spread/WF từ M05/M08, sự kiện click chuột từ `ChartEvents.mqh`.
  - *Output:* `TradeRecommendation` (`level`, `confidence`, `ev`, `suggestedRisk`), 26 indicator buffers (`0..25`), 15 `GlobalVariables` sang EA, và nhật ký `virtual_trades_*.csv`.

#### [CRIT-M10-1] `BufferTP3` (Buffer 25) thiếu `ArraySetAsSeries(..., false)` trên MT4, ghi giá TP3 vào nến cổ nhất trên Chart thay vì nến tín hiệu
- **Code Evidence:**
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L163-L212) và [L384-L409](../QuantEdge_RSI.mq4#L384-L409):
    - Dòng 163 đăng ký `SetIndexBuffer(25, BufferTP3);`.
    - Nhưng danh sách `ArraySetAsSeries(..., false)` ở dòng 164–188 **dừng ở buffer 24** (`BufferRecSuggestedRisk`), bỏ quên `BufferTP3`!
    - Vòng lặp `for(int i = 0; i < 25; i++)` ở dòng 190 **dừng ở `24`**, bỏ quên `SetIndexEmptyValue(25, EMPTY_VALUE)`!
    - Dòng 195–212 **bỏ quên `SetIndexStyle(25, DRAW_NONE)`**!
    - Khối `fullRecalc` dòng 384–408 **bỏ quên `ArrayInitialize(BufferTP3, EMPTY_VALUE)`**!
    - ([QuantEdge_RSI.mq5](../QuantEdge_RSI.mq5#L215-L222) và [L439](../QuantEdge_RSI.mq5#L439) cũng bỏ quên `BufferTP3` ở cả 3 chỗ trên; riêng MQL5 mặc định mảng indicator là non-series nên đỡ bị đảo đầu, còn **trong MQL4 mọi buffer gắn qua `SetIndexBuffer` mặc định là `AS_SERIES = true` (`0 = nến mới nhất`)**!).
- **Cơ chế lỗi trên MT4:**
  - Khi tín hiệu xuất hiện ở nến vừa đóng `i = rates_total - 2` (ví dụ `rates_total = 10.000`, `i = 9.998`, tức `shift = 1`), lệnh `BufferTP3[i] = tp3;` ([dòng 575](../QuantEdge_RSI.mq4#L575)) ghi giá `tp3` vào **vị trí series `9.998` (cây nến cổ thứ nhì cách đây hàng tháng ở đầu bên trái chart!)**.
  - Ngược lại, khi EA đọc `ReadBufferAt(BUF_TP3, 1)` ([Experts/QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4#L3142)) trong Strategy Tester hoặc chế độ `iCustom` (tức `BufferTP3[1]` theo series), ô nhớ đó chưa từng được ghi cho nến mới nên trả về `EMPTY_VALUE`, bị dòng 3196 ép về **`tp3 = 0`** trong 100% lệnh backtest MT4!
- **Giải pháp:** Bổ sung đầy đủ `ArraySetAsSeries(BufferTP3, false);`, đổi vòng lặp dòng 190 thành `for(int i = 0; i < 26; i++)`, thêm `SetIndexStyle(25, DRAW_NONE);` và `ArrayInitialize(BufferTP3, EMPTY_VALUE);` trên cả `.mq4` và `.mq5`.
- **Kiểm chứng đo lường được:** Gọi `iCustom(Symbol(), Period(), "QuantEdge_RSI", ..., 25, 1)` ngay trên nến có tín hiệu BUY/SELL trong MT4 Strategy Tester: giá trị trả về phải thỏa `tp3 > tp2 > tp1 > entry` (BUY) và `tp3 < tp2 < tp1 < entry` (SELL), tuyệt đối khác `0` và khác `EMPTY_VALUE`.

#### [CRIT-M10-2] Cầu nối `GlobalVariable` không định danh Timeframe, ghi rời rạc 13 biến không khóa Sequence & Bất đồng bộ cấu hình Live (GV) vs Backtest (`iCustom`)
- **Code Evidence:**
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L1050-L1090), [Include/QuantEdge/Analysis/ADXAnalysis.mqh](../Include/QuantEdge/Analysis/ADXAnalysis.mqh#L257), [Include/QuantEdge/Analysis/EconCalendar.mqh](../Include/QuantEdge/Analysis/EconCalendar.mqh#L99), [Include/QuantEdge/Display/ChartEvents.mqh](../Include/QuantEdge/Display/ChartEvents.mqh#L41): Tất cả khóa GV đều chỉ ghép `+ Symbol()` (`QE_SigDir_XAUUSD`, `QE_ADXGatePassed_XAUUSD`...), **không có `Period()`**.
  - [Experts/QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4#L563-L566): `int shift = iBarShift(Symbol(), Period(), (datetime)sigTime, false);` (`exact = false`!).
  - [Experts/QuantEdge_EA_Template.mq4](../Experts/QuantEdge_EA_Template.mq4#L418-L423): Hàm `iCustom` chỉ truyền **8 input đầu tiên** (nhóm `RSI Core`), bỏ mặc ~70 input phía sau ở giá trị mặc định biên dịch của indicator!
- **Cơ chế lỗi:**
  1. **Nhiễm chéo đa khung thời gian trên Live:** Nếu trader mở 2 chart cùng `XAUUSD` (ví dụ 1 chart M1/M5 gắn Indicator để quan sát scalping và 1 chart M15 chạy EA), tín hiệu trên chart M5 ghi đè trực tiếp vào `QE_Sig*_XAUUSD`. Khi nến M15 mở mới, `iBarShift("XAUUSD", PERIOD_M15, m5SigTime, false)` ánh xạ timestamp của nến M5 rơi gọn vào `shift = 1` của M15 — khiến **EA khung M15 vào lệnh thật bằng tín hiệu, mức SL chặt và mức Risk của khung M5**! Ngay cả khi đóng chart M5, `OnDeinit` gọi `CleanupSignalGV()` xóa sạch luôn tín hiệu của chart M15!
  2. **Đọc nửa chừng (Torn Read):** Indicator gọi `PublishSignalToGV` ở dòng 583 trước khi tính xác suất, rồi mới gọi `PublishProbToGV` ở dòng 609 (hoặc chưa kịp gọi nếu `InpShowProbability = false`, để lại `QE_SigRecLv_*` cũ của tín hiệu trước đó!).
  3. **Backtest chạy khác Live:** Live đọc từ GV của indicator trên chart (với mọi input người dùng chỉnh trên indicator), nhưng Strategy Tester tắt GV (`if(!IsTesting())`) và gọi `iCustom` chỉ truyền 8 tham số đầu.
- **Giải pháp:** Định danh mọi khóa GV theo tiền tố chuẩn `"QE_" + Symbol() + "_" + IntegerToString(Period()) + "_..."`; dùng biến đếm nguyên tử `QE_..._Seq` (tăng lên số lẻ trước khi ghi, ghi toàn bộ trường kể cả `SigTime`, rồi tăng lên số chẵn khi hoàn tất; EA đọc `seq1 == seq2 && (seq1 % 2 == 0)`); truyền đồng bộ các tham số thiết yếu qua `iCustom` hoặc ưu tiên đọc buffer `iCustom` thống nhất giữa Live và Tester.
- **Kiểm chứng đo lường được:** Mở đồng thời 2 chart `XAUUSD` M1 và M15 gắn indicator, gắn EA trên M15 chạy 24h: số lần EA M15 đọc tín hiệu của M1 phải bằng `0`; đóng chart M1 không làm mất GV của chart M15.

#### [MAJ-M10-3] Truyền hai cỡ mẫu khác nhau (`totalSamples` vs `nEffT1+nEffT2`) cho cùng một tín hiệu & Biến đổi Buffer lịch sử theo thời gian
- **Code Evidence:**
  - Tại lúc nến tín hiệu vừa đóng ([QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L591-L593)): gọi `GetTradeRecommendation(..., g_currentProb.totalSamples, ...)` (bao gồm cả 200 mẫu Tier 3!) rồi xuất kết quả đó ra GV cho EA ở dòng 609 (`REC_ENTRY` / `REC_STRONG_ENTRY`).
  - Ngay bên dưới trong khối vẽ giao diện ([QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L892-L916)): lại gọi `GetTradeRecommendation(..., recN, ...)` với `recN = (int)MathRound(g_currentProb.nEffT1 + g_currentProb.nEffT2)` (**loại bỏ Tier 3!**) rồi **ghi đè ngược lại vào `BufferRecLevel[sigBarIdx]` và `BufferRecConfidence[sigBarIdx]`**!
  - Khi `fullRecalc` ([QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L464-L498)): xóa toàn bộ `BufferProb*` và `BufferRec*` của mọi tín hiệu lịch sử về `EMPTY_VALUE`, chỉ khôi phục 1 tín hiệu `g_activeSignalIndex` duy nhất ở dòng 902 (và ghi giá trị đã bị `ApplyTimeDecay` làm trôi theo thời gian!).
  - Bên trong `GetTradeRecommendation` ([Include/QuantEdge/Analysis/Normalize.mqh](../Include/QuantEdge/Analysis/Normalize.mqh#L770-L816)): 4 tham số truyền vào (`probSL`, `mtfAgreement`, `atrValue`, `signalTime`) hoàn toàn **không được sử dụng** (`mtfAgreement` có trọng số theo khung ở M05 bị vứt bỏ, tính lại trung bình không trọng số M5 ngang D1!).
- **Tác động thực tế:** Khi Tier 1+2 mới có ít mẫu (ví dụ `nEffT1 + nEffT2 = 8 < 30`) nhưng Tier 3 có `200` mẫu: ở dòng 591–609 tín hiệu đạt `REC_ENTRY` và **EA khớp lệnh thật qua GV**, trong khi ngay lập tức ở dòng 892–920 cổng `probSamples < minReqSamples` bị kích hoạt, ghi đè buffer thành `REC_WAIT ("WAIT (Low Data n=8)")` và ẩn toàn bộ đường SL/TP/Entry Zones trên màn hình!
- **Giải pháp:** Cố định một định nghĩa cỡ mẫu thống nhất (`nEffReal = round(nEffT1 + nEffT2 + w3_effective)`) ở mọi nơi gọi `GetTradeRecommendation`; lưu bản chụp quyết định gốc lúc `t = 0` (`recLevelAtEntry`, `confAtEntry`, `probTP1AtEntry`, `evAtEntry`) vào `SignalData` để khôi phục nguyên vẹn các buffer tại `fullRecalc`; chỉ cập nhật giá trị phân rã theo thời gian vào `BufferProbDecayedTP1` và `BufferProbSurvivalRatio`, tuyệt đối không ghi đè dự báo gốc tại `BufferProbTP1[sigBarIdx]`.
- **Kiểm chứng đo lường được:** Tại mọi bar `sigBarIdx` có tín hiệu, giá trị đọc từ GV lúc đóng nến, giá trị trên Dashboard lúc `barsAgo = 0`, giá trị trong `BufferRecLevel[sigBarIdx]` sau 10 nến và sau khi bấm đổi TF qua lại (`fullRecalc`) phải **trùng khớp 100%**.

#### [MAJ-M10-4] Thao tác click xem mũi tên lịch sử làm hỏng dữ liệu `VirtualTradeTracker`, kèm lỗi cận vòng lặp `g_validZoneCount` và lệch `TP2/TP3`
- **Code Evidence:**
  - [QuantEdge_RSI.mq4](../QuantEdge_RSI.mq4#L837-L854) & [L988-L1016](../QuantEdge_RSI.mq4#L988-L1016): Biến `isNewVirtualSignal` kiểm tra `activeSig.signalTime != s_lastVirtualSignalTime` dựa trên `g_activeSignalIndex` (vốn bị thay đổi khi người dùng click vào bất kỳ mũi tên lịch sử nào trong [Include/QuantEdge/Display/ChartEvents.mqh:100](../Include/QuantEdge/Display/ChartEvents.mqh#L100)!). Click vào một mũi tên cũ lập tức kích hoạt `VP_CloseAllBySignal(...)` **đóng cưỡng bức toàn bộ lệnh ảo đang chạy ở giá Bid/Ask hiện tại với nhãn `REVERSAL` (`-2`) và mở lệnh ảo mới từ tín hiệu cũ trong quá khứ**, ghi thẳng dữ liệu rác vào `virtual_trades_*.csv`!
  - [Include/QuantEdge/Engine/VirtualTradeTracker.mqh](../Include/QuantEdge/Engine/VirtualTradeTracker.mqh#L50): `for(int z = 0; z < g_validZoneCount; z++)` dùng *số lượng* zone hợp lệ làm *chỉ số cận trên* của mảng `g_entryZones[5]` — khi Zone 1 (`z=1`) không hợp lệ nhưng Zone 2 (`z=2`) hợp lệ (`g_validZoneCount = 2`), vòng lặp dừng ở `z = 1` và bỏ sót Zone 2!
  - [Include/QuantEdge/Engine/VirtualTradeTracker.mqh](../Include/QuantEdge/Engine/VirtualTradeTracker.mqh#L71-L80): Tính lại `vp.takeProfit2 = vp.entryPrice + tp1Dist * g_cfgTP2Mult` (dùng biến `g_cfg*` trực tiếp và nhân với khoảng cách `tp1Dist` đã giãn rộng của vùng Pullback thay vì dùng mức giá mục tiêu cấu trúc `sig.takeProfit2`, `sig.takeProfit3`).
- **Giải pháp:** Chuyển lời gọi `VP_CloseAllBySignal` & `OnNewSignal` ra khỏi khối UI redraw, gắn trực tiếp vào sự kiện phát hiện tín hiệu mới đóng nến (`i == rates_total - 2` ở dòng 581/679, dùng `g_signals[g_signalCount-1]`); sửa vòng lặp thành `for(int z = 0; z < 5; z++)` và gán `vp.takeProfit1/2/3 = sig.takeProfit1/2/3`.
- **Kiểm chứng đo lường được:** Replay 500 tick trên cùng dữ liệu trong hai kịch bản: (A) không tương tác chuột, (B) click 20 lần qua lại các mũi tên cũ trên chart -> tệp `virtual_trades_*.csv` xuất ra của (A) và (B) phải giống hệt nhau từng byte (SHA-256 trùng khớp 100%).

---

## 4. Lộ Trình Khắc Phục Ưu Tiên & Cổng Nghiệm Thu Định Lượng (Remediation Roadmap)

Để không rơi vào bẫy tối ưu hóa trên dữ liệu nhiễu (overfitting trên bug), quá trình sửa lỗi **bắt buộc thực hiện theo thứ tự 4 pha từ gốc nhân quả lên tầng mô hình**:

### Pha 1 — Khóa Tính Nhân Quả & Toàn Vẹn Hợp Đồng Dữ Liệu (Bắt buộc làm đầu tiên)
1. **Sửa giao tiếp Buffer & GV (M10):** Thêm `ArraySetAsSeries(BufferTP3, false)` + init cho buffer 25 (`[CRIT-M10-1]`); thêm `Period()` + `Seq` nguyên tử vào toàn bộ GlobalVariables (`[CRIT-M10-2]`); cố định snapshot dự báo tại `t=0` trong `SignalData` và thống nhất cỡ mẫu `recN` (`[MAJ-M10-3]`).
2. **Xóa toàn bộ Look-Ahead Bias (M01, M04, M05, M07):**
   - Truyền tham số thời điểm quyết định `asOfBar` xuyên suốt `ScanStoredSignalsBoth`, `ScanHistoricalATRBased`, `MeasureEdgeFromHistory`, `MeasureOptimalTPRatios`, `MeasureOptimalSLRatio`; cấm tuyệt đối mọi mẫu có `resolveBar > asOfBar` (`[CRIT-M07-2]`, `[CRIT-M04-2]`).
   - Tách Step 5.5 (`nextBar`) khỏi dự báo tại `t=0`.
   - Sửa `MTFEngine` chỉ đọc nến HTF đã đóng trước `asOfTime` và cập nhật đúng giá đóng cửa HTF (`[CRIT-M05-2]`).
   - Sửa `CandleNormalize` chỉ dùng nến chuẩn hóa đã kết thúc trước giờ đóng nến broker và sửa lịch EU DST (`[CRIT-M01-1]`, `[MAJ-M01-2]`).
- **Gate nghiệm thu Pha 1:** *Prefix Invariance Test* — Chạy indicator tới bar $T$ và chạy tới bar $T + 500$: mọi tín hiệu tại $t \le T$ phải cho cùng `caseNumber`, `entry`, `SL`, `TP1..3`, `probTP1(t=0)`, `recLevel(t=0)` với sai số bằng `0`.

### Pha 2 — Sửa Nền Tảng Toán Học Xác Suất, Tối Ưu Hóa SL/TP & Thống Kê Phiên
1. **Khử Drift giả & Sửa bộ tối ưu EV (M07, M04):** Đổi `MeasureEdgeFromHistory` sang rào cản đối xứng $\pm 1.0\text{ ATR}$ có tính spread (`[CRIT-M07-1]`); thay mục tiêu EV chân trời vô hạn + Newton ngược chiều bằng xác suất chạm hữu hạn $H$ + tìm kiếm Golden-Section bị chặn (`[CRIT-M04-1]`); đảo lại chỉ số phân vị MFE `1.0 - hitRate` và bỏ loại mẫu `maxFav == 0` (`[MAJ-M04-3]`); tôn trọng tỷ lệ quick-scalp `TP1 < SL` của `TFConfig` và bỏ ép khuyến nghị Pullback zone có $\text{EV} \le 0` (`[MAJ-M04-4]`, `[MAJ-M04-5]`).
2. **Sửa các phép tính suy biến (M05, M06, M07, M08):**
   - Thay `UpdateSpreadRegime` bằng EWMA spread thật (`[CRIT-M05-1]`).
   - Reset mảng 2D `PerCase[][]` trong `InitSessionStats()` (`[CRIT-M06-1]`) và thống nhất 1 hàm `ResolveBarrierOutcome` duy nhất có ghi `barsToTP1` riêng (`[MAJ-M06-2]`).
   - Truyền đúng `curSig.barIndex` vào `UpdateMarketState` và co giãn quanh tâm `0.50` (`[MAJ-M07-3]`); chuẩn hóa góc Tier 3 không phụ thuộc mệnh giá và khử phóng đại $N_{\text{eff}}$ (`[MAJ-M07-4]`).
   - Sửa lỗi `splitIndex >= g_outcomeCount` và thay LCG `seed % 2` bằng block-bootstrap trên $R$-multiple trong `WalkForward.mqh` (`[CRIT-M08-1]`, `[MAJ-M08-2]`, `[MAJ-M08-3]`).
- **Gate nghiệm thu Pha 2:** *Zero-Drift Synthetic Null Test* — Chạy trên 10 chuỗi giá Random Walk ($\mu = 0$, có đuôi dày & volatility clustering): `measuredEdge` trung bình phải nằm trong $[0.485, 0.515]$, `EV` trung bình trước phí $\le 0$, và tỷ lệ `REC_ENTRY` / `REC_STRONG_ENTRY` sau cổng cỡ mẫu + Walk-Forward phải $< 5\%$.

### Pha 3 — Sửa Bối Cảnh Liên Thị Trường, Làm Sạch Bộ Lọc & Tách Virtual Tracker
1. Phát hiện `Bond Price` vs `Yield` cho `US10Y` và hướng đồng `USD` cho `IntermarketAnalysis` (`[MAJ-M05-3]`); giới hạn phạt MACD cho nhóm đảo chiều, sửa cửa sổ `barShift` của ADX $R^2$/ER và hiển thị đúng trạng thái thiếu lịch kinh tế trên MT4 (`[MAJ-M05-4]`).
2. Chuyển cổng phiên Case 6 lên trước chuỗi ưu tiên (`[MAJ-M03-1]`), gỡ `greenCrossUp` thừa cho Case 8/9 (`[MAJ-M03-2]`), dọn dẹp 8 dead inputs (`[MAJ-M03-3]`), và tách `VirtualTradeTracker` khỏi sự kiện click UI (`[MAJ-M10-4]`).
- **Gate nghiệm thu Pha 3:** `tools/signal_edge.py` trên log nghiên cứu (`InpResearchLog = true`) kiểm chứng lợi thế thuần của từng Case (1..9) theo hướng BUY/SELL so với lệnh ngẫu nhiên đối chứng cùng phiên trước khi bật bất kỳ lớp DCA nào của EA.

### Pha 4 — Khôi Phục Toàn Vẹn Pipeline ML / XGBoost (M09)
1. Hợp nhất hàm dựng vector 25 đặc trưng giữa Logger và `XGBIntegration` (`[CRIT-M09-3]`); sửa `quantedge_xgboost_train.py` truyền tên cột DataFrame, kiểm tra `fi >= 0` cho 100% nút split (`[CRIT-M09-1]`), xuất và cộng `base_score` logit (`[CRIT-M09-2]`), purge theo `OUTCOME_TIME < val_start_time` và chặn xuất binary khi `oos_auc <= 0.55` hoặc `Brier >= BS_clim` (`[MAJ-M09-4]`).
2. Huấn luyện lại từ đầu trên bộ CSV sạch sau Pha 1–3 (tuyệt đối xóa bỏ 2 file `XGBModels.bin` và `XGBModels_shadow.bin` hiện tại vì cả 6 model bên trong đều hỏng nút split `fi = -1` và có OOS AUC `< 0.53`).
- **Gate nghiệm thu Pha 4:** Parity bit-exact ($\Delta p < 10^{-5}$) giữa Python `predict_proba` và MQL `XGBPredict` trên 100 tín hiệu kiểm toán, và Brier Skill Score OOS $> +0.03$ kèm `OOS AUC > 0.55` trên tập holdout theo thời gian thực.

---

## 5. Agent Fix Checklist (Theo Dõi Từng Hạng Mục)

### Pha 1 — Causality & Data Contract
- [ ] `[CRIT-M10-1]` `QuantEdge_RSI.mq4:163-212,384-409` & `QuantEdge_RSI.mq5:215-222,439` — Thêm `ArraySetAsSeries(BufferTP3, false)`, `SetIndexEmptyValue(25, EMPTY_VALUE)`, `SetIndexStyle(25, DRAW_NONE)` và `ArrayInitialize(BufferTP3, EMPTY_VALUE)`. Test: `iCustom(..., 25, 1)` trả `tp3 != 0 && tp3 != EMPTY_VALUE` khớp hướng BUY/SELL trên MT4 Tester.
- [ ] `[CRIT-M10-2]` `QuantEdge_RSI.mq4:1050-1090`, `ADXAnalysis.mqh:257`, `EconCalendar.mqh:99`, `ChartEvents.mqh:41`, `Experts/QuantEdge_EA_Template.mq4:418-423,549-591` — Namespace toàn bộ GV bằng `Symbol() + "_" + Period()`, thêm sequence lock nguyên tử (odd/even) chống torn read, đồng bộ `iCustom` params. Test: 0 cross-TF leak khi chạy đồng thời M1 + M15 cùng symbol.
- [ ] `[MAJ-M10-3]` `QuantEdge_RSI.mq4:464-498,591-609,892-916` & `Normalize.mqh:770-816` — Thống nhất định nghĩa `probSamples` giữa entry publish và buffer redraw; lưu snapshot bất biến tại `t=0` trong `SignalData`; không ghi đè `BufferProbTP1[sigBarIdx]` bằng giá trị decayed. Test: `QE_SigRecLv` == `BufferRecLevel[sigBarIdx]` lúc đóng nến, sau 10 nến và sau `fullRecalc`.
- [ ] `[CRIT-M01-1]` `Include/QuantEdge/Signal/CandleNormalize.mqh:106,145-184,258,404-405` — Chỉ đọc nến H4/D1 chuẩn hóa đã đóng hoàn toàn tại hoặc trước `brokerBarClose` (hoặc rolling H1 synthetic close), dùng `gmtOff` lịch sử theo từng `h1Time`. Test: `|g_rawRSI(at T) - g_rawRSI(after T+2h)| == 0.0`.
- [ ] `[MAJ-M01-2]` `Include/QuantEdge/Analysis/Normalize.mqh:135-141,193-213` — Sửa công thức Chủ nhật cuối cùng tháng 3 & 10 (`31 - ((dow + 31 - day) % 7)`) và hợp nhất `GetUTCHour()` với `GetUTCDatetime()`. Test: 0/8.760 giờ lệch giữa hai hàm trên toàn bộ năm 2024–2026.
- [ ] `[CRIT-M05-2]` `Include/QuantEdge/Engine/MTFEngine.mqh:115-156,198-209` — Đọc nến HTF đã đóng trước `asOfTime` (`shift >= 1`) và cập nhật đúng giá trị đóng cửa HTF trước khi đẩy vào lịch sử RAM. Test: `MTF_UpdateRamBuffer` qua 3 nến H4 khớp `0.000000` với `MTF_BuildRamBuffer`.
- [ ] `[CRIT-M04-2]` `Include/QuantEdge/Engine/SLTP.mqh:480-508,533-583,671-695` — Truyền `asOfBar` vào `MeasureOptimalTPRatios` & `MeasureOptimalSLRatio`, lọc `barIndex + timeBasedMax <= asOfBar` và `outcomeTime <= time[asOfBar]`. Test: `BufferSL/TP1..3` tại bar `T` bất biến khi thêm 400 nến sau `T`.
- [ ] `[CRIT-M07-2]` `Include/QuantEdge/Engine/ProbabilityEngine.mqh:883-893,914,943,1458-1489` — Truyền `asOfBar = curSig.barIndex` vào `ScanStoredSignalsBoth`, khớp đủ `(signalTime, caseNumber, isBuy)` & `outcomeTime <= curSig.signalTime`, tách Step 5.5 (`nextBar`) khỏi dự báo `t=0`. Test: 0 mẫu có `resolveBar > curSig.barIndex`, `probTP1(t=0)` bất biến khi mở rộng chart.

### Pha 2 — Probability Math, EV Optimizer, SessionStats & Walk-Forward
- [ ] `[CRIT-M07-1]` `Include/QuantEdge/Analysis/Normalize.mqh:478-485,571-572,631-647` — Dùng rào cản đối xứng $\pm 1.0\text{ ATR}$ (có spread) trong `MeasureEdgeFromHistory` hoặc giải ngược $\mu$ từ công thức Gambler's Ruin bất đối xứng. Test: 20.000 nến Random Walk ($\mu=0$) cho `measuredEdge` trong `0.500 ± 0.015`.
- [ ] `[CRIT-M04-1]` `Include/QuantEdge/Engine/SLTPOptimizer.mqh:16-64,230-236` & `QuantEdge_RSI.mq4:555-570` — Dùng xác suất chạm trong chân trời hữu hạn $H$ cho `_ComputeEV`, thay Newton bằng Golden-Section/Brent trên `[tpLoBound, tpHiBound]`, áp lại trần an toàn sau tối ưu. Test: `EV(optTPDist) >= max_grid EV - 1e-4` trên mọi `edge` $\in [0.51, 0.65]$.
- [ ] `[MAJ-M04-3]` `Include/QuantEdge/Engine/SLTP.mqh:560-571,598-621` — Đảo chỉ số phân vị MFE thành `(int)((1.0 - hitRate) * moveCount)`, giữ `maxFav == 0`, không cộng `bH` của nến đã chạm SL. Test: Mảng `{0..99}` trả `tp1Ratio ≈ 22` cho mục tiêu 78% hit-rate.
- [ ] `[MAJ-M04-4]` `QuantEdge_RSI.mq4:535-554,633-652` & `SLTP.mqh:623` — Entry BUY = `open[i+1] + spread`, dùng `GetActiveSLRatio()` ở hậu xử lý, không ép `RR >= 1.0` đè lên profile `TP1 < SL` của `TFConfig`. Test: `SLTP_FIXED` trên M5/M15 giữ đúng `TP1/ATR = 0.7 / 0.8`.
- [ ] `[MAJ-M04-5]` `Include/QuantEdge/Engine/SLTP.mqh:831-835,1290-1293,1395-1405` — Trả `sampleCount/level` thật cho Bayesian shrinkage, sửa dead-clamp `adaptiveMax`, bỏ ép bật Pullback zone có `EV <= 0`. Test: `riskShare == 0` cho mọi pullback zone có `EV <= 0`.
- [ ] `[CRIT-M05-1]` `Include/QuantEdge/Engine/WalkForward.mqh:671-685` & `QuantEdge_RSI.mq4:773-775` — Thay `currentSpread * (avgATR / curATR)` bằng EWMA spread thật cập nhật theo tick/nến đóng. Test: Spread x4 với ATR cố định -> `spreadRatio ≈ 4.0`; ATR x3 với spread cố định -> `spreadRatio ≈ 1.0`.
- [ ] `[CRIT-M06-1]` `Include/QuantEdge/Analysis/SessionStatistics.mqh:89-98,117-141` — Reset toàn bộ mảng 2D `winsPerCase`, `lossesPerCase`, `totalPerCase`, `winRatePerCase` trong `InitSessionStats()` và bump magic cho `QuantEdge_SESS_*.bin`. Test: $\sum_c \text{totalPerCase}[b][c] == \text{totalPerSession}[b]$ với mọi `b`.
- [ ] `[MAJ-M06-2]` `SessionStatistics.mqh:307-315` & `ProbabilityEngine.mqh:258-493` — Thống nhất 1 hàm `ResolveBarrierOutcome` chung cùng horizon & quy tắc va chạm cùng nến; ghi riêng `barsToTP1` tại lần chạm TP1 đầu tiên. Test: TP1 chạm ở bar +2 (không chạm TP3) trả `barsToTP1 == 2`.
- [ ] `[MAJ-M06-3]` `QuantEdge_RSI.mq4:585-611,752` & `SessionStatistics.mqh:549-552` — Nạp và ghép `LoadAndMergeSignalsBinary()` trước khi chấm xác suất cho bar đóng cuối cùng; lưu `configHash` trong binary header. Test: GV `QE_SigProbTP1` == `BufferProbTP1[rates_total-2]` ngay tại `fullRecalc`.
- [ ] `[MAJ-M07-3]` `Include/QuantEdge/Engine/ProbabilityEngine.mqh:685-699,1326` — Truyền `curSig.barIndex` vào `UpdateMarketState`, hoàn thiện hoặc xóa `GetVolRegimeEdgeAdjustment()`, co giãn `adjustedEdge` quanh tâm `0.50`. Test: Tất cả 4 `MarketState` có tần suất > 0% và `adjustedEdge = 0.50` bất biến qua `probMultiplier`.
- [ ] `[MAJ-M07-4]` `Include/QuantEdge/Engine/ProbabilityEngine.mqh:579,1000,1023-1032,1145-1156,1196-1217` — Chuẩn hóa góc Tier 3 theo $\sigma_{\Delta\text{RSI}}$ (bất biến mệnh giá), trừ chồng lấn khi tính $N_{\text{eff}}$ Tier 3, thêm `t2_to -= t1_to`, giữ `probTimeout` trong EV. Test: Nhân giá x100 giữ nguyên tập mẫu Tier 3 và `wrT3`.
- [ ] `[CRIT-M08-1]` `Include/QuantEdge/Engine/WalkForward.mqh:35,132,143-144` — Sửa điều kiện `splitIndex >= g_outcomeCount` (chia IS/OOS trực tiếp trên số mẫu resolved của `g_outcomes[]`). Test: Với `g_signalCount = 1.500` và `g_outcomeCount = 500`, `isSamples + oosSamples == 500`.
- [ ] `[MAJ-M08-2]` `Include/QuantEdge/Engine/WalkForward.mqh:329-340` — Thay `seed % 2` bằng bit cao của RNG (`xorshift64*`) và block-bootstrap trên chuỗi $R$-multiple thực tế. Test: 1.000 chuỗi $H_0$ ($p=0.5, R:R=1:1$) cho tỷ lệ p < 0.05 nằm trong `[3.5%, 6.5%]`.
- [ ] `[MAJ-M08-3]` `WalkForward.mqh:208-209`, `Normalize.mqh:872-883`, `CalibrationEngine.mqh:80`, `ProbabilityEngine.mqh:1694-1705`, `QuantEdge_RSI.mq4:876-877` — Tắt thưởng `+5` điểm WF khi `oosSamples < 15`; lưu `predictedProb` tại `t=0`; hiệu chuẩn co rút theo Brier Skill Score so với climatology. Test: `oosSamples = 8` cho `wfScore == 0`.

### Pha 3 — Context Filters, Case Logic & VirtualTradeTracker
- [ ] `[MAJ-M02-1]` `Normalize.mqh:296-312`, `MarketRegime.mqh:16,50-100`, `Config.mqh:102` — Tách `ComputeMarketRegime()` (luôn chạy) khỏi cổng lọc `InpUseRegimeFilter`; thống nhất Z-score góc bằng độ lệch chuẩn 2-bar $\Delta_2 G_t$. Test: `ComputeMarketRegime` trả `!= 0` trên xu hướng rõ ngay cả khi `InpUseRegimeFilter = false`.
- [ ] `[MAJ-M05-3]` `US10YAnalysis.mqh:42-43,112-115` & `IntermarketAnalysis.mqh:136-150` — Tự động phân biệt Bond Price vs Yield cho `US10Y` và ánh xạ chiều đồng `USD` theo từng symbol (`XAUUSD` vs `USDJPY` vs `EURUSD`). Test: `TNX` tăng và `ZN` giảm cùng cho `g_us10y.trend > 0`.
- [ ] `[MAJ-M05-4]` `MACDAnalysis.mqh:65-81`, `ProbabilityEngine.mqh:1500-1508`, `ADXAnalysis.mqh:64-66,105-110`, `EconCalendar.mqh:58-100` — Chỉ áp MACD penalty cho nhóm đảo chiều (`1,2,5,9`), sửa cửa sổ `i = 0..period-1` trong $R^2$/ER, và trả trạng thái `Unavailable` thay vì `"Clear"` trên MT4. Test: Case 6 BUY không bị phạt `0.90` khi MACD giảm; MT4 không xuất `QE_EconBlackout = 0.0` giả.
- [ ] `[MAJ-M03-1]` `Include/QuantEdge/Signal/RSIStrategy.mqh:54-106` — Đưa điều kiện chặn phiên Case 6 vào ngay cổng `if(GetActiveCaseEnabled(6) && case6Allowed && ...)` trước chuỗi ưu tiên. Test: Bar thỏa đồng thời Case 6 + Case 2 trong phiên Á trả về Case 2.
- [ ] `[MAJ-M03-2]` `RSIStrategy.mqh:36-37,91-97` & `SignalCases.mqh:248-264` — Gỡ `greenCrossUp`/`greenCrossDown` thừa ở nhánh Case 8/9 để kích hoạt nhánh xác nhận trễ 2 nến. Test: Vector `[40, 41.2, 46.5]` vs `[41, 41.0, 42.0]` kích hoạt Case 8 ở bar `i`.
- [ ] `[MAJ-M03-3]` `Config.mqh`, `TFConfig.mqh:238-240`, `SignalEngine.mqh`, `VolumeAnalysis.mqh`, `VolatilityAnalysis.mqh`, `SessionFilter.mqh` — Xóa hoặc đấu nối thực sự 8 dead inputs và `CalculateSignalScore`. Test: Mọi `input` trong `Config.mqh` đều có test A/B làm thay đổi output.
- [ ] `[MAJ-M03-4]` `SignalDetector.mqh:28-37` & `QuantEdge_RSI.mq4:511-529` — Cố định pha cooldown độc lập với `InpMaxBars`; tách cảnh báo `[FORMING]` khỏi buffer `shift = 0`. Test: Tập tín hiệu trong 450 nến cuối trùng khớp $\ge 99\%$ giữa `InpMaxBars = 500` và `1500`.
- [ ] `[MAJ-M10-4]` `QuantEdge_RSI.mq4:837-854,988-1016` & `VirtualTradeTracker.mqh:50,71-80` — Gắn `OnNewSignal` / `VP_CloseAllBySignal` vào sự kiện nến đóng mới (không qua `activeSig` UI); lặp `z < 5`; dùng `sig.takeProfit1/2/3`. Test: 20 lần click mũi tên cũ không làm thay đổi 1 byte nào của `virtual_trades_*.csv`.

### Pha 4 — AI / XGBoost & Training Pipeline
- [ ] `[CRIT-M09-1]` `tools/quantedge_xgboost_train.py:243,287,418-434,671-682` — Train trên `DataFrame` có `feature_names`, map `"f<k>"` -> `FEATURE_INDEX_MAP`, `raise ValueError` nếu nút không phải lá có `fi < 0`; xóa hoặc sửa `tree_to_mql`. Test: 100% nút nội bộ trong `.bin` có `0 <= feature_index < 25` và replay khớp `< 1e-6`.
- [ ] `[CRIT-M09-2]` `Include/QuantEdge/AI/XGBModel.mqh:393-401` & `tools/quantedge_xgboost_train.py` — Lưu và khởi tạo `logit = base_logit` (hoặc cố định `base_score = 0.5`). Test: Sai số parity `< 1e-5` khi base-rate là 25% và 75%.
- [ ] `[CRIT-M09-3]` `XGBIntegration.mqh:40-63`, `XGBModel.mqh:295-299`, `SignalLogger.mqh`, `QuantEdge_RSI.mq4:617-624,933-950` — Hợp nhất `BuildFeatureVector()` dùng chung cho CSV logger và `XGBPredict()` (khớp đơn vị `SPREAD_PIPS`, `MTF_AGREE_PCT`, `D1_TREND`); chuẩn hóa symbol bằng `GetCleanSymbolName()`. Test: 25/25 cột feature khớp `<= 1e-4` trên 100 tín hiệu audit.
- [ ] `[MAJ-M09-4]` `tools/quantedge_xgboost_train.py:154-162,229-239`, `XGBIntegration.mqh:180`, `QuantEdge_RSI.mq4:934` — Lọc `PENDING` trước dedup; gộp scoring vào bảng feature nguyên tử tại đóng nến; purge fold theo `OUTCOME_TIME < val_start_time`; chặn xuất model rớt gate (`AUC <= 0.55`); sửa nhãn `MTF_TREND` cho SELL. Test: 0 rò rỉ nhãn train qua `val_start`, 0% thiếu feature scoring, model xuất đạt OOS `AUC > 0.55`.
