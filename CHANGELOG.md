# MoonItemLab changes

## 0.2.0

- Reconcile old and revised keys per form. Each retained respondent gets before, after and changed-key marks. Separate summaries carry no individual response rows.
- Analyze named classes and compare only matched groups. Show the absence of a group or the loss of all usable rows explicitly.
- Compute reproducible percentile intervals for overall means, item facilities, whole and section reliability, and paired changes. The API accepts fixed draws for differential testing.
- Generate a script-free, single-file HTML report with Chinese labels. The command writes UTF-8 to stdout.
- Bound the intermediate JSON work for score exports by serializing one response row at a time. See [measured workloads](BENCHMARK.md).
- Retain the four existing CLI commands and their data contract. Consumers who depend on the order of JSON object keys should compare names instead.

## 0.1.1

A true zero item-rest correlation could trigger a directional warning in 0.1.0. Compensated summation and an explicit numerical zero threshold address the regression. Tests include opposite row orders, exact balance, decimals and genuine small differences.

## 0.1.0

Initial exam and survey scoring, question diagnostics, section reliability, option analysis and descriptive form comparisons.
