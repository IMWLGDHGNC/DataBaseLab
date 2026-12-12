# 第14周 自然语言转 SQL

第四阶段从零食网店 v2.0 的真实查询模式出发。使用同一批 14 道题和同一个模型各生成一轮，逐条审阅 SQL，再在 SQL Server 2022 LocalDB 的独立模拟库里比较查询结果。课程要求见[第十四周讲解](../course/第十四周任务讲解.md)。

| 材料 | 入口 |
| --- | --- |
| 模式、字段含义与业务口径 | [模式上下文](schema-context.md) |
| 两轮共用的题目 | [14 道自然语言问题](questions.md) |
| 提示模板 | [初版](prompt-initial.md)、[优化版](prompt-revised.md) |
| 模型生成的原始查询 | [首轮 SQL](../../sql/week14/round-1.sql)、[第二轮 SQL](../../sql/week14/round-2.sql) |
| 固定样例、逐题验算、运行记录与截图 | [实验结果](../../result/week14/README.md) |

## 生成两轮 SQL

在已登录 Codex CLI、安装 Python 3 的环境，从仓库根目录运行。实验使用 `gpt-6.2-sol`。Windows 下可以显式指定 Codex 可执行文件，两轮使用独立模型会话，各提交一份提示模板、公开模式和同样的题目。模型输入没有连接配置和查询结果。

```powershell
$week14Codex = (Get-Command codex.exe).Source
python scripts/Generate-Week14.py 1 --codex $week14Codex
python scripts/Generate-Week14.py 2 --codex $week14Codex
```

原始响应、SQL 及 CLI 诊断写入本地 `output/week14/`。同名轮次已有产物时，用 `--output` 指定新目录。公开 SQL 保持模型的语句，题号和模型说明写为注释。

## 核对并执行

先读每题的输出、表和字段、主外键连接、日期边界、状态条件、聚合和排序。任何改写另存并说明，原始 SQL 保留用于两轮计分。2026-12-12 组员确认第14周人工审核通过。本次复跑只修正评分脚本的金额比较，两轮 SQL 和验算值均未改写。

以下命令在已初始化的 Windows LocalDB 环境中创建独立样例库。跑保存好的公开 SQL 时，从初始化步骤开始即可。

```powershell
$week14Db = 'DataBaseLab_Week6_Week10' + (Get-Date -Format 'yyyyMMddHHmmss')
./scripts/Run-Week10.ps1 -Database $week14Db
./scripts/Run-Week11.ps1 -Database $week14Db
./scripts/Run-Week12.ps1 -Database $week14Db
./scripts/Invoke-LabSql.ps1 -Database $week14Db -InputFile ./sql/week14/setup.sql
./scripts/Test-Week14.ps1 -Database $week14Db -ReviewedSqlDirectory ./sql/week14
```

`setup.sql` 加入边界样例和仅有指定列读取权限的数据库用户。`Test-Week14.ps1` 对已审阅目录中的文件逐题检查单条 SELECT/CTE 形态，以该用户执行，每题结束后回滚。执行成功与结果正确分别统计，正确性核对行数、列数、行序和值。原始结果写入 `output/week14/`，期待值取自[固定样例验算](../../result/week14/expected.json)。若重跑模型，将 `-ReviewedSqlDirectory` 指向已审阅的新 SQL 文件所在目录。
