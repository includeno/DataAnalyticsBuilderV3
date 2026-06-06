# DataAnalyticsBuilderV3 面板式工作流改造产品需求文档（PRD）

版本号：V1.3.0（代码核对修订版）

> 说明：本版本基于 `prd/prd-v1-2.md` 修订。V1.2 已按当前 monorepo 结构重写，本版本在此基础上**逐条对照实际代码核对**，修正了若干与 `apps/frontend`、`apps/backend` 实现不一致或表述不够精确之处，并补充了 tree↔canvas 映射方向、连接拓扑约束、后端 state 透传现状等关键设计细节。本文档中的交付路径以 `apps/frontend`、`apps/backend`、`scripts` 为准；仓库根目录下的 `DataModelBuildeV2-main` 与 `knime-ui-releases-STS` 仅作为历史参考或外部参考目录，不作为本期交付代码路径。

| 版本 | 时间 | 修订人 | 备注 |
|------|------|--------|------|
| V1.0.0 | 2026/06/06 | Codex | 创建面板式工作流改造 PRD，明确前端、后端、测试逐项检查清单 |
| V1.1.0 | 2026/06/06 | Claude | 对照旧代码库修订命令类型、状态透传、开放问题与验收门槛 |
| V1.2.0 | 2026/06/06 | Codex | 按当前 monorepo 结构完整重写 PRD，统一产品命名、路径、脚本、后端存储、Tauri 和测试范围 |
| V1.3.0 | 2026/06/06 | Claude | 逐条对照实际代码核对：修正后端 state 透传现状（已支持）、补充 tree↔canvas 映射方向与连接拓扑约束、enumerate 现有 diagnostics 结构、澄清节点模板与 CommandType 对应关系 |

## 〇、V1.3.0 修订摘要

本节记录相对 V1.2.0 的关键修订，均来自对实际代码（`App.tsx`、`utils/api.ts`、`types.ts`、`main.py`、`models.py`、`engine.py`、`storage.py`）的核对，便于评审追溯。

| 编号 | 类型 | V1.2.0 问题 | V1.3.0 处理 | 关联章节 |
|------|------|-------------|-------------|----------|
| V13-01 | 后端范围 | DM-06/BE-01 把 canvas/panelState/runHistory 的 state 保存读取描述为后端"新增能力"，暗示需改后端代码 | 核对 `storage.py:save_state`：**已实现任意 extra key 透传保存**（仅排除 `tree`/`datasets`/`sqlHistory` 做特殊处理），`get_session_state` 也已回读。本期后端**仅需补测试**，无需改持久化代码 | 4.9、5.8、6.7、〇.补充 |
| V13-02 | 核心设计 | tree↔canvas 适配只说"自动布局"，未定义连接方向 | 明确：执行 `tree` 用 `children`（parent=上游 → child=下游），engine 执行 **root→target 路径**；canvas 连接 `source(上游 output) → target(下游 input)` 映射为 tree 的 parent→child。新增方向定义与示例 | 4.4、4.10、6.x |
| V13-03 | 拓扑约束 | "每节点最多一条 main 输入"未与 tree 结构对齐解释 | 明确：tree 中每节点最多一个 parent ⇒ canvas **fan-in（多入单）被禁止**；tree parent 可有多 children ⇒ canvas **fan-out（单出多入下游）允许且 tree-compatible** | 2.1、3.2、4.4 |
| V13-04 | 后端事实 | diagnostics 仅笼统说"基于 tree、datasets、source resolution" | 按 `main.py` enumerate 现有 report 字段：`sessionId`、`generatedAt`、`sources`、`sourceMap`、`datasets`、`operations`、`dataSourceResolution`、`warnings`；增强项必须以 additive 方式扩展 | 4.6、4.9、6.7 |
| V13-05 | 模型字段 | OperationNode 字段未列全，未提 `operationType`/`enabled`/`pageSize` | 按 `types.ts`/`models.py` 列全字段；节点模板创建时必须设置 `operationType` 且默认 `enabled: true` | 4.3、6.1 |
| V13-06 | 命令计数 | §4.3 模板表 14 行易被误读为 14 个 CommandType | 明确：13 个 CommandType + 1 个非 CommandType 的 SQL Query（走 `/query`）= 14 个模板入口 | 4.3 |
| V13-07 | Mock 现状 | 仅说 mock 模式存在，未点明已有 mock 引擎/诊断 | 核对 `utils/api.ts`：已有 `MOCK_DATASETS`、`MOCK_SESSIONS`、`MOCK_SESSION_STATES`、`buildMockDiagnostics`、`executeMockLogic`。新增 canvas 字段时 mock 的 state 读写已天然透传（内存 dict） | 4.8、5.10 |
| V13-08 | 视图现状 | 未点明当前已有 `currentView: 'workflow'｜'sql'｜'data'` | 核对 `App.tsx:60`：已存在三视图切换；工作台改造从 `workflow` 视图渐进重组，`sql`/`data` 视图即 SQL Studio/Data Viewer 的现成承载 | 1.6、4.1、4.8 |
| V13-09 | 执行约束 | 未点明 multi_table 子执行通过 `viewId` 走 `/execute` | 核对 `engine.py`/`models.py`：`ExecuteRequest.viewId`（`"main"` 或子表 ID）已支撑 Complex Data，底部 Complex Data tab 复用此机制 | 4.6、6.7 |
| V13-10 | 文档承接 | — | 保留 V1.2 的"本文件即完整版本、后续按 `prd-v1-x.md` 递增"约定，本文件为 v1.3 完整版本 | 十一 |

> 补充（V13-01 详细依据）：`apps/backend/storage.py` 的 `save_state` 现有逻辑为——读出已存在的 `state.json`，写入 `tree`，再遍历 `state.items()` 把**除 `tree`/`datasets`/`sqlHistory` 外的所有 key 原样合并**进 `state_payload` 落盘；`sqlHistory` 单独写 `sql_history.json`；`datasets` 不落 `state.json`。`get_session_state` 读回 `state.json` 全部字段、附加 `sqlHistory`、动态附加 `datasets`。**结论**：前端新增 `canvas`、`panelState`、`selectedObjectIds`、`runHistory`、`migratedFromTreeAt` 等字段在现有后端即可端到端持久化，本期后端工作聚焦"测试覆盖 + 校验/诊断增强"，而非"实现持久化"。

## 一、概述

### 1.1 背景介绍

当前仓库 `DataAnalyticsBuilderV3` 已整理为 monorepo：

- `apps/frontend`：React + TypeScript + Vite + Tauri 前端，`package.json` 名称为 `dataflow-engine`，应用用户名为 `DataFlow Engine`。
- `apps/backend`：FastAPI + DuckDB + pandas 后端，包含执行引擎（`engine.py`）、SQL 生成（`sql_generator.py`、`sql_utils.py`）、数据集存储、session 存储（`storage.py`）和后端测试（`test_*.py`）。
- `scripts`：仓库级 web/Tauri 构建脚本（`build_web.sh`、`build_tauri.sh`）。

现有产品已经具备数据导入、数据源配置、操作树、命令编辑、SQL Builder、SQL Studio、数据浏览、执行预览、schema 编辑、session 保存和诊断能力。当前前端已有三个视图 `currentView: 'workflow' | 'sql' | 'data'`（见 `App.tsx`），核心交互以左侧 `OperationTree` 和中间 `CommandEditor` 为主。复杂流程在节点数量增加后不易观察整体数据流、定位执行状态和理解上下游关系。

目标工作台参考 KNIME 的信息架构：顶部工具栏、左侧图标化资源面板、中心工作流画布、右侧节点配置面板、底部输出面板。但本项目必须保持 React/TypeScript 技术栈、现有 FastAPI/DuckDB 后端、现有 `OperationNode` 执行模型和已有测试资产。

### 1.2 产品概述

`DataAnalyticsBuilderV3` 的用户产品形态是 `DataFlow Engine`：一个面向数据分析、BI 建模和本地数据处理的可视化工作流工具。改造后的用户可以在画布上创建、连接、配置和运行数据处理节点，同时在底部查看执行结果、SQL、日志和诊断信息。

本期不是重写执行引擎，而是在当前树形执行模型之上增加可视化工作台层。画布是新的主交互入口，`OperationNode` tree 仍是初期后端执行和兼容旧 session 的核心数据结构。

### 1.3 产品目标

**业务目标**

| 目标 | 指标 | 目标值 | 达成时间 |
|------|------|--------|---------|
| 提升复杂流程可编辑性 | 8 个以上节点流程的定位和修改耗时 | 相比树形操作降低 30% | 上线后 1 个月 |
| 降低配置错误 | 运行前可被发现的配置问题 | 覆盖缺数据源、断连、循环、字段缺失、命令必填项缺失 | 上线时 |
| 保持现有能力不回退 | 根脚本测试通过率 | `npm run test:frontend`、`npm run test:backend` 通过 | 上线时 |
| 提升调试效率 | 单节点运行后查看结果/SQL/日志路径 | 选中节点后 2 次点击内完成 | 上线时 |
| 支持桌面交付 | Tauri 构建能力 | `npm run build:tauri` 可产出桌面包 | 交付前 |

**用户目标**

| 目标用户 | 用户目标 | 衡量指标 |
|---------|---------|---------|
| 数据分析人员 | 用画布理解和搭建数据处理链路 | 节点、连接、状态和结果关系清晰可见 |
| BI/数据建模用户 | 不写代码完成过滤、连接、聚合、转换、视图和导出 | 节点模板覆盖当前全部 `CommandType` |
| 开发人员 | 在不重写后端的前提下演进 UI 和数据结构 | 旧 tree 执行、session API、mock 模式不回退 |
| 测试人员 | 用明确路径验证 UI、API、存储和迁移 | 每个 P0 模块有自动化或可断言验收点 |
| 演示/教学用户 | 用图形化流程讲解数据处理逻辑 | Mock 模式无需后端即可演示核心流程 |

### 1.4 目标用户

| 角色 | 描述 | 核心诉求 |
|------|------|---------|
| 数据分析师 | 导入 CSV/Parquet 后构建过滤、转换、聚合、输出流程 | 快速搭建、运行和解释结果 |
| BI 建模人员 | 组织多数据源和多步骤处理逻辑 | 清晰的上下游关系、可复用配置 |
| 产品/演示用户 | 展示数据处理流程 | 流程视觉化、Mock 模式稳定 |
| 前端开发 | 维护 React 工作台、命令编辑器和测试 | 组件边界清晰、状态模型稳定 |
| 后端开发 | 维护 FastAPI、DuckDB 执行、SQL 生成和存储 | 接口兼容、数据隔离、安全边界清楚 |
| 测试/QA | 验证回归和端到端流程 | 用例路径明确、失败可定位 |

### 1.5 名词说明

| 名词 | 说明 |
|------|------|
| DataAnalyticsBuilderV3 | 当前仓库名称，也是本 PRD 的工程交付对象 |
| DataFlow Engine | 前端 `package.json` 名 `dataflow-engine`，顶部显示的用户产品名称 |
| Monorepo | 当前仓库结构，前端位于 `apps/frontend`，后端位于 `apps/backend` |
| Session | 一次数据分析工作空间，包含 metadata、datasets、tree、sqlHistory 和后续 workflow 文档 |
| OperationNode | 当前执行模型中的操作节点，定义于 `apps/frontend/types.ts` 与 `apps/backend/models.py`，含 `id`、`type`、`operationType`、`name`、`enabled`、`commands`、`children?`、`pageSize?` |
| Command | OperationNode 内部的命令配置，按 `order` 排序执行 |
| CommandType | 当前前端命令类型（共 13 个）：`filter`、`join`、`transform`、`group`、`sort`、`pivot`、`export`、`source`、`custom`、`save`、`multi_table`、`view`、`define_variable` |
| 画布节点 | 工作流画布中的可视化节点，本期一对一映射一个 `OperationNode` |
| 连接线 | 画布节点之间的数据流连接，本期只创建和执行 `kind: "main"` 主输入链路 |
| Operation Stack | 一个画布节点内包含多个 Command 时，在右侧配置面板以步骤列表方式编辑 |
| WorkflowDocument | 新增的前端工作流文档结构，包含 tree、canvas、panelState、selectedObjectIds 和 runHistory |
| SQL Studio | 当前独立 SQL 查询能力（`currentView==='sql'`），经后端 `/query` 执行，不是 `CommandType` |
| Data Viewer | 当前数据浏览能力（`currentView==='data'`），复用 `DataBrowser` |
| Mock 模式 | 前端 `utils/api.ts` 提供的无后端演示和测试模式，含 mock 数据、mock 引擎和 mock 诊断 |

### 1.6 最新代码结构与参考范围

| 范围 | 当前路径 | 现状 | 本期要求 |
|------|----------|------|----------|
| 仓库说明 | `README.md` | 已说明 monorepo 结构、根脚本和数据隔离 | PRD 与交付文档必须沿用该结构 |
| 根脚本 | `package.json` | 提供 `dev`、`backend`、`test:frontend`、`test:backend`、`test:ci`、`test:e2e`、`build:*`、`docker:*` | 所有验收命令优先从仓库根执行 |
| 前端入口 | `apps/frontend/App.tsx` | 管理 session、tree、datasets、sqlHistory、preview、backend status、面板尺寸，已有 `currentView` 三视图切换 | 逐步抽出工作台状态，不破坏现有流程 |
| 顶部栏 | `apps/frontend/components/TopBar.tsx` | session、视图切换、后端状态、设置、SQL Run | 重组为 `WorkflowToolbar`，保留所有现有入口 |
| 左侧栏 | `apps/frontend/components/Sidebar.tsx` | Operations 与 Datasets 折叠区 | 演进为图标 tab + 可折叠资源面板 |
| 主工作区 | `apps/frontend/components/Workspace.tsx` | CommandEditor、SqlEditor、DataBrowser、右侧结果面板 | 重组为中心画布、右侧配置、底部输出 |
| 命令编辑器 | `apps/frontend/components/CommandEditor.tsx` 与 `components/command-editor/` | 含 `StepOutline`、`SqlBuilderModal`、`sqlParser`、`FilterGroupEditor`、`SubTableConditionGroupEditor`、`VariableInserter` 等 | 复用为 NodeConfigPanel 的核心配置能力 |
| 数据导入 | `apps/frontend/components/DataImport.tsx` | 导出 `DataImportModal` | Explorer 与 toolbar 复用 |
| 数据预览 | `apps/frontend/components/DataPreview.tsx`、`ComplexDataPreview.tsx` | 支持普通结果和 multi_table 结果 | 底部输出面板复用 |
| SQL Studio | `apps/frontend/components/SqlEditor.tsx`、`DataBrowser.tsx` | 经 `/query` 查询，维护 sqlHistory，由 `currentView` 承载 | 作为工作台标签或底部 SQL/Query 面板保留 |
| 前端类型 | `apps/frontend/types.ts` | 已有 `CommandType`、`OperationNode`、`SessionState`；尚无 WorkflowDocument/canvas 类型 | 本期新增画布、连接、panel、run history 类型 |
| Mock API | `apps/frontend/utils/api.ts` | 含 `MOCK_DATASETS`、`MOCK_SESSIONS`、`MOCK_SESSION_STATES`、`buildMockDiagnostics`、`executeMockLogic` | Mock 模式需透传新增 state 字段，维持演示与单测 |
| 前端测试 | `apps/frontend/tests` | Vitest 单测（`sqlParser.*`、`commandHelpers`、`mockEngine`）、`tests/ui`、`tests/e2e`（Playwright） | 新增适配器、画布、面板和迁移测试 |
| Tauri | `apps/frontend/src-tauri` | `tauri.conf.json`、`Cargo.toml`、`src`、`icons` | 工作台不能破坏 desktop build |
| 后端入口 | `apps/backend/main.py` | FastAPI routes：见 6.7 实测路由表 | 增加 workflow 校验/诊断时保持旧 API 兼容 |
| 后端模型 | `apps/backend/models.py` | `ExecuteRequest` 仍以 `sessionId`+`tree`+`targetNodeId`（+`targetCommandId`/`viewId`/分页）为核心 | 初期无需要求执行引擎直接消费完整 DAG |
| 执行引擎 | `apps/backend/engine.py` | `_find_path_to_node(root, target)` 求 root→target 路径，按 path 顺序 apply commands；multi_table 子执行走 `viewId` | 本期通过 graph-to-tree 或 canvas target 映射适配 |
| 后端存储 | `apps/backend/storage.py` | `save_state` 已透传任意 extra key 到 `state.json`，`sqlHistory` 独立文件，`datasets` 动态附加 | **新字段已可持久化，本期补测试即可** |
| 后端测试 | `apps/backend/test_*.py` | API、执行、SQL、存储等测试较完整 | 新增 workflow state、validate、diagnostics、run history 测试 |
| 后端数据 | `apps/backend/test_data`、`apps/backend/test_fixtures` | 测试数据和 fixture，含 `test_data/test_sessions/sess_*` | 旧 session 迁移测试以该路径为准 |
| Docker | `apps/backend/Dockerfile`、`apps/backend/docker-compose.yml`、`apps/backend/scripts/docker_*.sh` | 只打包 FastAPI 后端 | 工作台改造不能要求前端进入后端 Docker 镜像 |
| 参考目录 | `DataModelBuildeV2-main`、`knime-ui-releases-STS` | README 标记为 ignored reference/source directories | 可作参考，不作为交付路径或测试路径 |

### 1.7 角色及权限

| 角色 | 权限范围 | 数据范围 |
|------|---------|---------|
| 本地用户 | 创建/删除 session、导入/删除数据集、编辑 workflow、运行 SQL/节点 | 当前本机后端数据根目录内的 session |
| Mock 用户 | 在无后端模式下使用示例 session、示例 dataset、mock 执行 | 浏览器内存中的 mock session（`MOCK_SESSION_STATES`） |
| 开发/测试人员 | 切换后端地址、配置 session storage、运行诊断、执行测试 | 本地开发数据和测试数据 |

本期不实现企业级登录、RBAC、多人协作和云端隔离。

### 1.8 文档阅读对象

| 对象 | 关注内容 |
|------|---------|
| 产品 | 范围、非目标、里程碑、开放问题 |
| 前端 | 组件重组、状态模型、交互、测试 |
| 后端 | API 兼容、存储、执行、诊断、数据隔离 |
| 测试 | 验收标准、测试脚本、迁移路径、异常场景 |
| 发布 | Web/Tauri/Docker 构建边界 |

## 二、产品描述

### 2.1 需求描述

系统必须从当前“顶部视图切换 + 左侧 Operations/Datasets + 中央配置 + 右侧结果”的工作方式，改造成“顶部工具栏 + 左侧资源面板 + 中心节点画布 + 右侧节点配置 + 底部输出”的工作方式。

改造必须满足以下原则：

- 必须保留当前数据导入、数据源配置、命令编辑、执行、SQL 生成、SQL Studio、Data Viewer、session 管理、schema 编辑和诊断能力。
- 必须兼容现有 `SessionState`：`tree`、`datasets`、`sqlHistory`。
- 必须允许从只有 `tree` 的旧 session 自动生成画布布局。
- 必须保持 `/execute`、`/generate_sql`、`/query`、`/sessions/{session_id}/state` 等 API 向后兼容。
- 必须优先复用 `apps/frontend` 现有组件和 `apps/backend` 现有服务，不做大范围技术栈替换。
- 必须支持 Mock 模式和真实 FastAPI 后端两种运行方式。
- 必须保持 Web build 与 Tauri build 的交付可行性。

**本期执行模型约束（与 tree 结构对齐）**

执行 `tree` 是一棵以 `children` 表达下游关系的树：**parent 为上游、child 为下游**，引擎执行 `root → target` 的单一路径（`engine.py:_find_path_to_node`）。由此推导出本期画布的拓扑约束：

- 本期仅支持 tree-compatible 主输入链路，每个画布节点最多一条 `kind: "main"` 主输入连接。
- 等价于"tree 中每个节点最多一个 parent"，因此画布 **禁止 fan-in（多个上游汇入同一节点的主输入）**。Join、multi_table 等需要额外数据源的命令，其第二输入或子表来源通过右侧配置面板选择 dataset、source alias、linkId 或 node reference，**不通过多条画布主输入连接表达**。
- 因为 tree 中一个 parent 可以有多个 children，所以画布 **允许 fan-out（一个上游 output 连到多个下游节点的主输入）**，这是 tree-compatible 的合法分支。
- 完整 DAG、多输入端口执行、并行调度和跨分支物化延后到后续版本。

### 2.2 非目标

| 编号 | 非目标 | 说明 |
|------|--------|------|
| NG-01 | 不迁移为 Vue、Pinia 或 KNIME 技术栈 | 保持 React + TypeScript + Vite |
| NG-02 | 不复制 KNIME 源码 | 只参考信息架构和交互模式 |
| NG-03 | 不替换 FastAPI/DuckDB 后端 | 保留 Python 后端和当前执行能力 |
| NG-04 | 不一次性重写为完整 DAG 执行引擎 | 初期以 graph-to-tree 适配现有 engine |
| NG-05 | 不删除 SQL Studio 或 Data Viewer | 作为工作台内标签、面板或独立视图保留 |
| NG-06 | 不删除现有 CommandEditor 能力 | 迁移或嵌入到右侧配置面板 |
| NG-07 | 不要求历史 session 手动迁移 | 旧数据必须自动兼容 |
| NG-08 | 不实现企业级 RBAC 和账号体系 | 当前仍按本地 session 隔离 |
| NG-09 | 不实现云端协作、发布、版本管理或 KNIME Hub 类能力 | 本期聚焦本地工作台 |
| NG-10 | 不交付完整 AI 助手 | 可预留入口，但不得阻塞主工作流 |
| NG-11 | 不实现复杂元节点、组件折叠和子工作流封装 | 仅预留数据结构扩展点 |
| NG-12 | 不强制引入 React Flow 等画布库 | 本期默认自研 HTML/SVG 画布，除非技术评审重新批准 |
| NG-13 | 不将前端打包进后端 Docker 镜像 | Docker 只覆盖 FastAPI 后端 |
| NG-14 | 不变更后端数据根目录安全模型 | `SESSION_STORAGE_DIR` 必须位于 `BACKEND_DATA_ROOT` 下 |
| NG-15 | 不为持久化 canvas 而重写后端 state 落盘 | `save_state` 已透传 extra key，本期不改其行为只补测试 |

### 2.3 主流程

```mermaid
flowchart TD
    A["打开 DataFlow Engine"] --> B["选择或创建 Session"]
    B --> C["进入面板式工作台"]
    C --> D["左侧 Explorer 导入或选择数据集"]
    D --> E["左侧 Nodes 搜索节点模板"]
    E --> F["点击或拖拽模板创建画布节点"]
    F --> G["连接主输入链路"]
    G --> H["选择节点"]
    H --> I["右侧配置命令参数"]
    I --> J{"配置校验通过"}
    J -->|否| K["节点和配置面板显示错误"]
    J -->|是| L["Run Node 或 Run All"]
    L --> M["底部输出面板显示 Data、SQL、Logs、Diagnostics"]
    M --> N["保存 Session 状态"]
```

### 2.4 子流程

**旧 session 打开流程**

```mermaid
flowchart TD
    A["加载 /sessions/{session_id}/state"] --> B{"state.canvas 是否存在"}
    B -->|是| C["使用已保存 canvas 和 panelState"]
    B -->|否| D["读取 state.tree"]
    D --> E["tree-to-canvas 自动布局"]
    E --> F["标记 migratedFromTreeAt"]
    F --> G["用户保存后写回 state.json"]
    C --> H["进入工作台"]
    G --> H
```

**节点运行流程**

```mermaid
flowchart TD
    A["选中画布节点"] --> B["读取 operationNodeId"]
    B --> C["从 WorkflowDocument 获取 tree"]
    C --> D["校验数据源和命令配置"]
    D --> E{"校验通过"}
    E -->|否| F["右侧和画布显示错误"]
    E -->|是| G["调用 /execute（tree + targetNodeId + viewId）"]
    G --> H["后端按 root→target path 执行"]
    H --> I["返回分页结果"]
    I --> J["底部 Data/Complex Data/Logs 更新"]
    J --> K["写入 runHistory"]
```

### 2.5 数据流图

```mermaid
flowchart LR
    U["用户"] --> FE["apps/frontend React 工作台"]
    FE --> MS["Mock API 层 utils/api.ts"]
    FE --> API["apps/backend FastAPI"]
    FE --> WD["WorkflowDocument 前端内存态"]
    WD --> API
    API --> ST["SessionStorage storage.py"]
    ST --> SJ["state.json (tree + canvas + panelState + runHistory)"]
    ST --> SH["sql_history.json"]
    ST --> DI["datasets.json / *.parquet"]
    API --> EN["ExecutionEngine engine.py"]
    EN --> DB["DuckDB database.db"]
    DI --> DB
    DB --> EN
    EN --> API
    API --> FE
    MS --> FE
```

### 2.6 工作流状态转换

```mermaid
stateDiagram-v2
    [*] --> 未选择Session
    未选择Session --> 空工作台 : 创建或选择Session
    空工作台 --> 草稿 : 导入数据或创建节点
    草稿 --> 配置中 : 选择节点
    配置中 --> 待校验 : 修改配置或连接
    待校验 --> 配置错误 : 校验失败
    待校验 --> 可执行 : 校验通过
    可执行 --> 执行中 : Run Node / Run All
    执行中 --> 已执行 : 执行成功
    执行中 --> 执行失败 : 后端或数据错误
    已执行 --> 配置中 : 继续编辑
    执行失败 --> 配置中 : 修复问题
```

### 2.7 产品框架

```mermaid
flowchart TB
    App["App.tsx"]
    App --> Shell["WorkflowShell"]
    Shell --> Toolbar["WorkflowToolbar"]
    Shell --> Left["IconSidebar + LeftPanel"]
    Shell --> Canvas["WorkflowCanvas"]
    Shell --> Right["NodeConfigPanel"]
    Shell --> Bottom["NodeOutputPanel"]

    Left --> Info["Info"]
    Left --> Nodes["Node Repository"]
    Left --> Explorer["Explorer"]
    Left --> Monitor["Monitor"]

    Canvas --> CNode["WorkflowCanvasNode"]
    Canvas --> Edge["WorkflowConnection"]
    Canvas --> Menu["Context Menu"]

    Right --> CommandEditor["CommandEditor / StepOutline"]
    Right --> Validator["commandValidator"]
    Right --> SqlBuilder["SqlBuilderModal"]

    Bottom --> Data["DataPreview / ComplexDataPreview"]
    Bottom --> SQL["Generated SQL"]
    Bottom --> Logs["Run Logs"]
    Bottom --> Diagnostics["Session Diagnostics"]
```

### 2.8 功能清单

| 模块 | 功能 | 优先级 | 说明 |
|------|------|--------|------|
| 工作台外壳 | Toolbar、LeftPanel、Canvas、RightPanel、BottomPanel | P0 | 新默认工作区 |
| 节点资源库 | 模板搜索、分类、点击/拖拽创建 | P0 | 覆盖全部 CommandType |
| 工作流画布 | 节点渲染、主连接、选择、拖拽、缩放、删除 | P0 | 本期 tree-compatible，允许 fan-out 禁止 fan-in |
| 节点配置 | 复用 CommandEditor、StepOutline、SQL Builder | P0 | 支持多命令节点 |
| 命令校验 | 统一 validator，Run 前阻断 | P0 | 主编辑器与 SQL Builder 一致 |
| 底部输出 | Data、Complex Data、SQL、Logs、Diagnostics、History | P0 | 替代当前右侧结果为主输出 |
| Session 持久化 | 保存 canvas、panelState、selection、runHistory | P0 | 复用现有 state 透传，保留 tree 和 sqlHistory |
| 迁移兼容 | tree-to-canvas、canvas-to-tree | P0 | 旧 session 自动打开 |
| SQL Studio | 独立 SQL 查询、history、结果浏览 | P0 | 不回退 |
| Data Viewer | 数据集查看、schema 编辑、删除 | P1 | Explorer 与 Data Viewer 复用 |
| Tauri | 桌面构建 | P1 | 工作台布局适配桌面窗口 |
| Docker | 后端 Docker 构建与 compose | P1 | 不包含前端 |

## 三、全局规则

### 3.1 布局规则

| 区域 | 规则 |
|------|------|
| 顶部工具栏 | 固定顶部，高度接近当前 `TopBar`，承载 session、运行、保存、视图、设置、后端状态 |
| 左侧图标栏 | 使用图标按钮切换 Info、Nodes、Explorer、Monitor，必须有 tooltip 和 active 态 |
| 左侧展开面板 | 默认宽度 320px，范围 260px 到 480px，可折叠和调整 |
| 中心画布 | 占据剩余空间，支持平移、缩放、fit view、空状态创建入口 |
| 右侧配置面板 | 默认宽度 420px，范围 360px 到 560px，选中节点后显示配置 |
| 底部输出面板 | 默认高度 300px，范围 180px 到 480px，运行后自动展开 |
| 移动端 | 不要求完整生产力编辑，但关键导航、查看和关闭操作不可遮挡 |

### 3.2 全局异常处理

| 异常场景 | 处理方式 | 提示文案要求 |
|---------|----------|-------------|
| 未选择 session | 禁用导入、运行、保存等操作 | 提示先创建或选择 session |
| 后端离线 | 顶部状态显示 offline，真实后端操作给出失败原因 | 显示当前 baseUrl |
| Mock 模式 | 顶部显示 Mock Server | 明确当前为演示数据 |
| 缺数据源 | 节点状态 warning/error，Run 前阻断 | 指出缺少的 source 命令或 dataset |
| 字段不存在 | 配置字段内联错误，节点显示 error | 指出字段名和命令类型 |
| 循环连接 | 创建连接时阻止，保存/运行前再次校验 | 提示 workflow 不能形成循环 |
| 重复主输入 / fan-in | 阻止第二条 main 输入连接 | 提示每个节点本期仅支持一个主输入（不支持多入汇聚） |
| 执行失败 | 底部 Logs 自动激活 | 显示后端错误摘要、nodeId、commandId |
| 旧 session 迁移失败 | 进入 tree 兼容模式或显示迁移诊断 | 不允许静默丢失 tree |
| 数据集被删除 | 相关节点显示 unresolved source | 指出缺失 dataset 名称 |

### 3.3 全局交互

| 场景 | 交互方式 |
|------|---------|
| 单击节点 | 选中节点，右侧面板显示配置 |
| 双击节点 | 展开右侧配置面板并聚焦主要配置区 |
| 拖拽节点模板到画布 | 创建对应节点并自动选中 |
| 点击节点模板 | 在画布可见区域创建节点，适配不便拖拽的环境 |
| 从输出端口拖到输入端口 | 创建 `kind: "main"` 连接并触发校验（拒绝 fan-in 与循环） |
| 删除节点 | 删除节点和相关连接，支持撤销 |
| 运行节点 | 调用现有 `/execute`，底部显示结果 |
| 生成 SQL | 调用 `/generate_sql`，底部 SQL tab 显示 |
| 保存 | 保存 tree、canvas、panelState、selectedObjectIds、runHistory、sqlHistory |
| 切换 SQL Studio/Data Viewer | 复用现有 `currentView`，不丢失画布选择和未保存提示 |

### 3.4 兼容规则

| 规则 | 要求 |
|------|------|
| 旧 `SessionState` | 只有 `tree` 时必须可打开 |
| 新 WorkflowDocument | 必须包含可执行 tree，不能只存 canvas |
| `datasets` | 前端 state 可持有，后端 `GET state` 动态附加，不写入 `state.json` |
| `sqlHistory` | 继续由后端单独保存到 `sql_history.json` |
| 额外字段 | `canvas`、`panelState`、`selectedObjectIds`、`runHistory`、`migratedFromTreeAt` 等由 `save_state` 透传写入 `state.json`（现有能力） |
| Mock 模式 | `MOCK_SESSION_STATES` 为内存 dict，新增字段天然透传；需补 mock 诊断对新字段的最小处理 |

### 3.5 命令校验规则

系统应新增共享 `commandValidator`，供主编辑器、SQL Builder、Run 前校验和节点状态展示复用。

| 命令类型 | P0 校验 |
|----------|---------|
| source | `mainTable` 必填，dataset 存在，alias 不与已有 source 冲突 |
| filter | `filterRoot` 存在且条件字段可解析，变量引用存在 |
| join | target 必填，join type 有效，ON 条件可解析 |
| transform | 至少一个 mapping，expression 和 outputField 必填 |
| group | groupBy 或 aggregations 至少一项有效，having 引用已有 metric alias |
| sort | 至少一个排序字段，字段可解析，方向有效 |
| pivot | 透视所需 index/columns/values 配置有效；若后端未完整支持则标记限制 |
| view | view fields、sort fields、limit 类型有效，`viewLimit=0` 不得丢失 |
| save | field/value 或目标配置有效，变量名/数据集名合法 |
| multi_table | 必须位于 Operation Stack 末尾，子表 table 和关联条件有效 |
| export | 导出目标/格式有效 |
| custom | 显示风险提示，执行失败要返回明确错误 |
| define_variable | variableName 必填，类型和值匹配 |

## 四、功能需求

### 4.1 面板式工作台外壳

#### 4.1.1 描述

系统必须新建或重组 `WorkflowShell`，将当前 `TopBar`、`Sidebar`、`Workspace` 的能力迁移为固定工作台布局。初期可以在 `App.tsx` 中保留现有状态容器，并复用现有 `currentView`（`workflow`/`sql`/`data`）作为视图切换基座，逐步拆分 workflow 相关状态。

#### 4.1.2 用户故事

作为数据分析人员，我希望在同一个工作台中看到节点资源、画布、配置和输出，以便搭建复杂流程时不频繁切换视图。

#### 4.1.3 前置条件

| 类型 | 条件 |
|------|------|
| 数据依赖 | 已创建或选择 session |
| 技术依赖 | `apps/frontend` 可通过 `npm run test:frontend` |
| 兼容依赖 | 当前 `currentView` 的 workflow/sql/data 能力保留 |

#### 4.1.4 后置条件

- 默认 workflow 视图显示面板式工作台。
- SQL Studio 和 Data Viewer 仍可通过 toolbar 或标签进入（复用 `currentView`）。
- 面板尺寸、折叠、激活 tab 可保存和恢复。

#### 4.1.5 界面及交互

| 元素 | 类型 | 必填 | 默认值 | 校验规则 | 操作反馈 |
|------|------|------|--------|---------|---------|
| WorkflowToolbar | 顶部工具栏 | 是 | 显示 | 按 session/backend/selection 控制按钮 | tooltip、disabled 态 |
| IconSidebar | 图标导航 | 是 | Explorer 或 Nodes 激活 | 单一主 tab 激活 | active 高亮 |
| WorkflowCanvas | 中心画布 | 是 | 空或迁移布局 | 节点可达，画布非空白 | 平移缩放 |
| NodeConfigPanel | 右侧配置 | 是 | 未选中为空状态 | 选中节点必须有配置或摘要 | 内联校验 |
| NodeOutputPanel | 底部输出 | 是 | 折叠或 Ready | 有运行结果自动展开 | tab 切换 |

### 4.2 左侧资源面板

#### 4.2.1 描述

左侧面板必须从当前 Operations/Datasets 两段式侧栏演进为图标 tab 模式，至少包含 Info、Nodes、Explorer、Monitor。

#### 4.2.2 子功能

| 子功能 | 说明 | 复用/新增 |
|--------|------|-----------|
| Info | 展示选中节点、连接或画布摘要，包含错误、输入输出、字段和帮助 | 新增 |
| Nodes | 节点模板搜索、分类、描述、点击/拖拽创建 | 新增 |
| Explorer | session、datasets、imports、schema、导入、删除 | 复用 `Sidebar`、`DataImportModal`、`DatasetSchemaModal` |
| Monitor | 运行历史、状态、耗时、行数、错误 | 新增，后端可增量支持 |

#### 4.2.3 验收样例

| 场景 | 验收条件 |
|------|----------|
| 无 session | Explorer 显示创建 session 提示，导入按钮禁用 |
| 有 dataset | Explorer 显示 dataset 名称、字段数、行数，可打开 schema |
| 搜索 Filter | Nodes 面板只显示匹配模板或相关分类 |
| 选中错误节点 | Info 面板显示错误摘要和修复入口 |

### 4.3 节点资源库

#### 4.3.1 描述

系统必须把现有 `CommandType` 能力转化为可搜索、可创建的节点模板。一个模板创建一个默认 `OperationNode`（`type: 'operation'`、`enabled: true`、含一个默认 Command 与合理的 `operationType`）；后续可在右侧配置面板增加更多 Command。

#### 4.3.2 节点模板

下表共 14 个模板入口：13 个对应 `CommandType`，外加 1 个非 CommandType 的 SQL Query（走 `/query`，不新增 `query` 命令类型）。

| 分类 | 节点模板 | 映射 CommandType | 说明 |
|------|----------|------------------|------|
| Input | Data Source | `source` | 选择已有 dataset 或导入数据 |
| Prepare | Filter | `filter` | 条件过滤 |
| Prepare | Sort | `sort` | 排序 |
| Prepare | Transform | `transform` | 字段转换 |
| Combine | Join | `join` | 连接 dataset 或节点结果，第二输入经配置表达（非画布主连接） |
| Aggregate | Group | `group` | 分组聚合 |
| Reshape | Pivot | `pivot` | 透视表，若后端未完整支持则标记限制 |
| Output | View | `view` | 字段选择、distinct、排序、limit |
| Output | Export | `export` | 导出结果 |
| Output | Multi-Table | `multi_table` | 多表/复杂预览，必须位于 stack 末尾 |
| Setup | Save | `save` | 保存变量或中间结果，按现有语义对齐 |
| Setup | Define Variable | `define_variable` | 定义变量 |
| Advanced | Custom | `custom` | 自定义 SQL/Python 片段，需风险提示 |
| Advanced | SQL Query | 非 CommandType，经 `/query` | 保留 SQL Studio 能力，不新增 `query` 命令类型 |

### 4.4 中心工作流画布

#### 4.4.1 描述

画布必须支持节点渲染、连接、选择、拖拽、缩放、平移、删除、自动布局和上下文菜单。画布状态持久化在 `WorkflowDocument.canvas`。

#### 4.4.2 tree↔canvas 映射方向（关键设计）

执行 `tree` 以 `children` 表达下游：parent 为上游、child 为下游。canvas 连接以 `sourceNodeId → targetNodeId` 表达数据流向（上游 output → 下游 input）。两者必须按下表严格对应，避免方向写反：

| tree 概念 | canvas 概念 | 方向规则 |
|-----------|-------------|----------|
| `parent` OperationNode | 连接 `sourceNodeId` 对应节点 | parent = 上游 = 连接来源 |
| `child` OperationNode | 连接 `targetNodeId` 对应节点 | child = 下游 = 连接目标 |
| `parent.children = [c1, c2]` | 一个 source 连到 c1、c2 两个 target | **fan-out 允许**（tree 一对多 children） |
| 节点最多一个 parent | 节点最多一条 main 输入 | **fan-in 禁止**（tree 单 parent） |
| `root`（setup/虚根） | 不渲染为画布节点 | 迁移时 root 不计入 canvas 节点数 |

#### 4.4.3 数据兼容规则

| 规则 | 说明 |
|------|------|
| 旧 session | 无 canvas 时从 tree 生成（非 root 节点逐一映射为 canvas 节点，children 边映射为 main 连接） |
| tree 保留 | canvas 操作必须更新可执行 tree（canvas-to-tree 同步） |
| 主输入链路 | 每个节点最多一条 `kind: "main"` 输入（fan-in 禁止，fan-out 允许） |
| 坐标持久化 | 保存后刷新坐标不重新随机生成 |
| 禁止循环 | 创建连接、保存、运行前都要校验 |
| 自动布局 | 对旧 tree 和用户手动触发都可用 |

#### 4.4.4 画布交互

| 操作 | 要求 |
|------|------|
| 移动节点 | 坐标更新到 canvas，撤销可恢复 |
| 创建连接 | 输出端口到输入端口，失败给出原因（循环/fan-in/未知端口） |
| 删除节点 | 删除相关连接，tree 中对应节点同步移除并重接子节点到合理上游或断开 |
| duplicate | 复制节点配置并生成新 id（canvas id 与 operationNodeId 均新生成） |
| run | 执行选中节点（`/execute` 以该节点为 targetNodeId） |
| view SQL | 生成选中节点或命令 SQL |
| fit view | 所有节点进入可视区域 |

### 4.5 右侧节点配置面板

#### 4.5.1 描述

右侧配置面板必须承载当前 `CommandEditor` 的核心能力，并根据选中节点显示基础信息、Operation Stack、命令表单、校验结果、SQL Builder 和运行入口。

本期粒度约束：一个画布节点对应一个 `OperationNode`，该 OperationNode 可包含多个 Command。`WorkflowCanvasNode.operationNodeId` 与 `OperationNode.id` 一对一。

#### 4.5.2 配置内容

| 节点类型 | 配置内容 | 复用/新增 |
|----------|----------|-----------|
| Data Source | dataset、alias、linkId、note、schema 快捷入口 | 复用 + 校验 |
| Filter | filterRoot、变量插入、条件组 | 复用 `FilterGroupEditor` |
| Join | target、join type、ON builder、suffix | 复用并强化校验 |
| Transform | mappings、simple/python 模式、outputField | 复用 |
| Group | groupByFields、aggregations、having、outputTableName | 复用 |
| View | viewFields、distinct、viewSorts、viewLimit | 复用，保留 limit 0 |
| Multi-Table | subTables、onConditionGroup | 复用 `SubTableConditionGroupEditor` |
| Save | field、distinct、value 或保存目标 | 复用并澄清语义 |
| Define Variable | variableName、variableType、variableValue | 复用 `VariableInserter`/`VariableSuggestionInput` |
| Custom/SQL | SQL/Python 文本、风险提示、执行限制 | 复用 + 后端错误展示 |

#### 4.5.3 SQL Builder 要求

- SQL Builder（`SqlBuilderModal` + `sqlParser`）必须继续支持导入 SQL 后生成可编辑命令。
- Apply 前必须通过共享 `commandValidator`。
- warnings 必须可定位到命令或字段。
- 支持的 round-trip 子集必须在文档和测试中标明（现有 `tests/sqlParser.*` 覆盖范围为基线）。

### 4.6 底部输出面板

#### 4.6.1 描述

底部输出面板集中展示选中节点或最近执行节点的结果、SQL、日志、诊断和历史。当前 `Workspace` 右侧结果面板能力应迁移到底部。

#### 4.6.2 输出标签

| 标签 | 内容 | 数据来源 |
|------|------|----------|
| Data | 普通执行结果、分页、列信息 | `/execute`（`viewId="main"`），复用 `DataPreview` |
| Complex Data | multi_table 子表结果 | `/execute`（`viewId=` 子表 ID），复用 `ComplexDataPreview` |
| SQL | 当前命令生成 SQL | `/generate_sql` |
| Logs | 本次运行节点、命令、耗时、行数、错误 | 前端运行上下文 + 后端响应 |
| Diagnostics | session、数据源、节点、连接、字段诊断 | `/sessions/{session_id}/diagnostics`，后续增强 |
| History | SQL history 与 workflow run history | `sqlHistory` + `runHistory` |

### 4.7 顶部工具栏

#### 4.7.1 描述

顶部工具栏必须从当前 `TopBar` 重组，保留 session 管理、视图切换、后端状态、全局设置和 session 设置，同时新增工作台操作。

#### 4.7.2 工具栏按钮

| 按钮 | 操作 | 状态规则 |
|------|------|----------|
| Session | 创建、选择、删除、设置 session | 始终显示，删除在 mock 模式隐藏或禁用 |
| Save | 保存 WorkflowDocument | 有 session 时可用 |
| Run Node | 运行选中节点 | 单选可执行节点且校验通过 |
| Run All | 运行主流程 | 工作流校验通过，范围见开放问题 OQ-01 |
| Stop | 中断执行 | 本期可预留，若无后端支持需置灰 |
| Undo/Redo | 撤销/重做画布和配置变更 | 有历史栈时可用 |
| Zoom In/Out/Fit | 画布缩放 | 画布加载后可用 |
| Import Data | 打开 `DataImportModal` | 有 session 时可用 |
| SQL Studio | 切到 `currentView='sql'` | 有 session 时可用 |
| Data Viewer | 切到 `currentView='data'` | 有 session 时可用 |
| Diagnostics | 打开诊断（`SessionDiagnosticsModal`） | 有 session 时可用 |
| Settings | 打开全局设置（`SettingsModal`） | 始终可用 |
| AI | 预留入口 | 本期非交付，置灰或隐藏均可 |

### 4.8 SQL Studio 与 Data Viewer

#### 4.8.1 描述

SQL Studio（`currentView='sql'`，`SqlEditor`）和 Data Viewer（`currentView='data'`，`DataBrowser`）是当前产品的核心能力，由现有 `currentView` 承载，不得因工作台改造被删除或降级。

#### 4.8.2 要求

- SQL Studio 继续通过 `/query` 执行 DuckDB SQL，Mock 模式保留基础解析能力。
- SQL history 继续由 `sqlHistory` 维护，后端保存到 `sql_history.json`。
- Data Viewer 可从 Explorer、Toolbar 或 dataset 点击进入（现有 `onOpenTableInSql`/`onOpenTableInData` 行为保留）。
- 从 dataset 打开 SQL Studio 时应保留当前 `targetSqlTable` 行为。
- SQL Studio 与画布之间切换不丢失选中节点、panel 状态和未保存提示。

### 4.9 后端执行与持久化

#### 4.9.1 描述

后端必须在兼容现有 API 的基础上支持新工作流字段保存、图校验、诊断增强和 run history。**state 持久化已由 `save_state` 透传支持**，本期后端工作聚焦校验/诊断/测试。初期执行仍通过 `ExecuteRequest.tree` 与 `targetNodeId`（及 `viewId`）完成。

#### 4.9.2 当前后端事实（实测）

| 事实 | 说明（依据） |
|------|------|
| state API | `POST /sessions/{session_id}/state` 接收 raw dict（`main.py:240`） |
| state 落盘 | `save_state` 写 `tree` + **遍历 state 透传除 `tree`/`datasets`/`sqlHistory` 外所有 key** 到 `state.json` |
| state 回读 | `get_session_state` 读回 `state.json` 全部字段、附加 `sqlHistory`、动态附加 `datasets` |
| datasets | 不写入 `state.json`，由 `list_datasets` 动态附加到 GET state |
| sqlHistory | 单独保存到 `sql_history.json` |
| ExecuteRequest | 要求 `sessionId`（alias）、`tree`、`targetNodeId`；含 `targetCommandId`/`includeCommandMeta`/`page`/`pageSize`/`viewId` |
| engine | `_find_path_to_node` 求 root→target 路径，按 path 顺序 apply commands；multi_table 子执行走 `viewId` |
| diagnostics | 现有 report 字段：`sessionId`、`generatedAt`、`sources`、`sourceMap`、`datasets`、`operations`、`dataSourceResolution`、`warnings` |

#### 4.9.3 后端新增/增强

| 能力 | 要求 | 优先级 |
|------|------|--------|
| workflow state 透传测试 | **验证现有透传**：POST `{tree, canvas, panelState, selectedObjectIds, runHistory}` 后 GET 完整返回 | P0（测试，无需改持久化代码） |
| workflow validate | 校验循环、断连、fan-in（重复主输入）、未知节点、缺数据源 | P0 |
| diagnostics 增强 | 在现有 report 上 additive 增加 canvas 节点、连接、迁移状态、命令校验摘要 | P1 |
| run history | 刷新后仍可查看最近运行记录（随 state 持久化或独立文件） | P1 |
| execute canvas target | 支持前端传 canvas node 后映射到 operationNodeId | P1（默认前端映射） |
| graph-to-tree 服务 | 如前端适配不足，可后端提供 main 链路转换 | P2 |

### 4.10 迁移与兼容

#### 4.10.1 描述

历史 session 必须可打开。没有 canvas 的 session，前端必须从 tree 自动生成布局，并在保存后写入 canvas（经现有 `save_state` 透传落盘）。

#### 4.10.2 迁移规则

| 场景 | 处理方式 | 检查点 |
|------|----------|--------|
| 只有 tree | 自动生成 canvas（children 边 → main 连接，方向见 4.4.2） | 非 root OperationNode 数量与 canvas nodes 一致 |
| 多 command 节点 | 显示 Operation Stack | 命令顺序不变 |
| setup 节点 | 映射为 Data Setup 或 Source 类节点 | 下游主链路正确 |
| 缺 dataset | 节点 unresolved，不阻止打开 | Explorer 和 Info 有提示 |
| 保存后再打开 | 使用已保存 canvas | 坐标、缩放、面板状态恢复 |
| 导入 operations JSON | 支持旧 tree payload（如 `test_data/.../operations_*.json`） | 导入后可生成 canvas |

### 4.11 构建、桌面端和后端 Docker

#### 4.11.1 Web 与桌面

- Web 构建使用 `npm run build:web` 或 `npm run build`，实际调用 `scripts/build_web.sh`（内部 `tsc && vite build`）。
- Tauri 桌面构建使用 `npm run build:tauri`，实际调用 `scripts/build_tauri.sh`（内部 `tauri build`，配置在 `apps/frontend/src-tauri`）。
- 工作台布局不得依赖浏览器窗口特性而导致 Tauri WebView 不可用。

#### 4.11.2 后端 Docker

- Docker 构建使用 `npm run docker:build`，实际进入 `apps/backend` 调用 `scripts/docker_build_backend.sh`。
- Compose 使用 `npm run docker:compose:up` 和 `npm run docker:compose:down`。
- 后端容器只包含 FastAPI 后端，不要求打包前端静态资源。
- Docker volume 必须遵守 `/app/backend/data` 和 `/app/backend/logs` 的数据边界。

## 五、逐项工作检查清单

### 5.1 基线与设计

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| RD-01 | [ ] 待检查 | 产品/前端 | 确认当前 monorepo 结构和旧参考目录边界 | PRD、README、任务文档路径一致 |
| RD-02 | [ ] 待检查 | 产品/前端 | 梳理 `TopBar`、`Sidebar`、`Workspace` 到工作台布局的迁移方案 | 每个现有入口有新位置 |
| RD-03 | [ ] 待检查 | 产品/后端 | 梳理现有 session、execute、query、generate_sql、diagnostics API | API 复用/新增边界明确 |
| RD-04 | [ ] 待检查 | 产品/测试 | 建立 P0 验收矩阵 | 每个 P0 模块有自动化或手工断言 |
| RD-05 | [ ] 待检查 | 产品/发布 | 确认 Web、Tauri、Docker 三类构建边界 | 三类构建命令在 PRD 中明确 |
| RD-06 | [ ] 待检查 | 产品/后端 | 确认 state 透传现状，避免重复实现持久化 | 文档与代码一致，后端 state 任务标注为"测试" |

### 5.2 数据模型与状态管理

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| DM-01 | [ ] 待检查 | 前端 | 在 `types.ts` 新增 WorkflowDocument、WorkflowCanvasState、WorkflowCanvasNode、WorkflowConnection、WorkflowPanelState、WorkflowRunHistoryItem | `tsc --noEmit` 通过 |
| DM-02 | [ ] 待检查 | 前端 | 保留现有 OperationNode、Command、SessionState 兼容 | 现有 CommandEditor 测试不回退 |
| DM-03 | [ ] 待检查 | 前端 | 实现 tree-to-canvas 适配器（含方向 4.4.2） | 3 个非 root 节点生成 3 个 canvas 节点和 2 条 main 连接，source/target 方向正确 |
| DM-04 | [ ] 待检查 | 前端 | 实现 canvas-to-tree 或同步更新策略 | 画布新增 filter 后 tree 有对应 OperationNode 且 parent/child 正确 |
| DM-05 | [ ] 待检查 | 前端 | 保存 panelState、viewport、selection | 刷新后恢复 tab、宽度、高度、缩放 |
| DM-06 | [ ] 待检查 | 后端 | 为现有 state 额外字段透传补保存读取测试 | POST `{tree, canvas, panelState, runHistory}` 后 GET 完整返回（无需改 `save_state`） |
| DM-07 | [ ] 待检查 | 前端 | 引入节点状态模型 | idle、dirty、running、success、error、disabled 有样式 |
| DM-08 | [ ] 待检查 | 前端 | 引入 undo/redo 状态栈 | 新增、移动、删除、连线可撤销 |
| DM-09 | [ ] 待检查 | 前端 | 新增共享 commandValidator | 主编辑器、SQL Builder、Run 前结果一致 |

### 5.3 工作台外壳和布局

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| UI-01 | [ ] 待检查 | 前端 | 新建 `WorkflowShell` 或等价工作台容器 | 页面结构含 toolbar/left/canvas/right/bottom |
| UI-02 | [ ] 待检查 | 前端 | 重组 `App.tsx` workflow 状态 | session、tree、canvas、panel、preview 边界清晰 |
| UI-03 | [ ] 待检查 | 前端 | 重组 `TopBar` 为 `WorkflowToolbar` | session、settings、backend status、view switch 不丢 |
| UI-04 | [ ] 待检查 | 前端 | 实现左侧图标导航 | icon 有 tooltip、active、键盘可达 |
| UI-05 | [ ] 待检查 | 前端 | 实现右侧配置 SplitPanel | 宽度可调整，关闭后可重新打开 |
| UI-06 | [ ] 待检查 | 前端 | 实现底部输出 SplitPanel | 运行后自动展开 |
| UI-07 | [ ] 待检查 | 前端 | 响应式检查 | 1366x768、1440x900、移动端无关键重叠 |
| UI-08 | [ ] 待检查 | 前端 | Tauri WebView 检查 | 桌面窗口缩放后布局仍可用 |

### 5.4 左侧 Info / Nodes / Explorer / Monitor

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| LP-01 | [ ] 待检查 | 前端 | 实现 Info 面板 | 空画布、节点、连接显示不同摘要 |
| LP-02 | [ ] 待检查 | 前端 | Info 显示校验错误 | 缺字段、缺数据源可定位 |
| LP-03 | [ ] 待检查 | 前端 | 实现 Nodes 搜索 | 按名称、分类、CommandType 搜索 |
| LP-04 | [ ] 待检查 | 前端 | 实现模板分类 | Input、Prepare、Combine、Aggregate、Reshape、Output、Setup、Advanced |
| LP-05 | [ ] 待检查 | 前端 | 点击/拖拽模板创建节点 | 新节点被选中并显示配置 |
| LP-06 | [ ] 待检查 | 前端 | Explorer 复用数据集能力 | 导入、删除、schema 编辑不回退 |
| LP-07 | [ ] 待检查 | 前端/后端 | Monitor 显示运行历史 | 节点名、状态、耗时、行数、错误可见 |

### 5.5 中心画布

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| CV-01 | [ ] 待检查 | 前端 | 实现基础画布渲染 | 节点、连接、空状态均可见 |
| CV-02 | [ ] 待检查 | 前端 | 实现节点组件 | 名称、类型、状态、端口、错误标记清晰 |
| CV-03 | [ ] 待检查 | 前端 | 实现连接线组件 | 方向、选中态、错误态清晰 |
| CV-04 | [ ] 待检查 | 前端 | 节点拖拽移动 | 坐标保存，拖拽不误触配置 |
| CV-05 | [ ] 待检查 | 前端 | 平移、缩放、fit view | 鼠标和工具栏均可操作 |
| CV-06 | [ ] 待检查 | 前端 | 单选和多选 | 单选打开配置，多选显示摘要 |
| CV-07 | [ ] 待检查 | 前端 | 创建 main 连接 | 输出端口拖到输入端口可连线，方向正确 |
| CV-08 | [ ] 待检查 | 前端 | 连接合法性校验 | 阻止循环、fan-in（重复主输入）、未知端口；允许 fan-out |
| CV-09 | [ ] 待检查 | 前端 | 删除和撤销 | 删除节点后相关连接移除，undo 可恢复 |
| CV-10 | [ ] 待检查 | 前端 | 上下文菜单 | run、configure、delete、duplicate、view SQL 可用 |
| CV-11 | [ ] 待检查 | 前端 | 自动布局 | 旧 tree 迁移布局可读 |
| CV-12 | [ ] 待检查 | 前端 | 性能基线 | 100 节点下拖拽/缩放无明显卡顿 |

### 5.6 右侧节点配置

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| RC-01 | [ ] 待检查 | 前端 | 将 `CommandEditor` 嵌入 NodeConfigPanel | 现有命令配置可访问 |
| RC-02 | [ ] 待检查 | 前端 | 单命令节点显示简化配置 | 新建 Filter 直接显示 Filter 配置 |
| RC-03 | [ ] 待检查 | 前端 | 保留 Operation Stack | 多 command 节点顺序不变 |
| RC-04 | [ ] 待检查 | 前端 | 节点基础信息编辑 | name、enabled、operationType 可编辑或受控 |
| RC-05 | [ ] 待检查 | 前端 | 接入 commandValidator | 错误同时显示在表单和画布节点 |
| RC-06 | [ ] 待检查 | 前端/后端 | 生成 SQL 入口 | 当前命令 SQL 显示到底部 SQL tab |
| RC-07 | [ ] 待检查 | 前端 | SQL Builder Apply 阻断 | 不合法命令时 Apply 禁用 |
| RC-08 | [ ] 待检查 | 前端 | `multi_table` 末尾约束 | 拖拽或插入都不会形成中间 multi_table |
| RC-09 | [ ] 待检查 | 前端 | 未选中和多选状态 | 不显示错误的单节点表单 |

### 5.7 底部输出面板

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| OP-01 | [ ] 待检查 | 前端 | 新建 `NodeOutputPanel` | 输出从右侧迁移到底部 |
| OP-02 | [ ] 待检查 | 前端/后端复用 | Data tab 复用 `DataPreview` | 分页、列、行数正确 |
| OP-03 | [ ] 待检查 | 前端/后端复用 | Complex Data 复用 `ComplexDataPreview` | multi_table 子表可切换（`viewId`） |
| OP-04 | [ ] 待检查 | 前端/后端复用 | SQL tab 调用 `/generate_sql` | 错误时显示摘要 |
| OP-05 | [ ] 待检查 | 前端 | Logs tab 显示运行摘要 | 节点、命令、耗时、状态、行数 |
| OP-06 | [ ] 待检查 | 前端/后端 | Diagnostics tab 展示诊断 | `/sessions/{session_id}/diagnostics` 可触发 |
| OP-07 | [ ] 待检查 | 前端 | 成功/失败自动切 tab | 成功 Data，失败 Logs |
| OP-08 | [ ] 待检查 | 前端 | 折叠保留结果 | 重新展开结果不丢 |

### 5.8 后端 API 和执行

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| BE-01 | [ ] 待检查 | 后端测试 | 现有 state 透传补测试（非新功能） | `canvas`、`panelState`、`runHistory` 经 POST/GET 不丢 |
| BE-02 | [ ] 待检查 | 后端 | workflow validate API | 循环、断连、fan-in、缺数据源可识别 |
| BE-03 | [ ] 待检查 | 后端 | diagnostics additive 增强 | 现有 8 字段不变，新增 canvas/connection 诊断 |
| BE-04 | [ ] 待检查 | 后端 | `/execute` 保持旧请求兼容 | 现有 execute 测试全绿 |
| BE-05 | [ ] 待检查 | 后端 | `/generate_sql` 保持旧请求兼容 | 现有 SQL 生成测试全绿 |
| BE-06 | [ ] 待检查 | 后端 | `/query` SQL Studio 不回退 | SQL history 和分页行为正常 |
| BE-07 | [ ] 待检查 | 后端 | run history 持久化策略 | 刷新后 Monitor 仍有历史 |
| BE-08 | [ ] 待检查 | 后端 | 自定义 Python 安全复核 | 风险限制和错误测试明确 |
| BE-09 | [ ] 待检查 | 后端 | 数据隔离测试 | session storage 不能逃逸 data root（参考 `test_storage_internal_branches.py`） |

### 5.9 迁移、导入导出和构建

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| MG-01 | [ ] 待检查 | 前端 | 旧 session 自动生成画布 | 无 canvas 的 session 可打开 |
| MG-02 | [ ] 待检查 | 前端 | 导入 operations JSON 后生成画布 | 旧 tree payload 导入后可运行 |
| MG-03 | [ ] 待检查 | 前端/后端 | 保存后 `state.json` 含 canvas | 刷新不重新随机布局 |
| MG-04 | [ ] 待检查 | 前端 | 导出 workflow JSON 包含新结构 | 再导入不丢 canvas |
| MG-05 | [ ] 待检查 | 前端 | dataset 删除后节点 unresolved | 应用不崩溃 |
| BL-01 | [ ] 待检查 | 构建 | Web build | `npm run build:web` 通过 |
| BL-02 | [ ] 待检查 | 构建 | Tauri build | `npm run build:tauri` 通过或记录环境缺口 |
| BL-03 | [ ] 待检查 | 构建 | 后端 Docker build | `npm run docker:build` 通过或记录环境缺口 |

### 5.10 测试和质量

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| QA-01 | [ ] 待检查 | 前端单测 | tree/canvas 适配器测试 | tree-to-canvas、canvas-to-tree 覆盖，含方向断言 |
| QA-02 | [ ] 待检查 | 前端单测 | commandValidator 测试 | 每个 CommandType 有有效/无效样例 |
| QA-03 | [ ] 待检查 | 前端 UI | 面板状态测试 | 折叠、尺寸、tab 保存恢复 |
| QA-04 | [ ] 待检查 | 前端 UI | 节点创建和连接测试 | 模板创建、连线、删除、撤销、fan-in 被拒 |
| QA-05 | [ ] 待检查 | 前端 UI | 配置面板测试 | 修改配置能更新节点 commands |
| QA-06 | [ ] 待检查 | 后端测试 | workflow state 保存读取 | 新旧 state 兼容 |
| QA-07 | [ ] 待检查 | 后端测试 | workflow validate | 循环、断连、缺数据源、fan-in |
| QA-08 | [ ] 待检查 | 后端回归 | execute/generate_sql/query | 原有 API 行为不回退 |
| QA-09 | [ ] 待检查 | E2E | 完整流程 Playwright | 导入、创建节点、连接、配置、运行、查看结果 |
| QA-10 | [ ] 待检查 | E2E | 旧 session 迁移 | `apps/backend/test_data/test_sessions` 可加载 |
| QA-11 | [ ] 待检查 | 回归 | 根脚本前端测试 | `npm run test:frontend` 通过 |
| QA-12 | [ ] 待检查 | 回归 | 根脚本后端测试 | `npm run test:backend` 通过 |
| QA-13 | [ ] 待检查 | 回归 | CI 聚合测试 | `npm run test:ci` 通过 |

## 六、接口和数据字典

### 6.1 当前模型（实测）

**SessionState（前端 `types.ts`）**

| 字段名 | 类型 | 必填 | 当前说明 |
|--------|------|------|----------|
| tree | OperationNode | 是 | 当前执行和 UI 的核心操作树 |
| datasets | Dataset[] | 否 | 前端持有，后端 GET state 动态附加 |
| sqlHistory | SqlHistoryItem[] | 否 | SQL Studio 历史，后端单独保存 |

**OperationNode（`types.ts` / `models.py`）**

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | 节点 ID |
| type | `'operation'` | 是 | 节点类型标识 |
| operationType | string | 是（后端默认 `"process"`） | 操作语义类别（如 source/process） |
| name | string | 是 | 节点名 |
| enabled | boolean | 是 | 是否启用 |
| commands | Command[] | 是 | 命令列表，按 order 执行 |
| children | OperationNode[] | 否 | 下游子节点（parent→child = 上游→下游） |
| pageSize | number | 否 | 节点级分页大小 |

### 6.2 WorkflowDocument

| 字段名 | 类型 | 必填 | 说明 | 示例值 |
|--------|------|------|------|--------|
| workflowDocumentVersion | string | 是 | 工作流文档结构版本 | `"workflow-document-1"` |
| tree | OperationNode | 是 | 兼容执行引擎的操作树 | `{ id: "root" }` |
| canvas | WorkflowCanvasState | 是 | 节点、连接、viewport | `{ nodes: [], connections: [] }` |
| panelState | WorkflowPanelState | 否 | 面板尺寸、折叠、激活 tab | `{ leftTab: "nodes" }` |
| selectedObjectIds | string[] | 否 | 最近选择的节点或连接 | `["canvas_node_1"]` |
| runHistory | WorkflowRunHistoryItem[] | 否 | 工作流运行历史 | `[]` |
| migratedFromTreeAt | string | 否 | 自动从 tree 迁移的时间 | `"2026-06-06T00:00:00Z"` |

> 持久化说明：除 `tree` 走专门处理、`datasets`/`sqlHistory` 单独处理外，`canvas`、`panelState`、`selectedObjectIds`、`runHistory`、`migratedFromTreeAt` 均由现有 `save_state` 透传写入 `state.json`，由 `get_session_state` 原样读回，无需后端改造。

### 6.3 WorkflowCanvasState

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| nodes | WorkflowCanvasNode[] | 是 | 画布节点 |
| connections | WorkflowConnection[] | 是 | 画布连接 |
| viewport | WorkflowViewport | 是 | 缩放和平移 `{ x, y, zoom }` |
| layoutVersion | number | 否 | 自动布局版本 |

### 6.4 WorkflowCanvasNode

| 字段名 | 类型 | 必填 | 说明 | 示例值 |
|--------|------|------|------|--------|
| id | string | 是 | 画布节点 ID | `"canvas_node_1"` |
| operationNodeId | string | 是 | 对应 OperationNode.id（一对一） | `"op_123"` |
| templateId | string | 是 | 创建模板 ID | `"filter"` |
| x | number | 是 | 横坐标 | `240` |
| y | number | 是 | 纵坐标 | `120` |
| width | number | 否 | 节点宽度 | `180` |
| height | number | 否 | 节点高度 | `72` |
| state | WorkflowNodeStatus | 是 | 节点状态 | `"dirty"` |
| inputPorts | WorkflowPort[] | 否 | 输入端口 | `[]` |
| outputPorts | WorkflowPort[] | 否 | 输出端口 | `[]` |
| validation | WorkflowValidationIssue[] | 否 | 节点校验问题 | `[]` |

### 6.5 WorkflowConnection

| 字段名 | 类型 | 必填 | 说明 | 示例值 |
|--------|------|------|------|--------|
| id | string | 是 | 连接 ID | `"conn_1"` |
| sourceNodeId | string | 是 | 来源节点（= tree parent，上游） | `"node_a"` |
| sourcePortId | string | 是 | 来源端口 | `"out"` |
| targetNodeId | string | 是 | 目标节点（= tree child，下游） | `"node_b"` |
| targetPortId | string | 是 | 目标端口 | `"in"` |
| kind | string | 是 | 本期使用 `main`，预留 `reference`、`variable` | `"main"` |

### 6.6 WorkflowPanelState

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| leftTab | string | 否 | `info`、`nodes`、`explorer`、`monitor` |
| leftCollapsed | boolean | 否 | 左面板是否折叠 |
| leftWidth | number | 否 | 左面板宽度 |
| rightCollapsed | boolean | 否 | 右配置面板是否折叠 |
| rightWidth | number | 否 | 右配置面板宽度 |
| bottomCollapsed | boolean | 否 | 底部输出面板是否折叠 |
| bottomHeight | number | 否 | 底部输出高度 |
| bottomTab | string | 否 | `data`、`complex`、`sql`、`logs`、`diagnostics`、`history` |

### 6.7 API 现状与调整建议（实测路由）

实测 `main.py` 路由（节选与本期相关者）：`GET /sessions`、`POST /sessions`、`DELETE /sessions/{id}`、`GET /sessions/{id}/datasets`、`GET /sessions/{id}/imports`、`GET /sessions/{id}/datasets/{ds}/preview`、`DELETE /sessions/{id}/datasets/{ds}`、`POST /sessions/{id}/datasets/update`、`GET/POST /sessions/{id}/state`、`GET/POST /sessions/{id}/metadata`、`GET /sessions/{id}/diagnostics`、`POST /upload`、`POST /execute`、`POST /export`、`POST /generate_sql`、`POST /analyze`、`POST /query`、`GET /config/*`、`POST /config/session_storage/*`。

| API | 当前状态 | V1.3 要求 | 改动范围 |
|-----|----------|-----------|----------|
| `GET /sessions` | 已存在 | 保持 session 列表行为 | 后端回归 |
| `POST /sessions` | 已存在 | 创建后前端初始化 WorkflowDocument | 前端 |
| `GET /sessions/{id}/state` | 已存在 | 返回 tree、透传的 workflow 字段、sqlHistory、datasets | 后端测试 |
| `POST /sessions/{id}/state` | 已存在（已透传 extra key） | 保存 tree、canvas、panelState、runHistory 等 extra key | 后端测试（无需改持久化） |
| `GET /sessions/{id}/diagnostics` | 已存在（8 字段） | additive 增加 workflow/canvas 诊断 | 后端增强 |
| `POST /execute` | 已存在 | 保持 tree + targetNodeId + viewId 执行；前端负责 canvas→operation 映射 | 前端 + 后端回归 |
| `POST /generate_sql` | 已存在 | 支持从右侧配置和底部 SQL tab 调用 | 前端 + 后端回归 |
| `POST /query` | 已存在 | SQL Studio 不回退 | 前端 + 后端回归 |
| `POST /workflow/validate` | 建议新增 | 返回图结构、配置、数据源校验结果 | 后端 |
| `GET /workflow/node_templates` | 可选新增 | 模板需要后端动态提供时再实现（见 OQ-05） | 后端可选 |

### 6.8 后端存储布局（实测）

| 文件/目录 | 当前位置 | 说明 |
|-----------|----------|------|
| data root | `BACKEND_DATA_ROOT`（或 `DATA_ROOT`）或 `apps/backend/data` | 所有后端数据必须位于该根目录 |
| sessions dir | `SESSION_STORAGE_DIR` 或默认 sessions 子目录 | 经 `_ensure_under(DATA_ROOT, ...)` 解析在 data root 下 |
| metadata | `metadata.json` | session 名称和设置 |
| state | `state.json` | tree 与 canvas、panelState、selectedObjectIds、runHistory 等 extra key |
| sql history | `sql_history.json` | SQL Studio 历史 |
| import history | `import_history.json` | 导入记录 |
| dataset index | `datasets.json` | 数据集索引，不含 rows |
| dataset files | `datasets/*.parquet` | 上传数据物化文件 |
| database | `database.db` | DuckDB 数据库和视图 |
| schema overrides | `schema_overrides.json` | 用户编辑的字段类型 |

## 七、非功能需求

### 7.1 安全与合规

| 需求 | 说明 |
|------|------|
| 路径隔离 | `SESSION_STORAGE_DIR` 必须位于 `BACKEND_DATA_ROOT` 下（`_ensure_under`），禁止路径逃逸 |
| Session ID 校验 | 继续使用当前 session id 白名单规则 |
| SQL 风险 | SQL Studio 面向本地 DuckDB，错误必须返回明确，不暴露服务器内部路径细节 |
| Custom/Python 风险 | 必须显示风险提示；后端应复核执行限制和超时策略（见 OQ-02） |
| 上传文件 | 只允许支持格式，错误可解释，不覆盖无关 session 数据 |
| Docker 数据 | 容器 volume 仅映射后端 data/logs |

### 7.2 统计和日志

| 事件名 | 触发时机 | 属性 | 说明 |
|--------|----------|------|------|
| workflow_node_create | 创建节点 | templateId、sessionId、mode | 分析模板使用 |
| workflow_node_run | 运行节点 | nodeId、commandCount、status、durationMs、rowCount | Monitor 和质量分析 |
| workflow_validate | 校验工作流 | issueCount、issueTypes | 观察配置错误 |
| workflow_migrate | 旧 tree 迁移 canvas | nodeCount、connectionCount、success | 迁移质量 |
| sql_query_run | SQL Studio 执行 | status、durationMs、rowCount | 保持现有 history 语义 |
| backend_error | 后端错误 | endpoint、status、message | 诊断使用 |

本期可先以前端 runHistory 和后端日志实现，不要求引入独立埋点平台。

### 7.3 性能需求

| 指标 | 要求 |
|------|------|
| 首屏工作台 | 本地开发环境加载后 2 秒内显示基本 shell |
| 画布交互 | 100 个节点下拖拽、缩放无明显卡顿 |
| 保存 state | 常规 session 保存 P95 小于 500ms |
| 执行结果分页 | 保持当前 `/execute` 分页能力（`page`/`pageSize`），不一次性渲染全量结果 |
| SQL Studio | 保持当前 `/query` 分页和错误处理 |
| 大结果渲染 | DataPreview 不因大数据集 rows 缺省而崩溃 |

### 7.4 可用性和可访问性

| 需求 | 说明 |
|------|------|
| 键盘可达 | toolbar、tab、主要按钮可 tab 访问 |
| tooltip | 图标按钮必须有 title 或 tooltip |
| 状态清晰 | disabled、loading、error、success 明确可见 |
| 文本不重叠 | 桌面和移动常见视口无文本遮挡 |
| 空状态 | 空画布提供实际创建入口，不展示营销式介绍页 |

### 7.5 系统集成

| 对接系统 | 接口方向 | 协议 | 说明 |
|----------|----------|------|------|
| FastAPI 后端 | 前端调用 | HTTP JSON | session、dataset、execute、query、diagnostics |
| DuckDB | 后端调用 | Python library | SQL 查询和数据视图 |
| Parquet | 后端读写 | 文件 | 数据集持久化 |
| Tauri | 前端构建 | WebView + Rust shell | 桌面端交付 |
| Docker | 后端运行 | Docker/Compose | 后端容器化 |

## 八、验收标准

| 模块 | 验收条件 | 优先级 |
|------|----------|--------|
| 工作台外壳 | 默认 workflow 视图显示 toolbar、left panel、canvas、right config、bottom output | P0 |
| 旧 session 兼容 | 加载 `apps/backend/test_data/test_sessions` 中无 canvas 的 session 可自动生成画布 | P0 |
| 节点资源库 | 用户可搜索并创建覆盖全部 `CommandType` 的节点模板 | P0 |
| 画布 | 可移动节点、创建 main 连接、选择、删除、缩放、平移，禁止循环和 fan-in，允许 fan-out | P0 |
| 右侧配置 | 选中节点后可编辑对应命令，Operation Stack 和 SQL Builder 能力不丢 | P0 |
| 命令校验 | 主编辑器、SQL Builder、Run 前对同一命令给出一致校验 | P0 |
| 执行 | 选中节点运行后底部显示正确数据、分页、行数或错误日志 | P0 |
| SQL | 当前命令可生成 SQL 并显示到底部 SQL tab | P0 |
| SQL Studio | `/query`、sqlHistory、分页、错误处理不回退 | P0 |
| 保存 | 刷新后 session、tree、canvas、连接、面板状态、命令配置不丢（经现有 state 透传） | P0 |
| 后端兼容 | `/upload`、`/execute`、`/generate_sql`、`/query`、session API 现有测试不回退 | P0 |
| 图校验 | 循环、断连、缺数据源、缺字段、fan-in 可识别并提示 | P0 |
| Mock 模式 | 无后端时仍可演示创建、配置、运行、SQL/Data 查看核心流程 | P1 |
| Monitor | 最近运行记录显示节点、状态、耗时、行数和错误，刷新后按策略保留 | P1 |
| Tauri | `npm run build:tauri` 不因工作台改造失败，若环境缺失需记录具体原因 | P1 |
| 响应式 | 1366x768、1440x900、移动端无关键文字重叠或不可达控件 | P1 |
| 测试 | `npm run test:frontend`、`npm run test:backend`、`npm run test:ci` 通过 | P0 |

## 九、里程碑

| 阶段 | 范围 | 计划时间 | 状态 |
|------|------|----------|------|
| 阶段 1 | PRD V1.3、代码核对对齐、数据模型设计、validator 方案 | 2026/06 上旬 | 进行中 |
| 阶段 2 | WorkflowShell、左侧面板、tree/canvas 适配器（含方向）、旧 session 自动布局 | 2026/06 下旬 | 规划中 |
| 阶段 3 | 节点资源库、中心画布、右侧配置面板、命令校验接入 | 2026/07 上旬 | 规划中 |
| 阶段 4 | 底部输出面板、SQL/Logs/Diagnostics/History、Monitor | 2026/07 中旬 | 规划中 |
| 阶段 5 | 后端 workflow validate、diagnostics 增强、run history、state 透传测试 | 2026/07 下旬 | 规划中 |
| 阶段 6 | E2E、Mock/真实后端回归、Web/Tauri/Docker 构建、交付文档 | 2026/08 | 规划中 |

## 十、开放问题

| ID | 问题 | 影响 | 建议 owner | 状态 |
|----|------|------|------------|------|
| OQ-01 | Run All 的范围是全画布、当前连通分量，还是当前选中节点下游 | 影响工具栏语义和后端执行入口 | 产品 + 后端 | 待定 |
| OQ-02 | Custom/Python 节点是否继续允许任意 Python 表达式，是否需要超时和沙箱 | 影响安全、性能和测试 | 后端 | 待定 |
| OQ-03 | workflow 导入导出是否默认包含 canvas 布局和 runHistory | 影响迁移和分享 | 产品 + 前端 | 待定 |
| OQ-04 | 移动端是仅查看和运行，还是允许编辑画布 | 影响响应式范围 | 产品 + 前端 | 待定 |
| OQ-05 | 节点模板是否需要后端动态提供 | 影响 `/workflow/node_templates` 是否实现 | 产品 + 后端 | 待定 |
| OQ-06 | runHistory 长期存储上限是多少 | 影响 session 文件大小和 Monitor 性能 | 产品 + 后端 | 待定 |
| OQ-07 | Save 命令在 UI 中应命名为保存变量、保存数据集，还是拆成两个模板 | 影响用户理解和命令语义 | 产品 + 前端 + 后端 | 待定 |
| OQ-08 | 删除中间节点时，其下游 children 是重接到上游 parent 还是断开为孤立分支 | 影响 tree 同步与执行连续性 | 产品 + 前端 | 待定 |

已定稿事项：

| ID | 结论 | 依据 |
|----|------|------|
| D-01 | 本期只支持 tree-compatible 主输入链路 | 兼容当前 `ExecutionEngine` |
| D-02 | 一个画布节点对应一个 OperationNode | 兼容当前 `CommandEditor` 和 tree 结构 |
| D-03 | 不新增 `query` CommandType | `query` 是后端 `/query` API |
| D-04 | 默认不引入 React Flow | 控制依赖和深度定制成本 |
| D-05 | 交付路径以 `apps/frontend`、`apps/backend` 为准 | 当前 README 和仓库结构 |
| D-06 | canvas/panelState/runHistory 持久化复用现有 `save_state` 透传 | 实测 `storage.py` 已支持 extra key 落盘读回 |
| D-07 | 画布允许 fan-out、禁止 fan-in | tree 单 parent、多 children 的结构约束 |

## 十一、修订历史

| 版本 | 时间 | 修订内容 |
|------|------|----------|
| V1.0.0 | 2026/06/06 | 创建文档，完成 KNIME 面板式工作流参考、DataModel 兼容策略、前后端逐项检查清单 |
| V1.1.0 | 2026/06/06 | 对照旧代码库修订 CommandType、DataImport 路径、state 透传、路由前缀、开放问题、验收样例和里程碑 |
| V1.2.0 | 2026/06/06 | 按当前 `DataAnalyticsBuilderV3` monorepo 完整重写：统一产品名和路径，明确 `apps/frontend`、`apps/backend`、根脚本、Tauri、Docker、后端数据隔离、state 落盘行为、Mock/真实后端、SQL Builder/validator、测试路径、验收标准和开放问题 |
| V1.3.0 | 2026/06/06 | 逐条对照实际代码核对修订：①明确后端 `save_state` 已透传 canvas/panelState/runHistory，本期后端 state 任务降级为"补测试"；②补充 tree↔canvas 映射方向与 fan-out 允许/fan-in 禁止的拓扑约束（来自 `engine.py` 的 root→target 路径与 `children` 结构）；③enumerate 现有 diagnostics 的 8 个 report 字段，要求 additive 增强；④补全 OperationNode 字段、`ExecuteRequest.viewId`、实测路由表；⑤澄清 14 个节点模板 = 13 CommandType + 1 SQL Query；⑥点明现有 `currentView` 三视图与 Mock 引擎/诊断现状；⑦新增 OQ-08（删除中间节点的下游重接）与 D-06/D-07 定稿项 |
