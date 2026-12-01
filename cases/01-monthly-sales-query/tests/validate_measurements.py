"""Reconcile every CSV measurement with saved SQL messages and actual plan XML."""
import csv
import re
import statistics
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
NS = {"s": "http://schemas.microsoft.com/sqlserver/2004/07/showplan"}


def raw_metrics(text):
    reads = re.findall(r"Table 'SalesOrder'\. Scan count \d+, logical reads (\d+)", text)
    times = re.findall(
        r"SQL Server Execution Times:\s*CPU time = (\d+) ms,\s*elapsed time = (\d+) ms", text
    )
    assert reads and times, "Missing raw SQL metrics"
    return (
        sum(map(int, reads)),
        sum(int(cpu) for cpu, _ in times),
        sum(int(elapsed) for _, elapsed in times),
    )


def plan_metrics(path):
    tree = ET.parse(path)
    access = [
        op for op in tree.findall(".//s:RelOp", NS)
        if op.get("PhysicalOp") in {"Index Seek", "Index Scan", "Clustered Index Scan"}
    ]
    assert len(access) == 1, "Inspect changed plan shape before parsing"
    rows = sum(
        int(counter.get("ActualRowsRead"))
        for counter in access[0].findall("./s:RunTimeInformation/s:RunTimeCountersPerThread", NS)
    )
    return access[0].get("PhysicalOp"), rows


def main():
    with (ROOT / "results/measurements.csv").open(encoding="utf-8-sig", newline="") as stream:
        records = list(csv.DictReader(stream))
    variants = {
        "baseline_no_index", "range_no_index", "baseline_with_index", "range_with_index"
    }
    assert len(records) == 20
    assert {record["variant"] for record in records} == variants
    expected_results = [
        "SalesChannel=Partner; PaidOrders=12786; NetSales=6398350.38",
        "SalesChannel=Store; PaidOrders=12787; NetSales=6397734.96",
        "SalesChannel=Web; PaidOrders=12787; NetSales=6399090.76",
    ]
    for variant in sorted(variants):
        runs = [record for record in records if record["variant"] == variant]
        assert sorted(int(record["run"]) for record in runs) == [1, 2, 3, 4, 5]
        for record in runs:
            raw = (ROOT / "results/raw" / (variant + "-" + record["run"] + ".txt")).read_text()
            assert all(line in raw for line in expected_results), "Unexpected query result"
            actual = raw_metrics(raw)
            saved = tuple(int(record[key]) for key in ("logical_reads", "cpu_ms", "elapsed_ms"))
            assert saved == actual, "CSV differs from SQL messages"
            operator, rows_read = plan_metrics(ROOT / "results" / record["plan_file"])
            assert record["access_operator"] == operator
            assert int(record["rows_read"]) == rows_read
            assert int(record["rows_returned"]) == 3
        medians = {
            key: statistics.median(int(record[key]) for record in runs)
            for key in ("logical_reads", "cpu_ms", "elapsed_ms")
        }
        print(variant, medians)
    print("PASS: 20 raw samples, aggregates, CSV values and four separately captured plans.")


if __name__ == "__main__":
    main()
