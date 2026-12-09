#!/usr/bin/env python3
"""
Offline replay and boundary-unit-test validator for the V3.1 Live Win% (TP1 est.) spec.

Pre-registered evaluation protocol (document/design_live_win_probability.md):
  - Dev / Validation dataset: bars_XAUUSD_M15_20240201.csv
    Compare (B) Asymmetric decay vs (C) Constant drift on primary slices t in {1, 3, 5}
    relative to (A) Random-walk baseline p_base = dSL / (dSL + dTP). Select single winner W.
  - Out-of-Sample Test dataset: bars_XAUUSD_M15_20250101.csv
    Single-shot paired comparison of winner W vs (A) on t in {1, 3, 5, 30, 58} (H = 60 for M15).
"""

from __future__ import annotations

import argparse
import csv
import math
import random
import statistics
import sys
import tempfile
from dataclasses import dataclass
from datetime import datetime, timedelta
from pathlib import Path
from typing import Dict, List, Optional, Tuple


DEFAULT_VAL_CSV = (
    r"C:\Users\Administrator\AppData\Roaming\MetaQuotes\Terminal\Common\Files"
    r"\QuantEdge_Research\bars_XAUUSD_M15_20240201.csv"
)
DEFAULT_TEST_CSV = (
    r"C:\Users\Administrator\AppData\Roaming\MetaQuotes\Terminal\Common\Files"
    r"\QuantEdge_Research\bars_XAUUSD_M15_20250101.csv"
)

M15_HORIZON = 60
SLICES = (1, 3, 5, 30, 58)
PRIMARY_SLICES = (1, 3, 5)
NEAR_HORIZON_SLICE = 58

MU_MIN = -5.0
MU_MAX = 5.0
X_THRESHOLD = 1e-4
ANCHOR_PROB_TOL = 0.005
MIN_N_PER_SLICE = 30


@dataclass
class Bar:
    bar_idx: int
    bar_time: str
    open: float
    high: float
    low: float
    close: float
    bid: float
    ask: float
    atr14: float
    buy_case: int
    sell_case: int
    entry: Optional[float]
    sl: Optional[float]
    tp1: Optional[float]
    prob_tp1: Optional[float]


@dataclass
class SignalEvent:
    sig_id: int
    sig_idx: int
    sig_time: str
    is_buy: bool
    case_num: int
    entry: Optional[float]
    sl: Optional[float]
    tp1: Optional[float]
    atr: float
    spread_at_signal: float
    p0: Optional[float]  # [0, 1]


def first_passage_prob(mu: float, a: float, b: float) -> float:
    """
    Numerically stable 3-branch First-Passage probability P(hit +b before -a).
    Uses x = 2*mu*(a+b) and math.expm1 for cancellation-free accuracy across |x| = 1e-4.
    """
    if a <= 0.0:
        return 0.0
    if b <= 0.0:
        return 1.0
    total = a + b
    alpha = a / total
    x = 2.0 * mu * total
    if abs(x) < X_THRESHOLD:
        return alpha + 0.5 * alpha * (1.0 - alpha) * x + (1.0 / 12.0) * alpha * (1.0 - alpha) * (1.0 - 2.0 * alpha) * x * x
    if x >= X_THRESHOLD:
        y = 2.0 * mu * a
        num = -math.expm1(-y)
        den = -math.expm1(-x)
        return num / den if den != 0.0 else alpha
    # x <= -X_THRESHOLD (mu < 0): rewrite so every exponent is <= 0
    ax = -x
    az = 2.0 * (-mu) * b
    num = math.exp(-az) - math.exp(-ax)
    den = -math.expm1(-ax)
    return max(0.0, min(1.0, num / den)) if den != 0.0 else alpha


def validate_geometry(is_buy: bool, entry: float, sl: float, tp1: float, atr: float) -> bool:
    if atr <= 0.0 or entry <= 0.0 or sl <= 0.0 or tp1 <= 0.0:
        return False
    if is_buy:
        return sl < entry < tp1
    return tp1 < entry < sl


def solve_drift_for_prob(p0: Optional[float], a0: float, b0: float) -> Tuple[Optional[float], Optional[str]]:
    """
    Invert FirstPassageProb(mu, a0, b0) = p0 over mu in [-5, +5].
    Returns (mu0, None) or (None, error_reason).
    """
    if p0 is None or not math.isfinite(p0):
        return None, "FORECAST_MISSING"
    if a0 <= 0.0 or b0 <= 0.0:
        return None, "INVALID_GEOMETRY"
    p_min = first_passage_prob(MU_MIN, a0, b0)
    p_max = first_passage_prob(MU_MAX, a0, b0)
    if p0 < p_min or p0 > p_max:
        return None, "ANCHOR_UNREACHABLE"
    lo, hi = MU_MIN, MU_MAX
    for _ in range(40):
        mid = 0.5 * (lo + hi)
        if first_passage_prob(mid, a0, b0) < p0:
            lo = mid
        else:
            hi = mid
        if (hi - lo) < 1e-7:
            break
    mu0 = 0.5 * (lo + hi)
    p_check = first_passage_prob(mu0, a0, b0)
    if abs(p_check - p0) > ANCHOR_PROB_TOL:
        return None, "ANCHOR_UNREACHABLE"
    return mu0, None


def live_win_color(p0: float, p_live: float, pl_dist: float) -> str:
    """Non-overlapping color rule in [0, 1] scale."""
    if pl_dist < 0.0:
        return "RED"
    if abs(p_live - p0) <= 0.005:
        return "NEUTRAL"
    if p_live > p0:
        return "GREEN"
    return "RED"


def weibull_survival_ratio_m15(t_bars: int, avg_tp_bars: float, avg_sl_bars: float) -> float:
    """Exact M15 ApplyTimeDecay() survivalRatio from ProbabilityEngine.mqh:714-760."""
    if t_bars <= 0 or (avg_tp_bars <= 0.0 and avg_sl_bars <= 0.0):
        return 1.0
    k_tp = 1.4
    k_sl = 0.75
    lambda_tp = avg_tp_bars if avg_tp_bars > 0.0 else avg_sl_bars * 2.0
    lambda_sl = avg_sl_bars if avg_sl_bars > 0.0 else lambda_tp / 3.0
    s_tp = math.exp(-((float(t_bars) / lambda_tp) ** k_tp))
    s_sl = math.exp(-((float(t_bars) / lambda_sl) ** k_sl))
    s_tp = max(0.05, min(1.0, s_tp))
    s_sl = max(0.05, min(1.0, s_sl))
    return math.sqrt(s_tp * s_sl)


def evaluate_signal_path_ohlc(
    bars: List[Bar],
    sig_idx: int,
    is_buy: bool,
    sl: float,
    tp1: float,
    spread_at_sig: Optional[float],
    horizon: int,
    persisted_tick_result: Optional[Tuple[str, int, str]] = None,
) -> Tuple[str, Optional[int], str, Optional[str]]:
    """
    Determine resolution outcome on a single forward `barIdx` axis.
    Window is [sig_idx + 1 .. sig_idx + horizon].
    Returns (state, resolve_bar_idx_or_None, source_tag, error_reason_or_None).
    States: LIVE_HIT_TP1, LIVE_HIT_SL, LIVE_EXPIRED, RIGHT_CENSORED, NA.
    """
    if persisted_tick_result is not None:
        return persisted_tick_result[0], persisted_tick_result[1], "TICK", None

    if not is_buy and (spread_at_sig is None or spread_at_sig <= 0.0):
        return "NA", None, "OHLC_REBUILT", "SPREAD_MISSING"

    end_idx = min(sig_idx + horizon, len(bars) - 1)
    for b in range(sig_idx + 1, end_idx + 1):
        bar = bars[b]
        if is_buy:
            hit_sl = bar.low <= sl
            hit_tp = bar.high >= tp1
        else:
            ask_h = bar.high + spread_at_sig  # type: ignore[operator]
            ask_l = bar.low + spread_at_sig   # type: ignore[operator]
            hit_sl = ask_h >= sl
            hit_tp = ask_l <= tp1
        # Conservative SL-first tie-break on OHLC bars
        if hit_sl:
            return "LIVE_HIT_SL", b, "OHLC_REBUILT", None
        if hit_tp:
            return "LIVE_HIT_TP1", b, "OHLC_REBUILT", None

    if len(bars) - 1 < sig_idx + horizon:
        return "RIGHT_CENSORED", None, "OHLC_REBUILT", None
    return "LIVE_EXPIRED", sig_idx + horizon, "OHLC_REBUILT", None


def evaluate_bar_h_with_live_ticks(
    is_buy: bool,
    sl: float,
    tp1: float,
    spread_at_sig: float,
    closed_bars_before_h: List[Tuple[float, float]],
    bar_h_ticks: List[Tuple[float, float]],
    bar_h1_ticks: List[Tuple[float, float]],
) -> Tuple[str, str]:
    """
    Boundary helper to verify bar H tick-order handling vs H+1 cutoff:
    `closed_bars_before_h`: list of (high, low) for sigIdx+1 .. sigIdx+H-1.
    `bar_h_ticks` / `bar_h1_ticks`: sequence of (bid, ask) ticks inside bar H and bar H+1.
    """
    for hi, lo in closed_bars_before_h:
        if is_buy:
            if lo <= sl:
                return "LIVE_HIT_SL", "OHLC_REBUILT"
            if hi >= tp1:
                return "LIVE_HIT_TP1", "OHLC_REBUILT"
        else:
            if hi + spread_at_sig >= sl:
                return "LIVE_HIT_SL", "OHLC_REBUILT"
            if lo + spread_at_sig <= tp1:
                return "LIVE_HIT_TP1", "OHLC_REBUILT"

    for bid, ask in bar_h_ticks:
        if is_buy:
            if bid <= sl:
                return "LIVE_HIT_SL", "TICK"
            if bid >= tp1:
                return "LIVE_HIT_TP1", "TICK"
        else:
            if ask >= sl:
                return "LIVE_HIT_SL", "TICK"
            if ask <= tp1:
                return "LIVE_HIT_TP1", "TICK"

    # Bar H closed without hitting either boundary -> EXPIRED; ignore bar H+1 ticks.
    _ = bar_h1_ticks
    return "LIVE_EXPIRED", "TICK"


def run_unit_tests() -> List[Tuple[str, bool, str]]:
    results: List[Tuple[str, bool, str]] = []

    def check(name: str, cond: bool, detail: str = "") -> None:
        results.append((name, cond, detail))

    # 1. Anchor 70% reachable + out-of-range 99.999% returns ANCHOR_UNREACHABLE
    mu70, err70 = solve_drift_for_prob(0.70, 1.0, 1.0)
    p70 = first_passage_prob(mu70, 1.0, 1.0) if mu70 is not None else -1.0
    check(
        "anchor_70pct_and_unreachable_bound",
        (err70 is None and mu70 is not None and abs(mu70 - 0.423649) < 1e-4 and abs(p70 - 0.70) < 1e-5)
        and solve_drift_for_prob(0.99999, 1.0, 1.0) == (None, "ANCHOR_UNREACHABLE"),
        f"mu70={mu70}, p70={p70:.6f}",
    )

    # 2. Extreme geometry stress (a=b=10000, mu=+/-0.00009) + continuity across |x|=1e-4
    p_pos = first_passage_prob(+0.00009, 10000.0, 10000.0)
    p_neg = first_passage_prob(-0.00009, 10000.0, 10000.0)
    p_below = first_passage_prob(0.999e-4 / 2.0, 0.5, 0.5)
    p_above = first_passage_prob(1.001e-4 / 2.0, 0.5, 0.5)
    check(
        "numerical_stability_large_ab_and_threshold",
        abs(p_pos - 0.858148935) < 1e-6 and abs(p_neg - 0.141851065) < 1e-6 and abs(p_above - p_below) < 1e-7,
        f"p_pos={p_pos:.6f}, p_neg={p_neg:.6f}, jump={abs(p_above - p_below):.2e}",
    )

    # 3. SELL Bid <= TP1 < Ask stays LIVE_OPEN; missing historical spread -> SPREAD_MISSING
    st_sell, tag_sell = evaluate_bar_h_with_live_ticks(
        is_buy=False,
        sl=3790.0,
        tp1=3770.0,
        spread_at_sig=0.20,
        closed_bars_before_h=[],
        bar_h_ticks=[(3769.95, 3770.15)],  # Bid <= TP1 (3770.0) < Ask (3770.15)
        bar_h1_ticks=[],
    )
    # Use small dummy bar path to verify SPREAD_MISSING
    dummy_bars = [
        Bar(0, "t0", 100, 101, 99, 100, 100, 100.1, 1.0, 0, 9, 100, 102, 98, 0.5),
        Bar(1, "t1", 100, 101, 97, 99, 99, 99.1, 1.0, 0, 0, None, None, None, None),
    ]
    miss_state, _, _, miss_err = evaluate_signal_path_ohlc(dummy_bars, 0, False, 102.0, 98.0, 0.0, 1)
    check(
        "sell_bid_ask_and_missing_spread",
        st_sell == "LIVE_EXPIRED"  # stayed open through tick (did not trigger HIT_TP1 on Bid<=TP1<Ask)
        and (miss_state == "NA" and miss_err == "SPREAD_MISSING"),
        f"sell_tick_end={st_sell}, miss={(miss_state, miss_err)}",
    )

    # 4. Bar H last tick TP1 -> LIVE_HIT_TP1; Bar H+1 first tick TP1 -> LIVE_EXPIRED
    st_h_last, _ = evaluate_bar_h_with_live_ticks(
        is_buy=True,
        sl=90.0,
        tp1=110.0,
        spread_at_sig=0.1,
        closed_bars_before_h=[(105.0, 95.0)],
        bar_h_ticks=[(102.0, 102.1), (110.0, 110.1)],
        bar_h1_ticks=[(90.0, 90.1)],
    )
    st_h1_first, _ = evaluate_bar_h_with_live_ticks(
        is_buy=True,
        sl=90.0,
        tp1=110.0,
        spread_at_sig=0.1,
        closed_bars_before_h=[(105.0, 95.0)],
        bar_h_ticks=[(102.0, 102.1), (108.0, 108.1)],
        bar_h1_ticks=[(110.5, 110.6)],
    )
    check(
        "bar_h_boundary_vs_h1_ignored",
        st_h_last == "LIVE_HIT_TP1" and st_h1_first == "LIVE_EXPIRED",
        f"h_last={st_h_last}, h1_first={st_h1_first}",
    )

    # 5a & 5b. Split reload tests: persisted TICK preserved vs no TICK -> OHLC_REBUILT SL-first
    ambig_bars = [
        Bar(0, "t0", 100, 101, 99, 100, 100, 100.1, 1.0, 9, 0, 100, 98, 102, 0.55),
        Bar(1, "t1", 100, 103, 97, 99, 99, 99.1, 1.0, 0, 0, None, None, None, None),
    ]
    res_tick = evaluate_signal_path_ohlc(
        ambig_bars, 0, True, 98.0, 102.0, 0.1, 1, persisted_tick_result=("LIVE_HIT_TP1", 1, "TICK")
    )
    res_ohlc = evaluate_signal_path_ohlc(ambig_bars, 0, True, 98.0, 102.0, 0.1, 1, persisted_tick_result=None)
    check(
        "reload_tick_preserved_and_ohlc_sl_first_split",
        res_tick[:3] == ("LIVE_HIT_TP1", 1, "TICK") and res_ohlc[:3] == ("LIVE_HIT_SL", 1, "OHLC_REBUILT"),
        f"tick={res_tick[:3]}, ohlc={res_ohlc[:3]}",
    )

    # 6. Non-overlapping color priority
    c_neu_up = live_win_color(0.55, 0.552, +1.0)
    c_neu_dn = live_win_color(0.55, 0.548, +1.0)
    c_loss = live_win_color(0.55, 0.560, -1.0)
    c_gain = live_win_color(0.55, 0.560, +1.0)
    c_drop = live_win_color(0.55, 0.540, +1.0)
    check(
        "color_priority_non_overlapping",
        c_neu_up == "NEUTRAL" and c_neu_dn == "NEUTRAL" and c_loss == "RED" and c_gain == "GREEN" and c_drop == "RED",
        f"colors={(c_neu_up, c_neu_dn, c_loss, c_gain, c_drop)}",
    )

    # 7. Geometry validation before abs
    check(
        "geometry_validation",
        validate_geometry(True, 100.0, 95.0, 105.0, 2.0)
        and not validate_geometry(True, 100.0, 105.0, 110.0, 2.0)
        and validate_geometry(False, 100.0, 105.0, 95.0, 2.0)
        and not validate_geometry(False, 100.0, 95.0, 90.0, 2.0),
        "checked BUY/SELL order",
    )

    # 8. Illustrative table numbers match V3.1
    mu55, _ = solve_drift_for_prob(0.55, 1.0, 1.0)
    assert mu55 is not None
    v2 = first_passage_prob(mu55 * 0.90, 1.7, 0.3) * 100.0
    v3 = first_passage_prob(mu55 * 0.90, 0.3, 1.7) * 100.0
    v4 = first_passage_prob(mu55 * 0.20, 1.0, 1.0) * 100.0
    mu42, _ = solve_drift_for_prob(0.42, 1.0, 1.0)
    assert mu42 is not None and mu42 < 0.0
    v5 = first_passage_prob(mu42, 1.0, 1.0) * 100.0  # asymmetric keeps mu42
    check(
        "table_worked_examples_v31",
        abs(v2 - 87.2028) < 1e-3 and abs(v3 - 17.3963) < 1e-3 and abs(v4 - 51.0032) < 1e-3 and abs(v5 - 42.0) < 1e-3,
        f"v2={v2:.4f}%, v3={v3:.4f}%, v4={v4:.4f}%, v5={v5:.4f}%",
    )

    # 9. Regression: BUY uses bar_obs.close (NOT next bar's bar_obs.bid)
    def make_buy_bars(next_bid: float) -> Tuple[List[Bar], List[SignalEvent]]:
        base_dt = datetime(2024, 1, 1, 0, 0)
        out_bars: List[Bar] = []
        for idx in range(5):
            ts = (base_dt + timedelta(minutes=15 * idx)).strftime("%Y.%m.%d %H:%M")
            b_val = next_bid if idx == 1 else 100.0
            out_bars.append(Bar(idx, ts, 100.0, 101.0, 99.0, 100.5 if idx == 1 else 100.0, b_val, b_val + 0.1, 2.0, 9 if idx == 0 else 0, 0, 100.0 if idx == 0 else None, 95.0 if idx == 0 else None, 105.0 if idx == 0 else None, 0.55 if idx == 0 else None))
        # Bar 2 hits TP1 cleanly
        out_bars[2].high = 106.0
        out_sigs = [SignalEvent(0, 0, out_bars[0].bar_time, True, 9, 100.0, 95.0, 105.0, 2.0, 0.1, 0.55)]
        return out_bars, out_sigs

    bars_b1, sigs_b1 = make_buy_bars(next_bid=100.5)
    bars_b2, sigs_b2 = make_buy_bars(next_bid=104.2)  # huge change in next bar's BID only
    res_b1 = evaluate_bars_and_signals("B1", bars_b1, sigs_b1, horizon=4)
    res_b2 = evaluate_bars_and_signals("B2", bars_b2, sigs_b2, horizon=4)
    o1 = res_b1["slices"][1]["obs"][0]
    o2 = res_b2["slices"][1]["obs"][0]
    exp_p_base_close = (100.5 - 95.0) / (105.0 - 95.0)
    check(
        "buy_uses_close_not_next_bar_bid",
        o1.p_base == o2.p_base == exp_p_base_close
        and o1.p_asym == o2.p_asym
        and o1.p_const == o2.p_const,
        f"p_base={o1.p_base:.4f} (exp {exp_p_base_close:.4f}), p_asym_diff={abs(o1.p_asym - o2.p_asym):.1e}",
    )

    # 10. Regression: Timeout & PRICE_MISSING tracked independently of missing p0 forecast
    to_bars: List[Bar] = []
    base_dt_to = datetime(2024, 1, 1, 0, 0)
    for idx in range(65):
        ts = (base_dt_to + timedelta(minutes=15 * idx)).strftime("%Y.%m.%d %H:%M")
        to_bars.append(Bar(idx, ts, 100.0, 101.0, 99.0, 100.0, 100.0, 100.1, 2.0, 9 if idx in (0, 1) else 0, 0, 100.0 if idx == 0 else None, 95.0 if idx == 0 else None, 105.0 if idx == 0 else None, None))
    to_sigs = [
        SignalEvent(0, 0, to_bars[0].bar_time, True, 9, 100.0, 95.0, 105.0, 2.0, 0.1, None),   # valid geom, stays open 60 bars, missing p0
        SignalEvent(1, 1, to_bars[1].bar_time, True, 9, None, None, None, 2.0, 0.1, 0.55),     # missing price levels
    ]
    res_to = evaluate_bars_and_signals("TO_TEST", to_bars, to_sigs, horizon=M15_HORIZON)
    s1_to = res_to["slices"][1]
    check(
        "timeout_counted_independently_of_missing_forecast",
        s1_to["n_open_at_t"] == 1
        and s1_to["n_full_h"] == 1
        and s1_to["n_timeout"] == 1
        and s1_to["timeout_rate"] == 1.0
        and s1_to["na_counts"]["FORECAST_MISSING"] == 1
        and s1_to["na_counts"]["PRICE_MISSING"] == 1
        and s1_to["n_res"] == 0,
        f"timeout={s1_to['n_timeout']}/{s1_to['n_full_h']}, na={s1_to['na_counts']}",
    )

    # 11. Regression: Calibration buckets pair W and A on the exact same signal IDs
    pair_obs = [
        SliceObservation(sig_id=10, y=1, p_base=0.50, p_asym=0.65, p_const=0.65),
        SliceObservation(sig_id=11, y=0, p_base=0.55, p_asym=0.75, p_const=0.75),
    ]
    paired_w = compute_calibration_buckets(pair_obs, "B")
    bucket_60_80 = [b for b in paired_w if b["bucket"] == "60-80%"][0]
    bucket_40_60 = [b for b in paired_w if b["bucket"] == "40-60%"][0]
    check(
        "calibration_buckets_paired_same_ids",
        bucket_60_80["n"] == 2
        and abs(bucket_60_80["mean_pred"] - 0.70) < 1e-9
        and abs(bucket_60_80["mean_pred_base"] - 0.525) < 1e-9
        and abs(bucket_60_80["actual_tp1"] - 0.50) < 1e-9
        and bucket_40_60["n"] == 0,
        f"b60_80={bucket_60_80}",
    )

    # 12. Regression: Validation insufficient N / empty slices never divide by zero and block winner selection
    empty_slices = {
        t: {
            "obs": [], "n_open_at_t": 0, "n_full_h": 0, "n_res": 0, "n_tp": 0, "n_sl": 0,
            "n_timeout": 0, "timeout_rate": math.nan, "n_right_censored": 0,
            "na_counts": {"FORECAST_MISSING": 0, "SPREAD_MISSING": 0, "PRICE_MISSING": 0, "INVALID_GEOMETRY": 0, "ANCHOR_UNREACHABLE": 0},
            "bs_base": math.nan, "bs_asym": math.nan, "bs_const": math.nan,
            "ci_asym": (math.nan, math.nan, math.nan), "ci_const": (math.nan, math.nan, math.nan),
        }
        for t in SLICES
    }
    mock_empty = {
        "name": "ValEmpty", "csv_path": "val.csv", "n_bars": 100, "n_signals": 0,
        "start_time": "2024.01.01 00:00", "end_time": "2024.01.02 00:00",
        "start_dt": datetime(2024, 1, 1), "end_dt": datetime(2024, 1, 2),
        "slices": empty_slices,
    }
    mock_test_ok = {
        "name": "TestOk", "csv_path": "test.csv", "n_bars": 100, "n_signals": 0,
        "start_time": "2025.01.01 00:00", "end_time": "2025.01.02 00:00",
        "start_dt": datetime(2025, 1, 1), "end_dt": datetime(2025, 1, 2),
        "slices": empty_slices,
    }
    partial_slices = {t: dict(empty_slices[t]) for t in SLICES}
    for t in (1, 3):
        partial_slices[t] = dict(empty_slices[t], n_res=35, bs_base=0.25, bs_asym=0.24, bs_const=0.26, ci_asym=(-0.01, -0.02, 0.0), ci_const=(0.01, 0.0, 0.02))
    partial_slices[5] = dict(empty_slices[5], n_res=10, bs_base=0.25, bs_asym=0.24, bs_const=0.26, ci_asym=(-0.01, -0.02, 0.0), ci_const=(0.01, 0.0, 0.02))
    mock_partial = dict(mock_empty, slices=partial_slices)
    rep_empty, pass_empty = format_report([], mock_empty, mock_test_ok)
    rep_partial, pass_partial = format_report([], mock_partial, mock_test_ok)
    check(
        "validation_insufficient_n_blocks_winner_selection",
        (not pass_empty) and ("INSUFFICIENT_N" in rep_empty)
        and (not pass_partial) and ("INSUFFICIENT_N" in rep_partial)
        and ("Chọn duy nhất" not in rep_partial),
        f"empty_pass={pass_empty}, partial_pass={pass_partial}",
    )

    # 13. Regression: Split disjointness + non-monotonic CSV timestamp rejection
    overlap_err = False
    try:
        validate_split_disjoint(
            {"csv_path": "a.csv", "start_time": "2024.01.01 00:00", "end_time": "2025.01.05 00:00", "start_dt": datetime(2024, 1, 1), "end_dt": datetime(2025, 1, 5)},
            {"csv_path": "b.csv", "start_time": "2025.01.01 00:00", "end_time": "2025.02.01 00:00", "start_dt": datetime(2025, 1, 1), "end_dt": datetime(2025, 2, 1)},
        )
    except ValueError:
        overlap_err = True

    same_path_err = False
    try:
        validate_split_disjoint(
            {"csv_path": __file__, "start_time": "2024.01.01 00:00", "end_time": "2024.02.01 00:00", "start_dt": datetime(2024, 1, 1), "end_dt": datetime(2024, 2, 1)},
            {"csv_path": __file__, "start_time": "2025.01.01 00:00", "end_time": "2025.02.01 00:00", "start_dt": datetime(2025, 1, 1), "end_dt": datetime(2025, 2, 1)},
        )
    except ValueError:
        same_path_err = True

    non_mono_err = False
    with tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, encoding="utf-8", newline="") as tf:
        tf_path = tf.name
        tf.write("BAR_TIME,OPEN,HIGH,LOW,CLOSE,TICK_TIME,BID,ASK,BUY_CASE,SELL_CASE,ENTRY,SL,TP1,TP2,TP3,REC_LEVEL,CONFIDENCE,EV,RISK_PCT,PROB_TP1,PROB_SL,PROB_N,SIGNALS_READ\n")
        tf.write("2024.01.01 00:15,100,101,99,100,2024.01.01 00:30,100,100.1,0,0,,,,,,,,,,,,,1\n")
        tf.write("2024.01.01 00:00,100,101,99,100,2024.01.01 00:15,100,100.1,0,0,,,,,,,,,,,,,1\n")
    try:
        load_bars_and_signals(tf_path)
    except ValueError:
        non_mono_err = True
    finally:
        Path(tf_path).unlink(missing_ok=True)

    check(
        "split_validation_rejects_overlap_and_non_monotonic",
        overlap_err and same_path_err and non_mono_err,
        f"overlap={overlap_err}, same_path={same_path_err}, non_mono={non_mono_err}",
    )

    return results


def parse_bar_time(s: str) -> datetime:
    val = s.strip()
    if not val:
        raise ValueError("Empty BAR_TIME")
    for fmt in ("%Y.%m.%d %H:%M", "%Y.%m.%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S"):
        try:
            return datetime.strptime(val, fmt)
        except ValueError:
            pass
    try:
        return datetime.fromisoformat(val)
    except ValueError as exc:
        raise ValueError(f"Unrecognized BAR_TIME format: {val!r}") from exc


def parse_float(val: str) -> Optional[float]:
    v = val.strip()
    if not v:
        return None
    f = float(v)
    return f if math.isfinite(f) else None


def load_bars_and_signals(csv_path: str) -> Tuple[List[Bar], List[SignalEvent]]:
    raw_rows = []
    with open(csv_path, "r", newline="", encoding="utf-8", errors="ignore") as f:
        reader = csv.DictReader(f)
        for row in reader:
            raw_rows.append(row)

    if not raw_rows:
        raise ValueError(f"CSV has no data rows: {csv_path}")

    bars: List[Bar] = []
    signals: List[SignalEvent] = []
    trs: List[float] = []
    atr_window = 14
    prev_close: Optional[float] = None
    atr_sma: Optional[float] = None
    prev_dt: Optional[datetime] = None

    for idx, r in enumerate(raw_rows):
        bar_time_str = r["BAR_TIME"].strip()
        bar_dt = parse_bar_time(bar_time_str)
        if prev_dt is not None and bar_dt <= prev_dt:
            raise ValueError(
                f"Non-monotonic BAR_TIME in {csv_path} at row {idx}: {bar_time_str!r} <= previous {bars[-1].bar_time!r}"
            )
        prev_dt = bar_dt

        op = float(r["OPEN"])
        hi = float(r["HIGH"])
        lo = float(r["LOW"])
        cl = float(r["CLOSE"])
        bid = parse_float(r["BID"])
        ask = parse_float(r["ASK"])
        bid_v = bid if bid is not None else cl
        ask_v = ask if ask is not None else cl

        if prev_close is None:
            tr = hi - lo
        else:
            tr = max(hi - lo, abs(hi - prev_close), abs(lo - prev_close))
        trs.append(tr)
        if len(trs) < atr_window:
            atr_cur = sum(trs) / len(trs)
        elif len(trs) == atr_window:
            atr_sma = sum(trs) / atr_window
            atr_cur = atr_sma
        else:
            atr_sma = ((atr_sma * (atr_window - 1)) + tr) / atr_window  # type: ignore[operator]
            atr_cur = atr_sma
        prev_close = cl

        b_case = int(float(r["BUY_CASE"])) if r["BUY_CASE"].strip() else 0
        s_case = int(float(r["SELL_CASE"])) if r["SELL_CASE"].strip() else 0
        en = parse_float(r["ENTRY"])
        sl = parse_float(r["SL"])
        tp1 = parse_float(r["TP1"])
        prob_tp1 = parse_float(r["PROB_TP1"])

        bar = Bar(
            bar_idx=idx,
            bar_time=bar_time_str,
            open=op,
            high=hi,
            low=lo,
            close=cl,
            bid=bid_v,
            ask=ask_v,
            atr14=atr_cur,
            buy_case=b_case,
            sell_case=s_case,
            entry=en,
            sl=sl,
            tp1=tp1,
            prob_tp1=prob_tp1,
        )
        bars.append(bar)

        has_sig = (b_case > 0 or s_case > 0) and r["SIGNALS_READ"].strip() == "1"
        if has_sig:
            is_buy = b_case > 0
            case_num = b_case if is_buy else s_case
            spr = max(0.0, ask_v - bid_v)
            p0 = (prob_tp1 / 100.0) if (prob_tp1 is not None and 0.0 < prob_tp1 < 100.0) else None
            signals.append(
                SignalEvent(
                    sig_id=len(signals),
                    sig_idx=idx,
                    sig_time=bar.bar_time,
                    is_buy=is_buy,
                    case_num=case_num,
                    entry=en,
                    sl=sl,
                    tp1=tp1,
                    atr=atr_cur,
                    spread_at_signal=spr,
                    p0=p0,
                )
            )
    return bars, signals


@dataclass
class SliceObservation:
    sig_id: int
    y: int  # 1 = HIT_TP1, 0 = HIT_SL
    p_base: float
    p_asym: float
    p_const: float


def paired_brier_bootstrap(diffs: List[float], n_boot: int = 2000, seed: int = 42) -> Tuple[float, float, float]:
    if not diffs:
        return math.nan, math.nan, math.nan
    mean_d = sum(diffs) / len(diffs)
    rng = random.Random(seed)
    n = len(diffs)
    boots: List[float] = []
    for _ in range(n_boot):
        s = 0.0
        for _ in range(n):
            s += diffs[rng.randrange(n)]
        boots.append(s / n)
    boots.sort()
    lo = boots[int(0.025 * n_boot)]
    hi = boots[int(0.975 * n_boot)]
    return mean_d, lo, hi


def evaluate_bars_and_signals(
    name: str,
    bars: List[Bar],
    signals: List[SignalEvent],
    csv_path: str = "",
    horizon: int = M15_HORIZON,
) -> Dict:
    if not bars:
        raise ValueError(f"Dataset {name} has zero bars")
    start_dt = parse_bar_time(bars[0].bar_time)
    end_dt = parse_bar_time(bars[-1].bar_time)
    prev_dt = start_dt
    for b in bars[1:]:
        cur_dt = parse_bar_time(b.bar_time)
        if cur_dt <= prev_dt:
            raise ValueError(f"Non-monotonic bar time in {name}: {b.bar_time!r}")
        prev_dt = cur_dt

    # First pass: resolve true outcome independently of forecast availability
    sig_resolutions: List[Tuple[str, Optional[int], Optional[str]]] = []
    for sig in signals:
        if sig.entry is None or sig.sl is None or sig.tp1 is None:
            sig_resolutions.append(("NA", None, "PRICE_MISSING"))
            continue
        if not validate_geometry(sig.is_buy, sig.entry, sig.sl, sig.tp1, sig.atr):
            sig_resolutions.append(("NA", None, "INVALID_GEOMETRY"))
            continue
        st, r_idx, _, err = evaluate_signal_path_ohlc(
            bars, sig.sig_idx, sig.is_buy, sig.sl, sig.tp1, sig.spread_at_signal, horizon
        )
        sig_resolutions.append((st, r_idx, err))

    slice_data: Dict[int, Dict] = {}
    for t in SLICES:
        obs_list: List[SliceObservation] = []
        n_eligible_open_full_h = 0
        n_open_at_t = 0
        n_hit_tp_res = 0
        n_hit_sl_res = 0
        n_timeout = 0
        n_right_censored = 0
        na_counts: Dict[str, int] = {
            "FORECAST_MISSING": 0,
            "SPREAD_MISSING": 0,
            "PRICE_MISSING": 0,
            "INVALID_GEOMETRY": 0,
            "ANCHOR_UNREACHABLE": 0,
        }

        for i, sig in enumerate(signals):
            obs_idx = sig.sig_idx + t
            if obs_idx >= len(bars):
                continue

            res_state, res_idx, res_err = sig_resolutions[i]
            if res_state == "NA":
                if res_err in na_counts:
                    na_counts[res_err] += 1
                continue

            # Must still be LIVE_OPEN at the end of bar sig_idx + t
            if res_idx is not None and res_idx <= obs_idx:
                continue

            n_open_at_t += 1

            # 1. Count outcome eligibility BEFORE runtime price-level / forecast filters
            if res_state == "RIGHT_CENSORED":
                n_right_censored += 1
            else:
                n_eligible_open_full_h += 1
                if res_state == "LIVE_EXPIRED":
                    n_timeout += 1

            # 2. Check probability-scoring eligibility (including for LIVE_EXPIRED / RC so N/A is accurate)
            assert sig.entry is not None and sig.sl is not None and sig.tp1 is not None
            if not validate_geometry(sig.is_buy, sig.entry, sig.sl, sig.tp1, sig.atr):
                na_counts["INVALID_GEOMETRY"] += 1
                continue

            bar_obs = bars[obs_idx]
            # BUY uses bar_obs.close (NOT bar_obs.bid, which belongs to next bar's first tick in ResearchLogBar)
            cur_price = bar_obs.close if sig.is_buy else (bar_obs.close + sig.spread_at_signal)
            if sig.is_buy and not (sig.sl < cur_price < sig.tp1):
                na_counts["INVALID_GEOMETRY"] += 1
                continue
            if not sig.is_buy and not (sig.tp1 < cur_price < sig.sl):
                na_counts["INVALID_GEOMETRY"] += 1
                continue

            a0 = abs(sig.entry - sig.sl) / sig.atr
            b0 = abs(sig.tp1 - sig.entry) / sig.atr
            mu0, mu_err = solve_drift_for_prob(sig.p0, a0, b0)
            if mu0 is None:
                if mu_err in na_counts:
                    na_counts[mu_err] += 1
                continue

            if res_state == "LIVE_HIT_TP1":
                y = 1
                n_hit_tp_res += 1
            elif res_state == "LIVE_HIT_SL":
                y = 0
                n_hit_sl_res += 1
            else:
                # LIVE_EXPIRED or RIGHT_CENSORED already accounted above; excluded from binary Brier y in {0, 1}
                continue

            # Causal avgBarsToTP1 / avgBarsToSL from strictly prior resolved signals
            prior_tp_btr: List[int] = []
            prior_sl_btr: List[int] = []
            for j in range(i):
                p_st, p_r_idx, _ = sig_resolutions[j]
                if p_r_idx is not None and p_r_idx <= sig.sig_idx:
                    btr = p_r_idx - signals[j].sig_idx
                    if p_st == "LIVE_HIT_TP1":
                        prior_tp_btr.append(btr)
                    elif p_st == "LIVE_HIT_SL":
                        prior_sl_btr.append(btr)

            if prior_tp_btr:
                avg_tp = sum(prior_tp_btr) / len(prior_tp_btr)
            else:
                avg_tp = max(2.0, b0 * b0)
            if prior_sl_btr:
                avg_sl = sum(prior_sl_btr) / len(prior_sl_btr)
            else:
                avg_sl = max(2.0, a0 * a0)

            d_sl = abs(cur_price - sig.sl)
            d_tp = abs(sig.tp1 - cur_price)
            a = d_sl / sig.atr
            b = d_tp / sig.atr

            p_base = d_sl / (d_sl + d_tp)
            surv = weibull_survival_ratio_m15(t, avg_tp, avg_sl)
            mu_asym = mu0 * surv if mu0 > 0.0 else mu0
            p_asym = first_passage_prob(mu_asym, a, b)
            p_const = first_passage_prob(mu0, a, b)

            obs_list.append(
                SliceObservation(
                    sig_id=sig.sig_id,
                    y=y,
                    p_base=p_base,
                    p_asym=p_asym,
                    p_const=p_const,
                )
            )

        n_res = len(obs_list)
        if n_res > 0:
            bs_base = sum((o.p_base - o.y) ** 2 for o in obs_list) / n_res
            bs_asym = sum((o.p_asym - o.y) ** 2 for o in obs_list) / n_res
            bs_const = sum((o.p_const - o.y) ** 2 for o in obs_list) / n_res
            d_asym = [(o.p_asym - o.y) ** 2 - (o.p_base - o.y) ** 2 for o in obs_list]
            d_const = [(o.p_const - o.y) ** 2 - (o.p_base - o.y) ** 2 for o in obs_list]
            ci_asym = paired_brier_bootstrap(d_asym)
            ci_const = paired_brier_bootstrap(d_const)
        else:
            bs_base = bs_asym = bs_const = math.nan
            ci_asym = ci_const = (math.nan, math.nan, math.nan)

        timeout_rate = (n_timeout / n_eligible_open_full_h) if n_eligible_open_full_h > 0 else math.nan
        slice_data[t] = {
            "obs": obs_list,
            "n_open_at_t": n_open_at_t,
            "n_full_h": n_eligible_open_full_h,
            "n_res": n_res,
            "n_tp": n_hit_tp_res,
            "n_sl": n_hit_sl_res,
            "n_timeout": n_timeout,
            "timeout_rate": timeout_rate,
            "n_right_censored": n_right_censored,
            "na_counts": na_counts,
            "bs_base": bs_base,
            "bs_asym": bs_asym,
            "bs_const": bs_const,
            "ci_asym": ci_asym,
            "ci_const": ci_const,
        }

    return {
        "name": name,
        "csv_path": csv_path,
        "start_time": bars[0].bar_time,
        "end_time": bars[-1].bar_time,
        "start_dt": start_dt,
        "end_dt": end_dt,
        "n_bars": len(bars),
        "n_signals": len(signals),
        "slices": slice_data,
    }


def evaluate_dataset(name: str, csv_path: str, horizon: int = M15_HORIZON) -> Dict:
    bars, signals = load_bars_and_signals(csv_path)
    return evaluate_bars_and_signals(name, bars, signals, csv_path=csv_path, horizon=horizon)


def validate_split_disjoint(val_res: Dict, test_res: Dict) -> None:
    vp = val_res.get("csv_path", "")
    tp = test_res.get("csv_path", "")
    if vp and tp and Path(vp).resolve() == Path(tp).resolve():
        raise ValueError(f"Validation and Test CSV point to the same file: {vp}")
    if val_res["end_dt"] >= test_res["start_dt"]:
        raise ValueError(
            f"Validation time range ({val_res['start_time']} .. {val_res['end_time']}) overlaps or "
            f"does not precede Test time range ({test_res['start_time']} .. {test_res['end_time']})"
        )


def compute_calibration_buckets(obs_list: List[SliceObservation], variant: str) -> List[Dict]:
    edges = [(0.0, 0.2), (0.2, 0.4), (0.4, 0.6), (0.6, 0.8), (0.8, 1.00001)]
    labels = ["0-20%", "20-40%", "40-60%", "60-80%", "80-100%"]

    def prob_for(o: SliceObservation) -> float:
        if variant == "B":
            return o.p_asym
        if variant == "C":
            return o.p_const
        return o.p_base

    out = []
    for (lo, hi), lbl in zip(edges, labels):
        sub = [o for o in obs_list if lo <= prob_for(o) < hi]
        n = len(sub)
        if n > 0:
            mean_p = sum(prob_for(o) for o in sub) / n
            emp_wr = sum(o.y for o in sub) / n
            mean_base = sum(o.p_base for o in sub) / n
        else:
            mean_p = math.nan
            emp_wr = math.nan
            mean_base = math.nan
        out.append(
            {
                "bucket": lbl,
                "n": n,
                "mean_pred": mean_p,
                "actual_tp1": emp_wr,
                "mean_pred_base": mean_base,
            }
        )
    return out


def _fmt_float(val: float, fmt: str = ".5f") -> str:
    return "—" if math.isnan(val) else format(val, fmt)


def _fmt_ci(ci: Tuple[float, float, float]) -> str:
    if any(math.isnan(v) for v in ci):
        return "—"
    return f"{ci[0]:+.5f} [{ci[1]:+.5f}, {ci[2]:+.5f}]"


def _fmt_pct(val: float) -> str:
    return "—" if math.isnan(val) else f"{val * 100.0:.1f}%"


def _src_label(res: Dict) -> str:
    cp = res.get("csv_path", "")
    return Path(cp).name if cp else "<in-memory>"


def format_report(unit_results: List[Tuple[str, bool, str]], val_res: Dict, test_res: Dict) -> Tuple[str, bool]:
    lines: List[str] = []
    val_label = _src_label(val_res)
    test_label = _src_label(test_res)
    lines.append("# Báo cáo kiểm định offline V3.1 — `Live Win%` (`TP1 est.`)\n")
    lines.append(
        f"- **Dataset Validation:** `{val_label}` "
        f"(`{val_res['start_time']}` .. `{val_res['end_time']}`, {val_res['n_bars']} bars, {val_res['n_signals']} signals)"
    )
    lines.append(
        f"- **Dataset Test:** `{test_label}` "
        f"(`{test_res['start_time']}` .. `{test_res['end_time']}`, {test_res['n_bars']} bars, {test_res['n_signals']} signals)"
    )
    lines.append(f"- **Horizon `H`:** `{M15_HORIZON}` bars (M15); slices `t = {list(SLICES)}`")
    lines.append(
        "- **Lưu ý phạm vi xác minh:** Bản chạy lại sau khi sửa bug code review trên `{test_label}` là "
        "**kiểm tra lại hậu sửa lỗi trên tập đã xem** (không phải tập OOS mới hoàn toàn); "
        "bài test `reload_tick_preserved_and_ohlc_sl_first_split` xác nhận ưu tiên tuple `TICK` trong Python — "
        "vẫn cần test tích hợp khôi phục kết quả khi reload trên MT4 trước bất kỳ phát hành Dashboard nào.\n".format(
            test_label=test_label
        )
    )

    lines.append("## 1. Unit Tests biên bắt buộc\n")
    lines.append("| Test | Kết quả | Chi tiết |")
    lines.append("|---|---|---|")
    all_unit_ok = True
    for name, ok, detail in unit_results:
        if not ok:
            all_unit_ok = False
        lines.append(f"| `{name}` | **{'PASS' if ok else 'FAIL'}** | `{detail}` |")
    lines.append("")

    # Step 2: Model selection on Validation primary slices t in {1, 3, 5}
    low_val_slices = [t for t in PRIMARY_SLICES if val_res["slices"][t]["n_res"] < MIN_N_PER_SLICE]
    val_primary_ok = len(low_val_slices) == 0

    lines.append("## 2. Validation — Chọn mô hình (A vs B vs C)\n")
    lines.append("| t | N_res | N_TO (TO%) | N/A | BS(A) Baseline | BS(B) Asym | ΔBS(B-A) [95% CI] | BS(C) Const | ΔBS(C-A) [95% CI] |")
    lines.append("|---|---|---|---|---|---|---|---|---|")
    for t in SLICES:
        s = val_res["slices"][t]
        na_tot = sum(s["na_counts"].values())
        lines.append(
            f"| `t={t}` | {s['n_res']} | {s['n_timeout']} ({_fmt_pct(s['timeout_rate'])}) | {na_tot} | "
            f"{_fmt_float(s['bs_base'])} | {_fmt_float(s['bs_asym'])} | {_fmt_ci(s['ci_asym'])} | "
            f"{_fmt_float(s['bs_const'])} | {_fmt_ci(s['ci_const'])} |"
        )

    if not val_primary_ok:
        lines.append(
            f"\n- **Trạng thái Validation (`t ∈ {list(PRIMARY_SLICES)}`):** **`INSUFFICIENT_N`** — "
            f"các lát chính thiếu mẫu (`< {MIN_N_PER_SLICE}`): `{low_val_slices}`. "
            f"Không chọn `W` để tránh chọn mô hình trên lát khuyết hoặc chia cho 0.\n"
            f"- **KẾT LUẬN TỔNG THỂ (Duyệt lên Dashboard?): `FAIL` (`INSUFFICIENT_N` trên Validation)**\n"
        )
        return "\n".join(lines) + "\n", False

    val_b_deltas = [val_res["slices"][t]["ci_asym"][0] for t in PRIMARY_SLICES]
    val_c_deltas = [val_res["slices"][t]["ci_const"][0] for t in PRIMARY_SLICES]
    mean_val_b = sum(val_b_deltas) / len(val_b_deltas)
    mean_val_c = sum(val_c_deltas) / len(val_c_deltas)
    winner = "B" if mean_val_b <= mean_val_c else "C"
    winner_name = "(B) Asymmetric decay" if winner == "B" else "(C) Constant drift"

    lines.append(
        f"\n- **Mean ΔBS (t=1,3,5) trên Validation (`{val_label}`):** `(B) = {mean_val_b:+.6f}` vs `(C) = {mean_val_c:+.6f}` "
        f"→ **Chọn duy nhất `{winner_name}`** đưa sang Test (`{test_label}`).\n"
    )

    # Step 3: Paired comparison of Winner vs Baseline (A) on Test dataset
    lines.append(f"## 3. Test (`{test_label}`) — Đối chiếu `{winner_name}` vs `(A) Baseline`\n")
    lines.append("| t | N_res (TP/SL) | N_TO (TO%) | RC | N/A | BS(A) Baseline | BS(W) | ΔBS(W-A) [95% CI] | Trạng thái mẫu |")
    lines.append("|---|---|---|---|---|---|---|---|---|")
    primary_deltas: List[float] = []
    min_n_ok = True
    primary_deg_ok = True
    near_h_ok = True

    for t in SLICES:
        s = test_res["slices"][t]
        bs_w = s["bs_asym"] if winner == "B" else s["bs_const"]
        ci_w = s["ci_asym"] if winner == "B" else s["ci_const"]
        na_tot = sum(s["na_counts"].values())
        samp_flag = "OK" if s["n_res"] >= MIN_N_PER_SLICE else "INSUFFICIENT_N"
        if s["n_res"] < MIN_N_PER_SLICE:
            min_n_ok = False
        if t in PRIMARY_SLICES:
            if not math.isnan(ci_w[0]):
                primary_deltas.append(ci_w[0])
                if ci_w[0] > 0.005:
                    primary_deg_ok = False
            else:
                primary_deg_ok = False
        if t == NEAR_HORIZON_SLICE:
            if math.isnan(ci_w[0]) or ci_w[0] > 0.010:
                near_h_ok = False
        lines.append(
            f"| `t={t}` | {s['n_res']} ({s['n_tp']}/{s['n_sl']}) | {s['n_timeout']} ({_fmt_pct(s['timeout_rate'])}) | "
            f"{s['n_right_censored']} | {na_tot} | {_fmt_float(s['bs_base'])} | {_fmt_float(bs_w)} | "
            f"{_fmt_ci(ci_w)} | {samp_flag} |"
        )

    if len(primary_deltas) == len(PRIMARY_SLICES):
        mean_oos_primary = sum(primary_deltas) / len(primary_deltas)
        mean_ok = mean_oos_primary <= 0.0
    else:
        mean_oos_primary = math.nan
        mean_ok = False

    overall_pass = all_unit_ok and min_n_ok and mean_ok and primary_deg_ok and near_h_ok

    # N/A breakdown at t=1 on both splits
    v1 = val_res["slices"][1]
    s1 = test_res["slices"][1]
    lines.append(f"\n- **Chi tiết N/A trên Validation (`t=1`):** `{v1['na_counts']}`")
    lines.append(f"- **Chi tiết N/A trên Test (`t=1`):** `{s1['na_counts']}`")
    lines.append(
        f"- **Kết quả theo tiêu chí pre-registered:**\n"
        f"  1. Unit tests: **{'PASS' if all_unit_ok else 'FAIL'}**\n"
        f"  2. Sample size >= {MIN_N_PER_SLICE}/slice: **{'PASS' if min_n_ok else 'FAIL'}**\n"
        f"  3. Mean ΔBS trên `t ∈ {{1,3,5}}`: **`{_fmt_float(mean_oos_primary, '+.6f')}`** (yêu cầu `<= 0.0`) → **{'PASS' if mean_ok else 'FAIL'}**\n"
        f"  4. Không lát chính nào tệ hơn `+0.005`: **{'PASS' if primary_deg_ok else 'FAIL'}**\n"
        f"  5. Lát sát hạn `t={NEAR_HORIZON_SLICE}` không tệ hơn `+0.010`: **{'PASS' if near_h_ok else 'FAIL'}**\n"
        f"- **KẾT LUẬN TỔNG THỂ (Duyệt lên Dashboard?): `{'PASS' if overall_pass else 'FAIL'}`**\n"
    )

    lines.append(f"## 4. Calibration theo nhóm xác suất (Test `{test_label}`)\n")
    for t in PRIMARY_SLICES:
        s = test_res["slices"][t]
        lines.append(f"### Tuổi nến `t = {t}` (`N_res = {s['n_res']}`)")
        lines.append("#### Bảng ghép cặp theo bucket của `W` (cùng danh sách ID tín hiệu trong từng bucket)")
        lines.append("| Bucket (theo `W`) | N | Dự báo TB (`W`) | Hit-rate TP1 thực tế | Dự báo TB `(A)` [cùng nhóm ID] |")
        lines.append("|---|---|---|---|---|")
        b_w = compute_calibration_buckets(s["obs"], winner)
        for rw in b_w:
            lines.append(
                f"| `{rw['bucket']}` | {rw['n']} | {_fmt_pct(rw['mean_pred'])} | "
                f"{_fmt_pct(rw['actual_tp1'])} | {_fmt_pct(rw['mean_pred_base'])} |"
            )
        lines.append("\n#### Bảng calibration độc lập của `(A) Baseline`")
        lines.append("| Bucket (theo `A`) | N | Dự báo TB `(A)` | Hit-rate TP1 thực tế |")
        lines.append("|---|---|---|---|")
        b_a = compute_calibration_buckets(s["obs"], "A")
        for ra in b_a:
            lines.append(
                f"| `{ra['bucket']}` | {ra['n']} | {_fmt_pct(ra['mean_pred'])} | {_fmt_pct(ra['actual_tp1'])} |"
            )
        lines.append("")

    # Diagnostic appendix only (not used for selection)
    other = "C" if winner == "B" else "B"
    other_name = "(C) Constant drift" if other == "C" else "(B) Asymmetric decay"
    lines.append(f"## 5. Phụ lục chẩn đoán (không dùng để chọn lại): `{other_name}` trên `{test_label}`\n")
    lines.append("| t | BS(Other) | ΔBS(Other-A) |")
    lines.append("|---|---|---|")
    for t in SLICES:
        s = test_res["slices"][t]
        bs_o = s["bs_const"] if other == "C" else s["bs_asym"]
        d_o = s["ci_const"][0] if other == "C" else s["ci_asym"][0]
        lines.append(f"| `t={t}` | {_fmt_float(bs_o)} | {_fmt_float(d_o, '+.5f')} |")

    return "\n".join(lines) + "\n", overall_pass


def main() -> int:
    parser = argparse.ArgumentParser(description="Offline replay validator for QuantEdge Live Win% V3.1")
    parser.add_argument("--val-csv", default=DEFAULT_VAL_CSV, help="Validation bars CSV")
    parser.add_argument("--test-csv", default=DEFAULT_TEST_CSV, help="Out-of-sample test bars CSV")
    parser.add_argument("--report-out", default="", help="Optional markdown report path")
    parser.add_argument("--unit-tests-only", action="store_true", help="Run only unit tests")
    args = parser.parse_args()

    unit_results = run_unit_tests()
    failed = [r for r in unit_results if not r[1]]
    for name, ok, detail in unit_results:
        print(f"[UNIT {'PASS' if ok else 'FAIL'}] {name}: {detail}")
    if failed:
        return 1
    if args.unit_tests_only:
        return 0

    try:
        val_res = evaluate_dataset("Validation", args.val_csv, M15_HORIZON)
        test_res = evaluate_dataset("Test", args.test_csv, M15_HORIZON)
        validate_split_disjoint(val_res, test_res)
    except ValueError as exc:
        print(f"[ERROR] Invalid dataset split/input: {exc}", file=sys.stderr)
        return 1

    report_md, overall_pass = format_report(unit_results, val_res, test_res)

    if args.report_out:
        out_p = Path(args.report_out)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(report_md, encoding="utf-8")
        print(f"\nReport saved -> {out_p}")

    print("\n" + report_md)
    return 0 if overall_pass else 2


if __name__ == "__main__":
    sys.exit(main())
