"""Run once on a fresh Week 15 LocalDB fixture. Never use a shared database."""
import json
import os
from pathlib import Path
import re
import sys
from uuid import uuid4
import pyodbc

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import train_predict as model

connection = os.environ['WEEK16_CONNECTION_STRING']
db = pyodbc.connect(connection, autocommit=True)
cur = db.cursor()


def execute(sql, *args):
    cur.execute(sql, *args)
    # Nested receipt returns rows before the outer transaction commits.
    while cur.nextset():
        pass


def scalar(sql, *args):
    return cur.execute(sql, *args).fetchval()


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def attempt(product='W15T06', day='20261212', error=None):
    try:
        execute('EXEC dbo.sp_RestockForecast ?,?', product, day)
    except pyodbc.Error as exc:
        if not error or str(error) not in str(exc):
            raise
        check(scalar('SELECT TOP 1 reason FROM dbo.restock_feedback ORDER BY attempt_id DESC')
              .startswith(str(error)), 'Failure feedback missing')
    else:
        check(not error, 'Expected failure')


def receipt_counts():
    return tuple(scalar(f"SELECT COUNT(*) FROM dbo.{table}") for table in
                 ('PurchaseOrder', 'PurchaseOrderItem', 'InventoryBatch', 'InventoryMovement'))


def replay():
    name = scalar('SELECT DB_NAME()')
    check(re.fullmatch(r'DataBaseLab_Week6_Week1015[0-9]+', name)
          and scalar("SELECT CAST(SERVERPROPERTY('IsLocalDB') AS int)") == 1, 'Dedicated LocalDB only')
    for file in ('week16/setup.sql', 'week17/restock_transaction.sql'):
        for batch in re.split(r'(?im)^GO\s*$', (ROOT / 'sql' / file).read_text(encoding='utf8')):
            if batch.strip():
                execute(batch)
    check(not scalar('SELECT COUNT(*) FROM dbo.restock_feedback'), 'Use a fresh fixture')
    counts = receipt_counts()
    check(not scalar('SELECT COUNT(*) FROM dbo.prediction_run'), 'Expected empty prediction tables')
    attempt(error=51903)
    baseline = model.run(connection)
    check(all(r['suggested_qty'] == 0 for r in baseline['recommendations']), 'Expected full stock')
    attempt('W15T01')
    check(scalar("SELECT COUNT(*) FROM dbo.restock_feedback WHERE outcome='skipped'") == 1,
          'Zero suggestion')
    attempt('UNKNOWN', error=51901)
    attempt(day='20261211', error=51902)
    execute("""UPDATE b SET BatchStatus=N'隔离' FROM dbo.InventoryBatch b
               JOIN dbo.PurchaseOrderItem i ON i.PurchaseItemID=b.PurchaseItemID
               WHERE i.ProductID='W15T06' AND b.OnHandQty>0""")
    attempt(error=51905)
    forecast = model.run(connection)
    check(baseline['data_sha256'] == forecast['data_sha256'], 'Historical data changed')
    sku = next(x for x in forecast['recommendations'] if x['product_id'] == 'W15T06')
    check(sku['suggested_qty'] == 15 and sku['available_stock'] == 0, 'Unexpected shortage')
    # Newer failed, wrong-day and incomplete runs. The incomplete run contains the requested SKU.
    fixtures = [str(uuid4()) for _ in range(3)]
    execute("""DECLARE @bad uniqueidentifier=?, @other uniqueidentifier=?, @failed uniqueidentifier=?;
        INSERT dbo.prediction_run(run_id,finished_at,forecast_date,model_name,status,error_message)
        VALUES(@failed,SYSUTCDATETIME(),'20261212','fixture','failed',N'test');
        INSERT dbo.prediction_run(run_id,finished_at,forecast_date,model_name,status,
                                  history_start,history_end,row_count,data_sha256)
        SELECT v.id,SYSUTCDATETIME(),v.d,'fixture','succeeded',history_start,history_end,
               row_count,data_sha256 FROM dbo.prediction_run
        CROSS JOIN (VALUES(@bad,'20261212'),(@other,'20261213')) v(id,d) WHERE run_id=?;
        INSERT dbo.prediction_result
        SELECT v.id,product_id,raw_prediction,predicted_qty,rounded_qty,available_stock,
               safety_stock,suggested_qty FROM dbo.prediction_result
        CROSS JOIN (VALUES(@bad),(@other)) v(id)
        WHERE run_id=? AND (v.id=@other OR product_id='W15T06');""",
        *fixtures, forecast['run_id'], forecast['run_id'])
    try:
        execute("""CREATE TRIGGER dbo.w17_test_error ON dbo.restock_feedback AFTER INSERT AS
                   IF EXISTS (SELECT 1 FROM inserted WHERE outcome='received')
                       THROW 51999,'Simulated failure after receipt.',1;""")
        try:
            attempt(error=51999)
        finally:
            execute('DROP TRIGGER dbo.w17_test_error')
        check(receipt_counts() == counts, 'Partial receipt after rollback')
        attempt()
    finally:
        execute("""DELETE dbo.prediction_result WHERE run_id IN (?,?,?);
                   DELETE dbo.prediction_run WHERE run_id IN (?,?,?);""", *fixtures, *fixtures)
    execute((ROOT / 'sql/week16/verify.sql').read_text(encoding='utf8'))
    check(scalar('SELECT COUNT(*) FROM dbo.prediction_run') == 2, 'Unexpected test runs')
    attempt(error=51904)
    check(receipt_counts() == tuple(x + 1 for x in counts), 'Duplicate or missing receipt')
    row = cur.execute("""SELECT f.run_id,f.actual_qty,f.stock_before,f.stock_after,b.OnHandQty,
                             m.QuantityDelta,i.OrderedQty,o.OrderStatus
        FROM dbo.restock_feedback f JOIN dbo.InventoryMovement m ON f.movement_id=m.MovementID
        JOIN dbo.InventoryBatch b ON b.BatchID=m.BatchID
        JOIN dbo.PurchaseOrderItem i ON i.PurchaseItemID=b.PurchaseItemID
        JOIN dbo.PurchaseOrder o ON o.PurchaseOrderID=i.PurchaseOrderID
        WHERE f.outcome='received' AND i.ProductID=f.product_id""").fetchone()
    check(row and str(row[0]).lower() == forecast['run_id']
          and tuple(row[1:]) == (15, 0, 15, 15, 15, 15, '已收货'), 'Trace mismatch')
    check(dict(map(tuple, cur.execute(model.STOCK, model.FORECAST)))['W15T06'] == 15,
          'Post-receipt availability')
    feedback = json.loads(scalar("""SELECT (SELECT * FROM dbo.restock_feedback
                        ORDER BY attempt_id FOR JSON PATH, INCLUDE_NULL_VALUES)"""))
    return dict(baseline=baseline, forecast=forecast, feedback=feedback,
                receipt=dict(ordered=row[6], movement=row[5], on_hand=row[4], status=row[7]))


try:
    report = replay()
    target = ROOT / 'output/week17' / report['forecast']['run_id']
    target.mkdir(parents=True)
    (target / 'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2),
                                        encoding='utf8')
    print('WEEK17_PASS', target.name)
finally:
    db.close()
