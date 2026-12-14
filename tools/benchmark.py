"""Reproducible CLI benchmark. Run from a fresh JS debug build (Node 24)."""
import argparse
import csv
import hashlib
import io
import json
import math
from pathlib import Path
import platform
import random
import statistics
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
CLI = Path("_build/js/debug/build/cmd/moonitemlab/moonitemlab.js")


def synthetic(folder, n, k):
    rng = random.Random(1212)
    questions = [{"id": f"q{j}", "type": "single", "choices": ["A", "B", "C"],
                  "keys": ["A"]} for j in range(k)]
    columns = ["id"] + [x["id"] for x in questions]
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n")
    writer.writerow(columns)
    sums = []
    hits = 0
    for i in range(n):
        labels = rng.choices("ABC", k=k)
        sums.append(labels.count("A"))
        hits += labels[0] == "A"
        writer.writerow([str(i), *labels])
    spec, data, options, new = [folder / name for name in ("old.json", "data.csv", "settings.json", "new.json")]
    data.write_bytes(buf.getvalue().encode())
    spec.write_bytes(json.dumps({"items": questions}).encode())
    questions[0]["keys"] = ["B"]
    new.write_bytes(json.dumps({"items": questions}).encode())
    options.write_bytes(b"{}")
    return spec, data, options, new, sums, hits


def check(command, output, sums, hits, k):
    if command == "html":
        assert b"<!doctype html>" in output.lower() and b"q0" in output and b"q" + str(k-1).encode() in output
        page = output.decode("utf-8")
        assert f"有效 {len(sums)} 份" in page
        assert f"<td>q0</td><td>{100*hits/len(sums):.6f}".rstrip("0").rstrip(".")+"%</td>" in page
        return
    result = json.loads(output)
    form = result["forms"][0]
    if command == "score":
        assert [r["total"] for r in form["rows"]] == sums
    elif command == "rescore":
        assert [r["before"] for r in form["rows"]] == sums
        assert form["summary"]["lost"] == hits
    else:
        assert form["retained"] == len(sums)
        assert math.isclose(form["overall"]["total"]["mean"], statistics.mean(sums))
        assert math.isclose(form["overall"]["items"][0]["facility"], hits / len(sums))
        assert len(form["overall"]["items"]) == k


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--root", type=Path, default=ROOT)
    p.add_argument("--legacy", action="store_true")
    p.add_argument("--small", action="store_true")
    p.add_argument("--repeats", type=int, default=3)
    args = p.parse_args()
    cli = args.root / CLI
    assert cli.is_file() and args.repeats > 0, "Run moon build --target js first"
    node = subprocess.check_output(["node", "-v"], text=True).strip()
    print(platform.platform(), platform.processor(), node, "debug JS, repeats:", args.repeats, flush=True)
    print(subprocess.check_output(["moon", "version", "--all"], cwd=args.root, text=True).splitlines()[1])
    with tempfile.TemporaryDirectory() as td:
        folder = Path(td)
        probe = folder / "peak.cjs"
        probe.write_text("process.on('exit',()=>console.error('peakKiB',process.resourceUsage().maxRSS))")
        for n, k in ([(1000, 30)] if args.small else [(1000, 30), (10000, 50)]):
            spec, data, options, new, sums, hits = synthetic(folder, n, k)
            print(n, k, "CSV sha256", hashlib.sha256(data.read_bytes()).hexdigest(), flush=True)
            tasks = {"score": [spec, data], "analyze": [spec, data]}
            if not args.legacy:
                tasks.update({"rescore": [spec, new, data], "html": [spec, data, options]})
                if n == 1000:
                    boot = folder / "boot.json"
                    boot.write_text('{"draws":200,"seed":1212}')
                    tasks["study"] = [spec, data, boot]
            for command, inputs in tasks.items():
                times, peaks = [], []
                digest = None
                for index in range(args.repeats+1):
                    start = time.perf_counter()
                    proc = subprocess.run(["node", "--require", probe, cli, command, *inputs],
                                          capture_output=True, timeout=180)
                    elapsed = time.perf_counter()-start
                    assert proc.returncode == 0, (proc.stderr[-400:], proc.stdout[:250])
                    peak = int(proc.stderr.split(b"peakKiB ")[-1])
                    output = proc.stdout
                    checksum = hashlib.sha256(output).hexdigest()
                    if index == 0:
                        if command == "study":
                            block = json.loads(output)["cohorts"][0]
                            assert block["analysis"]["retained"] == n
                            assert block["intervals"]["mean"]["valid"] == 200
                            assert math.isclose(block["analysis"]["overall"]["total"]["mean"], statistics.mean(sums))
                        else:
                            check(command, output, sums, hits, k)
                        digest = checksum
                    else:
                        assert checksum == digest
                        times.append(elapsed)
                        peaks.append(peak)
                print(command, "median_s", round(statistics.median(times), 3),
                      "peak_MiB", round(max(peaks)/1024, 1), "bytes", len(output),
                      "stable", digest[:12], "PASS", flush=True)


if __name__ == "__main__":
    main()
