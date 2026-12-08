# QuantEdge RSI · Sổ task và kết quả kiểm tra

Ngày 08/12/2026. Phạm vi gồm indicator, EA đọc tín hiệu và pipeline xuất model. Mã task khớp với hai tài liệu ngày 07/12.

| Task | Mã | Phạm vi | Trạng thái |
|---|---|---|---|
| 1.1 | CRIT-M10-1 | Sửa thứ tự series & khởi tạo `BufferTP3` (Buffer 25) | Mở |
| 1.2 | CRIT-M10-2 | Định danh Timeframe & Khóa Nguyên Tử (Sequence Lock) cho cầu nối GlobalVariables | Mở |
| 1.3 | MAJ-M10-3 | Cố định Snapshot Dự Báo Tại `t=0` & Thống Nhất Cỡ Mẫu `recN` | Mở |
| 1.4 | MAJ-M01-2 | Sửa Lịch EU DST & Hợp Nhất Hai Hàm Chuyển Đổi UTC | Mở |
| 1.5 | CRIT-M01-1 | Xóa Look-Ahead 2–3h & Repaint Trong Chuẩn Hóa Nến H4/D1 (`CandleNormalize.mqh`) | Mở |
| 1.6 | CRIT-M05-2 | Sửa Đóng Băng & Đọc Nến Chưa Đóng Trong `MTFEngine.mqh` | Mở |
| 1.7 | CRIT-M04-2 | Khóa Thời Điểm Quyết Định (`asOfBar`) Trong `SLTP.mqh` | Mở |
| 1.8 | CRIT-M07-2 | Xóa Look-Ahead Trong `ProbabilityEngine.mqh` (Tier 1/2/3 & Step 5.5) | Mở |
| 2.1 | CRIT-M07-1 | Khử Drift Giả Bằng Rào Cản Đối Xứng $\pm 1.0\text{ ATR}$ Trong `MeasureEdgeFromHistory` | Mở |
| 2.2 | CRIT-M04-1 | Sửa Hàm Mục Tiêu EV Hữu Hạn & Bộ Tìm Kiếm `SLTPOptimizer` | Mở |
| 2.3 | MAJ-M04-3 | Sửa Ngược Phân Vị MFE & Nhiễm MFE Trên Nến Chạm SL | Mở |
| 2.4 | MAJ-M04-4 | Sửa Entry Slippage & Bỏ Cưỡng Bức `R:R >= 1.0` Đè Lên `TFConfig` | Mở |
| 2.5 | MAJ-M04-5 | Sửa Credibility, `adaptiveMax` & Bỏ Ép Khuyến Nghị Pullback Zone Có $\text{EV} \le 0$ | Mở |
| 2.6 | CRIT-M05-1 | Thay Công Thức Tự Triệt Tiêu Trong `UpdateSpreadRegime()` Bằng EWMA Spread Thật | Mở |
| 2.7 | CRIT-M06-1 | Xóa Mảng 2D `PerCase[][]` Trong `InitSessionStats()` & Version Hóa `SESS` Binary | Mở |
| 2.8 | MAJ-M06-2 | Thống Nhất Bộ Giải Quyết Va Chạm Barrier & Tách `barsToTP1` | Mở |
| 2.9 | MAJ-M06-3 | Nạp `LoadAndMergeSignalsBinary()` Trước Chấm Xác Suất & Lưu `configHash` | Mở |
| 2.10 | MAJ-M07-3 | Sửa `barIndex = 0` Trong `UpdateMarketState` & Co Giãn Quanh Tâm `0.50` | Mở |
| 2.11 | MAJ-M07-4 | Sửa Thứ Nguyên Góc Tier 3, Chống Phóng Đại $N_{\text{eff}}$ & Đếm Trùng Timeout | Mở |
| 2.12 | CRIT-M08-1 | Sửa Chia IS/OOS Walk-Forward Trên `g_outcomes[]` (Khi `g_signalCount >= 625`) | Mở |
| 2.13 | MAJ-M08-2 | Sửa Bộ Sinh Ngẫu Nhiên & Kiểm Định Ý Nghĩa Thống Kê Trong `WalkForward.mqh` | Mở |
| 2.14 | MAJ-M08-3 | Bỏ Thưởng `+5` Khi Thiếu Mẫu OOS & Sửa Nền So Sánh Brier | Mở |
| 3.1 | MAJ-M02-1 | Tách `ComputeMarketRegime()` Khỏi `InpUseRegimeFilter` & Chuẩn Hóa Z-Score Góc 2-Bar | Mở |
| 3.2 | MAJ-M05-3 | Phân Biệt Bond Price vs Yield Cho `US10Y` & Ánh Xạ Đúng Hướng USD Cho `IntermarketAnalysis` | Mở |
| 3.3 | MAJ-M05-4 | Sửa Phạm Vi MACD, Cửa Sổ `barShift` Của ADX $R^2$/ER & Trạng Thái Calendar MT4 | Mở |
| 3.4 | MAJ-M03-1 | Đưa Cổng Chặn Phiên Case 6 Lên Trước Chuỗi Ưu Tiên | Mở |
| 3.5 | MAJ-M03-2 | Khôi Phục Nhánh Xác Nhận Trễ 2 Nến Cho Case 8 & Case 9 | Mở |
| 3.6 | MAJ-M03-3 | Xử Lý 8 Dead Inputs & `SignalEngine.mqh` | Mở |
| 3.7 | MAJ-M03-4 | Ổn Định Pha Cooldown & Tách Cảnh Báo `[FORMING]` Khỏi Buffer | Mở |
| 3.8 | MAJ-M10-4 | Tách `VirtualTradeTracker` Khỏi UI Click & Sửa Cận Vòng Lặp Zone | Mở |
| 4.1 | CRIT-M09-3 | Hợp Nhất Trích Xuất 25 Đặc Trưng Train–Serve & Chuẩn Hóa Tên Symbol | Mở |
| 4.2 | CRIT-M09-1 | Sửa Lỗi `feature_index = -1` Khi Xuất Cây & Bổ Sung Kiểm Định Tự Giải Mã | Mở |
| 4.3 | CRIT-M09-2 | Đồng Bộ `base_score` (Prior Logit) Trong Binary Format `XGB_BIN_VERSION = 2` | Mở |
| 4.4 | MAJ-M09-4 | Làm Sạch Ghép CSV, Purge Theo Thời Gian Thực & Chặn Xuất Model Yếu | Mở |
