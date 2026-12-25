#!/usr/bin/env python3
"""Measure Release end-to-end execution latency of `cmd/audit_suite` across JS, Wasm-GC, and Native."""

from __future__ import annotations

import json
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def bench(name: str, cmd: list[str], runs: int = 7) -> float:
    times = []
    for _ in range(runs):
        t0 = time.perf_counter()
        proc = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True, encoding="utf-8", check=True)
        dt_ms = (time.perf_counter() - t0) * 1000.0
        assert json.loads(proc.stdout)["ok"] is True
        times.append(dt_ms)
    times.sort()
    median = times[len(times) // 2]
    print(f"  {name:8s}: median={median:6.2f} ms (min={times[0]:.2f} ms, max={times[-1]:.2f} ms, runs={runs})")
    return median


def main() -> int:
    js_bin = ROOT / "_build" / "js" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.js"
    wasm_bin = ROOT / "_build" / "wasm-gc" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.wasm"
    native_exe = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.exe"
    native_plain = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite"
    native_bin = native_exe if native_exe.exists() else native_plain

    print("Release end-to-end latency for cmd/audit_suite (29 umath/pow oracle cases + physics + 3x3 nonlinear + WLS + det3 + audit):")
    bench("js", ["node", str(js_bin)])
    bench("wasm-gc", ["moonrun", str(wasm_bin)])
    bench("native", [str(native_bin)])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
