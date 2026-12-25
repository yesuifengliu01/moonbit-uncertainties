#!/usr/bin/env python3
"""Build and run the standalone external public-package consumer (`examples/public_consumer`)
inside an isolated `moon work` workspace across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {"_build", ".git", ".mooncakes", "__pycache__", "node_modules"}


def copy_tree(src: Path, dst: Path) -> None:
    def ignore(directory, names):
        return [n for n in names if n in SKIP]

    shutil.copytree(src, dst, ignore=ignore)


def run_cmd(cmd, cwd: Path, env: dict) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command {cmd} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="uncertainties-pub-consumer-") as td:
        ws = Path(td)
        product = ws / "product"
        receiver = ws / "receiver"
        copy_tree(ROOT, product)
        shutil.copytree(ROOT / "examples" / "public_consumer", receiver)
        nested = product / "examples" / "public_consumer"
        if nested.exists():
            shutil.rmtree(nested)

        env = os.environ.copy()
        run_cmd(["moon", "work", "init", "./product", "./receiver"], ws, env)
        env["MOON_WORK"] = str((ws / "moon.work").resolve())

        results = {}
        for target in ("js", "wasm-gc", "native"):
            run_cmd(["moon", "-C", str(receiver), "check", "--target", target, "--deny-warn"], ws, env)
            out = run_cmd(["moon", "-C", str(receiver), "run", ".", "--target", target], ws, env)
            lines = [ln.strip() for ln in out.splitlines() if ln.strip().startswith("{")]
            assert lines, f"No JSON output from public_consumer on {target}:\n{out}"
            payload = json.loads(lines[-1])
            assert payload["ok"] is True, f"public_consumer ok=False on {target}: {payload}"
            assert payload["certified"] is True
            assert payload["cancel_sub_std"] == 0.0
            assert payload["cancel_div_std"] == 0.0
            assert payload["g_short"] == "9.81(5)"
            assert payload["budget_entries"] == 2
            assert payload["svg_bytes"] > 500
            results[target] = payload
            print(
                f"  PASS public_consumer [{target:7s}] | g={payload['g_short']} "
                f"| corr_sum_std={payload['corr_sum_std']:.6f} | svg={payload['svg_bytes']}B"
            )

        # Verify strict cross-backend parity across JS, Wasm-GC, and Native
        base = results["js"]
        for t in ("wasm-gc", "native"):
            cur = results[t]
            for k in ("g_short", "g_latex", "budget_entries", "certified", "cancel_sub_std", "cancel_div_std"):
                assert cur[k] == base[k], f"Cross-backend mismatch on {k}: js={base[k]} vs {t}={cur[k]}"
            for fk in ("g_nominal", "g_std_dev", "corr_sum_std", "special_nominal", "special_std", "fit_slope_nominal", "pred_std"):
                assert abs(cur[fk] - base[fk]) < 1e-12, f"Cross-backend float drift on {fk}: js={base[fk]} vs {t}={cur[fk]}"

    print("PASS Standalone public-package consumer verified on JS, Wasm-GC, and Native!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
