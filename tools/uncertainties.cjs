#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const HELP_TEXT = `moonbit-uncertainties CLI (Pure MoonBit 1.0 Automatic Error Propagation & Correlation Engine)

Usage:
  node tools/uncertainties.cjs --help
  node tools/uncertainties.cjs parse [--implicit] [--out <file> [--exclusive]] <uncertainty_str>
  node tools/uncertainties.cjs format [--sig <k>] [--sci | --fixed] [--out <file> [--exclusive]] <nominal> <std_dev>
  node tools/uncertainties.cjs eval [--stdin] [--out <file> [--exclusive]] <spec.json | ->
  node tools/uncertainties.cjs budget [--stdin] [--out <file> [--exclusive]] <spec.json | -> [expr_name]
  node tools/uncertainties.cjs correlate [--stdin] [--out <file> [--exclusive]] <cov_spec.json | ->
  node tools/uncertainties.cjs audit [--stdin] [--out <file> [--exclusive]] <spec.json | ->
  node tools/uncertainties.cjs diff [--out <file> [--exclusive]] <baseline.json> <candidate.json> [nom_tol] [std_tol]
  node tools/uncertainties.cjs svg [--stdin] [--out <file>] [--exclusive] [--expr <name>] <spec.json | -> [output.svg]

Options:
  --stdin       Read JSON specification from stdin when input argument is '-' (or omitted)
  --out <file>  Save JSON/SVG output to <file> in addition to writing stdout (for JSON commands)
  --exclusive   Publish output file atomically via temp file + hard link; fail if target exists
  --implicit    For 'parse', assign 1-ULP uncertainty to plain strings without explicit error
  --sig <k>     For 'format', override PDG rule with explicit significant digits (1..12)
  --sci         For 'format', force scientific notation
  --fixed       For 'format', force fixed-point notation
  --expr <name> For 'svg', select a specific expression name from the spec

JSON Schema:
  All JSON responses include "schema": "moonbit.uncertainties.v1".

Input Encoding:
  Strict UTF-8 (single optional leading UTF-8 BOM accepted; invalid UTF-8 exits 2).

Exit codes:
  0  Success / audit certified / regression diff within tolerance / SVG written
  2  Usage, file I/O, UTF-8 decoding, exclusive output collision, parse, or domain error
  3  Audit certificate failed or regression diff exceeded tolerance
`;

function loadCore() {
  const root = path.resolve(__dirname, "..");
  const candidates = [
    path.join(root, "_build", "js", "release", "build", "js", "js.js"),
    path.join(root, "_build", "js", "debug", "build", "js", "js.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return require(p);
    }
  }
  console.error(
    "Compiled MoonBit JS bundle not found. Run: moon build --target js --release"
  );
  process.exit(2);
}

function decodeUtf8Strict(raw, label) {
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(raw);
  } catch (err) {
    console.error(`Invalid UTF-8 in ${label}: ${err.message}`);
    process.exit(2);
  }
}

function readInputText(argPath, allowStdin) {
  if (allowStdin && argPath === "-") {
    let raw;
    try {
      raw = fs.readFileSync(0);
    } catch (err) {
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
    if (raw.length === 0) {
      console.error("Empty stdin input for uncertainty JSON specification");
      process.exit(2);
    }
    return decodeUtf8Strict(raw, "stdin");
  }
  let raw;
  try {
    raw = fs.readFileSync(argPath);
  } catch (err) {
    console.error(`Failed to read file '${argPath}': ${err.message}`);
    process.exit(2);
  }
  return decodeUtf8Strict(raw, `'${argPath}'`);
}

function writeFileOutput(destPath, content, exclusive) {
  const resolved = path.resolve(destPath);
  const parent = path.dirname(resolved);
  if (!exclusive) {
    try {
      fs.writeFileSync(resolved, content, "utf8");
      return;
    } catch (err) {
      console.error(`Failed to write '${destPath}': ${err.message}`);
      process.exit(2);
    }
  }
  const tmpName = `.uncertainties-tmp-${process.pid}-${crypto.randomBytes(6).toString("hex")}`;
  const tmpPath = path.join(parent, tmpName);
  let fd = null;
  let linked = false;
  try {
    fd = fs.openSync(tmpPath, "wx", 0o644);
    fs.writeFileSync(fd, content, "utf8");
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.linkSync(tmpPath, resolved);
    linked = true;
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch (_) {}
    console.error(`Failed exclusive publish to '${destPath}': ${err.message}`);
    process.exit(2);
  }
  try {
    fs.unlinkSync(tmpPath);
  } catch (err) {
    console.error(
      `Published '${destPath}' but failed cleaning temp '${tmpPath}': ${err.message}`
    );
    process.exit(2);
  }
  if (!linked) {
    process.exit(2);
  }
}

function writeStdoutAndExit(text, exitCode) {
  process.stdout.on("error", (err) => {
    console.error(`stdout: ${err.message}`);
    process.exit(2);
  });
  process.stdout.write(text, () => {
    process.exit(exitCode);
  });
}

function parseFlags(args) {
  let allowStdin = false;
  let exclusive = false;
  let implicitLast = false;
  let outPath = null;
  let sigDigits = 0;
  let sciMode = 0;
  let exprName = "";
  const positional = [];
  for (let i = 0; i < args.length; i++) {
    const tok = args[i];
    if (tok === "--stdin") {
      allowStdin = true;
    } else if (tok === "--exclusive") {
      exclusive = true;
    } else if (tok === "--implicit") {
      implicitLast = true;
    } else if (tok === "--sci") {
      sciMode = 1;
    } else if (tok === "--fixed") {
      sciMode = -1;
    } else if (tok === "--out") {
      if (i + 1 >= args.length) {
        console.error("--out requires a destination file path");
        process.exit(2);
      }
      outPath = args[++i];
    } else if (tok === "--sig") {
      if (i + 1 >= args.length) {
        console.error("--sig requires a positive integer");
        process.exit(2);
      }
      const n = Number(args[++i]);
      if (!Number.isInteger(n) || n < 1 || n > 12) {
        console.error("--sig must be an integer between 1 and 12");
        process.exit(2);
      }
      sigDigits = n;
    } else if (tok === "--expr") {
      if (i + 1 >= args.length) {
        console.error("--expr requires an expression name");
        process.exit(2);
      }
      exprName = args[++i];
    } else if (tok.startsWith("--")) {
      console.error(`Unknown option '${tok}'. Use --help.`);
      process.exit(2);
    } else {
      positional.push(tok);
    }
  }
  return {
    allowStdin,
    exclusive,
    implicitLast,
    outPath,
    sigDigits,
    sciMode,
    exprName,
    positional,
  };
}

function main() {
  const argv = process.argv.slice(2);
  if (
    argv.length === 0 ||
    (argv.length === 1 && (argv[0] === "--help" || argv[0] === "-h"))
  ) {
    writeStdoutAndExit(HELP_TEXT, 0);
    return;
  }

  const cmd = argv[0];
  const opts = parseFlags(argv.slice(1));
  const { allowStdin, exclusive, outPath, positional } = opts;

  if (
    allowStdin &&
    (cmd === "eval" ||
      cmd === "budget" ||
      cmd === "correlate" ||
      cmd === "audit" ||
      cmd === "svg")
  ) {
    if (positional.length === 0) {
      positional.unshift("-");
    } else if (cmd === "budget" && positional.length === 1 && positional[0] !== "-") {
      // Allow `budget --stdin expr_name`
      positional.unshift("-");
    } else if (cmd === "svg" && positional.length === 1 && positional[0] !== "-" && positional[0].endsWith(".svg")) {
      positional.unshift("-");
    }
  }

  const core = loadCore();

  if (cmd === "parse") {
    if (positional.length < 1) {
      console.error("Usage: parse [--implicit] <uncertainty_str>");
      process.exit(2);
    }
    const resStr = core.parse_ufloat_json(positional[0], opts.implicitLast);
    const parsed = JSON.parse(resStr);
    const code = parsed.ok ? 0 : 2;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
    return;
  }

  if (cmd === "format") {
    if (positional.length < 2) {
      console.error("Usage: format [--sig <k>] [--sci|--fixed] <nominal> <std_dev>");
      process.exit(2);
    }
    const nom = Number(positional[0]);
    const sd = Number(positional[1]);
    if (!Number.isFinite(nom) || !Number.isFinite(sd)) {
      console.error("nominal and std_dev must be finite numbers");
      process.exit(2);
    }
    const resStr = core.format_ufloat_json(nom, sd, opts.sigDigits, opts.sciMode);
    const parsed = JSON.parse(resStr);
    const code = parsed.ok ? 0 : 2;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
    return;
  }

  if (cmd === "diff") {
    if (positional.length < 2) {
      console.error("Usage: diff <baseline.json> <candidate.json> [nom_tol] [std_tol]");
      process.exit(2);
    }
    const baseText = readInputText(positional[0], false);
    const candText = readInputText(positional[1], false);
    const nomTol = positional.length >= 3 ? Number(positional[2]) : 1.0e-6;
    const stdTol = positional.length >= 4 ? Number(positional[3]) : 1.0e-6;
    if (
      !Number.isFinite(nomTol) ||
      !Number.isFinite(stdTol) ||
      nomTol < 0 ||
      stdTol < 0
    ) {
      console.error("nom_tol and std_tol must be finite numbers >= 0");
      process.exit(2);
    }
    const resStr = core.diff_problems_json(baseText, candText, nomTol, stdTol);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.diff.within_tolerance ? 0 : 3;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
    return;
  }

  if (positional.length < 1) {
    console.error(`Missing input JSON path for command '${cmd}'. Use --help.`);
    process.exit(2);
  }

  const specText = readInputText(positional[0], allowStdin);

  if (cmd === "eval") {
    const resStr = core.eval_problem_json(specText);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.audit.certified ? 0 : 3;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
  } else if (cmd === "budget") {
    const target = positional.length >= 2 ? positional[1] : opts.exprName;
    const resStr = core.budget_problem_json(specText, target);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.audit.certified ? 0 : 3;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
  } else if (cmd === "correlate") {
    const resStr = core.correlate_json(specText);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.audit.certified ? 0 : 3;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
  } else if (cmd === "audit") {
    const resStr = core.audit_problem_json(specText);
    const parsed = JSON.parse(resStr);
    const code = !parsed.ok ? 2 : parsed.audit.certified ? 0 : 3;
    if (outPath && parsed.ok) {
      writeFileOutput(outPath, resStr + "\n", exclusive);
    }
    writeStdoutAndExit(resStr + "\n", code);
  } else if (cmd === "svg") {
    const out = core.render_svg_from_spec(specText, opts.exprName);
    if (!out.startsWith("<svg")) {
      process.stderr.write(out + "\n");
      process.exit(2);
    }
    const dest = outPath || (positional.length >= 2 ? positional[1] : null);
    if (dest) {
      writeFileOutput(dest, out, exclusive);
      process.exit(0);
    } else {
      writeStdoutAndExit(out, 0);
    }
  } else {
    console.error(`Unknown command '${cmd}'. Use --help.`);
    process.exit(2);
  }
}

main();
