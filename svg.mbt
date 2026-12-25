///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&apos;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn fmt_fixed2(v : Double) -> String {
  let neg = v < 0.0
  let scaled = @math.floor(v.abs() * 100.0 + 0.5).to_int64()
  format_scaled_int64(scaled, 2, neg)
}

///|
fn fmt_fixed1(v : Double) -> String {
  let neg = v < 0.0
  let scaled = @math.floor(v.abs() * 10.0 + 0.5).to_int64()
  format_scaled_int64(scaled, 1, neg)
}

///|
fn fmt_compact_num(v : Double) -> String {
  if v == 0.0 {
    return "0"
  }
  let a = v.abs()
  if a >= 0.01 && a < 10000.0 {
    let scaled = @math.floor(a * 10000.0 + 0.5).to_int64()
    format_scaled_int64(scaled, 4, v < 0.0)
  } else {
    let e = floor_log10(a)
    let mant = a / pow10_int(e)
    let m_scaled = @math.floor(mant * 1000.0 + 0.5).to_int64()
    let m_str = format_scaled_int64(m_scaled, 3, v < 0.0)
    "\{m_str}e\{e}"
  }
}

///|
/// Render a standalone, zero-dependency Pareto Error Budget SVG chart for `target`.
///
/// Displays:
/// - Formatted PDG result & relative uncertainty in the header
/// - Horizontal variance-share bars sorted descending by source tag
/// - Per-source `±Δ_i` contribution, variance percentage, and cumulative Pareto line
/// - Audit certificate status badge (`CERTIFIED`) verifying variance additivity
pub fn render_error_budget_svg(
  title : String,
  target : UFloat,
  width~ : Int32 = 820,
  height~ : Int32 = 0,
) -> String {
  let budget = build_error_budget(title, target)
  let cert = audit_uncertainties([target])
  let entries = budget.entries
  let n_rows = if entries.length() > 0 { entries.length() } else { 1 }
  let row_h = 44
  let header_h = 92
  let footer_h = 46
  let computed_h = header_h + n_rows * row_h + footer_h
  let svg_h = if height > computed_h { height } else { computed_h }
  let svg_w = if width < 640 { 640 } else { width }

  let label_x = 24
  let bar_x = 185
  let bar_w = svg_w - 430
  let stats_x = bar_x + bar_w + 16
  let palette = [
    "#2563eb", "#0891b2", "#059669", "#d97706", "#7c3aed", "#dc2626", "#4f46e5",
    "#0d9488",
  ]

  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\{svg_w}\" height=\"\{svg_h}\" viewBox=\"0 0 \{svg_w} \{svg_h}\" font-family=\"-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, monospace\">\n",
  )
  // Background and card frame
  sb.write_string(
    "  <rect x=\"0\" y=\"0\" width=\"\{svg_w}\" height=\"\{svg_h}\" fill=\"#f8fafc\"/>\n",
  )
  sb.write_string(
    "  <rect x=\"10\" y=\"10\" width=\"\{svg_w - 20}\" height=\"\{svg_h - 20}\" rx=\"10\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1.2\"/>\n",
  )

  // Header
  let esc_title = xml_escape(title)
  let pm_str = xml_escape(format_pm_unicode(target))
  let short_str = xml_escape(format_short(target))
  let rel_str = match budget.relative_std_dev {
    Some(r) => " (rel \{fmt_fixed2(r * 100.0)}%)"
    None => ""
  }
  sb.write_string(
    "  <text x=\"24\" y=\"38\" font-size=\"17\" font-weight=\"700\" fill=\"#0f172a\">Error Budget: \{esc_title}</text>\n",
  )
  sb.write_string(
    "  <text x=\"24\" y=\"62\" font-size=\"13\" fill=\"#334155\">Result: \{pm_str}  [\{short_str}]\{xml_escape(rel_str)}</text>\n",
  )

  // Audit badge
  let badge_bg = if cert.certified { "#dcfce7" } else { "#fee2e2" }
  let badge_fg = if cert.certified { "#166534" } else { "#991b1b" }
  let badge_txt = if cert.certified { "CERTIFIED" } else { "AUDIT FAILED" }
  let bx = svg_w - 142
  sb.write_string(
    "  <rect x=\"\{bx}\" y=\"22\" width=\"118\" height=\"26\" rx=\"13\" fill=\"\{badge_bg}\" stroke=\"\{badge_fg}\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "  <text x=\"\{bx + 59}\" y=\"39\" text-anchor=\"middle\" font-size=\"11\" font-weight=\"700\" fill=\"\{badge_fg}\">\{badge_txt}</text>\n",
  )

  // Divider and column headers
  sb.write_string(
    "  <line x1=\"24\" y1=\"76\" x2=\"\{svg_w - 24}\" y2=\"76\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "  <text x=\"\{label_x}\" y=\"90\" font-size=\"11\" font-weight=\"600\" fill=\"#64748b\">SOURCE / TAG</text>\n",
  )
  sb.write_string(
    "  <text x=\"\{bar_x}\" y=\"90\" font-size=\"11\" font-weight=\"600\" fill=\"#64748b\">VARIANCE CONTRIBUTION (0% - 100%) &amp; PARETO</text>\n",
  )
  sb.write_string(
    "  <text x=\"\{stats_x}\" y=\"90\" font-size=\"11\" font-weight=\"600\" fill=\"#64748b\">SHARE / ±Δ_i / CUM</text>\n",
  )

  if entries.is_empty() {
    sb.write_string(
      "  <text x=\"\{bar_x}\" y=\"\{header_h + 28}\" font-size=\"13\" fill=\"#64748b\">Exact quantity (zero propagated uncertainty)</text>\n",
    )
  } else {
    // Vertical 25%, 50%, 75%, 100% gridlines
    let chart_top = header_h + 4
    let chart_bot = header_h + n_rows * row_h - 4
    for q in 1..<=4 {
      let gx = bar_x + bar_w * q / 4
      sb.write_string(
        "  <line x1=\"\{gx}\" y1=\"\{chart_top}\" x2=\"\{gx}\" y2=\"\{chart_bot}\" stroke=\"#f1f5f9\" stroke-width=\"1\"/>\n",
      )
    }

    let pareto_pts = StringBuilder()
    for i in 0..<entries.length() {
      let e = entries[i]
      let y0 = header_h + 10 + i * row_h
      let color = palette[i % palette.length()]
      let pct = e.variance_share * 100.0
      let cum_pct = e.cumulative_share * 100.0
      let fill_w = (e.variance_share * bar_w.to_double()).to_int()
      let draw_w = if fill_w < 2 && e.variance_share > 0.0 { 2 } else { fill_w }

      // Row background track
      sb.write_string(
        "  <rect x=\"\{bar_x}\" y=\"\{y0 + 4}\" width=\"\{bar_w}\" height=\"20\" rx=\"4\" fill=\"#f1f5f9\"/>\n",
      )
      // Filled variance share bar
      sb.write_string(
        "  <rect x=\"\{bar_x}\" y=\"\{y0 + 4}\" width=\"\{draw_w}\" height=\"20\" rx=\"4\" fill=\"\{color}\" opacity=\"0.88\"/>\n",
      )
      // Source label
      sb.write_string(
        "  <text x=\"\{label_x}\" y=\"\{y0 + 18}\" font-size=\"12\" font-weight=\"600\" fill=\"#1e293b\">\{xml_escape(e.label)}</text>\n",
      )
      // Right-hand stats
      let stat_txt = "\{fmt_fixed1(pct)}% | ±\{fmt_compact_num(e.contribution)} | Σ\{fmt_fixed1(cum_pct)}%"
      sb.write_string(
        "  <text x=\"\{stats_x}\" y=\"\{y0 + 18}\" font-size=\"11\" fill=\"#334155\">\{xml_escape(stat_txt)}</text>\n",
      )

      // Pareto cumulative marker point
      let px = bar_x + (e.cumulative_share * bar_w.to_double()).to_int()
      let py = y0 + 14
      if i > 0 {
        pareto_pts.write_char(' ')
      }
      pareto_pts.write_string("\{px},\{py}")
    }

    // Cumulative Pareto polyline + dots
    if entries.length() >= 2 {
      sb.write_string(
        "  <polyline points=\"\{pareto_pts.to_string()}\" fill=\"none\" stroke=\"#f97316\" stroke-width=\"2\" stroke-dasharray=\"4,2\"/>\n",
      )
    }
    for i in 0..<entries.length() {
      let e = entries[i]
      let y0 = header_h + 10 + i * row_h
      let px = bar_x + (e.cumulative_share * bar_w.to_double()).to_int()
      let py = y0 + 14
      sb.write_string(
        "  <circle cx=\"\{px}\" cy=\"\{py}\" r=\"3.5\" fill=\"#f97316\" stroke=\"#ffffff\" stroke-width=\"1\"/>\n",
      )
    }
  }

  // Footer
  let fy = svg_h - 22
  let sum_pct = fmt_fixed2(budget.sum_variance_shares * 100.0)
  sb.write_string(
    "  <line x1=\"24\" y1=\"\{fy - 18}\" x2=\"\{svg_w - 24}\" y2=\"\{fy - 18}\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "  <text x=\"24\" y=\"\{fy}\" font-size=\"11\" fill=\"#64748b\">yesuifengliu/uncertainties • Variance sum check: \{sum_pct}% • Additivity err: \{fmt_compact_num(cert.max_variance_additivity_error)} • Sources: \{cert.source_count}</text>\n",
  )
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
fn corr_color_hex(rho : Double) -> String {
  let clamped = if rho < -1.0 { -1.0 } else if rho > 1.0 { 1.0 } else { rho }
  let mag = clamped.abs()
  let intensity = (255.0 - mag * 185.0).to_int()
  let hex_digits = "0123456789abcdef"
  let cs = chars_of(hex_digits)
  let byte_hex = fn(v : Int32) -> String {
    let vv = if v < 0 { 0 } else if v > 255 { 255 } else { v }
    let sb = StringBuilder()
    sb.write_char(cs[vv / 16])
    sb.write_char(cs[vv % 16])
    sb.to_string()
  }
  let lo = byte_hex(intensity)
  if clamped >= 0.0 {
    // White -> Red/Coral for positive correlation
    "#ff\{lo}\{lo}"
  } else {
    // White -> Blue for negative correlation
    "#\{lo}\{lo}ff"
  }
}

///|
/// Render a standalone correlation matrix heatmap SVG (`-1` blue, `0` white, `+1` red).
pub fn render_correlation_matrix_svg(
  title : String,
  labels : Array[String],
  values : Array[UFloat],
  cell_size~ : Int32 = 64,
) -> Result[String, UncertaintyError] {
  let n = values.length()
  if labels.length() != n {
    return Err(
      DimensionMismatch(
        "labels length \{labels.length()} != values length \{n}",
      ),
    )
  }
  if n == 0 {
    return Err(DimensionMismatch("cannot render empty correlation matrix"))
  }
  let corr = match correlation_matrix(values) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let cs = if cell_size < 44 { 44 } else { cell_size }
  let pad_left = 110
  let pad_top = 86
  let svg_w = pad_left + n * cs + 36
  let svg_h = pad_top + n * cs + 44

  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\{svg_w}\" height=\"\{svg_h}\" viewBox=\"0 0 \{svg_w} \{svg_h}\" font-family=\"-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, monospace\">\n",
  )
  sb.write_string(
    "  <rect x=\"0\" y=\"0\" width=\"\{svg_w}\" height=\"\{svg_h}\" fill=\"#ffffff\"/>\n",
  )
  sb.write_string(
    "  <text x=\"20\" y=\"34\" font-size=\"16\" font-weight=\"700\" fill=\"#0f172a\">\{xml_escape(title)}</text>\n",
  )

  for j in 0..<n {
    let cx = pad_left + j * cs + cs / 2
    sb.write_string(
      "  <text x=\"\{cx}\" y=\"\{pad_top - 14}\" text-anchor=\"middle\" font-size=\"12\" font-weight=\"600\" fill=\"#334155\">\{xml_escape(labels[j])}</text>\n",
    )
  }
  for i in 0..<n {
    let ry = pad_top + i * cs
    sb.write_string(
      "  <text x=\"\{pad_left - 12}\" y=\"\{ry + cs / 2 + 4}\" text-anchor=\"end\" font-size=\"12\" font-weight=\"600\" fill=\"#334155\">\{xml_escape(labels[i])}</text>\n",
    )
    for j in 0..<n {
      let rx = pad_left + j * cs
      let rho = corr[i][j]
      let fill = corr_color_hex(rho)
      let txt_color = if rho.abs() > 0.65 { "#1e293b" } else { "#0f172a" }
      sb.write_string(
        "  <rect x=\"\{rx}\" y=\"\{ry}\" width=\"\{cs}\" height=\"\{cs}\" fill=\"\{fill}\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
      )
      sb.write_string(
        "  <text x=\"\{rx + cs / 2}\" y=\"\{ry + cs / 2 + 4}\" text-anchor=\"middle\" font-size=\"12\" font-weight=\"600\" fill=\"\{txt_color}\">\{fmt_fixed2(rho)}</text>\n",
      )
    }
  }
  sb.write_string(
    "  <text x=\"20\" y=\"\{svg_h - 14}\" font-size=\"11\" fill=\"#64748b\">Pearson correlation matrix (-1.0 blue .. 0.0 white .. +1.0 red)</text>\n",
  )
  sb.write_string("</svg>\n")
  Ok(sb.to_string())
}
