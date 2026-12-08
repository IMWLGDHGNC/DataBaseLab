-- Q01
-- Model: 从 Product 筛选在售商品，售价区间包含 2.00 元和 5.00 元，按现价和商品编号依次升序排列。
SELECT ProductID, ProductName, CurrentPrice
FROM dbo.Product
WHERE SaleStatus = N'在售'
  AND CurrentPrice BETWEEN 2.00 AND 5.00
ORDER BY CurrentPrice ASC, ProductID ASC;

-- Q02
-- Model: 按 CategoryID 连接 Product 和 ProductCategory，将饮品解释为商品的直接类别，按商品编号升序排列。
SELECT p.ProductID, p.ProductName, c.CategoryName
FROM dbo.Product AS p
JOIN dbo.ProductCategory AS c ON c.CategoryID = p.CategoryID
WHERE c.CategoryName = N'饮品'
ORDER BY p.ProductID ASC;

-- Q03
-- Model: 从 Product 经 PurchaseOrderItem 左连接 InventoryBatch，汇总各商品所有批次的账面现存量，无批次的商品显示为 0。
SELECT p.ProductID, COALESCE(SUM(CAST(b.OnHandQty AS bigint)), 0) AS OnHandQty
FROM dbo.Product AS p
LEFT JOIN dbo.PurchaseOrderItem AS pi ON pi.ProductID = p.ProductID
LEFT JOIN dbo.InventoryBatch AS b ON b.PurchaseItemID = pi.PurchaseItemID
GROUP BY p.ProductID
ORDER BY p.ProductID ASC;

-- Q04
-- Model: 以 9 月 18 日末为入库截止时点，选取 InventoryBatch 中已入库、合格且当天未到期的批次。按批次汇总 InventoryReservation 中的有效锁定量，从当前账面现存量扣除，再经 PurchaseOrderItem 按商品汇总并左连接 Product 补零。
WITH ReservedByBatch AS (
    SELECT BatchID, SUM(CAST(ReservedQty AS bigint)) AS ReservedQty
    FROM dbo.InventoryReservation
    WHERE ReservationStatus = N'有效'
    GROUP BY BatchID
), AvailableByProduct AS (
    SELECT pi.ProductID,
           SUM(CAST(b.OnHandQty AS bigint) - COALESCE(r.ReservedQty, 0)) AS AvailableQty
    FROM dbo.InventoryBatch AS b
    JOIN dbo.PurchaseOrderItem AS pi ON pi.PurchaseItemID = b.PurchaseItemID
    LEFT JOIN ReservedByBatch AS r ON r.BatchID = b.BatchID
    WHERE b.BatchStatus = N'合格'
      AND b.ReceivedAt < '20260919'
      AND b.ExpiryDate > '20260918'
    GROUP BY pi.ProductID
)
SELECT p.ProductID, COALESCE(a.AvailableQty, 0) AS AvailableQty
FROM dbo.Product AS p
LEFT JOIN AvailableByProduct AS a ON a.ProductID = p.ProductID
ORDER BY p.ProductID ASC;

-- Q05
-- Model: 连接 SalesOrderItem 和 SalesOrder，仅汇总已完成订单的明细。销售额按购买件数乘历史成交单价计算，从 Product 左连接汇总结果为零销量商品补零。
WITH CompletedSales AS (
    SELECT i.ProductID, SUM(CAST(i.Quantity AS bigint)) AS SoldQty,
           SUM(i.Quantity * i.DealUnitPrice) AS SalesAmount
    FROM dbo.SalesOrderItem AS i
    JOIN dbo.SalesOrder AS o ON o.SalesOrderID = i.SalesOrderID
    WHERE o.OrderStatus = N'已完成'
    GROUP BY i.ProductID
)
SELECT p.ProductID, COALESCE(s.SoldQty, 0) AS SoldQty,
       COALESCE(s.SalesAmount, 0.00) AS SalesAmount
FROM dbo.Product AS p
LEFT JOIN CompletedSales AS s ON s.ProductID = p.ProductID
ORDER BY p.ProductID ASC;

-- Q06
-- Model: 从 SalesOrder 筛选已完成且完成时间落在 9 月 16 日零时至 9 月 18 日零时之前的订单，按完成时间和订单编号依次升序排列。
SELECT SalesOrderID, CompletedAt, TotalAmount
FROM dbo.SalesOrder
WHERE OrderStatus = N'已完成'
  AND CompletedAt >= '20260916'
  AND CompletedAt < '20260918'
ORDER BY CompletedAt ASC, SalesOrderID ASC;

-- Q07
-- Model: 对 SalesOrder 中已完成订单的整单应付金额求平均，最终转换为两位小数。
SELECT CAST(AVG(CAST(TotalAmount AS decimal(28, 12))) AS decimal(10, 2)) AS AverageOrderAmount
FROM dbo.SalesOrder
WHERE OrderStatus = N'已完成';

-- Q08
-- Model: 从 Customer 中保留在 SalesOrder 里找不到任何已完成订单的顾客，按顾客编号升序排列。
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
-- Model: 先按采购单汇总 PurchaseOrderItem 的订购件数乘采购单价，再从 Supplier 左连接已收货的 PurchaseOrder 及其成本。每张已收货采购单计一次，无收货记录的供应商两项均显示为 0。
WITH CostByOrder AS (
    SELECT PurchaseOrderID, SUM(OrderedQty * UnitCost) AS OrderCost
    FROM dbo.PurchaseOrderItem
    GROUP BY PurchaseOrderID
)
SELECT s.SupplierID, COUNT_BIG(o.PurchaseOrderID) AS ReceivedOrderCount,
       COALESCE(SUM(c.OrderCost), 0.00) AS TotalCost
FROM dbo.Supplier AS s
LEFT JOIN dbo.PurchaseOrder AS o
    ON o.SupplierID = s.SupplierID AND o.OrderStatus = N'已收货'
LEFT JOIN CostByOrder AS c ON c.PurchaseOrderID = o.PurchaseOrderID
GROUP BY s.SupplierID
ORDER BY s.SupplierID ASC;

-- Q10
-- Model: 用 SalesOrder 和 SalesOrderItem 汇总已完成销量，从 Product 补入零销量商品。比较单品销量乘商品总数是否严格大于总销量，以精确判断销量是否超过平均值。
WITH CompletedSales AS (
    SELECT i.ProductID, SUM(CAST(i.Quantity AS bigint)) AS SoldQty
    FROM dbo.SalesOrderItem AS i
    JOIN dbo.SalesOrder AS o ON o.SalesOrderID = i.SalesOrderID
    WHERE o.OrderStatus = N'已完成'
    GROUP BY i.ProductID
), ProductSales AS (
    SELECT p.ProductID, COALESCE(s.SoldQty, 0) AS SoldQty
    FROM dbo.Product AS p
    LEFT JOIN CompletedSales AS s ON s.ProductID = p.ProductID
), SalesTotals AS (
    SELECT SUM(CAST(SoldQty AS decimal(38, 0))) AS TotalSoldQty,
           COUNT_BIG(*) AS ProductCount
    FROM ProductSales
)
SELECT p.ProductID, p.SoldQty
FROM ProductSales AS p
CROSS JOIN SalesTotals AS t
WHERE CAST(p.SoldQty AS decimal(19, 0)) * t.ProductCount > t.TotalSoldQty
ORDER BY p.SoldQty DESC, p.ProductID ASC;

-- Q11
-- Model: 按订单编号连接 SalesOrder 和 PaymentRecord，同时要求订单待出库且支付成功，按订单编号升序排列。
SELECT o.SalesOrderID, p.Amount, p.ResultAt
FROM dbo.SalesOrder AS o
JOIN dbo.PaymentRecord AS p ON p.SalesOrderID = o.SalesOrderID
WHERE o.OrderStatus = N'待出库'
  AND p.PaymentStatus = N'成功'
ORDER BY o.SalesOrderID ASC;

-- Q12
-- Model: 连接 SalesOrderItem 和 SalesOrder，按商品汇总已完成订单的购买件数，保留销量为正的商品，按销量降序和商品编号升序取前三个。
SELECT TOP (3) i.ProductID, SUM(CAST(i.Quantity AS bigint)) AS SoldQty
FROM dbo.SalesOrderItem AS i
JOIN dbo.SalesOrder AS o ON o.SalesOrderID = i.SalesOrderID
WHERE o.OrderStatus = N'已完成'
GROUP BY i.ProductID
HAVING SUM(CAST(i.Quantity AS bigint)) > 0
ORDER BY SoldQty DESC, i.ProductID ASC;

-- Q13
-- Model: 将 SalesOrder 中已完成且有完成时间的订单按完成日期汇总，日销售额取整单应付金额之和，再按日期累计至当日。
WITH DailySales AS (
    SELECT CAST(CompletedAt AS date) AS SalesDate, COUNT_BIG(*) AS OrderCount,
           SUM(TotalAmount) AS DailySalesAmount
    FROM dbo.SalesOrder
    WHERE OrderStatus = N'已完成'
      AND CompletedAt IS NOT NULL
    GROUP BY CAST(CompletedAt AS date)
)
SELECT SalesDate, OrderCount, DailySalesAmount,
       SUM(DailySalesAmount) OVER (ORDER BY SalesDate ROWS UNBOUNDED PRECEDING) AS CumulativeSalesAmount
FROM DailySales
ORDER BY SalesDate ASC;

-- Q14
-- Model: 从 Product 中筛选至少有一条 PurchaseOrderItem 的商品，并要求该商品的所有采购明细均未关联任何 InventoryBatch。
SELECT p.ProductID
FROM dbo.Product AS p
WHERE EXISTS (
    SELECT 1
    FROM dbo.PurchaseOrderItem AS pi
    WHERE pi.ProductID = p.ProductID
)
AND NOT EXISTS (
    SELECT 1
    FROM dbo.PurchaseOrderItem AS pi
    JOIN dbo.InventoryBatch AS b ON b.PurchaseItemID = pi.PurchaseItemID
    WHERE pi.ProductID = p.ProductID
)
ORDER BY p.ProductID ASC;
