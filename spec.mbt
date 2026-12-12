///|
/// Validated scoring rule. Choice labels are case-sensitive, and the
/// delimiter "|" is reserved for selections in multiple response cells.
pub struct Item {
  id : String
  kind : String
  section : String
  choices : Array[String]
  keys : Array[String]
  keys_by_form : Map[String, Array[String]]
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
  guard value is String(s) && !s.trim().is_empty() && s.trim() == s else {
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
  guard required(obj, name) is Number(n, ..) && n.abs() <= 1.0e9 else {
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
  let keys_by_form = Map([])
  let mut minimum = 0.0
  let mut reverse = false
  let maximum = if obj.contains("max") { bound(obj, "max") } else { 1.0 }
  match kind {
    "single" | "multiple" | "partial" => {
      allowed.push("choices")
      allowed.push("keys")
      allowed.push("keys_by_form")
      choices = labels(obj, "choices")
      guard obj.contains("keys") != obj.contains("keys_by_form") else {
        fail(id + ": supply exactly one of keys or keys_by_form")
      }
      if obj.contains("keys") {
        keys = labels(obj, "keys")
        check_keys(id, kind, choices, keys)
      } else {
        guard obj.get("keys_by_form") is Some(Object(by_form)) &&
          by_form.length() > 0 else {
          fail(id + ": expected an answer key for each form")
        }
        for name in by_form.keys() {
          ignore(label(Json(name), "form"))
          let answers = labels(by_form, name)
          check_keys(id, kind, choices, answers)
          keys_by_form[name] = answers
        }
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
    "binary" => {
      guard maximum == 1.0 else { fail(id + ": binary items use 0 and 1") }
    }
    "score" => ()
    _ => fail(id + ": unknown item type " + kind)
  }
  validate_fields(obj, allowed, id)
  guard maximum > minimum && maximum - minimum >= 1.0e-9 else {
    fail(id + ": invalid score range")
  }
  { id, kind, section, choices, keys, keys_by_form, minimum, maximum, reverse, }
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

///|
fn check_keys(
  id : String,
  kind : String,
  choices : Array[String],
  keys : Array[String],
) -> Unit raise {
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

///|
/// Resolve every variant before scoring, including items with blank responses.
pub fn Design::for_form(self : Design, name : String) -> Design raise {
  let items = self.items.map(item => {
    if item.keys_by_form.is_empty() {
      item
    } else {
      guard item.keys_by_form.get(name) is Some(keys) else {
        fail(item.id + ": missing key for form " + name)
      }
      { ..item, keys, keys_by_form: Map([]), }
    }
  })
  { ..self, items, }
}
