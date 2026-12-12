///|
/// Selected labels stay in design order. A blank scored as zero is marked
/// separately from an observed wrong answer.
pub struct Response {
  points : Double
  selected : Array[String]
  blank : Bool
} derive(ToJson)

///|
fn numeric_response(item : Item, raw : String) -> Double raise {
  let value = @json.parse(raw) catch {
    _ => fail(item.id + ": expected a decimal number")
  }
  guard value is Number(n, ..) && n >= item.minimum && n <= item.maximum else {
    fail(item.id + ": score outside the allowed range")
  }
  guard (item.kind != "scale" && item.kind != "binary") || n.floor() == n else {
    fail(item.id + ": expected an integer rating")
  }
  if item.reverse {
    item.minimum + item.maximum - n
  } else {
    n
  }
}

///|
fn selected_labels(item : Item, raw : String) -> Array[String] raise {
  let picked = Map([])
  for part in raw.split("|") {
    let token = part.trim().to_owned()
    guard item.choices.contains(token) else {
      fail(item.id + ": unrecognized choice " + token)
    }
    guard !picked.contains(token) else {
      fail(item.id + ": repeated choice " + token)
    }
    picked[token] = true
  }
  guard item.kind != "single" || picked.length() == 1 else {
    fail(item.id + ": expected one choice")
  }
  item.choices.filter(s => picked.contains(s))
}

///|
/// Score one observed response. Missing cells are handled by the table policy.
/// Partial credit is the fraction of keys selected minus the fraction of
/// distractors selected, floored at zero, then scaled to the item's weight.
pub fn Item::score(self : Item, text : String) -> Response raise {
  let raw = text.trim().to_owned()
  guard raw != "" else { fail(self.id + ": blank response") }
  guard self.keys_by_form.is_empty() else {
    fail("select a form with for_form before scoring")
  }
  if self.choices.is_empty() {
    return { points: numeric_response(self, raw), selected: [], blank: false, }
  }
  let selected = selected_labels(self, raw)
  let hits = selected.filter(s => self.keys.contains(s)).length()
  let misses = selected.length() - hits
  let fraction = if self.kind == "partial" {
    let gain = hits.to_double() / self.keys.length().to_double()
    let cost = misses.to_double() /
      (self.choices.length() - self.keys.length()).to_double()
    if gain > cost {
      gain - cost
    } else {
      0.0
    }
  } else if hits == self.keys.length() && misses == 0 {
    1.0
  } else {
    0.0
  }
  { points: fraction * self.maximum, selected, blank: false, }
}
