-- @history is bound as nvarchar(max) by Run-Week15.ps1. Only use a fresh lab copy.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() NOT LIKE 'DataBaseLab[_]Week6[_]Week1015[0-9]%'
   OR OBJECT_ID('dbo.sp_ReceivePurchase', 'P') IS NULL
   OR COL_LENGTH('dbo.ProductCategory', 'ParentCategoryID') IS NULL
   OR (SELECT COUNT(*) FROM sys.triggers WHERE is_disabled=0 AND name IN
       ('tr_OrderCompletion','tr_CompletedOrderItems','tr_InventoryAudit')) <> 3
   OR (SELECT COUNT(*) FROM dbo.Product) <> 3
   OR (SELECT COUNT(*) FROM dbo.SalesOrder) <> 3
   OR EXISTS (SELECT 1 FROM dbo.ProductCategory WHERE CategoryID='W15TEA')
    THROW 51815, 'Install weeks 10-12 in a new dedicated Week 15 database first.', 1;

-- Read typed values only. The generator contains no customer or server information.
SELECT * INTO #Products FROM OPENJSON(@history,'$.products')
WITH (sku varchar(12) '$.id', name nvarchar(100), price decimal(10,2));
SELECT * INTO #Batches FROM OPENJSON(@history,'$.batches')
WITH (batch varchar(12) '$.id', sku varchar(12), qty int, received datetime2(0));
SELECT * INTO #Orders FROM OPENJSON(@history,'$.orders')
WITH (oid varchar(12) '$.id', created datetime2(0), status nvarchar(10), ended datetime2(0));
SELECT * INTO #Items FROM OPENJSON(@history,'$.items')
WITH (item varchar(12) '$.id', oid varchar(12) '$.order', sku varchar(12), qty int);
SELECT * INTO #Locks FROM OPENJSON(@history,'$.allocations')
WITH (rid varchar(12) '$.id', item varchar(12), batch varchar(12), qty int);

IF (SELECT COUNT(*) FROM #Products) <> 6
   OR EXISTS (SELECT 1 FROM #Items i LEFT JOIN #Locks r ON r.item=i.item
              GROUP BY i.item,i.qty HAVING COALESCE(SUM(r.qty),0)<>i.qty)
   OR EXISTS (SELECT 1 FROM #Locks r JOIN #Items i ON r.item=i.item
              JOIN #Batches b ON r.batch=b.batch JOIN #Orders o ON i.oid=o.oid
              WHERE b.sku<>i.sku OR b.received>o.created)
    THROW 51815, 'Invalid product, allocation or receipt time.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    INSERT dbo.ProductCategory(CategoryID,CategoryName,ParentCategoryID)
    VALUES ('W15TEA',N'模拟茶饮店','CAT01');
    INSERT dbo.Product(ProductID,CategoryID,ProductName,Brand,Specification,SaleUnit,CurrentPrice,ReorderLevel)
    SELECT sku,'W15TEA',name,N'模拟茶饮店',N'杯装 500ml',N'杯',price,20 FROM #Products;

    -- One received purchase and one lot per product per replenishment.
    INSERT dbo.PurchaseOrder(PurchaseOrderID,SupplierID,CreatedBy,CreatedAt,ApprovedBy,
                            ApprovedAt,ReceivedBy,ReceivedAt,OrderStatus)
    SELECT 'PO'+batch,'SUP00','P02',DATEADD(minute,-60,received),'P01',
           DATEADD(minute,-30,received),'P00',received,N'已收货' FROM #Batches;
    INSERT dbo.PurchaseOrderItem(PurchaseItemID,PurchaseOrderID,ProductID,OrderedQty,UnitCost)
    SELECT 'PI'+b.batch,'PO'+b.batch,b.sku,b.qty,p.price*0.50
    FROM #Batches b JOIN #Products p ON b.sku=p.sku;
    INSERT dbo.InventoryBatch(BatchID,PurchaseItemID,SupplierBatchNo,ProductionDate,
                              ExpiryDate,ReceivedAt,OnHandQty,BatchStatus)
    SELECT batch,'PI'+batch,'SIM-'+batch,CAST(received AS date),
           DATEADD(day,60,received),received,qty,N'合格' FROM #Batches;
    INSERT dbo.InventoryMovement(MovementID,BatchID,MovementType,QuantityDelta,Reason,OperatorID,OccurredAt)
    SELECT 'IN'+batch,batch,N'采购入库',qty,N'模拟按周补货','P00',received FROM #Batches;

    -- C02 is the fictional non-member in the baseline. No discounts or points.
    -- Load history in sets, keeping the order-completion trigger enabled.
    INSERT dbo.SalesOrder(SalesOrderID,CustomerID,CreatedAt,OrderStatus,RecipientName,
                          RecipientPhone,ShippingAddress,TotalAmount)
    SELECT o.oid,'C02',o.created,CASE WHEN o.status=N'已完成' THEN N'待出库' ELSE o.status END,
           N'模拟自提','SIMULATED',N'模拟门店',SUM(i.qty*p.price)
    FROM #Orders o JOIN #Items i ON i.oid=o.oid JOIN #Products p ON p.sku=i.sku
    GROUP BY o.oid,o.created,o.status;
    INSERT dbo.SalesOrderItem(SalesItemID,SalesOrderID,ProductID,Quantity,DealUnitPrice,ListUnitPrice)
    SELECT i.item,i.oid,i.sku,i.qty,p.price,p.price
    FROM #Items i JOIN #Products p ON p.sku=i.sku;
    INSERT dbo.PaymentRecord(PaymentID,SalesOrderID,MockTransactionNo,Amount,PaymentStatus,ResultAt)
    SELECT 'P'+o.oid,o.oid,'SIM-'+o.oid,s.TotalAmount,N'成功',DATEADD(minute,1,o.created)
    FROM #Orders o JOIN dbo.SalesOrder s ON s.SalesOrderID=o.oid
    WHERE o.status IN (N'已完成',N'待出库');

    INSERT dbo.InventoryReservation(ReservationID,SalesItemID,BatchID,ReservedQty,
                                    ReservationStatus,ReservedAt,EndedAt)
    SELECT r.rid,r.item,r.batch,r.qty,
           CASE o.status WHEN N'已完成' THEN N'已转出库' WHEN N'已取消' THEN N'已释放' ELSE N'有效' END,
           o.created,o.ended
    FROM #Locks r JOIN #Items i ON i.item=r.item JOIN #Orders o ON o.oid=i.oid;
    INSERT dbo.InventoryMovement(MovementID,BatchID,MovementType,QuantityDelta,SalesItemID,
                                 Reason,OperatorID,OccurredAt)
    SELECT 'OUT'+r.rid,r.batch,N'销售出库',-r.qty,r.item,N'模拟确认出库','P00',o.ended
    FROM #Locks r JOIN #Items i ON i.item=r.item JOIN #Orders o ON o.oid=i.oid
    WHERE o.status=N'已完成';

    UPDATE b SET OnHandQty=m.balance
    FROM dbo.InventoryBatch b JOIN (
        SELECT m.BatchID,SUM(m.QuantityDelta) AS balance
        FROM dbo.InventoryMovement m JOIN #Batches s ON s.batch=m.BatchID GROUP BY m.BatchID
    ) m ON m.BatchID=b.BatchID;
    UPDATE s SET OrderStatus=N'已完成',CompletedAt=o.ended
    FROM dbo.SalesOrder s JOIN #Orders o ON s.SalesOrderID=o.oid WHERE o.status=N'已完成';

    IF (SELECT COUNT(*) FROM dbo.SalesOrder WHERE SalesOrderID LIKE 'W15O%') <> (SELECT COUNT(*) FROM #Orders)
       OR (SELECT COUNT(*) FROM dbo.SalesOrderItem WHERE SalesItemID LIKE 'W15I%') <> (SELECT COUNT(*) FROM #Items)
       OR (SELECT COUNT(*) FROM dbo.InventoryReservation WHERE ReservationID LIKE 'W15R%') <> (SELECT COUNT(*) FROM #Locks)
        THROW 51815, 'Incomplete history import.', 1;
    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    THROW;
END CATCH;
