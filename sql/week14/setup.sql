-- Add discriminating fictional data to a fresh Week10 -> Week11 -> Week12 sample.
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() NOT LIKE 'DataBaseLab[_]Week6[_]Week10[0-9]%'
    OR OBJECT_ID(N'dbo.tr_CompletedOrderItems', N'TR') IS NULL
    OR COL_LENGTH(N'dbo.ProductCategory', N'ParentCategoryID') IS NULL
    OR (SELECT COUNT(*) FROM dbo.SalesOrder) <> 3
    OR (SELECT COUNT(*) FROM dbo.Product) <> 3
    OR DATABASE_PRINCIPAL_ID(N'week14_query_reader') IS NOT NULL
    THROW 51814, 'Use a fresh, fully installed Week 14 sample database.', 1;

BEGIN TRANSACTION;

-- Zero stock and zero sales; an unreceived purchase line and a supplier with no receipts.
INSERT dbo.Product(ProductID, CategoryID, ProductName, Brand, Specification, SaleUnit, CurrentPrice, SaleStatus)
VALUES ('W14Z0', 'CAT02', N'模拟玉米脆', N'模拟品牌', N'40g', N'袋', 5.00, N'在售');
INSERT dbo.Supplier(SupplierID, SupplierName, CooperationStatus)
VALUES ('W14SUP0', N'模拟未收货供应商', N'合作中');
INSERT dbo.PurchaseOrder(PurchaseOrderID, SupplierID, CreatedBy, CreatedAt, OrderStatus)
VALUES ('W14PO0', 'W14SUP0', 'P02', '2026-09-17T09:00:00', N'待审批');
INSERT dbo.PurchaseOrderItem(PurchaseItemID, PurchaseOrderID, ProductID, OrderedQty, UnitCost)
VALUES ('W14PI0', 'W14PO0', 'W14Z0', 6, 1.00);

INSERT dbo.SalesOrder(SalesOrderID, CustomerID, CreatedAt, OrderStatus,
    RecipientName, RecipientPhone, ShippingAddress, TotalAmount)
VALUES
    ('W14E17', 'C00', '2026-09-16T09:10:00', N'待出库', N'模拟收件人', '00000000000', N'模拟地址', 1.50),
    ('W14E18', 'C01', '2026-09-17T22:00:00', N'待出库', N'模拟收件人', '00000000000', N'模拟地址', 4.40),
    ('W14P1', 'C02', '2026-09-17T19:00:00', N'待支付', N'模拟收件人', '00000000000', N'模拟地址', 4.40),
    ('W14P2', 'C02', '2026-09-17T20:00:00', N'待支付', N'模拟收件人', '00000000000', N'模拟地址', 8.80);
INSERT dbo.SalesOrderItem(SalesItemID, SalesOrderID, ProductID, Quantity, DealUnitPrice, ListUnitPrice)
VALUES
    ('W14I17', 'W14E17', 'S00', 1, 1.50, 1.50),
    ('W14I18', 'W14E18', 'S01', 1, 4.40, 4.40),
    ('W14IP1', 'W14P1', 'S01', 1, 4.40, 4.40),
    ('W14IP2', 'W14P2', 'S01', 2, 4.40, 4.40);
INSERT dbo.PaymentRecord(PaymentID, SalesOrderID, MockTransactionNo, Amount, PaymentStatus, ResultAt)
VALUES
    ('W14PAY17', 'W14E17', 'SIM-W14-17', 1.50, N'成功', '2026-09-17T23:50:00'),
    ('W14PAY18', 'W14E18', 'SIM-W14-18', 4.40, N'成功', '2026-09-17T23:55:00'),
    ('W14FAIL', 'ST02', 'SIM-W14-FAIL', 11.00, N'失败', '2026-09-17T17:01:00');

-- Two active reservations on B00 expose a batch/lock fan-out. The two completed
-- orders occupy the last second of the requested range and the first excluded second.
INSERT dbo.InventoryReservation(ReservationID, SalesItemID, BatchID, ReservedQty, ReservationStatus, ReservedAt, EndedAt)
VALUES
    ('W14R17', 'W14I17', 'B02', 1, N'已转出库', '2026-09-16T09:10:00', '2026-09-17T23:59:59'),
    ('W14R18', 'W14I18', 'B00', 1, N'已转出库', '2026-09-17T22:00:00', '2026-09-18T00:00:00'),
    ('W14RP1', 'W14IP1', 'B00', 1, N'有效', '2026-09-17T19:00:00', NULL),
    ('W14RP2', 'W14IP2', 'B00', 2, N'有效', '2026-09-17T20:00:00', NULL);
INSERT dbo.InventoryMovement(MovementID, BatchID, MovementType, QuantityDelta, SalesItemID, Reason, OperatorID, OccurredAt)
VALUES
    ('W14M17', 'B02', N'销售出库', -1, 'W14I17', N'实验日期边界', 'P00', '2026-09-17T23:59:59'),
    ('W14M18', 'B00', N'销售出库', -1, 'W14I18', N'实验日期边界', 'P00', '2026-09-18T00:00:00');
UPDATE dbo.InventoryBatch SET OnHandQty = OnHandQty - 1 WHERE BatchID IN ('B00', 'B02');
UPDATE dbo.SalesOrder SET OrderStatus = N'已完成',
    CompletedAt = CASE SalesOrderID WHEN 'W14E17' THEN '2026-09-17T23:59:59' ELSE '2026-09-18T00:00:00' END
WHERE SalesOrderID IN ('W14E17', 'W14E18');
INSERT dbo.PointsMovement(PointsMovementID, CustomerID, SalesOrderID, PointsDelta, BasedAmount, Reason, OccurredAt)
VALUES
    ('W14PM17', 'C00', 'W14E17', 1, 1.50, N'订单完成赠分', '2026-09-17T23:59:59'),
    ('W14PM18', 'C01', 'W14E18', 4, 4.40, N'订单完成赠分', '2026-09-18T00:00:00');
UPDATE dbo.Customer SET PointsBalance = PointsBalance + CASE CustomerID WHEN 'C00' THEN 1 ELSE 4 END
WHERE CustomerID IN ('C00', 'C01');

-- Match the public prompt's column list. The execution account has no login.
CREATE USER week14_query_reader WITHOUT LOGIN;
GRANT SELECT ON dbo.ProductCategory (CategoryID, CategoryName, ParentCategoryID) TO week14_query_reader;
GRANT SELECT ON dbo.Product (ProductID, CategoryID, ProductName, CurrentPrice, SaleStatus, ReorderLevel) TO week14_query_reader;
GRANT SELECT ON dbo.Customer (CustomerID) TO week14_query_reader;
GRANT SELECT ON dbo.SalesOrder (SalesOrderID, CustomerID, CreatedAt, CompletedAt, OrderStatus, TotalAmount) TO week14_query_reader;
GRANT SELECT ON dbo.SalesOrderItem (SalesItemID, SalesOrderID, ProductID, Quantity, DealUnitPrice) TO week14_query_reader;
GRANT SELECT ON dbo.Supplier (SupplierID, SupplierName) TO week14_query_reader;
GRANT SELECT ON dbo.PurchaseOrder (PurchaseOrderID, SupplierID, CreatedAt, ReceivedAt, OrderStatus) TO week14_query_reader;
GRANT SELECT ON dbo.PurchaseOrderItem (PurchaseItemID, PurchaseOrderID, ProductID, OrderedQty, UnitCost) TO week14_query_reader;
GRANT SELECT ON dbo.InventoryBatch (BatchID, PurchaseItemID, ReceivedAt, ExpiryDate, OnHandQty, BatchStatus) TO week14_query_reader;
GRANT SELECT ON dbo.InventoryReservation (ReservationID, SalesItemID, BatchID, ReservedQty, ReservationStatus) TO week14_query_reader;
GRANT SELECT ON dbo.PaymentRecord (PaymentID, SalesOrderID, Amount, PaymentStatus, ResultAt) TO week14_query_reader;
DENY INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::dbo TO week14_query_reader;

COMMIT;
SELECT 'WEEK14_FIXTURE_PASS' AS Result;
