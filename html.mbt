///|
fn signals_text(flags : Array[String]) -> String {
  flags
  .map(flag => {
    match flag {
      "negative_item_rest" => "与余分负相关"
      "negative_key_correlation" => "答案与余分负相关"
      "positive_distractor_correlation" => "干扰项与余分正相关"
      "never_selected" => "无人选择"
      "constant_item" => "该题同分"
      "constant_rest" => "余分相同"
      "no_other_items" => "没有其余题"
      "one_record" => "仅有一份"
      "overlapping_tails" => "高低组重叠"
      _ => flag
    }
  })
  .join(" · ")
}

///|
fn missing_text(policy : String) -> String {
  match policy {
    "drop" => "排除整份"
    "zero" => "计零分"
    _ => "拒绝漏答"
  }
}

///|
fn escape_html(value : String) -> String {
  let out = StringBuilder()
  for ch in value {
    match ch {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      '\'' => out.write_string("&#39;")
      _ => out.write_char(ch)
    }
  }
  out.to_string()
}

///|
fn number(x : Double) -> String {
  if x.abs() > 1.0e8 || (x != 0.0 && x.abs() < 0.000001) {
    return x.to_string()
  }
  ((x * 1000000.0).round() / 1000000.0).to_string()
}

///|
fn shown(x : Double?) -> String {
  match x {
    Some(value) => number(value)
    None => "—"
  }
}

///|
fn percentage(x : Double) -> String {
  number(x * 100.0) + "%"
}

///|
fn range_text(band : Interval) -> String {
  let note = match band.status {
    "degenerate" => " · 重抽样结果相同"
    "undefined_estimate" => " · 原统计量无定义"
    "insufficient_valid_draws" => " · 有效次数不足"
    _ => ""
  }
  let span = if band.low is Some(lo) && band.high is Some(hi) {
    "[" + number(lo) + ", " + number(hi) + "]"
  } else {
    "—"
  }
  span + " · \{band.valid} 次有效" + note
}

///|
fn badge(name : String, value : String) -> String {
  "<div class=\"stat\"><span>" + name + "</span><b>" + value + "</b></div>"
}

///|
fn table_start(out : StringBuilder, headers : Array[String]) -> Unit {
  out.write_string("<div class=\"scroll\"><table><thead><tr>")
  for name in headers {
    out.write_string("<th>" + name + "</th>")
  }
  out.write_string("</tr></thead><tbody>")
}

///|
fn cells(out : StringBuilder, values : Array[String]) -> Unit {
  out.write_string("<tr>")
  for value in values {
    out.write_string("<td>" + escape_html(value) + "</td>")
  }
  out.write_string("</tr>")
}

///|
fn table_end(out : StringBuilder) -> Unit {
  out.write_string("</tbody></table></div>")
}

///|
fn explain_reason(reason : String?) -> String {
  match reason {
    Some("constant_total") => " · 总分相同"
    Some("fewer_than_two_items") => " · 不足两题"
    Some("fewer_than_two_records") => " · 不足两人"
    Some("requires_binary_items") => " · 仅适用二元题"
    _ => ""
  }
}

///|
fn report_analysis(
  out : StringBuilder,
  block : Analysis,
  intervals : Intervals?,
  whole : Bool,
) -> Unit {
  let rel = block.reliability
  let name = if whole {
    "整卷"
  } else {
    "分量表 · " + escape_html(block.name)
  }
  out.write_string(
    "<h3>" +
    name +
    "</h3><p>均分 <b>" +
    number(block.total.mean) +
    "</b>　α <b>" +
    shown(rel.alpha) +
    explain_reason(rel.alpha_reason) +
    "</b>　KR-20 <b>" +
    shown(rel.kr20) +
    explain_reason(rel.kr20_reason) +
    "</b></p>",
  )
  if intervals is Some(bands) {
    let alpha = if whole { bands.alpha } else { bands.sections[block.name] }
    out.write_string(
      "<p class=\"note\">α 区间 " + range_text(alpha) + "</p>",
    )
  }
  let headers = [
    "题号", "得分率", "校正相关", "高低组差", "删题后 α", "漏答",
  ]
  if whole && intervals is Some(_) {
    headers.push("得分率区间 · 比例")
  }
  headers.push("复核提示")
  table_start(out, headers)
  for item in block.items {
    let group = match item.groups {
      Some(g) => number(g.discrimination)
      None => "—"
    }
    let row = [
      item.id,
      percentage(item.facility),
      shown(item.corrected_r),
      group,
      shown(item.alpha_without),
      item.submitted_blanks.to_string(),
    ]
    if whole && intervals is Some(bands) {
      row.push(range_text(bands.facility[item.id]))
    }
    row.push(signals_text(item.flags))
    cells(out, row)
  }
  table_end(out)
  if whole && block.items.any(x => !x.options.is_empty()) {
    out.write_string("<h3>选项表现</h3>")
    table_start(out, [
      "题号", "选项", "性质", "选择人数", "选择率", "其余题均分",
      "与余分相关", "复核提示",
    ])
    for item in block.items {
      for opt in item.options {
        cells(out, [
          item.id,
          opt.label,
          if opt.keyed {
            "答案"
          } else {
            "干扰项"
          },
          opt.selected.to_string(),
          percentage(opt.proportion),
          shown(opt.selected_rest_mean),
          shown(opt.selection_rest_r),
          signals_text(opt.flags),
        ])
      }
    }
    table_end(out)
  }
}

///|
fn report_change(
  out : StringBuilder,
  c : Cohort,
  old : FormReport,
  summary : ChangeSummary,
) -> Unit {
  out.write_string(
    "<div class=\"impact\"><h3>修订答案的影响</h3><div class=\"stats\">",
  )
  out.write_string(
    badge("涨分", summary.gained.to_string()) +
    badge("降分", summary.lost.to_string()) +
    badge("不变", summary.unchanged.to_string()) +
    badge("平均分差", number(summary.mean_delta)),
  )
  out.write_string(
    "</div><p>原均分 " +
    number(summary.mean_before) +
    "　修订后 " +
    number(summary.mean_after) +
    "</p>",
  )
  if c.intervals is Some(bands) && bands.mean_delta is Some(delta) {
    out.write_string(
      "<p class=\"note\">配对均分差区间 " + range_text(delta) + "</p>",
    )
  }
  if c.revised is Some(after) && !summary.keys.is_empty() {
    table_start(out, [
      "题号", "原答案", "新答案", "原得分率", "新得分率", "原校正相关",
      "新校正相关",
    ])
    for key in summary.keys {
      for j, item in old.overall.items {
        if item.id == key.item {
          let revised = after.overall.items[j]
          cells(out, [
            key.item,
            key.before.join(" | "),
            key.after.join(" | "),
            percentage(item.facility),
            percentage(revised.facility),
            shown(item.corrected_r),
            shown(revised.corrected_r),
          ])
        }
      }
    }
    table_end(out)
  } else {
    out.write_string("<p>此卷答案未变。</p>")
  }
  out.write_string("</div>")
}

///|
fn report_contrasts(
  out : StringBuilder,
  comparisons : Array[Comparison],
) -> Unit {
  if comparisons.is_empty() {
    return
  }
  out.write_string(
    "<section><h2>差异对比</h2><p>差值按对比对象减参照对象计算。不同组的人员构成也可能造成差异。</p>",
  )
  for pair in comparisons {
    let axis = if pair.axis == "form" { "卷别" } else { "分组" }
    let context = if pair.within == "" {
      ""
    } else {
      " · " + escape_html(pair.within)
    }
    out.write_string(
      "<h3>" +
      axis +
      context +
      "　" +
      escape_html(pair.comparison) +
      " − " +
      escape_html(pair.reference) +
      "</h3>",
    )
    if pair.status == "ok" {
      out.write_string(
        "<p>对比 \{pair.comparison_count} 人　参照 \{pair.reference_count} 人　均分差 <b>" +
        shown(pair.total_mean_delta) +
        "</b></p>",
      )
      table_start(out, [
        "题号", "参照得分率", "对比得分率", "得分率差 · 百分点",
        "校正相关差",
      ])
      for item in pair.items {
        cells(out, [
          item.id,
          percentage(item.reference_facility),
          percentage(item.comparison_facility),
          number(item.facility_delta * 100.0),
          shown(item.corrected_r_delta),
        ])
      }
      table_end(out)
    } else {
      out.write_string(
        "<p>组别不存在或没有有效答卷 · " +
        escape_html(pair.status) +
        "</p>",
      )
    }
  }
  out.write_string("</section>")
}

///|
fn report_cohort(out : StringBuilder, c : Cohort) -> Unit {
  let title = if c.form == "" {
    "全部答卷"
  } else {
    "试卷 " + escape_html(c.form)
  }
  let group = match c.group {
    None => ""
    Some(g) => " / " + escape_html(g)
  }
  out.write_string("<section><h2>" + title + group + "</h2>")
  out.write_string(
    "<p>提交 \{c.submitted} 份　有效 \{c.retained} 份　排除 \{c.excluded} 份</p>",
  )
  guard c.analysis is Some(a) else {
    out.write_string("<p>没有可用答卷。</p></section>")
    return
  }
  if c.intervals is Some(bands) {
    out.write_string(
      "<p class=\"note\">95% 百分位区间 · 整行重抽样 \{bands.draws} 次 · 种子 " +
      bands.seed.unwrap_or(0).to_string() +
      "<br>原均分区间 " +
      range_text(bands.mean) +
      "</p>",
    )
    if c.retained < 30 {
      out.write_string(
        "<p class=\"warning\">样本较少，区间仅供探索。请结合原题和更多答卷复核。</p>",
      )
    }
  }
  if c.changes is Some(summary) {
    report_change(out, c, a, summary)
  }
  report_analysis(out, a.overall, c.intervals, true)
  for section in a.sections {
    report_analysis(out, section, c.intervals, false)
  }
  out.write_string("</section>")
}

///|
/// A standalone aggregate report. No scripts, external assets or individual
/// records. All user-controlled labels are encoded as HTML text.
pub fn Study::html(study : Study) -> String {
  let out = StringBuilder()
  out.write_string(
    (
      #|<!doctype html>
      #|<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
      #|<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
      #|<title>答卷质量分析 · MoonItemLab</title>
      #|<style>
      #|*{box-sizing:border-box}body{margin:0;background:#f3f5f4;color:#132f3a;font:15px/1.65 system-ui,"Microsoft YaHei",sans-serif;font-variant-numeric:tabular-nums}
      #|main{max-width:1110px;margin:auto;padding:32px 24px}header,section{padding:28px 32px;border-radius:14px;margin-bottom:20px}
      #|header{background:#113443;color:#fff;border-top:5px solid #39ceaa}header p{color:#ccdedf}small{color:#87e8cb;letter-spacing:.14em;font-weight:700}
      #|h1{font-size:clamp(24px,4vw,36px);letter-spacing:.01em;margin:6px 0}h2,h3{margin:0;line-height:1.4;overflow-wrap:anywhere}
      #|h2{font-size:23px}h3{font-size:17px;margin:24px 0 8px}p{margin:.5em 0;overflow-wrap:anywhere}
      #|section{background:#fff;border:1px solid #dde6e4}.stats{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin:18px 0 0}
      #|.stat{min-width:0;border-left:2px solid #40bca2;padding:0 12px}.stat span{opacity:.86;font-size:13px}.stat b{display:block;font-size:25px;overflow-wrap:anywhere}
      #|.scroll{overflow-x:auto;margin:12px 0}table{width:100%;border-collapse:collapse;font-size:14px}
      #|th,td{text-align:right;padding:10px;border-bottom:1px solid #e5ecec;min-width:5em;max-width:20em;overflow-wrap:anywhere}
      #|th{background:#edf4f3;color:#375e62;font-size:13px}th:first-child,td:first-child{text-align:left;font-weight:600}
      #|tbody tr:nth-child(even){background:#f9fbfa}.note,footer{color:#45616b;font-size:14px}
      #|.impact{border:1px solid #b8e5da;background:#f2fbf8;padding:16px 20px;border-radius:10px;margin:18px 0}.impact h3{margin:0}.impact b{color:#065d54}
      #|.warning{color:#8c4a04}.signal{color:#963d0b;font-weight:600}footer{padding:0 10px 20px}
      #|@media(max-width:650px){main{padding:10px}.scroll{border-right:2px solid #b8e5da}.scroll:before{content:"横向滑动查看完整表格";font-size:12px;color:#45616b}header,section{padding:18px 14px}.stats{grid-template-columns:repeat(2,minmax(0,1fr))}table{min-width:630px}.stat b{font-size:21px}}
      #|@media print{@page{size:A4 landscape;margin:12mm}body,header,section,main{background:white;color:black;margin:0;padding:0}header,section{padding:8px;border:none}
      #|header p,small{color:#123}.impact{break-inside:avoid}.impact h3{margin:0}h3{margin-top:12px}h2,h3,thead{break-after:avoid}tr,.stats{break-inside:avoid}.scroll{overflow:visible}table{table-layout:fixed;min-width:0;font-size:9pt}th,td{min-width:0;padding:4px;font-size:9pt}thead{display:table-header-group}}
      #|</style></head><body><main><header><small>MOONITEMLAB　/　REVIEW</small><h1>答卷质量分析</h1>
    ),
  )
  let mut submitted = 0
  let mut retained = 0
  let mut forms = 0
  let mut changed = 0
  let signals = []
  for c in study.cohorts {
    if c.group is Some(_) {
      continue
    }
    submitted += c.submitted
    retained += c.retained
    forms += 1
    if c.changes is Some(summary) {
      changed += summary.gained + summary.lost
    }
    if c.analysis is Some(a) {
      for item in a.overall.items {
        if item.flags.contains("negative_item_rest") {
          let prefix = if c.form == "" { "" } else { c.form + " / " }
          signals.push(prefix + item.id)
        }
      }
    }
  }
  let label = study.rules_label.unwrap_or("未指定")
  out.write_string(
    "<p>规则 " +
    escape_html(label) +
    "　·　漏答策略 " +
    missing_text(study.missing) +
    "</p><div class=\"stats\">",
  )
  out.write_string(
    badge("提交答卷", submitted.to_string()) +
    badge("有效答卷", retained.to_string()) +
    badge("试卷种类", forms.to_string()),
  )
  if study.cohorts.any(c => c.changes is Some(_)) {
    out.write_string(badge("总分变化人数", changed.to_string()))
  } else {
    out.write_string(badge("负相关题数", signals.length().to_string()))
  }
  out.write_string("</div></header>")
  if !signals.is_empty() {
    out.write_string(
      "<section><h2>建议复核</h2><p class=\"signal\">" +
      escape_html(signals.join("、")) +
      "</p><p>题目得分与其余题总分呈负相关。请检查题目表述和答案，不能仅凭这一项认定错题。</p></section>",
    )
  }
  report_contrasts(out, study.comparisons)
  for c in study.cohorts {
    report_cohort(out, c)
  }
  out.write_string(
    "<footer>各项统计以原规则为准，修订结果单列。校正相关使用其余题总分。高低组差按余分排序，取两端各 27% 并保留并列。— 表示条件不足，不能按零解释。<br>漏答数含已排除答卷。选项比例以有效份数为分母，多选可超过 100%。个体分差请另行在本地核对。</footer></main></body></html>",
  )
  out.to_string()
}
