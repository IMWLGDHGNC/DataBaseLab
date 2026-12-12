# 零食网店查询模式

SQL Server 2022（16.x，T-SQL）。模式取自第三阶段 v2.0。本实验提供以下 11 张 `dbo` 表中的查询字段。PK 为主键，FK 为外键，标明“可空”的字段允许 NULL。未列出的字段和表不参与实验，订单联系资料和顾客个人信息不提供给模型。单位为人民币和商品的最小销售单位。

| 表 | 查询字段与业务含义 |
| --- | --- |
| ProductCategory | `CategoryID varchar(12)` PK，`CategoryName nvarchar(40)` 类别名，`ParentCategoryID varchar(12)` 可空，FK → ProductCategory.CategoryID。 |
| Product | `ProductID varchar(12)` PK，`CategoryID varchar(12)` FK → ProductCategory.CategoryID，`ProductName nvarchar(100)` 商品名，`CurrentPrice decimal(10,2)` 当前单价，`SaleStatus nvarchar(10)` 在售/停售，`ReorderLevel int` 补货阈值。 |
| Customer | `CustomerID varchar(12)` PK。 |
| SalesOrder | `SalesOrderID varchar(12)` PK，`CustomerID varchar(12)` FK → Customer.CustomerID，`CreatedAt datetime2(0)` 下单时间，`CompletedAt datetime2(0)` 完成时间（可空），`OrderStatus nvarchar(10)` 待支付/待出库/已完成/已取消，`TotalAmount decimal(10,2)` 整单应付金额。 |
| SalesOrderItem | `SalesItemID varchar(12)` PK，`SalesOrderID varchar(12)` FK → SalesOrder.SalesOrderID，`ProductID varchar(12)` FK → Product.ProductID，`Quantity int` 购买件数，`DealUnitPrice decimal(10,2)` 历史成交单价。每个订单同一种商品最多一条明细。 |
| Supplier | `SupplierID varchar(12)` PK，`SupplierName nvarchar(100)` 供应商名称。 |
| PurchaseOrder | `PurchaseOrderID varchar(12)` PK，`SupplierID varchar(12)` FK → Supplier.SupplierID，`CreatedAt datetime2(0)` 创建时间，`ReceivedAt datetime2(0)` 实际收货时间（可空），`OrderStatus nvarchar(10)` 待审批/已批准/已收货/已拒绝。 |
| PurchaseOrderItem | `PurchaseItemID varchar(12)` PK，`PurchaseOrderID varchar(12)` FK → PurchaseOrder.PurchaseOrderID，`ProductID varchar(12)` FK → Product.ProductID，`OrderedQty int` 订购件数（整单通过验收时为入库件数），`UnitCost decimal(10,2)` 采购成交单价。 |
| InventoryBatch | `BatchID varchar(12)` PK，`PurchaseItemID varchar(12)` FK → PurchaseOrderItem.PurchaseItemID，`ReceivedAt datetime2(0)` 批次入库时间，`ExpiryDate date` 到期日（到期当天起不可售），`OnHandQty int` 当前账面现存量，`BatchStatus nvarchar(10)` 合格/隔离。 |
| InventoryReservation | `ReservationID varchar(12)` PK，`SalesItemID varchar(12)` FK → SalesOrderItem.SalesItemID，`BatchID varchar(12)` FK → InventoryBatch.BatchID，`ReservedQty int` 锁定件数，`ReservationStatus nvarchar(10)` 有效/已释放/已转出库。 |
| PaymentRecord | `PaymentID varchar(12)` PK，`SalesOrderID varchar(12)` FK → SalesOrder.SalesOrderID，`Amount decimal(10,2)` 尝试支付金额，`PaymentStatus nvarchar(10)` 成功/失败，`ResultAt datetime2(0)` 确认时间。每笔销售订单最多有一条成功支付记录。 |

商品沿采购明细关联到库存批次。下单锁定库存时不扣减 `OnHandQty`，确认出库才减少现存量。可售库存取合格未到期批次，扣除有效锁定量。已完成销售以确认出库为准，订单成功支付后可以仍为待出库。例子中的商品号 `S01`、订单号 `ST00`、批次号 `B00` 均来自模拟数据。
