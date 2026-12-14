///|
/// A group is nested in a form. A missing group field denotes the whole form.
/// A submitted but completely excluded group keeps its counts and has no analysis.
pub struct Cohort {
  form : String
  group : String?
  submitted : Int32
  retained : Int32
  excluded : Int32
  analysis : FormReport?
  revised : FormReport?
  changes : ChangeSummary?
  intervals : Intervals?
} derive(ToJson)

///|
pub struct Comparison {
  axis : String
  within : String
  reference : String
  comparison : String
  status : String
  reference_count : Int32
  comparison_count : Int32
  total_mean_delta : Double?
  items : Array[ItemContrast]
} derive(ToJson)

///|
pub struct Study {
  rules_label : String?
  group_by : String?
  missing : String
  cohorts : Array[Cohort]
  comparisons : Array[Comparison]
} derive(ToJson)

///|
priv struct Settings {
  rules_label : String?
  group_by : String?
  reference_form : String?
  reference_group : String?
  draws : Int32
  seed : Int32
}

///|
fn option_text(obj : Map[String, Json], name : String) -> String? raise {
  match obj.get(name) {
    None => None
    Some(value) => Some(label(value, name))
  }
}

///|
fn option_int(
  obj : Map[String, Json],
  name : String,
  fallback : Int32,
  maximum : Int32,
) -> Int32 raise {
  match obj.get(name) {
    None => fallback
    Some(Number(x, ..)) if x >= 1.0 &&
      x <= maximum.to_double() &&
      x.floor() == x => x.to_int()
    _ => fail(name + ": expected integer in 1.." + maximum.to_string())
  }
}

///|
fn read_settings(text : String) -> Settings raise {
  guard @json.parse(text) is Object(obj) else {
    fail("expected options object")
  }
  validate_fields(
    obj,
    [
      "rules_label", "group_by", "reference_form", "reference_group", "draws", "seed",
      "bootstrap",
    ],
    "options",
  )
  let group_by = option_text(obj, "group_by")
  let reference_group = option_text(obj, "reference_group")
  guard reference_group is None || group_by is Some(_) else {
    fail("reference_group needs group_by")
  }
  let enabled = match obj.get("bootstrap") {
    None => obj.contains("draws") || obj.contains("seed")
    Some(True) => true
    Some(False) => false
    _ => fail("bootstrap must be true or false")
  }
  guard enabled || !(obj.contains("draws") || obj.contains("seed")) else {
    fail("draws and seed require bootstrap")
  }
  {
    rules_label: option_text(obj, "rules_label"),
    group_by,
    reference_group,
    reference_form: option_text(obj, "reference_form"),
    draws: option_int(obj, "draws", if enabled { 1000 } else { 0 }, 100000),
    seed: option_int(obj, "seed", 1212, 2147483646),
  }
}

///|
/// Strip only the declared metadata column before applying the original
/// strict CSV contract. Group membership never changes record identity.
fn grouping(
  design : Design,
  records : Array[Array[String]],
  column : String,
) -> Array[String] raise {
  guard column != "id" &&
    column != "form" &&
    !design.items.any(x => x.id == column) else {
    fail("group_by conflicts with a required column: " + column)
  }
  let mut found = -1
  for j, header in records[0] {
    if header.trim() == column {
      guard found == -1 else { fail("repeated grouping column " + column) }
      found = j
    }
  }
  guard found >= 0 else { fail("missing grouping column " + column) }
  let groups = []
  for i, row in records {
    let group = row[found].trim().to_owned()
    guard group != "" else { fail("empty group in record \{i+1}") }
    groups.push(group)
    records[i] = Array::makei(row.length() - 1, j => {
      row[if j < found { j } else { j + 1 }]
    })
  }
  groups
}

///|
fn partition(
  design : Design,
  table : ScoreTable,
  records : Array[Array[String]],
  membership : Array[String],
  names : Array[String],
) -> Map[(String, String), ScoredForm] raise {
  let pos = columns_for(design, records[0])
  let kept : Map[(String, String), ScoredRow] = Map([])
  for form in table.forms {
    for row in form.rows {
      kept[(form.name, row.id)] = row
    }
  }
  let partitions : Map[(String, String), ScoredForm] = Map([])
  for i = 1; i < records.length(); i = i + 1 {
    let cells = records[i]
    let form = match pos.get("form") {
      None => ""
      Some(j) => cells[j].trim().to_owned()
    }
    let id = cells[pos["id"]].trim().to_owned()
    let group = membership[i]
    if !names.contains(group) {
      names.push(group)
    }
    let key = (form, group)
    if !partitions.contains(key) {
      partitions[key] = {
        name: form,
        rows: [],
        excluded: [],
        blanks: Array::make(table.item_ids.length(), 0),
      }
    }
    let bucket = partitions[key]
    match kept.get((form, id)) {
      Some(row) => bucket.rows.push(row)
      None => bucket.excluded.push(id)
    }
    for j, item in table.item_ids {
      if cells[pos[item]].trim().is_empty() {
        bucket.blanks[j] += 1
      }
    }
  }
  partitions
}

///|
fn describe_cohort(
  design : Design,
  form : ScoredForm,
  group : String?,
  options : Settings,
  revised : Design?,
) -> Cohort raise {
  let retained = form.rows.length()
  let excluded = form.excluded.length()
  let submitted = retained + excluded
  if retained == 0 {
    return {
      form: form.name,
      group,
      submitted,
      retained,
      excluded,
      analysis: None,
      revised: None,
      changes: None,
      intervals: None,
    }
  }
  let original = design.for_form(form.name)
  let table : ScoreTable = {
    forms: [form],
    item_ids: design.items.map(x => x.id),
  }
  let analysis = analyze_table(design, table).forms[0]
  let (changes, paired, updated) = match revised {
    Some(next) => {
      let b = next.for_form(form.name)
      let (indices, keys) = key_updates(original, b)
      let rows = form.rows.map(row => score_changes(row, b, indices))
      let updated_rows = Array::makei(form.rows.length(), i => {
        let changes_for_row = rows[i]
        let original_row = form.rows[i]
        let responses = original_row.responses.copy()
        for j, mark in changes_for_row.changes {
          let index = indices[j]
          responses[index] = { ..responses[index], points: mark.after, }
        }
        ScoredRow::{
          id: original_row.id,
          responses,
          total: changes_for_row.after,
        }
      })
      let updated_table = ScoreTable::{
        ..table,
        forms: [{ ..form, rows: updated_rows, }],
      }
      let after = analyze_table(next, updated_table).forms[0]
      (Some(change_summary(keys, rows, excluded)), Some(rows), Some(after))
    }
    None => (None, None, None)
  }
  let intervals = if options.draws > 0 {
    Some(
      draw_intervals(
        original.items,
        form.rows,
        paired,
        options.draws,
        options.seed,
        None,
      ),
    )
  } else {
    None
  }
  {
    form: form.name,
    group,
    submitted,
    retained,
    excluded,
    analysis: Some(analysis),
    revised: updated,
    changes,
    intervals,
  }
}

///|
fn add_comparison(
  out : Array[Comparison],
  axis : String,
  within : String,
  reference : String,
  comparison : String,
  a : Cohort?,
  b : Cohort?,
) -> Unit raise {
  if a is None && b is None {
    return
  }
  let reference_count = match a {
    Some(c) => c.retained
    None => 0
  }
  let comparison_count = match b {
    Some(c) => c.retained
    None => 0
  }
  if a is Some(left) &&
    b is Some(right) &&
    left.analysis is Some(ra) &&
    right.analysis is Some(rb) {
    let pair = Report::{
      missing: "",
      forms: [{ ..ra, form: reference, }, { ..rb, form: comparison, }],
    }
    let diff = pair.compare(reference)[0]
    out.push({
      axis,
      within,
      reference,
      comparison,
      reference_count,
      comparison_count,
      status: "ok",
      total_mean_delta: Some(diff.total_mean_delta),
      items: diff.items,
    })
  } else {
    let status = if a is None {
      "missing_reference"
    } else if b is None {
      "missing_comparison"
    } else {
      "no_retained_rows"
    }
    out.push({
      axis,
      within,
      reference,
      comparison,
      reference_count,
      comparison_count,
      status,
      total_mean_delta: None,
      items: [],
    })
  }
}

///|
/// Analyze whole forms and optional subgroups. Settings and alternative keys
/// are supplied as JSON. The aggregate result never embeds respondent IDs.
pub fn study(
  design_json : String,
  csv : String,
  options : String,
  revision? : String,
) -> Study raise {
  let settings = read_settings(options)
  let design = parse_design(design_json)
  let revised = match revision {
    Some(next) => Some(aligned_revision(design, next))
    None => None
  }
  let records = parse_csv(csv)
  let groups = []
  let membership = match settings.group_by {
    None => []
    Some(column) => grouping(design, records, column)
  }
  let table = design.score_records(records)
  let buckets = if membership.is_empty() {
    Map([])
  } else {
    partition(design, table, records, membership, groups)
  }
  let forms = table.forms.map(f => f.name)
  let ref_form = settings.reference_form.unwrap_or(forms[0])
  guard forms.contains(ref_form) else {
    fail("unknown reference form " + ref_form)
  }
  if settings.reference_group is Some(name) && !groups.contains(name) {
    fail("unknown reference group " + name)
  }
  let refs : Map[(String, String), Cohort] = Map([])
  let cohorts = []
  for form in table.forms {
    let full = describe_cohort(design, form, None, settings, revised)
    cohorts.push(full)
    refs[(form.name, "")] = full
    for name in groups {
      if buckets.get((form.name, name)) is Some(bucket) {
        let c = describe_cohort(design, bucket, Some(name), settings, revised)
        refs[(form.name, name)] = c
        cohorts.push(c)
      }
    }
  }
  let comparisons = []
  for form in forms {
    if form != ref_form {
      for group in ["", ..groups] {
        add_comparison(
          comparisons,
          "form",
          group,
          ref_form,
          form,
          refs.get((ref_form, group)),
          refs.get((form, group)),
        )
      }
    }
    if !groups.is_empty() {
      let ref_group = settings.reference_group.unwrap_or(groups[0])
      for group in groups {
        if group != ref_group {
          add_comparison(
            comparisons,
            "group",
            form,
            ref_group,
            group,
            refs.get((form, ref_group)),
            refs.get((form, group)),
          )
        }
      }
    }
  }
  {
    group_by: settings.group_by,
    rules_label: settings.rules_label,
    missing: design.missing,
    cohorts,
    comparisons,
  }
}
