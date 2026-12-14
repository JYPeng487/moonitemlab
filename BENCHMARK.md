# Reproducing the workload measurements

These measurements use the 0.2.0 implementation on 2026-12-14. The comparison build is [0.1.1](https://github.com/JYPeng487/moonitemlab/tree/f331350f5d96ba44b801ecc2f57edc0f67db2a98). CPU load, the filesystem and the VM can change the times. These are measured workloads, with no guarantee for larger data.

## Method

Ubuntu 22.04 on WSL2, Linux 6.6.87.2 x86-64, Intel Core i7-14700HX, 28 logical CPUs, 7.64 GiB guest RAM. MoonBit 1.0.0-rc2+ca74ebe6d, JS debug build, Node.js 24.14.0. Each measurement starts a fresh Node process. Time includes startup, reading the CSV, computing and capturing the resulting text or JSON. It excludes compilation, input generation and Python verification. The script discards one warm-up, reports the median of three measured runs and the maximum process peak RSS across those runs. The output size is UTF-8 bytes including the newline.

```sh
moon build --target js
python3 tools/benchmark.py
```

To repeat the historical comparison, build the 0.1.1 checkout in a separate directory and pass its path to this version's script using `--legacy --root ../baseline`. CI uses only the small workload for a smoke check.

## Results

| People × items | Operation | Median seconds | Peak MiB | Output bytes |
| --- | --- | ---: | ---: | ---: |
| 1,000 × 30 | score | 0.113 | 113.8 | 1,357,748 |
| 1,000 × 30 | analyze | 0.090 | 86.8 | 34,414 |
| 1,000 × 30 | rescore | 0.113 | 88.2 | 102,935 |
| 1,000 × 30 | html | 0.097 | 86.0 | 19,064 |
| 1,000 × 30 | study, 200 draws | 0.149 | 85.9 | 37,260 |
| 10,000 × 50 | score | 1.338 | 664.3 | 22,389,237 |
| 10,000 × 50 | analyze | 0.777 | 321.3 | 59,398 |
| 10,000 × 50 | rescore | 0.439 | 306.0 | 1,045,494 |
| 10,000 × 50 | html | 0.855 | 320.7 | 30,642 |

On the same machine and inputs, the 0.1.1 score export used 147.0 MiB and 0.117 s on the small table and 1,020.0 MiB and 1.426 s on the larger one. Writing one JSON row at a time into the output buffer reduced peak RSS by about 35% on the larger table. Object key order may differ. The 0.1.1 analysis used 85.3 MiB and 0.088 s, then 312.6 MiB and 0.801 s. The new analysis still recomputes remaining scores from other columns to preserve small differences when one item has much larger scores. Its cost grows quadratically in the number of items. The library and CLI still keep the data in memory.

## Inputs and checks

The script generates single-choice data with three equally likely alternatives, seed 1212 and key A. It changes the first key to B for rescoring. HTML and ordinary analysis have no resampling cost. The separate study workload uses 200 draws with seed 1212. We have not benchmarked 1,000 draws on the 10,000-person dataset.

The checks cover every initial row total, first-item facility, aggregate means, original totals and the number losing points after a key change, HTML counts and item coverage, sampled replicate count and repeatability. The differential test scripts exercise the detailed statistical formulas on smaller known inputs. The generator uses a temporary folder. The two CSV SHA-256 digests are

- 1,000 × 30  `8c8a16e8feb90e956b4dc7590c5d36df000896932c8fe04067d69ead19c3209a`
- 10,000 × 50  `fbcb2a635c69e2b1e835dca66952ad62e0031673b8f7becc976ea68cf4af15fb`
