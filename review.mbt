///|
/// Quote labels to keep embedded newlines, delimiters and control characters
/// from changing the structure of a review.
fn quoted(text : String) -> String {
  Json(text).stringify()
}

///|
fn metric(value : Double?) -> String {
  match value {
    None => "n/a"
    Some(x) => x.to_string()
  }
}

///|
fn write_option(out : StringBuilder, option : OptionStats) -> Unit {
  let role = if option.keyed { "key" } else { "distractor" }
  let label = quoted(option.label)
  out.write_string("    \{label} (\{role}): \{option.selected} selected")
  out.write_string(", mean rest score " + metric(option.selected_rest_mean))
  if !option.flags.is_empty() {
    out.write_string(" [" + option.flags.join(", ") + "]")
  }
  out.write_char('\n')
}

///|
fn write_analysis(out : StringBuilder, block : Analysis) -> Unit {
  let rel = block.reliability
  out.write_string(
    "  Mean total: \{block.total.mean}, SD: " + metric(block.total.sd),
  )
  out.write_string(", alpha: " + metric(rel.alpha))
  if rel.alpha_reason is Some(reason) {
    out.write_string(" (" + reason + ")")
  }
  out.write_string(", KR-20: " + metric(rel.kr20))
  if rel.kr20_reason is Some(reason) {
    out.write_string(" (" + reason + ")")
  }
  out.write_char('\n')
  for item in block.items {
    out.write_string("  " + quoted(item.id))
    out.write_string(
      "  facility=\{item.facility}  item-rest=" + metric(item.corrected_r),
    )
    out.write_string("  alpha if deleted=" + metric(item.alpha_without))
    out.write_string("  blanks=\{item.submitted_blanks}\n")
    if item.groups is Some(g) {
      out.write_string("    upper - lower=\{g.discrimination}")
      out.write_string(
        " (upper n=\{g.upper_count}, lower n=\{g.lower_count})\n",
      )
    }
    if !item.flags.is_empty() {
      out.write_string("    Review: " + item.flags.join(", ") + "\n")
    }
    for option in item.options {
      write_option(out, option)
    }
  }
}

///|
/// A plain-text, cohort-level summary for instructors reviewing an export.
pub fn Report::review(self : Report) -> String {
  let out = StringBuilder()
  out.write_string("Item review | missing policy: " + self.missing + "\n")
  for form in self.forms {
    if form.form != "" {
      out.write_string("\nForm " + quoted(form.form) + "\n")
    }
    out.write_string("\{form.retained} of \{form.submitted} records retained")
    out.write_string(", \{form.excluded} excluded\n")
    write_analysis(out, form.overall)
    for section in form.sections {
      out.write_string("\nSection " + quoted(section.name) + "\n")
      write_analysis(out, section)
    }
  }
  out.write_string(
    "Flags identify items for review. Check the key and wording against the original questions.",
  )
  out.to_string()
}
