# Kiểm định thuật toán QuantEdge_RSI trên MT4

**Phạm vi:** XAUUSD M15, từ lấy mẫu đến dữ liệu mà QuantEdge_EA_Template có thể dùng để ra quyết định. Ngày kiểm tra 07/12/2026. Đối tượng là mã trong working tree của RSI_Advanced, HEAD nền `684dcd6`, gồm cả các thay đổi cục bộ. Đường dẫn và số dòng dưới đây tính theo bản này. Chưa đối chiếu từng dòng với binary EX4 đã tạo các báo cáo MT4.

## 1. Kết luận quyết định

**Giữ RISKCAP030 cố định làm đối chứng. Ưu tiên sửa khả năng tái hiện tín hiệu trước khi tối ưu thêm tham số RSI, xác suất hoặc lot.** Phép tính đường RSI có cửa sổ hướng về quá khứ. Điểm yếu lớn hơn nằm ở thời điểm dữ liệu được phép đi vào xác suất, cách ghi kết quả tín hiệu và hợp đồng truyền dữ liệu sang EA.

| Phát hiện cần xử lý đầu tiên | Bằng chứng quyết định | Hậu quả có thể kiểm tra |
|---|---|---|
| C1. Lộ thông tin tương lai khi tái dựng lịch sử | Giới hạn kết quả của mẫu cũ so với cuối chart `Bars`, trong khi đang chấm tín hiệu tại bar `i` | Cùng một tín hiệu có thể nhận xác suất hoặc TP khác khi mở rộng lịch sử sang phải |
| C2. XGB nhận feature khác lúc train | Cột MTF agreement được truyền bằng intermarket correlation. Spread train theo pip vàng, inference theo point | Cây có thể đi nhánh khác ngay cả khi dùng cùng tín hiệu và cùng model |
| C3. Kênh live indicator → EA không định danh timeframe và không chốt một lần toàn bộ dữ liệu | Global Variables dùng symbol, giá và score được ghi qua hai hàm riêng. EA live ưu tiên GV, tester đọc buffer | Tester một timeframe không phát hiện được tình huống live nhận nhầm tín hiệu từ chart khác |
| M1. Một tín hiệu có hai bộ quy tắc gắn nhãn | Cùng nến chạm hai mức, mô phỏng có thể chọn TP còn bộ thống kê phiên chọn SL | Xác suất, Brier và CSV huấn luyện có thể mô tả các mục tiêu khác nhau |
| M2. Log thực tế thiếu feature và có nhãn xung đột | Trong một thư mục log, 488/1.093 ID còn lại sau ghép nhãn thiếu scoring. 10 ID có cả hai loại kết quả đã phân giải | Pipeline có thể học từ số 0 thay thế hoặc từ thứ tự dòng ghi |

**Diễn giải backtest.** RISKCAP030 trước đó đạt drawdown 2,88% trên 69 lệnh năm 2024 và 2,65% trên 36 lệnh năm 2025. Đây là kết quả cấp EA, bao gồm lọc phiên, giá khớp, sizing và thoát lệnh. Review này không lượng hóa phần P&L do C1–C3 gây ra. Riêng C2 chỉ tác động trực tiếp đến xác suất giao dịch khi nhánh XGB/ensemble hoạt động. Cấu hình mặc định trong `Include/QuantEdge/Core/Config.mqh:235–236` dùng calibration. Việc thấy model được nạp trong Journal chưa chứng minh EA dùng đầu ra model.

## 2. Phương pháp và thang điểm

Truy vết tĩnh từ `QuantEdge_RSI.mq4:101–122,310–328` qua các hàm được gọi, rồi kiểm tra bên nhận tại `Experts/QuantEdge_EA_Template.mq4:549–588,3094–3146`. Đối chiếu train/serve bằng tên cột, đơn vị và đối số thực. Đo độ phủ trên CSV địa phương, gọi hàm chia fold từ nguồn Python và tái tính công thức p-value. Không chạy lại terminal, không huấn luyện lại XGB và không dùng lợi nhuận 2026 để chọn cách sửa.

**Critical** khi có đường mã cụ thể phá vỡ tính nhân quả, hợp đồng model hoặc định danh của quyết định giao dịch. **Major** khi lỗi làm sai một đại lượng, một nhóm mẫu hoặc điều kiện khuyến nghị nhưng tác động cuối còn phụ thuộc chế độ/dữ liệu. Điểm là điểm review kỹ thuật trên 10, không phải xác suất thắng. Mốc 1–3 có lỗi chặn tin cậy đầu ra, 4–6 có hạn chế trọng yếu, 7–8 có đường tính rõ nhưng thiếu kiểm chứng runtime, 9–10 cần kiểm thử độc lập đã đạt. Điểm chấm theo chức năng có chung đầu ra; mức tác động ở cạnh phụ thuộc có thể khác mức nghiêm trọng của module nguồn.

## 3. Bản đồ đầu vào, đầu ra và mức lan truyền

| Module chức năng | Đầu vào → đầu ra thực | Bên dùng và mức ảnh hưởng | Điểm |
|---|---|---|---:|
| RSICore, MathUtils, SwingDetection | Giá/shift → RSI, SMA nhanh/chậm, trung tâm BB, dải BB, swing đã xác nhận | Detector phụ thuộc trực tiếp. Chưa tìm thấy lỗi Critical/Major trong phép SMA/SD hoặc giới hạn swing được kiểm tra | 8 |
| TFConfig, SignalDetector, RSIStrategy, SignalCases | TF, cửa sổ RSI, phiên, cooldown → một case và một hướng, hoặc rỗng | StoreSignal và mọi mẫu phía sau. Major ở phân bổ case và cổng phiên, M3 | 6 |
| Normalize, SessionStatistics, MTF và bối cảnh thị trường | Timestamp, RSI TF cao, intermarket, ADX/MACD/US10Y, spread → phiên, trend, hiệu chỉnh edge/feature | XGB, probability, recommendation. Critical khi backfill dùng bối cảnh sai thời điểm, Major ở ranh giới phiên | 4 |
| SLTP, SLTPOptimizer | Open nến kế, ATR, swing, lịch sử outcome, edge → entry, SL, TP1–3 | Mức giá dùng đồng thời để tạo nhãn, tính R:R và đề nghị lot. Critical khi cửa sổ lịch sử vượt mốc chấm, C1 | 3 |
| SessionStatistics và bộ mô phỏng outcome | Mức SL/TP, OHLC Bid, Ask/spread, tick → TP, SL, pending/timeout | Probability, calibration và logger. Major, M1/M4 | 4 |
| ProbabilityEngine và time decay | Mẫu cùng case, khác case, mẫu thay thế theo ATR, edge lý thuyết → P(TP1–3), P(SL), N, survival | Recommendation, buffer, panel. Critical ở tính nhân quả của lấy mẫu. Major ở timeout, đơn vị Tier 3 và thời gian tới TP | 3 |
| CalibrationEngine, WalkForward | Forecast lưu, outcome phân giải, split → Brier, IC, isRobust, p-value | Brier shrink tùy cấu hình, WF tác động trực tiếp tới confidence. Major, M5–M6 | 4 |
| SignalLogger, lưu binary, training Python | Signal/scoring/outcome → bảng train, fold, model | XGB và khả năng kiểm toán sau restart. Major, M2/M7 | 4 |
| XGBIntegration, XGBModel, shadow | Feature runtime và cây → xác suất model hoặc chẩn đoán shadow | Probability khi bật XGB/ensemble. Critical, C2 | 2 |
| GetTradeRecommendation | P, R:R, cỡ mẫu và bối cảnh → level, confidence, EV, suggestedRisk | EA lọc và tính lot. Major, M4/M6/M8 | 5 |
| Buffer, GV, tích hợp EA | Case, giá, score → buffer 5–25 và GV | Từ chẩn đoán đến vào lệnh thực. Critical ở GV live, Major ở dữ liệu buffer lịch sử, C3/M8 | 3 |
| Panel, chart events, zone, VirtualTradeTracker | Active signal do hệ thống/người dùng chọn, quote, zone → hiển thị và vị thế ảo | Major đối với log nghiên cứu vị thế ảo và buffer của tín hiệu được chọn, M9. Chưa chứng minh đường ghi lệnh thật từ tracker | 5 |

Các nhánh H4/D1 chuẩn hóa, shadow model và giao diện được xét tại điểm chúng cung cấp/tiêu thụ dữ liệu trong luồng này. Không suy rộng điểm số thành chứng nhận cho mọi timeframe, symbol hay bản MQ5.

### 3.1. Một mẫu hình thành thế nào

1. MT4 chuyển OHLC và time về thứ tự cũ → mới. `Signal/RSICore.mqh:20–69` đổi chỉ số i sang shift = rates_total−1−i, lấy iRSI rồi tính Green, Red và Orange bằng ba SMA riêng trên cùng chuỗi RSI. BB dùng độ lệch chuẩn chia N, giới hạn vào [0,100]. `Core/MathUtils.mqh:24–55` trả EMPTY nếu cửa sổ còn thiếu dữ liệu. Nhánh swing tìm pivot đến i−depth, kiểm cả hai phía nhưng chỉ đến bar i (`Signal/SwingDetection.mqh:16–44`). Đây là lý do không gắn lỗi nhìn trước của bộ probability cho phép tính RSI/swing cơ sở.
2. Detector xét cooldown rồi chạy RSI_Detect (`Signal/SignalDetector.mqh:28–41`). Theo `Signal/SignalCases.mqh:72–160,165–244,248–300`, case 1 là trở vào dải đồng thời vượt lại 32/68; 2/3 là phân kỳ thường/ẩn; 4 là qua 50 và ra ngoài dải; 5 là Orange gần 32/68; 6 là pullback về Orange; 7 là phá dải sau các giao cắt trong dải; 8/9 dùng giao cắt xác nhận. Điều kiện bổ sung và thứ tự ưu tiên nằm ở RSIStrategy, nên thống kê case cần dùng kết quả sau dispatcher. Nến đang chạy chỉ ghi case và cảnh báo FORMING rồi continue, còn StoreSignal chạy cho nến đóng (`QuantEdge_RSI.mq4:500–541,575–583`). EA đọc từ shift 1 ở đường buffer.
3. Với BUY, entry tham chiếu open nến sau, cộng độ trượt mô hình tối đa theo ATR rồi có chặn biên (`QuantEdge_RSI.mq4:535–539`). SL/TP sau tính toán còn qua giới hạn khoảng SL, R:R và nhánh EV optimizer ở 540–569. Vì vậy so chất lượng tín hiệu phải ghi cả giá lý thuyết và giá EA thực sự được khớp.
4. Với từng tín hiệu, T1 dùng lịch sử cùng hướng/cùng case; T2 lấy phần cùng hướng còn lại sau khi trừ T1; T3 bổ sung mẫu theo điều kiện RSI/ATR khi N hiệu dụng thấp. Công thức trộn dùng trọng số tier và xác suất lý thuyết rồi mới đến nhánh XGB tùy mode (`Engine/ProbabilityEngine.mqh:947–1027,1098–1158,1331–1338,1399–1443`). Level/confidence là đầu ra của một phép chấm khác. Không diễn giải confidence 55 là xác suất thắng 55%.

## 4. Phát hiện Critical

### C1 — Mốc thời gian của chart thay thế mốc ra quyết định

**Đường thực thi.** Entry point duyệt từ `sigStart` tới cuối chart và gọi `CalculateProbability` cả cho tín hiệu lịch sử khi `IsBacktestMode()` đúng (`QuantEdge_RSI.mq4:451–452,535–541,585–593,683–695`). `Engine/ProbabilityEngine.mqh:905–935,968–973` loại tín hiệu tương lai theo ngày mở, nhưng kiểm tra điều kiện đủ thời gian quan sát bằng `sample.barIndex + horizon < Bars`. Hàm mô phỏng đọc các bar sau bar mẫu ở dòng 294–303. Do đó mẫu **mở trước** t vẫn có thể mang nhãn **chỉ biết sau** t. Bộ ghi đè outcome ở dòng 883–892,940–944 cũng không so `outcomeTime` với t. Các đường dẫn dưới `Engine/`, `Analysis/`, `Data/`, `Core/`, `AI/` và `Signal/` trong báo cáo là tương đối với `Include/QuantEdge/`.

**Ví dụ phản chứng.** Chart có 1.000 nến, tín hiệu cần chấm ở nến 850, mẫu trước mở ở 840 và lần đầu chạm TP ở 855. Với horizon 50, kiểm tra 840 + 50 < 1.000 cho phép mô phỏng thấy TP. Tại nến 850, TP này còn ở tương lai. Đây là ví dụ diễn dịch từ biên vòng lặp, chưa phải số ca đo trên lịch sử XAUUSD.

**Các nhánh cùng lỗi.** `Analysis/Normalize.mqh:499–517,532–545` tính edge theo regime ở `Bars-1`. `Engine/SLTP.mqh:510–536,739–744` dùng cuối chart và ngày hiện tại cho mẫu TP động. `Engine/ProbabilityEngine.mqh:1250–1285,1306–1326` trộn MTF, intermarket, US10Y và market state vào edge. ADX ở dòng 1274 có shift theo tín hiệu, trong khi `Engine/MTFEngine.mqh:198–207` đọc vị trí 0 của RAM. Rủi ro cao nhất khi rebuild lịch sử hoặc chọn lại tín hiệu cũ. Chưa có bằng chứng mọi quyết định live đều nhìn trước.

**Sửa.** Truyền một `asOf` là thời điểm có thể ra quyết định (mở nến sau tín hiệu đóng) xuyên suốt sampler, feature, SLTP và cache. Chỉ nhận nhãn đã phân giải trước mốc đó, hoặc chỉ nhận cửa sổ đã kết thúc nếu estimator yêu cầu đủ horizon. RESTORE/rebuild cũng phải theo hợp đồng này. Lấy nến TF cao cuối cùng đã đóng trước `asOf`. Cache gắn cả generation, signal ID và phiên bản tập nhãn.

**Nghiệm thu.** Replay cùng dữ liệu theo hai cách: dừng đúng t và nạp thêm dữ liệu rồi tái dựng tại t. Trên cùng quote quyết định, ID/case/level phải bằng nhau, entry/SL/TP lệch tối đa một point, xác suất lệch dưới 0,01 điểm phần trăm. Số mẫu tham gia có `outcomeTime > asOf` phải bằng 0. Kiểm riêng khởi động nguội và chạy nối tiếp.

### C2 — Feature XGB bị đổi nghĩa giữa CSV và suy luận MQL

| Feature | Lúc tạo dữ liệu huấn luyện | Lúc inference |
|---|---|---|
| SPREAD_PIPS | XAU quy ước pip = 0,1. Logger ghi spread giá chia pip ở `Data/SignalLogger.mqh:114–131,419–425` | Giá spread chia `MODE_POINT` ở `AI/XGBIntegration.mqh:39–47`; slot 6 ở `AI/XGBModel.mqh:366–375` |
| D1_TREND | Trend ở TF D1, `QuantEdge_RSI.mq4:616–624` | `DetectMarketRegime(Bars-1,...)` của chart hiện tại ở `AI/XGBIntegration.mqh:51–54`; slot 13 |
| MTF_AGREE_PCT | `rec.mtfAlignRatio*100`, tỷ lệ TF cùng hướng, `QuantEdge_RSI.mq4:933–941` | Intermarket correlation ×100 nếu có MTF, ngược lại 50, `AI/XGBIntegration.mqh:53–58`; slot 8 |

Python đưa các cột vào mô hình tại `tools/quantedge_xgboost_train.py:75–93,203–225`. Ví dụ nếu point = 0,001 và giá spread = 0,050 thì hai nhánh nhận **0,5 và 50**. Model chỉ đổi kết quả nếu cây dùng feature đó và đi qua ngưỡng liên quan. `Engine/ProbabilityEngine.mqh:1408–1443` xác định nhánh nào thực sự dùng XGB.

**Sửa và đo.** Tạo một hàm MQL chụp vector tại thời điểm tín hiệu và dùng cùng vector cho logger, main model và shadow. Lưu schema version, nguồn TF và đơn vị. Dùng ít nhất 100 ID BUY/SELL ở nhiều phiên làm bộ đối chiếu Python–MQL. Yêu cầu categorical khớp 100%, feature số khớp trong sai số làm tròn đã khai báo, xác suất ensemble trước hậu xử lý khớp trong 0,01 điểm phần trăm khi so cùng model. Model cũ cần chạy lại kiểm định sau khi thống nhất schema.

### C3 — EA live có thể đọc nhầm timeframe hoặc trộn hai lần publish

`QuantEdge_RSI.mq4:1050–1071` ghi từng trường vào các key chỉ có hậu tố symbol, ghi thời gian trước entry/SL/TP, rồi ghi confidence/risk ở hàm khác. `Experts/QuantEdge_EA_Template.mq4:549–585` đọc các key riêng và ánh xạ thời gian về bar của TF EA bằng `iBarShift(...,false)`. Hai chart XAUUSD khác TF có thể tranh cùng namespace. Reader không kiểm sequence trước/sau. Ở `3112–3125` EA chỉ ưu tiên kênh này ngoài tester. Hai rủi ro khác nhau: nhầm nguồn dù các lần ghi đã hoàn tất và đọc giữa hai lần cập nhật. Chưa ghi nhận tần suất xảy ra trên tài khoản.

**Sửa và đo.** Namespace theo symbol, TF và ID cấu hình. Ghi payload vào slot mới, đặt commit sequence cuối, reader đọc lại sequence trước khi nhận. Khi bản ghi chưa hoàn chỉnh, dùng buffer đã đóng hoặc bỏ qua. Chạy đồng thời hai chart M5/M15 cùng symbol, ép dừng giữa bước ghi giá và score. Yêu cầu 0 snapshot khác TF, 0 snapshot trộn ID, 0 lệnh trùng sau restart/retry.

## 5. Phát hiện Major, phép sửa và tiêu chí kiểm tra

### M1 — Một outcome có hai chính sách giải quyết va chạm

`Engine/ProbabilityEngine.mqh:294–325,342–360` chọn SL hoặc TP theo khoảng cách tới Open khi cùng nến chạm cả hai. `Analysis/SessionStatistics.mqh:285–314` xử lý tick hiện tại theo Bid/Ask nhưng với nến lịch sử lại ưu tiên SL nếu cả hai mức bị chạm. Ví dụ BUY Open 100, SL 98, TP1 101, High 101,5, Low 97,5: mô phỏng cho TP1, session cho SL. Ngoài ra `j < signalBar + maxBarsForward` ở dòng 294 duyệt tối đa H−1 nến; H=1 duyệt 0. Session không có điều kiện hết hạn tương ứng trong vòng kiểm tra. Nhãn đi sang các tier, Brier và train. **Sửa:** dùng chung resolver có horizon rõ ràng, ưu tiên tick thật khi có; đánh dấu ambiguous nếu chỉ biết OHLC và công bố độ nhạy theo hai thứ tự chạm. **Đạt:** resolver thống nhất 100% nhãn xác định trên cùng input, kiểm cả H=1, SELL Ask và gap mở cửa.

### M2 — Chọn bản ghi cuối làm mất outcome và che thiếu feature

`Data/SignalLogger.mqh:248–255` dựng ID từ symbol, TF, hướng, case và epoch. ID không chứa cấu hình/nguồn dữ liệu. `tools/quantedge_xgboost_train.py:153–165` giữ dòng cuối cho mỗi ID **trước khi** loại PENDING. Scoring dùng left join; các cột số có thể được điền 0 ở dòng 203–217. Nếu dòng cuối là PENDING sau một dòng resolved, ID biến mất khỏi train. Nếu hai feed/run cùng ID có nhãn trái nhau, thứ tự nạp quyết định nhãn. Xem số đo ở §6.

**Sửa:** ghi run ID, phiên bản cấu hình và feed; trong cùng run áp dụng trạng thái pending → resolved chỉ một lần, tách ID có nhãn xung đột để điều tra. Scoring cần thời điểm chụp không muộn hơn entry gate; lưu missing mask và tỷ lệ thiếu theo từng fold. **Đạt:** đảo thứ tự file/dòng không đổi bộ train, 0 ID có resolved bị PENDING ghi đè, 0 conflict chưa giải quyết lọt vào train. Với snapshot binary, `Analysis/SessionStatistics.mqh:544–551,615–632,655–679` có kiểm magic/struct và bỏ qua khi test, nhưng tên cache theo symbol+TF. Bổ sung fingerprint cấu hình khi nạp mẫu cũ trên live.

### M3 — Chọn case trước rồi mới chặn phiên

`Signal/RSIStrategy.mqh:54–108` xét ưu tiên **6 → 2 → 4 → 3 → 1 → 5 → 7 → 8 → 9**. Nếu case 6 thắng rồi bị cấm phiên, kết quả bị xóa sau khi các case khác đã bị bỏ qua. Ở auto M15, `Core/TFConfig.mqh:122–146` bật 1,4,5,6,7,8,9. Case 8/9 cùng dùng confirmed cross, nhưng case 8 còn yêu cầu góc mạnh; đây là phân hoạch theo thứ tự, không thể đọc win rate từng case như các chiến lược độc lập. `Signal/SignalCases.mqh:248–300`.

**Sửa theo đặc tả:** nếu veto chỉ dành cho case 6, lọc ứng viên cấm trước khi xếp ưu tiên. Nếu ý đồ là cấm nguyên bar, giữ hành vi và ghi rõ lý do. Với phiên, `Analysis/SessionStatistics.mqh:35–49` gọi `GetUTCHour(t)`, còn `Analysis/Normalize.mqh:144–197,207–212` dùng offset hiện tại ở đường đầu và offset lịch sử theo quy tắc EU ở đường sau. **Đo:** log bitmask case trước/sau veto, số bar vừa khớp case 6 vừa khớp case hợp lệ, số đổi case theo phiên. Test cùng timestamp qua cả hai đường UTC tại ranh giới DST bằng timezone thực của bộ export. Chưa đo số tín hiệu bị mất do overlap.

### M4 — Xác suất có điều kiện trên mẫu đã chạm mức, EV dùng mô hình hai kết quả

`Engine/ProbabilityEngine.mqh:940–943,997–1027,1192–1202`: outcome=0 bị loại trước khi tính tỷ lệ tier; TP1 và SL được chuẩn hóa về tổng 100. `Analysis/Normalize.mqh:770–790` đặt lossRate = 1−p, EV = p×R:R−(1−p). Giá trị này là EV lý tưởng theo hai mức chạm. Timeout, P&L khi đóng theo chiến lược, phí và trượt giá thực không có hạng riêng trong công thức. Bộ đếm timeout Tier 2 đã tính cả same-case ở dòng 1000, không trừ ở 1023–1027 nhưng lại cộng với Tier 1 ở 1217. Thời gian tới kết quả cũng có thể lệch: dòng 303,319–337 tiếp tục đếm sau TP1 để tìm TP cao hơn, dòng 1004 lại cộng btr cho TP1. Đại lượng này đi vào decay ở 1169–1170,762–792.

**Sửa:** tách xác suất chạm trong H, xác suất có điều kiện đã chạm, P&L theo exit policy và chi phí. Ghi riêng first-hit time cho từng barrier. **Đạt:** số mẫu duy nhất bằng TP1-first + SL-first + timeout + ambiguous theo quy tắc loại trừ; các tier không trùng timeout. Fixture TP1 ở bar 2, TP3 ở bar 8 phải trả first-hit TP1 = 2. So EV dự báo với realized R sau phí theo bucket, có số mẫu và khoảng bất định.

### M5 — Nền so sánh Brier và tính đầy đủ của dự báo

`Core/Globals.mqh:139–164` khởi tạo predictedProb = 0. Khối active signal mới lưu predictedProb khi dương ở `QuantEdge_RSI.mq4:873–883`; khối xử lý tín hiệu lịch sử 585–607 ghi buffer. `Engine/CalibrationEngine.mqh:32–53,68–80` bỏ dự báo ≤0, chỉ đánh giá resolved, dùng Brier <0,25 làm một điều kiện reliable. Với tỷ lệ dương 20%, dự báo hằng 0,2 cho Brier 0,16. Mốc 0,25 riêng lẻ không chứng minh kỹ năng vượt base rate. `ProbabilityEngine.mqh:1680–1714` chỉ shrink khi cấu hình cho phép; không quy lỗi shrink cho run đã tắt.

**Sửa:** ghi forecast bất biến ngay tại lúc publish, tách cờ missing khỏi xác suất 0; log mẫu số đủ điều kiện, số matched và số censored. Đánh giá Brier skill đối với prior fit trên training fold, reliability theo case/hướng và log loss. **Đạt:** mọi forecast giao cho consumer đều truy hồi đúng giá trị ban đầu; báo cáo riêng coverage cho live/replay và so với prior thời gian thực.

### M6 — Walk-forward cộng điểm dù mẫu nhỏ; p-value suy biến

`Engine/WalkForward.mqh:204–209` đặt robust=true khi OOS dưới 15. `Analysis/Normalize.mqh:871–891` có thể cộng 5 điểm từ 3 mẫu OOS khi có win rate khác 0. Dải 3–14 do đó có thể nâng level mà chưa qua điều kiện đủ mẫu. Ở `WalkForward.mqh:297–344`, LCG nhân số lẻ, cộng số lẻ rồi lấy bit thấp. Parity **đảo đúng mỗi vòng**. Với 100 outcome, cả 100 lượt giả lập đều có đúng 50 win. Đây còn là phép sinh nhãn Bernoulli giả, không hoán vị sự liên hệ giữa predictor và outcome. Đã tái hiện số học ở §6; không có bằng chứng p-value này trực tiếp đặt lệnh.

**Sửa:** dùng ba trạng thái insufficient/pass/fail, trạng thái thiếu dữ liệu đóng góp 0 điểm. Kiểm định liên hệ bằng hoán vị theo block giữa score và realized R, bảo toàn phụ thuộc thời gian và ghi seed. **Đạt:** thử N=2,3,14,15; thiếu N không được thưởng. Null có nhiều giá trị statistic; kiểm tra tỷ lệ báo động giả trên nhiều chuỗi giả lập, báo cả bất định thay vì chỉ một p-value.

### M7 — Kiểm định XGB purge theo số hàng, chưa xét thời điểm nhãn hoàn tất

`tools/quantedge_xgboost_train.py:95–98,229–246,916–923` sắp theo SIGNAL_TIME khi có cột, sau đó bỏ 20 **hàng tín hiệu**, dù hằng tên PURGE_BARS. Split không nhận OUTCOME_TIME. Một label train còn mở khi validation bắt đầu có thể vượt qua. Hàm cũng không luôn sinh đủ N_FOLDS; số fold thực đã đo ở §6. `285–287,935–945` fit cuối trên toàn bộ dữ liệu và có đường force xuất ngay cả khi gate fail; status trả về vẫn là pass trên nhánh đó.

**Sửa:** cắt train bằng thời gian quyết định và `outcomeTime < validationStart`; lưu mốc train cuối, số fold dùng, số resolved/timeout và cờ forced vào manifest, kiểm tra khi nạp model cho replay. **Đạt:** 0 nhãn train hoàn tất trong/sau kỳ validation, 0 dự báo OOS từ model fit đến tương lai, forced model có trạng thái riêng. Chưa xác minh nguồn training của binary từng dùng trong MT4.

### M8 — Output của cùng một tín hiệu có nhiều vòng đời

`QuantEdge_RSI.mq4:453–498` xóa buffer xác suất/score, sau đó với tín hiệu đã lưu chỉ khôi phục case, entry, SL, TP và continue. Khối active ghi lại score ở 899–915, nên các tín hiệu cũ khác có thể có case nhưng không còn confidence trong cửa sổ tính lại. EA quét lại bar và đọc score tại `Experts/QuantEdge_EA_Template.mq4:2304–2336,3120–3146`. Thêm khác biệt: lúc tạo dùng `totalSamples` (585–607), lúc cập nhật active dùng `round(nEffT1+nEffT2)` (892–896). Nếu Tier 3 đáng kể, cùng P có thể cho hai dataScore. Tại `ProbabilityEngine.mqh:1145–1158`, mẫu synthetic đi vào N hiệu dụng theo từng bar dù các cửa sổ tương lai có thể chồng lấn. Ngoài ra Tier 3 so độ dốc RSI chia ATR giá với angleZ chia ngưỡng RSI, hai thang khác nhau (`ProbabilityEngine.mqh:573–583`, `Analysis/MarketRegime.mqh:84–99`).

**Sửa:** lưu snapshot immutable theo ID, tách score tại entry khỏi score theo tuổi; dùng cùng hàm xuất snapshot cho retry, GV và buffer. Giữ N thật và N surrogate riêng; dùng cùng phép chuẩn hóa góc, ước lượng sai số theo block khi horizon chồng nhau. **Đạt:** cùng ID và tuổi quyết định, reader nhận cùng case/P/EV/level khi đọc lần đầu, sau nến kế và sau rebuild. Phóng đại toàn bộ đơn vị giá và ATR cùng hệ số phải giữ nguyên bộ mẫu theo góc.

### M9 — Chọn tín hiệu để xem có thể sinh sự kiện cho tracker

`QuantEdge_RSI.mq4:835–854,988–1015` dùng activeSig được lựa chọn làm nguồn cho isNewVirtualSignal. Khi bật virtual trades và timestamp active đổi, có đường đóng nhóm trước qua VP_CloseAllBySignal rồi OnNewSignal cho activeSig. Tracker có thể ghi CSV qua `Engine/VirtualTradeTracker.mqh:260–275`. Kết quả này cần phân biệt với TP/SL labels và ticket EA. **Sửa:** chỉ event xác nhận tín hiệu từ detector được khởi tạo/đóng vị thế ảo, UI đọc snapshot theo ID. **Đạt:** cùng tick replay, thực hiện 20 thao tác chọn mũi tên cũ; số vị thế ảo, trạng thái và CSV giao dịch phải trùng replay không thao tác.

### M10 — MFE dùng để chọn TP được cập nhật cả trên nến dừng lỗ

`Engine/SLTP.mqh:553–572` cập nhật maxFav bằng High/Low toàn nến rồi mới kiểm điều kiện dừng ở SL. Mẫu có maxFav bằng 0 bị loại khỏi danh sách moveRatios. Với BUY entry 100, SL 98, đường giá thực đi 100 → 98 → 105 trong cùng nến, mức tăng 5 sau khi dừng vẫn có thể được đưa vào MFE dùng chọn TP. Dấu sai số phụ thuộc thứ tự tick thực; không thể suy ra mức sai trung bình từ OHLC. SELL cũng cần phân biệt Ask với Bid khi đo excursion. **Sửa:** dùng cursor tick chung với resolver M1, chỉ cộng MFE tới tick thoát, giữ quan sát bằng 0 hoặc ghi rõ thống kê có điều kiện. **Đạt:** hai đường tick cùng OHLC nhưng thứ tự chạm khác nhau phải có MFE tương ứng; báo thay đổi phân vị moveRatio, TP và realized R theo case/hướng.

### M11 — Calendar MT4 trả trạng thái clear dù không có nguồn lịch

Trong nhánh MT4 ở `Analysis/EconCalendar.mqh:55–81`, IsInEconBlackout luôn false; bật InpUseEconCalendar vẫn cho IsEconGatePassed=true. Indicator gọi PublishEconBlackoutState ở `QuantEdge_RSI.mq4:765–766`. **Ảnh hưởng:** trạng thái bảo vệ của indicator không phân biệt giờ an toàn với giờ chưa biết. Chưa xác minh hệ thống bảo vệ tin riêng của broker hoặc một EA khác. **Sửa:** trả unavailable/clear/blackout, hiển thị rõ unavailable, cấu hình rõ chính sách EA khi nguồn thiếu. Nếu cần lịch cho replay, dùng lịch theo timestamp có version. **Đạt:** test thiếu feed, feed hết hạn, giờ trước/trong/sau sự kiện; không xuất clear cho nguồn thiếu. Điểm riêng của nhánh lịch MT4 **3/10**.

## 6. Kiểm tra đã thực hiện và cách tái lập

**Độ phủ log.** Đọc riêng ba tệp `{signals,scoring,outcomes}_XAUUSD_M15_2026.csv` tại `%APPDATA%/MetaQuotes/Terminal/3773AE10556A00F3D812544D7EDDAB90/MQL4/Files/QuantEdge_RSI_Logs`. SHA-256 rút gọn theo thứ tự trên là `a1e31ec8b3e1`, `802e8e462b41`, `592dc7ad0e2c`. Tên file theo năm ghi log; số liệu ở đây là kiểm tra toàn vẹn của các file này, không phải kết quả OOS của RISKCAP030.

| Phép đếm theo SIGNAL_ID | Kết quả |
|---|---:|
| Dòng signals / số ID khác nhau | 2.054 / 1.336 |
| ID signals có ít nhất một scoring | 658 / 1.336 |
| ID có signal và outcome cuối khác PENDING | 1.093 |
| Trong 1.093 ID trên, thiếu scoring | 488 (44,65%) |
| ID từng có resolved nhưng bị mất khi lấy dòng cuối trước lọc | 8 |
| ID có nhiều loại resolved khác nhau trong cùng file | 10 |

Tái lập bằng cách lập dictionary theo ID theo thứ tự vật lý của file, lấy phần giao giữa signals và outcome cuối khác PENDING, rồi lấy hiệu với tập ID scoring. Để tìm xung đột, group toàn bộ dòng đã resolved theo ID và đếm nhóm có trên một giá trị OUTCOME. Các số đếm chứng minh tình trạng log; chúng không phân biệt tự động nguyên nhân restart, thay cấu hình hay khác feed. Logger chính có guard `IsBacktestMode()` ở `Data/SignalLogger.mqh:386`, do đó không dùng mẫu này để suy ra độ phủ của lệnh trong HTML backtest.

**Hai kiểm tra xác định khác.** Gọi trực tiếp thân hàm Python `walk_forward_splits(N,5,20)` với MIN_OOS_PER_FOLD=20: tại N=150 nhận 3 fold validation [25,25,25]; N=300 nhận 4 fold [50,50,50,30]. Tái tính đúng vòng LCG MQL bằng số nguyên, seed 123 và 100 outcome: với 49, 50, 51 lệnh thắng, p-value lần lượt là 1, 1 và 1/101. Đây là kiểm tra công thức, chưa phải chạy binary MQL.

## 7. Thứ tự sửa và tiêu chí phát hành

1. **Khóa đường chuẩn.** Lưu hash EX4, preset, file giá, GMT/DST, nguồn feed, spread và hai báo cáo 2024–2025. Ghi trace theo ID gồm signalTime, decisionTime, case/hướng, giá, feature, P, EV, N từng tier, level, risk và lý do EA chặn. Dùng bản cũ làm đối chứng trên đúng cùng dữ liệu.
2. **Sửa trước C1, M1, M8 và C3.** Chạy replay theo prefix, resolver fixture và thử hai timeframe. Nghiệm thu theo ID trước khi so P&L; nếu case khác thì lần ngược đến detector, nếu case giống mà lệnh khác thì đối chiếu snapshot → gate → fill.
3. **Làm sạch log và validation trước khi dùng ML.** Xử lý M2/M7, rồi chạy parity C2 và sửa M5/M6. So calibration-only với ensemble trên cùng cohort có feature đủ, ghi riêng hiệu ứng của coverage. Xử lý M3/M4/M9 theo các fixture nêu trên.
4. **Chấm lại lợi thế ở ba tầng.** Detector: số candidate, số bị veto, first-hit và realized R sau chi phí theo case/hướng. Forecaster: Brier skill so với prior, reliability, coverage, sai khác Python–MQL. EA: số tín hiệu → pass gate → fill, net R, drawdown và lợi nhuận sau khi bỏ cụm thắng lớn nhất. Báo theo từng kỳ; dùng block theo thời gian cho khoảng bất định. Chỉ dùng kỳ chưa tham gia sửa/tuning để xác nhận sau cùng.

**Giới hạn.** Chưa chạy MQL tick replay, đo latency, kiểm tra model binary đang deploy, hoặc tái huấn luyện. Chưa xác định mức thay đổi P&L của từng lỗi. Không phát hiện Critical trong phép tính RSI cơ sở đã xét; kết quả đó không bao trùm mọi helper H4/D1, mọi thao tác giao diện hoặc mọi broker. Bằng chứng hiện tại đủ để ưu tiên sửa tính nhân quả, parity dữ liệu và tính nhất quán đầu ra trước khi đánh giá lại edge.
