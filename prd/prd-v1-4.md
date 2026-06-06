# DataAnalyticsBuilderV3 新拓扑工作流与逐步物化执行产品需求文档（PRD）

版本号：V1.4.0（拓扑源模型版）

> 说明：本版本基于 `prd/prd-v1-3.md` 修订。V1.3 的主线仍是“在现有 tree 执行模型上增加 canvas 适配”；本版本根据最新产品方向进行路线调整：**后续项目内新增数据处理能力统一只处理新版本拓扑格式**，拓扑工作流文档成为数据处理的唯一目标模型；**每一步节点执行后的数据必须存储**，不能只依赖内存流转或最终节点结果；项目实施顺序调整为：**先做独立拓扑工作台页面设计与前端交互闭环，再逐步适配后端执行、存储和迁移能力**。本文档中的交付路径仍以 `apps/frontend`、`apps/backend`、`scripts` 为准；旧 `OperationNode tree` 只作为历史兼容和迁移来源，不再作为新工作流执行设计的主模型。

| 版本 | 时间 | 修订人 | 备注 |
|------|------|--------|------|
| V1.0.0 | 2026/06/06 | Codex | 创建面板式工作流改造 PRD，明确前端、后端、测试逐项检查清单 |
| V1.1.0 | 2026/06/06 | Claude | 对照旧代码库修订命令类型、状态透传、开放问题与验收门槛 |
| V1.2.0 | 2026/06/06 | Codex | 按当前 monorepo 结构完整重写 PRD，统一产品命名、路径、脚本、后端存储、Tauri 和测试范围 |
| V1.3.0 | 2026/06/06 | Claude | 逐条对照实际代码核对：修正后端 state 透传现状、补充 tree↔canvas 映射方向与连接拓扑约束 |
| V1.4.0 | 2026/06/06 | Codex | 路线调整为新拓扑格式优先：拓扑文档为唯一新工作流模型，每步结果必须物化存储，先做独立页面设计，再渐进适配后端 |

## 〇、V1.4.0 修订摘要

本节记录相对 V1.3.0 的关键路线调整。

| 编号 | 类型 | V1.3.0 方向 | V1.4.0 处理 | 关联章节 |
|------|------|-------------|-------------|----------|
| V14-01 | 核心范围 | 以 tree-compatible canvas 为初期执行约束 | 改为新拓扑格式为新增数据处理唯一目标模型；tree 不再作为新工作流执行设计的主模型 | 1.2、2.1、3.4 |
| V14-02 | 拓扑能力 | 禁止 fan-in、只允许 tree-compatible 主输入链路 | 改为真正 DAG 拓扑：允许多输入、多输出、fan-in、fan-out，禁止循环；端口决定连接合法性 | 2.1、4.3、6.4 |
| V14-03 | 数据流转 | 后端仍以 root→target path 内存执行为核心 | 改为节点级逐步物化：每个成功节点的每个输出端口必须生成持久化数据产物 | 2.4、4.7、6.5 |
| V14-04 | 实施顺序 | 工作台重组当前 workflow 视图并逐步适配现有组件 | 改为先做独立拓扑工作台页面，不立即替换现有 workflow/sql/data 页面 | 2.8、4.1、5.1 |
| V14-05 | 后端策略 | 先复用 `/execute`、`/generate_sql`、tree state | 改为先设计前端页面和拓扑数据结构，后端再新增 topology API、artifact storage、DAG executor | 4.8、6.7、9 |
| V14-06 | Session 存储 | `state.json` 透传 canvas/panel/runHistory 即可 | 明确区分“工作流定义存储”和“节点数据产物存储”；每步数据不能只存在 `state.json` | 3.5、4.7、6.5 |
| V14-07 | 旧流程兼容 | 旧 tree 自动生成 canvas，canvas 操作回写 tree | 降级为后续迁移工具；第一阶段不要求 tree↔topology 双向同步 | 4.9、9 |
| V14-08 | Canvas 设计 | 主要说明 tree↔canvas 方向 | 补充独立拓扑 canvas 的页面结构、节点、端口、连接、运行状态、数据产物徽标、右侧配置、底部数据产物面板 | 4.2、4.3、4.4 |
| V14-09 | 执行语义 | 运行节点时按 tree 路径执行 | 改为拓扑排序和依赖产物驱动；节点输入来自上游 artifact，输出生成新 artifact | 2.4、4.6、6.6 |
| V14-10 | 里程碑 | 前后端同步推进 canvas 适配 | 改为阶段 1 独立页面原型，阶段 2 拓扑数据模型，阶段 3 artifact 后端，阶段 4 DAG 执行，阶段 5 迁移与替换 | 9 |

## 一、概述

### 1.1 背景介绍

当前 `DataAnalyticsBuilderV3` 已有 React/Vite/Tauri 前端和 FastAPI/DuckDB 后端，旧流程以 `OperationNode tree`、`CommandEditor`、`/execute` 的 root→target path 执行为核心。这个模型适合线性或树形流程，但对真实数据分析工作流存在三个限制：

- 多输入节点表达困难，例如 Join、Union、Compare、Lookup 等天然需要多个上游数据输入。
- 中间步骤数据不可作为一等产物管理，用户难以回看任意节点的完整结果、schema、行数、历史版本和错误上下文。
- Canvas 只是旧 tree 的可视化适配时，会持续被 tree 的单 parent、多 children 结构限制，无法成为真正的拓扑工作台。

因此本阶段产品方向调整为：新工作流必须以拓扑格式为源模型，节点与边直接表达数据处理拓扑，后端执行和存储逐步围绕该拓扑适配。旧 tree 代码可暂时保留运行，但它不再定义新工作流的目标形态。

### 1.2 产品概述

新版本 `DataFlow Engine` 是一个拓扑式数据处理工作台。用户在独立拓扑页面中创建数据源、处理、合并、分析和输出节点，通过端口连接形成有向无环图。每个节点运行后必须把输出数据存储成可复用的数据产物，后续节点通过读取上游产物继续处理。

本阶段优先交付独立前端页面和交互设计：先把拓扑 canvas、节点配置、运行状态、步骤数据产物、页面布局和用户操作路径做清楚；后端再按拓扑文档、节点产物和 DAG 执行器逐步适配。

### 1.3 产品目标

**业务目标**

| 目标 | 指标 | 目标值 | 达成时间 |
|------|------|--------|---------|
| 建立新工作流模型 | 新增工作流数据处理格式 | 全部新增工作流只接受 `TopologyWorkflowDocument` | 设计定稿时 |
| 提升复杂流程表达能力 | 支持拓扑结构类型 | 支持 fan-in、fan-out、多输入端口、多输出端口，禁止循环 | 独立页面原型完成时 |
| 支持步骤级可追溯 | 节点输出数据存储覆盖率 | 每个成功节点的每个输出端口都有持久化 artifact | 后端适配阶段 |
| 降低后端改造风险 | 实施方式 | 先做独立页面，不立即替换旧 workflow 页面和旧 `/execute` | 第一阶段 |
| 提升调试效率 | 查看任意步骤数据 | 任意已运行节点可查看 schema、预览、行数、artifact 状态 | 后端适配阶段 |

**用户目标**

| 目标用户 | 用户目标 | 衡量指标 |
|---------|---------|---------|
| 数据分析人员 | 像搭积木一样构建多输入、多分支数据处理拓扑 | Join/Union 等多输入节点可通过端口直接连接 |
| 数据建模人员 | 任意步骤结果都能回看和复用 | 节点有成功产物、版本、schema、预览入口 |
| 前端开发 | 先独立实现页面，不被旧 workflow 结构牵制 | 新页面可在 mock topology state 下完整交互 |
| 后端开发 | 按拓扑文档逐步实现持久化和执行 | API 从 workflow 定义、artifact、run 三条线清晰拆分 |
| 测试人员 | 对 topology、canvas、artifact、run 有独立测试矩阵 | 每个核心对象有可断言验收标准 |

### 1.4 目标用户

| 角色 | 描述 | 核心诉求 |
|------|------|---------|
| 数据分析师 | 导入数据并搭建过滤、转换、合并、聚合和输出流程 | 拓扑关系清晰，步骤结果可查 |
| BI/数据建模用户 | 组织多数据源、多分支、多输出数据模型 | 多输入和多输出节点易于表达 |
| 产品/演示用户 | 展示新拓扑工作台体验 | 独立页面完整、可演示，不依赖后端全量改造 |
| 前端开发 | 构建 topology canvas 页面和状态模型 | 与旧页面隔离，组件边界稳定 |
| 后端开发 | 逐步实现 topology API、artifact 存储、DAG 执行 | 存储和执行语义明确 |
| 测试/QA | 验证 canvas、拓扑校验、artifact 和执行链路 | 用例能定位到对象和阶段 |

### 1.5 名词说明

| 名词 | 说明 |
|------|------|
| TopologyWorkflowDocument | 新版工作流定义文档，是新增数据处理能力的唯一目标格式 |
| Topology Canvas | 独立拓扑工作台中的画布，用节点和有向边表达数据处理 DAG |
| Topology Node | 拓扑节点，代表一个数据源、处理步骤、合并步骤、分析步骤或输出步骤 |
| Port | 节点输入/输出端口；连接必须从 output port 指向 input port |
| Edge | 连接线，表示上游输出数据产物流向下游输入端口 |
| DAG | 有向无环图；拓扑工作流必须禁止循环 |
| Artifact | 节点输出端口运行后生成的持久化数据产物，包含存储位置、schema、行数、版本和预览入口 |
| Step Run | 单个节点的一次执行记录，包含输入 artifact、输出 artifact、状态、耗时、错误 |
| Materialization | 节点输出数据落盘/入库的过程；本版本要求每一步成功输出必须物化 |
| Legacy Tree | 旧 `OperationNode tree` 模型，只作为历史兼容和迁移来源，不是新拓扑执行目标 |
| 独立拓扑页面 | 第一阶段新增的前端页面，用于承载新 canvas 设计，不立即替换当前 workflow 页面 |

### 1.6 最新代码结构与参考范围

| 范围 | 当前路径 | 现状 | 本阶段要求 |
|------|----------|------|------------|
| 前端入口 | `apps/frontend/App.tsx` | 管理旧 session、tree、datasets、currentView | 新增入口到独立拓扑页面，不强制改旧 workflow |
| 当前工作流 UI | `apps/frontend/components/Sidebar.tsx`、`Workspace.tsx`、`CommandEditor.tsx` | 服务旧 tree/command 模型 | 第一阶段可参考控件，不作为拓扑页面结构约束 |
| 前端类型 | `apps/frontend/types.ts` | 已有旧 `OperationNode`、`Command`、`SessionState` | 新增 topology 类型，避免复用旧 tree 作为主模型 |
| Mock API | `apps/frontend/utils/api.ts` | 已有 mock session 和 mock 执行 | 第一阶段可新增 topology mock state 和 artifact mock |
| 后端入口 | `apps/backend/main.py` | 旧 session、dataset、execute、query API | 后续新增 `/topology/*` API，不强行塞进旧 `/execute` |
| 后端存储 | `apps/backend/storage.py` | 旧 session state 和 dataset 存储 | 后续新增 artifact 存储层或扩展 storage，不能把每步数据只塞 state |
| 执行引擎 | `apps/backend/engine.py` | 按 tree path 执行 | 后续新增 DAG executor 或 topology executor |
| 测试 | `apps/frontend/tests`、`apps/backend/test_*.py` | 覆盖旧命令和 API | 新增 topology page、topology model、artifact、DAG validate 测试 |

## 二、产品描述

### 2.1 需求描述

系统后续新增数据处理能力必须使用新版拓扑格式。拓扑工作流文档直接描述节点、端口、边、配置、执行状态和步骤数据产物，不再把 canvas 当作旧 tree 的展示层。

改造必须满足以下原则：

- 必须以 `TopologyWorkflowDocument` 作为新增工作流的唯一源模型。
- 必须支持真正拓扑 DAG：允许 fan-in、fan-out、多输入端口、多输出端口，禁止循环。
- 每个成功执行的节点步骤必须存储输出数据产物；下游节点必须读取上游 artifact，而不是依赖前端内存或临时 DataFrame。
- 第一阶段必须先做独立拓扑页面设计，可使用 mock 数据、mock artifact、前端本地状态完成交互闭环。
- 后端适配必须分阶段进行，先支持 workflow 定义保存，再支持 artifact 存储，再支持 DAG 执行。
- 旧 tree 流程可以继续存在，但它不再是新拓扑页面的执行目标，不要求第一阶段做双向迁移。

### 2.2 非目标

| 编号 | 非目标 | 说明 |
|------|--------|------|
| NG-01 | 第一阶段不替换当前 workflow 页面 | 新拓扑页面先独立交付 |
| NG-02 | 第一阶段不要求后端完整执行 DAG | 先完成页面与数据结构设计 |
| NG-03 | 不把 topology 强行压回旧 `OperationNode tree` | 旧 tree 只作迁移来源 |
| NG-04 | 不用 `state.json` 存储每一步完整数据 | `state.json` 只存定义和轻量状态，数据产物单独存储 |
| NG-05 | 不要求旧 session 自动无损迁移为新拓扑 | 迁移工具延后 |
| NG-06 | 不一次性删除旧 `/execute`、SQL Studio、Data Viewer | 旧能力可并行存在 |
| NG-07 | 不把前端页面设计阻塞在后端 API 完成之后 | 页面先用 mock topology 数据推进 |
| NG-08 | 不在第一阶段实现企业级权限、协作、版本发布 | 聚焦单用户本地工作台 |
| NG-09 | 不在第一阶段实现分布式调度或并行计算集群 | DAG 执行先按本地后端逐步实现 |
| NG-10 | 不在第一阶段实现所有节点类型的真实执行 | 先定义节点与端口规范，可用 mock 结果展示 |
| NG-11 | 不要求所有 artifact 永久保存 | 需要定义保留策略，但可配置清理 |
| NG-12 | 不复制 KNIME 或其他工具源码 | 只参考产品结构和交互经验 |
| NG-13 | 不强制引入 React Flow 等第三方 canvas 库 | 是否引入由前端技术评审决定 |
| NG-14 | 不把 SQL Query 作为普通 CommandType 复活 | SQL 节点需作为 topology node 类型重新设计 |

### 2.3 主流程

```mermaid
flowchart TD
    A["打开 DataFlow Engine"] --> B["进入独立拓扑工作台页面"]
    B --> C["创建或打开 Topology Workflow"]
    C --> D["在左侧节点库选择节点模板"]
    D --> E["在 Canvas 创建节点"]
    E --> F["通过端口连接节点形成 DAG"]
    F --> G["选择节点并在右侧配置参数"]
    G --> H["执行拓扑校验"]
    H --> I{"校验通过"}
    I -->|否| J["显示拓扑/端口/配置错误"]
    I -->|是| K["运行单节点/上游依赖/全图"]
    K --> L["节点读取输入 artifact"]
    L --> M["后端执行节点逻辑"]
    M --> N["每个输出端口生成 artifact"]
    N --> O["底部面板展示预览、schema、行数、日志"]
```

### 2.4 节点执行与数据物化流程

```mermaid
flowchart TD
    A["触发节点运行"] --> B["收集输入端口"]
    B --> C{"所有必需输入都有可用 artifact"}
    C -->|否| D["节点状态=blocked，提示缺失输入"]
    C -->|是| E["读取输入 artifact 元数据和数据"]
    E --> F["执行节点处理逻辑"]
    F --> G{"执行成功"}
    G -->|否| H["记录 StepRun failed 和错误日志"]
    G -->|是| I["为每个输出端口写入数据文件/表"]
    I --> J["生成 Artifact metadata"]
    J --> K["更新节点状态 succeeded"]
    K --> L["将直接下游节点标记为可运行或 stale"]
```

### 2.5 独立页面实施流程

```mermaid
flowchart TD
    A["阶段 1：独立拓扑页面"] --> B["前端 mock TopologyWorkflowDocument"]
    B --> C["Canvas 节点/端口/连接/配置/底部产物面板"]
    C --> D["本地校验与 mock 运行状态"]
    D --> E["阶段 2：后端保存拓扑定义"]
    E --> F["阶段 3：artifact 存储与预览 API"]
    F --> G["阶段 4：DAG executor"]
    G --> H["阶段 5：旧流程迁移和入口替换"]
```

### 2.6 数据流图

```mermaid
flowchart LR
    U["用户"] --> PAGE["独立拓扑工作台页面"]
    PAGE --> DOC["TopologyWorkflowDocument"]
    DOC --> VALIDATOR["Topology Validator"]
    PAGE --> MOCK["Mock Topology Runtime（阶段 1）"]
    PAGE --> API["Topology API（后续阶段）"]
    API --> DEF["Workflow Definition Store"]
    API --> RUN["DAG Executor"]
    RUN --> ART["Artifact Store"]
    ART --> DB["DuckDB / Parquet / Metadata"]
    DB --> ART
    ART --> PAGE
    RUN --> API
    API --> PAGE
```

### 2.7 拓扑工作流状态转换

```mermaid
stateDiagram-v2
    [*] --> 空拓扑
    空拓扑 --> 编辑中 : 创建节点或导入数据
    编辑中 --> 待校验 : 修改节点/连接/配置
    待校验 --> 拓扑错误 : 循环/端口不匹配/缺配置
    待校验 --> 可运行 : 校验通过
    可运行 --> 运行中 : Run
    运行中 --> 部分成功 : 部分节点成功且产物已存储
    运行中 --> 成功 : 所有目标节点成功
    运行中 --> 失败 : 节点执行失败
    成功 --> 编辑中 : 修改上游节点
    部分成功 --> 编辑中 : 继续配置
    失败 --> 编辑中 : 修复错误
```

### 2.8 产品框架

```mermaid
flowchart TB
    App["App.tsx"]
    App --> Legacy["现有 workflow/sql/data 页面"]
    App --> TopologyPage["TopologyWorkbenchPage（独立页面）"]

    TopologyPage --> Toolbar["TopologyToolbar"]
    TopologyPage --> Library["NodeLibraryPanel"]
    TopologyPage --> Canvas["TopologyCanvas"]
    TopologyPage --> Config["TopologyNodeConfigPanel"]
    TopologyPage --> Bottom["ArtifactOutputPanel"]

    Canvas --> Node["TopologyCanvasNode"]
    Canvas --> Port["NodePort"]
    Canvas --> Edge["TopologyEdge"]
    Canvas --> Overlay["Selection/Context/Minimap 可选"]

    Config --> Basic["节点基础信息"]
    Config --> Params["节点参数配置"]
    Config --> Ports["输入输出端口配置"]
    Config --> Validation["校验结果"]

    Bottom --> Preview["Artifact Preview"]
    Bottom --> Schema["Schema"]
    Bottom --> Runs["Run Logs"]
    Bottom --> Lineage["Lineage"]
```

### 2.9 功能清单

| 模块 | 功能 | 优先级 | 说明 |
|------|------|--------|------|
| 独立拓扑页面 | 新入口、新布局、新状态，不替换旧页面 | P0 | 第一阶段交付 |
| Topology Canvas | 节点、端口、边、选择、拖拽、缩放、上下文菜单 | P0 | 重点说明清楚 |
| 拓扑数据模型 | TopologyWorkflowDocument、Node、Port、Edge、Artifact | P0 | 新源模型 |
| 节点库 | Source、Transform、Filter、Join、Union、Group、SQL、Output 等模板 | P0 | 以拓扑节点重新定义 |
| 拓扑校验 | DAG、端口类型、必填配置、artifact 可用性 | P0 | 前端先做 |
| Mock Runtime | mock 运行、mock artifact、状态变化 | P0 | 支撑页面演示 |
| Artifact 面板 | 预览、schema、行数、版本、存储状态 | P0 | 每步数据可见 |
| 后端定义保存 | 保存/读取 TopologyWorkflowDocument | P1 | 后端第一步适配 |
| Artifact 存储 | 写入节点输出数据和 metadata | P1 | 后端第二步适配 |
| DAG 执行器 | 按拓扑排序执行节点 | P1 | 后端第三步适配 |
| 旧流程迁移 | tree/session 转 topology 的导入工具 | P2 | 后续做 |

## 三、全局规则

### 3.1 页面布局规则

| 区域 | 规则 |
|------|------|
| 顶部工具栏 | 显示 workflow 名称、保存、校验、运行、缩放、mock/后端状态 |
| 左侧节点库 | 提供节点分类、搜索、拖拽和点击创建 |
| 中心 Canvas | 主工作区，完整承载节点、端口、连接和运行状态 |
| 右侧配置面板 | 选中节点时显示参数、端口、校验、说明；选中边时显示边信息 |
| 底部 Artifact 面板 | 展示选中节点或最近运行节点的数据产物、schema、预览、日志 |
| 独立入口 | 第一阶段应能从现有应用进入，但不破坏旧页面 |

### 3.2 Topology Canvas 交互规则

| 场景 | 交互方式 |
|------|----------|
| 创建节点 | 从左侧拖到画布或点击模板在可视区域创建 |
| 移动节点 | 拖拽节点主体，更新位置，不改变连接关系 |
| 选择节点 | 单击节点选中，右侧显示配置，底部显示 artifact 概览 |
| 选择边 | 单击边选中，右侧显示 source/target port、数据类型和状态 |
| 创建连接 | 从 output port 拖到 input port；连接前校验端口类型 |
| 多输入节点 | Join/Union 等节点可拥有多个 input port |
| 多输出节点 | Split/Profile 等节点可拥有多个 output port |
| 删除节点 | 删除节点和相关边，并将下游 artifact 标记 stale |
| 修改配置 | 当前节点 artifact 标记 stale，下游递归 stale |
| 运行节点 | 可运行当前节点、当前节点及其上游、全图 |
| 查看产物 | 点击节点 artifact 徽标或底部 tab 查看数据产物 |

### 3.3 端口与连接规则

| 规则 | 要求 |
|------|------|
| 方向 | 连接必须从 output port 指向 input port |
| 类型 | `table` 只能连接到兼容 `table` 输入；后续可扩展 `scalar`、`model`、`json` |
| 必填输入 | 必填 input port 未连接或无 artifact 时节点不可运行 |
| 可选输入 | 可选 input port 可为空，但配置面板必须说明默认行为 |
| 多入 | 允许多个上游连接到不同 input port；是否允许多个边连接同一 input port 由端口策略决定 |
| 多出 | 一个 output port 可被多个下游消费 |
| 循环 | 任意连接导致循环必须被阻止 |
| 数据版本 | 连接引用的是上游端口的最新有效 artifact，执行记录保存具体 artifactId |

### 3.4 与旧流程的兼容规则

| 规则 | 要求 |
|------|------|
| 新增能力 | 只处理 `TopologyWorkflowDocument` |
| 旧 tree | 不作为新拓扑执行目标 |
| 旧页面 | 第一阶段保留，不强行替换 |
| 迁移 | 可后续提供 tree-to-topology 单向导入 |
| 双向同步 | 第一阶段不要求 topology 回写 tree |
| 后端旧 API | `/execute` 等保留给旧页面，不阻塞 topology API 设计 |

### 3.5 数据物化规则

| 规则 | 要求 |
|------|------|
| 每步必存 | 节点成功执行后，每个输出端口必须生成 artifact |
| artifact 元数据 | 必须包含 artifactId、nodeId、portId、runId、schema、rowCount、storageRef、createdAt |
| 数据预览 | 预览从 artifact 读取，不依赖执行时内存 |
| 下游输入 | 下游运行读取上游 artifact，而不是重新隐式执行上游 |
| stale 传播 | 节点配置或上游 artifact 改变后，下游 artifact 标记 stale |
| 版本保留 | 同一节点多次运行可生成多个 artifact 版本，默认使用 latest valid |
| 清理策略 | 允许后续定义 artifact retention，不允许无提示删除当前有效产物 |

## 四、功能需求

### 4.1 独立拓扑工作台页面

#### 4.1.1 描述

系统必须先新增一个独立拓扑工作台页面，建议命名为 `TopologyWorkbenchPage` 或等价结构。该页面第一阶段可使用 mock topology 数据和前端本地状态，目标是先把页面信息架构、canvas 交互、节点配置、artifact 展示和运行状态设计完整。

#### 4.1.2 用户故事

作为产品和研发团队，我希望先看到一个独立拓扑工作台页面，以便在不被旧 tree 流程牵制的情况下确认新拓扑 canvas 的产品体验和数据结构。

#### 4.1.3 前置条件

| 类型 | 条件 |
|------|------|
| 技术依赖 | `apps/frontend` 可运行 Vite 开发环境 |
| 数据依赖 | 可使用 mock workflow、mock datasets、mock artifacts |
| 集成依赖 | 页面入口可从当前应用进入，但不影响旧 workflow/sql/data 页面 |

#### 4.1.4 后置条件

- 独立页面能创建、连接、选择、配置拓扑节点。
- 页面能展示 mock 运行状态和 mock artifact。
- 页面保存/重载至少可通过前端本地状态或 mock API 恢复拓扑文档。
- 旧 workflow 页面不因该页面改动而破坏。

### 4.2 Topology Canvas 页面设计

#### 4.2.1 描述

Canvas 是新拓扑工作流的核心，必须明确视觉结构和交互对象。Canvas 不再是 tree 的展示层，而是拓扑文档的直接编辑器。

#### 4.2.2 Canvas 元素

| 元素 | 说明 | 必填 |
|------|------|------|
| 节点主体 | 显示节点名称、类型、图标、状态、artifact 徽标 | 是 |
| 输入端口 | 位于节点左侧或上侧，显示名称、类型、必填状态 | 是 |
| 输出端口 | 位于节点右侧或下侧，显示名称、类型、artifact 状态 | 是 |
| 连接线 | 从输出端口指向输入端口，显示方向和选中态 | 是 |
| 运行状态 | idle、configured、blocked、running、success、failed、stale | 是 |
| artifact 徽标 | 显示输出是否已存、行数、过期状态 | 是 |
| 画布工具 | zoom in/out、fit、pan、select、auto layout | 是 |
| 背景网格 | 帮助对齐，不干扰阅读 | 否 |
| 小地图 | 大图导航，可后续实现 | 否 |

#### 4.2.3 节点视觉规则

| 区域 | 内容 |
|------|------|
| Header | 节点类型图标、节点名、运行状态 |
| Body | 关键配置摘要，例如 `salary > 50000`、`LEFT JOIN users` |
| Left Ports | 输入端口，每个端口有 label 和类型 |
| Right Ports | 输出端口，每个端口显示 artifact 状态 |
| Footer | 行数、最后运行时间、错误数量或 stale 标记 |

### 4.3 拓扑节点和端口

#### 4.3.1 描述

节点模板必须围绕拓扑语义重新设计。节点可有多个输入端口和多个输出端口，端口类型定义连接合法性和执行输入。

#### 4.3.2 初始节点模板

| 分类 | 节点模板 | 输入端口 | 输出端口 | 说明 |
|------|----------|----------|----------|------|
| Source | Dataset Source | 无 | `out: table` | 选择已有 dataset 或上传数据 |
| Source | SQL Source | 无或 `context` | `out: table` | 通过 SQL 生成初始表 |
| Prepare | Filter | `in: table` | `out: table` | 条件过滤 |
| Prepare | Select / View | `in: table` | `out: table` | 字段选择、排序、limit |
| Prepare | Transform | `in: table` | `out: table` | 新增/修改字段 |
| Combine | Join | `left: table`、`right: table` | `out: table` | 多输入节点，直接通过端口表达 |
| Combine | Union | `inputs[]: table` | `out: table` | 多表追加 |
| Aggregate | Group | `in: table` | `out: table` | 分组聚合 |
| Inspect | Profile | `in: table` | `profile: table`、`out: table` | 生成数据画像并透传 |
| Output | Export | `in: table` | `file: file` | 导出文件产物 |
| Output | Materialized Dataset | `in: table` | `dataset: table` | 保存为命名数据集 |
| Advanced | Custom SQL | `inputs[]: table` | `out: table` | 自定义 SQL 节点，后端适配时实现 |

### 4.4 右侧节点配置面板

#### 4.4.1 描述

右侧面板根据选中对象显示配置。选中节点时编辑节点参数和端口；选中边时显示连接和类型信息；未选中时显示工作流摘要。

#### 4.4.2 配置内容

| 配置区 | 内容 |
|--------|------|
| 基础信息 | 名称、描述、节点类型、启用状态 |
| 输入端口 | 端口名、类型、必填、当前连接、当前 artifact |
| 输出端口 | 端口名、类型、当前 artifact、存储策略 |
| 参数表单 | 按节点类型展示过滤条件、join keys、SQL、聚合等 |
| 校验信息 | 缺输入、类型不匹配、配置缺失、artifact stale |
| 运行控制 | Run Node、Run Upstream、Invalidate Outputs |

### 4.5 底部 Artifact 面板

#### 4.5.1 描述

底部面板必须把“每一步数据已存储”作为第一等体验。用户选中节点后，应能看到该节点所有输出端口的 artifact；选中 artifact 后可查看预览、schema、版本和 lineage。

#### 4.5.2 标签页

| 标签 | 内容 |
|------|------|
| Preview | 从 artifact 读取的数据预览 |
| Schema | 字段名、类型、nullable、示例值 |
| Versions | 当前节点输出端口历史 artifact 版本 |
| Logs | StepRun 日志、耗时、错误 |
| Lineage | 输入 artifact → 当前节点 → 输出 artifact |
| Storage | storageRef、文件大小、行数、创建时间 |

### 4.6 拓扑校验

#### 4.6.1 描述

拓扑校验必须先在前端实现，并在后端适配时复用同一语义。校验结果直接驱动节点状态、运行按钮和错误提示。

#### 4.6.2 校验规则

| 校验项 | 规则 | 阻断运行 |
|--------|------|----------|
| DAG | 图中不能存在循环 | 是 |
| 端口方向 | output 只能连 input | 是 |
| 端口类型 | 连接两端类型必须兼容 | 是 |
| 必填输入 | 必填 input 必须有连接或配置默认值 | 是 |
| 输入 artifact | 运行节点时必需输入必须有 valid artifact | 是 |
| 节点配置 | 节点类型要求的字段必须完整 | 是 |
| stale | 输入或配置变化导致输出过期 | 可提示，运行前需重新执行 |
| 孤立节点 | 无输入的非 Source 节点 | 是 |
| 未消费输出 | 输出无人消费 | 不阻断，仅提示 |

### 4.7 每步数据存储

#### 4.7.1 描述

每个节点成功执行后，必须为每个输出端口生成持久化数据产物。artifact 是后续运行、预览、调试和 lineage 的基础对象。

#### 4.7.2 artifact 要求

| 要求 | 说明 |
|------|------|
| 必须生成 | 成功节点的每个输出端口必须有 artifact |
| 可读取 | 预览和下游执行必须可读取 artifact |
| 可追溯 | artifact 记录 runId、nodeId、portId、inputArtifactIds |
| 可失效 | 上游变化、配置变化后 artifact 标记 stale |
| 可版本化 | 同节点同端口多次运行产生不同 artifactId |
| 可清理 | 后续支持按 workflow、run、时间或版本清理 |

### 4.8 后端渐进适配

#### 4.8.1 描述

后端不要求在第一阶段一次性完成。适配顺序必须服务于页面和数据模型稳定。

#### 4.8.2 适配顺序

| 阶段 | 后端能力 | 说明 |
|------|----------|------|
| B0 | 无后端依赖 | 前端 mock topology 和 mock artifact |
| B1 | 保存/读取拓扑定义 | `/topology/workflows`、`/topology/workflows/{id}` |
| B2 | artifact metadata 和 preview | artifact 写入、列表、预览 |
| B3 | 单节点执行 | 指定 nodeId，读取输入 artifact，写输出 artifact |
| B4 | DAG 执行 | 拓扑排序，运行目标节点及上游依赖 |
| B5 | 迁移和替换 | 旧 tree 导入 topology，入口逐步切换 |

### 4.9 旧流程迁移

#### 4.9.1 描述

旧流程迁移不是第一阶段目标。后续可提供单向导入工具，把旧 `OperationNode tree` 转成 `TopologyWorkflowDocument`。迁移后应以 topology 格式继续处理，不再回写 tree。

#### 4.9.2 迁移原则

| 原则 | 说明 |
|------|------|
| 单向导入 | tree → topology，非双向同步 |
| 保留旧数据 | 旧 session 不被自动覆盖 |
| 显式转换 | 用户触发转换并确认 |
| 转换报告 | 输出哪些节点成功、哪些命令需手工修正 |
| 执行分离 | 转换后的 topology 走新执行链路 |

## 五、逐项工作检查清单

### 5.1 独立页面设计

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| TP-01 | [ ] 待检查 | 前端 | 新增独立拓扑页面入口 | 可从现有应用进入且不破坏旧页面 |
| TP-02 | [ ] 待检查 | 前端 | 搭建 TopologyWorkbenchPage 布局 | toolbar、node library、canvas、config、artifact panel 齐全 |
| TP-03 | [ ] 待检查 | 前端 | 使用 mock TopologyWorkflowDocument 渲染页面 | 刷新或重新进入可恢复 mock workflow |
| TP-04 | [ ] 待检查 | 前端 | 实现页面级保存/加载 mock 状态 | 节点位置、连接、配置可恢复 |

### 5.2 Canvas 与交互

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| CV-01 | [ ] 待检查 | 前端 | 渲染节点、端口、边 | 至少 6 个节点模板可显示 |
| CV-02 | [ ] 待检查 | 前端 | 节点拖拽和画布平移缩放 | 节点移动后连接跟随 |
| CV-03 | [ ] 待检查 | 前端 | 端口连接交互 | output → input 可连接，input → input 被拒 |
| CV-04 | [ ] 待检查 | 前端 | 多输入 Join 节点 | left/right 两个输入端口可分别连接 |
| CV-05 | [ ] 待检查 | 前端 | fan-out 支持 | 一个输出端口可连接多个下游 |
| CV-06 | [ ] 待检查 | 前端 | 循环校验 | 形成环的连接被拒 |
| CV-07 | [ ] 待检查 | 前端 | 选中节点/边状态 | 右侧面板随选择对象变化 |
| CV-08 | [ ] 待检查 | 前端 | artifact 徽标 | 成功、stale、missing 状态清晰 |

### 5.3 拓扑模型

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| DM-01 | [ ] 待检查 | 前端 | 新增 TopologyWorkflowDocument 类型 | `tsc --noEmit` 通过 |
| DM-02 | [ ] 待检查 | 前端 | 新增 TopologyNode、Port、Edge 类型 | 可表达多输入、多输出 |
| DM-03 | [ ] 待检查 | 前端 | 新增 Artifact metadata 类型 | 可表达 step 输出数据产物 |
| DM-04 | [ ] 待检查 | 前端 | 新增拓扑 validator | DAG、端口、配置、artifact 校验可运行 |
| DM-05 | [ ] 待检查 | 前端 | stale 传播模型 | 修改上游节点后下游 artifact 标记 stale |

### 5.4 Mock Runtime

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| MR-01 | [ ] 待检查 | 前端 | 实现 mock run node | 运行后节点 success 并生成 mock artifact |
| MR-02 | [ ] 待检查 | 前端 | 实现 mock artifact preview | 底部 Preview 显示 rows/schema |
| MR-03 | [ ] 待检查 | 前端 | 实现 mock failure | 节点显示 failed，Logs 有错误 |
| MR-04 | [ ] 待检查 | 前端 | 实现 Run Upstream mock | 先运行依赖节点再运行目标节点 |

### 5.5 Artifact 后端适配

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| BE-01 | [ ] 待检查 | 后端 | 设计 topology workflow 保存 API | 可保存/读取 TopologyWorkflowDocument |
| BE-02 | [ ] 待检查 | 后端 | 设计 artifact metadata 存储 | artifact 可列表、查询、标记 stale |
| BE-03 | [ ] 待检查 | 后端 | 设计 artifact 数据存储 | 输出表可写入 Parquet/DuckDB |
| BE-04 | [ ] 待检查 | 后端 | 设计 artifact preview API | 可分页读取 artifact 预览 |
| BE-05 | [ ] 待检查 | 后端 | 设计单节点执行 API | 输入 artifact → 执行 → 输出 artifact |
| BE-06 | [ ] 待检查 | 后端 | 设计 DAG 执行 API | 目标节点上游按拓扑顺序运行 |

### 5.6 测试和质量

| ID | 状态 | 改动范围 | 工作内容 | 验收样例 |
|----|------|----------|----------|----------|
| QA-01 | [ ] 待检查 | 前端测试 | topology validator 单测 | 循环、端口类型、多输入、缺输入覆盖 |
| QA-02 | [ ] 待检查 | 前端测试 | canvas UI 测试 | 创建节点、连接、删除、选择 |
| QA-03 | [ ] 待检查 | 前端测试 | artifact panel 测试 | preview/schema/logs/versions 可切换 |
| QA-04 | [ ] 待检查 | 前端测试 | mock runtime 测试 | run 后 artifact 生成且状态更新 |
| QA-05 | [ ] 待检查 | 后端测试 | workflow definition API 测试 | 保存读取拓扑定义 |
| QA-06 | [ ] 待检查 | 后端测试 | artifact API 测试 | metadata、preview、stale、版本 |
| QA-07 | [ ] 待检查 | E2E | 独立拓扑页面主流程 | 创建 Source→Filter→Join→Output 并 mock 运行 |

## 六、接口和数据字典

### 6.1 TopologyWorkflowDocument

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | workflow ID |
| version | string | 是 | 拓扑文档版本 |
| name | string | 是 | workflow 名称 |
| nodes | TopologyNode[] | 是 | 拓扑节点 |
| edges | TopologyEdge[] | 是 | 拓扑连接 |
| canvas | TopologyCanvasState | 是 | 画布视图状态 |
| artifacts | Record<string, StepDataArtifact> | 否 | 当前已知 artifact 元数据索引 |
| runHistory | TopologyRunSummary[] | 否 | 运行历史摘要 |
| createdAt | string | 是 | 创建时间 |
| updatedAt | string | 是 | 更新时间 |

### 6.2 TopologyNode

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | 节点 ID |
| type | TopologyNodeType | 是 | 节点类型 |
| name | string | 是 | 节点名称 |
| position | `{ x: number; y: number }` | 是 | 画布坐标 |
| size | `{ width: number; height: number }` | 否 | 节点尺寸 |
| inputPorts | TopologyPort[] | 是 | 输入端口 |
| outputPorts | TopologyPort[] | 是 | 输出端口 |
| config | Record<string, any> | 是 | 节点配置 |
| status | TopologyNodeStatus | 是 | 节点状态 |
| validationIssues | ValidationIssue[] | 否 | 校验问题 |
| outputArtifactIds | Record<string, string> | 否 | outputPortId → artifactId |

### 6.3 TopologyPort

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | 端口 ID |
| name | string | 是 | 端口显示名 |
| direction | `input` / `output` | 是 | 端口方向 |
| dataType | `table` / `scalar` / `json` / `file` | 是 | 数据类型 |
| required | boolean | 否 | 输入端口是否必填 |
| multiple | boolean | 否 | 是否允许多个连接 |
| artifactId | string | 否 | 输出端口当前 artifact |

### 6.4 TopologyEdge

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | 边 ID |
| sourceNodeId | string | 是 | 来源节点 |
| sourcePortId | string | 是 | 来源输出端口 |
| targetNodeId | string | 是 | 目标节点 |
| targetPortId | string | 是 | 目标输入端口 |
| status | `valid` / `invalid` / `stale` | 否 | 连接状态 |

### 6.5 StepDataArtifact

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | artifact ID |
| workflowId | string | 是 | 所属 workflow |
| runId | string | 是 | 生成它的运行 ID |
| nodeId | string | 是 | 生成节点 |
| outputPortId | string | 是 | 生成端口 |
| dataType | string | 是 | 数据类型 |
| storageKind | `parquet` / `duckdb_table` / `json` / `file` | 是 | 存储类型 |
| storageRef | string | 是 | 存储引用 |
| schema | FieldSchema[] | 否 | 字段结构 |
| rowCount | number | 否 | 行数 |
| byteSize | number | 否 | 大小 |
| status | `valid` / `stale` / `deleted` / `failed` | 是 | 产物状态 |
| inputArtifactIds | string[] | 否 | 输入来源 |
| createdAt | string | 是 | 创建时间 |

### 6.6 TopologyStepRun

| 字段名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | string | 是 | step run ID |
| workflowRunId | string | 是 | 所属 workflow run |
| nodeId | string | 是 | 运行节点 |
| status | `queued` / `running` / `success` / `failed` / `skipped` | 是 | 运行状态 |
| inputArtifactIds | string[] | 是 | 本次读取的输入 artifact |
| outputArtifactIds | string[] | 否 | 本次生成的输出 artifact |
| startedAt | string | 否 | 开始时间 |
| finishedAt | string | 否 | 结束时间 |
| durationMs | number | 否 | 耗时 |
| errorMessage | string | 否 | 错误摘要 |

### 6.7 API 草案

| API | 阶段 | 说明 |
|-----|------|------|
| `GET /topology/workflows` | B1 | 列出拓扑工作流 |
| `POST /topology/workflows` | B1 | 创建拓扑工作流 |
| `GET /topology/workflows/{workflow_id}` | B1 | 读取拓扑定义 |
| `PUT /topology/workflows/{workflow_id}` | B1 | 保存拓扑定义 |
| `POST /topology/workflows/{workflow_id}/validate` | B1 | 后端拓扑校验 |
| `GET /topology/artifacts/{artifact_id}` | B2 | 读取 artifact metadata |
| `GET /topology/artifacts/{artifact_id}/preview` | B2 | 分页预览 artifact |
| `POST /topology/workflows/{workflow_id}/nodes/{node_id}/run` | B3 | 单节点执行 |
| `POST /topology/workflows/{workflow_id}/runs` | B4 | 执行目标节点或全图 |
| `GET /topology/runs/{run_id}` | B4 | 查询运行状态 |

## 七、非功能需求

### 7.1 存储与可靠性

| 需求 | 说明 |
|------|------|
| artifact 持久化 | 成功节点输出必须写入稳定存储 |
| metadata 一致性 | artifact metadata 和实际数据文件/表必须一致 |
| stale 可追踪 | 上游变化导致的过期必须可见 |
| 失败可恢复 | 节点失败不能破坏已有 valid artifact |
| 清理可控 | 后续清理 artifact 必须保留当前有效版本或用户确认 |

### 7.2 性能需求

| 指标 | 要求 |
|------|------|
| Canvas 交互 | 100 个节点、150 条边下拖拽和缩放无明显卡顿 |
| 拓扑校验 | 200 个节点内前端校验响应小于 300ms |
| Artifact preview | 默认分页读取，不一次性加载全量数据 |
| 页面首屏 | 独立拓扑页面 2 秒内显示基本框架 |

### 7.3 可用性需求

| 需求 | 说明 |
|------|------|
| 端口清晰 | 输入/输出端口方向、名称、类型必须可辨识 |
| 错误可定位 | 校验错误能定位到节点、端口或配置字段 |
| 数据产物可见 | 节点是否已有数据产物必须在 canvas 上可见 |
| 独立不干扰 | 新页面失败不影响旧页面使用 |

## 八、验收标准

| 模块 | 验收条件 | 优先级 |
|------|----------|--------|
| 独立页面 | 可从现有应用进入独立拓扑工作台，不破坏旧 workflow 页面 | P0 |
| Canvas | 支持节点、端口、边、拖拽、缩放、选择和上下文操作 | P0 |
| 多输入 | Join 节点可通过 left/right 两个端口连接两个上游 | P0 |
| fan-out | 一个输出端口可连接多个下游节点 | P0 |
| 循环校验 | 形成循环的连接被阻止并提示原因 | P0 |
| 拓扑数据模型 | TopologyWorkflowDocument 可表达节点、端口、边、artifact | P0 |
| Mock 运行 | 运行 mock 节点后生成 mock artifact 并更新节点状态 | P0 |
| Artifact 面板 | 可查看 mock artifact 的 preview、schema、logs、versions | P0 |
| 每步存储设计 | PRD 和数据字典明确每个成功节点输出必须存储 | P0 |
| 后端适配计划 | API、artifact storage、DAG executor 分阶段清楚 | P0 |
| 测试 | topology validator 和 canvas 核心交互有测试计划 | P1 |

## 九、里程碑

| 阶段 | 范围 | 计划时间 | 状态 |
|------|------|----------|------|
| 阶段 1 | 独立拓扑页面、Canvas 设计、mock topology、mock artifact | 2026/06 中旬 | 规划中 |
| 阶段 2 | TopologyWorkflowDocument 类型、validator、页面状态保存 | 2026/06 下旬 | 规划中 |
| 阶段 3 | 后端 topology workflow 保存/读取 API | 2026/07 上旬 | 规划中 |
| 阶段 4 | artifact metadata、数据存储、preview API | 2026/07 中旬 | 规划中 |
| 阶段 5 | 单节点执行和 DAG executor | 2026/07 下旬 | 规划中 |
| 阶段 6 | 旧流程迁移工具、入口切换、回归和交付 | 2026/08 | 规划中 |

## 十、开放问题

| ID | 问题 | 影响 | 建议 owner | 状态 |
|----|------|------|------------|------|
| OQ-01 | 第一阶段独立页面入口放在顶部导航、设置菜单，还是单独路由 | 影响产品可见性 | 产品 + 前端 | 待定 |
| OQ-02 | Canvas 是否引入 React Flow 或继续自研 | 影响交付速度和可定制程度 | 前端 | 待定 |
| OQ-03 | Artifact 默认存储为 Parquet 文件还是 DuckDB 表 | 影响后端实现和清理策略 | 后端 | 待定 |
| OQ-04 | artifact 版本默认保留几份 | 影响磁盘空间 | 产品 + 后端 | 待定 |
| OQ-05 | Custom SQL 节点如何引用多个输入表 | 影响 SQL 节点配置设计 | 产品 + 后端 | 待定 |
| OQ-06 | 拓扑工作流是否与旧 session 共享 dataset 管理 | 影响 Explorer 和后端存储边界 | 产品 + 后端 | 待定 |
| OQ-07 | Run All 是运行全图全部节点，还是只运行目标输出节点上游 | 影响运行按钮语义 | 产品 | 待定 |

已定稿事项：

| ID | 结论 | 依据 |
|----|------|------|
| D-01 | 新增数据处理只处理新拓扑格式 | 最新产品方向 |
| D-02 | 拓扑文档是新工作流源模型，不再以旧 tree 为主 | 最新产品方向 |
| D-03 | 每个成功节点输出必须持久化为 artifact | 最新产品方向 |
| D-04 | 先做独立页面设计，再逐步后端适配 | 最新产品方向 |
| D-05 | 旧 tree 只作为历史兼容和迁移来源 | 最新产品方向 |

## 十一、修订历史

| 版本 | 时间 | 修订内容 |
|------|------|----------|
| V1.0.0 | 2026/06/06 | 创建文档，完成 KNIME 面板式工作流参考、DataModel 兼容策略、前后端逐项检查清单 |
| V1.1.0 | 2026/06/06 | 对照旧代码库修订 CommandType、DataImport 路径、state 透传、路由前缀、开放问题、验收样例和里程碑 |
| V1.2.0 | 2026/06/06 | 按当前 `DataAnalyticsBuilderV3` monorepo 完整重写：统一产品名和路径，明确前端、后端、根脚本、Tauri、Docker、测试路径 |
| V1.3.0 | 2026/06/06 | 对照实际代码核对，明确后端 state 透传、tree↔canvas 方向、fan-out/fan-in 约束、diagnostics 字段和路由现状 |
| V1.4.0 | 2026/06/06 | 根据最新方向重写路线：新增数据处理统一使用 `TopologyWorkflowDocument`；支持真正 DAG 拓扑；每一步节点输出必须持久化为 artifact；先交付独立拓扑页面和 mock 交互，再逐步适配后端 topology API、artifact storage 和 DAG executor |
