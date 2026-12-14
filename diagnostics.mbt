///|
/// Selection proportions use all retained rows. Multi-select proportions
/// are independent events; they do not generally sum to one.
pub struct OptionStats {
  label : String
  keyed : Bool
  selected : Int32
  proportion : Double
  selected_rest_mean : Double?
  other_rest_mean : Double?
  selection_rest_r : Double?
  flags : Array[String]
} derive(ToJson)

///|
pub struct ItemStats {
  id : String
  kind : String
  section : String
  submitted_blanks : Int32
  scores : Summary
  facility : Double
  full_credit_count : Int32
  corrected_r : Double?
  groups : TailGroups?
  alpha_without : Double?
  flags : Array[String]
  options : Array[OptionStats]
} derive(ToJson)

///|
fn choice_diagnostics(
  item : Item,
  rows : Array[ScoredRow],
  index : Int32,
  rest : Array[Double],
) -> Array[OptionStats] {
  item.choices.map(label => {
    let keyed = item.keys.contains(label)
    let chosen = []
    let other = []
    let indicators = []
    for i, row in rows {
      if row.responses[index].selected.contains(label) {
        chosen.push(rest[i])
        indicators.push(1.0)
      } else {
        other.push(rest[i])
        indicators.push(0.0)
      }
    }
    let r = correlation(indicators, rest)
    let flags = []
    if chosen.is_empty() {
      flags.push("never_selected")
    }
    if r is Some(value) {
      if keyed && value < 0.0 {
        flags.push("negative_key_correlation")
      }
      if !keyed && value > 0.0 {
        flags.push("positive_distractor_correlation")
      }
    }
    {
      label,
      keyed,
      selected: chosen.length(),
      proportion: chosen.length().to_double() / rows.length().to_double(),
      selected_rest_mean: if chosen.is_empty() {
        None
      } else {
        Some(average(chosen))
      },
      other_rest_mean: if other.is_empty() {
        None
      } else {
        Some(average(other))
      },
      selection_rest_r: r,
      flags,
    }
  })
}

///|
/// Compute rest scores from the other columns, avoiding cancellation when
/// the omitted item is much larger than the remaining scores.
fn omit_column(
  columns : Array[Array[Double]],
  omitted : Int32,
) -> (Array[Double], Double) {
  let rest = Array::make(columns[omitted].length(), 0.0)
  let mut sum_ss = 0.0
  for i, column in columns {
    if i == omitted {
      continue
    }
    for j, value in column {
      rest[j] += value
    }
    sum_ss += centered_sum(column, average(column))
  }
  normalize_constant_total(rest)
  (rest, sum_ss)
}

///|
fn item_diagnostics(
  item : Item,
  form : ScoredForm,
  index : Int32,
  columns : Array[Array[Double]],
  position : Int32,
) -> ItemStats {
  let scores = columns[position]
  let summary = describe(scores)
  let (rest, remaining_ss) = omit_column(columns, position)
  let corrected_r = correlation(scores, rest)
  let groups = tail_groups(item, scores, rest)
  let alpha_without = coefficient(
    columns.length() - 1,
    remaining_ss,
    centered_sum(rest, average(rest)),
  )
  let flags = []
  if scores.length() == 1 {
    flags.push("one_record")
  }
  if summary.minimum == summary.maximum {
    flags.push("constant_item")
  }
  if columns.length() == 1 {
    flags.push("no_other_items")
  } else if rest.all(v => v == rest[0]) {
    flags.push("constant_rest")
  }
  if corrected_r is Some(value) && value < 0.0 {
    flags.push("negative_item_rest")
  }
  if groups is None {
    flags.push("overlapping_tails")
  }
  {
    id: item.id,
    kind: item.kind,
    section: item.section,
    scores: summary,
    submitted_blanks: form.blanks[index],
    facility: (summary.mean - item.minimum) / (item.maximum - item.minimum),
    full_credit_count: scores.filter(x => x == item.maximum).length(),
    corrected_r,
    groups,
    alpha_without,
    flags,
    options: choice_diagnostics(item, form.rows, index, rest),
  }
}

///|
/// Item-rest statistics and reliability for one full form or a named section.
pub struct Analysis {
  name : String
  total : Summary
  reliability : Reliability
  items : Array[ItemStats]
} derive(ToJson)

///|
fn analyze_subset(
  design : Design,
  form : ScoredForm,
  indices : Array[Int32],
  name : String,
) -> Analysis {
  let columns = indices.map(index => {
    form.rows.map(row => row.responses[index].points)
  })
  let totals = Array::make(form.rows.length(), 0.0)
  let mut binary = true
  for i, column in columns {
    let item = design.items[indices[i]]
    if item.maximum != 1.0 ||
      item.minimum != 0.0 ||
      !(item.kind == "single" ||
      item.kind == "multiple" ||
      item.kind == "binary" ||
      item.kind == "scale") {
      binary = false
    }
    for j, value in column {
      totals[j] += value
    }
  }
  normalize_constant_total(totals)
  let items = Array::makei(indices.length(), i => {
    let index = indices[i]
    item_diagnostics(design.items[index], form, index, columns, i)
  })
  {
    name,
    total: describe(totals),
    reliability: reliability(columns, totals, binary),
    items,
  }
}

///|
/// Analyze a response CSV by form, keeping person-level scores out of the summary.
pub struct FormReport {
  form : String
  submitted : Int32
  retained : Int32
  excluded : Int32
  overall : Analysis
  sections : Array[Analysis]
} derive(ToJson)

///|
pub struct Report {
  missing : String
  forms : Array[FormReport]
} derive(ToJson)

///|
/// Analyze all forms and named subscales using the same retained rows within
/// each form. Blank counts refer to all submissions before row exclusion.
pub fn analyze(design_json : String, responses_csv : String) -> Report raise {
  let design = parse_design(design_json)
  analyze_table(design, design.score_csv(responses_csv))
}

///|
fn analyze_table(design : Design, table : ScoreTable) -> Report raise {
  let indices = Array::makei(design.items.length(), i => i)
  let sections = []
  let members : Map[String, Array[Int32]] = Map([])
  for i, item in design.items {
    if item.section == "" {
      continue
    }
    if !members.contains(item.section) {
      members[item.section] = []
      sections.push(item.section)
    }
    members[item.section].push(i)
  }
  let forms = table.forms.map(form => {
    let variant = design.for_form(form.name)
    let retained = form.rows.length()
    let excluded = form.excluded.length()
    {
      form: form.name,
      submitted: retained + excluded,
      retained,
      excluded,
      overall: analyze_subset(variant, form, indices, "overall"),
      sections: sections.map(name => {
        analyze_subset(variant, form, members[name], name)
      }),
    }
  })
  { missing: design.missing, forms, }
}
