# 第17周 · 预测驱动补货与 v3.0 复现

[任务原文](../course/第十七周任务讲解.md) · [阶段报告](../reports/第四阶段报告.md) · [展示提纲](展示.md) · [运行证据](../../result/week17/README.md) · [分工](../submission/组内分工.md) · [AI 记录](../../ai_log.md)

在仓库根目录用 Windows PowerShell 7、[SQL Server 2022 LocalDB](../guides/本地SQL环境.md) 的 DataBaseLab 实例、Python 3 和 Microsoft ODBC Driver 17 for SQL Server 运行。下列两条流程各建新库，使用 Windows 集成认证。回放无需 Web 服务或模型密钥。第17周脚本会修改测试批次并注入故障，只对新建的第15周专用库执行一次。

## 1. 自然语言转 SQL

输入为[模式](../week14/schema-context.md)、[14 题](../week14/questions.md)、[初版](../week14/prompt-initial.md)和[优化版](../week14/prompt-revised.md)。如需重新生成，先登录 Codex CLI，按[第14周步骤](../week14/README.md)分别执行 `Generate-Week14.py 1` 和 `2`，逐题审阅后指定新目录。以下回放仓库中已审阅的[第一轮](../../sql/week14/round-1.sql)和[第二轮](../../sql/week14/round-2.sql)。

```powershell
$ErrorActionPreference = 'Stop'
$qdb = 'DataBaseLab_Week6_Week10' + (Get-Date -Format 'yyyyMMddHHmmss')
foreach ($w in 10,11,12) { & "./scripts/Run-Week$w.ps1" -Database $qdb }
./scripts/Invoke-LabSql.ps1 -Database $qdb -InputFile ./sql/week14/setup.sql
./scripts/Test-Week14.ps1 -Database $qdb -ReviewedSqlDirectory ./sql/week14
```

对照 `output/week14/` 与[逐题分析](../../result/week14/README.md)，两轮均应显示 `executable=14 correct=14 total=14`。

## 2. 数据集、训练预测与补货

```mermaid
flowchart TD
    A[Generate-Week15.py 生成模拟交易] --> B[history.sql 装载订单、批次和流水]
    B --> C[feature_dataset.sql 生成每日销量视图]
    C --> D[quality_check.sql 和 Test-Week15.py 核账、导出 CSV]
    C --> E[train_predict.py 按商品拟合回归]
    E --> F[前72天训练、后18天评估]
    F --> G[90天重拟合、写入 prediction_run 和 prediction_result]
    G --> H[sp_RestockForecast 锁定商品并核对可售量]
    H --> I[正建议调用 sp_ReceivePurchase]
    I --> J[采购单、批次、流水和反馈一起提交]
    H --> K[零建议只写反馈]
    I --> L[异常回滚后独立写失败反馈]
```

```powershell
$ErrorActionPreference = 'Stop'
python -m pip install pyodbc
$db = 'DataBaseLab_Week6_Week1015' + (Get-Date -Format 'yyyyMMddHHmmssfff')
./scripts/Run-Week15.ps1 -Database $db -Python python
$env:WEEK16_CONNECTION_STRING = "Driver={ODBC Driver 17 for SQL Server};Server=(localdb)\DataBaseLab;Database=$db;Trusted_Connection=yes"
python -X utf8 -B tests/Test-Week17.py
if ($LASTEXITCODE) { throw 'Week 17 failed' }
```

[第15周脚本](../../scripts/Run-Week15.ps1)生成[训练集和测试集](../week15/README.md)，应打印 `WEEK15_PASS`。[回放脚本](../../tests/Test-Week17.py)依次安装[第16周表](../../sql/week16/setup.sql)和[第17周事务](../../sql/week17/restock_transaction.sql)，调用两次[训练脚本](../../scripts/train_predict.py)的 `run`。无需预跑第16周命令。成功打印 `WEEK17_PASS` 和运行编号，查看 `output/week17/<运行编号>/report.json`。其中 baseline 和 forecast 是两次真实模型输出，测试用的三条异常模拟运行按编号清理后，脚本再执行第16周 verify.sql，确认只留下两次真实预测。

手动演示可在上述库执行以下查询。第一行会为库存充足的商品追加跳过记录。过程独立管理事务，调用端须启用自动提交，读完所有结果集，以最终反馈确认提交。

```sql
EXEC dbo.sp_RestockForecast 'W15T02','20261212';
SELECT f.*, r.data_sha256, m.BatchID, m.QuantityDelta
FROM dbo.restock_feedback f
LEFT JOIN dbo.prediction_run r ON r.run_id=f.run_id
LEFT JOIN dbo.InventoryMovement m ON m.MovementID=f.movement_id
ORDER BY f.attempt_id;
```

## 学期代码入口

- [第10周](../../sql/week10/)含 `procedure.sql`、`function.sql`，[第11周](../../sql/week11/)含 `trigger.sql`、`window_query.sql`。
- [第12周](../../sql/week12/)保留 `recursive_query.sql`、`order_transaction.sql` 和人工验收过程 `restock_transaction.sql`。第17周新过程负责从预测生成采购数量，沿用原验收过程写库存。
- [第13周双会话脚本](../../sql/week13/)按[并发实验说明](../week13/README.md)复现锁等待、隔离、死锁与同序访问。其他阶段见[SQL 导航](../../sql/README.md)和[应用手册](../../app/README.md)。
