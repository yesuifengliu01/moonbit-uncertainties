#!/usr/bin/env python3
"""
Independent Python + NumPy + SciPy Verification Oracle, Optional Upstream
`lmfit/uncertainties` Cross-Verifier, and 3-Backend Parity Harness for
`moonbit-uncertainties` (`yesuifengliu/uncertainties`).

Verifies:
1. Verbatim OSI Apache-2.0 `LICENSE` SHA-256 + `NOTICE` upstream BSD-3-Clause attribution.
2. Independent NumPy + SciPy (`scipy.special`) analytical Jacobian & J * Sigma * J^T
   covariance propagation across:
     - 4 physics experiments (Pendulum g, Ohm's law power & cancellation, Snell's law)
     - 29 `umath` & `pow` oracle cases (covering `erf`, `erfc`, `gamma`, `lgamma`, `pow`; full 30 `umath` + 5 scalar fns verified in unit tests)
     - Correlated 3x3 multivariate nonlinear vector function (nominals, std_devs,
       full 3x3 covariance & correlation matrices)
     - Weighted linear least-squares regression (slope, intercept, covariance,
       correlation, chi2, center & extrapolated predictions)
     - 3x3 correlated matrix determinant `det3`
3. Direct side-by-side comparison against upstream `lmfit/uncertainties` whenever
   installed (always installed in GitHub Actions CI).
4. Cross-backend numerical parity across JS (Node.js), Wasm-GC (`moonrun`), and Native.
"""

from __future__ import annotations

import hashlib
import json
import math
import subprocess
import sys
from pathlib import Path
from typing import Dict, List, Tuple

import numpy as np
from scipy import special as sp

OFFICIAL_APACHE_2_0_SHA256 = "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"


def verify_license_and_notice(root: Path) -> None:
    lic = root / "LICENSE"
    notice = root / "NOTICE"
    mod = root / "moon.mod"
    assert lic.is_file(), "Missing LICENSE"
    assert notice.is_file(), "Missing NOTICE"
    raw = lic.read_bytes()
    assert raw == raw.replace(b"\r\n", b"\n"), "LICENSE must use LF line endings"
    digest = hashlib.sha256(raw).hexdigest()
    assert digest == OFFICIAL_APACHE_2_0_SHA256, f"LICENSE sha256 mismatch: {digest}"
    assert 'license = "Apache-2.0"' in mod.read_text(encoding="utf-8")
    ntxt = notice.read_text(encoding="utf-8")
    assert "lmfit/uncertainties" in ntxt and "Eric O. LEBIGOT" in ntxt and "BSD-3-Clause" in ntxt
    print(f"  PASS {'LICENSE/NOTICE':22s} | verbatim OSI Apache-2.0 (sha256={digest[:16]}..., 11358B) + upstream BSD-3-Clause verified")


def run_cmd(cmd: List[str], cwd: Path) -> str:
    proc = subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True, encoding="utf-8")
    if proc.returncode != 0:
        raise RuntimeError(f"Command {cmd} failed ({proc.returncode}):\n{proc.stderr}")
    return proc.stdout


def numerical_jacobian(f, x0: np.ndarray, h_rel: float = 1e-6) -> np.ndarray:
    """4th-order Richardson central-difference Jacobian for independent matrix checks."""
    f0 = np.atleast_1d(np.asarray(f(x0), dtype=np.float64))
    m, n = f0.shape[0], x0.shape[0]
    J = np.zeros((m, n), dtype=np.float64)
    for j in range(n):
        h = h_rel * max(1.0, abs(float(x0[j])))
        e = np.zeros(n, dtype=np.float64)
        e[j] = 1.0
        d1 = (np.asarray(f(x0 + h * e)) - np.asarray(f(x0 - h * e))) / (2.0 * h)
        d2 = (np.asarray(f(x0 + 0.5 * h * e)) - np.asarray(f(x0 - 0.5 * h * e))) / h
        J[:, j] = (4.0 * d2 - d1) / 3.0
    return J


def build_numpy_scipy_oracle() -> Dict:
    """Independent analytical + NumPy/SciPy J * Sigma * J^T reference values."""
    out: Dict = {}

    # 1. Physics
    L, sL = 1.0, 0.002
    T, sT = 2.006, 0.005
    c4pi2 = 4.0 * math.pi * math.pi
    g_nom = c4pi2 * L / (T * T)
    dg_dL = c4pi2 / (T * T)
    dg_dT = -2.0 * c4pi2 * L / (T ** 3)
    g_std = math.hypot(dg_dL * sL, dg_dT * sT)

    V, sV = 12.0, 0.05
    R, sR = 4.0, 0.08
    P_nom = V * V / R
    P_std = math.hypot((2.0 * V / R) * sV, (-V * V / (R * R)) * sR)

    t1, st1 = math.radians(45.0), math.radians(0.2)
    t2, st2 = math.radians(28.1), math.radians(0.1)
    n_nom = math.sin(t1) / math.sin(t2)
    dn_dt1 = math.cos(t1) / math.sin(t2)
    dn_dt2 = -math.sin(t1) * math.cos(t2) / (math.sin(t2) ** 2)
    n_std = math.hypot(dn_dt1 * st1, dn_dt2 * st2)

    out["physics"] = {
        "pendulum_g": (g_nom, g_std),
        "ohm_power": (P_nom, P_std),
        "ohm_cancel": (0.0, 0.0),
        "snell_n": (n_nom, n_std),
    }

    # 2. All 29 umath cases (exact analytical derivatives + scipy.special)
    x, sx = 0.65, 0.02
    y, sy = 2.3, 0.05
    z, sz = 3.4, 0.05
    two_sqrt_pi = 2.0 / math.sqrt(math.pi)
    gz = float(sp.gamma(z))
    lgz = float(sp.gammaln(z))
    psiz = float(sp.digamma(z))
    hy = math.hypot(x, y)

    out["umath"] = {
        "sqrt_y": (math.sqrt(y), abs(0.5 / math.sqrt(y)) * sy),
        "exp_x": (math.exp(x), abs(math.exp(x)) * sx),
        "expm1_x": (math.expm1(x), abs(math.exp(x)) * sx),
        "log_y": (math.log(y), abs(1.0 / y) * sy),
        "log10_y": (math.log10(y), abs(1.0 / (y * math.log(10.0))) * sy),
        "log2_y": (math.log2(y), abs(1.0 / (y * math.log(2.0))) * sy),
        "log1p_x": (math.log1p(x), abs(1.0 / (1.0 + x)) * sx),
        "sin_x": (math.sin(x), abs(math.cos(x)) * sx),
        "cos_x": (math.cos(x), abs(-math.sin(x)) * sx),
        "tan_x": (math.tan(x), abs(1.0 + math.tan(x) ** 2) * sx),
        "asin_x": (math.asin(x), abs(1.0 / math.sqrt(1.0 - x * x)) * sx),
        "acos_x": (math.acos(x), abs(-1.0 / math.sqrt(1.0 - x * x)) * sx),
        "atan_x": (math.atan(x), abs(1.0 / (1.0 + x * x)) * sx),
        "atan2_yx": (
            math.atan2(y, x),
            math.hypot((x / (x * x + y * y)) * sy, (-y / (x * x + y * y)) * sx),
        ),
        "sinh_x": (math.sinh(x), abs(math.cosh(x)) * sx),
        "cosh_x": (math.cosh(x), abs(math.sinh(x)) * sx),
        "tanh_x": (math.tanh(x), abs(1.0 - math.tanh(x) ** 2) * sx),
        "asinh_x": (math.asinh(x), abs(1.0 / math.hypot(1.0, x)) * sx),
        "acosh_y": (math.acosh(y), abs(1.0 / math.sqrt(y * y - 1.0)) * sy),
        "atanh_x": (math.atanh(x), abs(1.0 / (1.0 - x * x)) * sx),
        "hypot_xy": (hy, math.hypot((x / hy) * sx, (y / hy) * sy)),
        "fabs_neg": (abs(-y), sy),
        "degrees_x": (math.degrees(x), math.degrees(1.0) * sx),
        "radians_y": (math.radians(y), math.radians(1.0) * sy),
        "erf_x": (float(sp.erf(x)), abs(two_sqrt_pi * math.exp(-x * x)) * sx),
        "erfc_y": (float(sp.erfc(y)), abs(-two_sqrt_pi * math.exp(-y * y)) * sy),
        "gamma_z": (gz, abs(gz * psiz) * sz),
        "lgamma_z": (lgz, abs(psiz) * sz),
        "pow_yx": (
            y ** x,
            math.hypot((x * (y ** (x - 1.0))) * sy, ((y ** x) * math.log(y)) * sx),
        ),
    }

    # 3. Correlated 3x3 multivariate nonlinear propagation via J * Sigma * J^T
    c0_vec = np.array([1.5, 2.5, 0.8], dtype=np.float64)
    Sigma = np.array(
        [
            [0.04, 0.025, -0.01],
            [0.025, 0.09, 0.018],
            [-0.01, 0.018, 0.0225],
        ],
        dtype=np.float64,
    )

    def f_vec(v: np.ndarray) -> np.ndarray:
        a, b, c = float(v[0]), float(v[1]), float(v[2])
        return np.array(
            [
                a * b + math.exp(c),
                math.sin(a) / math.sqrt(b) + c * c,
                math.log(a + b) * float(sp.erf(c)),
            ],
            dtype=np.float64,
        )

    a0, b0, c0 = float(c0_vec[0]), float(c0_vec[1]), float(c0_vec[2])
    f_nom = f_vec(c0_vec)
    # Exact analytical Jacobian J(a, b, c) for f_vec
    J = np.array(
        [
            [b0, a0, math.exp(c0)],
            [math.cos(a0) / math.sqrt(b0), -0.5 * math.sin(a0) / (b0 ** 1.5), 2.0 * c0],
            [
                float(sp.erf(c0)) / (a0 + b0),
                float(sp.erf(c0)) / (a0 + b0),
                math.log(a0 + b0) * two_sqrt_pi * math.exp(-c0 * c0),
            ],
        ],
        dtype=np.float64,
    )
    # Cross-check analytical J against independent 4th-order Richardson numerical Jacobian
    J_num = numerical_jacobian(f_vec, c0_vec, h_rel=1e-4)
    assert float(np.max(np.abs(J - J_num))) < 1e-11
    cov_f = J @ Sigma @ J.T
    std_f = np.sqrt(np.diag(cov_f))
    corr_f = cov_f / np.outer(std_f, std_f)
    out["correlated_nonlinear"] = {
        "noms": f_nom,
        "stds": std_f,
        "cov": cov_f,
        "corr": corr_f,
    }

    # 4. Weighted Linear Least Squares via (X^T W X)^{-1}
    xs = np.array([10.0, 11.0, 12.0, 13.0, 14.0], dtype=np.float64)
    ys = np.array([32.05, 34.92, 38.08, 40.96, 44.04], dtype=np.float64)
    sig_y = np.array([0.12, 0.10, 0.11, 0.09, 0.12], dtype=np.float64)
    W = np.diag(1.0 / (sig_y ** 2))
    X = np.column_stack([np.ones_like(xs), xs])
    cov_ab = np.linalg.inv(X.T @ W @ X)
    theta = cov_ab @ (X.T @ W @ ys)  # [intercept, slope]
    resid = ys - X @ theta
    chi2 = float(resid.T @ W @ resid)
    v12 = np.array([1.0, 12.0])
    v20 = np.array([1.0, 20.0])
    out["regression"] = {
        "intercept": (float(theta[0]), float(math.sqrt(cov_ab[0, 0]))),
        "slope": (float(theta[1]), float(math.sqrt(cov_ab[1, 1]))),
        "cov_ab": float(cov_ab[0, 1]),
        "corr_ab": float(cov_ab[0, 1] / math.sqrt(cov_ab[0, 0] * cov_ab[1, 1])),
        "chi2": chi2,
        "pred_12": (float(v12 @ theta), float(math.sqrt(v12 @ cov_ab @ v12))),
        "pred_20": (float(v20 @ theta), float(math.sqrt(v20 @ cov_ab @ v20))),
    }

    # 5. 3x3 determinant with correlated entries:
    # det([[a, b, 1], [c, a, b], [0.5, c, a]]) = a^3 - 2*a*b*c + c^2 + 0.5*b^2 - 0.5*a
    def det3_fn(v: np.ndarray) -> np.ndarray:
        a, b, c = float(v[0]), float(v[1]), float(v[2])
        M = np.array([[a, b, 1.0], [c, a, b], [0.5, c, a]], dtype=np.float64)
        return np.array([float(np.linalg.det(M))], dtype=np.float64)

    J_det = np.array([[3.0 * a0 * a0 - 2.0 * b0 * c0 - 0.5, -2.0 * a0 * c0 + b0, -2.0 * a0 * b0 + 2.0 * c0]])
    J_det_num = numerical_jacobian(det3_fn, c0_vec, h_rel=1e-4)
    assert float(np.max(np.abs(J_det - J_det_num))) < 1e-11
    det_nom = float(det3_fn(c0_vec)[0])
    det_std = float(math.sqrt((J_det @ Sigma @ J_det.T)[0, 0]))
    out["det3"] = (det_nom, det_std)

    return out


def verify_against_upstream_uncertainties(mb_data: Dict) -> Tuple[bool, float]:
    """If Python `uncertainties` (lmfit/uncertainties) is installed, verify side-by-side."""
    try:
        import uncertainties as unc
        from uncertainties import umath as u_umath
    except ImportError:
        return False, 0.0

    max_err = 0.0
    # Physics: pendulum, Ohm, Snell
    L = unc.ufloat(1.0, 0.002)
    T = unc.ufloat(2.006, 0.005)
    g = 4.0 * math.pi * math.pi * L / (T ** 2)
    max_err = max(
        max_err,
        abs(mb_data["physics"]["pendulum_g"]["nominal"] - g.nominal_value),
        abs(mb_data["physics"]["pendulum_g"]["std_dev"] - g.std_dev),
    )

    V = unc.ufloat(12.0, 0.05)
    R = unc.ufloat(4.0, 0.08)
    P = V * V / R
    max_err = max(
        max_err,
        abs(mb_data["physics"]["ohm_power"]["nominal"] - P.nominal_value),
        abs(mb_data["physics"]["ohm_power"]["std_dev"] - P.std_dev),
    )

    th1 = unc.ufloat(45.0, 0.2)
    th2 = unc.ufloat(28.1, 0.1)
    n_s = u_umath.sin(u_umath.radians(th1)) / u_umath.sin(u_umath.radians(th2))
    max_err = max(
        max_err,
        abs(mb_data["physics"]["snell_n"]["nominal"] - n_s.nominal_value),
        abs(mb_data["physics"]["snell_n"]["std_dev"] - n_s.std_dev),
    )

    # Correlated 3x3 multivariate nonlinear propagation
    c0, c1, c2 = unc.correlated_values(
        [1.5, 2.5, 0.8],
        [
            [0.04, 0.025, -0.01],
            [0.025, 0.09, 0.018],
            [-0.01, 0.018, 0.0225],
        ],
    )
    f1 = c0 * c1 + u_umath.exp(c2)
    f2 = u_umath.sin(c0) / u_umath.sqrt(c1) + c2 * c2
    f3 = u_umath.log(c0 + c1) * u_umath.erf(c2)
    cov_u = np.array(unc.covariance_matrix([f1, f2, f3]), dtype=np.float64)
    corr_u = np.array(unc.correlation_matrix([f1, f2, f3]), dtype=np.float64)
    mb_cn = mb_data["correlated_nonlinear"]
    max_err = max(
        max_err,
        float(np.max(np.abs(np.array(mb_cn["covariance"]) - cov_u))),
        float(np.max(np.abs(np.array(mb_cn["correlation"]) - corr_u))),
    )

    # umath functions supported directly by upstream uncertainties.umath
    ux = unc.ufloat(0.65, 0.02)
    uy = unc.ufloat(2.3, 0.05)
    uz = unc.ufloat(3.4, 0.05)
    up_map = {
        "sqrt_y": u_umath.sqrt(uy),
        "exp_x": u_umath.exp(ux),
        "expm1_x": u_umath.expm1(ux),
        "log_y": u_umath.log(uy),
        "log10_y": u_umath.log10(uy),
        "log1p_x": u_umath.log1p(ux),
        "sin_x": u_umath.sin(ux),
        "cos_x": u_umath.cos(ux),
        "tan_x": u_umath.tan(ux),
        "asin_x": u_umath.asin(ux),
        "acos_x": u_umath.acos(ux),
        "atan_x": u_umath.atan(ux),
        "atan2_yx": u_umath.atan2(uy, ux),
        "sinh_x": u_umath.sinh(ux),
        "cosh_x": u_umath.cosh(ux),
        "tanh_x": u_umath.tanh(ux),
        "asinh_x": u_umath.asinh(ux),
        "acosh_y": u_umath.acosh(uy),
        "atanh_x": u_umath.atanh(ux),
        "hypot_xy": u_umath.hypot(ux, uy),
        "degrees_x": u_umath.degrees(ux),
        "radians_y": u_umath.radians(uy),
        "erf_x": u_umath.erf(ux),
        "erfc_y": u_umath.erfc(uy),
        "gamma_z": u_umath.gamma(uz),
        "lgamma_z": u_umath.lgamma(uz),
        "pow_yx": uy ** ux,
    }
    mb_umath = {row["name"]: row for row in mb_data["umath"]}
    for k, uv in up_map.items():
        row = mb_umath[k]
        # Note: upstream uncertainties uses finite-difference for gamma/lgamma (1e-8) while MoonBit uses exact digamma
        rel_n = abs(row["nominal"] - uv.nominal_value) / max(1.0, abs(uv.nominal_value))
        rel_s = abs(row["std_dev"] - uv.std_dev) / max(1.0, abs(uv.std_dev))
        max_err = max(max_err, rel_n, rel_s)

    assert max_err < 1e-6, f"Upstream lmfit/uncertainties mismatch: max_err={max_err}"
    print(f"  PASS {'lmfit/uncertainties':22s} | direct upstream v{unc.__version__} cross-check passed (max rel/abs err = {max_err:.3e})")
    return True, max_err


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    verify_license_and_notice(root)

    js_bin = root / "_build" / "js" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.js"
    wasm_bin = root / "_build" / "wasm-gc" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.wasm"
    native_exe = root / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.exe"
    native_plain = root / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite"
    native_bin = native_exe if native_exe.exists() else native_plain

    backends = []
    if js_bin.exists():
        backends.append(("js", ["node", str(js_bin)]))
    if wasm_bin.exists():
        backends.append(("wasm-gc", ["moonrun", str(wasm_bin)]))
    if native_bin.exists():
        backends.append(("native", [str(native_bin)]))
    assert len(backends) == 3, f"Expected all 3 release targets built; found {[b[0] for b in backends]}"

    payloads = {}
    for bname, cmd in backends:
        raw = run_cmd(cmd, root)
        data = json.loads(raw)
        assert data["ok"] is True and data["audit_all"]["certified"] is True
        assert data["audit_pendulum_oracle"]["certified"] is True
        payloads[bname] = data

    oracle = build_numpy_scipy_oracle()
    base = payloads["js"]

    # 1. Verify Physics vs NumPy oracle
    max_phys_err = 0.0
    for name, (ref_n, ref_s) in oracle["physics"].items():
        got = base["physics"][name]
        err = max(abs(got["nominal"] - ref_n), abs(got["std_dev"] - ref_s))
        max_phys_err = max(max_phys_err, err)
    assert max_phys_err < 1e-12, f"Physics oracle mismatch: {max_phys_err}"
    print(f"  PASS {'Physics (4 cases)':22s} | vs NumPy+SciPy oracle: max err = {max_phys_err:.3e}")

    # 2. Verify all 29 umath functions vs SciPy special + analytical derivatives
    max_umath_nom = 0.0
    max_umath_std = 0.0
    mb_umath = {row["name"]: row for row in base["umath"]}
    assert len(mb_umath) == 29
    for name, (ref_n, ref_s) in oracle["umath"].items():
        got = mb_umath[name]
        en = abs(got["nominal"] - ref_n) / max(1.0, abs(ref_n))
        es = abs(got["std_dev"] - ref_s) / max(1.0, abs(ref_s))
        max_umath_nom = max(max_umath_nom, en)
        max_umath_std = max(max_umath_std, es)
    assert max_umath_nom < 1e-12 and max_umath_std < 1e-12, (max_umath_nom, max_umath_std)
    print(
        f"  PASS {'umath/pow (29 cases)':22s} | vs SciPy+analytical: max rel nom = {max_umath_nom:.3e}, max rel std = {max_umath_std:.3e}"
    )

    # 3. Verify Correlated 3x3 multivariate nonlinear J*Sigma*J^T
    cn_ref = oracle["correlated_nonlinear"]
    cn_got = base["correlated_nonlinear"]
    got_noms = np.array([cn_got["f1"]["nominal"], cn_got["f2"]["nominal"], cn_got["f3"]["nominal"]])
    got_stds = np.array([cn_got["f1"]["std_dev"], cn_got["f2"]["std_dev"], cn_got["f3"]["std_dev"]])
    got_cov = np.array(cn_got["covariance"], dtype=np.float64)
    got_corr = np.array(cn_got["correlation"], dtype=np.float64)
    err_cn_nom = float(np.max(np.abs(got_noms - cn_ref["noms"])))
    err_cn_std = float(np.max(np.abs(got_stds - cn_ref["stds"])))
    err_cn_cov = float(np.max(np.abs(got_cov - cn_ref["cov"])))
    err_cn_corr = float(np.max(np.abs(got_corr - cn_ref["corr"])))
    assert max(err_cn_nom, err_cn_std, err_cn_cov, err_cn_corr) < 1e-10
    print(
        f"  PASS {'Correlated 3x3 J*S*JT':22s} | max|dNom|={err_cn_nom:.3e}, max|dCov|={err_cn_cov:.3e}, max|dCorr|={err_cn_corr:.3e}"
    )

    # 4. Verify WLS Regression + correlated predictions vs (X^T W X)^{-1}
    reg_ref = oracle["regression"]
    reg_got = base["regression"]
    err_reg = max(
        abs(reg_got["slope"]["nominal"] - reg_ref["slope"][0]),
        abs(reg_got["slope"]["std_dev"] - reg_ref["slope"][1]),
        abs(reg_got["intercept"]["nominal"] - reg_ref["intercept"][0]),
        abs(reg_got["intercept"]["std_dev"] - reg_ref["intercept"][1]),
        abs(reg_got["cov_slope_intercept"] - reg_ref["cov_ab"]),
        abs(reg_got["corr_slope_intercept"] - reg_ref["corr_ab"]),
        abs(reg_got["chi2"] - reg_ref["chi2"]),
        abs(reg_got["pred_12"]["nominal"] - reg_ref["pred_12"][0]),
        abs(reg_got["pred_12"]["std_dev"] - reg_ref["pred_12"][1]),
        abs(reg_got["pred_20"]["nominal"] - reg_ref["pred_20"][0]),
        abs(reg_got["pred_20"]["std_dev"] - reg_ref["pred_20"][1]),
    )
    assert err_reg < 1e-11, f"WLS regression mismatch: {err_reg}"
    print(f"  PASS {'WLS Regression (XTWX)':22s} | slope/intercept/cov/corr/pred max err = {err_reg:.3e}")

    # 5. Verify 3x3 correlated determinant
    det_ref_n, det_ref_s = oracle["det3"]
    err_det = max(abs(base["det3"]["nominal"] - det_ref_n), abs(base["det3"]["std_dev"] - det_ref_s))
    assert err_det < 1e-10, f"det3 mismatch: {err_det}"
    print(f"  PASS {'Correlated 3x3 det3':22s} | vs NumPy Jacobian: max err = {err_det:.3e}")

    # 6. Optional direct upstream lmfit/uncertainties cross-check
    ran_upstream, _ = verify_against_upstream_uncertainties(base)
    if not ran_upstream:
        print("  INFO lmfit/uncertainties not installed locally (will run automatically in CI where `pip install uncertainties` is enabled)")

    # 7. Cross-backend numerical parity across JS, Wasm-GC, and Native
    max_cross_drift = 0.0

    def walk_compare(a, b):
        nonlocal max_cross_drift
        if isinstance(a, dict):
            assert a.keys() == b.keys()
            for k in a:
                walk_compare(a[k], b[k])
        elif isinstance(a, list):
            assert len(a) == len(b)
            for x, y in zip(a, b):
                walk_compare(x, y)
        elif isinstance(a, bool):
            assert a == b
        elif isinstance(a, (int, float)):
            max_cross_drift = max(max_cross_drift, abs(float(a) - float(b)))
        else:
            assert a == b, f"String/value mismatch across backends: {a!r} vs {b!r}"

    for bname in ("wasm-gc", "native"):
        walk_compare(base, payloads[bname])
    assert max_cross_drift < 1e-12, f"Cross-backend drift too high: {max_cross_drift}"
    print(f"  PASS {'3-Backend Parity':22s} | JS vs Wasm-GC vs Native max numerical drift = {max_cross_drift:.3e}")

    print("ALL INDEPENDENT ORACLE, SPECIAL-FUNCTION, AND 3-BACKEND PARITY CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
