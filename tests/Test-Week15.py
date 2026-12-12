"""Validate the SQL export against the original orders; also check published CSVs offline."""
import argparse
import csv
import hashlib
import io
import json
import subprocess
import sys
import tempfile
from collections import Counter
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIRST = date(2026, 9, 13)
CUT = date(2026, 11, 24)
SKUS = [f"W15T{i:02d}" for i in range(1, 7)]
FIELDS = ("sales_date", "product_id", "product_name", "day_index", "iso_weekday",
          "day_type", "holiday", "is_makeup_workday", "opening_stock", "sales_qty", "split")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def expected(history):
    """Rebuild rows from order items and receipts, without SQL or current inventory."""
    products = {p["id"]: p["name"] for p in history["products"]}
    require(sorted(products) == SKUS, "Unexpected product scope")
    orders = {o["id"]: o for o in history["orders"]}
    sold, receipts = Counter(), Counter()
    for item in history["items"]:
        order = orders[item["order"]]
        if order["status"] == "已完成":
            sold[order["ended"][:10], item["sku"]] += item["qty"]
    for batch in history["batches"]:
        receipts[batch["received"][:10], batch["sku"]] += batch["qty"]

    stock = Counter()
    for i in range(90):
        day = FIRST + timedelta(days=i)
        day_text = day.isoformat()
        previous = (day - timedelta(days=1)).isoformat()
        holiday = "无"
        if day.month == 9 and day.day in (25, 26, 27):
            holiday = "中秋节"
        if day.month == 10 and day.day <= 7:
            holiday = "国庆节"
        makeup = day_text in ("2026-09-20", "2026-10-10")
        kind = "周末" if day.weekday() >= 5 and not makeup else "工作日"
        for sku in SKUS:
            stock[sku] += receipts[previous, sku] - sold[previous, sku]
            yield dict(sales_date=day_text, product_id=sku, product_name=products[sku],
                       day_index=i + 1, iso_weekday=day.isoweekday(),
                       day_type=kind if holiday == "无" else "节假日", holiday=holiday,
                       is_makeup_workday=int(makeup), opening_stock=stock[sku],
                       sales_qty=sold[day_text, sku], split="train" if day < CUT else "test")


def csv_text(rows):
    buf = io.StringIO(newline="")
    writer = csv.DictWriter(buf, fieldnames=FIELDS, lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
    return buf.getvalue()


def summary(rows):
    return dict(rows=len(rows), first=rows[0]["sales_date"], last=rows[-1]["sales_date"],
                cups=sum(r["sales_qty"] for r in rows),
                zero_rows=sum(r["sales_qty"] == 0 for r in rows))


def validate(history, database):
    rows = database["dataset"]
    reference = list(expected(history))
    require(len(rows) == len(reference) == 540, "Expected 6 products x 90 days")
    for n, (actual, want) in enumerate(zip(rows, reference), 1):
        require(actual == want, f"Row {n}: {actual} != {want}")
        require(0 <= actual["sales_qty"] <= actual["opening_stock"], f"Stock mismatch at row {n}")

    counts = Counter(o["status"] for o in history["orders"])
    require(set(counts) == {"已完成", "已取消", "待支付", "待出库"}, "Missing status case")
    require(counts == {s["status"]: s["orders"] for s in database["statuses"]}, "Order status mismatch")
    for key in ("orders", "items", "allocations", "batches"):
        require(database[key] == len(history[key]), f"Load count mismatch: {key}")
    states = {o["id"]: o["status"] for o in history["orders"]}
    amounts = Counter()
    for item in history["items"]:
        amounts[states[item["order"]]] += item["qty"]
    reserved = amounts["待出库"] + amounts["待支付"]
    require(reserved == database["reserved_cups"], "Active reservation mismatch")
    total = summary(rows)
    require(database["shipped_cups"] == total["cups"], "Shipped quantity mismatch")
    received = sum(b["qty"] for b in history["batches"])
    require(received - total["cups"] == database["closing_stock"], "Closing balance mismatch")
    allocations = Counter(a["item"] for a in history["allocations"])
    multi_lot = sum(allocations[i["id"]] > 1 for i in history["items"] if states[i["order"]] == "已完成")
    require(all(r["sales_qty"] == 0 for r in rows if r["sales_date"] == "2026-11-05")
            and total["zero_rows"] > 6 and multi_lot > 0,
            "Missing zero-sales or multi-lot examples")

    train = [r for r in rows if r["split"] == "train"]
    test = [r for r in rows if r["split"] == "test"]
    require(len(train) == 432 and len(test) == 108 and train + test == rows
            and train[-1]["sales_date"] < test[0]["sales_date"], "Invalid time split")
    daily = {}
    for kind in ("工作日", "周末", "节假日"):
        selected = [r for r in rows if r["day_type"] == kind]
        days = len({r["sales_date"] for r in selected})
        cups = sum(r["sales_qty"] for r in selected)
        daily[kind] = dict(days=days, cups=cups, cups_per_day=round(cups / days, 2))
    require(daily["工作日"]["cups_per_day"] < daily["周末"]["cups_per_day"] < daily["节假日"]["cups_per_day"],
            "Synthetic day-type pattern missing")
    files = {"dataset.csv": csv_text(rows), "train.csv": csv_text(train), "test.csv": csv_text(test)}
    report = {
        "database": {k: v for k, v in database.items() if k != "dataset"},
        "validation": {
            "rows_recomputed": len(reference),
            "distinct_product_dates": len({(r["sales_date"], r["product_id"]) for r in rows}),
            "overlap_dates": len({r["sales_date"] for r in train} & {r["sales_date"] for r in test}),
            "makeup_workdays": sorted({r["sales_date"] for r in rows if r["is_makeup_workday"]}),
            "cups_by_order_status": dict(amounts),
            "multi_lot_completed_items": multi_lot,
            "received_cups": received,
            "sales_minus_shipped": total["cups"] - database["shipped_cups"],
            "stock_difference": received - total["cups"] - database["closing_stock"],
        },
        "dataset": total, "train": summary(train), "test": summary(test),
        "day_types": daily,
        "products": {sku: summary([r for r in rows if r["product_id"] == sku]) for sku in SKUS},
        "sha256_utf8_lf": {name: hashlib.sha256(data.encode()).hexdigest() for name, data in files.items()},
    }
    return files, report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", type=Path, help="Validate and export a new Run-Week15.ps1 result")
    args = parser.parse_args()
    folder = args.run or ROOT / "result/week15"
    if args.run:
        history = load(folder / "history.json")
        database = load(folder / "database.json")
    else:
        # Reconstruct the same sample without requiring SQL Server or writing to result/.
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "history.json"
            subprocess.run([sys.executable, "-B", ROOT / "scripts/Generate-Week15.py", raw], check=True)
            history = load(raw)
        database = load(folder / "quality.json")["database"]
        database["dataset"] = list(expected(history))

    files, report = validate(history, database)
    if args.run:
        for name, data in files.items():
            (folder / name).write_bytes(data.encode("utf-8"))
        text = json.dumps(report, ensure_ascii=False, indent=2) + "\n"
        (folder / "quality.json").write_bytes(text.encode("utf-8"))
    for name, data in files.items():
        require((folder / name).read_text(encoding="utf-8") == data, f"Unexpected data in {name}")
    require(load(folder / "quality.json") == report, "Quality report mismatch")
    print("WEEK15_PASS", "SQL" if args.run else "offline", report["dataset"])


if __name__ == "__main__":
    main()
