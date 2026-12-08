---
title: "Phản Biện Kỹ Thuật Kế Hoạch Sửa Lỗi Hệ Thống QuantEdge_RSI (MT4 — XAUUSD M1)"
date: "2026-12-08"
target_plan: "Quant Report/QuantEdge_RSI_Bugfix_Execution_Plan_2026-12-07.md (v1)"
scope: "Chỉ báo QuantEdge_RSI trên MT4 — XAUUSD M1 intraday scalping (ngoài phạm vi EA trade/basket/MM)"
---

# Phản Biện Toàn Diện Kế Hoạch Triển Khai Sửa Lỗi `QuantEdge_RSI`

> **Tài liệu bị phản biện:** [QuantEdge_RSI_Bugfix_Execution_Plan_2026-12-07.md](file:///d:/Thanh/Forex/RSI_Advanced/Quant%20Report/QuantEdge_RSI_Bugfix_Execution_Plan_2026-12-07.md)  
> **Phạm vi kiểm chứng:** Chỉ báo `QuantEdge_RSI` trên MT4 (`XAUUSD` khung `M1`), đường tín hiệu gốc, SL/TP đơn lệnh, xác suất/EV, 26 buffers, ranh giới hợp đồng `iCustom`/`QE_*`, log CSV/binary và XGBoost.

---

## MỤC 0: PHẢN BIỆN NGUYÊN TẮC BẢO TOÀN & RÀNG BUỘC KỸ THUẬT (GUARDRAILS)

### [0.1 – 0.3] Thứ tự thực thi `Pha 1 → 4`, bảo toàn Working Tree & chữ ký 8 input đầu `iCustom()`
- **Ý đồ đúng:** Khóa biên nhân quả và hợp đồng ABI vị trí của `iCustom()` trước khi đụng tới thống kê xác suất và ML, không làm mất các bản vá chưa commit trên working tree.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Mâu thuẫn nội tại thứ tự pha]` Guardrail `0.1` cấm sửa xác suất/ML trước khi khóa luồng tín hiệu gốc, nhưng kế hoạch v1 lại đẩy **3 hạng mục làm thay đổi trực tiếp tập tín hiệu gốc `g_signals[]`** (`3.4` vị trí cổng phiên Case 6, `3.5` cổng cắt ngang Case 8/9, `3.7` mỏ neo cooldown & buffer `shift = 0`) xuống tận **Pha 3**. Nếu chạy Pha 1 và Pha 2 trước rồi sang Pha 3 mới đổi tập tín hiệu phát sinh, toàn bộ mẫu `g_signals[]`, phân phối MFE (`SLTP.mqh`), cỡ mẫu Tier 1/2 (`ProbabilityEngine.mqh`) và baseline CSV đo ở Pha 1–2 đều bị vô hiệu hóa và phải làm lại từ đầu.
  2. `[Rủi ro có điều kiện — Hợp đồng 8 input đầu iCustom]` Giữ nguyên 8 dòng đầu tại [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh#L73-L80) là **điều kiện cần nhưng chưa đủ** cho MT4: khi `ReadBufferAt()` tại [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L416-L424) chỉ truyền 8 tham số đầu (`"", Period, FastMA, SignalMA, BBPeriod, BBDev, Price, true`), mọi tham số từ thứ 9 trở đi của instance `iCustom` ngầm luôn nhận **giá trị mặc định compile-time** trong [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh). Nếu người dùng đổi `InpAutoTFConfig`, `InpCooldownBars` hoặc `InpSLTPMode` trên chart mà không đồng bộ mặc định trong [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh), instance trên chart và instance `iCustom` sẽ chạy hai bộ tham số khác nhau.
  3. `[Lỗi sai chắc chắn — Thiếu bước chụp Baseline trước khi sửa]` Guardrail `0.2` áp patch trực tiếp lên working tree đang có 9 file dirty mà không đóng băng snapshot CSV/buffer pre-fix làm mốc đối chứng hồi quy.
- **Lý do:**
  - Trong MT4, `iCustom(Symbol(), Period(), InpIndicatorName, ...)` tạo một instance indicator riêng theo bộ tham số truyền vào; tham số từ vị trí 9 trở đi nếu không truyền sẽ lấy compile-time default.
  - Tại [RSIStrategy.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/RSIStrategy.mqh#L99-L115) và [SignalDetector.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalDetector.mqh#L31-L39), `3.4`, `3.5`, `3.7` trực tiếp thêm/bớt phần tử `g_signals[]`, kéo theo dịch dây chuyền `lastBar` của cooldown trên toàn bộ lịch sử M1.
- **Giải pháp:**
  1. Đôn `3.4`, `3.5`, `3.7` (và các chốt bảo vệ tín hiệu M1 như lọc gap sau giờ nghỉ CME) lên **Pha 1** (trước mọi phép đo xác suất/SLTP ở Pha 2).
  2. Giữ nguyên 8 input đầu của [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh#L73-L80); đồng thời khóa quy ước: mọi tham số hiệu lực cho M1 phải nhất quán với giá trị mặc định compile-time khi `InpAutoTFConfig = true` trong [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L79-L98).
  3. Chụp `git diff > Build/working_tree_prefix.patch` và xuất baseline 26-buffer trên tập lịch sử M1 cố định trước khi sửa dòng code đầu tiên (Pha 0).
- **Nghiệm thu thay thế:**
  - *Tự động hóa 100%:* Script PowerShell kiểm tra AST/regex 8 khai báo `input` đầu tiên của [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh#L73-L80) khớp đúng tên, kiểu và thứ tự với lời gọi `iCustom` tại [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L416-L424).
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Bảo đảm tín hiệu hiển thị trên chart M1 và tín hiệu `iCustom` luôn khớp 1-1.
- **Phụ thuộc/xung đột:** Đảo vị trí `3.4`, `3.5`, `3.7` về Pha 1.

---

### [0.4] Định danh khung thời gian bằng `PeriodSeconds(PERIOD_CURRENT)/60` & Khóa GlobalVariable
- **Ý đồ đúng:** Thống nhất mã khung thời gian theo số phút giữa MT4 (`PERIOD_H1 == 60`) và MT5 (`PERIOD_H1 == 16385`).
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Kiểm chứng giả thuyết PeriodSeconds(PERIOD_CURRENT)/60]` Trên 9 khung chuẩn MT4 (`M1..MN1`), `PeriodSeconds(PERIOD_CURRENT) / 60` luôn trả đúng `1, 5, 15, 30, 60, 240, 1440, 10080, 43200` trên cả chart live lẫn Strategy Tester. Tuy nhiên, nếu gọi lúc history chưa kịp tải (`PeriodSeconds()` trả `0`) hoặc trên chart offline custom-second (`PeriodSeconds < 60`), phép chia nguyên `/ 60` cho `0` và làm va chạm khóa GV.
  2. `[Lỗi sai chắc chắn — Va chạm khóa GV khi mở 2 chart cùng Symbol + cùng TF khác input]` Khóa `QE_Sig*_<Symbol>_<TF>` chỉ phân biệt `Symbol` và `TF`. Khi trader mở **2 chart `XAUUSD M1`** trên cùng terminal MT4 (ví dụ Chart 1 chạy cấu hình chuẩn `InpRSIPeriod = 14`, Chart 2 thử nghiệm `InpRSIPeriod = 9`), cả hai cùng ghi đè lên `QE_SigDir_XAUUSD_1`... và khi đóng Chart 2, `OnDeinit -> CleanupSignalGV()` xóa sạch khóa của Chart 1!
- **Lý do:**
  - Global Variables của MT4 có phạm vi **toàn cục cấp Terminal** (`gvariables.dat`), không cô lập theo `ChartID()`.
  - Kiểm tra [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L1050-L1090) và [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L549-L591): hiện hoàn toàn thiếu thành phần phân biệt instance/input trong tên khóa.
- **Giải pháp:**
  1. Helper mã TF an toàn:
     ```mql4
     int QETFMinutes()
     {
        int sec = PeriodSeconds(PERIOD_CURRENT);
        #ifdef __MQL4__
        if(sec <= 0) return(Period());
        #endif
        return((sec >= 60) ? (sec / 60) : -sec);
     }
     ```
  2. Thêm `input string InpBridgeChannel = "";` ở **cuối** [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh) (mặc định rỗng `""` tự động sinh `Core8Hash` dạng hex 4 ký tự FNV-1a của 8 tham số lõi `RSIPeriod, FastMA, SignalMA, BBPeriod, BBDev, Price`), tạo tên khóa:
     `QE_<Tag>_<Symbol>_<TFMin>_<Ch4>` (tối đa ~30 ký tự, an toàn dưới trần `63` ký tự của MT4).
- **Nghiệm thu thay thế:**
  - *Tự động hóa 100% (MQL4 Script):* Gắn 2 indicator lên 2 chart `XAUUSD M1` (`InpRSIPeriod = 14` và `InpRSIPeriod = 9`), kiểm tra `GlobalVariablesTotal()` sinh 2 họ khóa tách biệt và gỡ Chart 2 không xóa khóa của Chart 1.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Trader scalping vàng M1 thường mở song song nhiều chart M1 đối chiếu.
- **Phụ thuộc/xung đột:** Áp dụng trực tiếp cho hạng mục `1.2`.

---

### [0.5] Chiến lược Build 4 Artifact mỗi pha vs "Làm MT4 trước, đóng băng MT5, port sau" & Kiến trúc 26 Buffer MT4
- **Ý đồ đúng:** Kiểm soát lỗi biên dịch sớm và giữ tính tương thích đa nền tảng.
- **Phán quyết:** **SỬA** (Chấp thuận **"MT4 trước, đóng băng `.mq5`, port sau cùng"** kèm kỷ luật `MQLCompat.mqh`; bác bỏ chạy `make.ps1` trần sau mỗi pha) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Chạy make.ps1 trần tự động ghi đè binary vào 5 Terminal Live]` Kiểm tra [make.ps1](file:///d:/Thanh/Forex/RSI_Advanced/make.ps1#L306-L360): chạy không tham số sẽ **copy đè `.ex4`/`.ex5` trực tiếp vào 4 terminal MT4 và 1 terminal MT5 đang chạy trên máy**, kèm 4 lần `Start-Sleep -Seconds 5` (>22 giây/lần). Đẩy code Pha 1 chưa vá toán Pha 2 vào thư mục Terminal live là rủi ro vận hành trực tiếp. Trong khi đó, [make.ps1](file:///d:/Thanh/Forex/RSI_Advanced/make.ps1#L1-L60) **đã có sẵn `-MT4BuildOnly`** biên dịch cô lập vào `Build\MT4_<timestamp>` trong `< 1 giây` mà không chạm terminal live.
  2. `[Đánh giá quyết định "MT4 trước, đóng băng MT5, port sau"]` Nên **chấp nhận có điều kiện**:
     - *Lợi ích:* Rút vòng lặp sửa–build–test xuống `< 1 giây`, tập trung 100% nguồn lực xác thực tín hiệu M1 trên MT4.
     - *Rủi ro ẩn:* `90%` logic nằm trong `Include/QuantEdge/**/*.mqh` được nối Directory Junction (`mklink /J` tại [make.ps1](file:///d:/Thanh/Forex/RSI_Advanced/make.ps1#L86-L115)) sang cả MT5. Nếu viết thẳng API MQL4-only (`MarketInfo`, `Time[]`, `DayOfWeek()`) vào `.mqh`, đến lúc port sang MT5 sẽ vỡ biên dịch hàng loạt.
     - *Điều kiện đi kèm:* Đóng băng [QuantEdge_RSI.mq5](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq5) và [QuantEdge_EA_Template.mq5](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq5) suốt Pha 1–4, **chỉ chạy `.\make.ps1 -MT4BuildOnly`**, nhưng mọi code mới trong `Include/QuantEdge/*.mqh` bắt buộc đi qua [MQLCompat.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/MQLCompat.mqh) hoặc `#ifdef __MQL5__`. Port sang `.mq5` và deploy chỉ làm ở Pha 5.
  3. `[Kiểm chứng giả thuyết 26 Buffer trên MT4]` Giới hạn 8 buffer chỉ có ở MQL4 cổ (`< Build 600`). MQL4 hiện đại (`#property strict` tại [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L24-L28)) hỗ trợ tối đa **512 buffers**; toàn bộ 26 buffer (`0..25`) đọc được trực tiếp qua `iCustom(..., bufIdx, shift)` (đã xác minh `0 errors` tại [compile.log](file:///d:/Thanh/Forex/RSI_Advanced/Build/compile.log)). Hàm `IndicatorBuffers()` chỉ dùng khi cần mảng tính toán nội bộ phụ vượt quá `#property indicator_buffers` (ở đây không cần vì cả 26 buffer đều xuất ra ngoài cho `iCustom`).
- **Lý do:** Đối chiếu trực tiếp [make.ps1](file:///d:/Thanh/Forex/RSI_Advanced/make.ps1#L37-L60), [make.ps1](file:///d:/Thanh/Forex/RSI_Advanced/make.ps1#L306-L360), [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L28), và [compile.log](file:///d:/Thanh/Forex/RSI_Advanced/Build/compile.log).
- **Giải pháp:** Đổi toàn bộ kiểm dịch biên dịch mỗi pha sang `powershell -ExecutionPolicy Bypass -File make.ps1 -MT4BuildOnly`; thêm cờ `-Deploy` riêng trong [make.ps1](file:///d:/Thanh/Forex/RSI_Advanced/make.ps1) để không tự ghi vào Terminal live; giữ đóng băng `.mq5` tới Pha 5.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* `.\make.ps1 -MT4BuildOnly` trả mã `0`, `0 errors` trong log staging, và hash `.ex4` trong thư mục Terminal live không đổi.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** — Tăng tốc vòng kiểm thử x20 và bảo vệ môi trường live.
- **Phụ thuộc/xung đột:** Áp dụng xuyên suốt Pha 1–5.

---

## PHA 1: PHẢN BIỆN CHI TIẾT (`1.1` – `1.8`)

### [1.1] `[CRIT-M10-1]` Sửa thứ tự series & khởi tạo `BufferTP3` (Buffer 25)
- **Ý đồ đúng:** Đồng bộ hướng đánh chỉ số non-series (`0` = cũ nhất, `rates_total - 1` = mới nhất) của `BufferTP3` với 25 buffer còn lại.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Thứ tự gọi SetIndexBuffer và ArraySetAsSeries trong MQL4]` Tại [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L163-L189), `SetIndexBuffer(25, BufferTP3)` reset cờ series của mảng về `true`, nên `ArraySetAsSeries(BufferTP3, false)` bắt buộc phải đứng **sau** `SetIndexBuffer(25, BufferTP3)`.
  2. `[Rủi ro có điều kiện — Quy ước EMPTY_VALUE so với 0.0]` Trong MQL4, `EMPTY_VALUE = 2147483647.0` (`0x7FFFFFFF`, kiểu `INT_MAX`), trong MQL5 là `DBL_MAX`. Vì [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L190-L212) và [L408](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L408) thiếu `SetIndexEmptyValue(25, EMPTY_VALUE)` và `ArrayInitialize(BufferTP3, EMPTY_VALUE)`, các ô trước `sigStart` chứa `0.0` (hoặc rác resize), còn sau `sigStart` chứa `EMPTY_VALUE`. Phía đọc [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3195-L3196) chỉ kiểm tra `== EMPTY_VALUE`, cần hàm kiểm tra khoảng hợp lệ `v > 0.0 && v < (double)INT_MAX`.
  3. `[Lỗi sai chắc chắn — Trượt chỉ số barIndex non-series khi MT4 backfill thêm lịch sử]` Tại [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L379), `fullRecalc` không kích hoạt nếu server bơm thêm `K > 1` nến về phía bên trái (`oldestBarTime` thay đổi hoặc `rates_total - prev_calculated > 1`), làm toàn bộ `g_signals[].barIndex` cũ bị dịch chỉ số!
- **Lý do:** Đối chiếu [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L163-L212), [L379-L409](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L379-L409), [L459](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L459), và [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3195-L3196).
- **Giải pháp:**
  1. Giữ đủ 4 bước sửa của `1.1`, kèm `Assert(!ArrayGetAsSeries(BufferTP3))` cuối `OnInit()`.
  2. Cập nhật điều kiện `fullRecalc` tại [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L379) bắt cả backfill lịch sử:
     `bool fullRecalc = (prev_calculated == 0 || rates_total < g_prevRatesTotal || prev_calculated > rates_total || curOldest != s_oldestBarTime || (rates_total - prev_calculated) > 1);`
  3. Chuẩn hóa helper `bool IsValidPriceBuf(double v) { return (v > 0.0 && v < (double)INT_MAX && MathIsValidNumber(v)); }`.
- **Nghiệm thu thay thế:** *Tự động hóa 100% (MQL4 Harness):* Quét 5.000 nến M1 XAUUSD: tại mọi `shift = 1`, nến không có tín hiệu bắt buộc `BufferTP3 == EMPTY_VALUE`; nến BUY/SELL bắt buộc `IsValidPriceBuf(TP3)` và đúng thứ tự giá (`TP3 > TP2 > TP1 > Entry > SL` hoặc ngược lại).
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Sửa ghi sai nến TP3 và chống lệch `barIndex` khi chart M1 nạp bù dữ liệu quá khứ.
- **Phụ thuộc/xung đột:** Nền tảng cho mọi harness đọc 26 buffers.

---

### [1.2] `[CRIT-M10-2]` Định danh Timeframe & Khóa Nguyên Tử (Sequence Lock) cho cầu nối GlobalVariables
- **Ý đồ đúng:** Chặn nhiễm chéo tín hiệu giữa các chart khác khung thời gian và chặn torn read giữa `PublishSignalToGV` và `PublishProbToGV`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Seqlock bất lực trước tín hiệu cũ tồn lưu trên đĩa qua phiên]` `GlobalVariableSet()` trong MT4 lưu xuống file `gvariables.dat` tới **4 tuần**. Nếu MT4 crash hoặc tắt không qua `OnDeinit`, `QE_SigSeq` trên đĩa vẫn là **số chẵn hợp lệ**! Khi mở lại trong cửa sổ `scanLimit` nến M1, `ReadSignalFromGV()` tại [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L2265), [L3112](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3112) nuốt tín hiệu ma từ phiên trước.
  2. `[Kiểm chứng giả thuyết GV trong Strategy Tester MT4 — Xác nhận GV gây phân kỳ Live vs Backtest]` Cả phía phát ([QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L582), [L608](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L608): `!IsBacktestMode()`) lẫn phía đọc ([QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L2264), [L3112](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3112): `!IsTesting()`) đều vô hiệu hóa GV trong Tester! Kết quả là Backtest đọc `100%` qua `iCustom` (`ReadBufferAt`), còn Live lại ưu tiên GV (`ReadSignalFromGV`) trước `iCustom` — phá vỡ nguyên tắc đồng nhất đường dữ liệu Live/Backtest.
  3. `[Lỗi sai chắc chắn — Thiếu kiểm tra độ tươi & lọt i == rates_total - 1]` Điều kiện `i >= rates_total - 2` ở [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L582) cho phép phát ra ở cả `shift = 0` chưa đóng; đồng thời khi `InpShowProbability == false`, `QE_SigRecLv` không được cập nhật cùng lượt, dễ sót giá trị cũ.
  4. `[Lỗi sai chắc chắn — Khóa Symbol_TF vẫn va chạm nếu mở 2 chart XAUUSD M1]` Như đã chứng minh ở `[0.4]`.
- **Lý do:** Đối chiếu [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L582-L611), [L1050-L1090](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L1050-L1090) và [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L549-L591), [L2264-L2310](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L2264-L2310), [L3111-L3149](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3111-L3149).
- **Giải pháp:**
  1. **Đặt `iCustom` (`ReadBufferAt` tại `shift = 1`) làm nguồn sự thật chính duy nhất** cho cả Live lẫn Backtest (cầu nối GV chỉ là kênh phụ trợ `InpPreferGVBridge = false`).
  2. Khi dùng GV: ngay đầu `OnInit()` gọi `CleanupSignalGV()` xóa rác phiên trước trên đĩa, sau đó đăng ký toàn bộ khóa bằng **`GlobalVariableTemp(key)`** để biến chỉ tồn tại trong RAM phiên hiện tại (tự hủy khi tắt/crash MT4).
  3. Chỉ phát GV cho nến vừa đóng xong **`i == rates_total - 2`** (`shift == 1`); ghi kèm `QE_SigPubTime_<Key> = (double)TimeCurrent()` trong thân seqlock.
  4. Phía đọc GV kiểm tra thêm độ tươi: `exactShift == 1` khi đón nến mới đóng (hoặc `1 <= exactShift <= scanLimit` và `TimeCurrent() - pubTime <= scanLimit * PeriodSeconds()` lúc startup), và dùng khóa `QE_<Tag>_<Sym>_<TFMin>_<Ch4>`.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* (a) Bơm GV giả với `seq = 4` (chẵn) từ phiên trước → chạy `OnInit()` xác nhận bị xóa sạch và chuyển sang biến Temp; (b) Chạy song song 1.000 nến đọc bằng `iCustom` vs `ReadSignalFromGV` phải khớp `100%` mọi trường.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Diệt triệt để tín hiệu ma sau restart và đảm bảo 100% Live/Backtest parity.
- **Phụ thuộc/xung đột:** Phụ thuộc `0.4` (`QETFMinutes` + `Core8Hash`) và `1.3` (snapshot `t=0`).

---

### [1.3] `[MAJ-M10-3]` Cố định Snapshot Dự Báo Tại `t=0` & Thống Nhất Cỡ Mẫu `recN`
- **Ý đồ đúng:** Khóa bất biến snapshot xác suất/EV/khuyến nghị tại lúc nến tín hiệu đóng (`t=0`) và đồng nhất cỡ mẫu giữa lúc sinh tín hiệu với UI.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Phụ thuộc ngược pha 1.3 ← 2.11]` Kế hoạch `1.3` dùng `recN = g_currentProb.totalSamples` ngay tại Pha 1 (khi `2.11` chưa sửa `totalSamples` ở [ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1211)). Suốt Pha 1, `totalSamples` bị các cửa sổ chồng lấn Tier 3 thổi lên `150–300`, vượt qua luôn ngưỡng tối thiểu `probSamples < 50` trên M1 ([MathUtils.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/MathUtils.mqh#L113)) trên 100% tín hiệu cold-start!
  2. `[Kiểm chứng giả thuyết Struct SignalData đổi layout trước khi bump SIG_BINARY_MAGIC ở 2.9]` Mở [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L627-L633): đã có chốt `structSize != (int)sizeof(SignalData)` -> `FileDelete`, **NHƯNG** nếu để tới `2.9` mới bump `SIG_BINARY_MAGIC`, mọi sửa đổi giữa chừng giữ nguyên byte size đều gây giải mã sai âm thầm. Tệ hơn, mở `StoreSignal()` tại [Globals.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Globals.mqh#L131-L165): hàm không gọi `ZeroMemory()`, khiến 4 trường cuối (`xgbShadowPredictedProb`, `optimizedEV`, `initialEV`, `wasOptimized`) trong [Structs.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Structs.mqh#L45-L49) **đang chứa rác bộ nhớ chưa khởi tạo**!
  3. `[Lỗi sai chắc chắn — Mất snapshot ở các bar i < rates_total - 2 khi fullRecalc trên Live]` Nếu chỉ tính snapshot ở `i >= rates_total - 2 || IsBacktestMode()`, khi mở chart M1 mới (hoặc đổi TF khiến `fullRecalc == true`), 10 tín hiệu gần nhất trong cửa sổ retry của EA (`shift = 2..10`) có `hasEntrySnapshot = false` và trả `EMPTY_VALUE` ở các buffer `11..24`.
- **Lý do:** Đối chiếu [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L585-L593), [L892-L895](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L892-L895), [Globals.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Globals.mqh#L131-L165), và [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L627-L633).
- **Giải pháp:**
  1. Trong Pha 1: đặt `int GetEffectiveSignalSamples(const ProbabilityResult &p)` trả **`(int)MathRound(p.nEffT1 + p.nEffT2)`** dùng thống nhất cả lúc đóng nến và UI (không nhận mẫu chồng lấn Tier 3 cho tới khi `2.11` kiểm định xong).
  2. Gọi `ZeroMemory(g_signals[g_signalCount]);` đầu hàm `StoreSignal()` trong [Globals.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Globals.mqh#L139) và **bump `SIG_BINARY_MAGIC` lên `0x5145534A` ngay tại Pha 1.3** (không đợi `2.9`).
  3. Trên Live `fullRecalc`: tính `entry*` snapshot cho ít nhất `10` tín hiệu cuối cùng (hoặc 60 nến cuối chart, chỉ tốn `< 5 ms` khi có `1.8`).
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* (a) Chụp 14 buffer `11..24` của 1 tín hiệu tại `shift = 1`; chờ 5 nến trôi sang `shift = 6` rồi kích hoạt `fullRecalc` → 11 buffer gốc phải khớp `0.000000` với lúc ở `shift = 1`; (b) Cold-start (`g_signalCount == 1`) bắt buộc trả `recN < 50` và `BufferRecLevel == REC_WAIT`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Ngăn tín hiệu lịch sử đổi màu khuyến nghị sau khi đã phát.
- **Phụ thuộc/xung đột:** Giải quyết triệt để xung đột ngược pha với `2.9` và `2.11`.

---

### [1.4] `[MAJ-M01-2]` Sửa Lịch EU DST & Hợp Nhất Hai Hàm Chuyển Đổi UTC
- **Ý đồ đúng:** Sửa công thức Chủ nhật cuối cùng bị lỗi và đồng bộ một nguồn offset UTC duy nhất cho cả `GetUTCHour` lẫn `GetUTCDatetime`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Test "8.760h × 3 năm" là Tautology]` Kiểm tra `GetUTCHour(t) == TimeHour(GetUTCDatetime(t))` khi cả hai đều gọi `GetHistoricalBrokerGMTOffset(t)` chỉ là kiểm tra `f(t) == f(t)` — sai lịch vẫn PASS!
  2. `[Lỗi sai chắc chắn — Áp lịch EU DST cho các broker vàng chạy lịch US DST (New York Close)]` Kế hoạch dòng 109 gán cứng `icmarket`, `thinkmarket` (dữ liệu trong `Build\*\history\ThinkMarkets-Demo` của chính repo này!), `pepperstone`, `xm`, `fxpro` vào `GuessEUBrokerOffset(dt)`. Thực tế các broker vàng chuẩn **New York Close (`17:00 NY = 00:00 Server`)** chuyển giữa `UTC+2` và `UTC+3` theo **US DST (Chủ nhật thứ 2 tháng 3 → Chủ nhật đầu tiên tháng 11)**, lệch tới **3–4 tuần/năm** so với EU DST!
  3. `[Kiểm chứng hệ quy chiếu giờ chuyển >= 2 và < 3]` Tham số `dt` của hàm là **giờ Server (`localTime`)**. EU DST đổi lúc **`01:00 UTC`**, tương ứng **`03:00` EET (`UTC+2`) → `04:00` EEST (`UTC+3`)** vào tháng 3 và **`04:00` EEST → `03:00` EET** vào tháng 10 (không phải `>= 2` giờ server!). US DST NY-Close đổi lúc `02:00` sáng Chủ nhật giờ NY (`06:00/07:00 UTC`, thị trường vàng đang đóng cửa cuối tuần).
  4. `[Lỗi sai chắc chắn — Bỏ qua TimeCurrent() - TimeGMT() thực tế khi chạy Live]` Chênh lệch thực tế này (trừ ngày cuối tuần khi `TimeCurrent()` đứng yên) tự phát hiện chính xác server đang theo US DST hay EU DST ở các tuần giao mùa.
  5. `[Chi phí/Lợi ích cho M1 vàng]` **Đáng làm (ROI cao)** vì sai 1 giờ UTC làm trượt đúng giờ mở cửa London (`08:00 UTC`) và NY Overlap (`12:00 UTC`) trong `InpHardCase6Asian`/`LateNY` ([RSIStrategy.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/RSIStrategy.mqh#L101-L106)) và trọng số phiên `S5`.
- **Lý do:** Đối chiếu trực tiếp [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L124-L213) và cấu trúc giờ mở phiên vàng của dữ liệu ThinkMarkets trong dự án.
- **Giải pháp:**
  1. Tách 2 hàm lịch chuẩn `GuessUSNYCloseOffset(datetime serverTime)` (CN thứ 2 tháng 3 → CN đầu tháng 11, đổi cuối tuần lúc thị trường nghỉ) và `GuessEUBrokerOffset(datetime serverTime)` (`03:00` tháng 3 / `04:00` tháng 10 giờ server), với `input ENUM_DST_SCHEDULE InpDSTSchedule = DST_AUTO;` (mặc định tự nhận diện ưu tiên US NY-Close cho symbol vàng EET).
  2. Live cross-check: khi `!IsBacktestMode()` và `TimeCurrent()` còn tươi (`TimeGMT() - TimeCurrent() < 300` lúc thị trường mở), kiểm chứng `MathRound((TimeCurrent() - TimeGMT()) / 3600.0)`: nếu khớp một trong hai lịch vào tuần giao mùa thì khóa lịch đó, nếu vẫn lệch thì ưu tiên `actualLiveOff` và log cảnh báo.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Đối chiếu output MQL4 trên toàn bộ khung 2020–2026 với **bảng vector Ground-Truth độc lập tạo từ Python `zoneinfo` (`America/New_York` và `Europe/Athens`)** — bắt buộc `0` sai lệch tại mọi biên chuyển mùa tháng 3 & tháng 11; kiểm tra trên dữ liệu `.hst` thực tế `ThinkMarkets-Demo\XAUUSD*.hst`: nến mở tuần luôn ánh xạ ổn định về `22:00 UTC` (hè Mỹ) / `23:00 UTC` (đông Mỹ).
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Giữ chuẩn xác khung giờ vàng thanh khoản cao của bộ lọc phiên.
- **Phụ thuộc/xung đột:** Nền tảng cho `SessionFilter`, `SignalLogger` và `ProbabilityEngine`.

---

### [1.5] `[CRIT-M01-1]` Xóa Look-Ahead 2–3h & Repaint Trong Chuẩn Hóa Nến H4/D1 (`CandleNormalize.mqh`)
- **Ý đồ đúng:** Ngăn gộp nến H1 tương lai vào nến H4/D1 chuẩn hóa UTC làm rò rỉ dữ liệu 2–12 giờ tới.
- **Phán quyết:** **CẮT đường gọi từ chart M1** và **HOÃN sửa sâu chế độ chart H4/D1** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Kiểm chứng đường sử dụng H4/D1 chuẩn hóa trên M1]` Trên chart M1, `ShouldNormalizeH4()` ([CandleNormalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/CandleNormalize.mqh#L57)) trả **`false`**, nên `RSICore.mqh` không dùng `CandleNormalize`. Tuy nhiên, [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L237-L238), [L418](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L418) vẫn bật `g_gmtMTFNormNeeded` để bơm dữ liệu cho [MTFEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/MTFEngine.mqh#L83), [L137](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/MTFEngine.mqh#L137) ở slot `4` (H4) và `5` (D1) — chỉ đóng góp bias phụ `±4%` xác suất và cột log `D1_TREND`.
  2. `[Lỗi sai chắc chắn trong công thức sửa của Kế hoạch 1.5 khi chạy trên chart M1]` Dòng 120 kế hoạch viết `brokerCloseUTC = GetUTCDatetime(brokerBarTime + PeriodSeconds(PERIOD_CURRENT))`. Trên **chart M1**, `PeriodSeconds(PERIOD_CURRENT) == 60` giây, trong khi `GetNormMTF_RSI` tại [CandleNormalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/CandleNormalize.mqh#L447-L459) truyền vào `bt = iTime(NULL, TF_H4, barShift)` (nến dài `14.400` giây)! Cộng `+60s` thay vì `+14400s` khiến điều kiện `openTime + 14400 <= brokerCloseUTC` **trễ thêm oan 4 giờ cho H4 và 24 giờ cho D1**!
  3. `[Lệch chuẩn thị trường Vàng với nến Chủ nhật 2 giờ]` Chuẩn hóa D1 vàng về `00:00 UTC` cắt đôi kỳ bảo trì Comex (`22:00 UTC`) và sinh ra nến Chủ nhật cụt `22:00–24:00 UTC` chỉ gồm **2 cây H1** ([CandleNormalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/CandleNormalize.mqh#L291-L343)) ngang hàng với ngày 24h trong `RSI(14)`, làm méo RSI D1 tệ hơn cả nến NY-Close native của broker!
- **Lý do:** Đối chiếu trực tiếp [CandleNormalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/CandleNormalize.mqh#L57), [L291-L343](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/CandleNormalize.mqh#L291-L343), [L443-L464](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/CandleNormalize.mqh#L443-L464), và [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L237-L238).
- **Giải pháp:** Đặt `g_gmtMTFNormNeeded = false;` mặc định khi `Period() < TF_H4` (loại bỏ hoàn toàn `CandleNormalize` khỏi pipeline M1, dùng nến H4/D1 native đã đóng qua `1.6`); hoãn sửa sâu `CandleNormalize.mqh` (truyền tường minh `sourceTFSeconds` và gộp nến Chủ nhật `< 4h`) sang sau khi hoàn thiện hệ thống M1.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Trên M1, xác nhận `g_gmtNormActive == false && g_gmtMTFNormNeeded == false` và `D1_TREND` vượt qua Prefix Invariance Test sai số `0`.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** — Triệt tiêu look-ahead từ H4/D1 chuẩn hóa mà không tốn công tái cấu trúc nến Chủ nhật.
- **Phụ thuộc/xung đột:** Giao quyền đọc HTF nhân quả cho `1.6`.

---

### [1.6] `[CRIT-M05-2]` Sửa Đóng Băng & Đọc Nến Chưa Đóng Trong `MTFEngine.mqh`
- **Ý đồ đúng:** Sửa lỗi `b = 0` không cập nhật/ghi đè quá khứ trong `MTF_UpdateRamBuffer` và bỏ look-ahead từ giá đóng cửa cuối của nến HTF tương lai trong backtest.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — RefreshMTFData bị bỏ qua khi fullRecalc hoặc không đồng bộ theo bar lịch sử i]` Tại [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L441-L442), `RefreshMTFData()` đứng **ngoài** vòng lặp tín hiệu `for(int i = sigStart; i < rates_total; i++)` và bị tắt khi `fullRecalc == true`! Trong Strategy Tester, tín hiệu đầu kỳ đang dùng trạng thái MTF đứng yên hoặc sai bar.
  2. `[Đánh đổi định lượng M1 vàng: "Closed HTF Only" gây trễ tới 60–239 phút vs "Causal As-Of HTF"]` Nếu chỉ đọc nến HTF đã đóng (`shift >= 1`), khi vàng bứt phá `\$25–\$40` trong 8 phút sau tin lúc `08:05 UTC` hoặc `12:35 UTC`, các khung H1 và H4 vẫn giữ nguyên xu hướng giảm của giờ/4 giờ trước suốt **55–235 phút tiếp theo**, phạt oan `-4%` lên các lệnh BUY thuận sóng mới! Ngược lại, nếu dựng HTF **"as-of" nhân quả tại thời điểm đóng nến M1 `close[i]`** bằng cách lấy trạng thái Wilder `(avgGain_prev, avgLoss_prev, close_prev)` của cây nến HTF đã đóng liền trước kết hợp 1 bước cập nhật từ `close[i]`, ta đạt được **Zero look-ahead + Zero repaint trên nến M1 đã đóng + Zero latency**. Tuy nhiên phương án `As-Of` có độ nhạy nhiễu cao hơn đầu giờ khi nến HTF vừa mở.
- **Lý do:** Đối chiếu [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L441-L442) và [MTFEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/MTFEngine.mqh#L59-L273).
- **Giải pháp:**
  1. Cài đặt `RefreshMTFDataAsOf(datetime asOfCloseTime, double asOfM1Close)` được gọi tại **mỗi tín hiệu** được chấm điểm.
  2. Hỗ trợ 2 chế độ qua cờ ablation `InpMTFCausalMode`: `MTF_CLOSED_BAR` (chỉ nến HTF đã đóng `<= asOfCloseTime`) và `MTF_ASOF_CLOSE` (1-step Wilder update nhân quả từ `asOfM1Close`).
  3. **Chọn phương án bằng Ablation có chi phí trên M1:** So sánh `OOS Brier` và `OOS net EV` giữa 3 nhóm `(Tắt MTF edge, MTF_CLOSED_BAR, MTF_ASOF_CLOSE)` qua `tools/signal_edge.py` trên dữ liệu M1 6–12 tháng trước khi khóa mặc định.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Prefix Causality Test cho cả 2 chế độ tại thời điểm `08:17` (cắt ở `08:18` vs chạy tới `16:00`) phải cho `CalculateMTFAgreement()` và `probTP1` khớp `0.000000`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Khử đóng băng MTF trong Tester và giải quyết độ trễ sóng tin tức M1.
- **Phụ thuộc/xung đột:** Dùng dữ liệu H4/D1 native nhờ `1.5`.

---

### [1.7] `[CRIT-M04-2]` Khóa Thời Điểm Quyết Định (`asOfBar`) Trong `SLTP.mqh`
- **Ý đồ đúng:** Cấm các hàm `MeasureOptimalTPRatios`, `MeasureOptimalSLRatio`, `MeasureZoneReachProb` đọc giá tương lai vượt quá cây nến `barIndex`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Treo CPU đơn luồng MT4 nếu quét lại từ đầu theo từng asOfBar]` Trên MT4 đơn luồng, mỗi lần chạy không cache của `MeasureOptimalTPRatios` ([SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L569-L660)) thực hiện ~`35.000` lời gọi `iRSI/iATR/iHigh/iLow`. Khi gắn khóa cache theo `asOfBar` (thay đổi ở mọi tín hiệu → cache hit = `0%`), 1 lượt `fullRecalc` (`500` nến, `~50` tín hiệu) tốn ~`1,75 triệu` calls; còn 1 năm M1 Tester (`350.000` nến, `~15.000` tín hiệu) tốn **`5,25 × 10^8` calls** (treo hàng giờ!).
  2. `[Lỗi sai chắc chắn — Kế hoạch 1.7 trộn lẫn hệ tọa độ Series d và Non-Series barIndex]` Dòng 147 của kế hoạch viết `deepEnd = MathMin(barIndex - maxFwd - 1, totalBars - maxFwd - 10)` cho Phase 2 của `MeasureOptimalTPRatios`. Nhưng trong mã nguồn thực tế ([SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L583-L619)), `barIndex` là **Non-Series** (`0 = cũ nhất`), còn biến lặp `d` của Phase 2 lại là **Series Shift (`0 = mới nhất`)** và vẫn bắt đầu từ `maxFwd + 2` (sát cuối tương lai)! Áp công thức `deepEnd` đó vẫn quét xuyên tương lai `d ∈ [62 .. asOfShift]`! Điều kiện đúng theo Series Shift là **cận dưới `d >= asOfShift + maxFwd`**, hoặc chuyển toàn bộ sang Non-Series!
- **Lý do:** Đối chiếu [SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L533-L625) và [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L541).
- **Giải pháp:**
  1. **Thống nhất 1 hệ tọa độ Non-Series + Tiền tính 1 lần + Con trỏ tăng dần `asOfCursor` $O(1)$:** Mỗi nến mới tiền tính 1 lần `g_barMFE_ATR[k]` (với `k + maxFwd < rates_total`). Duy trì con trỏ đơn điệu `s_cursorOrigin` tăng tới `barIndex - maxFwd` (mọi mẫu đã đóng đủ `maxFwd` bar trước `barIndex`) và lưu vào ring buffer trượt — giảm toàn bộ bài backtest 1 năm từ $O(N_{\text{sig}}\cdot N_{\text{deep}}\cdot H)$ xuống **$O(N_{\text{bars}}\cdot H)$**!
  2. **Ngân sách CPU cứng trên MT4 M1:** `fullRecalc` (`InpMaxBars = 500`, bao gồm cả `1.7` + `1.8`) **$\le 50\text{ ms}$**; đóng nến M1 mới **$\le 2.0\text{ ms}$**; tick trong nến **$\le 0.2\text{ ms}$**; Tester M1 1 năm **$\le 45\text{ s}$**.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* (a) Macro debug `CAUSAL_HIGH(idx, asOfIdx)` assert fail nếu đọc bất kỳ `idx > asOfIdx`; (b) Đo `GetMicrosecondCount()` cho `fullRecalc` 5.000 nến M1 phải `< 150 ms` (`< 30 ms` cho 500 nến).
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Vừa triệt tiêu lỗi tọa độ look-ahead trong kế hoạch v1, vừa giữ MT4 M1 chạy mượt không treo chart.
- **Phụ thuộc/xung đột:** Dùng chung bộ tiền tính phẳng và ngân sách CPU với `1.8`.

---

### [1.8] `[CRIT-M07-2]` Xóa Look-Ahead Trong `ProbabilityEngine.mqh` (Tier 1/2/3 & Step 5.5)
- **Ý đồ đúng:** Khóa biên nhân quả tại `curSig.barIndex` cho Tier 1, Tier 2, Tier 3, `MeasureEdgeFromHistory` và tách `1-Bar Price Confirmation` khỏi dự báo `t=0`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Lỗi trộn tọa độ Series vs Non-Series ở ScanHistoricalATRBased và MeasureEdgeFromHistory]` Tương tự `1.7`, dòng 163 của kế hoạch gán `curSig.barIndex` (Non-Series) làm cận trên của vòng lặp `for(int b = maxFwd + 2; b < searchEnd; b++)` vốn dùng **Series Shift `b`** trong [ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L975-L1020) và [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L540-L605) — vẫn gây look-ahead sang vùng tương lai cuối chart!
  2. `[Lỗi sai chắc chắn — Nổ CPU O(N_sig * N_scan * H) trên M1]` Gắn cache theo `curSig.barIndex` không tái sử dụng được qua các tín hiệu liền kề, gây `~2 tỷ` truy vấn series cho 1 năm M1 Tester.
  3. `[Rủi ro có điều kiện — Thiên lệch Right-Censoring khi mô phỏng simEndBar = curSig.barIndex]` Nếu một tín hiệu trước đó mở cách đây 4 nến và chưa chạm cả SL lẫn TP1 tính tới `curSig.barIndex`, hàm `ScanStoredSignalsBoth` hiện tại đếm mọi lệnh không chạm TP1 thành **thất bại (`0%` WR)** ở mẫu số — dìm xác suất oan khi tín hiệu nổ dày! Các lệnh chưa chạm rào tới `curSig.barIndex` bắt buộc phải **bỏ qua (right-censored)**, chỉ đưa vào mẫu nếu đã thực sự chạm TP1 hoặc SL trước/tại `curSig.barIndex`.
  4. `[Rủi ro có điều kiện — Đánh nhầm g_outcomes[oIdx] sau khi trượt cắt 500 phần tử]` Khớp `outcomeOverride` phải dùng tìm kiếm nhị phân theo `(signalTime, caseNumber, isBuy)` chứ không khớp mảng.
- **Lý do:** Đối chiếu [ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L525-L605), [L975-L1020](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L975-L1020), [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L540-L605), và [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L787-L794).
- **Giải pháp:**
  1. Lưu `int simResolveBar` (non-series) và `datetime simResolveTime` trong `SignalData`: khi `CalculateProbability` chấm cho `curSig`, điều kiện nhân quả + không right-censoring ở Tier 1/2 chỉ còn **`if(g_signals[s].simResolveBar <= 0 || g_signals[s].simResolveBar > curSig.barIndex) continue;`** (`O(1)`, không cần mô phỏng lại!).
  2. Tiền tính 1 lần mỗi bar mảng rào đối xứng `g_barSymHit[k]` & `g_barSymResolveIdx[k]`:
     - `MeasureEdgeFromHistory` cập nhật bộ đếm tăng dần `O(1)` khi `g_barSymResolveIdx[k] <= curSig.barIndex`.
     - Tier 3 duyệt `<= 200` chỉ số đã giải quyết (`g_barSymResolveIdx[k] <= curSig.barIndex`) để nhân trọng số tương đồng $S_1..S_5$ (~`3 µs`/tín hiệu, không còn vòng 40-bar bên trong).
  3. Tách Step 5.5 (`1-Bar Price Confirmation`) chỉ cập nhật `decayedProbTP1` khi `barsAgo >= 1`, giữ nguyên sạch ở `t=0`.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* (a) Prefix Invariance Test $T$ vs $T+3000$ nến M1 cho `probTP1(t=0)`, `totalSamples` khớp `0.000000` và `g_causalityViolations == 0`; (b) Burst Censorship Test (4 tín hiệu cách nhau 5 nến, `timeBasedMax = 30`) xác nhận các lệnh đang mở không bị đếm thành thua; (c) 1.000 lần gọi `CalculateProbability` `< 80 ms`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Bảo đảm dự báo xác suất sạch look-ahead và đủ nhanh cho vận hành/backtest M1.
- **Phụ thuộc/xung đột:** Gắn chặt với `1.3`, `1.7`, `2.1`, `2.9`, `2.11`.

---

## PHA 2: PHẢN BIỆN CHI TIẾT (`2.1` – `2.14`)

### [2.1] `[CRIT-M07-1]` Khử Drift Giả Bằng Rào Cản Đối Xứng $\pm 1.0\text{ ATR}$ Trong `MeasureEdgeFromHistory`
- **Ý đồ đúng:** Xóa độ lệch dương giả tạo (`~0.60` trên bước đi ngẫu nhiên) sinh ra từ việc kiểm tra một chiều `MFE >= 1.0 ATR` không kèm rào thua `-1.0 ATR` và không đồng bộ kiểm tra Bid/Ask.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Chính sách chạm kép cùng nến chưa đối xứng sẽ làm lệch âm edge]` Nếu trên nến chạm cả `+1.0 ATR` và `-1.0 ATR` cùng lúc mà áp dụng `SL-first (-1)` như mục `2.8`, kỳ vọng $\mathbb{E}[\hat{p}]$ trên bước đi ngẫu nhiên $\mu = 0$ sẽ tụt xuống `< 0.50` (trên M1 nến có `range >= 2.0 ATR` chiếm ~3%–6% giờ tin tức, tạo thiên lệch âm `-1.5%..-3%` ngay vào gốc `edge`).
  2. `[Lỗi sai chắc chắn — Kiểm định 20.000 nến với dung sai ±0.015 sai cỡ mẫu hiệu dụng]` 20.000 nến M1 không tương ứng 20.000 sự kiện Bernoulli độc lập! Thời gian chạm rào $\pm 1.0\text{ ATR}$ trung bình $\tau \approx 6\text{–}10$ nến, nên khi lấy các sự kiện không chồng lấn, cỡ mẫu thực tế chỉ là $N_{\text{events}} \approx 2.000\text{–}3.000$. Với $N_{\text{events}} = 2.500$, sai số chuẩn là $\text{SE} = \frac{0.5}{\sqrt{2500}} = 0.010$ (khoảng tin cậy 95% là $\pm 0.0196$). Ngưỡng $\pm 0.015$ ($1.5\,\sigma$) sẽ làm test hợp lệ bị **fail giả ~13.4%** số lần chạy!
  3. `[Rủi ro có điều kiện — Nhập nhằng giữa đo drift vật lý của giá và trừ chi phí spread ở SELL]` Ở Phase 2 (`Normalize.mqh:629-648`), nếu cộng `spread` cố định vào OHLC chỉ cho SELL mà `BUY` dùng trực tiếp Bid, cùng một chuỗi nến đối xứng không drift sẽ cho $\hat{p}_{\text{BUY}} = 0.50$ nhưng $\hat{p}_{\text{SELL}} < 0.50$, làm méo nhận định drift nội tại của case tín hiệu (trong khi chi phí spread đã phải hạch toán riêng ở `EV_net` và `P(TP1)` thực chiến).
- **Lý do:** Tính chất đối xứng Martingale của Brownian Motion không drift $P(T_{+a} < T_{-a}) = \frac{a}{a + a} = 0.50$ trên giá Mid/Bid; đối chiếu [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L564-L580) và [L629-L648](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L629-L648).
- **Giải pháp:**
  1. Đo drift vật lý thuần của giá trên **Bid-to-Bid (rào đối xứng ±1.0 ATR quanh `open[k+1]`)** cho `MeasureEdgeFromHistory`: mọi nến chạm cả hai biên cùng lúc bắt buộc xử lý đối xứng tuyệt đối: **cộng `+0.5` vào tử số thắng và `+1.0` vào mẫu số** (hoặc loại bỏ khỏi phép tính edge đối xứng), bảo đảm $\mathbb{E}[\hat{p} \mid \mu = 0] \equiv 0.500000$. Chi phí `spread + slippage` được tính tường minh trong `ProbabilityEngine` (`SL/TP` có spread) và `SLTPOptimizer` (`C_rt`).
  2. Test GBM sửa thành $\ge 50.000$ nến (thu được $N_{\text{events}} \ge 5.000$ sự kiện không chồng lấn) và nghiệm thu bằng thống kê $z$ chính xác theo số sự kiện:
     $$|z| = \frac{|\hat{p} - 0.50|}{0.5 / \sqrt{N_{\text{events}}}} < 2.58 \quad (\alpha = 0.01)$$
- **Nghiệm thu thay thế:** *Tự động hóa 100% (Python Oracle + MQL4 Test):* Chạy trên 50.000 nến GBM $\mu = 0$ (cố định `seed = 42`) cả ở BUY lẫn SELL: `|z_BUY| < 2.58`, `|z_SELL| < 2.58` và $|\hat{p}_{\text{BUY}} + \hat{p}_{\text{SELL}} - 1.0| < 0.005$.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Khử hoàn toàn ảo giác edge `0.60` trên nhiễu trắng vốn bóp méo toàn bộ xác suất đầu ra.
- **Phụ thuộc/xung đột:** Dùng chung mảng tiền tính `g_barSymHit[k]` với `1.8` và `2.11`.

---

### [2.2] `[CRIT-M04-1]` Sửa Hàm Mục Tiêu EV Hữu Hạn & Bộ Tìm Kiếm `SLTPOptimizer`
- **Ý đồ đúng:** Sửa hàm mục tiêu đơn điệu tăng `EV` và bộ tối ưu Newton đi ngược dấu bằng mô hình chân trời hữu hạn $H$ có cực đại bị chặn và thuật toán tìm kiếm không cần đạo hàm.
- **Phán quyết:** **HOÃN bật mặc định trên M1 vàng** (đặt mặc định `InpSLTPMode = SLTP_FIXED`), đồng thời **SỬA** toàn bộ công thức `_ComputeEV` — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Đồng nhất ATR với độ lệch chuẩn 1-bar σ thiếu hệ số quy đổi]` Kế hoạch (dòng 190) dùng trực tiếp $\text{tpU} = \text{tpDist}/\text{ATR}$ trong $2\Phi(-\text{tpU}/\sqrt{H})$. Theo định lý biên độ Parkinson (1980) cho Brownian Motion, $\mathbb{E}[H_t - L_t] = \sqrt{8/\pi}\,\sigma_c \approx 1.5958\,\sigma_c$, nên $\sigma_c \approx 0.627\,\text{ATR}$ (trên M1 XAUUSD thực tế $\kappa = \sigma_c / \text{ATR}_{14} \approx 0.62\text{–}0.72$). Bỏ qua hệ số $\kappa$ làm **phóng đại phương sai $\sigma^2$ gấp `2.5x`**, đánh giá quá cao xác suất chạm TP xa trong $H$ nến!
  2. `[Lỗi sai chắc chắn — Nhân p_GR với xác suất 1 rào và phạt -1R cho lệnh Timeout]` Công thức $p_{\text{eff}} = p_{\text{GR}} \cdot 2\Phi(-\text{tpU}/\sqrt{H})$: (a) bỏ qua việc các quỹ đạo bị **hấp thụ tại SL `-a` trước khi tới $H$** (với $a = 0.88\text{ ATR} < b = 2.0\text{ ATR}$, SL hấp thụ phần lớn đường đi); và (b) gán `(1 - p_eff)` chịu **lỗ trọn `-1.0R`**, tương đương giả định mọi lệnh hết giờ $H$ đều biến thành thua trọn SL (thực tế lệnh timeout có kỳ vọng $\bar{R}_{\text{TO}} \approx 0$ hoặc hơi dương nếu $\mu > 0$).
  3. `[Lỗi sai chắc chắn — EV thiếu hoàn toàn chi phí giao dịch thực tế của M1 vàng]` Trên XAUUSD M1, `SL = 0.88 ATR ≈ \$0.70–\$0.95`, trong khi chi phí khứ hồi `C_rt = spread + commission + 2*slip ≈ \$0.20–\$0.35`, chiếm **`25%–45%` của `1R`**! Bỏ qua $c_R = C_{\text{rt}} / \text{slDist}$ trong `_ComputeEV` sẽ khiến bộ tối ưu ưa chuộng `SL/TP` quá nhỏ có `EV_gross > 0` nhưng **`EV_net < 0` nặng**!
  4. `[Rủi ro có điều kiện — Golden-Section có thể kẹt cực trị địa phương nếu hàm EV không đơn đỉnh]` Khi ghép chi phí $\propto 1/\text{slDist}$ và phân phối 2 rào hữu hạn, bề mặt EV có thể uốn lõm gần biên; chạy thẳng Golden-Section không quét lưới thô trước không bảo đảm hội tụ đúng đỉnh toàn cục.
- **Lý do:** Đối chiếu [SLTPOptimizer.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTPOptimizer.mqh#L16-L91), [L167-L270](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTPOptimizer.mqh#L167-L270), và đặc thù chi phí scalping XAUUSD M1.
- **Giải pháp:**
  1. **Công thức EV ròng đầy đủ (tính theo `R` gộp `slDist`) cho MỘT tín hiệu đơn lẻ:**
     Đặt $\kappa = \text{Clamp}(\text{SD}_{100}(\Delta\text{Close}) / \text{ATR}, 0.50, 0.85)$ (mặc định `0.65`), $\tilde{a} = \frac{\text{slDist}}{\kappa\,\text{ATR}}$, $\tilde{b} = \frac{\text{tpDist}}{\kappa\,\text{ATR}}$, drift $\tilde{\mu} = 2\,\text{edge} - 1$. Với $H = \max(\text{GetMaxForwardBarsForTimeframe()}, 4)$:
     $$P_{\text{hit}}(\tilde{a},\tilde{b},H) = 1 - \exp\!\left(-\frac{\pi^2 H}{2(\tilde{a}+\tilde{b})^2} - \frac{\tilde{\mu}^2 H}{2}\right)$$
     $$P_{\text{TP}}(H) = p_{\text{GR}}(\tilde{a},\tilde{b},\text{edge})\cdot P_{\text{hit}}, \qquad P_{\text{SL}}(H) = \big(1 - p_{\text{GR}}\big)\cdot P_{\text{hit}}, \qquad P_{\text{TO}}(H) = 1 - P_{\text{hit}}$$
     $$\text{EV}_{\text{net}}(a,b,H) = P_{\text{TP}}(H)\cdot\frac{b}{a} - P_{\text{SL}}(H)\cdot 1.0 + P_{\text{TO}}(H)\cdot \frac{\tilde{\mu}\,\kappa\sqrt{H}\cdot 0.25}{a} - \frac{C_{\text{rt}}}{a\cdot\text{ATR}}$$
     trong đó $C_{\text{rt}} = \text{curSpread} + \text{commPrice} + 2\cdot\text{slipPrice}$.
  2. **Quét lưới 2 bước:** Đánh giá `9` điểm chia đều trên `[tpSearchLo, tpSearchHi]` tìm đỉnh `k*`, rồi chạy `6` bước Golden-Section trên `[grid[k*-1], grid[k*+1]]`.
  3. **Chi phí/Lợi ích cho M1:** Vì $\text{edge}$ M1 rất sát `0.50` và nhiễu tham số $\kappa$ lớn, đặt mặc định M1 là **`SLTP_FIXED`**, hoãn bật `SLTP_EV_OPTIMIZED` cho tới khi kiểm chứng nó thắng `SLTP_FIXED` sau phí trên Walk-Forward OOS.
- **Nghiệm thu thay thế:** *Tự động hóa 100% (Python Reference vs MQL4):* (a) So khớp `_ComputeEV` giữa MQL4 và Monte Carlo 100.000 quỹ đạo Brownian 2-rào có chi phí $C_{\text{rt}}$ (sai số tương đối vùng đỉnh $< 5\%$); (b) Chứng minh $\arg\max_{b} \text{EV}_{\text{net}}$ hữu hạn, đơn điệu tăng theo `edge` và đẩy `TP` xa hơn khi $C_{\text{rt}}$ tăng.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** (nếu giữ `SLTP_FIXED`), **Cao** (nếu bật `SLTP_EV_OPTIMIZED` vì lúc đó quyết định trực tiếp `BufferSL`/`BufferTP1..3`).
- **Phụ thuộc/xung đột:** Phụ thuộc `2.1` (edge không drift giả) và `2.4` (profile `TFConfig` M1).

---

### [2.3] `[MAJ-M04-3]` Sửa Ngược Phân Vị MFE & Nhiễm MFE Trên Nến Chạm SL
- **Ý đồ đúng:** Sửa lỗi đánh chỉ số ngược khiến TP1 được ăn tỷ lệ chạm ~22% và TP3 ăn tỷ lệ ~78%, đồng thời loại thiên lệch sống sót khi chỉ thu mẫu `maxFav > 0`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Bẫy Sub-distribution (Competing-Risk Collapse) khi áp phân vị cố định lên toàn bộ mẫu kể cả thua SL]` Kế hoạch `2.3` sửa rất đúng ở hai chỗ: (i) cắt `maxFav` tại thời điểm chạm `SL`, và (ii) đưa tất cả mẫu kể cả `maxFav == 0` vào mảng `moveRatios`. **NHƯNG**, khi `45%–55%` số mẫu chạm `SL` sớm với `maxFav` chỉ quanh `0.00–0.25 ATR`, việc lấy phân vị cố định `quantile = 1 - 0.65 = 0.35` trên mảng *toàn phần* chắc chắn rơi vào phần đuôi dưới của **các lệnh đã chết tại SL**, ép **`tp1Ratio ≈ 0.12–0.25 ATR`** (`\$0.15`, nhỏ hơn cả spread M1 vàng)! Đây là lý do toán học bắt buộc không được ánh xạ trực tiếp `1 - hitRate` lên phân phối hỗn hợp bị kiểm duyệt bởi SL.
  2. `[Rủi ro có điều kiện]` Trên nến chạm `SL` đồng thời có thể đi thuận trước đó (cùng 1 nến vừa tạo râu thuận lợi vừa quét SL), bỏ `bH` của nến chạm SL là an toàn bảo thủ.
- **Lý do:** Đối chiếu [SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L555-L626): phân phối của $\text{MFE}_{\tau_{\text{SL}} \wedge H}$ là sub-distribution của biến cố sống sót trước SL chứ không phải phân phối MFE vô điều kiện.
- **Giải pháp:**
  1. Giữ nguyên: check `SL` trước khi cập nhật `maxFav` và ghi nhận cả mẫu `maxFav == 0`.
  2. Với **`TP1`**: bỏ cách lấy phân vị vô điều kiện cố định `0.35`. Thay vào đó, tìm `tp1Ratio` trên lưới rời rạc `r ∈ {0.6, 0.7, 0.8, 0.9, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0}` cực đại hóa **EV thực nghiệm có trừ chi phí**:
     $$\widehat{\text{EV}}(r) = \frac{1}{N}\sum_{k=1}^N \Big( \mathbb{I}(m_k \ge r)\cdot \frac{r}{\text{slRatio}} - \mathbb{I}(m_k < r \wedge \text{hitSL}_k)\cdot 1.0 - c_R \Big)$$
     (trong đó $m_k$ là `MFE_preSL / ATR` của mẫu $k$).
  3. Với **`TP2` và `TP3`**: tính phân vị có điều kiện trên **tập con những mẫu thắng được `TP1`** (`m_k >= tp1Ratio`): lấy phân vị `0.50` cho `TP2` và `0.75` cho `TP3`, bảo đảm `tp1Ratio < tp2Ratio < tp3Ratio` và không bao giờ tụt xuống vùng nhiễu dưới spread.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Cho tập mẫu tổng hợp gồm 50 lệnh SL có `mfe ∈ [0.0, 0.25]` và 50 lệnh thắng có `mfe ∈ [0.8, 2.5]` (`slRatio = 1.0, c_R = 0.25`): xác nhận thuật toán chọn `tp1Ratio >= 0.8` (`EV_net > 0`) thay vì rơi vào `0.17` (`EV_net < 0`), và `tp1 < tp2 < tp3`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** (khi chạy `SLTP_DYNAMIC`), **Thấp** (khi dùng `SLTP_FIXED`).
- **Phụ thuộc/xung đột:** Dựa trên vòng con trỏ nhân quả `asOfCursor` của `1.7`.

---

### [2.4] `[MAJ-M04-4]` Sửa Entry Slippage & Bỏ Cưỡng Bức `R:R >= 1.0` Đè Lên `TFConfig`
- **Ý đồ đúng:** Sửa trượt giá mô phỏng quá tay `0.15 * ATR`, thay `InpSLRatio` tĩnh bằng `GetActiveSLRatio()` và không phá cấu hình scalping từ `TFConfig.mqh`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Kiểm chứng TFConfig cho M1]` Kiểm tra trực tiếp [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L79-L98): hệ thống **ĐÃ CÓ profile M1**: `g_cfgSLRatio = 0.8; g_cfgTPRatio = 1.0; g_cfgTP2Mult = 2.0; g_cfgTP3Mult = 3.5; g_cfgSLTPMethod = 0 (ATR); g_cfgCooldown = 5; g_cfgAngle = 8.0;` và **`g_cfgCase[6] = true; g_cfgCase[7] = true;`**. Kế hoạch v1 chỉ nhắc `M5/M15` mà bỏ qua hai điểm cốt lõi của M1:
     - **Điểm A (Lỗi nội tại M1 trong `TFConfig.mqh:97`):** [PROJECT_STATUS.md](file:///d:/Thanh/Forex/RSI_Advanced/PROJECT_STATUS.md) đã kết luận `Case 7` (Sideway Breakout) **thua nặng trên M1 vì sideway giả liên tục**, nhưng `TFConfig.mqh:97` vẫn bật `Case 7 = true`!
     - **Điểm B (Cưỡng bức `slDist = tp1Dist` ở `QuantEdge_RSI.mq4:548, 646` vẫn bóp SL M1):** Mặc dù trên M1 `TPRatio (1.0) >= SLRatio (0.8)`, nhưng `GetCaseTFSLMultiplier(6, TF_M1) = 1.10` ([SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L176)) và `SLTP_DYNAMIC` dễ đẩy `slDist > 1.0 ATR`; dòng `if(tp1Dist / slDist < 1.0) slDist = tp1Dist` lập tức **bóp SL cấu trúc xuống bằng TP1**!
  2. `[Lỗi sai chắc chắn — Dùng spread thời điểm hiện tại áp ngược toàn bộ lịch sử & Thiếu micro-slippage đối xứng cho vàng M1]`
     - Tại [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L577), `curSpread = MarketInfo(Symbol(), MODE_SPREAD) * _Point` lấy **spread của giây hiện tại lúc chạy `fullRecalc`** để gán cho tất cả tín hiệu quá khứ (kể cả tín hiệu lúc giao phiên đêm hôm trước có spread gấp 4 lần!).
     - Trên M1 vàng, khi đóng một cây nến breakout `Case 6`, giá khớp thực tế ở tick mở cửa nến `i+1` thường chịu thêm trượt giá thuận xu hướng `~0.04–0.06 ATR` (`\$0.04–\$0.07`) cho **cả BUY lẫn SELL** — chỉ cộng `curSpread` cho BUY mà để SELL `open[i+1]` thuần bỏ qua ma sát trượt giá của lệnh SELL.
- **Lý do:** Đối chiếu [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L79-L98), [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L535-L577), [L633-L652](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L633-L652), và [SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L176).
- **Giải pháp:**
  1. **Entry & Spread lịch sử chính xác cho M1:**
     - Nếu `i < rates_total - 2` (lịch sử), lấy `barSpread = (spread[i+1] > 0) ? spread[i+1] * _Point : g_spreadRegime.avgSpread`; nếu `i == rates_total - 2` (nến vừa đóng), lấy `MarketInfo(Symbol(), MODE_SPREAD) * _Point`.
     - Đặt `double slip = 0.05 * atrNow;` (cấu hình được): `BUY = open[i+1] + barSpread + slip`, `SELL = open[i+1] - slip`.
  2. **Xóa hoàn toàn dòng ép `slDist = tp1Dist`** ở [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L548) và [L646](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L646), cùng `SLTP.mqh:623`; thay toàn bộ `InpSLRatio` ở hậu xử lý bằng `GetActiveSLRatio()`.
  3. **Chỉnh profile M1 trong `TFConfig.mqh:97`:** Tắt mặc định `g_cfgCase[7] = false;` trên M1 (chỉ giữ `Case 6` cho tới khi `Case 7` chứng minh có edge dương sau phí).
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Chạy trên XAUUSD M1 với `InpSLTPMode = SLTP_FIXED`: `Case 6` có `slDist / atrVal == 0.8 * 1.10 = 0.88` (không bị bóp về `1.0` hay ép `RR`), `tp1Dist / atrVal == 1.0`; `Case 7` không phát tín hiệu khi `InpAutoTFConfig = true`; `BUY - open[i+1] == barSpread + 0.05*ATR`, `open[i+1] - SELL == 0.05*ATR`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Tác động trực tiếp giá Entry, SL, TP1 và loại `Case 7` âm khỏi luồng M1 mặc định.
- **Phụ thuộc/xung đột:** Phối hợp `2.6` (SpreadRegime).

---

### [2.5] `[MAJ-M04-5]` Sửa Credibility, `adaptiveMax` & Bỏ Ép Khuyến Nghị Pullback Zone Có $\text{EV} \le 0$
- **Ý đồ đúng:** Tính `credibility` đúng cỡ mẫu/level thực và không ép khuyến nghị vùng chờ pullback có EV âm chỉ để đủ `>= 2` vùng.
- **Phán quyết:** **HOÃN / CẮT phần tối ưu đa vùng Pullback Zones trên M1** (chỉ giữ xóa vòng ép `g_recommendedZoneCount < 2` và dùng `Zone 0 = Market`) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Kiểm chứng hệ quả phụ khi g_recommendedZoneCount == 1]` Kiểm tra [SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L1395-L1425), `PanelDrawing.mqh`, `LineDrawing.mqh` và [VirtualTradeTracker.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/VirtualTradeTracker.mqh#L50): toàn bộ nơi tiêu thụ kiểm tra theo từng chỉ số vùng `z` hợp lệ và cờ `isRecommended`, không có phép chia cho `(g_recommendedZoneCount - 1)` nên `g_recommendedZoneCount == 1` (`riskShare[0] = 1.0`) không gây lỗi runtime.
  2. `[Chi phí/Lợi ích cho M1 vàng — Tác hại Adverse Selection nặng]` Trên M1 vàng với `SL = 0.88 ATR ≈ \$0.75`, đặt vùng chờ limit/pullback sâu (`Zone 1..4`) gặp hiệu ứng **Adverse Selection nghiêm trọng**: những cú `Case 6` chạy mạnh thật đi thẳng tới TP1 và **bỏ lỡ limit**, trong khi `100%` các cú breakout giả quay đầu đâm xuyên SL lại **khớp trọn tất cả vùng pullback** trước khi cán SL! Tốn hàng trăm lượt `AnalyzePriceDistribution` và `MeasureZoneReachProb` cho một tính năng không mang lại alpha cho tín hiệu đơn lẻ M1.
- **Lý do:** Nguyên lý Adverse Selection của limit pullback trong scalping xung lượng M1 và phạm vi chỉ báo chỉ cần tham số cho một tín hiệu đơn.
- **Giải pháp:** Sửa ngay 2 dòng xóa vòng ép `if(g_recommendedZoneCount < 2)` ở [SLTP.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SLTP.mqh#L1395-L1405) và lưu `outMoveCount`/`outLevel`; mặc định khi `Period() <= TF_M1` tắt tính toán multi-zone (`InpShowEntryZones = false`, chỉ xuất `Zone 0 = Market`).
- **Nghiệm thu thay thế:** *Tự động hóa:* Khi chỉ `Zone 0` có `EV > 0`, xác nhận `g_recommendedZoneCount == 1`, `riskShare[0] == 1.0` và tổng `riskShare[1..4] == 0.0`.
- **Tác động tới tín hiệu M1 vàng:** **Thấp** (không ảnh hưởng đường tín hiệu gốc và buffer `0..25`; giảm tải CPU).
- **Phụ thuộc/xung đột:** Giảm tải phụ thuộc cho `3.8`.

---

### [2.6] `[CRIT-M05-1]` Thay Công Thức Tự Triệt Tiêu Trong `UpdateSpreadRegime()` Bằng EWMA Spread Thật
- **Ý đồ đúng:** Sửa biểu thức tự triệt tiêu biến `ATR` luôn cho `spreadRatio = 1.0` bằng đường EWMA của spread thực tế.
- **Phán quyết:** **SỬA** và **ĐÔN LÊN PHA 1** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Half-life 17 phút với alpha = 0.04 quá nhanh trên M1 vàng]` Với `alpha = 0.04` mỗi nến M1, chu kỳ bán rã là $t_{1/2} = \frac{\ln 0.5}{\ln 0.96} \approx 17.0$ nến M1 (**17 phút**)! Khi vàng vào cửa sổ giãn spread 3x–5x kéo dài 30–65 phút (nghỉ phiên CME `22:00 UTC` hoặc tin FOMC/CPI), chỉ sau ~20 phút đường `s_emaSpread` đã đuổi lên gần bằng mức spread cao và báo **`spreadRatio ≈ 1.05` (`NORMAL`)** ngay lúc spread vẫn đắt gấp 3 lần bình thường!
  2. `[Lỗi sai chắc chắn — Mảng spread[] của MT4 chỉ ghi spread tick mở nến, bỏ sót spike giữa nến]` Trong cấu trúc `.hst` của MT4, `spread[i]` chỉ là spread tại tick đầu tiên của nến (và trong Strategy Tester hay là hằng số cố định). Mọi cú quét thanh khoản giữa phút (giây 15–55) đều bị che lấp nếu chỉ đọc `spread[rates_total - 2]`.
  3. `[Sai thứ tự pha]` Trên M1 vàng, spread là 25–45% rủi ro 1R và quyết định `SPREAD_PIPS`/`SPREAD_ATR`, nên thuộc về chất lượng tín hiệu cơ bản — phải sửa ngay ở Pha 1 chứ không chờ Pha 2.
- **Lý do:** Công thức half-life EWMA và đặc tả trường `spread` của dữ liệu bar MT4; đối chiếu [WalkForward.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/WalkForward.mqh#L636-L690).
- **Giải pháp:**
  1. **Đôn lên Pha 1.**
  2. Theo dõi thêm đỉnh spread nội nến trên Live: mỗi tick cập nhật `s_barMaxSpread = MathMax(s_barMaxSpread, liveSpread)` (reset khi sang nến mới), dùng `effSpread = MathMax(liveSpread, 0.7 * s_barMaxSpread)` cho `currentSpread`.
  3. Dùng **Winsorized EWMA chuẩn hóa theo thời gian** với half-life **3 giờ (`180` phút)**: `alpha = 1.0 - MathExp(-PeriodSeconds() / 10800.0)` (`≈ 0.00554` cho nửa đời ~2h, hoặc `0.00385` cho 3h trên M1). Trước khi cập nhật `s_emaSpread`, **kẹp trần mẫu đầu vào** `baseIn = MathMin(closedSpread, 1.35 * s_emaSpread)` để các đợt giãn spread tin tức không làm ô nhiễm đường nền `avgSpread`!
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Bơm chuỗi test `200` nến M1 với spread `20 pts` rồi tăng đột ngột lên `80 pts` (`4.0x`) trong `40` nến liên tục: tại nến tăng thứ `40`, `spreadRatio` phải còn **$\ge 3.5$ (`EXTREME`)** chứ không sụp về `1.2`!
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Bảo vệ trực tiếp trước các cú giãn spread tin tức và rollover hàng ngày trên M1.
- **Phụ thuộc/xung đột:** Đôn lên Pha 1; cung cấp `avgSpread` và `spreadRatio` sạch cho `2.4`, `3.3` (proxy tin tức) và `4.1`.

---

### [2.7] `[CRIT-M06-1]` Xóa Mảng 2D `PerCase[][]` Trong `InitSessionStats()` & Version Hóa `SESS` Binary
- **Ý đồ đúng:** Reset sạch 4 mảng 2D `[4][CASE_COUNT]` trong `InitSessionStats()` và loại bỏ file binary `SESS` cũ không header.
- **Phán quyết:** **SỬA** (bổ sung kiểm tra kích thước file + `configHash`) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Rủi ro có điều kiện — File SESS cũ ghi thô không header có thể khớp nhầm 4 byte đầu nếu không kiểm FileSize trước]` Mở [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L557-L578): `SaveSessionStatsBinary` hiện ghi thẳng `FileWriteStruct(fh, g_sessionStats)`. Nên kiểm tra cả kích thước file chính xác (`FileSize(fh) == 12 + sizeof(SessionStats)`) và `configHash` cùng với `SESS_BINARY_MAGIC`, vì nếu đổi SL/TP hay Case mà giữ nguyên thống kê phiên cũ sẽ làm méo win-rate theo phiên.
- **Lý do:** Đối chiếu [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L89-L98), [L557-L578](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L557-L578).
- **Giải pháp:** Lưu header 12 bytes (`uint magic = 0x53455302`, `uint structBytes = sizeof(SessionStats)`, `uint configHash = ComputeActiveConfigHash()`). Khi load: kiểm tra `FileSize(fh) == 12 + sizeof(SessionStats) && magic == 0x53455302 && configHash == activeHash`; nếu không khớp → `FileDelete` và rebuild từ `outcomes_*.csv`. Giữ nguyên vòng reset 2D `PerCase[4][CASE_COUNT]`.
- **Nghiệm thu thay thế:** *Tự động hóa:* Test lưu file thô cũ (không header) -> khởi động lại xác nhận bị xóa & rebuild đúng; kiểm tra đồng nhất $\sum_{c=0}^{8}\text{totalPerCase}[b][c] == \text{totalPerSession}[b]$.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** — Tránh giữ WR ảo giữa các phiên Á/Âu/Mỹ khi đổi cấu hình.
- **Phụ thuộc/xung đột:** Dùng chung `ComputeActiveConfigHash()` với `2.9`.

---

### [2.8] `[MAJ-M06-2]` Thống Nhất Bộ Giải Quyết Va Chạm Barrier & Tách `barsToTP1`
- **Ý đồ đúng:** Đồng bộ quy tắc xử lý chạm đồng thời SL & TP1, đồng bộ chân trời timeout giữa mô phỏng xác suất với bộ ghi outcome thực, và đo riêng số nến tới TP1.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Rủi ro có điều kiện — Chính sách "SL-first" cứng trên toàn bộ nến M1 kích thước lớn dìm giả tạo P(TP1) từ 5%–10%]` Trên chart **M1** (`Period() == 1`), không có dữ liệu bar con nào mịn hơn trong lịch sử OHLC của MT4. Vì biên độ `SL + TP1` trên M1 vàng khá hẹp (`0.88 + 1.0 = 1.88 ATR ≈ \$1.60`), các cây nến tin tức/xung lượng M1 chạm cả hai biên trong cùng 1 phút chiếm khoảng **6%–14%** ở phiên biến động! Nếu trong `SimulateSignalOutcome` (nguồn nuôi trực tiếp `ProbabilityEngine`) cứ đụng nến to là gán `-1` thua SL `100%`, xác suất `probTP1` đầu ra sẽ bị dìm thấp giả tạo đúng vào các phiên sóng khỏe nhất!
  2. `[Giữ nguyên phần đúng]` Tách `barsToTP1` và đồng bộ timeout là hoàn toàn chính xác.
- **Lý do:** Đặc thù M1 là khung OHLC mịn nhất trong MT4; đối chiếu [ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L258-L493) và [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L266-L318).
- **Giải pháp:**
  1. Trên **Live (`CheckPendingOutcomes` chạy mỗi tick)**: giữ nguyên độ phân giải theo thời gian thực của tick; chỉ khi rơi vào khoảng nhảy gap/mất kết nối hoặc trong Strategy Tester OHLC mới đánh dấu `bool isAmbiguousBar = true` và chọn bảo thủ `SL-first (-1)` cho log đánh giá hiệu suất.
  2. Trong **`SimulateSignalOutcome` (nội bộ `ProbabilityEngine`)**: đếm riêng `ambiguousBars`; thay vì gán cực đoan `0.0` win hay heuristic `+20%` lệch một chiều ở bản cũ, ước lượng trọng số chạm TP1 trước theo **xác suất cầu nối Brownian có điều kiện trên `(Open, High, Low, Close)`** chuẩn hóa đối xứng (hoặc kẹp thận trọng trong `[0.25, 0.40]` thay vì `0.0`), đồng thời lưu biên khoảng bất định `[WR_SLfirst, WR_TPfirst]` — nếu `WR_TPfirst - WR_SLfirst > 0.12`, trừ điểm tin cậy để phản ánh rủi ro độ phân giải M1.
- **Nghiệm thu thay thế:** *Tự động hóa:* Chạy trên dữ liệu M1 có `10%` nến biên rộng `2.5 ATR`: kiểm tra `barsToTP1` khớp điểm chạm đầu tiên, và `(WR_TPfirst - WR_SLfirst)` phản ánh đúng tỷ lệ nến mập mờ.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Ngăn tụt xác suất giả ở các phiên biến động vàng M1.
- **Phụ thuộc/xung đột:** Khác với `2.1` (nơi đo drift thuần bắt buộc dùng `0.5/0.5` đối xứng tuyệt đối).

---

### [2.9] `[MAJ-M06-3]` Nạp `LoadAndMergeSignalsBinary()` Trước Chấm Xác Suất & Lưu `configHash`
- **Ý đồ đúng:** Sửa thứ tự nạp file `.bin` quá khứ trước khi chấm điểm nến cuối cùng và tránh dùng lại `simCachedTP` khi đã đổi tham số indicator.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Rò rỉ tương lai xuyên phiên từ simCachedTP trong file .bin]` Mở [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L655-L709): `LoadAndMergeSignalsBinary()` trộn các tín hiệu cũ (`signalTime < cutoff`) từ file `FILE_COMMON\QuantEdge_SIG_*.bin` vào đầu `g_signals[]` cùng với `simCachedTP` đã tính ở lần chạy trước. Nếu có tín hiệu mở tại `cutoff - 2 phút` mà kết quả `simCachedTP` chỉ được phân giải ở `cutoff + 18 phút`, thì khi mở lại hoặc test đoạn lịch sử kết thúc sớm hơn, tín hiệu đứng sau `cutoff` vẫn có thể đọc thấy `simCachedTP` đã hoàn thành ở tương lai! Tệ hơn nữa, nếu đang chạy **Strategy Tester**, hàm này đọc file `.bin` do **terminal Live** ghi trong `FILE_COMMON` — làm nhiễm dữ liệu Live vào Backtest!
  2. `[Lỗi sai chắc chắn — configHash trong kế hoạch bỏ sót quá nhiều tham số quyết định tín hiệu M1]` Kế hoạch dòng 259 chỉ băm 9 tham số, **bỏ sót hoàn toàn**: `InpAutoTFConfig`, `InpCase1..9` (`GetActiveCaseEnabled(1..9)`), `GetActiveCooldownBars()`, `GetActiveAngleThreshold()`, `InpSwingDepth`, `InpSwingLookback`, `InpHardCase6Asian`, `InpHardCase6LateNY`! Thay đổi bất kỳ cổng nào trong số này đều sinh ra luồng tín hiệu khác hẳn nhưng vẫn khớp chung `configHash` cũ.
- **Lý do:** Đối chiếu [SessionStatistics.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/SessionStatistics.mqh#L590-L710) và [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh).
- **Giải pháp:**
  1. **Cấm gọi `LoadAndMergeSignalsBinary()` khi `IsBacktestMode()`** — Strategy Tester phải tự cung tự cấp `100%` từ lịch sử nến trong bài test để tránh rò rỉ từ `FILE_COMMON`.
  2. Thêm trường `datetime simResolveTime` vào `SignalData`: khi dùng `g_signals[s]` từ binary merge, bắt buộc lọc `simResolveTime > 0 && simResolveTime <= curSig.signalTime` (bất kỳ tín hiệu nào chưa phân giải xong trước `curSig` đều bị loại khỏi `Tier 1/2` nhân quả).
  3. Băm **22 tham số hiệu lực** vào `ComputeActiveConfigHash()` bằng FNV-1a 32-bit (gồm cả `InpAutoTFConfig`, bitmask 9 bit `Case 1..9`, cooldown, angle, swing depth/lookback, hard session blocks, active SL/TP/Method/Mode). Bump `SIG_BINARY_MAGIC` ngay từ `1.3`.
- **Nghiệm thu thay thế:** *Tự động hóa:* (a) Đổi `InpHardCase6Asian` hoặc tắt `Case 7` → `ComputeActiveConfigHash()` thay đổi và không tái sử dụng `simCachedTP` cũ; (b) Trong Tester, xóa hay sửa file `.bin` ở `FILE_COMMON` không làm thay đổi 1 bit nào kết quả Backtest.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Cách ly hoàn toàn Strategy Tester khỏi file `.bin` live và chặn rò rỉ xuyên biên reload.
- **Phụ thuộc/xung đột:** Đồng bộ `SIG_BINARY_MAGIC` với `1.3` và kiểm tra `simResolveTime` của `1.8`.

---

### [2.10] `[MAJ-M07-3]` Sửa `barIndex = 0` Trong `UpdateMarketState` & Co Giãn Quanh Tâm `0.50`
- **Ý đồ đúng:** Truyền đúng `curSig.barIndex` vào phát hiện chế độ thị trường thay vì đọc mãi bar `0` hiện tại, và co giãn `adjustedEdge` quanh tâm không lợi thế `0.50` thay vì nhân trực tiếp làm trượt biên.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Kẹp bất đối xứng [0.48, edgeCeiling] tạo thiên lệch nâng dương giả tạo]` Trên M1 ([ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1327)), `edgeCeiling = 0.56` (`+0.06` trên `0.50`), trong khi sàn dưới bị cắt cụt ở **`0.48`** (chỉ `-0.02` dưới `0.50`)! Hậu quả kép: (a) Case xấu thực sự có `edge = 0.42` bị nâng oan lên `0.48` làm `theoTP1` đánh giá lạc quan sai lệch; (b) Dưới nhiễu đối xứng quanh `0.50`, $\mathbb{E}[\text{Clamp}(0.50 + \epsilon, 0.48, 0.56)] > 0.50$, sinh ra độ lệch dương hệ thống ngay tại bước co giãn!
- **Lý do:** Tính đối xứng quanh xác suất hòa vốn vật lý `0.50` và [ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1306-L1327).
- **Giải pháp:** Đặt biên kẹp **đối xứng hoàn toàn quanh `0.50`**:
  `double edgeFloor = 1.0 - edgeCeiling;` (`[0.44, 0.56]` cho M1, hoặc `[0.40, 0.60]` nếu cho phép tín hiệu mạnh hơn); đảm bảo `adjustedEdge = MathMax(edgeFloor, MathMin(edgeCeiling, 0.50 + (adjustedEdge - 0.50) * mult))`. Gỡ bỏ hàm rỗng `GetVolRegimeEdgeAdjustment()`.
- **Nghiệm thu thay thế:** *Tự động hóa:* Mô phỏng `10.000` mẫu $\epsilon \sim \mathcal{N}(0, 0.04^2)$ quanh `0.50` đi qua phép co giãn + kẹp đối xứng `[0.44, 0.56]` → trung bình mẫu nằm trong `[0.498, 0.502]`.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** — Loại bỏ thiên lệch nâng giả edge xấu trên M1.
- **Phụ thuộc/xung đột:** Phối hợp `3.1` (`ComputeMarketRegime`).

---

### [2.11] `[MAJ-M07-4]` Sửa Thứ Nguyên Góc Tier 3, Chống Phóng Đại $N_{\text{eff}}$ & Đếm Trùng Timeout
- **Ý đồ đúng:** Khử sự phụ thuộc vào mệnh giá/ATR của góc Tier 3, ngăn các nến liên tiếp chồng lấn trong Tier 3 thổi phồng giả cỡ mẫu hiệu dụng, và bỏ đếm trùng timeout Tier 1/Tier 2.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Nhảy chỉ cooldown (5 nến M1) vẫn để lại 83%–87.5% chồng lấn chân trời 30–40 nến!]` Trên M1 vàng, `cooldown = 5` phút, còn cửa sổ kiểm tra rào Tier 3 `maxFwd = 30–40` phút (`resolveSpan ≈ 15` phút). Nhảy `5` nến chỉ mới tách được `30%` quỹ đạo giá, vẫn còn tới `70%–85%` nến tương lai dùng chung giữa 2 mẫu liên tiếp! Không chia cho hệ số tự tương quan chồng lấn Hansen–Hodrick thì $N_{\text{eff, T3}}$ vẫn bị thổi phồng **gấp 3–4 lần** thực tế!
  2. `[Lỗi sai chắc chắn — Test nghiệm thu "nhân OHLC ×100" thiếu phép thử thu nhỏ kích thước giá]` Nhân lên `×100` không bắt được sàn cứng cộng/trừ như `MathMax(atr, 0.01)` khi đổi từ `XAUUSD = 2700` xuống cặp tiền giá nhỏ như `EURUSD = 1.08` (`ATR M1 ≈ 0.00025`).
- **Lý do:** Lý thuyết sai số chuẩn chuỗi thời gian chồng lấn Hansen–Hodrick (1980) và [ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L573-L585), [L1145-L1218](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L1145-L1218).
- **Giải pháp:**
  1. Chuẩn hóa góc Tier 3 theo cùng thước đo $\text{SD}_{20}(\Delta_2\text{RSI})$ (nhất quán với `3.1`).
  2. Lấy mẫu Tier 3 **không chồng lấn chân trời (`prevOrigin + resolveSpan <= nextOrigin`)** hoặc chiết khấu tường minh hệ số tương quan chồng lấn:
     $$N_{\text{eff, T3}} = \frac{(\sum w_k)^2}{\sum w_k^2} \cdot \frac{1}{\max(1.0,\; \overline{\text{resolveSpan}}_{\text{T3}} / \overline{\Delta\text{bar}}_{\text{T3}})}$$
  3. Test bất biến tỷ lệ 2 chiều: kiểm tra cả **`×100.0`** và **`×0.0005`**.
- **Nghiệm thu thay thế:** *Tự động hóa:* Chạy trên 2 bản sao dữ liệu (`×100.0` và `×0.0005`) cho danh sách mẫu Tier 3 và `wrT3` trùng `0.000000` sai số; kiểm tra $N_{\text{eff, T3}}$ không vượt quá tổng số đoạn giá độc lập không giao nhau trong cửa sổ quét.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Ngăn Tier 3 ảo hóa độ tin cậy thống kê cho các mẫu ít gặp.
- **Phụ thuộc/xung đột:** Phối hợp `1.3` (`recN`) và `1.8` (mảng tiền tính Tier 3).

---

### [2.12] `[CRIT-M08-1]` Sửa Chia IS/OOS Walk-Forward Trên `g_outcomes[]` (Khi `g_signalCount >= 625`)
- **Ý đồ đúng:** Neo phép chia `splitIndex` theo số lượng phần tử thực có trong `g_outcomes[]` thay vì `g_signalCount`, tránh lỗi OOS rơi về `0` khi `g_outcomeCount` bị kẹp trần `500`.
- **Phán quyết:** **SỬA** (bổ sung Purge biên chồng lấn thời gian) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Chia theo signalTime < splitTime không kiểm outcomeTime gây rò rỉ biên IS → OOS]` Một lệnh IS cuối cùng mở lúc `splitTime - 2 phút` nhưng kéo dài 25 phút tới `splitTime + 23 phút` mới chạm TP/SL sẽ chia sẻ trực tiếp cùng cây nến biến động giá với các lệnh đầu tiên của tập OOS!
- **Lý do:** Nguyên tắc Walk-Forward Purged Cross-Validation (López de Prado) và [WalkForward.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/WalkForward.mqh#L89-L173).
- **Giải pháp:** Khi đã xác định `splitTime = g_outcomes[resolvedIdx[splitPos]].signalTime`, phân loại chặt:
  - **In-Sample:** `signalTime < splitTime && outcomeTime > 0 && outcomeTime <= splitTime`.
  - **Out-of-Sample:** `signalTime >= splitTime`.
  - Các lệnh cắt ngang ranh giới (`signalTime < splitTime && outcomeTime > splitTime`) đưa vào vùng đệm `purgedCount` (bỏ qua khỏi cả hai vế).
- **Nghiệm thu thay thế:** *Tự động hóa:* Kiểm tra bất biến trên toàn bộ mảng chia: $\max_{i \in \text{IS}} \text{outcomeTime}_i \le \min_{j \in \text{OOS}} \text{signalTime}_j$.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** — Bảo vệ chỉ số đánh giá sức khỏe chiến lược khỏi lạc quan ảo tại điểm gãy IS/OOS.
- **Phụ thuộc/xung đột:** Tiền đề bắt buộc cho `2.13` và `2.14`.

---

### [2.13] `[MAJ-M08-2]` Sửa Bộ Sinh Ngẫu Nhiên & Kiểm Định Ý Nghĩa Thống Kê Trong `WalkForward.mqh`
- **Ý đồ đúng:** Thay LCG cấp thấp làm lệch p-value (`46%` FPR) bằng `xorshift64*` và bootstrap trên kỳ vọng $R_i$ có khử tâm.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — 200 lần bootstrap không đủ độ phân giải kiểm định tại p = 0.05]` Với $B = 200$, sai số chuẩn Monte Carlo của chính p-value quanh mức $0.05$ là $\sqrt{0.05\cdot 0.95/200} = 0.0154$, tạo dải dao động ngẫu nhiên `95% = [0.020, 0.080]` (cùng dữ liệu có thể lúc `< 0.05` lúc `> 0.05` chỉ vì thiếu số lần rút!). Trong MQL4 với `N <= 500`, $B = 1.000$ vòng lặp chỉ tốn `< 0.8 ms`.
  2. `[Rủi ro có điều kiện — Block length = 5 hơi ngắn cho cụm phiên M1 & Seed dễ mất tính tái lập]` Trên M1 vàng, 5 lệnh (~25–50 phút) thường nằm gọn trong 1 con sóng vi mô cùng chế độ; theo quy tắc $L \approx 1.5\cdot N^{1/3}$, với `N = 200..500` cần `blockLen = 8..12`. Ngoài ra, phải lấy `seed` từ **timestamp lệnh đã đóng cuối cùng** `lastResolvedTime` kết hợp `resolvedCount` (không lấy `g_signals[0].signalTime` vốn thay đổi mỗi lần load `.bin`, và không lấy `GetTickCount()`).
- **Lý do:** Phương sai Monte Carlo của phép thử permutation/bootstrap và tự tương quan biến động nội phiên XAUUSD M1; đối chiếu [WalkForward.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/WalkForward.mqh#L297-L343).
- **Giải pháp:** Tăng **`B = 1000`**, dùng Circular Block Bootstrap với `blockLen = MathMax(8, (int)MathCeil(MathPow(resolvedCount, 1.0/3.0) * 1.5))`, tính `p = (exceedCount + 1.0) / (B + 1.0)` (Davison–Hinkley), và khóa `seed` tất định từ `(lastResolvedSignalTime, resolvedCount)`.
- **Nghiệm thu thay thế:** *Tự động hóa:* Chạy `1.000` chuỗi $H_0$ ($p = 0.5, R:R = 1:1$, kèm tự tương quan AR(1) $\rho = 0.3$): tỷ lệ dương tính giả ở `p < 0.05` nằm trong `[3.5%, 6.5%]`; gọi lại 2 lần trên cùng bộ `g_outcomes[]` trả kết quả giống nhau `1e-12`.
- **Tác động tới tín hiệu M1 vàng:** **Thấp–Vừa** — Làm chuẩn lại cột mốc báo hiệu edge có ý nghĩa thống kê.
- **Phụ thuộc/xung đột:** Đọc trên tập OOS sạch của `2.12`.

---

### [2.14] `[MAJ-M08-3]` Bỏ Thưởng `+5` Khi Thiếu Mẫu OOS & Sửa Nền So Sánh Brier
- **Ý đồ đúng:** Chặn thưởng điểm khống `+5` khi mẫu OOS quá ít và dùng Brier Skill Score (BSS) so với climatology $\bar{y}(1-\bar{y})$ thay vì ngưỡng cố định `0.20`.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Ngưỡng oosSamples >= 15 cho độ bất định khoảng tin cậy tới ±22%]` Tại $n = 15$ và $\hat{p} = 0.60$, khoảng tin cậy Wilson 95% là **`[0.357, 0.801]`** (bề rộng `44.4%`!). Dùng 15 lệnh M1 để quyết định thưởng `+5` hay phạt `-10` điểm khuyến nghị chẳng khác nào gieo xúc xắc.
  2. `[Kiểm chứng sàn BS_clim = max(y_bar*(1 - y_bar), 0.05)]` Giá trị `0.05` tương ứng tỷ lệ thắng cực đoan $\bar{y} \approx 5.28\%$ hoặc $94.72\%$. Trong dải vận hành thực của M1 (`25%..75%`, $\bar{y}(1-\bar{y}) \in [0.1875, 0.25]$), sàn `0.05` hoàn toàn hợp lý: không bóp méo chỉ số bình thường nhưng ngăn chia cho `0` khi vài mẫu đầu tiên toàn thắng/thua.
- **Lý do:** Công thức khoảng tin cậy Wilson Score và [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L871-L890), [CalibrationEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/CalibrationEngine.mqh#L32-L81).
- **Giải pháp:** Nâng tối thiểu **`oosSamples >= 30`** (thưởng đầy đủ `+5` khi `>= 50` hoặc `>= 30` với điều kiện chặt). Thay phép so điểm thô `isWR / oosWR` bằng cận dưới **Wilson 90% ($z = 1.645$)** so với ngưỡng hòa vốn sau phí $p_{\text{BE}} = \frac{1 + c_R}{1 + \text{RR}}$: chỉ thưởng `+5` khi `p_Wilson_lo >= p_BE`, chỉ phạt `-10` khi cận trên `p_Wilson_hi < p_BE` (hoặc `BSS_OOS < -0.02`), giữ nguyên sàn `0.05` cho `BS_clim`.
- **Nghiệm thu thay thế:** *Tự động hóa:* Test $n = 20$ → `wfScore == 0`; test $n = 40, \hat{p} = 0.45, p_{\text{BE}} = 0.50$ (`p_Wilson_lo = 0.326 < 0.50`, `p_Wilson_hi = 0.580 > 0.50`) → không thưởng `+5` mà cũng không phạt vội `-10`.
- **Tác động tới tín hiệu M1 vàng:** **Vừa** — Ngăn khuyến nghị dao động theo mẫu OOS siêu nhỏ.
- **Phụ thuộc/xung đột:** Kết thúc cụm Walk-Forward với `2.12`–`2.13`.

---

## PHA 3: PHẢN BIỆN CHI TIẾT (`3.1` – `3.8`)

### [3.1] `[MAJ-M02-1]` Tách `ComputeMarketRegime()` Khỏi `InpUseRegimeFilter` & Chuẩn Hóa Z-Score Góc 2-Bar
- **Ý đồ đúng:** Không để cổng filter `InpUseRegimeFilter = false` giết chết việc phân loại regime cho `UpdateMarketState`/`MeasureEdgeFromHistory`, và đồng bộ mẫu số độ lệch chuẩn 2-bar của `angleZ`.
- **Phán quyết:** **SỬA** (đôn phần `angleZ` lên Pha 1; giữ phần tách regime kèm ablation) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Rủi ro có điều kiện — Bật ngầm hành vi mới khi InpUseRegimeFilter == false]` Trong mặc định hiện tại (`InpUseRegimeFilter = false` ở [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh)), `DetectMarketRegime()` luôn trả `0`. Ngay khi bỏ câu lệnh `if(!InpUseRegimeFilter) return(0);` bên trong [MarketRegime.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/MarketRegime.mqh#L14-L100), hai luồng downstream tự động bật mà người dùng không đổi input: (a) pha trộn `70% regime + 30% overall` trong `MeasureEdgeFromHistory` ([Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L665-L674)), và (b) `STATE_TRENDING` nhân `1.05x` trong `UpdateMarketState` ([ProbabilityEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L715)). Trên khung M1 (SMA 20/50 tương đương 20–50 phút), phân loại regime thường nhiễu whipsaw; nếu không kiểm tra ablation trước, bật ngầm có thể làm xấu Brier Score.
  2. `[Lỗi thứ tự pha — Thay đổi mẫu số angleZ làm đổi tập tín hiệu Case 2/3/5/8]` Z-score góc 2-bar quyết định thẳng `angleStrength >= adaptiveThreshold` trong `RSIStrategy.mqh` — phải nằm ở **Pha 1**.
- **Lý do:** Đối chiếu [MarketRegime.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/MarketRegime.mqh#L14-L100), [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L296-L312), và [RSIStrategy.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/RSIStrategy.mqh#L43).
- **Giải pháp:**
  1. Chuyển phần sửa chuẩn hóa `SD(Delta2_G)` lên **Pha 1** (vì `Case 6` và `Case 8` dùng `angleZ`).
  2. Tách `ComputeMarketRegime()` khỏi `InpUseRegimeFilter`, nhưng thêm cổng ablation `InpUseRegimeProbWeight = false` (hoặc kiểm định trên `signal_edge.py` xem regime M1 20/50-bar có thực sự tách phân phối thắng của `Case 6` hay phải đọc regime ở M5/M15 nhân quả trước khi bật hệ số `1.05x`).
- **Nghiệm thu thay thế:** *Tự động hóa:* So sánh OOS Brier của `CalculateProbability` trên 12 tháng M1 khi `ComputeMarketRegime` bật vs tắt; kiểm chứng $\text{SD}(\Delta_2 G / \text{GetAdaptiveAngleThreshold}) \approx 1.0$.
- **Tác động tới tín hiệu M1 vàng:** **Cao** (với phần `angleZ`), **Vừa** (với phần phân nhánh regime).
- **Phụ thuộc/xung đột:** Phần `angleZ` gắn chặt `2.11` và `3.5`; phần `regime` gắn `2.10`.

---

### [3.2] `[MAJ-M05-3]` Phân Biệt Bond Price vs Yield Cho `US10Y` & Ánh Xạ Đúng Hướng USD Cho `IntermarketAnalysis`
- **Ý đồ đúng:** Ngăn đảo ngược dấu khi `US10Y` là giá trái phiếu (`ZN`) thay vì lợi suất, và sửa lỗi mặc định xem mọi tài sản đều nghịch biến với DXY (gây sai cho `USDJPY`/`USDCAD` và cặp chéo).
- **Phán quyết:** **HOÃN cho M1 vàng** (mặc định tắt `InpUseIntermarket = false`, `InpUseUS10Y = false` trên M1; đồng thời **SỬA** 3 lỗi kỹ thuật khi người dùng chủ động bật) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Heuristic "price > 25.0 là trái phiếu" ĐẢO NGƯỢC DẤU SAI cho ^TNX!]` Kiểm tra [US10YAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/US10YAnalysis.mqh#L42): danh sách tự dò symbol có **`"TNX"`**. Chỉ số CBOE 10-Year Yield **`TNX` niêm yết bằng `Yield × 10`**: ở mức lợi suất `4.35%`, giá `TNX` là **`43.50 > 25.0`**! Công thức `if(g_us10y.price > 25.0 ...) trend = -trend` của kế hoạch v1 sẽ gán nhầm `TNX` thành giá trái phiếu và **đảo ngược sai dấu 100%**!
  2. `[Lỗi sai chắc chắn — Look-ahead & đọc nến shift = 0 trong cả hai module]` Trong `CalculateUS10YTrend()` ([US10YAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/US10YAnalysis.mqh#L68-L94)) và [IntermarketAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/IntermarketAnalysis.mqh#L64-L169), các hàm đọc `iClose(sym, Period(), 0)` và `iATR(sym, Period(), 14, 0)` không có `asOfTime` (look-ahead toàn bài trong backtest, mất bất biến khi live).
  3. `[Chi phí/Lợi ích cho M1 vàng — Quá thấp, dễ nhiễu]` Trên M1 vàng: `SMA(20)` tương đương 20 phút — nhiều giờ trong ngày CFD `US10Y` đứng giá không tick làm `symATR → 0`; ngoài ra trong các nhịp safe-haven khủng hoảng, **DXY và XAUUSD thường tăng cùng lúc** (tương quan dương cục bộ), nếu ép cứng nghịch biến DXY theo sách giáo khoa ở khung M1 sẽ cắt oan các sóng tăng mạnh nhất của vàng!
- **Lý do:** Cấu trúc niêm yết CBOE `^TNX` (`43.50` = `4.35%`), dữ liệu mã nguồn [US10YAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/US10YAnalysis.mqh#L41-L95) và [IntermarketAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/IntermarketAnalysis.mqh#L64-L169).
- **Giải pháp:**
  1. Đặt mặc định tắt (`false`) cho profile M1 trong `TFConfig.mqh` (**HOÃN**).
  2. Khi sửa để dùng cho HTF/tùy chọn:
     - Phân loại `US10Y` theo tên mã trước dải giá: `ZN`/`BOND`/`TNOTE`/`BUND` hoặc `(price >= 65.0 && price <= 160.0 && !Contains("TNX") && !Contains("YIELD"))` mới đảo dấu; `TNX`/`US10Y*` giữ nguyên dấu yield.
     - Đọc trên khung **`H1` đã đóng** nhân quả tại `asOfTime`.
     - Với `DXY–XAUUSD`: tính tương quan Pearson trượt 60 nến H1 đã đóng $r_{60}(\Delta\ln\text{XAU}, \Delta\ln\text{DXY})$; chỉ áp hệ số chỉnh xác suất khi $|r_{60}| \ge 0.25$, và dùng dấu thực nghiệm $\text{sign}(-r_{60})$ (tự động tắt về `0` trong chế độ safe-haven khi DXY và Vàng đồng biến!).
- **Nghiệm thu thay thế:** *Tự động hóa:* Test `TNX = 43.50` (`41.0 -> 43.5`) cho `g_us10y.trend > 0` (yield tăng) và `ZN` (`112 -> 110`) cũng cho `g_us10y.trend > 0`; kiểm tra khi $r_{60}(\text{XAU},\text{DXY}) = +0.40$, DXY edge modifier trả `0.0` (không phạt oan lệnh BUY vàng).
- **Tác động tới tín hiệu M1 vàng:** **Thấp** (khi tắt mặc định — tiết kiệm CPU và loại nhiễu vĩ mô 20 phút khỏi scalping M1).
- **Phụ thuộc/xung đột:** Độc lập sau khi tắt mặc định ở M1.

---

### [3.3] `[MAJ-M05-4]` Sửa Phạm Vi MACD, Cửa Sổ `barShift` Của ADX $R^2$/ER & Trạng Thái Calendar MT4
- **Ý đồ đúng:** Sửa lệch chỉ số cửa sổ `GetRSquared`/`GetEfficiencyRatio`, tránh thrash cache 1-slot ở ADX/MACD, không cho MT4 ghi cờ Clear tin tức giả, và chỉ áp dụng bộ lọc MACD cho nhóm Case phù hợp.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Ý kiến chưa có cơ sở dữ liệu — Phân nhóm MACD Case 1,2,5,9 vs 3,4,6,7,8 đi ngược logic động lượng!]`:
     Kế hoạch dòng 348 đề xuất phạt `0.90` lên nhóm `Case 1, 2, 5, 9` khi `MACD` ngược chiều tín hiệu, và miễn cho `Case 3, 4, 6, 7, 8`.
     - Đối chiếu [SignalCases.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalCases.mqh): `Case 1, 2, 5` là các mẫu **đảo chiều bắt đáy/đỉnh (mean-reversion)** — tại thời điểm RSI mới từ `< 30` vòng lên, `MACD(12,26,9)` (chỉ báo trễ bậc hai) **tất yếu vẫn âm** ở đa số trường hợp! Phạt `0.90` ở đó là phạt chính bản chất tự nhiên của điểm đảo chiều sớm. Ngược lại, `Case 6` là **Momentum Breakout / Continuation**: nếu đánh BUY tiếp diễn mà `MACD hist < 0 && slope < 0` thì động lượng trung hạn đang mâu thuẫn! Phân chia nhóm trong kế hoạch chưa có số liệu thực nghiệm kiểm chứng.
  2. `[Kiểm chứng Cache ADX/MACD 2–4 slot]` Mở [ADXAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/ADXAnalysis.mqh#L19-L115): `GetADXScore` gọi `barShift` và `barShift + 1`. Cache vòng 4 slot khóa theo `(tf, iTime(NULL, tf, barShift))` đủ triệt tiêu `100%` xung đột cache khi chấm 1 tín hiệu hoặc chuyển sang nến kế tiếp.
  3. `[Thiếu cơ chế tự bảo vệ khi MT4 không có EconCalendar]` Hiện `"Econ Calendar: N/A (MT4)"` sửa được lỗi lừa dối `"Clear"`, nhưng trên M1 vàng, tin `CPI / NFP / FOMC` lúc `12:30 / 13:30 / 14:00 / 18:00 UTC` là sát thủ lớn nhất. Nếu indicator chỉ hiện `N/A` mà không có **chốt chặn sốc vi cấu trúc thay thế**, người dùng M1 vẫn nhận tín hiệu `STRONG_BUY` ngay cây nến tin giãn spread 5x!
- **Lý do:** Đối chiếu [SignalCases.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalCases.mqh), [ADXAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/ADXAnalysis.mqh#L19-L115), [MACDAnalysis.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/MACDAnalysis.mqh#L19-L81), và [EconCalendar.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/EconCalendar.mqh#L56-L101).
- **Giải pháp:**
  1. Sửa ngay lỗi off-by-one cửa sổ `GetRSquared`/`GetEfficiencyRatio` và thay cache 1-slot bằng cache vòng 4-slot khóa theo `(tf, barTime)`.
  2. **Kiểm chứng bảng 2×2 cho MACD trên `Case 6` M1 trước khi áp hệ số:** Dùng `tools/signal_edge.py` đo thực nghiệm `WR_net(Case 6 | MACD đồng thuận)` vs `WR_net(Case 6 | MACD ngược)`; tạm giữ `macdModifier = 1.0` nếu chưa có chênh lệch ý nghĩa thống kê ($p < 0.05$).
  3. Trên nhánh MT4 của [EconCalendar.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/EconCalendar.mqh): không ghi `QE_EconBlackout_*` giả, hiển thị `"N/A (MT4 — Shock Guard)"`, đồng thời bổ sung **Microstructure News-Shock Proxy**: khi `g_spreadRegime.spreadRatio >= 2.5` hoặc biên độ nến vừa đóng `(high[i] - low[i]) >= 3.5 * atr50` → kích hoạt cờ `isVolatilityShock = true` làm rào bảo vệ (`REC_WAIT` trong `3` nến M1 kế tiếp).
- **Nghiệm thu thay thế:** *Tự động hóa:* (a) `GetRSquared` và `GetEfficiencyRatio` khớp `1e-10` với Python oracle cho chính bar `barShift`; (b) Khi bơm 1 cây nến biên độ `4.0 * ATR50` hoặc `spreadRatio = 3.0` trên MT4, chỉ báo tự hạ `BufferRecLevel` về `REC_WAIT` dù không có API Calendar của MT5.
- **Tác động tới tín hiệu M1 vàng:** **Cao** (nhờ Microstructure Shock Guard và sửa cửa sổ `ER`/`R²`), **Thấp** với phần modifier MACD cho tới khi ablation xong.
- **Phụ thuộc/xung đột:** Shock Guard sử dụng trực tiếp `g_spreadRegime.spreadRatio` sạch từ `2.6`.

---

### [3.4], [3.5], [3.7] `[MAJ-M03-1, MAJ-M03-2, MAJ-M03-4]` Cổng Phiên Case 6, Nhánh Trễ Case 8/9, Cooldown & Không Ghi `shift = 0`
- **Ý đồ đúng:** Tránh Case 6 bị hủy muộn nuốt mất tín hiệu hợp lệ ở cùng nến, khôi phục nhánh xác nhận 2 nến của Case 8/9, neo cooldown theo thời gian thực để bất biến với `InpMaxBars`, và chấm dứt ghi tín hiệu chập chờn lên `Buffer[0]`.
- **Phán quyết:** **SỬA** và **BẮT BUỘC ĐÔN CẢ BA LÊN PHA 1** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Đặt sai Pha làm vô hiệu hóa Pha 1–2]` Cả 3 mục này trực tiếp thêm/bớt phần tử trong `g_signals[]`! Để ở Pha 3 có nghĩa là toàn bộ phép đo MFE (`SLTP.mqh`), Tier 1/2 (`ProbabilityEngine`), Walk-Forward ở Pha 1–2 đều đo trên **tập tín hiệu sai**, rồi sang Pha 3 mới sửa tập tín hiệu!
  2. `[LỖI SAI CHẮC CHẮN KÉP TRONG KẾ HOẠCH 3.5 — Đệ quy tràn Stack MQL4 & TỰ BÁC BỎ VECTOR TEST CỦA CHÍNH MÌNH!]`
     Đọc kỹ [SignalCases.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalCases.mqh#L248-L265) và dòng 363–364 của kế hoạch `3.5`:
     - *Lỗi 1 (Stack Overflow MQL4):* Đặt lời gọi `!ConfirmedCrossUp(i - 1)` bên trong thân `ConfirmedCrossUp(int i)` biến hàm thành **đệ quy tuyến tính** lùi tới tận `i = 2`! Với `350.000` nến M1 trên Tester, lời gọi đệ quy sâu hàng trăm nghìn tầng gây tràn stack ngay lập tức!
     - *Lỗi 2 (Tự bác bỏ chính test case của kế hoạch):* Thử vector test dòng 364 (`Green = [40.0, 41.2, 46.5]`, `Red = [41.0, 41.0, 42.0]` tại `[i-2, i-1, i]`) vào `ConfirmedCrossUp` trong [SignalCases.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalCases.mqh#L248-L255):
       Tại bar `i - 1`: `Green[i-2] (40.0) <= Red[i-2] (41.0)` **VÀ** `Green[i-1] (41.2) > Red[i-1] (41.0)` **VÀ** `Green[i-1] (41.2) > Green[i-2] (40.0)` → biểu thức gốc ở `i - 1` **ĐÃ TRẢ `TRUE`** (ở bar `i - 1` nó chỉ rớt ở `RSIStrategy.mqh` vì góc `1.2` chưa đủ `strongAngle`, chứ không rớt trong `SignalCases.mqh`)! Nếu đến bar `i` lại đòi `!ConfirmedCrossUp(i - 1)`, điều kiện đó trả về **`FALSE`**, **chặn chết chính vector test `[40, 41.2, 46.5]` mà mục 3.5 muốn khôi phục!**
  3. `[Kiểm chứng hợp đồng EA khi để BufferBuySignal[0] / BufferSellSignal[0] == EMPTY_VALUE (3.7)]`
     Kiểm tra trực tiếp [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L500), [L526](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L526), [L2304](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L2304), [L3122](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3122): EA **chỉ đọc `i = 1 .. scanLimit` (`shift >= 1`)**, tuyệt đối không bao giờ đọc `shift = 0`. Để `BufferBuySignal[0]` và `BufferSellSignal[0]` bằng `EMPTY_VALUE` không làm đứt bất kỳ hợp đồng nào của EA mà khóa cứng 0% repaint cho `iCustom`.
- **Lý do:** Bằng chứng mã nguồn tại [SignalCases.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalCases.mqh#L248-L301), [RSIStrategy.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/RSIStrategy.mqh#L54-L107), [SignalDetector.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalDetector.mqh#L28-L37), và [QuantEdge_EA_Template.mq4](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L500-L530).
- **Giải pháp:**
  1. **Đôn `3.4`, `3.5`, `3.7` lên Pha 1** (cùng lúc khóa luồng tín hiệu gốc).
  2. Sửa `3.5` sạch đệ quy và đúng logic 2-bar:
     - Giữ nguyên hàm thuần không đệ quy `ConfirmedCrossUp(int i)` / `ConfirmedCrossDown(int i)` trong [SignalCases.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalCases.mqh#L248-L265).
     - Trong [RSIStrategy.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/RSIStrategy.mqh#L89-L98): xóa điều kiện thừa `greenCrossUp &&` / `greenCrossDown &&`.
     - Để tránh bắn lặp 2 lần liên tiếp cùng một cú cắt khi `cooldown <= 1`, kiểm tra tại bar `i` trong `RSIStrategy.mqh`:
       `bool sameDirJustFired = (g_signalCount > 0 && g_signals[g_signalCount - 1].barIndex == i - 1 && g_signals[g_signalCount - 1].isBuySignal);`
       (không gọi đệ quy `ConfirmedCrossUp(i - 1)`, nhờ đó khi `i - 1` không đủ góc phát Case 8, bar `i` vẫn bắt được nhịp bứt phá `[40, 41.2, 46.5]`!).
  3. Với `3.7`: trong [SignalDetector.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Signal/SignalDetector.mqh#L28-L37) dùng `(int)((time[i] - g_signals[g_signalCount-1].signalTime) / PeriodSeconds(PERIOD_CURRENT)) < _cooldown` bỏ neo `InpMaxBars > 500`; trên `i == rates_total - 1` (`shift = 0`) luôn ghi `EMPTY_VALUE` vào cả 26 buffer (chỉ giữ popup `[FORMING]` nếu user bật Alert).
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* (a) Vector `[40.0, 41.2, 46.5]` vs `[41.0, 41.0, 42.0]` kích hoạt đúng `Case 8 BUY` tại bar `i` với 0 lời gọi đệ quy; (b) `BufferBuySignal[0] == EMPTY_VALUE && BufferSellSignal[0] == EMPTY_VALUE` ở `100%` tick; (c) Tập tín hiệu trên `450` nến cuối khi `InpMaxBars = 500` vs `1500` khớp `>= 99%`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** — Tác động thẳng lên việc có/không có tín hiệu tại từng cây nến M1.
- **Phụ thuộc/xung đột:** Phải hoàn thành ở Pha 1 trước toàn bộ Pha 2–4.

---

### [3.6] `[MAJ-M03-3]` Xử Lý 8 Dead Inputs & `SignalEngine.mqh`
- **Ý đồ đúng:** Chấm dứt tình trạng người dùng chỉnh 8 tham số đầu vào nhưng indicator phớt lờ hoàn toàn vì chưa đấu nối.
- **Phán quyết:** **SỬA** (đấu nối `InpMinMTFAgreement` & `InpStrictDuplicate` ở trạng thái mặc định **TẮT (`0`/`false`)**, bắt buộc qua ablation sau chi phí mới được bật; dọn 6 input mồ côi `SignalEngine`) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Lỗi sai chắc chắn — Bật ngầm g_cfgMinMTFAgree = 2 trên M1 khi đấu nối trực tiếp]` Kiểm tra [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L92): trong nhánh M1 đang gán sẵn `g_cfgMinMTFAgree = 2;`. Nếu chỉ đấu nối `GetActiveMinMTFAgree()` như kế hoạch 3.6 mà không đặt lại `g_cfgMinMTFAgree = 0`, ngay khi vá xong mã nguồn, bộ lọc sẽ **lặng lẽ chặn hàng loạt tín hiệu M1 mặc định** dù chưa có bất kỳ kiểm chứng nào rằng lọc MTF giúp tăng EV sau phí!
- **Lý do:** Đối chiếu [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L92) và [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh#L97-L115).
- **Giải pháp:**
  1. Đặt `InpMinMTFAgreement = 0` và `g_cfgMinMTFAgree = 0` (cho M1), `InpStrictDuplicate = false`, rồi đấu nối đúng logic vào `SignalDetector.mqh` / `GetTradeRecommendation` để tham số thực sự có tác dụng khi user muốn dùng.
  2. Chạy ablation trên `tools/signal_edge.py` sau chi phí (`minMTFAgree ∈ {0, 1, 2, 3}`, `StrictDuplicate ∈ {false, true}`) — **chỉ bật mặc định nếu EV ròng/lệnh tăng thực chất và tổng R ròng không sụt nặng**.
  3. 6 input mồ côi của [SignalEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/SignalEngine.mqh): đánh dấu `[DEPRECATED - UNUSED]` ở cuối [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh) (tuyệt đối không chạm vị trí 8 input đầu).
- **Nghiệm thu thay thế:** *Tự động hóa:* Test kiểm tra khi bật `InpMinMTFAgreement = 2` vs `0` và `InpStrictDuplicate = true` vs `false` cho số lượng tín hiệu khác nhau thực sự; mặc định `0`/`false` giữ nguyên `100%` baseline tín hiệu.
- **Tác động tới tín hiệu M1 vàng:** **Vừa–Cao** (nếu ablation chứng minh lọc được tín hiệu nhiễu).
- **Phụ thuộc/xung đột:** Dựa trên MTF nhân quả của `1.6`.

---

### [3.8] `[MAJ-M10-4]` Tách `VirtualTradeTracker` Khỏi UI Click & Sửa Cận Vòng Lặp Zone
- **Ý đồ đúng:** Ngăn việc người dùng click xem lại mũi tên lịch sử làm đóng nhầm lệnh ảo đang theo dõi và làm bẩn log `virtual_trades_*.csv`.
- **Phán quyết:** **SỬA** (đặt mặc định `InpEnableVirtualTrades = false` trên M1; giữ tách khỏi UI click ở Pha 3) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Kiểm chứng ảnh hưởng lên nhãn ML ở Pha 4]` Mở [VirtualTradeTracker.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/VirtualTradeTracker.mqh) và [SignalLogger.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Data/SignalLogger.mqh): `VirtualTradeTracker` ghi ra file riêng `virtual_trades_*.csv` và đọc/ghi tách biệt với 3 file `signals_*.csv`, `scoring_*.csv`, `outcomes_*.csv` dùng cho XGBoost. Vì vậy nó **không làm nhiễu nhãn ML ở Pha 4**.
  2. `[Chi phí/Lợi ích cho M1 vàng]` Tuy không làm bẩn nhãn ML, mỗi khi bật `InpEnableVirtualTrades = true` trên M1, nó gọi `UpdateVirtualPositions_Tick` mỗi tick ([QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L770)) và gọi `CalculateEntryZones` (phân phối giá đa vùng). Không cần thiết cho chỉ báo phát tín hiệu đơn M1.
- **Lý do:** Đối chiếu [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L769-L780) và [VirtualTradeTracker.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/VirtualTradeTracker.mqh#L42-L92).
- **Giải pháp:** Đặt mặc định `InpEnableVirtualTrades = false` cho vận hành chuẩn M1 (giảm tải tick); vẫn thực hiện bản vá tách khỏi `activeSig` UI và sửa `for(int z = 0; z < 5; z++)` ở Pha 3 cho sạch kiến trúc khi bật nghiên cứu.
- **Nghiệm thu thay thế:** *Tự động hóa:* So sánh SHA-256 của `virtual_trades_*.csv` trong 2 lượt replay (0 click vs 20 click mũi tên) phải trùng 100%.
- **Tác động tới tín hiệu M1 vàng:** **Thấp** (chỉ tách ghép nhầm UI khỏi module sổ ảo phụ).
- **Phụ thuộc/xung đột:** Giảm khối lượng `CalculateEntryZones` khi đi kèm `2.5`.

---

## PHA 4: PHẢN BIỆN CHI TIẾT (`4.1` – `4.4`)

### [4.1] `[CRIT-M09-3]` Hợp Nhất Trích Xuất 25 Đặc Trưng Train–Serve & Chuẩn Hóa Tên Symbol
- **Ý đồ đúng:** Chống lệch phân phối (train–serve skew) giữa 25 feature lúc ghi CSV để train và lúc suy luận trực tuyến trên MQL, đồng thời giải quyết lệch hậu tố tên symbol giữa các broker.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Kiểm chứng SL_PipSize() và tính không dừng của SPREAD_PIPS trên vàng M1]` Mở [SignalLogger.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Data/SignalLogger.mqh#L114-L125): `SL_PipSize()` đã hardcode `0.1` cho `XAU`/`GOLD` nên không bị lệch 10x giữa broker 2 chữ số (`_Point=0.01`) và 3 chữ số (`_Point=0.001`). **TUY NHIÊN**, `SPREAD_PIPS` theo đô la tuyệt đối **không dừng theo thời gian/giá vàng**: khi vàng ở `\$1.800` (`ATR M1 ≈ \$0.45`), spread `2.5 pips` (`\$0.25`) bằng **`55% ATR`**; khi vàng lên `\$2.900` (`ATR M1 ≈ \$1.40`), cùng `2.5 pips` chỉ còn **`18% ATR`**! Ngưỡng chia cây của XGBoost học trên năm cũ sẽ bị sai lệch hệ thống ở mặt bằng biến động mới.
  2. `[Lỗi sai chắc chắn trong GetCleanSymbolName() gây trượt khớp GOLDm và nguy cơ nhầm lẫn cặp tiền]` Mở [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L98-L114):
     - Dòng 109 viết `if((last == "c" || last == "m") && len > 6)`: với tài khoản dùng mã **`GOLDm` hoặc `GOLDc` (`len == 5 <= 6`)**, điều kiện `len > 6` thất bại khiến nó giữ nguyên `"GOLDm"` không khớp được với `"GOLD"` hay `"XAUUSD"`!
     - Các hậu tố 2–3 ký tự của broker vàng (`XAUUSDpro`, `XAUUSD_i`, `XAUUSDraw`, `XAUUSD-VIP`, `XAUUSD#`) đều bị trượt khỏi `GetCleanSymbolName()`.
     - Ngược lại, nếu bóc hậu tố lỏng lẻo bằng regex tự do có nguy cơ gộp nhầm `XAUEUR` / `XAUAUD` vào model của `XAUUSD`!
- **Lý do:** Đối chiếu [SignalLogger.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Data/SignalLogger.mqh#L114-L125), [Normalize.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh#L98-L114), và [XGBModel.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/AI/XGBModel.mqh#L285-L301).
- **Giải pháp:**
  1. Trong `XGB_BIN_VERSION = 2` (vốn retrain từ đầu trên log sạch): thay feature slot 6 đưa vào mô hình bằng tỷ số bất biến theo biến động **`SPREAD_ATR = sig.spreadAtSignal / MathMax(sig.atrAtSignal, _Point)`** (không thứ nguyên; giữ `SPREAD_PIPS` làm cột tham khảo cho người đọc CSV nếu muốn, nhưng vector 25 feature của XGBoost và MQL dùng cùng `SPREAD_ATR`).
  2. Viết hàm chuẩn hóa tường minh `CanonicalizeTradingSymbol(string sym)`:
     - Viết hoa, cắt phần sau dấu phân cách (`.`, `_`, `-`, `#`) nếu phần gốc dài `>= 4`, bóc danh sách đóng các hậu tố tài khoản đã biết (`PRO`, `RAW`, `ECN`, `MICRO`, `MINI`, `STD`, `VIP`) và hậu tố 1 chữ (`C`, `M`, `I`, `X`) **chỉ khi phần gốc còn lại là `GOLD`, `SILVER`, hoặc đúng 6 chữ cái ISO** (`XAUUSD`, `XAGUSD`, `EURUSD`...).
     - Ánh xạ bảng đồng nghĩa kim loại quý duy nhất: `GOLD -> XAUUSD`, `SILVER -> XAGUSD` (giữ nguyên `XAUEUR`, `XAUJPY`).
     - Trong `XGBFindModel`: ưu tiên khớp chính xác `(rawSym, tf)` rồi mới fallback sang `(CanonicalizeTradingSymbol(rawSym), tf)`.
- **Nghiệm thu thay thế:** *Tự động hóa:* Unit test chứng minh `GOLDm -> XAUUSD`, `XAUUSDc -> XAUUSD`, `XAUUSD.pro -> XAUUSD`, `XAUEUR -> XAUEUR` (không trộn nhầm); so sánh 25 cột từ `LogSignalEntry` vs `BuildXGBFeatureVector` trên 100 tín hiệu khớp `< 1e-9`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** (với tầng XGBoost nếu dùng; bằng `0` với tín hiệu gốc Case 1–9).
- **Phụ thuộc/xung đột:** Yêu cầu retrain sạch ở `4.4` sau khi đổi slot 6 sang `SPREAD_ATR`.

---

### [4.2] & [4.3] `[CRIT-M09-1, CRIT-M09-2]` Sửa `feature_index = -1`, `base_logit` & Parity `XGB_BIN_VERSION = 2`
- **Ý đồ đúng:** Sửa triệt để lỗi toàn bộ 194/194 nút trong của model export ra `fi == -1`, khôi phục `base_logit` cho mô hình, và đảm bảo bộ suy luận MQL chạy khớp với XGBoost Python.
- **Phán quyết:** **SỬA** (bắt buộc Parity Bit-Exact qua cả MQL4 Test Script; **CẤM tương thích ngược với `XGB_BIN_VERSION = 1`**) — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Bắt buộc kiểm thử Parity Bit-Exact Python ↔ MQL trên ranh giới IEEE-754 float32]` Kế hoạch `4.2` chỉ kiểm tra `verify_binary_parity()` bằng trình mô phỏng viết trong Python — chưa thực sự chạy `XGBPredict()` bên trong **MQL4**! Hơn nữa, bên trong C++ `xgboost.DMatrix`, toàn bộ feature đầu vào và ngưỡng tách cây được ép về **`float32` (single precision)** khi đánh giá `x_f32 < thresh_f32`, còn MQL4 lưu mảng feature và `split_value` bằng **`double` (`float64`)**. Ở các feature rời rạc/biên ngưỡng (`CASE_NUMBER`, `SESSION`, `RSI = 30.0`), chênh lệch làm tròn `1e-8` giữa `float32` và `double` có thể lật nhánh cây!
  2. `[Phán quyết dứt khoát về tương thích ngược v1: TỪ CHỐI CỨNG]` Kế hoạch `4.3` dòng 434 để mở tùy chọn hỗ trợ đọc v1. Thực nghiệm trong `XGBModels.bin` và `XGBModels_shadow.bin` hiện tại đã chứng minh **100% file v1 có `fi == -1` toàn bộ nút**. Hỗ trợ v1 là mở cửa cho bug chết người quay lại lặng lẽ!
- **Lý do:** Kết quả kiểm tra nhị phân thực tế (`194/194` nút lỗi ở cả `XGBModels.bin` lẫn `XGBModels_shadow.bin`), cấu trúc `float32` của `xgboost.DMatrix`, và [XGBModel.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/AI/XGBModel.mqh#L120-L203).
- **Giải pháp:**
  1. **Từ chối cứng mọi `XGB_BIN_VERSION != 2` trong `XGBLoadModels()`:** In cảnh báo `[XGB-ERR] Obsolete binary v1 rejected` và đặt `g_xgbModelLoaded = false`.
  2. **Khử lệch `float32` ↔ `double`:** Khi xuất ngưỡng `split_cond` từ JSON/UBJ của XGBoost trong [quantedge_xgboost_train.py](file:///d:/Thanh/Forex/RSI_Advanced/tools/quantedge_xgboost_train.py), lưu giá trị chính xác `float(np.float32(split_cond))` xuống `double`, và trong `XGBPredict` ép `(float)features[fi]` trước khi so sánh với `(float)node.splitValue` (hoặc dùng đúng `float32` trong MQL4 vốn hỗ trợ kiểu `float` 32-bit chuẩn IEEE-754!).
  3. **Bắt buộc Test Parity End-to-End 2 bước:** Python xuất `parity_vectors_200.csv` + `booster_preds.csv` → chạy script MQL4 gọi `XGBLoadModels()` + `XGBPredict()` thực tế xuất `mql_preds.csv` → Python assert **`0` mẫu khác nhánh và `max_abs_diff < 1e-6`**.
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Script CI chạy cả bước export Python lẫn MQL4 `XGBPredict` trên 200 vector biên (bao gồm giá trị đúng bằng `splitValue ± 1e-6`), kiểm tra `max_abs_diff < 1e-6` và thử nạp file v1 phải trả `false`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** (sống còn cho tầng ML; bằng `0` cho tín hiệu gốc nếu chưa bật ML).
- **Phụ thuộc/xung đột:** Dựa trên vector feature đồng bộ từ `4.1`.

---

### [4.4] `[MAJ-M09-4]` Làm Sạch Ghép CSV, Purge Theo Thời Gian Thực & Chặn Xuất Model Yếu
- **Ý đồ đúng:** Sửa lệch `Scoring` mất dòng, bỏ `REVERSAL` ra khỏi bộ đếm XGB Brier, lọc `PENDING` trước `drop_duplicates`, purge theo `OUTCOME_TIME`, và chặn ghi đè model yếu lên production.
- **Phán quyết:** **SỬA** — Mức độ chắc chắn: **Cao**.
- **Phản biện:**
  1. `[Thiếu Embargo sau Time-Purge]` Chỉ chặn `train.OUTCOME_TIME < val_start_signal_time` vẫn để cho các đặc trưng nhìn lùi của mẫu đầu tiên trong `val` (`ATR_RATIO` dùng `ATR(50)` = 50 phút, `RollWR`, `SessionStats`) chồng lên các cây nến cuối của tập `train`, tạo rò rỉ tương quan chế độ biến động tại biên fold.
  2. `[Cổng OOS đơn điểm AUC > 0.55 & oos_brier < climatology không đủ chặn model ăn may/lỗ sau phí]` Trên vài trăm mẫu M1 trong 1 fold, sai số chuẩn AUC ~`0.03–0.04` khiến model vô dụng dễ vượt `0.55` ở 1 fold nhiều xu hướng rồi thua sấp mặt ở 4 fold khác; tệ hơn, **AUC chỉ đo khả năng xếp hạng thắng TP1 trước SL chứ không đo EV ròng sau chi phí spread/slippage của vàng M1**!
  3. `[Thứ tự nghiêm ngặt]` Tuyệt đối không chạy lại trainer trên đống CSV bẩn hiện có trong hệ thống; phải xóa/cô lập `.bin` v1 ngay, đợi Pha 1–3 chạy qua cổng kiểm định mới thu log sạch để train.
- **Lý do:** Đối chiếu [quantedge_xgboost_train.py](file:///d:/Thanh/Forex/RSI_Advanced/tools/quantedge_xgboost_train.py#L229-L347), [L900-L950](file:///d:/Thanh/Forex/RSI_Advanced/tools/quantedge_xgboost_train.py#L900-L950), và tiêu chuẩn kiểm định Walk-Forward cho chuỗi tài chính tần suất cao M1.
- **Giải pháp:**
  1. **Time-Purge + Embargo:** Thêm khoảng đệm **Embargo `>= 60` phút (`3600s` trên M1)** giữa `max(train.OUTCOME_TIME)` và `min(val.SIGNAL_TIME)`.
  2. **Bộ 4 cổng bắt buộc trong `validate_model()`** (trên $\ge 5$ fold nối tiếp, tổng $N_{\text{OOS}} \ge 500$ mẫu M1 sạch):
     - Cận dưới khoảng tin cậy **Bootstrap 90% của Pooled OOS AUC `> 0.52`** (không chỉ nhìn điểm `> 0.55`).
     - **Độ ổn định theo fold:** $\ge 4/5$ folds có `fold_AUC > 0.51` và `fold_BSS > 0.0` (không có fold nào sập `fold_BSS < -0.03`).
     - **Hiệu chuẩn:** Pooled `OOS BSS >= +0.015` và `ECE (5 bins) <= 0.06`.
     - **Kinh tế học sau chi phí M1:** Nhóm `Top-30%` điểm số dự báo phải đạt **$\overline{R}_{\text{net, OOS}} > +0.05R$/lệnh sau trừ spread + slippage thực tế** và cao hơn trung bình toàn tập OOS!
- **Nghiệm thu thay thế:** *Tự động hóa 100%:* Pytest trên dữ liệu tổng hợp có `1` fold tăng ảo và `4` fold nhiễu (`Pooled AUC = 0.56`, `Top-30% R_net = -0.02R`) -> gate mới bắt buộc **TỪ CHỐI xuất model**; kiểm tra log sạch có `100%` dòng `scoring` khớp `signals` và không trùng `PENDING`.
- **Tác động tới tín hiệu M1 vàng:** **Cao** (chỉ mở ML khi thực sự có ích; chặn hoàn toàn triển khai mô hình giả tạo).
- **Phụ thuộc/xung đột:** Bước cuối cùng, phụ thuộc toàn bộ Pha 1–3 hoàn chỉnh.

---

## PHẢN BIỆN BA QUYẾT ĐỊNH MỞ (OPEN DECISIONS)

### Quyết định #1: Nhịp độ triển khai & Chiến lược MT4 ↔ MT5
- **Lựa chọn của Kế hoạch v1:** Option A (từng pha rồi build 4 artifact qua `make.ps1`) vs Option B (chạy liền 4 pha).
- **Phản biện:**
  - *Bác bỏ Option B:* Sửa một loạt 4 pha trong khi `3.4 / 3.5 / 3.7` đổi tập tín hiệu gốc và `1.7 / 1.8` đổi toàn bộ hệ tọa độ quét lịch sử sẽ làm lẫn lộn nguyên nhân nếu Prefix Invariance Test thất bại.
  - *Sửa Option A:* Không dùng `make.ps1` trần (gây ghi đè binary vào 5 terminal live và mất >22s/lần). Chuyển sang **làm từng Pha trên MT4 trước bằng `.\make.ps1 -MT4BuildOnly`, đóng băng 2 file `.mq5` tới hết Pha 4**, giữ kỷ luật tương thích `MQLCompat.mqh` trong `Include/QuantEdge/*.mqh`, rồi port sang `.mq5` và deploy ở Pha cuối cùng.
- **Chốt lựa chọn đề xuất:** **Option A cải tiến (MT4-First từng pha qua `-MT4BuildOnly` + đóng băng `.mq5` tới Pha 5)**.

### Quyết định #2: Chế độ SL/TP mặc định (`InpSLTPMode`) trong `Config.mqh`
- **Lựa chọn của Kế hoạch v1:** Option A (chuyển tạm sang `SLTP_FIXED` / `SLTP_DYNAMIC`) vs Option B (giữ `SLTP_EV_OPTIMIZED` sau khi vá Pha 2).
- **Phản biện:**
  - *Bác bỏ Option B:* Trên M1 vàng, $\text{edge}$ thô sát `0.50` và tỷ số $\kappa = \sigma/\text{ATR}$ dao động mạnh theo phiên Á/Âu/Mỹ; đặt mặc định `SLTP_EV_OPTIMIZED` ngay lập tức khiến bộ tối ưu dễ phóng đại nhiễu mẫu thành TP xa hoặc hẹp bất ổn trước khi kiểm chứng OOS sau phí.
  - Ngoài ra cần phân biệt giữa `SLTP_FIXED` (dùng thẳng hệ số `TFConfig` M1: `SL = 0.8 ATR * caseMult`, `TP1 = 1.0 ATR` không bị `1.0` chặn) và `SLTP_DYNAMIC` (vốn chịu phân phối MFE `2.3` chưa qua ablation).
- **Chốt lựa chọn đề xuất:** **Option A: Mặc định `SLTP_FIXED`** làm chuẩn cơ sở M1 sạch; chỉ mở `SLTP_DYNAMIC` hoặc `SLTP_EV_OPTIMIZED` (bản đã có $\kappa$, 2 rào hữu hạn và trừ $C_{\text{rt}}$) sau khi thắng `SLTP_FIXED` về EV ròng OOS.

### Quyết định #3: Cách xử lý 8 Dead Inputs (`[MAJ-M03-3]`) trong `Config.mqh`
- **Lựa chọn của Kế hoạch v1:** Option A (đấu nối `InpMinMTFAgreement` & `InpStrictDuplicate`, deprecate 6 input `SignalEngine`) vs Option B (chỉ sửa comment, giữ nguyên không đụng).
- **Phản biện:**
  - *Bẫy ẩn ở Option A của v1:* Đấu nối thẳng `GetActiveMinMTFAgree()` sẽ vô tình kích hoạt `g_cfgMinMTFAgree = 2` đang ngủ yên trong [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L92), cắt bớt tín hiệu M1 mặc định trước khi có bằng chứng OOS!
  - *Bẫy ẩn ở Option B của v1:* Để người dùng chỉnh `InpMinMTFAgreement` hoặc `InpStrictDuplicate` mà chẳng có tác dụng gì là đánh lừa người vận hành/backtest.
- **Chốt lựa chọn đề xuất:** **Đấu nối code sạch cho `InpMinMTFAgreement` và `InpStrictDuplicate` NHƯNG đặt mặc định TẮT (`0` và `false` cả trong `Config.mqh` lẫn profile M1 `TFConfig.mqh`)** cho tới khi ablation sau chi phí trên M1 chứng minh có lợi mới bật; 6 input mồ côi của `SignalEngine.mqh` gắn nhãn `[DEPRECATED - UNUSED]` ở cuối [Config.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh) (bảo toàn 8 input đầu của `iCustom()`).

---

## PHẦN TỔNG HỢP

### 1. Lỗi Nội Tại Của Kế Hoạch v1 (9 Lỗi Kỹ Thuật / Tự Mâu Thuẫn Đã Phát Hiện)

| # | Vị trí trong Kế hoạch v1 | Phân loại | Bản chất lỗi được chứng minh trên mã & toán |
|:--|:--|:--|:--|
| 1 | `3.4`, `3.5`, `3.7` nằm ở Pha 3 (sau Pha 1–2) | Lỗi thứ tự pha chắc chắn | Làm thay đổi tập tín hiệu gốc `g_signals[]` *sau khi* Pha 1–2 đã đo MFE, Tier 1/2 và Walk-Forward, khiến toàn bộ số liệu Pha 1–2 vô hiệu. |
| 2 | `1.3` dùng `totalSamples` của `2.11` ngay ở Pha 1 | Phụ thuộc ngược pha chắc chắn | Suốt Pha 1 trước khi vá `2.11`, Tier 3 thổi `totalSamples` lên 150–300, vô hiệu hóa cổng `probSamples < 50` trên 100% tín hiệu cold-start M1. |
| 3 | `1.3` thêm 9 trường vào `SignalData`, `2.9` mới bump magic | Nguy cơ bố cục nhị phân & `ZeroMemory` thiếu | `Globals.mqh:131-165` thiếu `ZeroMemory`, đã để sẵn rác RAM ở 4 trường cuối; để qua Pha 2 mới bump magic tạo rủi ro lệch schema trung gian. |
| 4 | `1.5` dùng `PeriodSeconds(PERIOD_CURRENT)` trong `GetNormH4Shift` | Lỗi tọa độ/chu kỳ chắc chắn | Khi gọi từ M1 (`PeriodSeconds == 60s`), `bt = iTime(NULL, H4)` chỉ được cộng `60s` thay vì `14400s`, gây trễ thêm 4h cho H4 và 24h cho D1. |
| 5 | `1.7` & `1.8` chặn `deepEnd = MathMin(barIndex - maxFwd...)` và cache theo `asOfBar` | Lỗi trộn tọa độ Series/Non-Series + treo CPU | `SLTP.mqh:583` & `ProbabilityEngine.mqh:975` lặp bằng series shift `d` (0=mới nhất) nhưng chặn bằng `barIndex` (0=cũ nhất) → vẫn quét tương lai! Đồng thời cache theo từng bar khiến 1 năm M1 phải thực hiện hàng tỷ phép tính. |
| 6 | `3.5` kiểm tra `!ConfirmedCrossUp(i - 1)` bên trong `ConfirmedCrossUp(i)` | Lỗi đệ quy Stack Overflow + tự bác bỏ vector test | Đệ quy $O(i)$ tới đầu lịch sử làm tràn stack MT4; đồng thời giết chính vector `[40.0, 41.2, 46.5]` của kế hoạch (vì tại `i-1`, `41.2 > 41.0` đã làm hàm gốc trả `true`). |
| 7 | `3.2` dùng heuristic `g_us10y.price > 25.0` để nhận diện trái phiếu | Lỗi sai chuẩn niêm yết chắc chắn | `^TNX` có trong `US10YAnalysis.mqh:42` niêm yết bằng `Yield × 10` (`43.50 > 25.0`), bị nhận nhầm thành giá trái phiếu và đảo ngược sai dấu 100%. |
| 8 | `1.4` test `GetUTCHour == TimeHour(GetUTCDatetime)` & gán EU DST cho broker vàng | Test Tautology + sai múi giờ NY-Close | So hàm với chính nó không kiểm chứng được lịch; ThinkMarkets/ICMarkets dùng US DST (lệch 3–4 tuần/năm so với EU DST). |
| 9 | `0.5` chạy `make.ps1` trần & `2.2` đồng nhất `ATR == σ`, bỏ chi phí M1 | Lỗi vận hành + sai mô hình toán | `make.ps1` trần tự ghi đè binary lỗi vào 5 terminal live; `_ComputeEV` phóng đại phương sai ~2.55x và quên chi phí khứ hồi chiếm `25–45%` của `1R` trên M1. |

---

### 2. Hạng Mục Còn Thiếu Cho Chất Lượng Tín Hiệu M1 Vàng (Ngoài 34 Bugs)

1. **`[NEW-M1-01]` Nhiễu RSI / ATR / `angleZ` ngay sau Gap nghỉ CME (`22:00–23:00 UTC`) và Gap mở tuần Thứ Hai:**
   - Vàng XAUUSD đóng cửa bảo trì 60 phút mỗi ngày (`22:00–23:00 UTC`) và 48h cuối tuần. Cây nến M1 đầu tiên mở lại (`23:00 UTC` / mở tuần) thường nhảy gap `\$3–\$30`, làm `RSI(14)`, `ATR(14)` và `angleZ = |Green[i] - Green[i-2]|` vọt ảo suốt 3–14 nến M1 đầu phiên → kích hoạt tín hiệu breakout `Case 6/8` giả với `ATR` bị thổi phồng giả tạo!
   - *Giải pháp:* Thêm bộ đếm `barsSinceGap`: nếu `time[i] - time[i-1] > 5 * PeriodSeconds(PERIOD_CURRENT)`, khóa phát sinh tín hiệu mới trong `InpGapCooldownBars = 5` nến M1 đầu tiên sau gap.
2. **`[NEW-M1-02]` `Case 7` (Sideway Breakout) đang bật mặc định trên profile M1 dù đã chứng minh thua lỗ:**
   - Tại [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L97), nhánh `tf <= TF_M1` vẫn đặt `g_cfgCase[7] = true` bất chấp khảo sát trong [PROJECT_STATUS.md](file:///d:/Thanh/Forex/RSI_Advanced/PROJECT_STATUS.md) ghi nhận Case 7 âm nặng trên M1 do sideway giả liên tục. Phải tắt mặc định (`g_cfgCase[7] = false` trên M1).
3. **`[NEW-M1-03]` Ảo giác Spread cố định trong MT4 Strategy Tester (`.hst`/`.fxt`) & `MarketInfo(MODE_SPREAD)` áp ngược quá khứ:**
   - [QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L577) gán `MarketInfo(Symbol(), MODE_SPREAD) * _Point` của hiện tại cho mọi nến lịch sử trong `fullRecalc`. Còn trong Tester MT4, nếu chạy spread cố định (VD `15 points`), tín hiệu phiên Á (`23:00–06:00 UTC`, thực tế spread `30–50 pts`) và giao phiên hiện lên đẹp giả tạo. Cần dùng `spread[i+1] * _Point` cho lịch sử và tùy chọn sàn spread tối thiểu theo phiên khi backtest.
4. **`[NEW-M1-04]` Thiếu `ZeroMemory` trong `StoreSignal()` ([Globals.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Globals.mqh#L131-L165)) & Trượt `barIndex` khi MT4 Backfill Lịch Sử ([QuantEdge_RSI.mq4](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq4#L379)):**
   - Đã chứng minh tại `1.1` và `1.3`; bắt buộc vá ngay ở Pha 1.

---

### 3. Bộ Nghiệm Thu Tự Động Đề Xuất (3 Trụ Cột)

1. **Harness Xuất 26 Buffer & Prefix Invariance Test (`Experts/QE_Indicator_TestHarness.mq4`):**
   - EA thuần đọc qua `iCustom(..., buf 0..25, shift=1)` và kiểm tra `shift=0` ở mỗi nến M1 đóng trong MT4 Strategy Tester (không dính logic giao dịch/quản lý vốn).
   - Chạy hai lần trên cùng lịch sử `XAUUSD M1`:
     - Lần 1: dừng ở bar $T$ (`dump_prefix_T.csv`).
     - Lần 2: chạy tới bar $T + 2000$ (`dump_full_Tplus2000.csv`).
   - **Cổng tổng quát bắt buộc đạt trước mọi Pha kế tiếp:** So sánh toàn bộ dòng $\le T$: sai khác trên `BufferBuySignal`, `BufferSellSignal`, `BufferEntry`, `BufferSL`, `BufferTP1..3`, `BufferProbTP1..3`, `BufferProbSL`, `BufferProbSamples`, `BufferRecLevel..Risk` phải **$= 0.000000$ (`0` dòng lệch)**; `BufferBuySignal[0] == EMPTY_VALUE && BufferSellSignal[0] == EMPTY_VALUE` tại `100%` tick.
2. **Bản Tham Chiếu Toán Học Độc Lập Python (`tools/qe_math_oracle.py`):**
   - Chạy kiểm tra tự động sau mỗi pha cho các hàm thuần:
     - Lịch DST IANA (`zoneinfo` `America/New_York` & `Europe/Athens`) vs `GetHistoricalBrokerGMTOffset()` (2020–2026).
     - Wilder's RSI & `As-Of` HTF RSI causal vs MQL4 buffer.
     - Rào đối xứng $\pm 1.0\text{ ATR}$ trên 50.000 nến GBM $\mu = 0$ ($|z| < 2.58$).
     - Công thức $\text{EV}_{\text{net}}(a,b,H)$ so với Monte Carlo 100.000 quỹ đạo + kiểm tra cực đại trên lưới.
     - Wilson 90% CI & Circular Block-Bootstrap `xorshift64*` ($B=1000$) cho tỷ lệ dương tính giả `3.5%–6.5%`.
     - So khớp `mql_preds.csv` từ MQL4 `XGBPredict` với `booster.predict(DMatrix(X_f32))` (`max_abs_diff < 1e-6`).
3. **Chụp Baseline CSV Trước Khi Sửa (`Build/baseline_pre_fix_M1.csv`):**
   - Dùng chính `QE_Indicator_TestHarness.mq4` trên bản `HEAD + working tree` hiện tại (`684dcd6`) chạy trên 1 tháng chuẩn `XAUUSD M1` lưu snapshot 26 buffer + `git diff > Build/working_tree_prefix.patch` ở Pha 0 để đo chính xác delta tín hiệu, `ProbTP1`, `SL/TP` sau từng pha.

---

### 4. Lộ Trình Sắp Xếp Lại (Ưu Tiên Chất Lượng Tín Hiệu M1 Trước)

| Pha mới | Hạng mục bao gồm | Quyết định (`GIỮ / SỬA / HOÃN / CẮT`) | Lý do sắp xếp & ưu tiên M1 vàng |
|:--|:--|:--|:--|
| **Pha 0: Chuẩn bị & Harness** | Snapshot git + `baseline_pre_fix_M1.csv` + `QE_Indicator_TestHarness.mq4` + `qe_math_oracle.py` + chỉnh `make.ps1` tách `-Deploy` | **MỚI (Bắt buộc)** | Không có thước đo tự động và baseline cố định thì mọi khẳng định hết repaint/look-ahead đều là cảm tính; `-MT4BuildOnly` chặn ghi đè 5 terminal live. |
| **Pha 1: Tín hiệu gốc M1, Hợp đồng & Zero Look-Ahead** | `0.1–0.5`, `1.1`, `1.2`, `1.3`, `1.4`, `1.6`, `1.7`, `1.8`, **`3.4`**, **`3.5`**, **`3.7`**, **`2.6`**, **`NEW-M1-01..04`**; **`1.5` (`CẮT khỏi M1 / HOÃN H4-D1`)** | `1.1–1.4, 1.6–1.8, 2.6, 3.4, 3.5, 3.7`: **SỬA** · `1.5`: **CẮT M1 / HOÃN** | Khóa cố định tập tín hiệu gốc M1 (`Case 6/8/9`, gap guard, bỏ `Case 7` âm, không repaint `shift=0`), `SpreadRegime` nửa đời 3h, `iCustom` primary, US+EU DST, và thuật toán con trỏ `O(1)` (`<= 50ms`) sạch 100% look-ahead trước khi tính bất kỳ xác suất nào. |
| **Pha 2: Chi phí M1, SL/TP, Xác suất & Walk-Forward** | `2.1`, `2.3`, `2.4`, `2.7`, `2.8`, `2.9`, `2.10`, `2.11`, `2.12`, `2.13`, `2.14`; **`2.2` (`SLTP_FIXED` mặc định, HOÃN EV opt)**; **`2.5` (`CẮT/HOÃN multi-zone M1`)** | `2.1, 2.3, 2.4, 2.7–2.14`: **SỬA** · `2.2, 2.5`: **SỬA lõi + HOÃN bật M1** | Triệt tiêu drift giả `0.60`, hạch toán chi phí ròng M1 (`spread + slip`), sửa MFE sub-distribution, khử chồng lấn Tier 3, thêm purge IS/OOS + `B=1000` bootstrap + Wilson 90% CI (`n >= 30`), và kiểm định `Case 6` M1 có thắng chi phí thực không qua `signal_edge.py`. |
| **Pha 3: Bộ lọc phụ trợ & Ablation sau chi phí** | `3.1` (phần regime; `angleZ` đã sang P1), `3.3` (kèm Shock Proxy MT4), `3.6` (đấu nối ở trạng thái TẮT mặc định + ablation), `3.8` (mặc định tắt trên M1); **`3.2` (`HOÃN / Tắt mặc định M1`)** | `3.1, 3.3, 3.6, 3.8`: **SỬA** · `3.2`: **HOÃN trên M1** | Ngăn macro CFD 20 phút (`US10Y/DXY`) và filter chưa kiểm chứng (`minMTFAgree=2`, `MACD` đoán mò) làm nhiễu tín hiệu M1; chỉ bật filter nào vượt qua ablation sau chi phí. |
| **Pha 4: ML / XGBoost trên Log sạch** | `4.1` (`SPREAD_ATR`, `GOLDm` canonicalize), `4.2` & `4.3` (`float32` parity MQL4 + từ chối cứng v1), `4.4` (Purge + 60m Embargo + 4 cổng OOS sau phí) | **SỬA & ĐỢI LOG SẠCH** | Tuyệt đối chỉ train khi Pha 1–3 chạy sạch và sinh lại CSV mới từ đầu; model phải thắng `Top-30% R_net > +0.05R` sau chi phí trên $\ge 4/5$ folds. |
| **Pha 5: Port MT5 & Deploy** | Đồng bộ [QuantEdge_RSI.mq5](file:///d:/Thanh/Forex/RSI_Advanced/QuantEdge_RSI.mq5) & [QuantEdge_EA_Template.mq5](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq5), chạy `make.ps1 -Deploy` & `graphify update .` | **HOÃN TỚI CUỐI** | Kiểm chứng chéo MT4 ↔ MT5 1 lần duy nhất sau khi hệ thống MT4 đã đạt chuẩn. |

---

### 5. Rủi Ro Lớn Nhất Còn Lại & 3 Câu Hỏi Chốt

**Rủi ro lớn nhất còn lại (Market / Structural Risk):**
Ngay cả khi chỉ báo `QuantEdge_RSI` sạch 100% lỗi kỹ thuật, không repaint và không look-ahead, trên khung **XAUUSD M1**, tổng chi phí ma sát một chiều vào/ra (`spread \$0.18–\$0.30 + trượt giá/commission ≈ \$0.25–\$0.40`) chiếm tới **`30%–45%` khoảng `SL = 0.88 ATR`**. Rất có thể khi loại bỏ hoàn toàn look-ahead (Pha 1) và drift giả `0.60` (Pha 2.1), `Case 6` nguyên thủy trên M1 chỉ đạt thắng thô ~`52–54%` ở `R:R = 1.14`, tức **hòa vốn hoặc âm nhẹ sau chi phí**. Do đó **cổng kiểm định `tools/signal_edge.py` sau chi phí ở cuối Pha 1–2** là sống còn: nếu bản thân tín hiệu M1 gốc không có edge dương sau phí, mọi tối ưu EV hay XGBoost ở Pha 3–4 đều vô nghĩa (phải chỉnh tham số chu kỳ tín hiệu / chọn lọc giờ thanh khoản trước khi sang ML).

**3 câu hỏi cần bạn chốt để bắt đầu Pha 0 & Pha 1:**
1. **Dữ liệu lịch sử & tài khoản broker chuẩn cho M1 XAUUSD:** Bộ kiểm định tự động Pha 0–2 nên lấy dữ liệu lịch sử broker **ThinkMarkets-Demo (`US NY-Close UTC+2/+3`)** đang có sẵn trong thư mục `Build/` hay tài khoản broker nào khác (ví dụ Exness `GMT+0`, IC Markets `US NY-Close`), và giả định chi phí mặc định cho `signal_edge.py` là bao nhiêu (`spread ≈ \$0.20` + commission/slippage)?
2. **Chính sách xử lý `Case 7` & `Case 8/9` trên profile M1 của `TFConfig.mqh`:** Bạn đồng ý **tắt mặc định `Case 7`** trên M1 (chỉ giữ `Case 6` trong `InpAutoTFConfig = true`, còn `Case 8/9` giữ `false` để kiểm định riêng bằng ablation) ngay trong Pha 1 chứ?
3. **Phê duyệt thứ tự mới (`Pha 0 → Pha 1 → ... → Pha 5`):** Bạn có xác nhận thực thi theo **Kế hoạch v2.0** (đôn `2.6`, `3.4`, `3.5`, `3.7` lên Pha 1; đóng băng `.mq5` tới Pha 5; mặc định `SLTP_FIXED` và tắt `US10Y/Intermarket/VirtualTrades/MultiZone` trên M1 cho tới khi thắng ablation) để bắt đầu triển khai Pha 0?

---

## PHỤ LỤC: NHẬT KÝ 3 VÒNG PHẢN BIỆN HỘI TỤ KẾ HOẠCH (v2.0 → v2.2)

### Vòng 1 (Phản biện Kế hoạch v2.0 đối chiếu mã nguồn & toán học — 8 lỗi phát hiện & sửa)
1. **`[R1-CRIT-1]` Lệch trạng thái Working Tree thực tế (`21` file đã sửa + [GVScope.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/GVScope.mqh)):** Phát hiện trên đĩa đã có bản vá một phần của Pha 1 (`struct EntryForecast` trong [Structs.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Structs.mqh), `b + 1` trong [MTFEngine.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/MTFEngine.mqh), `spreadAtSignal` trong [Globals.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Globals.mqh)), đặc biệt `GVScope.mqh` dùng `ChartID()` làm đứt cầu nối khi Indicator & EA khác chart. → **Đã thêm Bước 0.0** đối soát working tree, tái dùng `EntryForecast` và thay `ChartID()` bằng `Core8Hash4` + `GlobalVariableTemp()`.
2. **`[R1-CRIT-2]` Sai công thức $P_{\text{hit}}$ & thứ nguyên $\sqrt{H}$ ở `2.2` (`SLTPOptimizer`):** Biểu thức $1 - \exp(-\frac{\pi^2 H}{2(\tilde{a}+\tilde{b})^2} - \frac{\tilde{\mu}^2 H}{2})$ lệch tới `3.15x` khi $H$ nhỏ (`0.422` vs `0.134`), nhân chung một $P_{\text{hit}}$ cho cả TP lẫn SL khi $\tilde{a} \neq \tilde{b}$ (phóng đại $P_{\text{TP}}$), và dùng $\sqrt{H}$ thay vì $H$ cho drift timeout. → **Đã thay bằng mạng tam phân 1D (1D Trinomial Lattice, `M = 21` nút, $H \le 60$, `< 0.05 ms`, sai số `< 0.5%`)** tính riêng $P_{\text{TP}}(H)$, $P_{\text{SL}}(H)$ và $\mathbb{E}[X_H\mathbf{1}_{\tau > H}]$.
3. **`[R1-CRIT-3]` Thiên lệch tốc độ (Speed / Survival Selection Bias) ở `1.7` & `1.8`:** Nhận mẫu ngay khi `simResolveBar <= curSig.barIndex` trong khi `origin + maxFwd > curSig.barIndex` chỉ chọn lọc các lệnh chạm SL nhanh và bỏ lọt các lệnh thắng chậm cùng nhóm gốc. → **Đã khóa quy tắc cohort-complete (`origin + maxFwd <= curSig.barIndex` và `barIndex + timeBasedMax <= curSig.barIndex`)**, đồng thời tách mảng phẳng theo chiều `g_barMFE_Buy[k]` / `g_barMFE_Sell[k]`.
4. **`[R1-CRIT-4]` Sai đơn vị & số dòng `g_cfgMinMTFAgree` ở `3.6`:** Mã thực tế tại [TFConfig.mqh](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/TFConfig.mqh#L90) là `g_cfgMinMTFAgree = 55` (**phần trăm `0..100`**, không phải `2` khung thời gian ở dòng 92). → **Đã sửa chuẩn dòng 90, đơn vị `%`, lưới ablation `{0, 40, 55, 70}%`.**
5. **`[R1-MAJ-5]` Sai dấu kiểm tra phiên mở cửa ở `1.4` (`TimeGMT() - TimeCurrent() < 300`):** Trên server `UTC+3` (ThinkMarkets hè), hiệu này luôn âm (`-10800 < 300`) kể cả ngay sau khi đóng cửa thứ Sáu; trên `UTC-5` luôn dương (`+18000 > 300`). → **Đã sửa bằng phát hiện tick tiến thật `TimeCurrent() > s_lastServerTime`.**
6. **`[R1-MAJ-6]` Kích hoạt `fullRecalc` giả ở `1.1` (`rates_total - prev_calculated > 1`):** Bổ sung 2–3 nến mới bên phải sau reconnect không làm dịch `barIndex` non-series. → **Đã thu hẹp chỉ bắt backfill bên trái khi `s_oldestBarTime != 0 && curOldest != s_oldestBarTime`.**
7. **`[R1-MAJ-7]` Nhầm hằng số thời gian $\tau$ với chu kỳ bán rã $t_{1/2}$ ở `2.6`:** Thiếu hệ số $\ln 2 \approx 0.69314718$ làm half-life chỉ còn `124.8` phút thay vì `180` phút; đồng thời tách `s_barMaxTickSpread` chỉ chạy ở Live (`!IsBacktestMode()`). → **Đã sửa công thức `1 - exp(-0.69314718 * tfSec / 10800.0)` (`≈ 0.003843`).**
8. **`[R1-MAJ-8]` Xung đột kiểu trả về `int` vs trọng số thực `0.35` ở `2.8`:** → **Đã chốt mã rời rạc `int +2` (chạm kép SL & TP1)** trong `SimulateSignalOutcome` / `simCachedTP`, quy đổi trọng số `0.35` tại tầng cộng dồn `double` của `ScanStoredSignalsBoth`.

### Vòng 2 (Kiểm tra biên sâu trên v2.1 — 4 điểm tinh chỉnh & khóa chặt)
1. **`[R2-MAJ-1]` Sự phụ thuộc của `g_barMFE_Buy/Sell[k]` vào `slRatio` khi chạy `SLTP_DYNAMIC` (`1.7`):** Quy định tiền tính theo `GetActiveSLRatio()` và chỉ rebuild mảng phẳng khi `slRatio` dịch lệch `> 10%` so với giá trị đã cache.
2. **`[R2-MAJ-2]` Sai số khởi tạo Wilder's RSI ở `MTF_ASOF_CLOSE` (`1.6`):** Bắt buộc khởi tạo `(avgGain, avgLoss)` trên tối thiểu **`100` nến HTF đã đóng** (`(13/14)^{100} = 0.06%` dư số, `< 0.2 ms` lúc `fullRecalc`) thay vì chỉ `30` nến (`10.8%` dư số).
3. **`[R2-MAJ-3]` `RR` và `spread` biến thiên theo phiên ở `2.14` (`WalkForward`):** Thay ngưỡng đơn `p_BE` (vốn giả định `RR` và `c_R` hằng số) bằng **lợi nhuận ròng thực từng lệnh** $R_i^{\text{net}} = R_i^{\text{gross}} - \frac{\text{spreadAtSignal}_i + 2\cdot\text{slip}_i}{\text{slDist}_i}$ và chặn `+5 / -10` bằng cận dưới/trên **Block-Bootstrap 90% CI của $\bar{R}_{\text{OOS}}^{\text{net}}$** từ `2.13`.
4. **`[R2-MAJ-4]` Đồng bộ `XGB_BIN_VERSION = 2` sang dịch vụ vận hành (`4.2/4.3`):** Bổ sung bắt buộc [tools/xgb_service.py](file:///d:/Thanh/Forex/RSI_Advanced/tools/xgb_service.py) và [tools/model_registry.py](file:///d:/Thanh/Forex/RSI_Advanced/tools/model_registry.py) vào danh sách tệp cần kiểm tra/cập nhật.

### Vòng 3 (Kiểm tra hội tụ toàn cục trên v2.2 — KẾT QUẢ: ĐẠT HỘI TỤ)
- **Kiểm tra thứ tự pha:** 0 phụ thuộc ngược pha; 0 hạng mục ở Pha 2–4 làm thay đổi ngầm tập tín hiệu gốc `g_signals[]` của Pha 1.
- **Kiểm tra toán học & nhân quả:** 0 lỗi tọa độ Series/Non-Series, 0 speed/selection bias, 0 sai thứ nguyên trong `_ComputeEV` / `EWMA` / `WalkForward`.
- **Kiểm tra khớp thực tế codebase:** Đã đồng bộ hoàn toàn với 21 file trên working tree và đơn vị thực của `TFConfig.mqh:90`.
- **Kết luận:** **0 lỗi Critical, 0 lỗi Major còn lại — Kế hoạch v2.2 đạt trạng thái sẵn sàng triển khai.**
