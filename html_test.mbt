///|
test "offline report encodes repeated markup and excludes individual records" {
  let design =
    #|{"items":[{"id":"<q>&<q>","type":"binary"}]}
  let opts =
    #|{"rules_label":"<script>&&</script>","group_by":"class"}
  let html = @moonitemlab.study(
    design, "id,class,<q>&<q>\nPRIVATE_001,<A>,1", opts,
  ).html()
  assert_true(html.contains("&lt;q&gt;&amp;&lt;q&gt;"))
  assert_true(html.contains("&lt;script&gt;&amp;&amp;&lt;/script&gt;"))
  assert_true(html.contains("&lt;A&gt;"))
  assert_false(html.contains("<script"))
  assert_false(html.contains("PRIVATE_001"))
  assert_true(html.contains("</html>"))
}
