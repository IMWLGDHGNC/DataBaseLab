SELECT run_id, started_at, finished_at, forecast_date, model_name, status,
       history_start, history_end, row_count, data_sha256, error_message
FROM dbo.prediction_run ORDER BY started_at DESC, run_id;

SELECT r.run_id, r.forecast_date, p.product_id, p.raw_prediction, p.predicted_qty,
       p.rounded_qty, p.available_stock, p.safety_stock, p.suggested_qty
FROM dbo.prediction_run r JOIN dbo.prediction_result p ON p.run_id=r.run_id
WHERE r.status='succeeded' ORDER BY r.started_at DESC, r.run_id, p.product_id;

IF EXISTS (
    SELECT r.run_id FROM dbo.prediction_run r
    LEFT JOIN dbo.prediction_result p ON p.run_id=r.run_id
    GROUP BY r.run_id,r.status
    HAVING (r.status='succeeded' AND COUNT(p.product_id)<>6)
        OR (r.status<>'succeeded' AND COUNT(p.product_id)<>0)
)
    THROW 51816, 'Unexpected result count by run status.', 1;
