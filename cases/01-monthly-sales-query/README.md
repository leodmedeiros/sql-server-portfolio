# Monthly sales report: date filtering and a covering index

**Status: validated on SQL Server 2022 LocalDB on December 1, 2026.**

In this synthetic warm-cache lab, the original query took a median 125 ms and 29,523 logical
reads. The range query with a covering index took 10 ms and 188 logical reads across five
measured executions each. Results and boundary assertions passed before and after adding the index.
These are local laboratory measurements, not a promise for production workloads.
See [raw evidence, plans and methodology](results/README.md).

## Business question

A monthly report groups paid orders by sales channel and returns order count and net sales.
The initial query extracts YEAR and MONTH from each order date. This lab evaluates a half-open
date range and a covering index, while preserving the report's result.

This is a self-directed portfolio exercise using entirely synthetic data. It is not a client case study.

## Data and scope

- Target: SQL Server 2019 or later on a dedicated personal development instance.
- Dedicated database: `PortfolioSalesLab`. No corporate connection may be used.
- Exactly 1,000,000 deterministic orders over 730 days starting January 1, 2024.
- Channels: Partner, Store and Web. Every tenth order is cancelled; all other orders are paid.
- Amount: `(1000 + OrderId % 99000) / 100`, stored as an exact decimal.
- A 200-character notes field models a wider transactional row that the report does not need.
- Report period: July 2025. All timestamps are timezone-free synthetic business times.
- Allow several hundred MB of database/log space; actual requirements depend on the engine.

Execution used a dedicated personal SQL Server 2022 Express LocalDB instance named TrabalhoUSD,
version 16.0.1000.6, with database compatibility level 160. No corporate server was contacted.
The runner uses Windows PowerShell 5.1 and System.Data.SqlClient; sqlcmd and Docker are not required.

## Design

The baseline uses `YEAR(OrderDate) = 2025 AND MONTH(OrderDate) = 7`.
The alternative uses `OrderDate >= @MonthStart AND OrderDate < @NextMonthStart`.
The exclusive upper bound includes the whole final day without relying on a last-second value.

The nonclustered index keys on OrderDate and includes status, channel and amount.
It can support the report without reading the notes field or performing key lookups.
An index seek or a particular speedup is a hypothesis to inspect in the actual plan, not a guarantee.
The index also costs storage and maintenance on writes; this lab does not benchmark that overhead.

## Run the lab

Use a **personal development SQL Server instance**. Do not reuse a remembered corporate connection.
Verify its server name in the connection dialog before executing anything.

In SQL Server Management Studio, enable **Query > SQLCMD Mode** in each script window.
The scripts use `:ON ERROR EXIT` so a failed database selection or guard stops execution.
Execute each complete file individually, in this order:

1. `sql/00-create-database.sql`: creates only PortfolioSalesLab and adds a lab marker.
   It refuses to replace an existing database. If it stops, inspect the error before proceeding.
2. `sql/01-seed.sql`: creates and seeds SalesOrder once, in a transaction.
   It refuses to replace an existing table.
3. `sql/05-verify.sql`: validates row count, baseline/range equality, expected aggregates and boundary fixtures.
4. Capture the **before-index** measurements using 02-baseline and 03-range-query.
5. `sql/04-add-index.sql`: adds the report index inside the marked lab database.
6. Run 05-verify again, then capture the **after-index** measurements using 02 and 03.

Alternatively, with sqlcmd installed, use the following pattern for each file.
Replace the placeholder with a verified personal instance. Do not pass passwords on the command line.

```powershell
sqlcmd -S "YOUR_PERSONAL_SQL_INSTANCE" -E -b -i "sql/00-create-database.sql"
```

Run from this case's directory. Authentication and certificate requirements depend on your local setup.
For a fresh, empty personal LocalDB instance named TrabalhoUSD, the captured run can also be
reproduced with `powershell.exe -NoProfile -File tools/Run-Lab.ps1`.
The runner only connects to that fixed instance, checks IsLocalDB, refuses to overwrite an existing
PortfolioSalesLab database, and stops on any SQL exception. It processes GO batch separators and
the scripts' stop-on-error directive without requiring sqlcmd. Create the personal instance first
using the Microsoft SqlLocalDB utility. Do not rerun setup against the retained evidence database.
No automatic database cleanup is supplied. Retain the lab for evidence; remove it manually only after review.
If setup is interrupted, inspect the existing lab instead of dropping objects automatically.

## Measurement protocol

Test these four variants to separate the predicate change from the index change:

| Variant | Query | Index |
| --- | --- | --- |
| baseline_no_index | 02-baseline | Primary key only |
| range_no_index | 03-range-query | Primary key only |
| baseline_with_index | 02-baseline | Primary key plus report index |
| range_with_index | 03-range-query | Primary key plus report index |

For each index stage, warm both queries once, then alternate them for at least five measured runs each.
Keep the same dataset, machine, engine settings, client and concurrency conditions.
These are warm-cache tests; do not flush shared caches or change server settings.

For measured runs, leave actual-plan capture off to reduce instrumentation overhead.
Record SalesOrder logical reads, execution CPU time and elapsed time from Messages.
Collect one additional actual execution plan per variant with Ctrl+M enabled, outside the timing sample.
Record actual rows read and access operators; distinguish rows read from grouped output rows.
Save the plans as `.sqlplan` files and note spills, estimates versus actual rows, and index/key lookups.

Populate `results/measurements.csv`, expanding to one row per measured run.
Record SQL Server version/edition, database compatibility level, CPU, memory, seed row count,
test date and cache procedure alongside the results. Inspect plan files for local identifiers before publishing.

Use medians of at least five executions for CPU and elapsed time. Compare read counts as well.
Calculate reduction only when the baseline is greater than zero:
`(baseline - candidate) / baseline * 100`.
If CPU timing rounds to zero, label its percentage unavailable instead of claiming a reduction.
Do not use optimizer estimated cost percentages as elapsed-time speedups.

## Correctness and expected results

`sql/05-verify.sql` compares the grouped results in both directions using EXCEPT and
checks independently generated aggregates. Fixtures cover month start, month end, next-month exclusion,
cancelled orders, duplicate timestamps and a month with no data. An empty month produces no grouped rows.

Expected July values from the Python data specification:

| Channel | Paid orders | Net sales (synthetic currency units) |
| --- | ---: | ---: |
| Partner | 12,786 | 6,398,350.38 |
| Store | 12,787 | 6,397,734.96 |
| Web | 12,787 | 6,399,090.76 |

These arithmetic expectations were independently calculated in Python and then matched by the
SQL Server assertions. The machine-readable fixture stores integer cents.

Run the independent specification check with Python 3.10+ and no additional packages:

```powershell
python tests/reference_oracle.py
```

This check does not parse or execute T-SQL. Engine correctness is checked separately by 05-verify.
To reconcile saved measurements and plans with their raw evidence, run
`python tests/validate_measurements.py`.

## Validation scope

Completed: one million seeded rows, SQL assertions before and after indexing, twenty measured
executions, four separately captured actual plans, and reconciliation of every CSV sample
against raw messages and returned aggregates.

Not evaluated: production workloads, concurrent writes, sustained load, index write overhead,
other hardware or SQL Server editions. No server cache was flushed.

## Microsoft references

- [SET STATISTICS IO](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-statistics-io-transact-sql)
- [SET STATISTICS TIME](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-statistics-time-transact-sql)
- [Included columns in indexes](https://learn.microsoft.com/en-us/sql/relational-databases/indexes/create-indexes-with-included-columns)
- [sqlcmd error handling and batch commands](https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-commands)
