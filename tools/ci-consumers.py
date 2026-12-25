#!/usr/bin/env python3
"""Production CLI contract & boundary test suite for tools/uncertainties.cjs (25+ real process checks)."""

from __future__ import annotations

import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "uncertainties.cjs"
EX = ROOT / "examples"


def run_cli(args, cwd: Path = ROOT, stdin_bytes: bytes | None = None):
    proc = subprocess.run(
        ["node", str(CLI), *args],
        cwd=str(cwd),
        input=stdin_bytes,
        capture_output=True,
    )
    return (
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace"),
        proc.stderr.decode("utf-8", errors="replace"),
    )


def main() -> int:
    checks = 0

    # 1. --help exits 0
    rc, out, _ = run_cli(["--help"])
    assert rc == 0 and "moonbit.uncertainties.v1" in out and "--stdin" in out and "--exclusive" in out
    checks += 1

    # 2. parse shorthand scientific notation
    rc, out, _ = run_cli(["parse", "1.23(4)e-5"])
    assert rc == 0
    p1 = json.loads(out)
    assert p1["ok"] is True and p1["schema"] == "moonbit.uncertainties.v1"
    assert abs(p1["value"]["nominal_value"] - 1.23e-5) < 1e-18
    assert abs(p1["value"]["std_dev"] - 4e-7) < 1e-18
    assert p1["value"]["format_short"] == "1.23(4)e-5"
    checks += 1

    # 3. parse plain number (default zero error) vs --implicit (1-ULP error)
    rc, out, _ = run_cli(["parse", "1.23"])
    assert rc == 0 and json.loads(out)["value"]["std_dev"] == 0.0
    checks += 1

    rc, out, _ = run_cli(["parse", "--implicit", "1.23"])
    assert rc == 0 and abs(json.loads(out)["value"]["std_dev"] - 0.01) < 1e-15
    checks += 1

    # 4. parse malformed string exits 2 with schema
    rc, out, _ = run_cli(["parse", "1.23(-4)"])
    assert rc == 2
    p_bad = json.loads(out)
    assert p_bad["ok"] is False and p_bad["schema"] == "moonbit.uncertainties.v1"
    checks += 1

    # 5. format default PDG, --sig 2, --sci, --fixed
    rc, out, _ = run_cli(["format", "1.23e-5", "4e-7"])
    assert rc == 0
    f1 = json.loads(out)
    assert f1["pm"] == "(1.23 +/- 0.04)e-5" and f1["short"] == "1.23(4)e-5"
    assert f1["latex"] == r"(1.23 \pm 0.04) \times 10^{-5}"
    checks += 1

    rc, out, _ = run_cli(["format", "--sig", "2", "--fixed", "1.23", "0.04"])
    assert rc == 0
    f2 = json.loads(out)
    assert f2["pm"] == "1.230 +/- 0.040" and f2["short"] == "1.230(40)"
    checks += 1

    # 6. format negative std_dev exits 2
    rc, out, _ = run_cli(["format", "1.0", "-0.1"])
    assert rc == 2 and json.loads(out)["ok"] is False
    checks += 1

    # 7. eval all 3 example specs
    for ex_name in ("pendulum.json", "snell.json", "regression_corr.json"):
        rc, out, _ = run_cli(["eval", str(EX / ex_name)])
        assert rc == 0
        ev = json.loads(out)
        assert ev["ok"] is True and ev["schema"] == "moonbit.uncertainties.v1"
        assert ev["audit"]["certified"] is True
        checks += 1

    with tempfile.TemporaryDirectory() as td:
        tdp = Path(td)

        # 8. eval via --stdin - with leading UTF-8 BOM
        raw_pend = (EX / "pendulum.json").read_bytes()
        rc, out, _ = run_cli(["eval", "--stdin", "-"], stdin_bytes=b"\xef\xbb\xbf" + raw_pend)
        assert rc == 0 and json.loads(out)["audit"]["certified"] is True
        checks += 1

        # 9. eval via --stdin with omitted '-'
        rc, out, _ = run_cli(["eval", "--stdin"], stdin_bytes=raw_pend)
        assert rc == 0 and json.loads(out)["results"][2]["std_dev"] == 0.0
        checks += 1

        # 10. empty stdin rejected with exit 2
        rc, _, err = run_cli(["eval", "--stdin", "-"], stdin_bytes=b"")
        assert rc == 2 and "Empty stdin" in err
        checks += 1

        # 11. invalid UTF-8 rejected with exit 2
        rc, _, err = run_cli(["eval", "--stdin", "-"], stdin_bytes=b"{\xff\xfe}")
        assert rc == 2 and "Invalid UTF-8" in err
        checks += 1

        # 12. --out + --exclusive atomic publish succeeds once, refuses overwrite second time
        out_json = tdp / "pend_out.json"
        rc, out, _ = run_cli(["eval", "--out", str(out_json), "--exclusive", str(EX / "pendulum.json")])
        assert rc == 0 and out_json.is_file()
        assert json.loads(out_json.read_text(encoding="utf-8")) == json.loads(out)
        checks += 1

        rc2, _, err2 = run_cli(["eval", "--out", str(out_json), "--exclusive", str(EX / "pendulum.json")])
        assert rc2 == 2 and "exclusive publish" in err2
        checks += 1

        # 13. budget command with explicit expression name
        rc, out, _ = run_cli(["budget", str(EX / "pendulum.json"), "g_corrected"])
        assert rc == 0
        bg = json.loads(out)
        assert bg["ok"] is True and bg["target"] == "g_corrected"
        assert bg["budget"]["entries"][0]["label"] == "stopwatch_period"
        checks += 1

        # 14. budget unknown expression exits 2
        rc, out, _ = run_cli(["budget", str(EX / "pendulum.json"), "does_not_exist"])
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

        # 15. correlate valid covariance & invalid non-PSD covariance
        cov_ok = tdp / "cov_ok.json"
        cov_ok.write_text(
            json.dumps({
                "nominals": [1.0, 2.0],
                "covariance": [[0.04, 0.03], [0.03, 0.09]],
            }),
            encoding="utf-8",
        )
        rc, out, _ = run_cli(["correlate", str(cov_ok)])
        assert rc == 0
        cr = json.loads(out)
        assert cr["ok"] is True and cr["audit"]["certified"] is True
        assert abs(cr["covariance_matrix"][0][1] - 0.03) < 1e-12
        checks += 1

        cov_bad = tdp / "cov_bad.json"
        cov_bad.write_text(
            json.dumps({
                "nominals": [1.0, 2.0],
                "covariance": [[1.0, 2.0], [2.0, 1.0]],
            }),
            encoding="utf-8",
        )
        rc, out, _ = run_cli(["correlate", str(cov_bad)])
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

        # 16. audit command
        rc, out, _ = run_cli(["audit", str(EX / "regression_corr.json")])
        assert rc == 0 and json.loads(out)["audit"]["certified"] is True
        checks += 1

        # 17. diff identical (exit 0) and shifted beyond tolerance (exit 3)
        rc, out, _ = run_cli(["diff", str(EX / "snell.json"), str(EX / "snell.json"), "1e-12", "1e-12"])
        assert rc == 0 and json.loads(out)["diff"]["within_tolerance"] is True
        checks += 1

        snell_mod = tdp / "snell_mod.json"
        snell_mod.write_text(
            (EX / "snell.json").read_text(encoding="utf-8").replace("45.0 +/- 0.2", "46.0 +/- 0.2"),
            encoding="utf-8",
        )
        rc, out, _ = run_cli(["diff", str(EX / "snell.json"), str(snell_mod), "0.001", "0.001"])
        assert rc == 3 and json.loads(out)["diff"]["within_tolerance"] is False
        checks += 1

        # 18. svg command with --expr and --exclusive publish
        svg_f = tdp / "pendulum_budget.svg"
        rc, _, _ = run_cli([
            "svg", "--exclusive", "--expr", "g_corrected", str(EX / "pendulum.json"), str(svg_f)
        ])
        assert rc == 0 and svg_f.is_file()
        svg_txt = svg_f.read_text(encoding="utf-8")
        assert svg_txt.startswith("<svg ") and "CERTIFIED" in svg_txt and "stopwatch_period" in svg_txt
        checks += 1

        # 19. Unicode / Chinese + space directory path and cross-CWD invocation
        uni_dir = tdp / "误差 传播测试"
        uni_dir.mkdir()
        uni_spec = uni_dir / "单摆 实验.json"
        uni_spec.write_bytes((EX / "pendulum.json").read_bytes())
        rc, out, _ = run_cli(["eval", "单摆 实验.json"], cwd=uni_dir)
        assert rc == 0 and json.loads(out)["audit"]["certified"] is True
        checks += 1

        # 20. Unknown command & missing file exit 2
        rc, _, _ = run_cli(["nonexistent", str(EX / "pendulum.json")])
        assert rc == 2
        checks += 1

        rc, _, _ = run_cli(["eval", str(tdp / "missing.json")])
        assert rc == 2
        checks += 1

    print(f"PASS All {checks} CLI consumer contract & boundary checks passed!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
