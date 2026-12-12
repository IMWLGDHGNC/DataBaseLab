-- Materialize the exact ordered export once and reconcile it to inventory movements.
SET NOCOUNT ON;
SELECT * INTO #Daily FROM dbo.vw_Week15Dataset;
IF (SELECT COUNT(*) FROM #Daily)<>540 OR
   EXISTS (SELECT 1 FROM #Daily GROUP BY product_id,sales_date HAVING COUNT(*)<>1) OR
   EXISTS (SELECT 1 FROM #Daily GROUP BY product_id
           HAVING COUNT(*)<>90 OR MIN(sales_date)<>'20260913' OR MAX(sales_date)<>'20261211')
    THROW 51815, 'Missing or duplicate product dates.', 1;
IF EXISTS (SELECT 1 FROM #Daily WHERE sales_qty<0 OR sales_qty>opening_stock
           OR split<>CASE WHEN sales_date<'20261124' THEN 'train' ELSE 'test' END)
   OR NOT EXISTS (SELECT 1 FROM #Daily WHERE sales_qty=0)
    THROW 51815, 'Unexpected quantity, zero fill or time split.', 1;

SELECT b.BatchID,b.OnHandQty,i.ProductID
INTO #Lots
FROM dbo.InventoryBatch b JOIN dbo.PurchaseOrderItem i ON i.PurchaseItemID=b.PurchaseItemID
JOIN dbo.Product p ON p.ProductID=i.ProductID WHERE p.CategoryID='W15TEA';

IF EXISTS (
    SELECT l.BatchID FROM #Lots l LEFT JOIN dbo.InventoryMovement m ON m.BatchID=l.BatchID
    GROUP BY l.BatchID,l.OnHandQty HAVING l.OnHandQty<>SUM(m.QuantityDelta) OR COUNT(m.MovementID)=0
)
    THROW 51815, 'Batch balance mismatch.', 1;

-- Cross-check the label without reading SalesOrder or SalesOrderItem.
SELECT l.ProductID,CAST(m.OccurredAt AS date) AS shipped_date,-SUM(m.QuantityDelta) AS cups
INTO #Shipped
FROM dbo.InventoryMovement m JOIN #Lots l ON m.BatchID=l.BatchID
WHERE m.MovementType=N'销售出库' AND m.OccurredAt>='20260913' AND m.OccurredAt<'20261212'
GROUP BY l.ProductID,CAST(m.OccurredAt AS date);
IF EXISTS (
    SELECT 1 FROM #Daily d FULL JOIN #Shipped s
        ON d.product_id=s.ProductID AND d.sales_date=s.shipped_date
    WHERE d.product_id IS NULL OR d.sales_qty<>COALESCE(s.cups,0)
)
    THROW 51815, 'Daily sales differ from shipped cups.', 1;

-- A single nvarchar(max) result prevents JSON chunking in SqlClient.
SELECT (
    SELECT CONVERT(varchar(32),SERVERPROPERTY('ProductVersion')) AS sql_server,
           (SELECT COUNT(*) FROM dbo.SalesOrder WHERE SalesOrderID LIKE 'W15O%') AS orders,
           (SELECT COUNT(*) FROM dbo.SalesOrderItem WHERE SalesItemID LIKE 'W15I%') AS items,
           (SELECT COUNT(*) FROM dbo.InventoryReservation WHERE ReservationID LIKE 'W15R%') AS allocations,
           (SELECT COUNT(*) FROM #Lots) AS batches,
           (SELECT SUM(cups) FROM #Shipped) AS shipped_cups,
           (SELECT SUM(OnHandQty) FROM #Lots) AS closing_stock,
           (SELECT SUM(r.ReservedQty) FROM dbo.InventoryReservation r JOIN #Lots l ON l.BatchID=r.BatchID
            WHERE r.ReservationStatus=N'有效') AS reserved_cups,
           (SELECT OrderStatus AS status,COUNT(*) AS orders FROM dbo.SalesOrder
            WHERE SalesOrderID LIKE 'W15O%' GROUP BY OrderStatus ORDER BY OrderStatus FOR JSON PATH) AS statuses,
           (SELECT * FROM #Daily ORDER BY sales_date,product_id FOR JSON PATH) AS dataset
    FOR JSON PATH,WITHOUT_ARRAY_WRAPPER
) AS report;
