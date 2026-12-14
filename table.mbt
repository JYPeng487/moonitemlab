///|
/// Scores and selections are aligned with the design's item order.
pub struct ScoredRow {
  id : String
  responses : Array[Response]
  total : Double
} derive(ToJson)

///|
pub struct ScoredForm {
  name : String
  rows : Array[ScoredRow]
  excluded : Array[String]
  blanks : Array[Int32]
} derive(ToJson)

///|
pub struct ScoreTable {
  item_ids : Array[String]
  forms : Array[ScoredForm]
} derive(ToJson)

///|
fn columns_for(
  design : Design,
  headers : Array[String],
) -> Map[String, Int32] raise {
  let positions = Map([])
  for i, raw in headers {
    let name = raw.trim().to_owned()
    guard name != "" && !positions.contains(name) else {
      fail("empty or repeated column: " + name)
    }
    positions[name] = i
  }
  guard positions.contains("id") else { fail("missing id column") }
  for item in design.items {
    guard positions.contains(item.id) else {
      fail("missing item column: " + item.id)
    }
  }
  let expected = design.items.length() +
    (if positions.contains("form") { 2 } else { 1 })
  guard positions.length() == expected else {
    fail("unexpected response column")
  }
  positions
}

///|
fn score_record(
  design : Design,
  positions : Map[String, Int32],
  fields : Array[String],
  form : ScoredForm,
  id : String,
) -> Unit raise {
  let answers = []
  let mut sum = 0.0
  let mut excluded = false
  for i, item in design.items {
    let raw = fields[positions[item.id]]
    if raw.trim().is_empty() {
      form.blanks[i] += 1
      match design.missing {
        "reject" => fail(item.id + ": missing response")
        "drop" => excluded = true
        _ => answers.push({ points: 0.0, selected: [], blank: true, })
      }
    } else {
      // Even a row marked for exclusion can expose an invalid response.
      let answer = item.score(raw)
      answers.push(answer)
      sum += answer.points
    }
  }
  if excluded {
    form.excluded.push(id)
  } else {
    form.rows.push({ id, responses: answers, total: sum, })
  }
}

///|
/// Group by optional form and apply the design's missing policy exactly once.
/// Reports retain per-item blank counts across all submitted records.
pub fn Design::score_csv(self : Design, text : String) -> ScoreTable raise {
  self.score_records(parse_csv(text))
}

///|
fn Design::score_records(
  self : Design,
  records : Array[Array[String]],
) -> ScoreTable raise {
  let positions = columns_for(self, records[0])
  let forms : Array[ScoredForm] = []
  let indices = Map([])
  let variants = []
  let seen : Map[(String, String), Bool] = Map([])
  for i = 1; i < records.length(); i = i + 1 {
    let fields = records[i]
    let id = fields[positions["id"]].trim().to_owned()
    guard id != "" else { fail("empty id in record \{i + 1}") }
    let name = match positions.get("form") {
      None => ""
      Some(index) => {
        let name = fields[index].trim().to_owned()
        guard name != "" else { fail("missing form in record \{i + 1}") }
        name
      }
    }
    guard !seen.contains((name, id)) else {
      fail("duplicate id within form at record \{i + 1}")
    }
    seen[(name, id)] = true
    if !indices.contains(name) {
      variants.push(self.for_form(name))
      indices[name] = forms.length()
      forms.push({
        name,
        rows: [],
        excluded: [],
        blanks: Array::make(self.items.length(), 0),
      })
    }
    score_record(
      variants[indices[name]],
      positions,
      fields,
      forms[indices[name]],
      id,
    ) catch {
      err => fail("record \{i + 1}: " + err.to_string())
    }
  }
  guard !forms.is_empty() else { fail("no response rows") }
  for form in forms {
    guard !form.rows.is_empty() else {
      fail("no usable rows for form " + form.name)
    }
  }
  { item_ids: self.items.map(item => item.id), forms, }
}
