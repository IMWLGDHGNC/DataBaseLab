-- Install after week16/setup.sql in the dedicated Week 15 replay database.
IF OBJECT_ID('dbo.restock_feedback','U') IS NULL
CREATE TABLE dbo.restock_feedback (
    attempt_id bigint IDENTITY PRIMARY KEY,
    executed_at datetime2 NOT NULL DEFAULT SYSUTCDATETIME(),
    forecast_date date,
    product_id varchar(12),
    run_id uniqueidentifier,
    predicted_qty decimal(19,6),
    suggested_qty bigint,
    actual_qty int NOT NULL,
    stock_before bigint,
    stock_after bigint,
    movement_id varchar(12) REFERENCES dbo.InventoryMovement(MovementID),
    outcome varchar(10) NOT NULL CHECK (outcome IN ('received','skipped','failed')),
    reason nvarchar(200) NOT NULL,
    FOREIGN KEY(run_id,product_id) REFERENCES dbo.prediction_result(run_id,product_id),
    CHECK ((outcome='received' AND actual_qty>0 AND movement_id IS NOT NULL)
        OR (outcome<>'received' AND actual_qty=0 AND movement_id IS NULL))
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.restock_feedback')
               AND name='UX_RestockDay')
    CREATE UNIQUE INDEX UX_RestockDay ON dbo.restock_feedback(forecast_date,product_id)
        WHERE outcome='received';
GO
CREATE OR ALTER PROCEDURE dbo.sp_RestockForecast
    @product varchar(32), @forecast date
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>0 THROW 51900,'Use a standalone connection for feedback.',1;
    DECLARE @run uniqueidentifier, @prediction decimal(19,6), @suggested bigint,
        @before bigint, @snapshot bigint, @actual int=0, @cost decimal(10,2),
        @now datetime2(0)=SYSDATETIME(), @today date, @expiry date,
        @id varchar(10), @po varchar(12), @item varchar(12), @batch varchar(12),
        @movement varchar(12), @reason nvarchar(200);
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.sp_BusinessLock;
        IF DATALENGTH(@product)>12 OR NOT EXISTS (SELECT 1 FROM dbo.Product WITH(HOLDLOCK)
                       WHERE ProductID=@product AND CategoryID='W15TEA')
            THROW 51901,'Unknown replay product.',1;
        -- The next day is relative to the frozen dataset, never to the host clock.
        DECLARE @end date=(SELECT MAX(sales_date) FROM dbo.vw_Week15Dataset);
        IF @forecast IS NULL OR @end IS NULL OR @forecast<>DATEADD(day,1,@end)
            THROW 51902,'Date outside replay window.',1;
        EXEC dbo.sp_LockStockProduct @product;
        SELECT TOP (1) @run=r.run_id, @prediction=x.predicted_qty,
               @suggested=x.suggested_qty, @snapshot=x.available_stock
        FROM dbo.prediction_run r WITH(HOLDLOCK)
        JOIN dbo.prediction_result x WITH(HOLDLOCK) ON x.run_id=r.run_id AND x.product_id=@product
        WHERE r.status='succeeded' AND r.forecast_date=@forecast
          AND r.finished_at>=r.started_at AND r.history_end=@end
          AND r.history_start=DATEADD(day,-89,@end) AND r.row_count=540
          AND LEN(r.data_sha256)=64 AND r.data_sha256 NOT LIKE '%[^0-9A-Fa-f]%'
          AND (SELECT COUNT(*) FROM dbo.prediction_result WITH(HOLDLOCK) WHERE run_id=r.run_id)=6
          AND (SELECT COUNT(*) FROM dbo.prediction_result y WITH(HOLDLOCK)
               JOIN dbo.Product p WITH(HOLDLOCK) ON p.ProductID=y.product_id
               WHERE y.run_id=r.run_id AND p.CategoryID='W15TEA')=6
          AND (SELECT COUNT(*) FROM dbo.Product WITH(HOLDLOCK) WHERE CategoryID='W15TEA')=6
        ORDER BY r.finished_at DESC,r.run_id DESC;
        IF @run IS NULL THROW 51903,'No complete successful forecast.',1;
        IF EXISTS (SELECT 1 FROM dbo.restock_feedback WITH(UPDLOCK,HOLDLOCK)
                   WHERE forecast_date=@forecast AND product_id=@product AND outcome='received')
            THROW 51904,'Already received for this forecast day.',1;

        SELECT @before=COALESCE(SUM(CONVERT(bigint,b.OnHandQty)-COALESCE(a.qty,0)),0)
        FROM dbo.PurchaseOrderItem i WITH(HOLDLOCK)
        JOIN dbo.InventoryBatch b WITH(UPDLOCK,HOLDLOCK) ON b.PurchaseItemID=i.PurchaseItemID
        OUTER APPLY (SELECT SUM(CONVERT(bigint,ReservedQty)) qty
                     FROM dbo.InventoryReservation WITH(HOLDLOCK)
                     WHERE BatchID=b.BatchID AND ReservationStatus=N'有效') a
        WHERE i.ProductID=@product AND b.BatchStatus=N'合格' AND b.ExpiryDate>@forecast;
        IF @snapshot<>@before THROW 51905,'Available stock changed. Rerun prediction.',1;
        IF @suggested<0 OR @suggested>2147483647 THROW 51906,'Invalid receipt quantity.',1;
        SET @actual=CONVERT(int,@suggested);
        IF @actual>0
        BEGIN
            -- Simulated supplier, buyer, approver and receiver from the Week 15 fixture.
            SELECT @cost=CurrentPrice*0.5 FROM dbo.Product WHERE ProductID=@product;
            SET @id=LEFT(CONVERT(varchar(8),@forecast,112),8)+RIGHT(@product,2);
            SELECT @po='RO'+@id,@item='RI'+@id,@batch='RB'+@id,@movement='RM'+@id,
                   @today=CONVERT(date,@now),@expiry=DATEADD(day,60,@now);
            INSERT dbo.PurchaseOrder(PurchaseOrderID,SupplierID,CreatedBy,CreatedAt,
                                     ApprovedBy,ApprovedAt,OrderStatus)
            VALUES(@po,'SUP00','P02',@now,'P01',@now,N'已批准');
            INSERT dbo.PurchaseOrderItem(PurchaseItemID,PurchaseOrderID,ProductID,OrderedQty,UnitCost)
            VALUES(@item,@po,@product,@actual,@cost);
            EXEC dbo.sp_ReceivePurchase @item,@batch,@batch,@today,@expiry,@movement,
                 'P00',N'模拟预测补货',@actual;
            IF NOT EXISTS (SELECT 1 FROM dbo.InventoryMovement m JOIN dbo.InventoryBatch b
                           ON b.BatchID=m.BatchID WHERE m.MovementID=@movement AND b.BatchID=@batch
                           AND b.OnHandQty=@actual AND m.QuantityDelta=@actual)
                THROW 51907,'Receipt reconciliation failed.',1;
        END;
        INSERT dbo.restock_feedback(forecast_date,product_id,run_id,predicted_qty,suggested_qty,
            actual_qty,stock_before,stock_after,movement_id,outcome,reason)
        VALUES(@forecast,@product,@run,@prediction,@suggested,@actual,@before,@before+@actual,
            @movement,CASE WHEN @actual=0 THEN 'skipped' ELSE 'received' END,
            CASE WHEN @actual=0 THEN N'库存充足' ELSE N'按建议全量入库' END);
        COMMIT;
    END TRY
    BEGIN CATCH
        SET @reason=CONCAT(ERROR_NUMBER(),N' ',ERROR_MESSAGE());
        IF XACT_STATE()<>0 ROLLBACK;
        INSERT dbo.restock_feedback(forecast_date,product_id,run_id,predicted_qty,suggested_qty,
            actual_qty,stock_before,stock_after,outcome,reason)
        VALUES(@forecast,LEFT(@product,12),@run,@prediction,@suggested,0,@before,@before,'failed',@reason);
        THROW;
    END CATCH;
END;
