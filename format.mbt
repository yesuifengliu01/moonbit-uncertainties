///|
fn trim_ws(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi &&
        (
          chars[lo] == ' ' ||
          chars[lo] == '\t' ||
          chars[lo] == '\r' ||
          chars[lo] == '\n'
        ) {
    lo += 1
  }
  while hi > lo &&
        (
          chars[hi - 1] == ' ' ||
          chars[hi - 1] == '\t' ||
          chars[hi - 1] == '\r' ||
          chars[hi - 1] == '\n'
        ) {
    hi -= 1
  }
  let sb = StringBuilder()
  for i in lo..<hi {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn chars_of(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for c in s {
    out.push(c)
  }
  out
}

///|
fn slice_chars(cs : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  for i in start..<end {
    sb.write_char(cs[i])
  }
  sb.to_string()
}

///|
fn pow10_int(exp : Int32) -> Double {
  @math.pow(10.0, exp.to_double())
}

///|
fn normalize_superscript_char(c : Char) -> Char? {
  match c {
    '⁺' => Some('+')
    '⁻' => Some('-')
    '⁰' => Some('0')
    '¹' => Some('1')
    '²' => Some('2')
    '³' => Some('3')
    '⁴' => Some('4')
    '⁵' => Some('5')
    '⁶' => Some('6')
    '⁷' => Some('7')
    '⁸' => Some('8')
    '⁹' => Some('9')
    _ => None
  }
}

///|
/// Parse an integer exponent that may use either ASCII digits (`-5`, `+12`) or
/// Unicode superscripts (`⁻⁵`, `¹²`).
fn parse_exponent_int(s : String) -> Result[Int32, UncertaintyError] {
  let trimmed = trim_ws(s)
  if trimmed.is_empty() {
    return Err(ParseError("missing exponent value"))
  }
  let sb = StringBuilder()
  let mut idx = 0
  let mut has_digit = false
  for c in trimmed {
    let nc = match normalize_superscript_char(c) {
      Some(ch) => ch
      None => c
    }
    if idx == 0 && (nc == '+' || nc == '-') {
      sb.write_char(nc)
    } else if nc >= '0' && nc <= '9' {
      sb.write_char(nc)
      has_digit = true
    } else {
      return Err(ParseError("invalid exponent '\{trimmed}'"))
    }
    idx += 1
  }
  if !has_digit {
    return Err(ParseError("exponent '\{trimmed}' has no digits"))
  }
  let v = @strings.parse_int(sb.to_string()) catch {
    _ => return Err(ParseError("exponent out of range: '\{trimmed}'"))
  }
  Ok(v)
}

///|
/// Try to parse an optional scientific exponent suffix such as `e-5`, `E+3`, or ` × 10⁻⁵`.
fn parse_optional_exp_suffix(s : String) -> Result[Int32, UncertaintyError] {
  let t = trim_ws(s)
  if t.is_empty() {
    return Ok(0)
  }
  let cs = chars_of(t)
  if cs[0] == 'e' || cs[0] == 'E' {
    return parse_exponent_int(slice_chars(cs, 1, cs.length()))
  }
  // Check Unicode `× 10<exp>`
  if cs[0] == '×' {
    let rest = trim_ws(slice_chars(cs, 1, cs.length()))
    let rcs = chars_of(rest)
    if rcs.length() >= 3 && rcs[0] == '1' && rcs[1] == '0' {
      let exp_part = slice_chars(rcs, 2, rcs.length())
      let exp_clean = if exp_part.has_prefix("^") {
        slice_chars(chars_of(exp_part), 1, chars_of(exp_part).length())
      } else {
        exp_part
      }
      return parse_exponent_int(exp_clean)
    }
  }
  Err(ParseError("unexpected trailing characters '\{t}'"))
}

///|
/// Parse a strict decimal mantissa (no exponent) and return `(value, digits_after_decimal)`.
fn parse_decimal_mantissa(
  s : String,
  allow_sign : Bool,
) -> Result[(Double, Int32), UncertaintyError] {
  let t = trim_ws(s)
  if t.is_empty() {
    return Err(ParseError("empty numeric mantissa"))
  }
  let cs = chars_of(t)
  let mut i = 0
  if cs[0] == '+' || cs[0] == '-' {
    if !allow_sign {
      return Err(ParseError("sign not allowed in '\{t}'"))
    }
    i = 1
  }
  let mut digits_before = 0
  let mut digits_after = 0
  let mut saw_dot = false
  while i < cs.length() {
    let c = cs[i]
    if c >= '0' && c <= '9' {
      if saw_dot {
        digits_after += 1
      } else {
        digits_before += 1
      }
    } else if c == '.' && !saw_dot {
      saw_dot = true
    } else {
      return Err(ParseError("invalid decimal number '\{t}'"))
    }
    i += 1
  }
  if digits_before == 0 && digits_after == 0 {
    return Err(ParseError("no digits in '\{t}'"))
  }
  let v = @strings.parse_double(t) catch {
    _ => return Err(ParseError("cannot parse float '\{t}'"))
  }
  if !v.is_finite() {
    return Err(ParseError("non-finite number '\{t}'"))
  }
  Ok((v, digits_after))
}

///|
/// Parse a scalar float supporting both standard scientific notation (`1.23e-5`) and
/// Unicode pretty-print notation (`1.23 × 10⁻⁵`).
fn parse_scalar_float(
  s : String,
  allow_negative : Bool,
) -> Result[(Double, Int32, Int32), UncertaintyError] {
  let t = trim_ws(s)
  if t.is_empty() {
    return Err(ParseError("empty numeric value"))
  }
  let cs = chars_of(t)
  // Find first 'e', 'E', or '×'
  let mut split_idx = -1
  for i in 0..<cs.length() {
    if cs[i] == 'e' || cs[i] == 'E' || cs[i] == '×' {
      split_idx = i
      break
    }
  }
  let (mant_str, exp_val) = if split_idx >= 0 {
    let m = slice_chars(cs, 0, split_idx)
    let tail = slice_chars(cs, split_idx, cs.length())
    match parse_optional_exp_suffix(tail) {
      Ok(e) => (m, e)
      Err(err) => return Err(err)
    }
  } else {
    (t, 0)
  }
  let (mant, dec_digits) = match parse_decimal_mantissa(mant_str, true) {
    Ok(pair) => pair
    Err(err) => return Err(err)
  }
  let val = mant * pow10_int(exp_val)
  if !val.is_finite() {
    return Err(ParseError("numeric overflow in '\{t}'"))
  }
  if !allow_negative && val < 0.0 {
    return Err(ParseError("uncertainty must be non-negative in '\{t}'"))
  }
  if !allow_negative && trim_ws(mant_str).has_prefix("-") {
    return Err(ParseError("uncertainty cannot have negative sign in '\{t}'"))
  }
  Ok((val, dec_digits, exp_val))
}

///|
/// Locate a single plus-minus separator (`+/-`, `+-`, or `±`) outside parentheses.
/// Returns `Ok(Some((sep_start, sep_end)))`, `Ok(None)`, or `Err` on duplicate separators.
fn find_pm_separator(
  cs : Array[Char],
) -> Result[(Int32, Int32)?, UncertaintyError] {
  let n = cs.length()
  let mut found : (Int32, Int32)? = None
  let mut depth = 0
  let mut i = 0
  while i < n {
    let c = cs[i]
    if c == '(' {
      depth += 1
      i += 1
    } else if c == ')' {
      depth -= 1
      if depth < 0 {
        return Err(ParseError("unmatched closing parenthesis ')'"))
      }
      i += 1
    } else if depth == 0 && c == '±' {
      match found {
        Some(_) => return Err(ParseError("multiple +/- separators"))
        None => found = Some((i, i + 1))
      }
      i += 1
    } else if depth == 0 &&
      i + 2 < n &&
      c == '+' &&
      cs[i + 1] == '/' &&
      cs[i + 2] == '-' {
      match found {
        Some(_) => return Err(ParseError("multiple +/- separators"))
        None => found = Some((i, i + 3))
      }
      i += 3
    } else if depth == 0 && i + 1 < n && c == '+' && cs[i + 1] == '-' {
      match found {
        Some(_) => return Err(ParseError("multiple +/- separators"))
        None => found = Some((i, i + 2))
      }
      i += 2
    } else {
      i += 1
    }
  }
  if depth != 0 {
    return Err(ParseError("unmatched opening parenthesis '('"))
  }
  Ok(found)
}

///|
fn parse_nominal_std_str(
  raw : String,
  implicit_last_digit : Bool,
) -> Result[(Double, Double), UncertaintyError] {
  let s = trim_ws(raw)
  if s.is_empty() {
    return Err(ParseError("empty uncertainty string"))
  }
  let cs = chars_of(s)
  let n = cs.length()

  // Check if string starts with '(' matching a closing ')'
  if cs[0] == '(' {
    let mut depth = 0
    let mut close_idx = -1
    for i in 0..<n {
      if cs[i] == '(' {
        depth += 1
      } else if cs[i] == ')' {
        depth -= 1
        if depth == 0 {
          close_idx = i
          break
        }
      }
    }
    if close_idx < 0 {
      return Err(ParseError("unmatched '(' in '\{s}'"))
    }
    let inner = slice_chars(cs, 1, close_idx)
    let tail = trim_ws(slice_chars(cs, close_idx + 1, n))
    let exp_val = match parse_optional_exp_suffix(tail) {
      Ok(e) => e
      Err(err) => return Err(err)
    }
    let (inner_nom, inner_std) = match
      parse_nominal_std_str(inner, implicit_last_digit) {
      Ok(pair) => pair
      Err(err) => return Err(err)
    }
    let factor = pow10_int(exp_val)
    let nom = inner_nom * factor
    let sd = inner_std * factor
    if !nom.is_finite() || !sd.is_finite() {
      return Err(ParseError("overflow applying exponent in '\{s}'"))
    }
    return Ok((nom, sd))
  }

  // Check percentage form with optional parentheses around uncertainty, e.g. `2.037e5 (±3.27%)`
  if s.has_suffix("%)") {
    let mut open_idx = -1
    for i in 0..<n {
      if cs[i] == '(' {
        open_idx = i
        break
      }
    }
    if open_idx > 0 && cs[n - 1] == ')' {
      let left = trim_ws(slice_chars(cs, 0, open_idx))
      let mut right = trim_ws(slice_chars(cs, open_idx + 1, n - 2))
      if right.has_prefix("+/-") {
        right = trim_ws(
          slice_chars(chars_of(right), 3, chars_of(right).length()),
        )
      } else if right.has_prefix("+-") {
        right = trim_ws(
          slice_chars(chars_of(right), 2, chars_of(right).length()),
        )
      } else if right.has_prefix("±") {
        right = trim_ws(
          slice_chars(chars_of(right), 1, chars_of(right).length()),
        )
      } else {
        return Err(ParseError("expected +/- or ± before percentage in '\{s}'"))
      }
      let (nom, _, _) = match parse_scalar_float(left, true) {
        Ok(t) => t
        Err(err) => return Err(err)
      }
      let (pct, _, _) = match parse_scalar_float(right, false) {
        Ok(t) => t
        Err(err) => return Err(err)
      }
      return Ok((nom, nom.abs() * (pct / 100.0)))
    }
  }

  // Check top-level +/-, +-, or ± separator
  match find_pm_separator(cs) {
    Err(err) => return Err(err)
    Ok(Some((sep_start, sep_end))) => {
      let left = trim_ws(slice_chars(cs, 0, sep_start))
      let right = trim_ws(slice_chars(cs, sep_end, n))
      if left.is_empty() || right.is_empty() {
        return Err(ParseError("incomplete +/- expression '\{s}'"))
      }
      let (nom, _, _) = match parse_scalar_float(left, true) {
        Ok(t) => t
        Err(err) => return Err(err)
      }
      if right.has_suffix("%") {
        let pct_str = slice_chars(
          chars_of(right),
          0,
          chars_of(right).length() - 1,
        )
        let (pct, _, _) = match parse_scalar_float(pct_str, false) {
          Ok(t) => t
          Err(err) => return Err(err)
        }
        return Ok((nom, nom.abs() * (pct / 100.0)))
      }
      let (sd, _, _) = match parse_scalar_float(right, false) {
        Ok(t) => t
        Err(err) => return Err(err)
      }
      return Ok((nom, sd))
    }
    Ok(None) => ()
  }

  // Check shorthand parenthetical form: `1.23(4)`, `1.23(4)e-5`, `-0.00123(45)`, `72.1(2.2)`
  let mut open_idx = -1
  let mut close_idx = -1
  for i in 0..<n {
    if cs[i] == '(' {
      if open_idx >= 0 {
        return Err(ParseError("multiple '(' in '\{s}'"))
      }
      open_idx = i
    } else if cs[i] == ')' {
      if open_idx < 0 || close_idx >= 0 {
        return Err(ParseError("unexpected ')' in '\{s}'"))
      }
      close_idx = i
    }
  }
  if open_idx >= 0 {
    if close_idx < 0 {
      return Err(ParseError("unclosed '(' in '\{s}'"))
    }
    let main_str = trim_ws(slice_chars(cs, 0, open_idx))
    let uncert_str = trim_ws(slice_chars(cs, open_idx + 1, close_idx))
    let tail = trim_ws(slice_chars(cs, close_idx + 1, n))
    if main_str.is_empty() || uncert_str.is_empty() {
      return Err(ParseError("empty mantissa or uncertainty in '\{s}'"))
    }
    let exp_val = match parse_optional_exp_suffix(tail) {
      Ok(e) => e
      Err(err) => return Err(err)
    }
    let (mant, dec_digits) = match parse_decimal_mantissa(main_str, true) {
      Ok(pair) => pair
      Err(err) => return Err(err)
    }
    let factor = pow10_int(exp_val)
    let nom = mant * factor
    let ucs = chars_of(uncert_str)
    let mut has_dot = false
    for c in ucs {
      if c == '.' {
        has_dot = true
      } else if c < '0' || c > '9' {
        return Err(
          ParseError("invalid parenthetical uncertainty '(\{uncert_str})'"),
        )
      }
    }
    let sd_unscaled = if has_dot {
      match parse_decimal_mantissa(uncert_str, false) {
        Ok((u_val, _)) => u_val
        Err(err) => return Err(err)
      }
    } else {
      let u_val = @strings.parse_double(uncert_str) catch {
        _ =>
          return Err(
            ParseError("invalid integer uncertainty '(\{uncert_str})'"),
          )
      }
      u_val / pow10_int(dec_digits)
    }
    let sd = sd_unscaled * factor
    if !nom.is_finite() || !sd.is_finite() {
      return Err(ParseError("numeric overflow in '\{s}'"))
    }
    return Ok((nom, sd))
  }

  // Plain numeric literal without explicit uncertainty
  let (nom, dec_digits, exp_val) = match parse_scalar_float(s, true) {
    Ok(t) => t
    Err(err) => return Err(err)
  }
  let sd = if implicit_last_digit {
    pow10_int(exp_val - dec_digits)
  } else {
    0.0
  }
  Ok((nom, sd))
}

///|
/// Parse a scientific uncertainty string into a fresh `UFloat`, matching
/// `lmfit/uncertainties.ufloat_fromstr`.
///
/// Supported notations:
/// - Plus-minus: `"1.23+/-0.04"`, `"1.23 +/- 0.04"`, `"1.23±0.04"`, `"1.23+-0.04"`
/// - Factored exponent: `"(1.23+/-0.04)e-5"`, `"(1.23 ± 0.04) × 10⁻⁵"`
/// - Shorthand parentheses: `"1.23(4)"`, `"1.23(4)e-5"`, `"-0.00123(45)"`, `"72.1(2.2)"`
/// - Percentage uncertainty: `"23 ± 13%"`, `"2.037e5 (±3.27%)"`
/// - Plain scalar: `"1.23"` (default zero error; set `implicit_last_digit=true` for 1-ULP rule)
pub fn ufloat_fromstr(
  text : String,
  tag? : String,
  implicit_last_digit~ : Bool = false,
) -> Result[UFloat, UncertaintyError] {
  let (nom, sd) = match parse_nominal_std_str(text, implicit_last_digit) {
    Ok(pair) => pair
    Err(err) => return Err(err)
  }
  match tag {
    Some(t) => ufloat(nom, sd, tag=t)
    None => ufloat(nom, sd)
  }
}

///|
fn floor_log10(pos : Double) -> Int32 {
  let mut e = @math.floor(@math.log10(pos)).to_int()
  // Guard boundary rounding near exact powers of 10
  while pos / pow10_int(e) >= 10.0 {
    e += 1
  }
  while pos / pow10_int(e) < 1.0 {
    e -= 1
  }
  e
}

///|
/// Particle Data Group (PDG) significant-digit rounding rule for a positive standard
/// deviation, matching `uncertainties.formatting.PDG_precision`:
/// - Leading 3 digits in `[100, 354]` -> 2 significant digits
/// - Leading 3 digits in `[355, 949]` -> 1 significant digit
/// - Leading 3 digits in `[950, 999]` -> round up to `10^(exp+1)` with 2 significant digits
pub fn pdg_precision(std_dev : Double) -> (Int32, Double) {
  if !std_dev.is_finite() || std_dev <= 0.0 {
    return (1, std_dev)
  }
  let exp = floor_log10(std_dev)
  // Avoid underflow/overflow by splitting scale
  let (e_adj, factor) = if exp >= 0 {
    (exp - 2, 1.0)
  } else {
    (exp + 1, 1000.0)
  }
  let scaled = std_dev / pow10_int(e_adj) * factor
  let mut d3 = @math.floor(scaled + 1.0e-12).to_int()
  if d3 < 100 {
    d3 = 100
  }
  if d3 > 999 {
    d3 = 999
  }
  if d3 <= 354 {
    (2, std_dev)
  } else if d3 <= 949 {
    (1, std_dev)
  } else {
    (2, pow10_int(e_adj) * (1000.0 / factor))
  }
}

///|
fn round_positive_to_int64(val : Double, prec_exp : Int32) -> Int64 {
  let scaled = if prec_exp >= 0 {
    val / pow10_int(prec_exp)
  } else {
    val * pow10_int(-prec_exp)
  }
  @math.floor(scaled + 0.5).to_int64()
}

///|
fn int64_pow10(k : Int32) -> Int64 {
  let mut res : Int64 = 1L
  for _ in 0..<k {
    res = res * 10L
  }
  res
}

///|
/// Render non-negative integer `digits` scaled by `10^(-decimals)`.
fn format_scaled_int64(
  digits : Int64,
  decimals : Int32,
  negative : Bool,
) -> String {
  let sb = StringBuilder()
  if negative && digits > 0L {
    sb.write_char('-')
  }
  let raw = digits.to_string()
  if decimals <= 0 {
    sb.write_string(raw)
    for _ in 0..<-decimals {
      sb.write_char('0')
    }
    return sb.to_string()
  }
  let len = raw.length()
  if len <= decimals {
    sb.write_string("0.")
    for _ in 0..<(decimals - len) {
      sb.write_char('0')
    }
    sb.write_string(raw)
  } else {
    let cs = chars_of(raw)
    let dot_pos = len - decimals
    for i in 0..<dot_pos {
      sb.write_char(cs[i])
    }
    sb.write_char('.')
    for i in dot_pos..<len {
      sb.write_char(cs[i])
    }
  }
  sb.to_string()
}

///|
fn to_superscript_int(n : Int32) -> String {
  let s = n.to_string()
  let sb = StringBuilder()
  for c in s {
    let sup = match c {
      '-' => '⁻'
      '+' => '⁺'
      '0' => '⁰'
      '1' => '¹'
      '2' => '²'
      '3' => '³'
      '4' => '⁴'
      '5' => '⁵'
      '6' => '⁶'
      '7' => '⁷'
      '8' => '⁸'
      '9' => '⁹'
      _ => c
    }
    sb.write_char(sup)
  }
  sb.to_string()
}

///|
fn format_exact_zero_std(
  nom : Double,
  style : FormatStyle,
  scientific : Bool?,
) -> String {
  let use_sci = match scientific {
    Some(b) => b
    None => nom != 0.0 && (nom.abs() < 1.0e-3 || nom.abs() >= 1.0e6)
  }
  if use_sci && nom != 0.0 {
    let e = floor_log10(nom.abs())
    let mant = nom / pow10_int(e)
    let mant_s = mant.to_string()
    match style {
      PlusMinus => "(\{mant_s} +/- 0)e\{e}"
      PlusMinusUnicode => "(\{mant_s} ± 0) × 10\{to_superscript_int(e)}"
      Short => "\{mant_s}(0)e\{e}"
      Latex => "(\{mant_s} \\pm 0) \\times 10^{\{e}}"
    }
  } else {
    let nom_s = if nom == 0.0 { "0" } else { nom.to_string() }
    match style {
      PlusMinus => "\{nom_s} +/- 0"
      PlusMinusUnicode => "\{nom_s} ± 0"
      Short => "\{nom_s}(0)"
      Latex => "\{nom_s} \\pm 0"
    }
  }
}

///|
/// Format a `UFloat` in any supported `FormatStyle`, following the PDG 1–2 significant-digit
/// rounding rule by default (or an explicit `sig_digits` override) and optional `scientific`
/// exponent factoring.
pub fn format_ufloat(
  x : UFloat,
  style : FormatStyle,
  sig_digits? : Int32,
  scientific? : Bool,
) -> String {
  let nom = x.nominal
  let sd = x.std_dev()
  if !nom.is_finite() || !sd.is_finite() {
    return "\{nom} +/- \{sd}"
  }
  if sd == 0.0 {
    return format_exact_zero_std(nom, style, scientific)
  }
  let (k_sig, eff_std) = match sig_digits {
    Some(k) => (if k < 1 { 1 } else if k > 12 { 12 } else { k }, sd)
    None => pdg_precision(sd)
  }
  let std_exp = floor_log10(eff_std)
  let mut prec_exp = std_exp - (k_sig - 1)
  let mut err_int = round_positive_to_int64(eff_std, prec_exp)
  let upper = int64_pow10(k_sig)
  if err_int >= upper {
    prec_exp += 1
    err_int = round_positive_to_int64(eff_std, prec_exp)
  }
  let nom_neg = nom < 0.0
  let nom_int = round_positive_to_int64(nom.abs(), prec_exp)
  let eff_std_exp = prec_exp + (k_sig - 1)
  let ref_exp = if nom != 0.0 {
    let ne = floor_log10(nom.abs())
    if ne > eff_std_exp {
      ne
    } else {
      eff_std_exp
    }
  } else {
    eff_std_exp
  }
  let use_sci = match scientific {
    Some(b) => b
    None => ref_exp <= -4 || ref_exp >= 6
  }
  let common_exp : Int32? = if use_sci { Some(ref_exp) } else { None }
  let disp_prec_exp = match common_exp {
    Some(e) => prec_exp - e
    None => prec_exp
  }
  let decimals = -disp_prec_exp
  let nom_str = format_scaled_int64(nom_int, decimals, nom_neg)
  let err_str = format_scaled_int64(err_int, decimals, false)
  let short_err = if decimals >= 0 {
    err_int.to_string()
  } else {
    format_scaled_int64(err_int, decimals, false)
  }

  match common_exp {
    Some(e) =>
      match style {
        PlusMinus => "(\{nom_str} +/- \{err_str})e\{e}"
        PlusMinusUnicode =>
          "(\{nom_str} ± \{err_str}) × 10\{to_superscript_int(e)}"
        Short => "\{nom_str}(\{short_err})e\{e}"
        Latex => "(\{nom_str} \\pm \{err_str}) \\times 10^{\{e}}"
      }
    None =>
      match style {
        PlusMinus => "\{nom_str} +/- \{err_str}"
        PlusMinusUnicode => "\{nom_str} ± \{err_str}"
        Short => "\{nom_str}(\{short_err})"
        Latex => "\{nom_str} \\pm \{err_str}"
      }
  }
}

///|
/// Format as ASCII plus-minus notation, e.g. `"1.23 +/- 0.04"` or `"(1.23 +/- 0.04)e-5"`.
pub fn format_pm(x : UFloat, sig_digits? : Int32, scientific? : Bool) -> String {
  match (sig_digits, scientific) {
    (Some(k), Some(s)) =>
      format_ufloat(x, PlusMinus, sig_digits=k, scientific=s)
    (Some(k), None) => format_ufloat(x, PlusMinus, sig_digits=k)
    (None, Some(s)) => format_ufloat(x, PlusMinus, scientific=s)
    (None, None) => format_ufloat(x, PlusMinus)
  }
}

///|
/// Format as Unicode plus-minus notation, e.g. `"1.23 ± 0.04"` or `"(1.23 ± 0.04) × 10⁻⁵"`.
pub fn format_pm_unicode(
  x : UFloat,
  sig_digits? : Int32,
  scientific? : Bool,
) -> String {
  match (sig_digits, scientific) {
    (Some(k), Some(s)) =>
      format_ufloat(x, PlusMinusUnicode, sig_digits=k, scientific=s)
    (Some(k), None) => format_ufloat(x, PlusMinusUnicode, sig_digits=k)
    (None, Some(s)) => format_ufloat(x, PlusMinusUnicode, scientific=s)
    (None, None) => format_ufloat(x, PlusMinusUnicode)
  }
}

///|
/// Format in compact PDG parenthetical shorthand, e.g. `"1.23(4)"` or `"1.23(4)e-5"`.
pub fn format_short(
  x : UFloat,
  sig_digits? : Int32,
  scientific? : Bool,
) -> String {
  match (sig_digits, scientific) {
    (Some(k), Some(s)) => format_ufloat(x, Short, sig_digits=k, scientific=s)
    (Some(k), None) => format_ufloat(x, Short, sig_digits=k)
    (None, Some(s)) => format_ufloat(x, Short, scientific=s)
    (None, None) => format_ufloat(x, Short)
  }
}

///|
/// Format in LaTeX math notation, e.g. `"(1.23 \pm 0.04) \times 10^{-5}"`.
pub fn format_latex(
  x : UFloat,
  sig_digits? : Int32,
  scientific? : Bool,
) -> String {
  match (sig_digits, scientific) {
    (Some(k), Some(s)) => format_ufloat(x, Latex, sig_digits=k, scientific=s)
    (Some(k), None) => format_ufloat(x, Latex, sig_digits=k)
    (None, Some(s)) => format_ufloat(x, Latex, scientific=s)
    (None, None) => format_ufloat(x, Latex)
  }
}
