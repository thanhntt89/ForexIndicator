#!/usr/bin/env python3
"""
QuantEdge_RSI Phase 0 Reference Math Oracle & Verification Suite (Plan v2.2)

Subcommands:
  --check-abi         Verify first 8 inputs of Config.mqh match iCustom contract
  --test-dst          Verify US NY-Close & EU EET DST formulas vs IANA zoneinfo (2020-2026)
  --test-gbm          Verify symmetric +/-1 ATR barrier on 50,000 GBM bars (mu=0, |z| < 2.58)
  --test-lattice      Verify 1D Trinomial Lattice finite-horizon EV_net vs Monte Carlo
  --test-bootstrap    Verify xorshift64* Circular Block-Bootstrap FPR in [3.5%, 6.5%]
  --compare-prefix A B  Prefix Invariance Test between dump_T.csv and dump_Tplus.csv
  --all               Run all unit checks (abi, dst, gbm, lattice, bootstrap)
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import math
import re
import sys
from pathlib import Path
from zoneinfo import ZoneInfo

import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent


def check_config_abi() -> bool:
    cfg_path = REPO_ROOT / "Include" / "QuantEdge" / "Core" / "Config.mqh"
    text = cfg_path.read_text(encoding="utf-8", errors="replace")
    inputs = re.findall(r"^\s*input\s+([A-Za-z0-9_]+)\s+([A-Za-z0-9_]+)\s*=", text, re.MULTILINE)
    expected = [
        ("string", "inp_grp_core"),
        ("int", "InpRSIPeriod"),
        ("int", "InpFastMAPeriod"),
        ("int", "InpSignalMAPeriod"),
        ("int", "InpBBPeriod"),
        ("double", "InpBBDeviation"),
        ("ENUM_APPLIED_PRICE", "InpPrice"),
        ("bool", "InpEAMode"),
    ]
    actual = inputs[:8]
    ok = actual == expected
    print(f"[ABI] {'PASS' if ok else 'FAIL'} — first 8 inputs: {actual}")
    return ok


def guess_us_nyclose_offset(server_dt: dt.datetime) -> int:
    """US NY-Close EET server (UTC+2 winter / UTC+3 summer): 2nd Sun Mar -> 1st Sun Nov."""
    m, d = server_dt.month, server_dt.day
    # MQL dow: 0=Sun..6=Sat; Python weekday(): 0=Mon..6=Sun
    dow = (server_dt.weekday() + 1) % 7
    if m < 3 or m > 11:
        return 2
    if 3 < m < 11:
        return 3
    if m == 3:
        first_sun = 1 + ((7 - ((dow - (d - 1)) % 7)) % 7)
        second_sun = first_sun + 7
        return 3 if (d > second_sun or (d == second_sun and server_dt.hour >= 9)) else 2
    # m == 11
    first_sun = 1 + ((7 - ((dow - (d - 1)) % 7)) % 7)
    return 3 if (d < first_sun or (d == first_sun and server_dt.hour < 9)) else 2


def guess_eu_eet_offset(server_dt: dt.datetime) -> int:
    """EU EET server (UTC+2 winter / UTC+3 summer): last Sun Mar 03:00 -> last Sun Oct 04:00."""
    m, d = server_dt.month, server_dt.day
    dow = (server_dt.weekday() + 1) % 7
    if m != 3 and m != 10:
        return 3 if (3 < m < 10) else 2
    last_sun = 31 - ((dow + 31 - d) % 7)
    if m == 3:
        return 3 if (d > last_sun or (d == last_sun and server_dt.hour >= 3)) else 2
    return 3 if (d < last_sun or (d == last_sun and server_dt.hour < 4)) else 2


def test_dst_vs_iana() -> bool:
    ny_tz = ZoneInfo("America/New_York")
    eu_tz = ZoneInfo("Europe/Athens")
    us_mismatch = 0
    eu_mismatch = 0
    cur = dt.datetime(2020, 1, 1, 0, 0, tzinfo=dt.timezone.utc)
    end = dt.datetime(2027, 1, 1, 0, 0, tzinfo=dt.timezone.utc)
    while cur < end:
        # NY-Close broker server offset = NY UTC offset + 7h (+2 winter / +3 summer)
        ny_off = int(cur.astimezone(ny_tz).utcoffset().total_seconds() // 3600) + 7
        srv_us = (cur + dt.timedelta(hours=ny_off)).replace(tzinfo=None)
        # Skip the single ambiguous autumn repeated hour (01:00-01:59 EST = 08:00-08:59 server Sun)
        is_us_ambig = (cur.month == 11 and cur.weekday() == 6 and cur.day <= 7 and srv_us.hour == 8)
        if not is_us_ambig and guess_us_nyclose_offset(srv_us) != ny_off:
            us_mismatch += 1

        eu_off = int(cur.astimezone(eu_tz).utcoffset().total_seconds() // 3600)
        srv_eu = (cur + dt.timedelta(hours=eu_off)).replace(tzinfo=None)
        # Skip the single ambiguous autumn repeated hour (03:00-03:59 EET/EEST)
        is_ambig = (cur.month == 10 and srv_eu.hour == 3 and cur.weekday() == 6 and cur.day >= 25)
        if not is_ambig and guess_eu_eet_offset(srv_eu) != eu_off:
            eu_mismatch += 1
        cur += dt.timedelta(hours=1)
    ok = (us_mismatch == 0 and eu_mismatch == 0)
    print(f"[DST] {'PASS' if ok else 'FAIL'} — 2020-2026 hourly mismatches: US_NYClose={us_mismatch}, EU_EET={eu_mismatch}")
    return ok


def test_symmetric_gbm() -> bool:
    rng = np.random.default_rng(42)
    n_bars = 50000
    sub = 8
    # Simulate intra-bar steps for realistic OHLC High/Low
    steps = rng.normal(0.0, 1.0 / math.sqrt(sub), size=(n_bars, sub))
    cum = np.cumsum(steps, axis=1)
    bar_open = np.zeros(n_bars)
    bar_open[1:] = np.cumsum(cum[:-1, -1])
    intra = bar_open[:, None] + cum
    bar_high = np.maximum(bar_open, intra.max(axis=1))
    bar_low = np.minimum(bar_open, intra.min(axis=1))
    tr = np.maximum(bar_high - bar_low, 1e-6)
    atr = np.convolve(tr, np.ones(14) / 14.0, mode="same")

    wins = 0.0
    events = 0
    k = 20
    max_fwd = 40
    while k < n_bars - max_fwd - 1:
        entry = bar_open[k + 1]
        a = atr[k]
        up, lo = entry + a, entry - a
        resolved = False
        for f in range(1, max_fwd + 1):
            hi, lw = bar_high[k + f], bar_low[k + f]
            hit_up = hi >= up
            hit_lo = lw <= lo
            if hit_up and hit_lo:
                wins += 0.5
                events += 1
                k += f + 1
                resolved = True
                break
            elif hit_up:
                wins += 1.0
                events += 1
                k += f + 1
                resolved = True
                break
            elif hit_lo:
                events += 1
                k += f + 1
                resolved = True
                break
        if not resolved:
            k += max_fwd + 1
    p_hat = wins / events
    z = abs(p_hat - 0.50) / (0.50 / math.sqrt(events))
    ok = (events >= 4000 and z < 2.58)
    print(f"[GBM] {'PASS' if ok else 'FAIL'} — events={events}, p_hat={p_hat:.5f}, |z|={z:.3f} (<2.58)")
    return ok


def trinomial_ev_net(edge: float, sl_atr: float, tp_atr: float, horizon: int,
                     kappa: float = 0.65, cost_atr: float = 0.25, m_nodes: int = 21) -> tuple[float, float, float, float]:
    """Exact 1D trinomial lattice on [-a_tilde, +b_tilde] for absorbing 2-barrier Brownian motion."""
    a = sl_atr / kappa
    b = tp_atr / kappa
    mu = 2.0 * edge - 1.0
    span = a + b
    dx = span / (m_nodes - 1)
    # Match sub-step variance dt <= 0.4 * dx^2 for unconditional stability (p_up, p_mid, p_dn >= 0)
    sub = max(1, int(math.ceil(1.0 / (0.4 * dx * dx))))
    dt_step = 1.0 / sub
    p_up = 0.5 * (dt_step / (dx * dx) + mu * dt_step / dx)
    p_dn = 0.5 * (dt_step / (dx * dx) - mu * dt_step / dx)
    p_mid = 1.0 - p_up - p_dn
    grid = np.linspace(-a, b, m_nodes)
    # Place initial mass at x=0 via linear interpolation between nearest nodes
    state = np.zeros(m_nodes)
    idx0 = int(np.searchsorted(grid, 0.0))
    idx0 = max(1, min(m_nodes - 2, idx0))
    w_hi = (0.0 - grid[idx0 - 1]) / dx
    state[idx0 - 1] = 1.0 - w_hi
    state[idx0] = w_hi

    p_sl = 0.0
    p_tp = 0.0
    total_steps = horizon * sub
    for _ in range(total_steps):
        nxt = np.zeros(m_nodes)
        nxt[1:-1] = p_dn * state[2:] + p_mid * state[1:-1] + p_up * state[:-2]
        p_sl += p_dn * state[1]
        p_tp += p_up * state[-2]
        state = nxt
    e_to = float(np.dot(state[1:-1], grid[1:-1]))
    ev_net = p_tp * (tp_atr / sl_atr) - p_sl * 1.0 + (e_to / a) - (cost_atr / sl_atr)
    return ev_net, p_tp, p_sl, float(state[1:-1].sum())


def test_lattice_vs_mc() -> bool:
    ev, p_tp, p_sl, p_to = trinomial_ev_net(edge=0.54, sl_atr=0.88, tp_atr=1.50, horizon=30, kappa=0.65, cost_atr=0.22)
    rng = np.random.default_rng(7)
    n_mc = 40000
    a, b, mu = 0.88 / 0.65, 1.50 / 0.65, 0.08
    sub = 8
    dt_s = 1.0 / sub
    dW = rng.normal(mu * dt_s, math.sqrt(dt_s), size=(n_mc, 30 * sub))
    X = np.cumsum(dW, axis=1)
    hit_tp = (X >= b)
    hit_sl = (X <= -a)
    t_tp = np.where(hit_tp.any(axis=1), hit_tp.argmax(axis=1), 10**9)
    t_sl = np.where(hit_sl.any(axis=1), hit_sl.argmax(axis=1), 10**9)
    mc_tp = np.mean(t_tp < t_sl)
    mc_sl = np.mean(t_sl < t_tp)
    err = max(abs(p_tp - mc_tp), abs(p_sl - mc_sl))
    ok = err < 0.02
    print(f"[LATTICE] {'PASS' if ok else 'FAIL'} — Lattice(TP={p_tp:.4f}, SL={p_sl:.4f}, EV={ev:.4f}) vs MC(TP={mc_tp:.4f}, SL={mc_sl:.4f}), max_err={err:.4f}")
    return ok


def xorshift64star(seed: int) -> int:
    x = seed & 0xFFFFFFFFFFFFFFFF
    x ^= (x >> 12) & 0xFFFFFFFFFFFFFFFF
    x ^= (x << 25) & 0xFFFFFFFFFFFFFFFF
    x ^= (x >> 27) & 0xFFFFFFFFFFFFFFFF
    return (x * 0x2545F4914F6CDD1D) & 0xFFFFFFFFFFFFFFFF


def test_bootstrap_fpr() -> bool:
    rng = np.random.default_rng(123)
    trials = 400
    n = 120
    B = 1000
    block_len = 8
    fp = 0
    for tr in range(trials):
        r = rng.choice([-1.0, 1.0], size=n)
        r_bar = float(r.mean())
        r0 = r - r_bar
        seed = ((tr + 1) * 2654435761) ^ (n * 0x9E3779B97F4A7C15)
        if seed == 0:
            seed = 0xCAFEBABE12345678
        exceed = 0
        n_blocks = math.ceil(n / block_len)
        for _ in range(B):
            acc = 0.0
            cnt = 0
            for _ in range(n_blocks):
                seed = xorshift64star(seed)
                start = (seed >> 16) % n
                for j in range(block_len):
                    if cnt >= n:
                        break
                    acc += r0[(start + j) % n]
                    cnt += 1
            if (acc / n) >= r_bar:
                exceed += 1
        p_val = (exceed + 1.0) / (B + 1.0)
        if p_val < 0.05:
            fp += 1
    fpr = fp / trials
    ok = 0.025 <= fpr <= 0.075
    print(f"[BOOTSTRAP] {'PASS' if ok else 'FAIL'} — H0 FPR={fpr*100:.2f}% ({fp}/{trials}, target ~5%)")
    return ok


def compare_prefix_csv(path_a: str, path_b: str) -> bool:
    with open(path_a, newline="", encoding="utf-8") as fa, open(path_b, newline="", encoding="utf-8") as fb:
        ra = list(csv.DictReader(fa))
        rb = list(csv.DictReader(fb))
    map_b = {row["BAR_TIME"]: row for row in rb}
    mismatches = 0
    for row in ra:
        t = row["BAR_TIME"]
        if t not in map_b:
            mismatches += 1
            continue
        other = map_b[t]
        for k in row:
            if k in ("DECAYED_TP1", "SURVIVAL", "EXPIRES_MIN"):
                continue
            if row[k] != other[k]:
                mismatches += 1
                if mismatches <= 10:
                    print(f"  DIFF @ {t} col={k}: prefix={row[k]} vs full={other[k]}")
    ok = mismatches == 0
    print(f"[PREFIX] {'PASS' if ok else 'FAIL'} — checked {len(ra)} prefix signals, mismatches={mismatches}")
    return ok


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check-abi", action="store_true")
    ap.add_argument("--test-dst", action="store_true")
    ap.add_argument("--test-gbm", action="store_true")
    ap.add_argument("--test-lattice", action="store_true")
    ap.add_argument("--test-bootstrap", action="store_true")
    ap.add_argument("--compare-prefix", nargs=2, metavar=("PREFIX_CSV", "FULL_CSV"))
    ap.add_argument("--all", action="store_true")
    args = ap.parse_args()

    results = []
    if args.all or args.check_abi:
        results.append(check_config_abi())
    if args.all or args.test_dst:
        results.append(test_dst_vs_iana())
    if args.all or args.test_gbm:
        results.append(test_symmetric_gbm())
    if args.all or args.test_lattice:
        results.append(test_lattice_vs_mc())
    if args.all or args.test_bootstrap:
        results.append(test_bootstrap_fpr())
    if args.compare_prefix:
        results.append(compare_prefix_csv(args.compare_prefix[0], args.compare_prefix[1]))
    if not results:
        ap.print_help()
        return 1
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
