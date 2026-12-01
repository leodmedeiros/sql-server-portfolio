"""Independent synthetic-data oracle. Standard library only; no SQL connection."""
from collections import defaultdict
from datetime import datetime, timedelta
import json
from pathlib import Path

START = datetime(2024, 1, 1)
CHANNELS = {0: "Web", 1: "Partner", 2: "Store"}


def summarize(rows, start, end):
    totals = defaultdict(lambda: [0, 0])
    for when, status, channel, cents in rows:
        if start <= when < end and status == "P":
            totals[channel][0] += 1
            totals[channel][1] += cents
    return [
        {"channel": key, "paid_orders": count, "net_sales_cents": cents}
        for key, (count, cents) in sorted(totals.items())
    ]


def seed():
    for order_id in range(1, 1_000_001):
        when = START + timedelta(days=(order_id - 1) % 730, seconds=order_id % 86400)
        yield when, "X" if order_id % 10 == 0 else "P", CHANNELS[order_id % 3], 1000 + order_id % 99000


def main():
    july = datetime(2025, 7, 1)
    august = datetime(2025, 8, 1)
    expected = summarize(seed(), july, august)
    # Alternate date-component predicate, as in the baseline SQL.
    baseline = defaultdict(lambda: [0, 0])
    total_rows = 0
    for when, status, channel, cents in seed():
        total_rows += 1
        if when.year == 2025 and when.month == 7 and status == "P":
            baseline[channel][0] += 1
            baseline[channel][1] += cents
    assert total_rows == 1_000_000
    assert expected == [
        {"channel": key, "paid_orders": value[0], "net_sales_cents": value[1]}
        for key, value in sorted(baseline.items())
    ]
    fixtures = [
        (july - timedelta(seconds=1), "P", "Web", 100),
        (july, "P", "Web", 200),
        (july, "P", "Web", 300),
        (august - timedelta(seconds=1), "P", "Web", 400),
        (august, "P", "Web", 500),
        (datetime(2025, 7, 15), "X", "Web", 10000),
    ]
    assert summarize(fixtures, july, august) == [
        {"channel": "Web", "paid_orders": 3, "net_sales_cents": 900}
    ]
    assert summarize(fixtures, datetime(2025, 9, 1), datetime(2025, 10, 1)) == []
    saved = Path(__file__).resolve().parents[1] / "results" / "expected-aggregates.json"
    actual = {"source": "Python specification oracle; not SQL Server execution", "seed_rows": total_rows, "month": "2025-07", "aggregates": expected}
    assert json.loads(saved.read_text(encoding="utf-8")) == actual, "Expected aggregate fixture differs"
    print(json.dumps(actual, indent=2))
    print("PASS: specification equivalence and boundary fixtures. This check does not execute SQL.")


if __name__ == "__main__":
    main()
