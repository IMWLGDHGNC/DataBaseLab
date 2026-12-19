# 第16周 简单线性回归预测

本周在第15周专用样例库中读取日销量，按商品预测 2026-12-12 销量，并将运行及补货建议写回 SQL Server。

## 预测与补货口径

- 历史输入来自 `dbo.vw_Week15Dataset`。每款商品必须具有 90 个连续且唯一的日期。校验字段空缺、时间划分、星期及销量范围。保留 14 条零销量记录。完成订单及补零口径沿用第15周。
- 每款商品单独拟合普通最小二乘直线，唯一输入是从历史起点算起的日期序号。视图提供星期、周末及节假日特征，本版读取这些列并纳入输入摘要，模型仅使用日期趋势，因此不会拟合周末或节假日效应。
- 评估只用前 72 天拟合，在后 18 天逐日对照实际销量。正式预测重新用全部 90 天拟合，以第 91 天作为次日输入。样本缺失、重复或异常时终止整次运行。
- 保存六位小数的原始预测及截零预测。截零后向上取整得到整杯需求。可售库存取运行时批次余额，扣除有效预留，排除隔离及预测日已过期批次。样例库用于回放，运行时库存应来自同一份第15周装载数据。
- 每款商品统一保留 10 杯作为实验安全库存。建议量为 `max(0, 整杯需求 + 10 − 可售库存)`。例如 14.380524 杯取整为 15，可售 20 杯时建议 5 杯，可售 25 杯时建议 0 杯。
- 每次运行生成独立 ID。历史区间、行数、模型和输入 SHA-256 记录在运行表。摘要覆盖规范化后按商品和日期排序的历史行，库存与安全库存另存于每条结果。结果与成功状态同一事务提交。发生错误时回滚结果并记录失败步骤及原因。断电或数据库不可用时，已启动的记录可能保留为 running。

## Windows 运行与取证

在已初始化 LocalDB 的 Windows 机器使用 PowerShell。先按[第15周说明](../week15/README.md)取得专用数据库名。预测脚本需要 Python、pyodbc 和本机安装的 SQL Server ODBC 驱动，连接使用 Windows 集成身份认证。

```powershell
$db = '<第15周脚本输出的专用库名>'
python -m pip install pyodbc
python -c "import pyodbc; print(pyodbc.drivers())"
$env:WEEK16_CONNECTION_STRING = "Driver={ODBC Driver 18 for SQL Server};Server=(localdb)\DataBaseLab;Database=$db;Trusted_Connection=yes;TrustServerCertificate=yes"
./scripts/Invoke-LabSql.ps1 -Database $db -InputFile ./sql/week16/setup.sql
New-Item -ItemType Directory -Force output/week16 | Out-Null
python -X utf8 -B scripts/train_predict.py | Set-Content -Encoding UTF8 output/week16/run-1.json
python -X utf8 -B scripts/train_predict.py | Set-Content -Encoding UTF8 output/week16/run-2.json
./scripts/Invoke-LabSql.ps1 -Database $db -InputFile ./sql/week16/verify.sql
```

将连接串中的驱动名改为本机实际安装的名称。两次执行均需检查退出码为 0。留存两次 JSON 和查询结果，核对运行 ID 不同、输入摘要相同、每个成功运行各有六条结果，以及每行补货公式和库存值。失败验证可在另一专用样例库仅安装第16周表，不安装第15周视图，再执行脚本。预期非零退出、运行表有失败原因、对应结果数为零。最后查询下表或运行[检查 SQL](../../sql/week16/verify.sql)。

| 对象 | 用途 |
| --- | --- |
| [train_predict.py](../../scripts/train_predict.py) | 读取、校验、分商品拟合、计算及事务写回 |
| [prediction_run 和 prediction_result](../../sql/week16/setup.sql) | 运行状态、版本和每商品建议 |
| [离线结果](../../result/week16/README.md) | 输入、测试集实际与预测值以及次日预测 |

第17周已在 Windows SQL Server [验证两次写回](../../result/week17/README.md)，人工验收待确认。
