///|
test "two changed questions can cancel without hiding either mark" {
  let original =
    #|{"items":[{"id":"a","type":"single","choices":["A","B"],"keys":["A"]},{"id":"b","type":"single","choices":["A","B"],"keys":["B"]}]}
  let new =
    #|{"items":[{"id":"b","type":"single","choices":["A","B"],"keys":["A"]},{"id":"a","type":"single","choices":["A","B"],"keys":["B"]}]}
  let response = "b,id,a\nA,person,A\nB,second,A"
  let form = @moonitemlab.rescore(original, new, response).forms[0]
  assert_eq(form.summary.unchanged, 1)
  assert_eq(form.summary.lost, 1)
  assert_eq(form.rows[0].delta, 0.0)
  assert_eq(form.rows[0].changes.map(c => c.delta), [-1.0, 1.0])
  assert_eq(form.rows[1].after, 0.0)
  let unchanged = @moonitemlab.rescore(original, original, response).forms[0]
  assert_eq(unchanged.summary.unchanged, 2)
  assert_true(unchanged.rows[1].changes.is_empty())
}

///|
test "scope a correction by form and retain reasons for exclusions" {
  let spec =
    #|{"missing":"drop","items":[{"id":"q","type":"single","choices":["A","B"],"keys_by_form":{"X":["A"],"Y":["B"]}}]}
  let revision = spec.replace(old="\"X\":[\"A\"]", new="\"X\":[\"B\"]")
  let result = @moonitemlab.rescore(
    spec, revision, "id,form,q\n1,X,B\n1,Y,A\n2,X,",
  )
  assert_eq(result.forms[0].rows[0].delta, 1.0)
  assert_eq(result.forms[1].rows[0].delta, 0.0)
  assert_eq(result.forms[0].excluded[0].blanks, ["q"])
  assert_eq(result.forms[0].excluded[0].id, "2")
}

///|
test "a different scale is not a new key" {
  let spec =
    #|{"items":[{"id":"q","type":"score","max":4}]}
  let rejected = try {
    ignore(
      @moonitemlab.rescore(spec, spec.replace(old="4", new="5"), "id,q\n1,2"),
    )
    false
  } catch {
    error => error.to_string().contains("max")
  }
  assert_true(rejected)
}

///|
test "fractional credits can balance exactly even with reordered columns" {
  let design =
    #|{"items":[{"id":"a","type":"single","choices":["A","B"],"keys":["A"],"max":0.1},{"id":"b","type":"single","choices":["A","B"],"keys":["A"],"max":0.2},{"id":"c","type":"single","choices":["A","B"],"keys":["A"],"max":0.3}]}
  let new = design.split("\"keys\":[\"A\"]").to_array().join("\"keys\":[\"B\"]")
  let form = @moonitemlab.rescore(design, new, "id,c,b,a\n1,B,A,A").forms[0]
  assert_eq(form.rows[0].delta, 0.0)
  assert_eq(form.summary.unchanged, 1)
  assert_eq(form.rows[0].changes.length(), 3)
}
