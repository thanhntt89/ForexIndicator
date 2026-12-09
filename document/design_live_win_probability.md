# Thiết kế chỉ số `Live Win%` (`TP1 est.`) — Xác suất thắng động theo giá hiện tại $S_t$ và thời gian $t$

> **Trạng thái:** V3.1 (Pre-registered & đang kiểm định offline) — Đã hoàn tất 5 chốt kỹ thuật từ Review vòng 3 của Codex; chỉ mở khóa lên Dashboard sau khi báo cáo ngoài mẫu đạt tiêu chí.

---

## 1. Tổng quan & Phân tách khái niệm (Quant Design)

Hiện tại, QuantEdge hiển thị `Entry Conf` và xác suất `W / L` đã **khóa tại thời điểm nến tín hiệu đóng** (`t = 0`), kết hợp với phần suy giảm theo thời gian `Time Decay / Edge%`. Điều này chuẩn cho việc đánh giá tín hiệu và chống repaint, nhưng **chưa phản ánh xác suất thắng còn lại của lệnh đang mở** khi giá thị trường $S_t$ dịch chuyển về gần TP1 hoặc gần SL.

Trong chuẩn Quant, cần **tách bạch 3 đại lượng**, tuyệt đối không trộn `Live Win%` ngược lại vào `Entry Conf`:

| Chỉ số | Biến phụ thuộc | Trạng thái hiện tại | Mục đích & Hành vi |
|---|---|---|---|
| **Entry Conf & Entry Win%** | Dữ liệu tại $t = 0$ (Bất biến) | Đã có (`sig.forecast`) | Chấm chất lượng tín hiệu lúc phát sinh, đồng bộ 100% giữa Đường giá, Dashboard, EA và Brier/audit. Không thay đổi khi giá chạy sau đó. |
| **Time Decay (`Edge%`)** | Chỉ thời gian $t$ (số nến trôi qua) | Đã có (`ApplyTimeDecay`) | Đo độ bền của lợi thế RSI theo thời gian (`survivalRatio`, Weibull), chưa xét vị trí giá hiện tại $S_t$. |
| **Live Win% (`TP1 est.`)** | **Giá hiện tại $S_t$ + thời gian $t$** | **V3 Spec kiểm định offline (Indicator-only)** | Ước lượng thực nghiệm cho xác suất có điều kiện giá hiện tại $S_t$ chạm **TP1** trước SL khi tín hiệu còn mở: tăng khi giá tiến gần TP1, giảm khi giá lùi gần SL, và khóa bất biến ngay tại lần chạm biên đầu tiên hoặc khi hết hạn $H$. |

### Phân biệt 2 bối cảnh sử dụng & Mô tả chính xác EA Retry hiện tại

1. **Đang giữ lệnh (Position Management / Thoát lệnh thủ công):**
   - Giá đi **cùng chiều** tiến sát TP1 → khoảng tới TP1 ngắn lại, khoảng tới SL xa ra → **`TP1 est.` TĂNG** (củng cố quyết định giữ lệnh / trailing).
   - Giá đi **ngược chiều** về gần SL → **`TP1 est.` GIẢM** (cảnh báo rủi ro chạm SL tăng).
2. **Chưa vào lệnh (Late Entry / Retry trên EA — giữ nguyên, V1 không đụng tới EA):**
   - Trong code thực tế ([`QuantEdge_EA_Template.mq4`](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4)):
     - **Ở nến tín hiệu mới (`t = 0`):** G11 kiểm `g_sigBaseEV` (`baseEV`), G12 kiểm `fillRR` tại giá thị trường, G13 kiểm `P_0`, G3/G14 kiểm `survivalRatio`.
     - **Ở pha Retry (các tick/nến sau):** EA cập nhật `g_sigProbTP1 = min(P_0, P_decayed)` (cho G13) và `g_sigEV = min(g_sigBaseEV, evFillNow)` (cho G11, tính `evFillNow` bằng `pRetry` và `RR_fill` thực tế tại Bid/Ask hiện tại), G12 kiểm `fillRR`, còn G3/G14 đọc `survivalRatio` sống trên chart.
   - Khi giá chạy sát TP1, dù `TP1 est.` tăng nhưng **`RR_fill` giảm mạnh** khiến `evFillNow` giảm theo; **V1 chỉ làm thử nghiệm offline trước, và khi duyệt vận hành cũng chỉ hiển thị trên Dashboard của Indicator**, hoàn toàn không thay đổi bất kỳ gate hay logic vào lệnh nào của EA.

---

## 2. Công thức toán học V3 ($P_{\text{live}}(\text{TP1} \mid S_t, t)$)

Sử dụng công thức First-Passage Time ổn định số (`FirstPassageProb(mu, a, b)`) cùng đường cong phân rã `survivalRatio(t)` trong [`ProbabilityEngine.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L694-L775), **không thêm bất kỳ tham số tự do (`free parameter`) mới nào**.

### 2.1. Máy trạng thái, 1 trục thời gian duy nhất & Chống hồi tố `spreadNow`

1. **Chốt 1 trục thời gian duy nhất:** dùng chỉ số tiến **`barIdx`** (`0..rates_total-1`, khớp `SignalData.barIndex`), quy đổi sang series shift của MT4/MT5 theo đúng 1 công thức `shift = rates_total - 1 - barIdx`.
   - Gọi nến phát sinh tín hiệu là `sigIdx`. Cửa sổ hiệu lực gồm đúng $H$ nến sau nến tín hiệu: **`[sigIdx + 1 .. sigIdx + H]`** (với $H = \text{GetMaxForwardBarsForTimeframe()}$, ví dụ M15 là `60` nến).
   - Mọi biến động ở **`barIdx >= sigIdx + H + 1` đều bị bỏ qua**.
2. **Tách bạch nến đã đóng vs nến đang chạy (`bar 0`) & Quy tắc tại nến thứ $H$:**
   - **Nến đã đóng (`barIdx <= rates_total - 2`, chỉ có OHLC):** thiếu thứ tự tick nội nến nên áp dụng **SL-first** conservative tie-break nếu trong cùng 1 nến chạm cả SL lẫn TP1 (đồng nhất với `SimulateSignalOutcome` trong [`ProbabilityEngine.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L305-L335)).
   - **Nến đang chạy (`barIdx == rates_total - 1`, tức `shift == 0`):** theo dõi **tick thật theo đúng thứ tự thời gian đến** (`Bid` cho BUY, `Ask` cho SELL) — chạm biên nào trước thì khóa ngay kết quả đó mà không chờ đóng nến.
   - **Quy tắc tại nến thứ $H$ (`sigIdx + H`):** phải xử lý **toàn bộ tick của nến thứ $H$** trước khi hết hạn; chỉ khóa `LIVE_EXPIRED` khi nến thứ $H$ đã đóng (tức bắt đầu nến `sigIdx + H + 1`) mà suốt `[sigIdx + 1 .. sigIdx + H]` chưa chạm biên.
3. **Khóa bất biến & Ưu tiên nguồn tái dựng (`TICK` vs `OHLC_REBUILT`):**
   - 5 trạng thái loại trừ nhau: `LIVE_OPEN`, `LIVE_HIT_TP1` (`100%`), `LIVE_HIT_SL` (`0%`), `LIVE_EXPIRED` (hết đủ $H$ nến mà chưa chạm biên), và `RIGHT_CENSORED` (chuỗi dữ liệu kết thúc trước `sigIdx + H` và chưa chạm biên — tách riêng khỏi `TIMEOUT`).
   - Khi đã chuyển sang một trong các trạng thái kết thúc thì **khóa vĩnh viễn** theo bộ `(symbol, period, signalTime, direction, entryPrice, stopLoss, takeProfit1)` — kể cả giá quay về Entry hay Panel chuyển sang theo dõi TP2.
   - **Ưu tiên khi reload:** nếu đã có bản ghi `TICK` được lưu trước đó thì **bắt buộc giữ nguyên kết quả `TICK` sau reload**; chỉ dùng `OHLC_REBUILT` khi thiếu bằng chứng tick (chưa từng lưu `TICK`), và giữ nguyên thẻ nguồn khi thống kê.
4. **Quy ước Bid/Ask & Chống hồi tố `spreadNow` cho SELL:**
   - **BUY:** chạm SL khi `Low <= SL` (hoặc `Bid <= SL`); chạm TP1 khi `High >= TP1` (hoặc `Bid >= TP1`).
   - **SELL trên nến đang chạy (`shift == 0`):** dùng trực tiếp **`Ask` thực tế của tick hiện tại** (`Ask <= TP1` hoặc `Ask >= SL`); ca `Bid <= TP1 < Ask` vẫn tính là **`LIVE_OPEN` (chưa HIT TP1)**.
   - **SELL trên nến lịch sử đã đóng (khi thiếu Ask ticks):** **tuyệt đối không dùng `spreadNow` hồi tố**; chỉ dùng `sig.spreadAtSignal` (đơn vị giá, lưu sẵn trong `SignalData`) để tính `barAskL = Low + sig.spreadAtSignal`, `barAskH = High + sig.spreadAtSignal` và gắn nhãn `OHLC_EST`. Nếu `sig.spreadAtSignal <= 0` → trả về **`N/A`** kèm mã lỗi **`SPREAD_MISSING`** (không bịa phân loại).

### 2.2. Thang đơn vị `[0, 1]`, Kiểm tra hình học, Hàm ổn định số & Neo chuẩn

1. **Thang đơn vị & Kiểm tra hình học đầu vào:**
   - Mọi tính toán nội bộ chuẩn hóa về thang **`[0.0, 1.0]`** (`p0`, `pLive`); chỉ nhân `100.0` ở bước format hiển thị (`pLive * 100.0`).
   - Kiểm tra bất biến hình học **trước khi lấy `MathAbs`**:
     - BUY yêu cầu: `stopLoss < entryPrice && entryPrice < takeProfit1` (và `SL < curPrice < TP1` khi `LIVE_OPEN`).
     - SELL yêu cầu: `takeProfit1 < entryPrice && entryPrice < stopLoss` (và `TP1 < curPrice < SL` khi `LIVE_OPEN`).
     - Vi phạm hoặc `atrVal <= 0` → trả **`N/A`** (`INVALID_GEOMETRY`).
   - Đối chiếu tín hiệu khi lấy `p0 = sig.forecast.ProbTP1 / 100.0`: khớp đúng `(symbol, period, sig.signalTime, sig.isBuySignal)` và `sig.forecast.valid == true`; thiếu thì trả **`N/A`** (`FORECAST_MISSING`).
2. **Hàm First-Passage ổn định số cho mọi $(a, b)$ và cả hai dấu drift:**
   Đặt $a = |S_t - \text{SL}| / \text{ATR}$, $b = |\text{TP1} - S_t| / \text{ATR}$, tổng chiều dài $L = a + b$, phân số vị trí $\alpha = \dfrac{a}{a + b} \in (0, 1)$, và tham số tổng hợp **$x = 2\mu(a + b)$** (với $y = \alpha x = 2\mu a$, $z = (1 - \alpha) x = 2\mu b$):

   $$\text{FirstPassageProb}(\mu, a, b) = \begin{cases} \alpha + \dfrac{1}{2}\alpha(1-\alpha)\,x + \dfrac{1}{12}\alpha(1-\alpha)(1-2\alpha)\,x^2 & \text{nếu } |x| < 10^{-4} \\[10pt] \dfrac{1 - e^{-y}}{1 - e^{-x}} & \text{nếu } x \ge 10^{-4} \quad (\mu > 0,\text{ mọi số mũ } \le 0) \\[10pt] \dfrac{e^{-|z|} - e^{-|x|}}{1 - e^{-|x|}} & \text{nếu } x \le -10^{-4} \quad (\mu < 0,\text{ mọi số mũ } \le 0) \end{cases}$$

   - Khác với nhánh `abs(mu) < 0.001` của `CalculateGamblersRuin`, điều kiện **`|x| = |2*mu*(a+b)| < 1e-4`** kết hợp Taylor bậc 2 giữ **sai số cắt chuỗi Taylor $< 10^{-14}$** ngay cả khi `a = b = 10000, mu = ±0.00009` (`x = ±3.6`, rơi vào nhánh `exp` chính xác cho `85.8149%` / `14.1851%` thay vì `95%`); đồng thời mọi lũy thừa trong `MathExp(...)` đều âm nên không bao giờ overflow/NaN. Lưu ý: phép trừ `1 - exp(-|x|)` ở sát ngưỡng `x = 1e-4` trên IEEE-754 `double` có sai số hủy chữ số khoảng `4.05e-13` (rất nhỏ so với hiển thị), hoặc dùng `expm1` trong Python / helper MQL để giữ độ chính xác hai phía ngưỡng.
3. **Neo chuẩn tại Entry & tách bạch dung sai nghiệm vs dung sai xác suất:**
   - Tính $P_{\min} = \text{FirstPassageProb}(-5.0, a_0, b_0)$ và $P_{\max} = \text{FirstPassageProb}(+5.0, a_0, b_0)$.
   - Nếu $p_0 < P_{\min}$ hoặc $p_0 > P_{\max}$ → trả **`N/A (ANCHOR_UNREACHABLE)`**.
   - Chạy bisection trên $\mu \in [-5.0, +5.0]$ tối đa 40 vòng, dừng khi **dung sai nghiệm** $|\mu_{\text{hi}} - \mu_{\text{lo}}| < 10^{-7}$.
   - Kiểm tra hậu nghiệm theo **dung sai xác suất**: $|\text{FirstPassageProb}(\mu_0, a_0, b_0) - p_0| \le 0.005$ (`0.5` điểm phần trăm trên thang `0–100%`). Vượt dung sai → **`N/A (ANCHOR_UNREACHABLE)`**.
   - **Cache nghiệm $\mu_0$** khóa theo đủ bộ: `(symbol, period, signalTime, isBuySignal, entryPrice, stopLoss, takeProfit1, atrValue, p0)`.

### 2.3. Phân rã drift, Sàn `5%` của `survivalRatio(t)` & Phiên bản đối chứng

Trong `ApplyTimeDecay()` ([`ProbabilityEngine.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Engine/ProbabilityEngine.mqh#L739-L760)), cả `S_tp` và `S_sl` đều có **sàn `0.05`** nên $\text{survivalRatio}(t) \in [0.05, 1.0]$ (cạn nhất vẫn còn **5%**, không về `0`).

Để đánh giá xem quy tắc chống tăng ảo cho kèo bất lợi ($\mu_0 \le 0$) khi đứng yên có thực sự cải thiện dự báo ngoài mẫu hay không, V3 đưa ra **2 biến thể đối chứng** cho giai đoạn kiểm định offline:
- **Biến thể (B) — Asymmetric decay:** $\mu_{\text{live}}(t) = (\mu_0 > 0) \;?\; \mu_0 \cdot \text{survivalRatio}(t) : \mu_0$.
- **Biến thể (C) — Constant drift:** $\mu_{\text{live}}(t) = \mu_0$ (không suy giảm drift theo thời gian).

### 2.4. Bản chất ước lượng thực nghiệm & Xử lý Timeout trong mẫu số

- **Làm rõ giới hạn mô hình:** `FirstPassageProb(mu_live, a, b)` **không nhận biến thời gian còn lại $H - t$** làm đầu vào, nên V3 định nghĩa rõ công thức này là một **ước lượng thực nghiệm (empirical estimator)** cho xác suất có điều kiện $P(\text{TP1 trước SL} \mid \text{chạm 1 trong 2 biên trong } [t+1, H])$, **không** tuyên bố là nghiệm giải tích của bài toán biên hữu hạn $H - t$. (Khi kiểm định từng lát cắt sát $H$ ở Mục 5, nếu sai số lệch lớn so với thực tế thì V2/next-gen sẽ thay bằng finite-horizon lattice / cả 2 xác suất chạm trước hạn.)
- **Nguồn gốc thực tế của $p_0$:** trong `ProbabilityEngine.mqh`, `histTP1 = rTP1 / (rTP1 + rSL)` (loại timeout khỏi mẫu số) chỉ là **một thành phần**; $p_0$ là đầu ra tổng hợp của nhánh lý thuyết Gambler's Ruin, Bayesian combine với `histTP1`, XGBoost (khi bật), 1-bar confirmation, session quality và Brier shrink.
- **Tái tính `survivalRatio(t)` nhân quả cho Biến thể (B):** quan sát tại cuối nến `sigIdx + t`, dùng công thức Weibull của `ApplyTimeDecay(t)` (`k_tp, k_sl` theo TF, sàn `0.05`) từ `(avgBarsToTP1, avgBarsToSL)` tính **thuần túy từ các tín hiệu đã resolved trước `sigIdx`** (`prior_sigIdx + prior_btr <= sigIdx`, fallback `ATR^2` khi chưa đủ mẫu).
- **Nhãn kiểm định tại tuổi nến $t$:** quan sát lấy ở cuối nến `sigIdx + t` khi còn `LIVE_OPEN`; cửa sổ nhãn còn lại là **`[sigIdx + t + 1 .. sigIdx + H]`** (`1` nếu `LIVE_HIT_TP1`, `0` nếu `LIVE_HIT_SL`). Tách riêng ca `RIGHT_CENSORED` (dữ liệu kết thúc trước `sigIdx + H`) khỏi `TIMEOUT` (`LIVE_EXPIRED`): `timeout_rate` tính trên toàn bộ ca `LIVE_OPEN` tại `sigIdx + t` có đủ $H$ nến, rồi lọc các ca resolved (`1`/`0`) khi chấm Brier có điều kiện; ca thiếu `forecast`/`spread` báo tỷ lệ `N/A` riêng.

---

## 3. Bảng ví dụ số minh họa (V3)

Ví dụ minh họa kèo **BUY XAUUSD**: `EN = 3780`, `SL = 3770` ($d_{\text{SL},0} = 10$), `TP1 = 3790` ($d_{\text{TP},0} = 10$), `ATR = 10` ($a_0 = 1, b_0 = 1$), $H = 60$ nến (đúng mặc định `GetMaxForwardBarsForTimeframe()` cho M15 trong [`MathUtils.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/MathUtils.mqh#L127)):

| Kịch bản | $p_0$ gốc | Giá $S_t$ (`Bid`) | `Edge%` (`survivalRatio`) | Trạng thái | `TP1 est.` | Kiểm tra & Ghi chú |
|---|---|---|---|---|---|---|
| **1. Vừa vào lệnh ($t=0$)** | `0.55` (`55.0%`) | `3780` | `100%` | `LIVE_OPEN` | **`55.0%`** | `55.0000%` ($\mu_0 \approx +0.100334$). |
| **2. Chạy đúng hướng** | `0.55` (`55.0%`) | `3787` | `90%` | `LIVE_OPEN` | **`87.2%`** | `87.2028%` (`plDist > 0` và `pLive > p0` → **xanh**). |
| **3. Chạy ngược hướng** | `0.55` (`55.0%`) | `3773` | `90%` | `LIVE_OPEN` | **`17.4%`** | `17.3963%` (`pLive < p0` → **cam/đỏ**). |
| **4. Đi ngang quá lâu** | `0.55` (`55.0%`) | `3780` | `20%` | `LIVE_OPEN` | **`51.0%`** | `51.0032%` ($\mu_{\text{live}}$ suy giảm → **cam**, không tô xanh). |
| **5. Kèo bất lợi đứng yên (nhánh B)** | `0.42` (`42.0%`) | `3780` | `20%` | `LIVE_OPEN` | **`42.0%`** | $\mu_0 < 0$ giữ nguyên → không tăng ảo lên `48.4%`. |
| **6. Đã chạm TP1 rồi quay về** | `0.55` (`55.0%`) | `3791` → `3781` | `—` | `LIVE_HIT_TP1` | **`HIT 100%`** | Khóa vĩnh viễn ở lần chạm đầu, gắn nguồn `TICK`/`OHLC_REBUILT`. |
| **7. Quá hạn $H=60$ nến** | `0.55` (`55.0%`) | `3782` (`barIdx=sig+61`) | `5%` | `LIVE_EXPIRED` | **`EXPIRED`** | Sau khi xử lý hết mọi tick của nến `sig+60`. |

---

## 4. Phạm vi tích hợp đề xuất & Quy tắc hiển thị (Chờ duyệt sau kiểm định)

- **[`Normalize.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Analysis/Normalize.mqh):**
  - `FirstPassageProb(double mu, double a, double b)` (3 nhánh theo `x = 2*mu*(a+b)`, ổn định số với mọi `a, b > 0`).
  - `SolveDriftForProb(double p0, double a0, double b0, double &outMu, string &failReason)` (thang `[0, 1]`, kiểm tra `[P_min, P_max]`, dung sai nghiệm `1e-7`, dung sai xác suất `0.005`, cache đủ 9 khóa).
  - `EvaluateLiveWinTP1(...)` (máy trạng thái 4 trạng thái, 1 trục `barIdx`, tách closed `OHLC` vs forming `bar 0`, SELL lịch sử chỉ dùng `sig.spreadAtSignal`).
- **[`PanelDrawing.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Display/PanelDrawing.mqh):**
  - Cố định **TP1**; hiển thị **`TP1 est.: XX.X%`** (hoặc `TP1: HIT`, `SL: HIT`, `TP1 est.: EXPIRED / N/A`) cạnh **`Entry W`**.
  - **Quy tắc màu không chồng lấn (`if / else if / else`, thang `[0, 1]`):**
    1. `if (plDist < 0.0)` → **đỏ/cam** (đang lỗ ưu tiên cảnh báo).
    2. `else if (MathAbs(pLive - p0) <= 0.005)` → **trung tính (vàng/trắng)**.
    3. `else if (pLive > p0)` → **xanh**.
    4. `else` → **đỏ/cam** (`pLive < p0 - 0.005`).
- **Ràng buộc giữ nguyên:** Không thêm `input` mới vào [`Config.mqh`](file:///d:/Thanh/Forex/RSI_Advanced/Include/QuantEdge/Core/Config.mqh); không đụng EA, GV bridge hay `sig.forecast`.

---

## 5. Kế hoạch kiểm định offline pre-registered (Điều kiện mở khóa Dashboard)

Chốt toàn bộ tiêu chí **trước khi nhìn dữ liệu test** (chạy bằng script replay độc lập trên lịch sử nến & `QuantEdge_SIG_*.bin` / CSV):

1. **Lát cắt đánh giá, Tách tập & Luật chọn mô hình trước khi mở Test:**
   - **Tập Validation (Dev):** năm **2024** (`bars_XAUUSD_M15_20240201.csv`). Dùng để chọn duy nhất **1 mô hình thắng $W \in \{\text{(B) Asymmetric decay}, \text{(C) Constant drift}\}$** có trung bình $\Delta\text{BS}_t = \text{BS}_{\text{model}, t} - \text{BS}_{\text{base}, t}$ thấp nhất trên các lát cắt chính `t ∈ {1, 3, 5}` (so với **(A) Baseline** $p_{\text{base}} = \dfrac{d_{\text{SL}}}{d_{\text{SL}} + d_{\text{TP}}}$).
   - **Tập Out-of-Sample Test:** năm **2025** (`bars_XAUUSD_M15_20250101.csv`). Chỉ mang đúng 1 mô hình thắng $W$ đối chiếu với **(A)** **đúng 1 lần** trên Test (cấm chọn lại $W$ sau khi xem Test).
   - **Lát cắt tuổi nến:** đánh giá trên toàn bộ ca `LIVE_OPEN` tại cuối nến `sigIdx + t` với **`t ∈ {1, 3, 5, ⌊H/2⌋, H - 2}`** (`M15: H = 60 ⇒ t ∈ {1, 3, 5, 30, 58}`).
   - **Ngưỡng mẫu tối thiểu & Quy tắc Pass/Fail:**
     - Mỗi lát cắt yêu cầu `N_signals >= 30` ca resolved có đủ nhãn (`< 30` → `INSUFFICIENT_N`).
     - Chênh lệch Brier ghép cặp $\Delta\text{BS}_t = \text{BS}_{W, t} - \text{BS}_{A, t}$ dùng **95% signal-clustered bootstrap CI** (`B = 2000`, resampling theo tín hiệu độc lập).
     - **Tiêu chí đạt chuẩn để duyệt lên Dashboard:** (i) Trung bình $\Delta\text{BS}_t$ trên 3 lát cắt chính `t ∈ {1, 3, 5}` **`<= 0.0`**; (ii) Không lát cắt chính nào tệ hơn Baseline quá **`+0.005`**; (iii) Lát cắt sát hạn `t = H - 2` không tệ hơn Baseline quá **`+0.010`**.
2. **Chống rò rỉ dữ liệu:**
   - Tách theo thời gian đóng của nhãn (2024 vs 2025 hoàn toàn rời nhau; nếu cắt trong cùng tệp thì loại bỏ mọi tín hiệu train có `[sigIdx + 1 .. sigIdx + H]` chạm mốc Test); giữ toàn bộ quan sát `t` của cùng 1 tín hiệu trong cùng tập.
3. **Chỉ số báo cáo bắt buộc:**
   - $\text{BS}_A$, $\text{BS}_W$, $\Delta\text{BS}_t$ kèm 95% bootstrap CI và số tín hiệu độc lập `N_signals` ở từng `t`.
   - **`timeout_rate`** (tính trên tập đủ $H$ nến), **`right_censored_count`**, và **`N/A rate`** theo từng mã lỗi (`ANCHOR_UNREACHABLE`, `SPREAD_MISSING`, `FORECAST_MISSING`, `INVALID_GEOMETRY`).
   - Calibration buckets `[0-20%, 20-40%, 40-60%, 60-80%, 80-100%]`: hit-rate TP1 thực tế vs dự báo trung bình và số mẫu.
4. **Unit test biên bắt buộc (pass 100% trước khi replay & trước khi gộp):**
   - `p0 = 0.70, a = b = 1` → hội tụ `mu ≈ 0.423649`; `p0 = 0.99999` → vượt `P_max` → `N/A (ANCHOR_UNREACHABLE)`.
   - `a = b = 10000, mu = +0.00009` và `mu = -0.00009` → **`85.8149%`** và **`14.1851%`**; kiểm tra liên tục hai phía ngưỡng `|x| = 1e-4`.
   - `SELL` với `Bid <= TP1 < Ask` → giữ `LIVE_OPEN` (chưa HIT TP1); `SELL` thiếu `sig.spreadAtSignal` lịch sử → `N/A (SPREAD_MISSING)`.
   - Nến `sigIdx + H`: tick cuối chạm TP1 → `LIVE_HIT_TP1`; tick đầu nến `sigIdx + H + 1` chạm TP1 → `LIVE_EXPIRED`.
   - Tách 2 test reload: (a) Đã có `TICK (LIVE_HIT_TP1)` lưu trước khi reload → sau reload **giữ nguyên `TICK (LIVE_HIT_TP1)`** kể cả khi OHLC chứa cả SL; (b) Chưa có bản ghi `TICK` → reload rơi về `OHLC_REBUILT (LIVE_HIT_SL)` theo quy tắc SL-first.
   - Kiểm tra ưu tiên màu không chồng lấn: `(p0=0.55, pLive=0.552, plDist>0)` → trung tính; `(p0=0.55, pLive=0.548, plDist>0)` → trung tính; `(p0=0.55, pLive=0.56, plDist<0)` → đỏ/cam; `(p0=0.55, pLive=0.56, plDist>0)` → xanh.

---

## 6. Lịch sử phản biện & Phản hồi thiết kế

### 2026-12-09 — Phản biện thiết kế V1 (Codex)

**Kết luận: Chưa duyệt triển khai.** Đồng ý thử nghiệm chỉ số trên Dashboard. Hai điểm phải giải quyết trước khi viết code là khả năng neo về xác suất gốc và thời điểm kết thúc dự báo.

| Mức | Phát hiện | Yêu cầu sửa |
|---|---|---|
| P0 | Với `dSL = dTP = ATR`, miền `edge ∈ [0.35, 0.65]` chỉ cho xác suất từ 35.43% đến 64.57%. Forecast 70% vô nghiệm. Hàm còn có đoạn phẳng khi `abs(mu) < 0.001`. | Kiểm tra miền xác suất trước khi giải và sai số xác suất sau khi giải. Nếu vượt dung sai, hiển thị `N/A` và ghi lý do `ANCHOR_UNREACHABLE`. |
| P0 | Giá có thể chạm TP1 rồi quay về Entry. Tính lại theo giá mới sẽ mở lại một dự báo đã kết thúc. | Theo dõi TP1 và SL gốc của tín hiệu. Khóa kết quả đầu tiên ở `HIT TP1`, `HIT SL` hoặc `EXPIRED`. Quy định cách xử lý nến lịch sử chạm cả hai biên khi thiếu thứ tự tick. |
| P1 | Công thức ước tính khả năng cuối cùng chạm TP trước SL với drift cố định tại thời điểm tính. Dữ liệu lịch sử có giới hạn `maxBarsForward` và có timeout. | Định nghĩa thời hạn, cách tính timeout trong mẫu số của forecast gốc và nhãn dùng để kiểm định dự báo live. |
| P1 | `ApplyTimeDecay` đặt sàn 0.05 cho cả hai thành phần của `survivalRatio`. Khi giá đứng yên và xác suất gốc thấp hơn mốc theo khoảng cách, decay có thể làm xác suất tăng. | Sửa mô tả về sàn 5%, kiểm thử cả hai chiều và tránh dùng màu xanh chỉ vì xác suất tăng theo thời gian. |
| P1 | Mục 1 mô tả EA dùng `EV_fill`. Trong code, G11 đọc EV của tín hiệu, G12 tính R:R ở giá khớp dự kiến và G13 đọc xác suất TP1 của tín hiệu. | Sửa mô tả retry. V1 chỉ hiển thị ước tính live trên indicator. |

**Đề xuất cho ba câu hỏi ở mục 5**

1. Cố định TP1 cho V1. Sau lần chạm đầu tiên, hiển thị kết quả kể cả khi panel chuyển sang theo dõi TP2.
2. Đặt `TP1 est.` cạnh `Entry W` trên Dashboard. Khi lấy forecast gốc, đối chiếu symbol, timeframe, nến tín hiệu và hướng. Nếu thiếu forecast đúng tín hiệu, hiển thị `N/A`.
3. Dùng Bid cho BUY và Ask cho SELL. Kiểm thử SELL khi Bid đã xuyên TP1 nhưng Ask vẫn cao hơn TP1.

**Kiểm định trước khi duyệt V1.** So sánh với mốc `dSL / (dSL + dTP)` trên cùng tập tín hiệu còn mở ở nến 1, 3 và 5. Chia tập theo thời gian, giữ các quan sát của một tín hiệu trong cùng tập. Báo Brier score, tỷ lệ chạm TP1 thực tế và số tín hiệu trong từng nhóm xác suất. Đây là tiêu chí đề xuất, chưa có kết quả kiểm định.

---

### 2026-12-09 — Phản hồi & chốt V2

- **Thống nhất toàn bộ 5 phát hiện & 3 đề xuất của Codex:** đã bổ sung vào V2 máy trạng thái khóa lần chạm đầu (`LIVE_OPEN / HIT_TP1 / HIT_SL / EXPIRED`), quy ước nến 2 biên ưu tiên SL, dùng Bid/Ask đúng chiều, quy tắc màu, kiểm tra đối chiếu tín hiệu, và kế hoạch kiểm định Brier theo `t = 1, 3, 5`.
- **Phản biện / cải tiến kỹ thuật 1 (về P0 #1 — miền giải `edge ∈ [0.35, 0.65]`):** Không dùng `edge ∈ [0.35, 0.65]` rồi bỏ `N/A` mọi kèo >64.57%; thay bằng giải trực tiếp trên **$\mu \in [-5.0, +5.0]$** với hàm `FirstPassageProb(mu, a, b)` trơn ở $|\mu| < 10^{-4}$, vẫn giữ guard miền `[P_min, P_max]`, kiểm tra sai số hậu nghiệm `0.5%`, và trả `N/A (ANCHOR_UNREACHABLE)` nếu thực sự vô nghiệm.
- **Phản biện kỹ thuật 2 (về P1 #5 — cơ chế `EV_fill` của EA):** Xác nhận mô tả V1 trước đó viết thiếu rõ, nhưng cũng đính chính rằng trong code retry của EA ([`QuantEdge_EA_Template.mq4`](file:///d:/Thanh/Forex/RSI_Advanced/Experts/QuantEdge_EA_Template.mq4#L3392-L3409)) **G11 thực sự có tính `evFillNow` ở pha retry** (`g_sigEV = MathMin(baseEV, evFillNow)`); đã sửa Mục 1 phản ánh đúng từng dòng code của cả nến gốc (`t=0`) và pha retry, đồng thời khẳng định V1 chỉ làm trên Indicator.

### 2026-12-09 — Review vòng 2 của Codex, đối chiếu V2

**Kết luận.** Duyệt làm thử nghiệm offline. Chưa duyệt đưa phần trăm lên Dashboard vận hành. V2 đã xử lý trường hợp neo 70%, chốt TP1 gốc và phía giá Bid/Ask, mô tả đúng sàn decay 5% và bổ sung kế hoạch Brier theo tuổi tín hiệu. Ý kiến vòng 1 về G11 cần đính chính theo mã EA hiện tại: nhánh retry có tính `evFillNow` khi đủ dữ liệu rồi giới hạn bằng `MathMin(baseEV, evFillNow)`.

| Ưu tiên | Vị trí V2 | Phát hiện và tiêu chí đóng |
|---|---|---|
| P0 | §2.4, §5 | `FirstPassageProb(mu,a,b)` cho xác suất chạm biên với thời hạn vô hạn và drift giữ cố định. Công thức không nhận thời gian còn lại `H-t`. Dừng hiển thị ở H và bỏ timeout khỏi Brier chỉ định nghĩa tập chấm điểm. Ví dụ khi drift bằng 0, giá sát TP và chỉ còn một nến, trong số ca kịp chạm biên thì biên gần có thể chiếm tỷ lệ cao hơn hẳn mốc khoảng cách. V1 có thể giữ công thức như một **ước lượng thực nghiệm** cho mục tiêu conditional và kiểm định theo thời gian còn lại, gồm cả sát H. Nếu muốn tuyên bố chính công thức cho xác suất hữu hạn, cần mô hình cho cả hai xác suất chạm trước hạn. Trong code, `histTP1` là một thành phần; forecast còn có nhánh lý thuyết, phối hợp lịch sử hoặc XGB. |
| P0 | §2.1 | Chốt một trục thời gian. Engine dùng chỉ số tiến `j = signalBar + 1` rồi đổi sang MT4 shift; nếu đầu vào đã là shift k thì nến kế tiếp là `k-1`. Tách nến đã đóng khỏi bar 0 đang chạy. Theo dõi tick thật theo thứ tự; với OHLC thiếu tick áp dụng SL-first. Xử lý mọi tick của nến thứ H trước khi khóa EXPIRED, bỏ mọi chạm từ H+1. Thêm test TP ở tick cuối H, TP ở H+1, và TP trước SL trong cùng nến rồi reload. Nếu phải tái dựng từ OHLC, lưu kết quả đã khóa hoặc ghi rõ nguồn tái dựng. |
| P1 | §2.1, §4 | `spreadNow` dùng hồi tố có thể làm cùng lịch sử SELL ra hai kết quả sau reload. Ưu tiên Ask ticks lịch sử; khi chỉ có OHLC, dùng spread đã lưu với đơn vị giá rõ ràng, gắn nhãn ước tính. Nếu thiếu dữ liệu để phân loại đáng tin cậy, ghi nhận ca thiếu. Tách tick hiện tại khỏi Ask High/Low xấp xỉ. |
| P1 | §2.2, §4 | Chuẩn hóa đơn vị: so `liveWinPct` với `100*P0`. Ví dụ Entry 55%, live 54%, P/L dương phải ra màu suy giảm; so 54 với 0.55 sẽ tô xanh. Kiểm tra BUY có SL < Entry < TP1 và SELL có TP1 < Entry < SL trước khi lấy trị tuyệt đối. Khóa cache theo tín hiệu và đầu vào neo, gồm ATR, P0 và các mức giá. |
| P1 | §2.2, §3 | Nhánh Taylor phụ thuộc độ lớn của `2*mu*(a+b)`. Chỉ kiểm `abs(mu)` chưa đủ: với a=b=10000, mu=0.00009, Taylor cho 95%, công thức gốc khoảng 85.8%. Dùng biểu thức ổn định số hoặc quy định miền hình học được hỗ trợ và kiểm thử hai dấu drift. Phân biệt dung sai nghiệm mu với sai số xác suất; 0.005 trên thang 0–1 là 0.5 điểm phần trăm. Ví dụ 2/3 làm tròn một chữ số đúng là **87.2% / 17.4%**. |
| P1 | §5 | Chốt tiêu chí trước khi nhìn tập test. Gợi ý dùng chênh lệch Brier ghép cặp với baseline trên cùng quan sát; báo kết quả từng mốc, số tín hiệu độc lập, tỷ lệ timeout và N/A. Loại tín hiệu train có cửa sổ nhãn vượt sang test. So thêm decay bất đối xứng với phiên bản giữ nguyên drift để biết quy tắc này có cải thiện dự báo. |

**Đã kiểm tra trong vòng này.** Với a=b=1 và drift trong [-5,5], miền xác suất là 0.00454%–99.99546%; neo 70% có nghiệm mu ≈ 0.423649. Bốn dòng đầu của ví dụ tính lại lần lượt là 55.0000%, 87.2028%, 17.3963%, 51.0032%. Trong code hiện tại, H mặc định của M15 là 60 nến; nếu giữ ví dụ H=48 thì ghi rõ là giả định minh họa. Chưa chạy kiểm định ngoài mẫu.

**Mốc duyệt tiếp theo.** Có thể bắt đầu bằng replay offline khi đã chốt nhãn và thứ tự sự kiện ở H. Duyệt Dashboard sau khi test biên, đơn vị, tái lập sau reload và báo cáo ngoài mẫu đáp ứng tiêu chí đã thống nhất.

---

### 2026-12-09 — Phản hồi vòng 2 & chốt V3

- **Không có điểm phản biện ngược lại vòng 2:** toàn bộ 6 phát hiện của Codex (2 P0 + 4 P1) đều chính xác 100%, đã sửa triệt để trong V3:
  1. **§2.4:** Định nghĩa rõ `FirstPassageProb(mu_live, a, b)` là **ước lượng thực nghiệm** cho mục tiêu conditional (không nhận $H - t$ làm đầu vào), mô tả đầy đủ cấu trúc tổng hợp của $p_0$ (không chỉ `histTP1`).
  2. **§2.1:** Chốt 1 trục thời gian `barIdx`, tách nến đóng vs tick đang chạy (`bar 0`), xử lý đủ mọi tick của nến thứ $H$ trước khi `LIVE_EXPIRED`, gắn thẻ `TICK` / `OHLC_REBUILT`, và cấm `spreadNow` hồi tố cho lịch sử SELL (chỉ dùng `sig.spreadAtSignal`, thiếu → `N/A SPREAD_MISSING`).
  3. **§2.2:** Thống nhất thang `[0, 1]`, kiểm tra hình học trước `MathAbs`, chuyển công thức 3 nhánh theo **`|2*mu*(a+b)| < 1e-4`** (Taylor bậc 2 + 2 nhánh `exp` toàn số mũ âm chống overflow), tách dung sai nghiệm (`1e-7`) khỏi dung sai xác suất (`0.005`), khóa cache theo đủ 9 khóa.
  4. **§3:** Chỉnh ví dụ dùng $H = 60$ (đúng M15 trong `MathUtils.mqh`) và sửa số làm tròn chính xác **`87.2%`** / **`17.4%`**.
  5. **§5:** Pre-register kế hoạch kiểm định ngoài mẫu gồm cả lát cắt sát $H$, paired Brier vs baseline, purge train/test, A/B so sánh Asymmetric decay (B) vs Constant drift (C), và bộ unit test biên trước khi mở Dashboard.

### 2026-12-09 — Review vòng 3 của Codex, đối chiếu V3

**Duyệt thiết kế để viết và chạy replay offline.** Các sửa đổi về mục tiêu có điều kiện, trục barIdx, xử lý tick cuối H, spread SELL lịch sử, thang xác suất, khóa cache và bảng ví dụ đã giải quyết phần chính của vòng 2. Chưa có kết quả ngoài mẫu để duyệt Dashboard.

| Thời điểm cần chốt | Vị trí | Nhận xét và cách kiểm tra |
|---|---|---|
| Trước khi mở tập test | §5.1–5.3 | Đã liệt kê chỉ số nhưng thiếu quy tắc ra quyết định nếu B thắng A, thua C hoặc thua ở H−2. Chọn mô hình trên tập phát triển; ghi trước chỉ số chính, mức suy giảm chấp nhận ở lát sát H, cách tính khoảng tin cậy và xử lý thiếu mẫu. Ví dụ có thể chọn B/C trên validation rồi so mô hình đã chọn với A đúng một lần trên test. |
| Khi dựng tập replay | §2.4, §5.1 | Nếu t là tuổi nến, quan sát ở cuối nến sigIdx+t. Cửa sổ nhãn đúng là [sigIdx+t+1, sigIdx+H]. Lấy tất cả tín hiệu còn OPEN ở thời điểm quan sát để tính tỷ lệ timeout; chỉ lọc các ca sau đó chạm biên khi chấm Brier. Tách trường hợp lịch sử kết thúc trước H và chưa chạm biên khỏi timeout. Báo mẫu thiếu forecast/spread riêng. Với nhánh B, quy định nguồn survivalRatio từng tuổi nến, dùng bản ghi đúng lúc hoặc tái tính từ dữ liệu đã biết tại thời điểm đó; EntryForecast chỉ chứa một giá trị ProbSurvivalRatio cho mỗi snapshot. |
| Trước khi hiển thị kết quả sau reload | §2.1, §5.4 | Test dòng 142 cho phép TP theo tick trở thành SL khi dựng lại. Nhãn nguồn chỉ giải thích sự khác nhau. Khi đã có kết quả TICK được lưu, ưu tiên nó sau reload. Chỉ dùng OHLC_REBUILT khi thiếu bằng chứng tick. Test hai nhánh riêng và giữ nguồn nhãn khi thống kê. |
| Khi viết test hiển thị | §4 | Đơn vị đã đúng nhưng quy tắc màu còn giao nhau. Với p0=0.550, pLive=0.552 và P/L dương, cả xanh và trung tính đều đúng. Với pLive=0.548 thì cả đỏ và trung tính đều đúng. Chốt thứ tự ưu tiên, chẳng hạn P/L âm → đỏ; sau đó xét vùng trung tính ±0.005; cuối cùng xét chiều thay đổi. |
| Khi viết test số học | §2.2 | Hai ca stress a=b=10000, mu=±0.00009 cho 85.8149% và 14.1851%. Ở đúng x=0.0001, alpha=0.5, phép trừ trực tiếp ở nhánh exp trên double có sai số tuyệt đối khoảng 4.05e−13 so với phép tính 65 chữ số. Con số này rất nhỏ so với dung sai hiển thị. Giới hạn tuyên bố <1e−14 vào sai số cắt chuỗi Taylor, hoặc dùng dạng expm1 ổn định và kiểm tra riêng hai phía ngưỡng. |

**Phạm vi xác minh.** Đã đọc V3 và kiểm tra số học độc lập. Kết luận trên áp dụng cho đặc tả. Chưa chạy replay ngoài mẫu hay xác minh kết quả sau reload trên MT4.

---

### 2026-12-09 — Chốt V3.1 (Pre-registered) & Kiểm định offline

- Đã gộp toàn bộ 5 điểm chốt vòng 3 của Codex vào V3.1 (luật chọn `W ∈ {B, C}` trên Validation 2024 trước khi test 1 lần duy nhất trên OOS 2025, ký hiệu cửa sổ nhãn `[sigIdx + t + 1 .. sigIdx + H]`, tách `RIGHT_CENSORED`, `TICK` ưu tiên `OHLC_REBUILT` khi reload, thứ tự màu `if / else if / else`, và độ chính xác hai phía ngưỡng `|x| = 1e-4` với `expm1`).
- Triển khai script kiểm định độc lập [`tools/replay_live_win.py`](file:///d:/Thanh/Forex/RSI_Advanced/tools/replay_live_win.py) và xuất báo cáo tại [`Quant Report/Live_Win_Offline_Replay_2026-12-09.md`](file:///d:/Thanh/Forex/RSI_Advanced/Quant%20Report/Live_Win_Offline_Replay_2026-12-09.md).

### 2026-12-09 — Review code replay V3.1 (Codex)

**Quyết định:** cần sửa replay trước khi dùng kết quả để duyệt Dashboard. Đã chạy 8/8 unit test có sẵn, đối chiếu exporter MT4, đọc hai CSV và tái hiện riêng lỗi mẫu số. Các số Brier dưới đây thuộc báo cáo đã lưu.

| Mức | Vị trí trong tools/replay_live_win.py | Phát hiện và tiêu chí đóng |
|---|---|---|
| Critical đối với kiểm định | L559–565 | BUY dùng BID của tick đầu nến sau để dự báo tại cuối nến t. ResearchLogBar ghi OHLC shift 1 cùng Bid/Ask của tick mới (Experts/QuantEdge_EA_Template.mq4, L545–552). Trong CSV 2025, tại t=1 có 1.468 ca BUY còn mở có BID khác CLOSE. Dùng CLOSE cho BUY, kiểm tra gap bằng test mà chỉ tick nến kế tiếp thay đổi, rồi tính lại kết quả với quy tắc đã khóa. |
| Major | L462, L555–584, L649 | Lọc hình học/forecast trước khi đếm timeout và kiểm duyệt phải; tín hiệu thiếu mức giá còn bị loại ngay khi đọc CSV. Ca thử một BUY mở đủ 60 nến, không chạm biên, thiếu p0 cho OPEN=1 nhưng timeout=0 và tỷ lệ NaN. Tách khả năng xác định outcome khỏi khả năng chấm xác suất; ca có nhãn timeout và thiếu forecast cần được đếm ở cả hai thống kê thích hợp. |
| Major | L835–837, L701–704 | CLI nhận hai CSV tùy chọn nhưng không kiểm tra thời gian, trùng tập hoặc thứ tự bar; report luôn dùng hai tên mặc định. Có thể đưa cùng CSV vào cả hai đối số và được báo là validation 2024/test 2025. Hai file mặc định đã kiểm tra có thời gian rời nhau. Kiểm tra đầu vào thực tế và ghi khoảng ngày/nguồn thật. |
| Major | L794–800 | Bảng calibration ghép các bucket của W và A được tạo độc lập. N và tỷ lệ TP thực tế thuộc W, trung bình A có thể thuộc các tín hiệu khác. Để so cùng nhóm, chia bucket một lần theo W rồi tính trung bình cả hai xác suất trên đúng các ID trong nhóm; nếu muốn đo calibration riêng của A thì xuất bảng riêng đầy đủ. |
| Major | L718–722 | Khi không có ca resolved đủ dữ liệu ở ba lát chính của validation, phép chia cho số lát hợp lệ bằng 0 làm hỏng báo cáo. Nếu chỉ thiếu một lát, mô hình vẫn được chọn bằng số lát còn lại. Trả INSUFFICIENT_N trước khi chọn W khi chưa đánh giá được đủ ba lát đã đăng ký. |

Test reload hiện truyền sẵn tuple TICK vào hàm, trong khi evaluate_dataset gọi hàm chỉ với OHLC. Test đạt xác nhận ưu tiên tuple; việc lưu và khôi phục kết quả qua reload MT4 vẫn cần kiểm tra tích hợp trước khi phát hành. Báo cáo hiện có ghi FAIL, mean ΔBS chính +0.000275 và N=15 tại t=58 so với mức yêu cầu 30. Bản sửa chạy lại 2025 là kiểm tra lại trên tập đã xem.


---

### 2026-12-09 — Phản hồi & Fix review code replay V3.1

**Phản biện:** **Không có điểm nào cần phản biện** — cả 5 phát hiện (1 Critical + 4 Major) và 2 lưu ý về phạm vi xác minh (test reload MT4 thực tế & tập 2025 đã xem trước đó) của Codex đều hoàn toàn chính xác.

**Các thay đổi đã triển khai trong [`tools/replay_live_win.py`](file:///d:/Thanh/Forex/RSI_Advanced/tools/replay_live_win.py):**

| Hạng mục | Sửa lỗi đã làm | Unit test hồi quy mới |
|---|---|---|
| Critical (L559–565) — Rò rỉ `BID` look-ahead trên BUY | Đổi giá hiện tại cho BUY từ `bar_obs.bid` (thuộc tick mở nến sau trong `ResearchLogBar`) sang `bar_obs.close`, đồng nhất nhân quả với nhánh SELL (`bar_obs.close + spread_at_signal`). | `buy_uses_close_not_next_bar_bid` |
| Major (L462, L555–584, L649) — Thứ tự lọc mẫu số & thiếu mức giá | Không loại im lặng tín hiệu thiếu `ENTRY/SL/TP1` khi đọc CSV (theo dõi qua `PRICE_MISSING`). Tách đếm trạng thái outcome (`LIVE_OPEN` / `n_timeout` / `RIGHT_CENSORED`) thực hiện **trước** kiểm tra hình học/forecast `p0`; ca timeout thiếu `p0` được ghi nhận ở cả `n_timeout` lẫn `na_counts["FORECAST_MISSING"]`. | `timeout_counted_independently_of_missing_forecast` |
| Major (L835–837, L701–704) — Kiểm tra đầu vào CLI & metadata report | Thêm `parse_bar_time` kiểm tra `BAR_TIME` tăng nghiêm ngặt trong mỗi CSV; thêm `validate_split_disjoint` từ chối trùng file hoặc khoảng thời gian giao nhau (`val_end >= test_start`, thoát mã 1); report in tên file và khoảng ngày thực tế thay vì chuỗi cứng. | `split_validation_rejects_overlap_and_non_monotonic` |
| Major (L794–800) — Lệch nhóm ID ở bảng calibration | Sửa `compute_calibration_buckets` phân nhóm 1 lần theo `W` và tính `mean_pred(W)`, `actual_tp1`, `mean_pred_base(A)` trên **cùng tập ID tín hiệu** trong từng bucket; đồng thời bổ sung bảng calibration độc lập riêng cho `(A)`. | `calibration_buckets_paired_same_ids` |
| Major (L718–722) — Chia cho 0 / chọn mô hình trên lát khuyết Validation | Kiểm tra đủ 3 lát chính `t ∈ {1, 3, 5}` có `N_res >= 30` trước khi chọn `W`; nếu thiếu mẫu trả `INSUFFICIENT_N` (`FAIL`, không chia cho 0 và không chọn `B/C` trên lát khuyết). | `validation_insufficient_n_blocks_winner_selection` |

**Kết quả chạy lại hậu sửa lỗi ([`Quant Report/Live_Win_Offline_Replay_2026-12-09.md`](file:///d:/Thanh/Forex/RSI_Advanced/Quant%20Report/Live_Win_Offline_Replay_2026-12-09.md)):**
- **Unit tests:** `13/13 PASS` (không warning). Kiểm tra CLI truyền trùng 1 CSV cho cả `--val-csv` và `--test-csv` trả exit code `1` với thông báo lỗi rõ ràng.
- **Validation (`bars_XAUUSD_M15_20240201.csv`, 21.622 bars, 3.500 signals):** `(B) Mean ΔBS = +0.000866` vs `(C) = +0.001531` → chọn `(B) Asymmetric decay`.
- **Test (`bars_XAUUSD_M15_20250101.csv`, 22.767 bars, 3.702 signals — kiểm tra lại hậu sửa lỗi trên tập đã xem):**
  - `t=1`: `N=3266`, `TO=9.7%`, `ΔBS = +0.00084 [-0.00096, +0.00264]`
  - `t=3`: `N=2855`, `TO=10.9%`, `ΔBS = -0.00000 [-0.00167, +0.00160]`
  - `t=5`: `N=2431`, `TO=12.6%`, `ΔBS = -0.00004 [-0.00170, +0.00152]`
  - `t=30`: `N=456`, `TO=43.4%`, `ΔBS = +0.00074 [-0.00174, +0.00314]`
  - `t=58`: `N=15`, `TO=95.9%`, `ΔBS = -0.00003 [-0.00030, +0.00028]` (`INSUFFICIENT_N`)
  - **Mean ΔBS (`t ∈ {1, 3, 5}`):** **`+0.000265`** (`> 0.0`) và `t=58` có `N=15 < 30` → **`FAIL`** (chưa duyệt đưa lên Dashboard; Random Walk thuần `(A)` vẫn tốt hơn `(B)` và `(C)`).
- **Lưu ý chưa đóng trước khi phát hành Dashboard:**
  1. Tập `2025` đã được xem qua lần chạy trước — mọi đánh giá OOS chính thức về sau cần dùng một tập dữ liệu mới hoàn toàn chưa chạm tới (ví dụ `2026`).
  2. Test `reload_tick_preserved_and_ohlc_sl_first_split` mới kiểm tra ưu tiên tuple `TICK` trong Python; khi triển khai lên EA/Indicator vẫn cần test tích hợp khôi phục state sau reload thực tế trên MT4.
