# 脚本导航

这里的脚本负责环境初始化、SQL 安装和复现。执行顺序见 [SQL 导航](../sql/README.md)，实测输出见[结果导航](../result/README.md)。PowerShell 命令均在仓库根目录运行。

## 选择脚本

| 脚本 | 什么时候用 | 作用与输出 |
| --- | --- | --- |
| [Setup-LocalDB.ps1](Setup-LocalDB.ps1) | 尚未安装 SQL Server 2022 LocalDB | 在管理员 PowerShell 中安装组件，验证安装包的 Microsoft 签名；安装后的用户初始化另行执行 |
| [Initialize-LocalDB.ps1](Initialize-LocalDB.ps1) | 首次使用，或当前 Windows 用户尚无实例 | 创建/启动 `DataBaseLab` 实例，执行环境 SQL；使用将来实际运行实验的 Windows 账户 |
| [Run-Week4.ps1](Run-Week4.ps1) | 复现第一阶段 v0.1原型 | 从空库执行第三、四周 SQL；打印各阶段 PASS 和最终 WEEK4_PASS |
| [Run-Week3.ps1](Run-Week3.ps1) | 单独检查第三周交付 | 建库、建表、样例、CRUD、数据核对及 12 项非法写入案例；最终 WEEK3_PASS |
| [Invoke-LabSql.ps1](Invoke-LabSql.ps1) | 在指定实验库执行一个 SQL 文件 | 使用 LocalDB 集成身份验证，支持独立 GO 分隔符；输出 SQL 返回结果 |
| [Test-Week3Reproduction.ps1](Test-Week3Reproduction.ps1) | 复验第三周两个独立空库的一致性 | 创建并保留两个新实验库，更新 `docs/verification/` 的历史复现文件；执行后检查 Git 差异 |
| [Run-Week6.ps1](Run-Week6.ps1) | Windows LocalDB 的第六周隔离复现 | 新建库，从 v0.1 和第五周核对运行到迁移与回归；原始日志保存在被忽略的 `output/week6/` |
| [Run-Week6-Server.sh](Run-Week6-Server.sh) | 授权的 Linux SQL Server 容器环境 | 私下设置 `DB_CONTAINER` 后新建测试库，使用 `sqlcmd -I` 执行同一顺序；原始日志保存在被忽略的 `output/week6/` |
| [Run-Week10.ps1](Run-Week10.ps1) | Windows 复现第10至13周的起点 | 新建独立库，准备 v1.0 基线并安装第10周 SQL |
| [Run-Week11.ps1](Run-Week11.ps1) | 已安装第10周 | 在同一实验库安装触发器并展示窗口查询 |
| [Run-Week12.ps1](Run-Week12.ps1) | 已安装第10、11周 | 在同一实验库更新订单过程并安装递归、补货入库和授权 |
| [Run-Week15.ps1](Run-Week15.ps1) | 生成 90 天商品销量 | 新建独立库、装载模拟历史、对账并导出完整数据、训练集和测试集 |
| [Run-Week7-Server.sh](Run-Week7-Server.sh) | 在授权的 Linux 服务器部署当前 Web 应用 | 在独立库准备 v1.0 基线、受限登录和私有配置，再安装第10至12周应用对象 |
| [Start-Week7-Web.sh](Start-Week7-Web.sh) | Web 部署输出 `WEEK7_DEPLOY_PREP_PASS` 后 | 使用私有配置启动监听环回地址的服务，详见[应用手册](../app/README.md) |

## 常用入口

当前 Windows 专项复现见[第三阶段复现步骤](../docs/guides/本地SQL环境.md#第13周与第三阶段复现)。若只需重跑第一阶段 v0.1 原型，可另选新库名运行以下命令。

```powershell
$db = 'DataBaseLab_Week4_' + (Get-Date -Format 'yyyyMMddHHmmss')
powershell.exe -NoProfile -File .\scripts\Run-Week4.ps1 -Database $db
```

执行单个 SQL 文件时，先确认目标库已完成前置建表与样例步骤：

```powershell
powershell.exe -NoProfile -File .\scripts\Invoke-LabSql.ps1 -Database $db -InputFile .\sql\week3\04-verify.sql
```

完整复现需使用空库；建表和样例脚本会拒绝覆盖已有业务数据。默认库名和完整核对步骤见[LocalDB指南](../docs/guides/本地SQL环境.md)，SQL顺序见[SQL导航](../sql/README.md)，环境问题见[本地 SQL 环境](../docs/guides/本地SQL环境.md)。

## 第五周模型验证

第五周提供 [Render-Week5Er.cjs](Render-Week5Er.cjs)，将 Mermaid ER 源导出为 SVG/PNG。其依赖、参数与复验步骤见 [Week5](../docs/week5/README.md)；可复现的 [Test-Week5Model.ps1](Test-Week5Model.ps1) 核对 DDL、图源、具体目录定义并执行9项业务探针；[Test-Week5Validation.ps1](Test-Week5Validation.ps1) 在独立测试库中验证5项目录变化和2项图源变化确实被拒绝。

生成日志或图后，按[公开材料规则](../docs/guides/公开材料与敏感信息规则.md)检查实际内容和元数据再提交。

第六周的 [Render-Week6Er.cjs](Render-Week6Er.cjs) 从完整目标 [Mermaid 源](../docs/week6/er-v1.0.mmd) 导出 SVG/PNG；[Week6](../docs/week6/README.md)记录迁移顺序及服务器实际结果。服务器脚本每次创建新测试库，不删除已有库或正式库。

[Run-Week6.ps1](Run-Week6.ps1) 在 LocalDB 新库重建 v0.1、保存迁移前查询并迁移回归；[Run-Week6-Server.sh](Run-Week6-Server.sh) 使用授权的现有 Linux SQL Server 容器执行同一 SQL 顺序，并用 `sqlcmd -y 0` 保留完整比较值。[Test-Week6Validation.ps1](Test-Week6Validation.ps1) 仅在专用 Fix/Review/Test 样例库执行九项错误注入，确认回归拒绝错误，再恢复定义并核对全部数据摘要。运行命令、同日日期前提和最新验证见 [Week6](../docs/week6/README.md)。本次修复已在 LocalDB 验证，历史服务器日志对应初版。

## 第10周独立复现

[Run-Week10.ps1](Run-Week10.ps1)从新的第六周样例库依次安装第10周迁移、函数、过程和授权；数据库名须符合专用测试前缀且尚不存在。随后运行 `python tests/Test-Week10.py`，按[本周说明](../docs/week10/README.md)设置 `LAB_TEST_DATABASE`。现有Linux Web部署入口也安装第10周SQL，不能将新应用直接连到未升级的v1.0库。

## 第11周触发器和窗口验证

在已完成第10周的专用库运行 [Run-Week11.ps1](Run-Week11.ps1)，再执行 `python tests/Test-Week11.py`，沿用 `LAB_TEST_DATABASE`。脚本安装触发器并展示三组窗口查询，保留已有数据。[第11周说明](../docs/week11/README.md)及[当前76项复跑结果](../result/third-stage/windows-20261128/README.md#新库与回归)。

## 第12周递归查询与事务验证

在已安装第10、11周的专用库运行 [Run-Week12.ps1](Run-Week12.ps1)，再在同一 `LAB_TEST_DATABASE` 上执行 `python tests/Test-Week12.py`。安装脚本只更新数据库对象。专项验证装入模拟数据并保留已提交的结果，复测时使用新的样例库。Linux Web 新建库入口同样安装第12周对象，手工调用顺序见[第12周说明](../docs/week12/README.md)。

## 第13周双会话复现

按前三周的安装顺序准备独立库，现有安装脚本会加载包含第13周更新的过程。运行 [Test-Week13.py](../tests/Test-Week13.py) 自动重放 A/B 步骤，或按[第13周说明](../docs/week13/README.md)在查询窗口运行。实验表、演示单据和锁观测由专项单独执行。

## 第14周自然语言转 SQL

[Generate-Week14.py](Generate-Week14.py)以 Codex CLI 分轮调用模型并保存原始响应和 SQL。[Test-Week14.ps1](Test-Week14.ps1)在专用 LocalDB 样例库执行已核对的只读查询，比较固定期待值。配置和运行顺序见[第14周说明](../docs/week14/README.md)。

## 第15周销量数据集

在已初始化 LocalDB 的环境从仓库根目录执行 `./scripts/Run-Week15.ps1`。脚本用 [Generate-Week15.py](Generate-Week15.py) 生成模拟历史，通过 SqlClient 装载并查询，再用 [Test-Week15.py](../tests/Test-Week15.py) 独立核对和导出。各次产物保存在 `output/week15/<本次库名>/`。数据生成及验算使用 Python 标准库，详见[第15周说明](../docs/week15/README.md)。

直接运行 `python -X utf8 tests/Test-Week15.py` 可离线复核仓库中的三份 CSV 和质量摘要。可选的 [Plot-Week15.py](Plot-Week15.py) 从公开 CSV 重绘日销量图，需 Matplotlib 和微软雅黑字体，默认输出到 `output/week15/daily-sales.png`。

## 第16周销量预测

[train_predict.py](train_predict.py) 从 SQL Server 读取数据并写回预测与补货建议，也可从公开 CSV 离线复算。连接设置及取证步骤见[第16周说明](../docs/week16/README.md)。

## 第17周回放

[自动化测试](../tests/Test-Week17.py)在新建的第15周库安装预测和补货对象，调用训练脚本、模拟隔离并验证回滚。依赖与运行顺序见[复现说明](../docs/week17/README.md)。
