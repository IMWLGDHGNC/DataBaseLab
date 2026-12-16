SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF OBJECT_ID('dbo.prediction_run', 'U') IS NULL
CREATE TABLE dbo.prediction_run (
    run_id uniqueidentifier PRIMARY KEY,
    started_at datetime2 NOT NULL DEFAULT SYSUTCDATETIME(),
    finished_at datetime2 NULL,
    forecast_date date NOT NULL,
    model_name varchar(80) NOT NULL,
    status varchar(10) NOT NULL CHECK (status IN ('running','succeeded','failed')),
    history_start date NULL,
    history_end date NULL,
    row_count int NULL,
    data_sha256 char(64) NULL,
    error_message nvarchar(400) NULL,
    CHECK (status <> 'succeeded' OR
           (finished_at IS NOT NULL AND history_start IS NOT NULL AND history_end IS NOT NULL
            AND history_start <= history_end AND history_end < forecast_date
            AND row_count IS NOT NULL AND row_count > 0 AND data_sha256 IS NOT NULL)),
    CHECK (status <> 'failed' OR (finished_at IS NOT NULL AND error_message IS NOT NULL))
);
IF OBJECT_ID('dbo.prediction_result', 'U') IS NULL
CREATE TABLE dbo.prediction_result (
    run_id uniqueidentifier NOT NULL REFERENCES dbo.prediction_run(run_id),
    product_id varchar(12) NOT NULL REFERENCES dbo.Product(ProductID),
    raw_prediction decimal(19,6) NOT NULL,
    predicted_qty decimal(19,6) NOT NULL,
    rounded_qty bigint NOT NULL,
    available_stock bigint NOT NULL CHECK (available_stock >= 0),
    safety_stock int NOT NULL CHECK (safety_stock >= 0),
    suggested_qty bigint NOT NULL,
    PRIMARY KEY (run_id, product_id),
    CHECK (predicted_qty = CASE WHEN raw_prediction < 0 THEN 0 ELSE raw_prediction END),
    CHECK (rounded_qty = CEILING(predicted_qty)),
    CHECK (suggested_qty = CASE WHEN rounded_qty + safety_stock > available_stock
                            THEN rounded_qty + safety_stock - available_stock ELSE 0 END)
);
COMMIT;
