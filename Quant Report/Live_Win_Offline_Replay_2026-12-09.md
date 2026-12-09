# Báo cáo kiểm định offline V3.1 — `Live Win%` (`TP1 est.`)

- **Dataset Validation:** `bars_XAUUSD_M15_20240201.csv` (`2024.02.01 02:00` .. `2024.12.30 23:30`, 21622 bars, 3500 signals)
- **Dataset Test:** `bars_XAUUSD_M15_20250101.csv` (`2025.01.01 23:00` .. `2025.12.30 23:30`, 22767 bars, 3702 signals)
- **Horizon `H`:** `60` bars (M15); slices `t = [1, 3, 5, 30, 58]`
- **Lưu ý phạm vi xác minh:** Bản chạy lại sau khi sửa bug code review trên `bars_XAUUSD_M15_20250101.csv` là **kiểm tra lại hậu sửa lỗi trên tập đã xem** (không phải tập OOS mới hoàn toàn); bài test `reload_tick_preserved_and_ohlc_sl_first_split` xác nhận ưu tiên tuple `TICK` trong Python — vẫn cần test tích hợp khôi phục kết quả khi reload trên MT4 trước bất kỳ phát hành Dashboard nào.

## 1. Unit Tests biên bắt buộc

| Test | Kết quả | Chi tiết |
|---|---|---|
| `anchor_70pct_and_unreachable_bound` | **PASS** | `mu70=0.4236489161849022, p70=0.700000` |
| `numerical_stability_large_ab_and_threshold` | **PASS** | `p_pos=0.858149, p_neg=0.141851, jump=2.50e-08` |
| `sell_bid_ask_and_missing_spread` | **PASS** | `sell_tick_end=LIVE_EXPIRED, miss=('NA', 'SPREAD_MISSING')` |
| `bar_h_boundary_vs_h1_ignored` | **PASS** | `h_last=LIVE_HIT_TP1, h1_first=LIVE_EXPIRED` |
| `reload_tick_preserved_and_ohlc_sl_first_split` | **PASS** | `tick=('LIVE_HIT_TP1', 1, 'TICK'), ohlc=('LIVE_HIT_SL', 1, 'OHLC_REBUILT')` |
| `color_priority_non_overlapping` | **PASS** | `colors=('NEUTRAL', 'NEUTRAL', 'RED', 'GREEN', 'RED')` |
| `geometry_validation` | **PASS** | `checked BUY/SELL order` |
| `table_worked_examples_v31` | **PASS** | `v2=87.2028%, v3=17.3963%, v4=51.0032%, v5=42.0000%` |
| `buy_uses_close_not_next_bar_bid` | **PASS** | `p_base=0.5500 (exp 0.5500), p_asym_diff=0.0e+00` |
| `timeout_counted_independently_of_missing_forecast` | **PASS** | `timeout=1/1, na={'FORECAST_MISSING': 1, 'SPREAD_MISSING': 0, 'PRICE_MISSING': 1, 'INVALID_GEOMETRY': 0, 'ANCHOR_UNREACHABLE': 0}` |
| `calibration_buckets_paired_same_ids` | **PASS** | `b60_80={'bucket': '60-80%', 'n': 2, 'mean_pred': 0.7, 'actual_tp1': 0.5, 'mean_pred_base': 0.525}` |
| `validation_insufficient_n_blocks_winner_selection` | **PASS** | `empty_pass=False, partial_pass=False` |
| `split_validation_rejects_overlap_and_non_monotonic` | **PASS** | `overlap=True, same_path=True, non_mono=True` |

## 2. Validation — Chọn mô hình (A vs B vs C)

| t | N_res | N_TO (TO%) | N/A | BS(A) Baseline | BS(B) Asym | ΔBS(B-A) [95% CI] | BS(C) Const | ΔBS(C-A) [95% CI] |
|---|---|---|---|---|---|---|---|---|
| `t=1` | 3027 | 356 (10.5%) | 0 | 0.22789 | 0.22941 | +0.00152 [-0.00045, +0.00353] | 0.22975 | +0.00186 [-0.00024, +0.00398] |
| `t=3` | 2657 | 356 (11.8%) | 0 | 0.20783 | 0.20876 | +0.00092 [-0.00087, +0.00274] | 0.20945 | +0.00161 [-0.00044, +0.00372] |
| `t=5` | 2203 | 356 (13.9%) | 0 | 0.20632 | 0.20648 | +0.00016 [-0.00164, +0.00199] | 0.20744 | +0.00112 [-0.00104, +0.00342] |
| `t=30` | 343 | 356 (50.9%) | 0 | 0.17176 | 0.17042 | -0.00134 [-0.00424, +0.00168] | 0.17032 | -0.00145 [-0.00635, +0.00371] |
| `t=58` | 12 | 356 (96.7%) | 0 | 0.04375 | 0.04784 | +0.00409 [-0.00751, +0.01935] | 0.05295 | +0.00920 [-0.00578, +0.02581] |

- **Mean ΔBS (t=1,3,5) trên Validation (`bars_XAUUSD_M15_20240201.csv`):** `(B) = +0.000866` vs `(C) = +0.001531` → **Chọn duy nhất `(B) Asymmetric decay`** đưa sang Test (`bars_XAUUSD_M15_20250101.csv`).

## 3. Test (`bars_XAUUSD_M15_20250101.csv`) — Đối chiếu `(B) Asymmetric decay` vs `(A) Baseline`

| t | N_res (TP/SL) | N_TO (TO%) | RC | N/A | BS(A) Baseline | BS(W) | ΔBS(W-A) [95% CI] | Trạng thái mẫu |
|---|---|---|---|---|---|---|---|---|
| `t=1` | 3266 (1410/1856) | 349 (9.7%) | 2 | 0 | 0.22408 | 0.22492 | +0.00084 [-0.00096, +0.00264] | OK |
| `t=3` | 2855 (1282/1573) | 349 (10.9%) | 2 | 0 | 0.21086 | 0.21086 | -0.00000 [-0.00167, +0.00160] | OK |
| `t=5` | 2431 (1130/1301) | 349 (12.6%) | 2 | 0 | 0.20579 | 0.20575 | -0.00004 [-0.00170, +0.00152] | OK |
| `t=30` | 456 (233/223) | 349 (43.4%) | 1 | 0 | 0.16734 | 0.16808 | +0.00074 [-0.00174, +0.00314] | OK |
| `t=58` | 15 (7/8) | 349 (95.9%) | 0 | 0 | 0.03932 | 0.03929 | -0.00003 [-0.00030, +0.00028] | INSUFFICIENT_N |

- **Chi tiết N/A trên Validation (`t=1`):** `{'FORECAST_MISSING': 0, 'SPREAD_MISSING': 0, 'PRICE_MISSING': 0, 'INVALID_GEOMETRY': 0, 'ANCHOR_UNREACHABLE': 0}`
- **Chi tiết N/A trên Test (`t=1`):** `{'FORECAST_MISSING': 0, 'SPREAD_MISSING': 0, 'PRICE_MISSING': 0, 'INVALID_GEOMETRY': 0, 'ANCHOR_UNREACHABLE': 0}`
- **Kết quả theo tiêu chí pre-registered:**
  1. Unit tests: **PASS**
  2. Sample size >= 30/slice: **FAIL**
  3. Mean ΔBS trên `t ∈ {1,3,5}`: **`+0.000265`** (yêu cầu `<= 0.0`) → **FAIL**
  4. Không lát chính nào tệ hơn `+0.005`: **PASS**
  5. Lát sát hạn `t=58` không tệ hơn `+0.010`: **PASS**
- **KẾT LUẬN TỔNG THỂ (Duyệt lên Dashboard?): `FAIL`**

## 4. Calibration theo nhóm xác suất (Test `bars_XAUUSD_M15_20250101.csv`)

### Tuổi nến `t = 1` (`N_res = 3266`)
#### Bảng ghép cặp theo bucket của `W` (cùng danh sách ID tín hiệu trong từng bucket)
| Bucket (theo `W`) | N | Dự báo TB (`W`) | Hit-rate TP1 thực tế | Dự báo TB `(A)` [cùng nhóm ID] |
|---|---|---|---|---|
| `0-20%` | 128 | 14.9% | 10.2% | 16.6% |
| `20-40%` | 1031 | 32.7% | 30.3% | 33.3% |
| `40-60%` | 1713 | 48.9% | 47.4% | 46.4% |
| `60-80%` | 356 | 66.8% | 68.5% | 62.5% |
| `80-100%` | 38 | 85.1% | 76.3% | 82.9% |

#### Bảng calibration độc lập của `(A) Baseline`
| Bucket (theo `A`) | N | Dự báo TB `(A)` | Hit-rate TP1 thực tế |
|---|---|---|---|
| `0-20%` | 116 | 14.7% | 11.2% |
| `20-40%` | 1154 | 32.9% | 30.3% |
| `40-60%` | 1707 | 47.9% | 49.4% |
| `60-80%` | 258 | 66.6% | 69.0% |
| `80-100%` | 31 | 85.1% | 80.6% |

### Tuổi nến `t = 3` (`N_res = 2855`)
#### Bảng ghép cặp theo bucket của `W` (cùng danh sách ID tín hiệu trong từng bucket)
| Bucket (theo `W`) | N | Dự báo TB (`W`) | Hit-rate TP1 thực tế | Dự báo TB `(A)` [cùng nhóm ID] |
|---|---|---|---|---|
| `0-20%` | 222 | 13.9% | 12.2% | 14.6% |
| `20-40%` | 857 | 31.1% | 28.4% | 31.5% |
| `40-60%` | 1172 | 49.2% | 50.1% | 47.2% |
| `60-80%` | 496 | 67.6% | 66.7% | 64.8% |
| `80-100%` | 108 | 86.1% | 87.0% | 84.2% |

#### Bảng calibration độc lập của `(A) Baseline`
| Bucket (theo `A`) | N | Dự báo TB `(A)` | Hit-rate TP1 thực tế |
|---|---|---|---|
| `0-20%` | 218 | 13.7% | 12.4% |
| `20-40%` | 936 | 31.5% | 28.7% |
| `40-60%` | 1196 | 48.9% | 50.8% |
| `60-80%` | 412 | 67.8% | 72.8% |
| `80-100%` | 93 | 85.8% | 84.9% |

### Tuổi nến `t = 5` (`N_res = 2431`)
#### Bảng ghép cặp theo bucket của `W` (cùng danh sách ID tín hiệu trong từng bucket)
| Bucket (theo `W`) | N | Dự báo TB (`W`) | Hit-rate TP1 thực tế | Dự báo TB `(A)` [cùng nhóm ID] |
|---|---|---|---|---|
| `0-20%` | 224 | 13.5% | 13.4% | 14.1% |
| `20-40%` | 721 | 31.0% | 28.3% | 31.3% |
| `40-60%` | 870 | 49.6% | 50.0% | 48.2% |
| `60-80%` | 491 | 67.9% | 71.3% | 65.9% |
| `80-100%` | 125 | 86.9% | 88.8% | 85.3% |

#### Bảng calibration độc lập của `(A) Baseline`
| Bucket (theo `A`) | N | Dự báo TB `(A)` | Hit-rate TP1 thực tế |
|---|---|---|---|
| `0-20%` | 231 | 13.7% | 13.0% |
| `20-40%` | 734 | 31.2% | 28.7% |
| `40-60%` | 900 | 49.2% | 50.9% |
| `60-80%` | 456 | 67.7% | 73.0% |
| `80-100%` | 110 | 86.4% | 89.1% |

## 5. Phụ lục chẩn đoán (không dùng để chọn lại): `(C) Constant drift` trên `bars_XAUUSD_M15_20250101.csv`

| t | BS(Other) | ΔBS(Other-A) |
|---|---|---|
| `t=1` | 0.22521 | +0.00114 |
| `t=3` | 0.21134 | +0.00048 |
| `t=5` | 0.20640 | +0.00060 |
| `t=30` | 0.16855 | +0.00121 |
| `t=58` | 0.04068 | +0.00136 |
