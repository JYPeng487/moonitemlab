///|
test "multiple selection respects the specified partial and exact keys" {
  let design = @moonitemlab.parse_design(
    (
      #|{"items":[
      #| {"id":"P","type":"partial","choices":["a","b","c","d"],"keys":["c","a"],"max":4},
      #| {"id":"M","type":"multiple","choices":["a","b","c","d"],"keys":["c","a"]}
      #|]}
    ),
  )
  let p = design.items[0]
  assert_eq(p.score("c | a").points, 4.0)
  assert_eq(p.score("a").points, 2.0)
  assert_eq(p.score("a|d|c").points, 2.0)
  assert_eq(p.score("a|b|c|d").points, 0.0)
  assert_eq(design.items[1].score("c|a").points, 1.0)
  assert_eq(design.items[1].score("a").points, 0.0)
  for value in ["a|a", "d|", "e", ""] {
    let rejected = try {
      ignore(p.score(value))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "scale reversal respects a non-one minimum" {
  let design = @moonitemlab.parse_design(
    (
      #|{"items":[{"id":"q","type":"scale","min":-2,"max":3,"reverse":true}]}
    ),
  )
  assert_eq(design.items[0].score("-2").points, 3.0)
  assert_eq(design.items[0].score("2").points, -1.0)
}
