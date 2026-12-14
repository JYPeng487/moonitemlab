"""Independent acceptance checks for the checked-in CLI, using only Python 3.10+."""
import html
import json
import math
from pathlib import Path
import re
import statistics
import subprocess
import tempfile

from check_reports import EXAM, SURVEY, BLUE, GOLD, ROOT, CLI, alpha, near, check_stats

EX = ROOT / "examples"


def run(*args, error=None):
    proc = subprocess.run(["node", CLI, *args], capture_output=True, encoding="utf-8")
    assert proc.returncode == int(error is not None), (args, proc.stderr, proc.stdout[:200])
    if error is not None:
        assert error in json.loads(proc.stdout)["error"], proc.stdout[:400]
        return
    if args[0] == "html":
        return proc.stdout
    return json.loads(proc.stdout)


def save(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False) if not isinstance(value, str) else value,
                    encoding="utf8")
    return path


def reconcile(folder):
    exam = EX/"exam.json", EX/"revised.json", EX/"exam.csv"
    result, = run("rescore", *exam)["forms"]
    assert result["summary"] == {
        "keys": [{"item": "key_check", "before": ["A"], "after": ["B"]}],
        "retained": 6, "excluded": 0, "gained": 3, "lost": 3, "unchanged": 0,
        "mean_before": 2, "mean_after": 2, "mean_delta": 0}
    for i, row in enumerate(result["rows"]):
        x = [1, 2, 2, 2, 2, 3][i]
        y = [0, 1, 1, 3, 3, 4][i]
        assert row == {"id": f"s{i+1}", "before": x, "after": y, "delta": y-x,
                       "changes": [{"item": "key_check", "before": int(i<3),
                                    "after": int(i>=3), "delta": y-x}]}
    # A changed exact answer and a partially correct answer can offset each other.
    spec = json.loads((EX/"forms.json").read_bytes())
    new = json.loads((EX/"forms.json").read_bytes())
    new["items"][0]["keys_by_form"]["gold"] = ["C"]
    new["items"][1]["keys"] = ["B"]
    new["items"][2]["keys"] = ["A", "B"]
    new["items"].reverse()
    revised = save(folder/"different.json", new)
    a, b, data = EX/"forms.json", revised, EX/"forms.csv"
    report = run("rescore", a, b, data)
    expected = {"blue": [[1,0,0,4.5],[0,1,2,3],[1,0,2,2.5],[1,0,0,1]],
                "gold": [[0,0,0,4.5],[0,1,2,3],[1,0,2,2.5],[0,0,0,1]]}
    old = run("score", a, data)
    updated = run("score", b, data)
    for f, form in enumerate(report["forms"]):
        for i, row in enumerate(form["rows"]):
            x = [BLUE,GOLD][f][i]
            y = expected[form["form"]][i]
            assert row["before"] == sum(x) == old["forms"][f]["rows"][i]["total"]
            assert row["after"] == sum(y) == updated["forms"][f]["rows"][i]["total"]
            assert row["delta"] == sum(y)-sum(x) == sum(c["delta"] for c in row["changes"])
            assert row["changes"] == [
                {"item": old["item_ids"][j], "before": x[j], "after": y[j], "delta": y[j]-x[j]}
                for j in range(0 if f else 1, 3)]
    same = run("rescore", a, a, data)
    assert all(x["summary"]["unchanged"] == 4 for x in same["forms"])
    for field, bad in (("max", 3), ("section", "other")):
        invalid = json.loads(a.read_bytes())
        invalid["items"][2][field] = bad
        run("rescore", a, save(folder/"invalid.json", invalid), data, error=field)
    spec["missing"] = "drop"
    spec["items"][0]["keys_by_form"]["gold"] = ["A"]
    drop = save(folder/"drop.json", spec)
    inputs = save(folder/"dup.csv", "id,form,essay,parts,exact,variant\n1,blue,2,A,B,A\n"
                  "1,gold,3,C,C,A\n2,gold,,A,,A\n2,blue,3,A,B,B")
    rev = json.loads(drop.read_bytes())
    rev["items"][0]["keys_by_form"]["blue"] = ["B"]
    x,y = run("rescore", drop, save(folder/"other.json", rev), inputs)["forms"]
    assert [r["delta"] for r in x["rows"]] == [-1,1] and y["rows"][0]["delta"] == 0
    assert y["excluded"] == [{"id":"2", "blanks":["exact","essay"]}]
    assert x["excluded"] == []


def groups(folder):
    args = EX/"forms.json", EX/"classes.csv", EX/"classes.json"
    result = run("study", *args)
    assert len(result["cohorts"]) == 6
    for i, cohort in enumerate(result["cohorts"]):
        size = 4 if i % 3 == 0 else 2
        assert (cohort["submitted"],cohort["retained"],cohort["excluded"]) == (size,size,0)
        matrix = [BLUE,GOLD][i//3][[slice(None),slice(0,2),slice(2,4)][i%3]]
        check_stats(cohort["analysis"]["overall"], matrix)
        first = cohort["analysis"]["overall"]["items"][0]
        assert first["facility"] == [0.75,0.5,1,0.25,0.5,0][i]
        assert first["options"][i//3]["keyed"]
    diffs = {(r["axis"],r["within"]): r["items"][0]["facility_delta"]
             for r in result["comparisons"]}
    assert diffs == {("form",""):-0.5,("form","甲班"):0,("form","乙班"):-1,
                     ("group","blue"):0.5,("group","gold"):-0.5}
    spec = save(folder/"rules.json", {"missing":"drop","items":[{"id":"q","type":"binary"}]})
    opts = save(folder/"group.json", {"group_by":"level","reference_group":"A","reference_form":"X"})
    raw = "id,form,level,q\n1,X,A,0\n2,X,A,1\n3,X,A,0\n4,X,B,1\n5,X,C,\n1,Y,B,1"
    source = save(folder/"students.csv", raw)
    mixed = run("study",spec,source,opts)
    overall,a,b,c = mixed["cohorts"][:4]
    assert c["excluded"] == c["submitted"] == 1 and "analysis" not in c
    def mean(r):
        return r["analysis"]["overall"]["total"]["mean"]
    near(mean(overall), (mean(a)*3+mean(b))/4)
    assert [a["retained"],b["retained"]] == [3,1]
    assert {"missing_reference","missing_comparison","no_retained_rows"}.issubset(
        {x["status"] for x in mixed["comparisons"] if "total_mean_delta" not in x})
    for broken, message in [(raw.replace("1,X,A","1,X,"),"empty group"),
                            (raw.replace("2,X,A","1,X,B"),"duplicate id"),
                            (raw.replace("level","extra"),"missing grouping")]:
        run("study", spec, save(source,broken), opts, error=message)
    malformed = save(source,raw.replace("5,X,C,", "5,X,C,8"))
    run("study", spec,malformed,opts,error="score outside")

def index_sets(size, draws, seed):
    # Exact integer arithmetic, independent of the MoonBit Schrage decomposition.
    limit = 2147483646 - 2147483646 % size
    for _ in range(draws):
        indices = []
        while len(indices) < size:
            seed = (16807 * seed) % 2147483647
            if seed-1 < limit:
                indices.append((seed-1) % size)
        yield indices


def check_band(band, series):
    values = [v for v in series if v is not None]
    assert band["valid"] == len(values)
    if len(values)*10 < len(series)*9:
        assert band["status"] in ("insufficient_valid_draws","undefined_estimate")
        assert "low" not in band and "high" not in band
    else:
        cuts = statistics.quantiles(values,n=40,method="inclusive")
        near(band["low"],cuts[0])
        near(band["high"],cuts[-1])
        expected = "degenerate" if math.isclose(min(values),max(values),abs_tol=1e-14) else "ok"
        assert band["status"] == expected


def bootstrap(cohort, matrix, scales=None, differences=None):
    intervals = cohort["intervals"]
    assert intervals["draws"] == 1000 and intervals["seed"] == 1212
    samples = list(index_sets(len(matrix),1000,1212))
    rows = [[matrix[j] for j in index] for index in samples]
    check_band(intervals["mean"],[statistics.mean(map(sum,r)) for r in rows])
    check_band(intervals["alpha"],[alpha(r) for r in rows])
    for name, span in (scales or {}).items():
        check_band(intervals["sections"][name],[alpha([x[span] for x in r]) for r in rows])
    for i, item in enumerate(cohort["analysis"]["overall"]["items"]):
        low, high = {"scale":(1,5),"partial":(0,4),"score":(0,5)}.get(item["kind"],(0,1))
        check_band(intervals["facility"][item["id"]],
                   [(statistics.mean(x[i] for x in r)-low)/(high-low) for r in rows])
    if differences is not None:
        check_band(intervals["mean_delta"],[statistics.mean(differences[i] for i in ix) for ix in samples])


def check_reports():
    exam = EX/"exam.json", EX/"exam.csv", EX/"review.json", EX/"revised.json"
    survey = EX/"survey.json", EX/"survey.csv", EX/"bands.json"
    forms = EX/"forms.json", EX/"classes.csv", EX/"classes.json"
    original = run("study",*exam)
    assert run("study",*exam) == original
    c = original["cohorts"][0]
    check_stats(c["analysis"]["overall"], EXAM, binary=True)
    check_stats(c["revised"]["overall"], [[1-r[0],*r[1:]] for r in EXAM], binary=True)
    assert c["changes"] == run("rescore",exam[0],exam[3],exam[1])["forms"][0]["summary"]
    assert c["revised"] == run("analyze",exam[3],exam[1])["forms"][0]
    bootstrap(c, EXAM, differences=[-1]*3+[1]*3)
    questionnaire = run("study", *survey)["cohorts"][0]
    assert (questionnaire["submitted"],questionnaire["retained"],questionnaire["excluded"]) == (9,8,1)
    bootstrap(questionnaire,SURVEY,{"usability":slice(0,3),"value":slice(3,6)})
    classes = run("study",*forms)["cohorts"]
    for i, cohort in enumerate(classes):
        bootstrap(cohort,[BLUE,GOLD][i//3][[slice(None),slice(0,2),slice(2,4)][i%3]])
    for case, phrases in [(exam,["3","涨分","降分","-0.870388","0.870388","key_check","50%","[-0.666667, 0.666667]"]),
                          (forms,["甲班","乙班","75%","25%","-50","-100","blue","gold"]),
                          (survey,["提交 9 份","有效 8 份","0.925116","0.904523","0.951955","usability","value"])]:
        markup = run("html",*case)
        assert "<script" not in markup.lower() and "src=" not in markup.lower()
        assert "default-src 'none'" in markup and "1212" in markup
        for phrase in phrases:
            assert phrase in markup,phrase
        for prefix in ["s1","r9","r1"]:
            assert not re.search(r"\b"+prefix+r"\b",markup)
        # Compare every displayed main item row, including deleted alpha and blanks.
        cell_rows = [[html.unescape(s) for s in re.findall(r"<td>(.*?)</td>",tr,re.S)]
                     for tr in re.findall(r"<tr>(.*?)</tr>",markup,re.S)]
        def same(cell, expected):
            if expected is None:
                return cell == "—"
            return abs(float(cell.rstrip("%"))-expected) <= 5.1e-7
        for cohort in run("study",*case)["cohorts"]:
            for item in cohort["analysis"]["overall"]["items"]:
                ref = [100*item["facility"], item.get("corrected_r"),item.get("groups",{}).get("discrimination"),
                       item.get("alpha_without"),item["submitted_blanks"]]
                assert any(len(row)==8 and row[0]==item["id"] and row[1].endswith("%") and
                           all(same(cell,x) for cell,x in zip(row[1:6],ref)) for row in cell_rows),item["id"]


def privacy(folder):
    design = save(folder/"special.json", {"items":[{"id":"<q>&<q>","type":"binary"}]})
    data = save(folder/"class.csv", 'id,class,<q>&<q>\nPRIVATE_221,"<班>&<班>",1')
    opts = save(folder/"labels.json", {"group_by":"class","rules_label":"<script>never()</script>"})
    for cmd in ["html","study"]:
        output = run(cmd,design,data,opts)
        assert "PRIVATE_221" not in str(output)
        if cmd == "html":
            assert "<script>" not in output
            assert "&lt;班&gt;&amp;&lt;班&gt;" in output
            assert "&lt;q&gt;&amp;&lt;q&gt;" in output


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temp:
        reconcile(Path(temp))
        print("PASS: per-form corrections, reordered keys, partial credit and exclusions.")
        groups(Path(temp))
        print("PASS: unequal classes, crossed forms, absent cells and invalid rows.")
        check_reports()
        privacy(Path(temp))
        print("PASS: independent 1000-draw intervals, paired changes, scales and offline HTML.")
