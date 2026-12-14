///|
/// Net scoring impact can cancel even when every mark changed. Only
/// suppress round-off relative to the magnitude of the changes themselves.
fn net_change(values : Array[Double]) -> Double {
  let mut sum = 0.0
  let mut err = 0.0
  let mut magnitude = 0.0
  for value in values {
    let term = value - err
    let next = sum + term
    err = next - sum - term
    sum = next
    magnitude += value.abs()
  }
  if sum.abs() <= magnitude * 1.0e-14 {
    0.0
  } else {
    sum
  }
}

///|
/// Only questions with a changed key are listed, including zero deltas.
pub struct MarkChange {
  item : String
  before : Double
  after : Double
  delta : Double
} derive(ToJson)

///|
pub struct PersonChange {
  id : String
  before : Double
  after : Double
  delta : Double
  changes : Array[MarkChange]
} derive(ToJson)

///|
pub struct KeyChange {
  item : String
  before : Array[String]
  after : Array[String]
} derive(ToJson)

///|
pub struct ChangeSummary {
  keys : Array[KeyChange]
  retained : Int32
  excluded : Int32
  gained : Int32
  lost : Int32
  unchanged : Int32
  mean_before : Double
  mean_after : Double
  mean_delta : Double
} derive(ToJson)

///|
pub struct Exclusion {
  id : String
  blanks : Array[String]
} derive(ToJson)

///|
pub struct RescoredForm {
  form : String
  summary : ChangeSummary
  rows : Array[PersonChange]
  excluded : Array[Exclusion]
} derive(ToJson)

///|
pub struct Rescoring {
  forms : Array[RescoredForm]
} derive(ToJson)

///|
fn check_field(same : Bool, item : String, field : String) -> Unit raise {
  guard same else { fail(item + ": rescoring cannot change " + field) }
}

///|
/// Align by identifier. A change to eligibility or the point scale cannot
/// be attributed to a key correction.
fn aligned_revision(old : Design, revision : String) -> Design raise {
  let new = parse_design(revision)
  check_field(old.missing == new.missing, "design", "missing")
  check_field(old.items.length() == new.items.length(), "design", "item count")
  let by_id = Map([])
  for x in new.items {
    by_id[x.id] = x
  }
  let items = old.items.map(a => {
    guard by_id.get(a.id) is Some(b) else {
      fail("missing revised item " + a.id)
    }
    check_field(a.kind == b.kind, a.id, "type")
    check_field(a.section == b.section, a.id, "section")
    check_field(a.minimum == b.minimum, a.id, "min")
    check_field(a.maximum == b.maximum, a.id, "max")
    check_field(a.reverse == b.reverse, a.id, "reverse")
    check_field(a.choices == b.choices, a.id, "choices")
    b
  })
  { items, missing: old.missing, }
}

///|
fn key_updates(a : Design, b : Design) -> (Array[Int32], Array[KeyChange]) {
  let positions = []
  let keys = []
  for j, x in a.items {
    let y = b.items[j]
    if x.keys.length() != y.keys.length() ||
      !x.keys.all(k => y.keys.contains(k)) {
      positions.push(j)
      keys.push(KeyChange::{ item: x.id, before: x.keys, after: y.keys, })
    }
  }
  (positions, keys)
}

///|
fn score_changes(
  row : ScoredRow,
  revised : Design,
  indices : Array[Int32],
) -> PersonChange raise {
  let changes = []
  let mut total = 0.0

  let mut index = 0
  for j, response in row.responses {
    if index < indices.length() && indices[index] == j {
      let item = revised.items[j]
      let before = response.points
      let after = if response.blank {
        0.0
      } else {
        item.score(response.selected.join("|")).points
      }
      changes.push(MarkChange::{
        item: item.id,
        before,
        after,
        delta: after - before,
      })
      total += after

      index += 1
    } else {
      total += response.points
    }
  }
  {
    id: row.id,
    before: row.total,
    after: total,
    delta: net_change(changes.map(c => c.delta)),
    changes,
  }
}

///|
fn change_summary(
  keys : Array[KeyChange],
  rows : Array[PersonChange],
  excluded : Int32,
) -> ChangeSummary {
  let mut gained = 0
  let mut lost = 0
  for row in rows {
    if row.delta > 0.0 {
      gained += 1
    } else if row.delta < 0.0 {
      lost += 1
    }
  }
  {
    keys,
    retained: rows.length(),
    excluded,
    gained,
    lost,
    unchanged: rows.length() - gained - lost,
    mean_before: average(rows.map(r => r.before)),
    mean_after: average(rows.map(r => r.after)),
    mean_delta: net_change(rows.map(r => r.delta)) / rows.length().to_double(),
  }
}

///|
/// Re-score the same responses under an alternative answer key. Neither
/// input is modified. Rows are identified by the pair (form, id).
pub fn rescore(
  original : String,
  revision : String,
  csv : String,
) -> Rescoring raise {
  let design = parse_design(original)
  let revised = aligned_revision(design, revision)
  let records = parse_csv(csv)
  let table = design.score_records(records)
  let positions = columns_for(design, records[0])
  let reasons : Map[(String, String), Array[String]] = Map([])
  if design.missing == "drop" {
    for i = 1; i < records.length(); i = i + 1 {
      let cells = records[i]
      let blanks = table.item_ids.filter(id => {
        cells[positions[id]].trim().is_empty()
      })
      if !blanks.is_empty() {
        let name = match positions.get("form") {
          Some(j) => cells[j].trim().to_owned()
          None => ""
        }
        reasons[(name, cells[positions["id"]].trim().to_owned())] = blanks
      }
    }
  }
  let forms = table.forms.map(form => {
    let a = design.for_form(form.name)
    let b = revised.for_form(form.name)
    let (indices, keys) = key_updates(a, b)
    let rows = form.rows.map(row => score_changes(row, b, indices))
    let excluded = form.excluded.map(id => Exclusion::{
      id,
      blanks: reasons[(form.name, id)],
    })
    RescoredForm::{
      form: form.name,
      rows,
      excluded,
      summary: change_summary(keys, rows, excluded.length()),
    }
  })
  { forms, }
}
