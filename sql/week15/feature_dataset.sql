-- SQL Server 2022. Run after history.sql in a dedicated Week 15 sample.
-- Read the view in this order: SELECT * FROM dbo.vw_Week15Dataset ORDER BY sales_date,product_id;
CREATE OR ALTER VIEW dbo.vw_Week15Dataset AS
WITH Digits(n) AS (
    SELECT n FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) v(n)
), Dates AS (
    -- Exactly 90 whole days, independent of execution time, language and DATEFIRST.
    SELECT 10*t.n+u.n+1 AS day_index,
           DATEADD(day,10*t.n+u.n,CONVERT(date,'20260913',112)) AS sales_date
    FROM Digits t CROSS JOIN Digits u WHERE t.n<9
), Calendar AS (
    SELECT d.*, 1+DATEDIFF(day,'19000101',sales_date)%7 AS iso_weekday,
           CASE WHEN sales_date BETWEEN '20260925' AND '20260927' THEN N'中秋节'
                WHEN sales_date BETWEEN '20261001' AND '20261007' THEN N'国庆节'
                ELSE N'无' END AS holiday,
           CASE WHEN sales_date IN ('20260920','20261010') THEN 1 ELSE 0 END AS is_makeup_workday
    FROM Dates d
), Products AS (
    SELECT ProductID,ProductName FROM dbo.Product WHERE CategoryID='W15TEA'
), Sales AS (
    -- Each line contributes once, even when it shipped from several lots.
    SELECT i.ProductID,CAST(o.CompletedAt AS date) AS sales_date,
           SUM(CONVERT(bigint,i.Quantity)) AS sales_qty
    FROM dbo.SalesOrder o JOIN dbo.SalesOrderItem i ON i.SalesOrderID=o.SalesOrderID
    JOIN Products p ON p.ProductID=i.ProductID
    WHERE o.OrderStatus=N'已完成' AND o.CompletedAt>='20260913' AND o.CompletedAt<'20261212'
    GROUP BY i.ProductID,CAST(o.CompletedAt AS date)
), Movements AS (
    -- A movement first contributes to the next opening. Carry pre-window stock
    -- into day one, including the first delivery on the night of September 12.
    SELECT i.ProductID,m.QuantityDelta,
           CASE WHEN m.OccurredAt<'20260913' THEN CONVERT(date,'20260913',112)
                ELSE DATEADD(day,1,CAST(m.OccurredAt AS date)) END AS effective_date
    FROM dbo.InventoryMovement m JOIN dbo.InventoryBatch b ON b.BatchID=m.BatchID
    JOIN dbo.PurchaseOrderItem i ON i.PurchaseItemID=b.PurchaseItemID
    JOIN Products p ON p.ProductID=i.ProductID
    WHERE m.OccurredAt<'20261212'
), StockChanges AS (
    SELECT ProductID,effective_date,SUM(CONVERT(bigint,QuantityDelta)) AS delta
    FROM Movements GROUP BY ProductID,effective_date
)
SELECT c.sales_date,p.ProductID AS product_id,p.ProductName AS product_name,
       c.day_index,c.iso_weekday,
       CASE WHEN c.holiday<>N'无' THEN N'节假日'
            WHEN c.iso_weekday IN (6,7) AND c.is_makeup_workday=0 THEN N'周末'
            ELSE N'工作日' END AS day_type,
       c.holiday,c.is_makeup_workday,
       SUM(COALESCE(b.delta,0)) OVER (
           PARTITION BY p.ProductID ORDER BY c.sales_date ROWS UNBOUNDED PRECEDING
       ) AS opening_stock,
       COALESCE(s.sales_qty,0) AS sales_qty,
       CASE WHEN c.day_index<=72 THEN 'train' ELSE 'test' END AS split
FROM Calendar c CROSS JOIN Products p
LEFT JOIN StockChanges b ON b.ProductID=p.ProductID AND b.effective_date=c.sales_date
LEFT JOIN Sales s ON s.ProductID=p.ProductID AND s.sales_date=c.sales_date;
