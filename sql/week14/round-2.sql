-- Q01
-- Model: 从商品表筛选在售且现价介于 2.00 元至 5.00 元的商品，包含两个端点。每种商品一行。
SELECT p.ProductID, p.ProductName, p.CurrentPrice
FROM dbo.Product AS p
WHERE p.SaleStatus = N'在售'
  AND p.CurrentPrice BETWEEN 2.00 AND 5.00
ORDER BY p.CurrentPrice ASC, p.ProductID ASC;

-- Q02
-- Model: 通过类别编号连接商品表与类别表，筛选直接类别名称为“饮品”的商品。每种商品一行。
SELECT p.ProductID, p.ProductName, c.CategoryName
FROM dbo.Product AS p
JOIN dbo.ProductCategory AS c ON c.CategoryID = p.CategoryID
WHERE c.CategoryName = N'饮品'
ORDER BY p.ProductID ASC;

-- Q03
-- Model: 以完整商品列表为基准，经采购明细关联库存批次，汇总所有批次的账面现存量。每种商品一行，无库存批次的商品显示 0。
SELECT p.ProductID, COALESCE(SUM(CAST(b.OnHandQty AS bigint)), 0) AS OnHandQty
FROM dbo.Product AS p
LEFT JOIN dbo.PurchaseOrderItem AS i ON i.ProductID = p.ProductID
LEFT JOIN dbo.InventoryBatch AS b ON b.PurchaseItemID = i.PurchaseItemID
GROUP BY p.ProductID
ORDER BY p.ProductID ASC;

-- Q04
-- Model: 使用样例已装载的现存量、锁定状态和批次状态。先按批次汇总有效锁定量，再从合格且到期日晚于 2026 年 9 月 18 日的批次现存量中扣除锁定量，经采购明细按商品汇总。到期当天不可售。每种商品一行，无符合条件批次的商品显示 0。
WITH ReservedByBatch AS (
    SELECT r.BatchID, SUM(CAST(r.ReservedQty AS bigint)) AS ReservedQty
    FROM dbo.InventoryReservation AS r
    WHERE r.ReservationStatus = N'有效'
    GROUP BY r.BatchID
), AvailableByProduct AS (
    SELECT i.ProductID,
           SUM(CAST(b.OnHandQty AS bigint) - COALESCE(r.ReservedQty, 0)) AS AvailableQty
    FROM dbo.InventoryBatch AS b
    JOIN dbo.PurchaseOrderItem AS i ON i.PurchaseItemID = b.PurchaseItemID
    LEFT JOIN ReservedByBatch AS r ON r.BatchID = b.BatchID
    WHERE b.BatchStatus = N'合格'
      AND b.ExpiryDate > CONVERT(date, '20260918', 112)
    GROUP BY i.ProductID
)
SELECT p.ProductID, COALESCE(a.AvailableQty, 0) AS AvailableQty
FROM dbo.Product AS p
LEFT JOIN AvailableByProduct AS a ON a.ProductID = p.ProductID
ORDER BY p.ProductID ASC;

-- Q05
-- Model: 将销售明细关联到已完成销售订单，按商品汇总件数及件数乘以历史成交单价所得的销售额。以完整商品列表为基准，每种商品一行，零销量商品的件数和销售额均显示为 0。
WITH SoldByProduct AS (
    SELECT i.ProductID,
           SUM(CAST(i.Quantity AS bigint)) AS SoldQty,
           SUM(i.Quantity * i.DealUnitPrice) AS SalesAmount
    FROM dbo.SalesOrderItem AS i
    JOIN dbo.SalesOrder AS o ON o.SalesOrderID = i.SalesOrderID
    WHERE o.OrderStatus = N'已完成'
    GROUP BY i.ProductID
)
SELECT p.ProductID, COALESCE(s.SoldQty, 0) AS SoldQty,
       CAST(COALESCE(s.SalesAmount, 0) AS decimal(38, 2)) AS SalesAmount
FROM dbo.Product AS p
LEFT JOIN SoldByProduct AS s ON s.ProductID = p.ProductID
ORDER BY p.ProductID ASC;

-- Q06
-- Model: 从销售订单表按完成时间筛选已完成订单，包含 2026 年 9 月 16 日零时，截至 9 月 18 日零时之前。每张订单一行，金额取整单应付金额。
SELECT o.SalesOrderID, o.CompletedAt, o.TotalAmount
FROM dbo.SalesOrder AS o
WHERE o.OrderStatus = N'已完成'
  AND o.CompletedAt >= '2026-09-16T00:00:00'
  AND o.CompletedAt < '2026-09-18T00:00:00'
ORDER BY o.CompletedAt ASC, o.SalesOrderID ASC;

-- Q07
-- Model: 直接对销售订单表中已完成订单的整单应付金额取平均，分母为已完成订单数。结果为一行一列，保留两位小数。
SELECT CAST(AVG(o.TotalAmount) AS decimal(38, 2)) AS AverageOrderAmount
FROM dbo.SalesOrder AS o
WHERE o.OrderStatus = N'已完成';

-- Q08
-- Model: 以顾客表为基准，检查每位顾客在销售订单表中是否存在已完成订单。没有这类订单的顾客各返回一行。
SELECT c.CustomerID
FROM dbo.Customer AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.SalesOrder AS o
    WHERE o.CustomerID = c.CustomerID
      AND o.OrderStatus = N'已完成'
)
ORDER BY c.CustomerID ASC;

-- Q09
-- Model: 先把采购明细的订购件数乘以采购成交单价，按采购单汇总成本，再对已收货采购单按供应商计数并汇总成本。每家供应商一行，未收过货的供应商显示两个 0。
WITH CostByOrder AS (
    SELECT i.PurchaseOrderID, SUM(i.OrderedQty * i.UnitCost) AS OrderCost
    FROM dbo.PurchaseOrderItem AS i
    GROUP BY i.PurchaseOrderID
), ReceivedBySupplier AS (
    SELECT o.SupplierID, COUNT_BIG(*) AS ReceivedOrderCount,
           SUM(COALESCE(c.OrderCost, 0)) AS TotalCost
    FROM dbo.PurchaseOrder AS o
    LEFT JOIN CostByOrder AS c ON c.PurchaseOrderID = o.PurchaseOrderID
    WHERE o.OrderStatus = N'已收货'
    GROUP BY o.SupplierID
)
SELECT s.SupplierID, COALESCE(r.ReceivedOrderCount, 0) AS ReceivedOrderCount,
       CAST(COALESCE(r.TotalCost, 0) AS decimal(38, 2)) AS TotalCost
FROM dbo.Supplier AS s
LEFT JOIN ReceivedBySupplier AS r ON r.SupplierID = s.SupplierID
ORDER BY s.SupplierID ASC;

-- Q10
-- Model: 关联销售订单和销售明细，按商品汇总已完成销量，再用商品表补齐零销量商品。平均销量以全部商品数为分母，使用小数计算，每种严格超过平均值的商品返回一行。
WITH SoldByProduct AS (
    SELECT i.ProductID, SUM(CAST(i.Quantity AS bigint)) AS SoldQty
    FROM dbo.SalesOrderItem AS i
    JOIN dbo.SalesOrder AS o ON o.SalesOrderID = i.SalesOrderID
    WHERE o.OrderStatus = N'已完成'
    GROUP BY i.ProductID
), AllProductSales AS (
    SELECT p.ProductID, COALESCE(s.SoldQty, 0) AS SoldQty
    FROM dbo.Product AS p
    LEFT JOIN SoldByProduct AS s ON s.ProductID = p.ProductID
)
SELECT a.ProductID, a.SoldQty
FROM AllProductSales AS a
WHERE a.SoldQty > (
    SELECT AVG(CAST(s.SoldQty AS decimal(38, 6)))
    FROM AllProductSales AS s
)
ORDER BY a.SoldQty DESC, a.ProductID ASC;

-- Q11
-- Model: 将待出库销售订单关联到成功支付记录，返回支付金额和支付确认时间。每张订单最多有一条成功支付记录，因此每张符合条件的订单一行。
SELECT o.SalesOrderID, p.Amount, p.ResultAt
FROM dbo.SalesOrder AS o
JOIN dbo.PaymentRecord AS p ON p.SalesOrderID = o.SalesOrderID
WHERE o.OrderStatus = N'待出库'
  AND p.PaymentStatus = N'成功'
ORDER BY o.SalesOrderID ASC;

-- Q12
-- Model: 将销售明细关联到已完成销售订单，按商品汇总正销量，每种商品一行。按销量降序及商品编号升序取前三种。
SELECT TOP (3) i.ProductID, SUM(CAST(i.Quantity AS bigint)) AS SoldQty
FROM dbo.SalesOrderItem AS i
JOIN dbo.SalesOrder AS o ON o.SalesOrderID = i.SalesOrderID
WHERE o.OrderStatus = N'已完成'
GROUP BY i.ProductID
HAVING SUM(CAST(i.Quantity AS bigint)) > 0
ORDER BY SoldQty DESC, i.ProductID ASC;

-- Q13
-- Model: 从销售订单表按完成时间取日期，每个有完成销售的日期汇总为一行，统计订单数并加总整单应付金额。再按日期累计日销售额，包含当日。
WITH DailySales AS (
    SELECT CAST(o.CompletedAt AS date) AS SalesDate,
           COUNT_BIG(*) AS OrderCount,
           SUM(o.TotalAmount) AS DailySalesAmount
    FROM dbo.SalesOrder AS o
    WHERE o.OrderStatus = N'已完成'
      AND o.CompletedAt IS NOT NULL
    GROUP BY CAST(o.CompletedAt AS date)
)
SELECT d.SalesDate, d.OrderCount,
       CAST(d.DailySalesAmount AS decimal(38, 2)) AS DailySalesAmount,
       CAST(SUM(d.DailySalesAmount) OVER (
           ORDER BY d.SalesDate ASC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS decimal(38, 2)) AS CumulativeSalesAmount
FROM DailySales AS d
ORDER BY d.SalesDate ASC;

-- Q14
-- Model: 从商品表筛选至少有一条采购明细，且所有采购明细均无对应库存批次的商品。用存在性判断保持每种商品一行。
SELECT p.ProductID
FROM dbo.Product AS p
WHERE EXISTS (
    SELECT 1
    FROM dbo.PurchaseOrderItem AS i
    WHERE i.ProductID = p.ProductID
)
AND NOT EXISTS (
    SELECT 1
    FROM dbo.PurchaseOrderItem AS i
    JOIN dbo.InventoryBatch AS b ON b.PurchaseItemID = i.PurchaseItemID
    WHERE i.ProductID = p.ProductID
)
ORDER BY p.ProductID ASC;
