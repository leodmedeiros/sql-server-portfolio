# Local benchmark results

Measured December 1, 2026 on the personal TrabalhoUSD LocalDB instance. All data is synthetic.

## Environment and procedure

- SQL Server 2022 Express LocalDB 16.0.1000.6, 64-bit; compatibility level 160.
- The SQL Server system information view reported 4 visible logical CPUs and 33,101,520 KB physical memory.
- Windows PowerShell 5.1 with System.Data.SqlClient; local Windows integrated authentication.
- 1,000,000 rows; report month July 2025; 38,360 paid orders in 3 output groups.
- One warm-up of each query per index stage, followed by five alternating runs per query.
- Default engine settings, no cache flush, no deliberately generated concurrent workload.
- Actual-plan collection was disabled during timing. One additional actual plan per variant was captured separately.
- CPU and elapsed figures are execution-time messages for the query batch; parse/compile timing is excluded.
  The range batch also includes its variable declarations, whose execution-time messages were zero here.

## Results

Medians across five measured runs for each variant:

| Variant | Logical reads | CPU (ms) | Elapsed (ms) | Access operator | Actual rows read |
| --- | ---: | ---: | ---: | --- | ---: |
| Original predicate, no report index | 29,523 | 110 | 125 | Clustered Index Scan | 1,000,000 |
| Range predicate, no report index | 29,523 | 47 | 59 | Clustered Index Scan | 1,000,000 |
| Original predicate, with report index | 4,343 | 94 | 109 | Index Scan | 1,000,000 |
| Range predicate, with report index | 188 | 15 | 10 | Index Seek | 42,470 |

Logical reads count 8 KB pages, not rows. The access operator and rows read come from each
separate actual-plan capture; they are repeated in the CSV as context, not captured per timed run.
All four plans returned 38,360 rows from the table access operator before grouping and
3 rows from the final aggregation. No warning nodes were present in those captured plans.

Compared with the original query without the report index, the combined change reduced logical
reads by 99.36% and median elapsed time by 92.0% in this run.
The predicate change alone reduced elapsed time but still scanned the same pages.
The index alone enabled a narrower scan, while the range predicate plus the index enabled a seek.
This four-way comparison keeps these effects distinct.

The small timings are sensitive to scheduling, timer resolution and cache conditions.
Some optimized CPU samples were zero milliseconds; the raw samples are retained.
These five-run medians describe this lab and do not establish production service levels.
No statistical significance or universal speedup is claimed.

## Index cost

After creation, the report index used 34,744 KB (about 33.9 MiB), compared with 236,184 KB
for the clustered primary key. That is approximately 14.7% additional storage relative to the
clustered index. Both figures are used pages, including index allocation overhead.
Insert/update/delete overhead and broader workload regressions were not measured.

## Correctness and evidence

SQL assertions passed before and after index creation: seed row count, bidirectional aggregate
equivalence, independent expected values, month boundaries, cancelled orders, duplicate timestamps
and an empty month. Each measured execution also returned the expected three aggregates.

- [All twenty samples](measurements.csv)
- [Raw messages and aggregate results](raw/)
- [Four actual execution plans](plans/)
- [Engine version](raw/environment.txt)
- [CPU visibility, memory and index sizes](raw/hardware-index.txt)
- [Saved SQL assertion output](raw/05-verify.sql.txt)
- [Independent expected aggregates](expected-aggregates.json)

Validation commands from the case directory:

```powershell
python tests/reference_oracle.py
python tests/validate_measurements.py
```

The first command checks the synthetic data specification without a SQL connection.
The second reconciles every CSV sample with raw SQL messages, expected aggregates and actual-plan XML.
The T-SQL assertions were executed separately on SQL Server. Re-running Python alone is not a new SQL benchmark.
