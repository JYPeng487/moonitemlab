///|
test "groups are nested within forms, with explicit reference and absent cells" {
  let spec =
    #|{"missing":"drop","items":[{"id":"q","type":"single","choices":["A","B"],"keys_by_form":{"blue":["A"],"gold":["B"]}}]}
  let opts =
    #|{"group_by":"class","reference_group":"A","reference_form":"blue","draws":100}
  let csv = "class,id,form,q\nA,1,gold,A\nB,2,gold,\nA,1,blue,A\nB,2,blue,A\nC,3,blue,B"
  let study = @moonitemlab.study(spec, csv, opts)
  assert_eq(study.cohorts.length(), 7)
  assert_eq(study.cohorts[0].submitted, 2)
  assert_eq(study.cohorts[2].retained, 0)
  assert_true(study.cohorts[2].analysis is None)
  let comparisons = study.comparisons
  assert_eq(comparisons[1].items[0].facility_delta, -1.0)
  assert_eq(comparisons[2].status, "no_retained_rows")
  assert_eq(comparisons[3].status, "missing_comparison")
  assert_eq(study.cohorts[1].intervals.unwrap().mean.status, "degenerate")
}

///|
test "group is a legal item name until explicitly declared as metadata" {
  let spec =
    #|{"items":[{"id":"group","type":"binary"}]}
  let result = @moonitemlab.study(spec, "id,group\n1,1", "{}")
  assert_eq(result.cohorts[0].retained, 1)
  for
    opts in [
      "{\"group_by\":\"group\"}", "{\"group_by\":\"class\"}", "{\"seed\":0}", "{\"draws\":2.5}",
      "{\"unknown\":true}",
    ] {
    let rejected = try {
      ignore(@moonitemlab.study(spec, "id,group\n1,1", opts))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "paired changes and confidence intervals can be reported per class" {
  let design =
    #|{"items":[{"id":"x","type":"single","choices":["Y","N"],"keys":["Y"]}]}
  let revised = design.replace(old="\"keys\":[\"Y\"]", new="\"keys\":[\"N\"]")
  let study = @moonitemlab.study(
    design,
    "id,x,class\n17,Y,A\n18,N,B",
    "{\"group_by\":\"class\",\"draws\":50}",
    revision=revised,
  )
  assert_eq(study.cohorts[0].changes.unwrap().mean_delta, 0.0)
  assert_eq(
    study.cohorts[1].intervals.unwrap().mean_delta.unwrap().high,
    Some(-1.0),
  )
  assert_eq(study.cohorts[2].changes.unwrap().gained, 1)
}
