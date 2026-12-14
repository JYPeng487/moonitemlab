///|
/// Keep the exact score schema but convert one row at a time. Materializing
/// every response a second time as a Json object dominates peak RSS.
fn score_json(table : @lab.ScoreTable) -> String {
  let out = StringBuilder()
  out.write_string(
    "{\"item_ids\":" + Json(table.item_ids).stringify() + ",\"forms\":[",
  )
  for i, form in table.forms {
    if i > 0 {
      out.write_char(',')
    }
    out.write_string("{\"form\":" + Json(form.name).stringify() + ",\"rows\":[")
    for j, row in form.rows {
      if j > 0 {
        out.write_char(',')
      }
      out.write_string(Json(row).stringify())
    }
    out.write_string(
      "],\"excluded\":" +
      Json(form.excluded).stringify() +
      ",\"blanks\":" +
      Json(form.blanks).stringify() +
      "}",
    )
  }
  out.write_string("]}")
  out.to_string()
}
