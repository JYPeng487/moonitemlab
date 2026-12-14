# MoonItemLab

Use one class's responses to review a suspected answer-key error, compare equivalent items across test forms, or check a reverse-scored survey. MoonItemLab is an original MoonBit implementation of classical item analysis. The library works on strings and typed records. The JS command uses Node.js to read local UTF-8 files. Analysis requires no Python, R, database or remote service.

## From one answer change to a class report

Version **0.2.0** · [Source](https://github.com/JYPeng487/moonitemlab) · [Mooncakes](https://mooncakes.io/docs/JYPeng487/moonitemlab@0.2.0) · [Workloads](BENCHMARK.md) · [Release notes](CHANGELOG.md)

The JS command needs [MoonBit](https://www.moonbitlang.com/download/) and Node.js 24. From the repository root or the extracted package, run the examples below. For an isolated Linux installation of the tested compiler, pass `1.0.0-rc2+ca74ebe6d` as the version argument to the [official installer](https://cli.moonbitlang.com/install/unix.sh). CI also exercises the default channel. The library takes strings and needs no filesystem access. The data are synthetic.

### 1. Did changing the key move anyone's score?

```sh
moon run cmd/moonitemlab --target js -- rescore examples/exam.json examples/revised.json examples/exam.csv
moon run cmd/moonitemlab --target js -- study examples/exam.json examples/exam.csv examples/review.json examples/revised.json
moon run cmd/moonitemlab --target js -- html examples/exam.json examples/exam.csv examples/review.json examples/revised.json > exam.html
```

Open `exam.html` locally. The standalone report uses Chinese labels. In PowerShell 7.4+ or a POSIX shell the redirection above preserves UTF-8. With Windows PowerShell 5.1, run the redirect in Command Prompt to avoid UTF-16 conversion.

| Key | s1 | s2 | s3 | s4 | s5 | s6 | Mean | Corrected r |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 1 | 2 | 2 | 2 | 2 | 3 | 2 | −0.870388 |
| B | 0 | 1 | 1 | 3 | 3 | 4 | 2 | +0.870388 |

The mean hides three gains and three losses. `rescore` includes unchanged people, changed-key marks even when their differences cancel, and the blank item IDs that excluded a respondent. Deltas are revised minus original. People match by (form, ID) and questions by ID. You can reorder question definitions and change keys including per-form keys. Mismatched item sets, options, points, section, type, reverse flag or missing policy are errors. One response table is used for both runs.

The aggregate `study` JSON includes original statistics in `cohorts[].analysis`, revised statistics in `revised`, and the net impact in `changes`. HTML shows the original diagnostics plus a separate revision summary. Confidence intervals use original marks except for the paired mean difference. Keep the personal `score` and `rescore` exports private. Study and HTML omit respondent IDs. Group labels and small groups can still be identifying.

### 2. Compare like with like

```sh
moon run cmd/moonitemlab --target js -- study examples/forms.json examples/classes.csv examples/classes.json
moon run cmd/moonitemlab --target js -- html examples/forms.json examples/classes.csv examples/classes.json > forms.html
```

The column `class` is explicitly declared in the options file. Compare gold with blue on the first question. Overall the change is −50 percentage points. Class 甲班 stays at 50%, whereas 乙班 changes from 100% to 0%. Check `comparisons[].axis`, `within`, `reference` and `comparison`. JSON facility deltas are proportions. HTML displays the difference in percentage points.

A missing `group` in a cohort denotes the whole form. Never add that row to subgroup totals. Each subgroup recomputes its own reliability and item correlations. Empty matched cells report `missing_reference`, `missing_comparison` or `no_retained_rows`, with no invented zero delta. A whole form without usable rows fails validation.

### 3. Inspect a reversed questionnaire

```sh
moon run cmd/moonitemlab --target js -- study examples/survey.json examples/survey.csv examples/bands.json
moon run cmd/moonitemlab --target js -- html examples/survey.json examples/survey.csv examples/bands.json > survey.html
```

One of nine records is excluded. Check the two reverse-keyed questions, the original raw alpha (0.925116), the usability and value subscales (0.904523 and 0.951955) and each `alpha_without`. Inspect the effective resample count before using a confidence interval.

### Study options

Supply a JSON object as the last required file for `study` and `html`. An optional revised design follows that file. An empty object computes ordinary aggregate statistics.

| Option | Meaning |
| --- | --- |
| `rules_label` | Descriptive label for the rule revision, printed as text. Do not put personal data here. |
| `group_by` | Extra column name. It must be unique and disjoint from form, id and the item IDs. Every row needs a group. |
| `reference_form`, `reference_group` | Named baselines. Defaults to the first encountered in each dimension. A reference group requires grouping. |
| `bootstrap` | Set true for 1,000 resamples by default. Off if no sampling option is supplied. |
| `draws`, `seed` | Integers 1–100,000 and 1–2,147,483,646 respectively. Either enables sampling. Default seed 1212. |

Each reported population resamples its retained respondents with replacement. All items on a row stay together. A subgroup samples inside its own form and group. Whole forms sample their full retained population. A respondent's old and new marks always share a draw. Groups are summarized separately. The report does not infer a confidence interval for a difference between independent classes.

The implementation uses the Park–Miller recurrence (16807, modulus 2147483647), rejection sampling and a fresh sequence for each cohort. Keep input order and seed fixed to reproduce a run. Two-sided 95% percentile endpoints use linear interpolation at (n−1)p on sorted, defined values. We return bounds for the mean total, each facility, full and section alphas, and paired mean change. The project withholds endpoints for undefined original estimates or fewer than 90% valid draws. Constant draws are marked `degenerate`. The 90% rule is a reporting choice. It does not guarantee coverage. Very small samples and highly discrete scores can give unstable intervals.

See [R quantile type 7](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/quantile.html), [resampling within strata](https://stat.ethz.ch/R-manual/R-devel/library/boot/html/boot.html) and [paired bootstrap](https://docs.scipy.org/doc/scipy/reference/generated/scipy.stats.bootstrap.html). For deterministic cross-checks, `bootstrap` accepts explicit zero-based row-index arrays for one form. Each array must contain as many indices as retained people. Its outer length replaces the draw count.

## One minute to review a question

Use the MoonBit toolchain with the JS target and Node.js 24. In a fresh checkout or an unpacked Mooncakes ZIP, run:

```sh
moon run cmd/moonitemlab --target js -- review examples/exam.json examples/exam.csv
```

Six people answered the first question. Three chose A, three chose B, nobody chose C. The key says A. The report shows facility **0.5**, corrected item-rest correlation **−0.87038828**, and upper-minus-lower discrimination **−1**. Those who chose B averaged 2.33 points on the other questions, versus 0.67 for A. Check the wording and key with the instructor. A negative correlation alone cannot establish that a key is wrong.

Change just `key_check.keys` in a copy of the design from `["A"]` to `["B"]`. The facility stays at 0.5 and the corrected correlation becomes **+0.87038828**. The automated check runs both versions.

## Three workflows

All examples contain invented responses. Commands print to standard output. The `review` command produces text, the others produce JSON. Errors return status 1 and a JSON error. Keep person-level `score` results private.

```sh
moon run cmd/moonitemlab --target js -- analyze examples/exam.json examples/exam.csv
moon run cmd/moonitemlab --target js -- score examples/forms.json examples/forms.csv
moon run cmd/moonitemlab --target js -- compare examples/forms.json examples/forms.csv blue
moon run cmd/moonitemlab --target js -- analyze examples/survey.json examples/survey.csv
```

* **Question review.** Look at `forms[0].overall.items[0]`. The key has a negative selection correlation, distractor B has a positive one, C was never selected. The report includes option counts and mean scores on other questions.
* **Parallel forms.** The blue form uses A, gold uses B. Both include exact multiple selection, balanced partial credit and a manually marked essay. The first blue score row is [1, 1, 4, 4.5]. Relative to blue, gold's first-item facility is 0.25 versus 0.75, a change of −0.50. A descriptive difference may reflect different cohorts. The tool makes no statistical claim of unfairness.
* **Questionnaire analysis.** Of nine submissions, eight are complete. Two items are reverse-keyed. The overall raw alpha is approximately 0.925116. The usability and value sections have separate item-rest statistics and raw alphas of 0.904523 and 0.951955. Inspect the sections individually before interpreting a combined scale.

## Library consumer

In a new MoonBit project, run `moon add JYPeng487/moonitemlab@0.2.0`. Use this `moon.pkg` for an executable:

```moonbit
import {
  "JYPeng487/moonitemlab" @lab,
}
pkgtype(kind: "executable")
```

Save as `main.mbt` and run `moon run . --target js`. Expected values are 0.5, approximately −0.87038828, and −1.

```moonbit
fn main {
  let design =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["A"]},{"id":"rest","type":"score","max":3}]}
  let csv = "id,q,rest\n1,A,0\n2,A,1\n3,A,1\n4,B,2\n5,B,2\n6,B,3"
  let report = @lab.analyze(design, csv) catch {
    error => abort(error.to_string())
  }
  let item = report.forms[0].overall.items[0]
  println(item.facility)
  println(item.corrected_r.unwrap())
  println(item.groups.unwrap().discrimination)
}
```

`parse_design` validates a design. Use `design.score_csv` for respondent scores, `design.for_form(name)` to bind answer keys before scoring one cell, and `analyze` for cohort statistics. Call `report.review()` for a text summary or `report.compare("blue")` for signed differences. For a pre-scored column-major matrix use `consistency(columns, binary=true)` for alpha and KR-20. See [the generated public API](pkg.generated.mbti).

Alternatively replace the contents of `main.mbt` with this example to compare revised marks and build an offline report. It prints −1, 3, 100 and true.

```moonbit
fn main {
  let design =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["A"]},{"id":"rest","type":"score","max":3}]}
  let revised =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["B"]},{"id":"rest","type":"score","max":3}]}
  let csv = "id,q,rest\n1,A,0\n2,A,1\n3,A,1\n4,B,2\n5,B,2\n6,B,3"
  let options =
    #|{"draws":100,"seed":1212}
  let changes = @lab.rescore(design, revised, csv) catch {
    error => abort(error.to_string())
  }
  let study = @lab.study(design, csv, options, revision=revised) catch {
    error => abort(error.to_string())
  }
  println(changes.forms[0].rows[0].delta)
  println(changes.forms[0].summary.gained)
  println(study.cohorts[0].intervals.unwrap().mean_delta.unwrap().valid)
  println(study.html().contains("</html>"))
}
```

## Data contract for 0.2.0

The JSON design has a nonempty `items` array and optional `missing`. Use unique JSON member names. Each item has a unique `id`, a `type`, and optionally a `section`. A section uses only its own items for totals, reliability and corrected correlations. All items also contribute to the overall report. Unknown fields fail validation.

| Type | Required data and scoring |
| --- | --- |
| `single` | Supply `choices` and exactly one correct label in `keys`. One selection per cell. |
| `multiple` | Supply `choices` and `keys`. The selected set must equal the key set to earn credit. Order is immaterial. |
| `partial` | Supply `choices`, `keys` and at least one distractor. Credit fraction = max(0, fraction of keys picked − fraction of distractors picked). Selecting everything earns zero. |
| `binary` | Pre-scored zero or one. Enables dichotomous reliability without the original option labels. |
| `score` | Numeric points between zero and `max`, inclusive. Fractional points allowed. |
| `scale` | Integer response within required inclusive integer `min` and `max`. For `reverse: true` the score is min + max − response. |

Choice items multiply credit by `max` (default 1). `score` also defaults to a maximum of 1. Use decimal JSON number syntax and scores in ordinary measurement units. Bounds must be within ±1e9 with a span of at least 1e−9. Replace `keys` by `keys_by_form` for form-specific answers. Every observed form must have a key for every such item. Use a common item ID for comparable columns. Unrelated instruments require separate designs.

Use comma-separated UTF-8 with an `id` column, optional `form` and one column per item, in any order. Quoted fields, doubled quotes, embedded line breaks, CRLF, LF and a leading BOM are supported. Outer whitespace is trimmed for responses and identifiers. Separate multiple selections with `|`. Unknown options, repeated selections, duplicate IDs within a form, unrecognized columns and ragged rows fail. A blank means a missing response.

* `reject` (default) stops at a blank.
* `drop` excludes the entire record from the form and its sections. Malformed nonblank answers still fail. An empty retained form is an error.
* `zero` counts blanks as zero points and no selections. It is unavailable for survey scales.

Blank counts cover submissions before exclusion. All item and option proportions use retained rows. The score export preserves selected labels in design order, blank flags and excluded IDs. Aggregate outputs omit respondent IDs.

## Statistical definitions

Version 0.1.1 fixes a review error in 0.1.0. If A voters scored 1 and 3 on the remaining questions and B voters scored 0, 1, 3 and 4, both groups averaged 2. A rounding residue could trigger a negative-key warning. Correlations with absolute value at most 1e−14 now report zero. The tests also check reversed row order, decimal scores and small genuine differences.

* Facility is (mean − minimum possible)/(maximum possible − minimum possible). The score summary uses sample variance and SD. The corrected correlation is Pearson's r between item points and the sum on all other items in the same analysis. For binary items this is the corrected point-biserial correlation.
* Rank by that remaining score. Take the lowest and highest ceil(27% of n), include all cutoff ties, and show the actual group sizes. Discrimination is upper minus lower facility. Overlapping groups are omitted and flagged. To absorb decimal round-off, totals differing by at most 1e−14 × (1 + maximum absolute magnitude) are treated as tied at cutoffs and when detecting a constant total.
* Raw alpha uses k/(k−1) × (1 − sum of item variances / variance of total scores). Deleted alpha removes one column before recomputing. KR-20 uses the sum of p(1−p) and population variance, only for unit-weight dichotomous designs (single, exact multiple, binary or a 0–1 scale). Negative reliability is retained. Undefined optional fields are absent in JSON and shown as n/a in text. Reliability reasons and item flags explain constant data, too few records or items, and ineligible KR-20 designs.
* Each option is a binary selection indicator. Selection correlation uses the remaining score. Multi-select proportions can add to more than one. A positive distractor correlation or a negative key correlation prompts human review.

## Independent checks and scope

```sh
moon check --target js
moon test --target js
moon build --target js
python tools/check_reports.py
python tools/check_study.py
python tools/benchmark.py --small
```

Python 3.10+ checks handwritten score matrices, option evidence, signed contrasts, complete-case sections, seeded binary tables, tied groups and malformed inputs against standard-library statistics. The [CI workflow](https://github.com/JYPeng487/moonitemlab/actions/workflows/check.yml) also runs `Rscript --vanilla tools/check_reference.R` with [CTT 2.3.4](https://cran.r-project.org/package=CTT), [psych](https://cran.r-project.org/package=psych) and jsonlite. These are external test oracles installed on the runner. No third-party data, R package code or compiled tools are bundled.

The local in-memory workflow covers scoring and diagnostics. It does not fit item-response models, automatically change keys or decide individual outcomes. The tests exercise known ordinary inputs and failures, including HTML escaping and key corrections. See [the benchmark procedure](BENCHMARK.md) for full-scale runs.

Source and license notes. MoonItemLab is an original implementation developed with AI assistance. It uses the MoonBit core library and Node built-ins. The host adapter handles UTF-8 file input and process exit status. All scoring, resampling, comparisons and rendering are in MoonBit. The example responses and test matrices were constructed for this project. External statistical tools are separate test dependencies. The repository contains no third-party R implementation, prebuilt samples or student records. The generated .mbti files describe the public interfaces.

Method references: [CTT itemAnalysis](https://cran.r-project.org/web/packages/CTT/refman/CTT.html), [psych alpha](https://www.personality-project.org/r/psych/help/alpha.html), [Moodle quiz statistics](https://docs.moodle.org/501/en/Quiz_statistics_report). MoonItemLab is original code released under the [MIT license](LICENSE).
