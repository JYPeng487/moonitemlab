"""Black-box checks. Expected scores below are hand-scored, not derived from the key parser."""
import csv
import json
import math
from pathlib import Path
import random
import statistics as stats
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "_build/js/debug/build/cmd/moonitemlab/moonitemlab.js"
EXAMPLES = ROOT / "examples"


def cli(*args, failure=False):
    proc = subprocess.run(["node", CLI, *args], capture_output=True, encoding="utf-8")
    assert proc.returncode == int(failure), (args, proc.stdout, proc.stderr)
    value = json.loads(proc.stdout)
    if failure:
        assert value.get("error")
    return value


def near(actual, expected):
    if expected is None:
        assert actual is None, actual
    else:
        assert actual is not None and math.isclose(actual, expected, rel_tol=1e-9, abs_tol=1e-10), (actual, expected)


def corr(xs, ys):
    if len(set(xs)) < 2 or len(set(ys)) < 2:
        return None
    return stats.correlation(xs, ys)


def alpha(matrix):
    k = len(matrix[0])
    totals = list(map(sum, matrix))
    if k < 2 or len(set(totals)) < 2:
        return None
    return k / (k - 1) * (1 - sum(map(stats.variance, zip(*matrix))) / stats.variance(totals))


def check_summary(report, values):
    assert report["count"] == len(values)
    for key, f in [("mean", stats.mean), ("minimum", min), ("maximum", max),
                   ("variance", stats.variance), ("sd", stats.stdev)]:
        near(report.get(key), f(values) if len(values) > 1 or key not in ("variance", "sd") else None)


def check_groups(item, values, rest, low, high):
    n = math.ceil(len(rest) * 27 / 100)
    a, b = sorted(rest)[n-1], sorted(rest)[-n]
    if a >= b:
        assert item.get("groups") is None and "overlapping_tails" in item["flags"]
        return
    group = item["groups"]
    lower = [x for x, r in zip(values, rest) if r <= a]
    upper = [x for x, r in zip(values, rest) if r >= b]
    assert group["lower_count"] == len(lower) and group["upper_count"] == len(upper)
    near(group["lower_cutoff"], a)
    near(group["upper_cutoff"], b)
    near(group["lower_facility"], (stats.mean(lower) - low) / (high - low))
    near(group["upper_facility"], (stats.mean(upper) - low) / (high - low))
    near(group["discrimination"], (stats.mean(upper) - stats.mean(lower)) / (high - low))


def check_stats(analysis, rows, binary=False):
    check_summary(analysis["total"], list(map(sum, rows)))
    rel = analysis["reliability"]
    near(rel.get("alpha"), alpha(rows))
    near(rel.get("kr20"), alpha(rows) if binary else None)
    assert len(analysis["items"]) == len(rows[0])
    for j, item in enumerate(analysis["items"]):
        values = [row[j] for row in rows]
        remaining = [row[:j] + row[j+1:] for row in rows]
        check_summary(item["scores"], values)
        low, high = {"scale": (1, 5), "score": (0, 5), "partial": (0, 4)}.get(item["kind"], (0, 1))
        check_groups(item, values, list(map(sum, remaining)), low, high)
        near(item.get("corrected_r"), corr(values, list(map(sum, remaining))))
        near(item.get("alpha_without"), alpha(remaining))


EXAM = [[1, 0, 0, 0], [1, 1, 0, 0], [1, 0, 1, 0],
        [0, 1, 1, 0], [0, 0, 1, 1], [0, 1, 1, 1]]
BLUE = [[1, 1, 4, 4.5], [0, 0, 2, 3], [1, 1, 2, 2.5], [1, 0, 0, 1]]
GOLD = [[0, 1, 4, 4.5], [1, 0, 2, 3], [0, 1, 2, 2.5], [0, 0, 0, 1]]
SURVEY = [[1, 1, 2, 3, 3, 4], [4, 3, 4, 4, 3, 4], [3, 2, 2, 1, 1, 2],
          [5, 5, 4, 5, 4, 5], [2, 3, 3, 2, 2, 3], [4, 4, 5, 3, 4, 4],
          [1, 2, 1, 2, 1, 1], [2, 4, 3, 4, 5, 5]]


def example(name, matrices):
    spec, csv_path = EXAMPLES / (name + ".json"), EXAMPLES / (name + ".csv")
    scores = cli("score", spec, csv_path)
    result = cli("analyze", spec, csv_path)
    assert len(scores["forms"]) == len(result["forms"]) == len(matrices)
    for raw, report, matrix in zip(scores["forms"], result["forms"], matrices):
        assert [[a["points"] for a in row["responses"]] for row in raw["rows"]] == matrix
        assert [row["total"] for row in raw["rows"]] == list(map(sum, matrix))
        assert report["retained"] == len(matrix)
        check_stats(report["overall"], matrix, binary=name == "exam")
    return scores, result


def scenarios(tmp):
    text = subprocess.check_output(
        ["node", CLI, "review", EXAMPLES / "exam.json", EXAMPLES / "exam.csv"], encoding="utf-8")
    assert "negative_item_rest" in text and "never_selected" in text and "6 of 6" in text
    assert "s1," not in text and "upper n=3, lower n=3" in text
    _, exam = example("exam", [EXAM])
    question = exam["forms"][0]["overall"]["items"][0]
    near(question["facility"], 0.5)
    near(question["corrected_r"], -0.8703882797784892)
    assert question["flags"] == ["negative_item_rest"]
    assert [o["selected"] for o in question["options"]] == [3, 3, 0]
    assert [o["flags"] for o in question["options"]] == [
        ["negative_key_correlation"], ["positive_distractor_correlation"], ["never_selected"]]
    near(question["options"][1]["selected_rest_mean"], 7 / 3)
    spec = json.loads((EXAMPLES / "exam.json").read_bytes())
    spec["items"][0]["keys"] = ["B"]
    replacement = tmp / "changed.json"
    replacement.write_text(json.dumps(spec), encoding="utf-8")
    edited = cli("analyze", replacement, EXAMPLES / "exam.csv")["forms"][0]["overall"]
    check_stats(edited, [[1 - row[0], *row[1:]] for row in EXAM], binary=True)
    near(edited["items"][0]["facility"], 0.5)
    near(edited["items"][0]["corrected_r"], 0.8703882797784892)

    scores, forms = example("forms", [BLUE, GOLD])
    for form in scores["forms"]:
        assert form["rows"][3]["responses"][1] == {"points": 0, "selected": [], "blank": True}
    assert [r["form"] for r in forms["forms"]] == ["blue", "gold"]
    assert [r["overall"]["items"][0]["facility"] for r in forms["forms"]] == [0.75, 0.25]
    comparison, = cli("compare", EXAMPLES / "forms.json", EXAMPLES / "forms.csv", "blue")
    assert comparison["reference"] == "blue" and comparison["comparison"] == "gold"
    near(comparison["total_mean_delta"], -0.5)
    assert [item["facility_delta"] for item in comparison["items"]] == [-0.5, 0, 0, 0]

    scores, survey = example("survey", [SURVEY])
    assert scores["forms"][0]["excluded"] == ["r9"]
    form = survey["forms"][0]
    assert (form["submitted"], form["retained"], form["excluded"]) == (9, 8, 1)
    assert form["overall"]["items"][1]["submitted_blanks"] == 1
    assert [s["name"] for s in form["sections"]] == ["usability", "value"]
    for i, section in enumerate(form["sections"]):
        check_stats(section, [row[i*3:i*3+3] for row in SURVEY])
    assert "r9" not in json.dumps(survey)


def combined_forms(tmp):
    """Two keys and subscales, partial credit and a dropped record in one export."""
    spec, data = tmp / "combined.json", tmp / "combined.csv"
    spec.write_text(json.dumps({"missing": "drop", "items": [
        {"id": "q", "type": "single", "choices": ["A", "B"],
         "keys_by_form": {"L": ["A"], "R": ["B"]}, "section": "task"},
        {"id": "part", "type": "partial", "choices": list("abcde"),
         "keys": ["a", "b"], "max": 6, "section": "task"},
        {"id": "s", "type": "scale", "min": 1, "max": 5, "reverse": True, "section": "survey"},
        {"id": "b", "type": "binary", "section": "survey"},
        {"id": "essay", "type": "score", "max": 5}]}))
    cells = [
        ["s", "part", "id", "form", "q", "b", "essay"],
        [1, "b|a", "u,1", "L", "A", 1, 0.5], [2, "a|c", "u,1", "R", "A", 0, 1.25],
        [4, "a|c|b", "2\nhi", "L", "B", 1, 3], [5, "a|b", "X", "R", "B", 1, 2.5],
        [2, "c|b|a", "Z", "R", "B", 0, 0], [3, "c", "K", "L", "B", 0, 1],
        ["", "a|b", "V", "L", "B", 1, 1]]
    with data.open("w", encoding="utf-8-sig", newline="") as f:
        csv.writer(f).writerows(cells)
    tables = cli("score", spec, data)["forms"]
    reports = cli("analyze", spec, data)["forms"]
    expected = [[[1, 6, 5, 1, 0.5], [0, 4, 2, 1, 3], [0, 0, 3, 0, 1]],
                [[0, 1, 4, 0, 1.25], [1, 6, 1, 1, 2.5], [1, 4, 4, 0, 0]]]
    assert [r["form"] for r in reports] == ["L", "R"]
    assert tables[0]["excluded"] == ["V"] and tables[1]["excluded"] == []
    for i, (table, report, matrix) in enumerate(zip(tables, reports, expected, strict=True)):
        for row, points in zip(table["rows"], matrix, strict=True):
            for cell, value in zip(row["responses"], points, strict=True):
                near(cell["points"], value)
            near(row["total"], sum(points))
        assert report["overall"]["items"][0]["options"][i]["keyed"]
        assert [s["name"] for s in report["sections"]] == ["task", "survey"]
        for block, subset in zip([report["overall"], *report["sections"]],
                                 [slice(None), slice(0, 2), slice(2, 4)]):
            rows = [row[subset] for row in matrix]
            near(block["reliability"].get("alpha"), alpha(rows))
            for j, item in enumerate(block["items"]):
                near(item.get("corrected_r"), corr([r[j] for r in rows],
                                                   [sum(r[:j] + r[j+1:]) for r in rows]))
    # An invalid binary answer still has to be reported on an excluded row.
    cells[-1][5] = 2
    with data.open("w", encoding="utf-8", newline="") as f:
        csv.writer(f).writerows(cells)
    cli("analyze", spec, data, failure=True)


def check_neutral_options(tmp):
    # Equal rest means imply zero point-biserial correlation. Check the signs
    # and the human-readable review, as a tolerance on r alone hides bad flags.
    spec, data = tmp / "neutral.json", tmp / "neutral.csv"
    spec.write_text(json.dumps({"items": [
        {"id": "q", "type": "single", "choices": ["A", "B"], "keys": ["A"]},
        {"id": "rest", "type": "score", "max": 5}]}))
    for picks, scores in [("AABBBB", [1, 3, 0, 1, 3, 4]), ("ABAB", [0.3, 0.2, 0, 0.1])]:
        rows = list(zip(picks, scores))
        for order in (rows, list(reversed(rows))):
            data.write_text("id,q,rest\n" + "\n".join(
                f"{i},{pick},{score}" for i, (pick, score) in enumerate(order)))
            report = cli("analyze", spec, data)["forms"][0]["overall"]
            item = report["items"][0]
            assert item["corrected_r"] == 0 and "negative_item_rest" not in item["flags"]
            for opt in item["options"]:
                assert opt["selection_rest_r"] == 0 and opt["flags"] == []
            review = subprocess.check_output(["node", CLI, "review", spec, data], encoding="utf-8")
            for flag in ("negative_item_rest", "negative_key_correlation", "positive_distractor_correlation"):
                assert flag not in review
    # A small, genuine change in one response must still have a direction.
    for score in (2.9999999, 3.0000001):
        data.write_text(f"id,q,rest\n1,A,1\n2,A,{score}\n3,B,0\n4,B,1\n5,B,3\n6,B,4")
        item = cli("analyze", spec, data)["forms"][0]["overall"]["items"][0]
        ref = stats.correlation([1, 1, 0, 0, 0, 0], [1, score, 0, 1, 3, 4])
        near(item["corrected_r"], ref)
        assert ("negative_item_rest" in item["flags"]) == (ref < 0)
        assert ("positive_distractor_correlation" in item["options"][1]["flags"]) == (ref < 0)


def differential(tmp):
    rng = random.Random(1212)
    spec, data = tmp / "generated.json", tmp / "generated.csv"
    for n, k in [(1, 3), (8, 1), (20, 6), (72, 11), (100, 18)]:
        matrix = [[rng.randrange(2) for _ in range(k)] for _ in range(n)]
        names = [f"q{i}" for i in range(k)]
        spec.write_text(json.dumps({"items": [{"id": x, "type": "binary"} for x in names]}))
        with data.open("w", encoding="utf-8-sig", newline="") as f:
            writer = csv.writer(f)
            writer.writerow(["id", *reversed(names)])
            for i, row in enumerate(matrix):
                writer.writerow([f'participant,"{i}"', *reversed(row)])
        report = cli("analyze", spec, data)["forms"][0]["overall"]
        check_stats(report, matrix, binary=True)
    for content in [b"id,foo\nx,1", b"\xff", b"id,q\n\"bad", b""]:
        data.write_bytes(content)
        cli("analyze", spec, data, failure=True)
    cli("compare", EXAMPLES / "forms.json", EXAMPLES / "forms.csv", "other", failure=True)
    spec.write_text('{"items":[{"id":"q","type":"single","choices":["A","B"],"keys_by_form":{"X":["A"]}}]}')
    data.write_text("id,form,q\n1,Y,A\n")
    cli("score", spec, data, failure=True)
    spec.write_text('{"items":[{"id":"x","type":"score"},{"id":"y","type":"score"}]}')
    data.write_text("id,x,y\na,0.1,0.2\nb,0.3,0\nc,0,0.3")
    block = cli("analyze", spec, data)["forms"][0]["overall"]
    assert block["total"]["variance"] == 0
    assert block["reliability"].get("alpha") is None
    assert block["reliability"]["alpha_reason"] == "constant_total"


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        scenarios(Path(folder))
        combined_forms(Path(folder))
        check_neutral_options(Path(folder))
        differential(Path(folder))
    print("PASS: 3 workflows, edited key, neutral options, form contrasts, 5 independent binary matrices and invalid inputs.")
