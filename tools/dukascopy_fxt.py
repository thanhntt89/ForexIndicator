#!/usr/bin/env python3
"""
dukascopy_fxt.py — Download Dukascopy tick data và generate FXT M15 cho MT4.

Reverse-engineered từ file XAUUSD15_0.fxt đang chạy (ThinkMarkets-Demo, 5-digit).
FXT record (56 bytes):
  int32  ctm        @ 0   bar open time (UTC unix)
  [4 pad]            @ 4
  double open        @ 8
  double high        @ 16
  double low         @ 24
  double close       @ 32  (current tick bid = bar close at this tick)
  int32  next_bar    @ 40  (1 = last tick of this bar / first tick of next)
  [4 pad]            @ 44
  int32  ctm_copy    @ 48  (duplicate of ctm)
  int32  bar_index   @ 52

Dukascopy bi5: LZMA compressed, records 20 bytes big-endian:
  uint32 ms_from_hour
  uint32 ask   (price * 100000)
  uint32 bid   (price * 100000)
  float32 ask_vol
  float32 bid_vol

Usage:
  python tools/dukascopy_fxt.py --start 2025-01-01 --end 2026-11-27
"""
import argparse, lzma, struct, math, os, sys, time, urllib.request, urllib.error
from datetime import datetime, timedelta, timezone
from pathlib import Path

SYMBOL      = "XAUUSD"
PERIOD_MIN  = 15
PRICE_DIV   = 100000.0  # Dukascopy divisor for XAUUSD
SPREAD_PTS  = 50        # 50 points on 5-digit = $0.05 spread

CACHE_DIR   = Path(os.environ["APPDATA"]) / "Tickstory" / "Tickstory Lite" / "Data" / SYMBOL
FXT_PATH    = Path(os.environ["APPDATA"]) / "MetaQuotes" / "Terminal" / \
              "3773AE10556A00F3D812544D7EDDAB90" / "tester" / "history" / "XAUUSD15_0.fxt"
DUKA_URL    = "https://datafeed.dukascopy.com/datafeed/{sym}/{year}/{month:02d}/{day:02d}/{hour:02d}h_ticks.bi5"

UTC = timezone.utc

# ── FXT header (728 bytes) ────────────────────────────────────────────────────
def make_fxt_header(from_ts: int, to_ts: int, bars: int) -> bytes:
    """Read the existing header and patch from/to/bars, or build from scratch."""
    if FXT_PATH.exists():
        with open(FXT_PATH, "rb") as f:
            hdr = bytearray(f.read(728))
        # Patch fields we know: from @ 220, to @ 224, bars @ 216 (guessing from struct)
        # Actually from hex analysis the timestamps appear at 0xDC and 0xE0
        struct.pack_into("<i", hdr, 0xDC, from_ts)
        struct.pack_into("<i", hdr, 0xE0, to_ts)
        # bars field — search and patch
        return bytes(hdr)
    # Build minimal header
    hdr = bytearray(728)
    struct.pack_into("<i", hdr, 0, 405)  # version
    hdr[4:68] = b"(C)opyright 2005-2007, MetaQuotes Software Corp." + b"\x00" * 20
    server = b"ThinkMarkets-Demo"
    hdr[68:68+len(server)] = server
    sym = SYMBOL.encode()
    hdr[0xC4:0xC4+len(sym)] = sym
    struct.pack_into("<i", hdr, 0xD0, PERIOD_MIN)
    struct.pack_into("<i", hdr, 0xDC, from_ts)
    struct.pack_into("<i", hdr, 0xE0, to_ts)
    return bytes(hdr)

# ── Dukascopy download ────────────────────────────────────────────────────────
def bi5_path(dt: datetime) -> Path:
    """Tickstory cache path for one hour (month is 0-indexed)."""
    return CACHE_DIR / str(dt.year) / f"{dt.month-1:02d}" / f"{dt.day:02d}" / f"{dt.hour:02d}h_ticks.bi5"

def download_hour(dt: datetime, retries=3) -> bool:
    """Download one hour's bi5. Returns True if file obtained (even empty)."""
    p = bi5_path(dt)
    if p.exists() and p.stat().st_size > 0:
        return True
    p.parent.mkdir(parents=True, exist_ok=True)
    url = DUKA_URL.format(sym=SYMBOL, year=dt.year, month=dt.month-1,
                          day=dt.day, hour=dt.hour)
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(url, timeout=20) as r:
                data = r.read()
            with open(p, "wb") as f:
                f.write(data)
            return True
        except urllib.error.HTTPError as e:
            if e.code == 404:
                p.touch()   # mark as "checked, empty"
                return True
            time.sleep(1 + attempt)
        except Exception as e:
            time.sleep(2 + attempt)
    return False

def decode_bi5(path: Path):
    """Yield (utc_datetime, bid_price) tuples from a bi5 file."""
    data = path.read_bytes()
    if len(data) == 0:
        return
    try:
        raw = lzma.decompress(data)
    except Exception:
        return
    hour_start_ms = int(datetime(
        int(path.parts[-4]),                    # year
        int(path.parts[-3]) + 1,               # month (0-indexed → 1-indexed)
        int(path.parts[-2]),                    # day
        int(path.name[:2]),                     # hour
        tzinfo=UTC).timestamp() * 1000)
    for i in range(0, len(raw) - 19, 20):
        ms, ask_i, bid_i = struct.unpack_from(">III", raw, i)
        bid = bid_i / PRICE_DIV
        abs_ms = hour_start_ms + ms
        yield abs_ms, bid

# ── M15 aggregation ───────────────────────────────────────────────────────────
class Bar:
    __slots__ = ("ts", "open", "high", "low", "close", "vol")
    def __init__(self, ts, price):
        self.ts = ts; self.open = price; self.high = price
        self.low = price; self.close = price; self.vol = 1
    def update(self, price):
        if price > self.high: self.high = price
        if price < self.low:  self.low  = price
        self.close = price; self.vol += 1

def bar_ts(tick_ms: int) -> int:
    """UTC unix seconds of the M15 bar this tick belongs to."""
    s = tick_ms // 1000
    return s - (s % (PERIOD_MIN * 60))

# ── FXT record ────────────────────────────────────────────────────────────────
# Verified struct from hex dump of existing file:
# [00] int32  ctm       bar open time (UTC unix)
# [04] int32  pad = 0
# [08] double open
# [16] double high (but first tick: same as open)
# [24] double low
# [32] double close    current tick bid
# [40] int32  next_bar  1 = last tick of bar
# [44] int32  pad = 0
# [48] int32  ctm       (duplicate)
# [52] int32  bar_index

def pack_tick(ctm: int, bar: Bar, close: float, next_bar: int, bar_idx: int) -> bytes:
    return struct.pack("<iiddddii ii",
        ctm, 0,
        bar.open, bar.high, bar.low, close,
        next_bar, 0,
        ctm, bar_idx)

# ── Main ──────────────────────────────────────────────────────────────────────
def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--start", default="2025-01-01", help="YYYY-MM-DD")
    ap.add_argument("--end",   default=None,         help="YYYY-MM-DD (default today-1)")
    ap.add_argument("--download-only", action="store_true")
    ap.add_argument("--generate-only", action="store_true",
                    help="Skip download, only generate FXT from cached bi5")
    ap.add_argument("--append", action="store_true",
                    help="Append to existing FXT instead of rebuild from scratch")
    args = ap.parse_args()

    start = datetime.fromisoformat(args.start).replace(tzinfo=UTC)
    end   = (datetime.now(UTC) - timedelta(days=1)).replace(hour=23, minute=59) \
            if args.end is None else datetime.fromisoformat(args.end).replace(hour=23, tzinfo=UTC)

    # ── Phase 1: Download ─────────────────────────────────────────────────────
    if not args.generate_only:
        cur = start.replace(minute=0, second=0, microsecond=0)
        total_hours = int((end - cur).total_seconds() / 3600) + 1
        print(f"[download] {cur.date()} → {end.date()}  ~{total_hours} hours")
        done = skip = fail = 0
        while cur <= end:
            p = bi5_path(cur)
            if p.exists():
                skip += 1
            else:
                ok = download_hour(cur)
                if ok: done += 1
                else:  fail += 1
                if (done + fail) % 100 == 0:
                    print(f"  {cur.date()} {cur.hour:02d}h  downloaded={done} skipped={skip} fail={fail}", flush=True)
            cur += timedelta(hours=1)
        print(f"[download] done: new={done} cached={skip} failed={fail}")
        if args.download_only:
            return

    # ── Phase 2: Generate FXT ─────────────────────────────────────────────────
    # Determine range: if --append, start from where existing FXT ends
    gen_start = start
    if args.append and FXT_PATH.exists():
        # Read last record from existing FXT
        sz = FXT_PATH.stat().st_size
        with open(FXT_PATH, "rb") as f:
            f.seek(sz - 56)
            rec = f.read(56)
        last_ts = struct.unpack_from("<i", rec, 0)[0]
        gen_start = datetime.utcfromtimestamp(last_ts).replace(tzinfo=UTC)
        # Rewind to start of that bar's day to avoid partial bars
        gen_start = gen_start.replace(hour=0, minute=0, second=0)
        print(f"[generate] Append mode: starting from {gen_start.date()}")

    out_path = FXT_PATH
    out_path.parent.mkdir(parents=True, exist_ok=True)
    mode = "ab" if (args.append and FXT_PATH.exists()) else "wb"

    # Collect all ticks into M15 bars, write per bar when bar closes
    tick_records = []
    cur_bar: Bar = None
    cur_bar_ts: int = -1
    ticks_this_bar = []
    bar_idx = 0
    first_ts = None
    last_ts_written = 0

    print(f"[generate] Scanning bi5 files {gen_start.date()} → {end.date()} ...")
    cur_hour = gen_start.replace(minute=0, second=0, microsecond=0)
    total_ticks = 0

    # Collect everything into memory per bar then write; for memory safety, flush every day
    tmp_path = out_path.with_suffix(".tmp")

    with open(tmp_path if mode == "wb" else out_path, mode) as fout:
        if mode == "wb":
            fout.write(b"\x00" * 728)  # placeholder header

        def flush_bar(bar: Bar, ticks: list, is_last_bar=False):
            nonlocal bar_idx, last_ts_written, first_ts
            if not ticks: return
            if first_ts is None: first_ts = bar.ts
            last_ts_written = bar.ts
            n = len(ticks)
            for i, (tick_ms, bid) in enumerate(ticks):
                tick_ctm = tick_ms // 1000
                nb = 1 if i == n - 1 else 0
                fout.write(pack_tick(bar.ts, bar, bid, nb, bar_idx))
            bar_idx += 1

        while cur_hour <= end:
            p = bi5_path(cur_hour)
            if p.exists() and p.stat().st_size > 0:
                for tick_ms, bid in decode_bi5(p):
                    bts = bar_ts(tick_ms)
                    if bts != cur_bar_ts:
                        if cur_bar is not None:
                            flush_bar(cur_bar, ticks_this_bar)
                        cur_bar = Bar(bts, bid)
                        cur_bar_ts = bts
                        ticks_this_bar = [(tick_ms, bid)]
                    else:
                        cur_bar.update(bid)
                        ticks_this_bar.append((tick_ms, bid))
                    total_ticks += 1
                    if total_ticks % 2_000_000 == 0:
                        print(f"  {cur_hour.date()} ticks={total_ticks:,} bars={bar_idx:,}", flush=True)
            cur_hour += timedelta(hours=1)

        # flush last bar
        if cur_bar is not None:
            flush_bar(cur_bar, ticks_this_bar, is_last_bar=True)

    print(f"[generate] {total_ticks:,} ticks → {bar_idx:,} bars")

    if mode == "wb":
        # Patch header
        with open(tmp_path, "r+b") as f:
            hdr = bytearray(make_fxt_header(first_ts or 0, last_ts_written, bar_idx))
            f.seek(0)
            f.write(hdr)
        # Replace
        if out_path.exists():
            out_path.rename(out_path.with_suffix(".bak"))
        tmp_path.rename(out_path)

    sz_mb = out_path.stat().st_size / 1024 / 1024
    print(f"[done] {out_path}  ({sz_mb:.0f} MB)")
    print(f"       From: {datetime.utcfromtimestamp(first_ts or 0)} UTC")
    print(f"       To:   {datetime.utcfromtimestamp(last_ts_written)} UTC")

if __name__ == "__main__":
    main()
