"""Week 16: fit one ordinary least squares model per product."""
import argparse
import csv
from datetime import date, timedelta
from decimal import Decimal, ROUND_CEILING
import hashlib
import json
from pathlib import Path
from statistics import mean
from uuid import uuid4

FORECAST = date(2026, 12, 12)
START = FORECAST - timedelta(days=90)
FIELDS = ('sales_date', 'product_id', 'product_name', 'day_index', 'iso_weekday',
          'day_type', 'holiday', 'is_makeup_workday', 'opening_stock', 'sales_qty', 'split')
MODEL = 'OLS(day_index) per product v1'
SAFETY = 10


def linear_regression(days, sales):
    day_mean, sales_mean = mean(days), mean(sales)
    slope = (sum((day - day_mean) * (qty - sales_mean) for day, qty in zip(days, sales))
             / sum((day - day_mean) ** 2 for day in days))
    return slope, sales_mean - slope * day_mean


def analyze(records):
    groups = {}
    for record in records:
        if any(record.get(field) is None or not str(record[field]).strip() for field in FIELDS):
            raise ValueError('Missing or blank dataset field')
        row = {field: str(record[field]) for field in FIELDS}
        day = date.fromisoformat(row['sales_date'])
        index = (day - START).days + 1
        qty = int(row['sales_qty'])
        if (not 1 <= index <= 90 or int(row['day_index']) != index
                or int(row['iso_weekday']) != day.isoweekday()
                or row['split'] != ('train' if index <= 72 else 'test')
                or not 0 <= qty <= int(row['opening_stock'])
                or not row['product_id'] or not row['product_name']
                or row['day_type'] not in ('工作日', '周末', '节假日')
                or row['holiday'] in ('', 'None')
                or row['is_makeup_workday'] not in ('0', '1')):
            raise ValueError('Invalid date, calendar feature, split or quantity')
        groups.setdefault(row['product_id'], []).append(row)

    if len(groups) != 6:
        raise ValueError('Expected six Week 15 products')
    canonical, evaluation, forecasts = [], [], {}
    for product, rows in sorted(groups.items()):
        rows.sort(key=lambda row: row['sales_date'])
        indices = [int(row['day_index']) for row in rows]
        if indices != list(range(1, 91)):
            raise ValueError('Missing or duplicate product dates')
        canonical.extend(rows)
        quantities = [int(row['sales_qty']) for row in rows]
        slope, intercept = linear_regression(indices[:72], quantities[:72])
        for index, actual, row in zip(indices[72:], quantities[72:], rows[72:]):
            prediction = round(max(0, intercept + slope * index), 6)
            evaluation.append(dict(product_id=product, sales_date=row['sales_date'],
                                   actual=actual, predicted=prediction))
        slope, intercept = linear_regression(indices, quantities)
        forecasts[product] = round(intercept + slope * 91, 6)

    version = hashlib.sha256(json.dumps(canonical, ensure_ascii=False, sort_keys=True,
                                        separators=(',', ':')).encode()).hexdigest()
    return dict(data_sha256=version, first_date=str(START),
                last_date=str(FORECAST - timedelta(days=1)), forecast_date=str(FORECAST),
                rows=len(canonical), zero_sales_rows=sum(row['sales_qty']=='0' for row in canonical),
                model=MODEL, mae=round(mean(abs(r['actual'] - r['predicted'])
                                           for r in evaluation), 6),
                evaluation=evaluation, forecasts=forecasts)


def quantities(raw, stock):
    raw = Decimal(str(raw))
    nonnegative = max(Decimal(0), raw)
    rounded = int(nonnegative.to_integral_value(rounding=ROUND_CEILING))
    return raw, nonnegative, rounded, max(0, rounded + SAFETY - stock)


STOCK = """
SELECT p.ProductID, COALESCE(SUM(CONVERT(bigint,b.OnHandQty) - COALESCE(r.qty,0)),0)
FROM dbo.Product p
LEFT JOIN dbo.PurchaseOrderItem i ON i.ProductID=p.ProductID
LEFT JOIN dbo.InventoryBatch b ON b.PurchaseItemID=i.PurchaseItemID
  AND b.BatchStatus=N'合格' AND b.ExpiryDate>?
OUTER APPLY (
    SELECT SUM(CONVERT(bigint,ReservedQty)) AS qty
    FROM dbo.InventoryReservation
    WHERE BatchID=b.BatchID AND ReservationStatus=N'有效'
) r
WHERE p.CategoryID='W15TEA'
GROUP BY p.ProductID
"""


def run(connection_string):
    import pyodbc

    db = pyodbc.connect(connection_string, timeout=10)
    run_id = str(uuid4())
    report = None
    stage = 'read and validate dataset'
    try:
        cursor = db.cursor()
        cursor.execute("""INSERT dbo.prediction_run(run_id, forecast_date, model_name, status)
                          VALUES (?, ?, ?, 'running')""", run_id, FORECAST, MODEL)
        db.commit()
        try:
            cursor.execute('SET TRANSACTION ISOLATION LEVEL SERIALIZABLE')
            cursor.execute('SELECT * FROM dbo.vw_Week15Dataset')
            names = [column[0] for column in cursor.description]
            report = analyze(dict(zip(names, row)) for row in cursor.fetchall())
            stage = 'read available stock'
            stock = dict(tuple(row) for row in cursor.execute(STOCK, FORECAST))
            if stock.keys() != report['forecasts'].keys() or min(stock.values()) < 0:
                raise ValueError('Stock coverage or balances are invalid')
            stage = 'write prediction results'
            results = []
            for product, raw in report['forecasts'].items():
                available = stock[product]
                raw, nonnegative, rounded, suggested = quantities(raw, available)
                cursor.execute("""INSERT dbo.prediction_result
                    (run_id, product_id, raw_prediction, predicted_qty, rounded_qty,
                     available_stock, safety_stock, suggested_qty)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
                    run_id, product, raw, nonnegative, rounded, available, SAFETY, suggested)
                results.append(dict(product_id=product, available_stock=available,
                                    safety_stock=SAFETY, rounded_qty=rounded, suggested_qty=suggested))
            cursor.execute("""UPDATE dbo.prediction_run SET status='succeeded',
                finished_at=SYSUTCDATETIME(), data_sha256=?, history_start=?, history_end=?, row_count=?
                WHERE run_id=?""", report['data_sha256'], START,
                FORECAST - timedelta(days=1), report['rows'], run_id)
            db.commit()
        except Exception as exc:
            db.rollback()
            reason = str(exc) if isinstance(exc, ValueError) else type(exc).__name__
            cursor.execute("""UPDATE dbo.prediction_run SET status='failed',
                finished_at=SYSUTCDATETIME(), error_message=? WHERE run_id=?""",
                f'{stage}: {reason}'[:400], run_id)
            db.commit()
            raise SystemExit(f'Run {run_id} failed: {stage}: {reason}') from None
        report.update(run_id=run_id, recommendations=results, source='SQL Server')
        return report
    finally:
        db.close()


if __name__ == '__main__':
    import os

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--offline-csv', type=Path)
    args = parser.parse_args()
    if args.offline_csv:
        with args.offline_csv.open(encoding='utf-8-sig', newline='') as source:
            result = analyze(csv.DictReader(source))
        result['source'] = 'Week 15 CSV; no database writes'
    else:
        result = run(os.environ['WEEK16_CONNECTION_STRING'])
    print(json.dumps(result, ensure_ascii=False, indent=2))
