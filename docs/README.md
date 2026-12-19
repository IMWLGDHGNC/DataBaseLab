# 文档导航

v2.0 涵盖第10至13周数据库编程与事务。第四阶段在独立样例库中完成了第14周自然语言转 SQL、第15周销量数据集构造、第16周回归与第17周预测补货。根目录 [README](../README.md) 介绍项目范围、业务流程与运行入口。课程原文在 `course/`，周交付放在 `weekN/`，第7–9周作为合并任务统一放在 `week7-9/`。

## 先找对应入口

| 想了解什么 | 入口 |
| --- | --- |
| 当前交付、范围和运行方式 | [根README](../README.md)、[Web操作手册](../app/README.md) |
| 老师的任务与交付要求 | 下方逐周表中的课程原文；原文不承担当前实现状态说明 |
| 数据库文件和执行顺序 | [SQL导航](../sql/README.md)、[脚本导航](../scripts/README.md) |
| 测试、截图与历史证据 | [结果导航](../result/README.md)，先看最新验证，再看历史记录 |
| 本机和服务器环境 | [LocalDB环境](guides/本地SQL环境.md)、[服务器环境](guides/服务器SQL环境.md) |
| 第四阶段数据调用与分析 | [第四阶段报告](reports/第四阶段报告.md)、[两类流程复现](week17/README.md)、[第14周自然语言转 SQL](week14/README.md)、[第15周数据说明](week15/README.md)、[训练集、测试集和质量检查](../result/week15/README.md) |
| 第三阶段进展与报告 | [第三阶段报告](reports/第三阶段报告.md)、[第10周过程与函数](week10/README.md)、[第11周触发器与窗口](week11/README.md)、[第12周递归与事务](week12/README.md)、[第13周并发](week13/README.md) |
| 第三阶段 Windows 验收 | [运行与取证清单](submission/第三阶段Windows验收清单.md)、[2026-11-28 本机结果](../result/third-stage/windows-20261128/README.md)；实名分工和实际人工结论保存在私下提交材料 |
| 第二阶段 v1.0 提交材料 | [第5–9周清单](submission/第5-9周提交核对.md)、[第二阶段报告](reports/第二阶段报告.md) |
| 第一阶段提交记录 | [v0.1复核清单](submission/复核清单.md)、[第一阶段报告](reports/阶段报告-v0.1.md) |
| 分工、AI与协作规则 | [组内分工](submission/组内分工.md)、[AI记录](../ai_log.md)、[仓库规则](../AGENTS.md)、[公开材料规则](guides/公开材料与敏感信息规则.md) |

## 课程原文与逐周成果

| 周次 | 课程原文 | 本周入口 | 实际结果 |
| --- | --- | --- | --- |
| 第1周：业务分析 | [第一周讲解](course/第一周任务讲解.md) | [范围、角色与流程](week1/README.md) | 已确认人工复核，依据见[AI记录](../ai_log.md) |
| 第2周：关系模式 | [第二周讲解](course/第二周任务讲解.md) | [字段、码与关联样例](week2/README.md) | 已确认人工复核；[原始草稿](../原始表设计草稿.png)保留原路径 |
| 第3周：建库与CRUD | [第三周讲解](course/第三周任务讲解.md) | [SQL与复现](week3/README.md) | [第三周历史复现](verification/)、[结果索引](../result/README.md) |
| 第4周：查询与授权 | [第四周讲解](course/第四周任务讲解.md) | [查询、视图与权限](week4/README.md) | [v0.1验证](../result/README.md)，含34项角色检查 |
| 第5周：ER审查 | [第五周讲解](course/第五周任务讲解.md) | [设计与验证](week5/README.md)、[实体字典](week5/er-model.md)、[规则](week5/business-rules.md)、[问题清单](week5/v0.1-issues.md) | [ER图与验证](../result/week5/README.md) |
| 第6周：规范化 | [第六周讲解](course/第六周任务讲解.md) | [分析与迁移](week6/README.md)、[目标ER](week6/Week6-ER.md)、[字典差异](week6/Week6-数据字典.md)、[报告素材](week6/Week6-报告素材.md) | [迁移比较、回归与反例](../result/week6/README.md) |
| 第7–9周：Web应用 | [第7–9周讲解](course/第7-9周任务讲解.md) | [分层、权限与事务](week7-9/README.md)、[操作手册](../app/README.md) | [服务器103项集成检查与21项角色流程](../result/week7/README.md) |
| 第10周：过程与函数 | [第10周讲解](course/第10周任务讲解.md) | [对象、事务与应用集成](week10/README.md) | [87项专项及103项Web回归](../result/week10/README.md)，人工审核待确认 |
| 第11周：触发器与窗口 | [第11周讲解](course/第11周任务讲解.md) | [审计、完成规则与窗口口径](week11/README.md) | [当前76项专项及103项Web回归](../result/third-stage/windows-20261128/README.md#新库与回归)，人工审核待确认 |
| 第12周：递归查询与业务事务 | [第十二周讲解](course/第十二周任务讲解.md) | [分类、事务与阶段报告材料](week12/README.md) | [23 项专项和 Web 回归](../result/week12/README.md)，人工审核待确认 |
| 第13周：并发控制 | [第十三周讲解](course/第十三周任务讲解.md) | [双会话实验及真实业务回归](week13/README.md)、[第三阶段报告](reports/第三阶段报告.md) | [14 项专项及阶段回归](../result/week13/README.md)，人工审核待确认 |
| 第14周：自然语言转 SQL | [第十四周讲解](course/第十四周任务讲解.md) | [模式、题目、提示与复现](week14/README.md) | [两轮各 14/14，逐题结果与截图](../result/week14/README.md)，人工审核已通过 |
| 第15周：销量数据集构造 | [第十五周讲解](course/第十五周任务讲解.md) | [历史数据、字段与时间划分](week15/README.md) | [540 行销量、库存对账和质量检查](../result/week15/README.md)，人工审核已通过 |
| 第16周：线性回归 | [第16周任务与设计](week16/README.md) | [离线评估及待验收项目](../result/week16/README.md) | [Windows 复现](week16/README.md#windows-运行与取证) |
| 第17周：预测驱动补货 | [第十七周讲解](course/第十七周任务讲解.md) | [复现](week17/README.md)、[展示](week17/展示.md)、[个人总结草稿](week17/课程总结.md) | [回滚与入库证据](../result/week17/README.md)，人工审核待确认 |

课程计划以各周原文为准。第六周和第7–9周讲解定义第二阶段范围，第十三周讲解列出第三阶段作业清单，第十四、十五、十七周讲解给出第四阶段周次安排。实现、自动验证及人工审核分别查阅各周说明、结果页和根 AI 记录。

## 文件职责与历史记录

- `week5/` 与 `week6/` 同时保存该周说明和已有图源，脚本继续使用这些固定位置；新增同周材料放回对应目录。
- `reports/` 放阶段公开报告，`submission/` 放清单、分工与AI索引；完整AI记录仅维护根目录 `ai_log.md`。
- `guides/` 放环境及公开材料规则。署名报告、私下提交包、凭据和本机产物保存在仓库外或被忽略的目录。
- `verification/` 是第三周脚本仍会写入的历史路径；`result/` 中现有日志和截图同样保留原路径，不为归档改变已有证据位置。

第7–9周说明统一使用 `week7-9/`。执行脚本、SQL授权及历史结果中的 `Week7` / `week7` 沿用既有名称，均对应第7–9周合并任务；这些路径及原有PASS标记用于保持复现和历史证据兼容。
