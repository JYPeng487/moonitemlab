///|
/// Validated scoring rule. Choice labels are case-sensitive, and the
/// delimiter "|" is reserved for selections in multiple response cells.
pub struct Item {
  id : String
  kind : String
  section : String
  choices : Array[String]
  keys : Array[String]
  minimum : Double
  maximum : Double
  reverse : Bool
}

///|
pub struct Design {
  missing : String
  items : Array[Item]
}

///|
fn validate_fields(
  values : Map[String, Json],
  allowed : Array[String],
  context : String,
) -> Unit raise {
  for field in values.keys() {
    guard allowed.contains(field) else {
      fail(context + ": unknown field " + field)
    }
  }
}

///|
fn label(value : Json, context : String) -> String raise {
  guard value is String(s) && !s.trim_space().is_empty() && s.trim_space() == s else {
    fail(context + ": expected nonblank text without outer whitespace")
  }
  s
}

///|
fn required(obj : Map[String, Json], field : String) -> Json raise {
  guard obj.get(field) is Some(value) else { fail("missing field " + field) }
  value
}

///|
fn labels(obj : Map[String, Json], field : String) -> Array[String] raise {
  guard required(obj, field) is Array(values) && !values.is_empty() else {
    fail(field + " needs a nonempty array")
  }
  let result = []
  for value in values {
    let s = label(value, field)
    guard !s.contains("|") && !result.contains(s) else {
      fail(field + ": duplicate label or reserved delimiter in " + s)
    }
    result.push(s)
  }
  result
}

///|
fn bound(obj : Map[String, Json], name : String) -> Double raise {
  guard required(obj, name).as_number() is Some(n) && n.abs() <= 1.0e9 else {
    fail(name + " must be a finite number within ±1e9")
  }
  n
}

///|
fn read_item(obj : Map[String, Json]) -> Item raise {
  let id = label(required(obj, "id"), "id")
  guard id != "id" && id != "form" else { fail("reserved column " + id) }
  let kind = label(required(obj, "type"), id)
  let section = match obj.get("section") {
    None => ""
    Some(value) => label(value, id)
  }
  let allowed = ["id", "type", "section", "max"]
  let mut choices = []
  let mut keys = []
  let mut minimum = 0.0
  let mut reverse = false
  let maximum = if obj.contains("max") { bound(obj, "max") } else { 1.0 }
  match kind {
    "single" | "multiple" | "partial" => {
      allowed.push("choices")
      allowed.push("keys")
      choices = labels(obj, "choices")
      keys = labels(obj, "keys")
      guard choices.length() >= 2 && keys.all(s => choices.contains(s)) else {
        fail(id + ": need at least two choices and valid answer labels")
      }
      guard kind != "single" || keys.length() == 1 else {
        fail(id + ": single choice needs exactly one key")
      }
      guard kind != "partial" || keys.length() < choices.length() else {
        fail(id + ": partial scoring requires at least one distractor")
      }
    }
    "scale" => {
      allowed.push("min")
      allowed.push("reverse")
      minimum = bound(obj, "min")
      guard obj.contains("max") &&
        minimum.floor() == minimum &&
        maximum.floor() == maximum else {
        fail(id + ": integer scale bounds required")
      }
      reverse = match obj.get("reverse") {
        Some(True) => true
        Some(False) | None => false
        _ => fail(id + ": reverse must be true or false")
      }
    }
    "score" => ()
    _ => fail(id + ": unknown item type " + kind)
  }
  validate_fields(obj, allowed, id)
  guard maximum > minimum && maximum - minimum >= 1.0e-9 else {
    fail(id + ": invalid score range")
  }
  { id, kind, section, choices, keys, minimum, maximum, reverse, }
}

///|
/// Parse and validate the entire JSON specification before scoring any records.
pub fn parse_design(text : String) -> Design raise {
  guard @json.parse(text) is Object(obj) else { fail("expected design object") }
  validate_fields(obj, ["items", "missing"], "design")
  let missing = match obj.get("missing") {
    Some(value) => label(value, "missing")
    None => "reject"
  }
  guard ["reject", "drop", "zero"].contains(missing) else {
    fail("missing must be reject, drop or zero")
  }
  guard required(obj, "items") is Array(values) && !values.is_empty() else {
    fail("expected a nonempty list of items")
  }
  let ids = Map([])
  let items = []
  for i, value in values {
    guard value is Object(fields) else { fail("invalid item at index \{i}") }
    let item = read_item(fields)
    guard !ids.contains(item.id) else { fail("duplicate item " + item.id) }
    guard missing != "zero" || item.kind != "scale" else {
      fail("zero imputation is not a scale response")
    }
    ids[item.id] = true
    items.push(item)
  }
  { missing, items, }
}
