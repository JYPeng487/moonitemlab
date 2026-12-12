///|
test "forms, reordered columns and listwise exclusions stay aligned" {
  let spec = @moonitemlab.parse_design(
    (
      #|{"missing":"drop","items":[{"id":"Q","type":"score"},{"id":"R","type":"score","max":4}]}
    ),
  )
  let table = spec.score_csv("R,id,Q,form\n2,x,1,A\n4,x,0,B\n1,y,,B\n")
  assert_eq(table.forms.length(), 2)
  assert_eq(table.forms[0].rows[0].responses[0].points, 1.0)
  assert_eq(table.forms[1].rows[0].total, 4.0)
  assert_eq(table.forms[1].excluded[0], "y")
  assert_eq(table.forms[1].blanks[0], 1)
  for
    csv in [
      "id,Q,R\nx,,9\ny,1,2", "id,Q,R\nx,,1", "id,Q,Q\nx,0,0", "id,Q,R\nx,0,1\nx,1,1",
    ] {
    let rejected = try {
      ignore(spec.score_csv(csv))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
