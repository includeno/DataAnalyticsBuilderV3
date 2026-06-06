# DataModelBuildeV2 面板式工作流改造产品需求文档

版本号：V1.1.0（过渡版，非最终版）

> 说明：本版本基于 V1.0.0 的代码核对结果修订。最终定稿版本将另存为 `prd-v1-final.md`。本文件中标注「【V1.1 修订】」处为本次相对 V1.0.0 的变更点。

| 版本 | 时间 | 修订人 | 备注 |
|------|------|--------|------|
| V1.0.0 | 2026/06/06 | Codex | 创建面板式工作流改造 PRD，明确前端、后端、测试逐项检查清单 |
| V1.1.0 | 2026/06/06 | Claude | 对照实际代码库修订事实性错误、消解开放问题、补充验收门槛与排期，产出过渡版 |

## 〇、V1.1.0 修订摘要

本节集中说明相对 V1.0.0 的修订项，便于评审追溯。详细改动散落在对应章节并以「【V1.1 修订】」标注。

| 编号 | 类型 | V1.0.0 问题 | V1.1.0 处理 | 关联章节 |
|------|------|-------------|-------------|----------|
| FIX-01 | 事实性错误 | 节点模板表称 SQL Query "可映射 `query`"，但 `types.ts` 的 `CommandType` 中无 `query`，`query` 是后端 `/query` 端点而非命令类型 | 改为映射 `custom`，并复用 `/query` 端点；明确区分 CommandType 与 API | 4.3、4.5 |
| FIX-02 | 事实性遗漏 | 节点模板表漏掉实际存在的 `save`、`multi_table` 两个 CommandType | 新增 Save、Multi-Table 节点模板，避免改造后丢失能力 | 4.3 |
| FIX-03 | 命名错误 | 1.6 等处把组件文件称为 `DataImportModal.tsx`，实际文件为 `components/DataImport.tsx`（其内导出组件名为 `DataImportModal`） | 统一为「文件 `components/DataImport.tsx`，导出组件 `DataImportModal`」 | 1.6、4.2、LP-09 |
| FIX-04 | 现状脱节 | DM-06/BE-01/BE-02 称需「扩展后端模型允许透传新字段」，但 `main.py` 的 state 接口已是原样接收/返回 raw dict，无 pydantic 约束，新字段天然透传 | 改为「确认透传已生效并补回归测试」，不引入不必要的强校验 | DM-06、BE-01、BE-02 |
| FIX-05 | 端点命名不一致 | 正文混用 `/sessions/{id}/state` 与省略前缀写法 | 全文统一为 `/sessions/{session_id}/...`，与实际路由一致 | 全文、6.4 |
| FIX-06 | 核心歧义未决 | OQ-01（多输入/DAG 范围）作为开放问题悬挂，却影响 DM-01、CV-07、CV-08、BE-05 | 前置定稿为本期约束：初期仅 tree-compatible 主输入链路 | 2.1、4.4、9 |
| FIX-07 | 核心歧义未决 | OQ-02（节点粒度）悬挂，但数据模型 6.2 已隐含 1 节点对 1 OperationNode | 前置定稿：一个画布节点对应一个 `OperationNode`（可含多 Command） | 4.5、6.2、9 |
| FIX-08 | 技术选型未决 | OQ-03（是否用 React Flow）悬挂，但 CV-01~CV-14 共 14 项工作量依赖该决策 | 前置定稿：本期自研轻量 SVG/HTML 画布，不引入 React Flow | 5.5、9 |
| FIX-09 | 矛盾 | OQ-07（run history 存前端还是后端）与 6.1 已把 runHistory 放入 session 文档相矛盾 | 定稿为后端 session 文件持久化，删除该开放问题 | 4.6、6.1、9 |
| FIX-10 | 验收缺口 | 检查清单无客观「通过」门槛 | 为每个 P0 项补可断言样例（见 5.x「验收样例」列与第七章） | 五、七 |
| FIX-11 | 排期不实 | 5 个阶段挤在 2026/06–07 两个月 | 重排里程碑，拉开到 2026/06–08 | 八 |
| FIX-12 | 一致性 | NG-10 预留 AI 面板入口，但 4.2 左侧只列四类 tab，未说明 AI 入口位置 | 明确 AI 入口为顶部工具栏次级入口（预留态），不占用左侧 tab | 2.2、4.7 |
| FIX-13 | 命名 | 标题用「DataModel Builder」，仓库与正文用「DataModelBuildeV2」 | 全文统一为「DataModelBuildeV2」（沿用既有仓库目录名，拼写为既有事实） | 全文 |
| FIX-14 | 图示语义 | 2.4 数据流图中 `Session State` 与 `FastAPI` 并列直连前端，边界不清 | 明确 Session State 为前端内存态，最终经 API 落盘 | 2.4 |

## 一、概述

### 1.1 背景介绍

当前 `DataModelBuildeV2-main` 已经具备完整的数据导入、操作树、命令编辑、SQL Studio、结果预览、会话保存和 FastAPI/DuckDB 执行能力。它的核心优势是后端执行能力成熟，前端已有无代码命令编辑器，但当前工作流主要以左侧树形结构和右侧命令编辑区呈现。

`knime-ui-releases-STS` 的工作流界面提供了更接近专业数据工作台的面板式结构：顶部工具栏、左侧图标化可折叠面板、节点资源库、中心画布、右侧节点配置面板、底部输出面板、执行监控和上下文扩展面板。该模式更适合复杂数据流的搭建、调试、节点状态观察和多结果查看。

本阶段目标是在保留 `DataModelBuildeV2-main` 现有 React + TypeScript + Tailwind 前端、FastAPI + DuckDB 后端、Session 持久化和命令执行模型的基础上，将工作流交互改造成类似 KNIME 的面板式工作台。

### 1.2 产品概述

改造后的产品是一个面板式数据建模工作流工具。用户可以在左侧资源面板搜索数据集和节点模板，在中心画布拖拽、连接和选择工作流节点，在右侧配置选中节点，在底部查看执行结果、日志、SQL 和端口输出，并通过顶部工具栏完成保存、运行、撤销、重做、缩放和视图切换。

### 1.3 产品目标

**业务目标**

| 目标 | 指标 | 目标值 | 达成时间 |
|------|------|--------|---------|
| 提升复杂流程可编辑性 | 用户完成 8 个以上步骤工作流的平均定位时间 | 相比树形操作降低 30% | 上线后 1 个月 |
| 降低操作配置误差 | 执行前配置校验可发现的问题比例 | 覆盖缺数据源、断连、循环、字段缺失等 P0 场景 | 上线时 |
| 保留现有执行能力 | 原有前后端测试通过率 | 关键测试不回退 | 上线时 |
| 提升调试效率 | 单节点执行、结果查看、SQL 查看链路 | 选中节点后 2 次点击内完成 | 上线时 |

**用户目标**

| 目标用户 | 用户目标 | 衡量指标 |
|---------|---------|---------|
| 数据分析人员 | 用画布理解和搭建数据处理链路 | 可视化节点、连接、状态清晰展示 |
| 数据工程/BI 用户 | 在不写代码的情况下完成过滤、连接、聚合、转换 | 节点模板和配置面板覆盖现有命令类型 |
| 开发/测试人员 | 快速定位节点配置、执行状态和后端问题 | 诊断面板和执行日志可关联节点 ID、命令 ID |
| 演示/教学用户 | 通过图形化工作流讲解数据处理逻辑 | 支持导入演示数据后可视化运行完整流程 |

### 1.4 目标用户

| 角色 | 描述 | 核心诉求 |
|------|------|---------|
| 数据分析师 | 使用导入数据构建转换、过滤、聚合和输出流程 | 快速搭建、调试、查看结果 |
| 数据建模人员 | 构建多数据源、多分支处理链路 | 清晰的节点关系、可复用配置 |
| 开发人员 | 维护前后端代码和执行引擎 | 兼容现有数据结构和测试 |
| 测试人员 | 验证 UI、API、执行和持久化链路 | 每项改动有明确验收点 |

### 1.5 名词说明

| 名词 | 说明 |
|------|------|
| 面板式工作流 | 由工具栏、左侧资源面板、中心画布、右侧配置面板、底部输出面板组成的工作台界面 |
| 画布节点 | 工作流画布中的可视化节点，对应一个数据源、处理步骤、输出步骤或当前 `OperationNode` |
| 连接线 | 节点之间的数据流关系，用于表达执行顺序和上游输入 |
| 节点资源库 | 类似 KNIME Nodes 面板的模板库，提供 Source、Filter、Join、Group 等节点模板 |
| 节点配置面板 | 右侧面板，用于编辑选中节点的名称、类型、命令参数、字段选择和校验信息 |
| 输出面板 | 底部面板，用于查看节点执行结果、端口数据、执行日志、SQL、错误和诊断 |
| OperationNode | 当前项目中的树形操作节点，位于 `DataModelBuildeV2-main/types.ts` |
| Command | 当前项目中节点内的命令配置，如 source、filter、join、transform、group |
| CommandType | 命令类型枚举，实际取值见 `types.ts:3`：`filter \| join \| transform \| group \| sort \| pivot \| export \| source \| custom \| save \| multi_table \| view \| define_variable`。**注意 `query` 不是 CommandType，而是后端 `/query` 端点（SQL Studio）** |
| WorkflowDocument | 改造后建议新增的会话工作流文档结构，包含原有 tree、画布布局、连接、选择状态和面板状态 |

### 1.6 参考代码范围

【V1.1 修订 FIX-03】更正 DataImport 组件的文件路径与导出名。

| 项目 | 参考文件 | 参考点 |
|------|---------|--------|
| DataModelBuildeV2-main | `App.tsx` | 当前应用状态、会话、面板宽度、视图切换、API 调用 |
| DataModelBuildeV2-main | `components/Sidebar.tsx` | 现有 Operations 和 Datasets 侧栏 |
| DataModelBuildeV2-main | `components/OperationTree.tsx` | 当前树形操作展示与增删改 |
| DataModelBuildeV2-main | `components/Workspace.tsx` | 当前主区域、右侧结果面板、SQL/Data/Workflow 视图 |
| DataModelBuildeV2-main | `components/CommandEditor.tsx`（及 `components/command-editor/`） | 当前命令配置能力，需要迁移为右侧节点配置内容 |
| DataModelBuildeV2-main | `components/DataImport.tsx`（导出组件 `DataImportModal`） | 数据导入弹窗，Explorer 复用 |
| DataModelBuildeV2-main | `components/DatasetSchemaModal.tsx` | 数据集 schema 编辑弹窗 |
| DataModelBuildeV2-main | `components/DataPreview.tsx`、`components/ComplexDataPreview.tsx` | 结果预览，含 multi_table 多子表展示 |
| DataModelBuildeV2-main | `components/SessionDiagnosticsModal.tsx` | 现有会话诊断展示 |
| DataModelBuildeV2-main | `backend/main.py` | 现有 session、upload、execute、export、generate_sql、analyze、query 路由 |
| DataModelBuildeV2-main | `backend/engine.py` | 当前基于操作树路径的执行和 SQL 生成能力 |
| DataModelBuildeV2-main | `backend/storage.py` | 当前会话、数据集、状态、历史持久化 |
| DataModelBuildeV2-main | `backend/models.py` | 现有请求/响应模型（注意：session state 接口未用 pydantic 约束，详见 FIX-04） |
| knime-ui-releases-STS | `org.knime.ui.js/src/components/workflowEditor/WorkflowPage.vue` | 顶部工具栏、左侧 Sidebar、中间 WorkflowPanel、底部 NodeOutput 的页面布局 |
| knime-ui-releases-STS | `org.knime.ui.js/src/components/sidebar/Sidebar.vue` | 图标化左侧导航、可折叠面板和扩展面板 |
| knime-ui-releases-STS | `org.knime.ui.js/src/components/nodeRepository/NodeRepository.vue` | 节点资源库、搜索、树/分组展示、节点描述扩展 |
| knime-ui-releases-STS | `org.knime.ui.js/src/components/workflowEditor/WorkflowPanel.vue` | 中心画布、右侧 NodeConfig SplitPanel、上下文菜单 |
| knime-ui-releases-STS | `org.knime.ui.js/src/components/uiExtensions/nodeConfig/NodeConfig.vue` | 右侧配置面板、小窗/大窗模式 |
| knime-ui-releases-STS | `org.knime.ui.js/src/store/workflow/workflow.ts` | 工作流图状态、选择、撤销重做、删除、命令式交互 |

## 二、产品描述

### 2.1 需求描述

系统必须从“左侧树 + 中央命令编辑 + 右侧结果”的工作方式，改造成“左侧资源/信息面板 + 中央节点画布 + 右侧节点配置 + 底部输出”的工作方式。

改造必须满足以下原则：

- 必须保留现有数据导入、命令配置、执行、SQL 生成、SQL Studio、数据浏览、会话管理能力。
- 必须兼容已有会话中的 `tree`、`datasets`、`sqlHistory` 数据结构。
- 必须允许从旧树形工作流自动生成画布布局。
- 必须提供逐项可验证的前端、后端和测试检查清单。
- 必须优先复用 `DataModelBuildeV2-main` 现有组件和 API，不做大范围技术栈替换。
- 应参考 KNIME 的面板结构和交互，不照搬 Vue/Pinia/WebGL 实现。

**【V1.1 修订 FIX-06】本期执行模型约束（原 OQ-01 定稿）：**

- 本期**仅支持 tree-compatible 主输入链路**，即每个节点最多一条主输入连接（`kind: "main"`），整体仍可通过 graph-to-tree 适配为现有执行引擎可消费的 `tree`。
- Join 等需要第二输入的节点，其第二输入**通过右侧配置面板内的字段选择（引用已有 dataset 或节点结果）表达，不通过画布连接线表达**。
- `reference`/`variable` 类连接线本期**仅在数据结构中预留，不在画布上创建和校验**（见 6.3）。
- 完整 DAG 多输入执行延后到后续版本（NG-04 不变）。

### 2.2 非目标

| 编号 | 非目标 | 说明 |
|------|--------|------|
| NG-01 | 不迁移为 Vue 或 Pinia | 保持 React + TypeScript 技术栈 |
| NG-02 | 不直接复制 KNIME 源码 | 只学习布局和交互模式，不引入 KNIME 代码依赖 |
| NG-03 | 不替换 FastAPI 后端 | 保留现有 Python 后端和 DuckDB 执行能力 |
| NG-04 | 不一次性重写执行引擎为完整 DAG 引擎 | 本阶段可通过 graph-to-tree 适配保留执行语义 |
| NG-05 | 不移除 SQL Studio | SQL Studio 作为工作台内独立面板或视图保留 |
| NG-06 | 不删除现有命令编辑能力 | `CommandEditor` 功能迁移到右侧配置面板或其子面板 |
| NG-07 | 不强制所有历史会话手动迁移 | 旧会话必须自动兼容并生成默认画布布局 |
| NG-08 | 不实现企业级权限/RBAC | 当前仍按单用户本地/会话级数据隔离处理 |
| NG-09 | 不实现 KNIME Hub、版本发布和协作空间 | 仅保留本地 session 和数据集管理 |
| NG-10 | 不实现 AI 助手完整能力 | 【V1.1 修订 FIX-12】可在顶部工具栏预留 AI 入口（次级入口，置灰/占位态），不占用左侧 Info/Nodes/Explorer/Monitor 四类 tab，不作为必需交付 |
| NG-11 | 不实现完整组件/元节点折叠体系 | 可预留分组能力，初期不要求复杂嵌套组件 |
| NG-12 | 不要求 WebGL 画布 | 本期自研 HTML/SVG 画布实现，重点是可用性和兼容性（见 5.5 FIX-08） |

### 2.3 主流程

```mermaid
flowchart TD
    A["打开应用"] --> B["选择或创建 Session"]
    B --> C["进入面板式工作台"]
    C --> D["左侧选择数据集或节点模板"]
    D --> E["拖拽或点击创建画布节点"]
    E --> F["在画布连接上游和下游节点"]
    F --> G["选择节点"]
    G --> H["右侧配置节点参数"]
    H --> I{"配置校验通过"}
    I -->|否| J["显示节点错误和修复提示"]
    I -->|是| K["运行节点或运行工作流"]
    K --> L["底部输出面板显示结果、SQL、日志"]
    L --> M["保存 Session 状态"]
```

### 2.4 数据流图

【V1.1 修订 FIX-14】明确 Session State 为前端内存态，最终经 API 落盘到 Storage。

```mermaid
flowchart LR
    U["用户"] --> FE["React 面板式工作台"]
    FE --> S1["Session State（前端内存态）"]
    S1 --> API["FastAPI"]
    FE --> API
    API --> ST["Storage"]
    API --> EN["Execution Engine"]
    ST --> DB["DuckDB / Parquet / JSON"]
    EN --> DB
    DB --> EN
    EN --> API
    API --> FE
    FE --> OUT["底部输出面板"]
```

### 2.5 工作流状态转换

```mermaid
stateDiagram-v2
    [*] --> 空工作台
    空工作台 --> 草稿 : 创建节点或导入数据
    草稿 --> 配置中 : 选择节点
    配置中 --> 待校验 : 修改配置
    待校验 --> 配置错误 : 校验失败
    待校验 --> 可执行 : 校验通过
    可执行 --> 执行中 : 运行节点/工作流
    执行中 --> 已执行 : 执行成功
    执行中 --> 执行失败 : 后端错误/数据错误
    已执行 --> 配置中 : 继续编辑
    执行失败 --> 配置中 : 修复配置
```

### 2.6 产品框架

```mermaid
flowchart TB
    Shell["WorkflowShell"]
    Shell --> Toolbar["顶部 WorkflowToolbar"]
    Shell --> Left["左侧 Icon Sidebar + Collapsible Panel"]
    Shell --> Canvas["中心 WorkflowCanvas"]
    Shell --> Right["右侧 NodeConfigPanel"]
    Shell --> Bottom["底部 NodeOutputPanel"]

    Left --> Info["Info"]
    Left --> Nodes["Node Repository"]
    Left --> Explorer["Data / Session Explorer"]
    Left --> Monitor["Workflow Monitor"]

    Canvas --> Node["WorkflowNode"]
    Canvas --> Edge["WorkflowConnection"]
    Canvas --> Menu["Context Menu / Quick Actions"]

    Right --> CommandConfig["复用 CommandEditor 能力"]
    Right --> Validation["配置校验"]

    Bottom --> Preview["Data Preview"]
    Bottom --> SQL["Generated SQL"]
    Bottom --> Logs["Execution Logs"]
    Bottom --> Diagnostics["Diagnostics"]
```

## 三、全局规则

### 3.1 布局规则

| 区域 | 规则 |
|------|------|
| 顶部工具栏 | 固定在顶部，承载保存、运行、撤销、重做、缩放、导入、设置、后端状态 |
| 左侧图标栏 | 类似 KNIME，使用图标按钮切换 Info、Nodes、Explorer、Monitor |
| 左侧展开面板 | 默认宽度建议 320-360px，可折叠；切换 tab 时内容替换 |
| 中心画布 | 占据主工作区，支持拖拽节点、连接线、选择、平移、缩放 |
| 右侧配置面板 | 默认宽度建议 400-520px，可折叠；选中节点后显示配置 |
| 底部输出面板 | 默认高度建议 260-360px，可折叠；运行后自动展开 |
| 移动端 | 不要求完整画布生产力能力，但必须避免文本重叠和关键操作不可达 |

### 3.2 全局异常处理

| 异常场景 | 处理方式 | 提示文案要求 |
|---------|---------|-------------|
| 后端离线 | 顶部状态显示 offline，运行按钮禁用或提示 mock 模式 | 明确显示当前服务地址 |
| Session 未创建 | 禁用导入、保存、运行等依赖 session 的操作 | 提示先创建或选择 session |
| 节点未连接 | 节点显示 warning，右侧配置面板显示修复项 | 指出缺少上游或数据源 |
| 配置字段缺失 | 右侧表单字段内联错误，节点状态显示 error | 指出字段名和命令类型 |
| 执行失败 | 底部输出面板切换到错误日志 | 显示后端错误摘要和节点 ID |
| 旧会话迁移失败 | 进入兼容树模式或显示迁移诊断 | 不允许静默丢失 tree |
| 数据集被删除 | 相关节点显示 unresolved source | 指出缺失的数据集名称 |
| 循环连接 | 阻止保存或执行 | 提示工作流不能形成循环 |

### 3.3 全局交互

| 场景 | 交互方式 |
|------|---------|
| 单击节点 | 选中节点，右侧面板显示配置 |
| 双击节点 | 打开右侧配置面板，聚焦主要配置区域 |
| 拖拽节点模板到画布 | 创建对应节点并自动选中 |
| 从节点输出端口拖到另一个节点输入端口 | 创建主输入连接线并触发校验（本期仅 main 连接） |
| 运行节点 | 执行当前节点到目标步骤，底部显示结果 |
| 运行全部 | 执行可达工作流或当前主分支 |
| 删除节点 | 二次确认或支持撤销，相关连接同步删除 |
| 面板折叠 | 保留当前选择和面板状态 |
| 保存 | 保存 tree、canvas、panel、datasets、sqlHistory |

## 四、功能需求

### 4.1 面板式工作台外壳

#### 描述

系统必须提供类似 KNIME 的工作台外壳，将现有 `TopBar`、`Sidebar`、`Workspace` 拆分或重组为顶部工具栏、左侧面板、中心画布、右侧配置、底部输出。

#### 用户故事

作为数据分析人员，我希望在一个工作台中同时看到节点资源、工作流画布、节点配置和执行结果，以便搭建复杂数据流程时不频繁切换页面。

#### 前置条件

| 类型 | 条件 |
|------|------|
| 数据依赖 | 已有或新建 Session |
| 功能依赖 | 现有 `App.tsx` 状态能够被工作台 shell 管理 |
| 技术依赖 | React、TypeScript、Tailwind 保持可用 |

#### 后置条件

- 应用默认进入面板式工作台。
- 原有 workflow/sql/data 视图必须以面板、标签页或工作台模式保留。
- 面板尺寸和折叠状态应保存到 session 或本地设置。

#### 界面及交互

| 元素 | 类型 | 必填 | 默认值 | 校验规则 | 操作反馈 |
|------|------|------|--------|---------|---------|
| WorkflowToolbar | 顶部工具栏 | 是 | 显示 | 按钮状态受 session/backend/selection 控制 | hover tooltip，点击执行 |
| IconSidebar | 图标导航 | 是 | Info 或 Nodes 激活 | 只能有一个主 tab 激活 | 激活态高亮 |
| LeftPanel | 可折叠面板 | 是 | 展开 | 宽度有最小/最大值 | 折叠后只保留图标栏 |
| WorkflowCanvas | 中心画布 | 是 | 空或自动布局 | 节点不应溢出首屏不可访问 | 支持平移缩放 |
| NodeConfigPanel | 右侧面板 | 是 | 选中节点后展开 | 未选中时显示空状态 | 修改后触发校验 |
| NodeOutputPanel | 底部面板 | 是 | 未运行可折叠 | 有结果时自动展开 | 显示表格/SQL/日志 |

### 4.2 左侧资源面板

#### 描述

左侧面板必须学习 KNIME Sidebar 的图标 tab 模式，至少包含 Info、Nodes、Explorer、Monitor 四类内容。

#### 用户故事

作为用户，我希望通过左侧图标快速切换节点库、数据集、会话和执行监控，以便减少主画布上的干扰。

#### 子功能

| 子功能 | 说明 | 改动范围 |
|--------|------|----------|
| Info | 显示选中节点/连接/画布的摘要、字段、错误和帮助信息 | 前端 |
| Nodes | 提供节点模板搜索、分类和拖拽创建 | 前端，少量后端可选 |
| Explorer | 管理 session、datasets、schema、导入和删除（复用 `DataImport.tsx` 的 `DataImportModal` 与 `DatasetSchemaModal`） | 前端 + 后端复用 |
| Monitor | 显示运行状态、执行历史、错误、耗时和行数 | 前端 + 后端 |

### 4.3 节点资源库

#### 描述

系统必须将现有 `CommandType` 能力转化为可搜索、可拖拽的节点模板。初期节点模板可直接映射到一个带默认命令的 `OperationNode`。

#### 节点模板

【V1.1 修订 FIX-01、FIX-02】更正 SQL Query 的映射（`query` 非 CommandType），补齐 `save`、`multi_table` 两个实际存在的 CommandType。

| 分类 | 节点模板 | 映射 CommandType | 说明 |
|------|----------|------------------|------|
| Input | Data Source | `source` | 选择已有 dataset 或导入数据 |
| Prepare | Filter | `filter` | 条件过滤 |
| Prepare | Sort | `sort` | 排序 |
| Prepare | Transform | `transform` | 字段转换 |
| Combine | Join | `join` | 数据集或节点结果连接（第二输入经配置面板表达，见 2.1） |
| Aggregate | Group | `group` | 分组聚合 |
| Reshape | Pivot | `pivot` | 透视表，若当前后端未完整支持则标为待实现 |
| Output | View | `view` | 字段选择、排序、limit |
| Output | Export | `export` | 导出结果 |
| Output | Multi-Table | `multi_table` | 多表/多结果输出，底部 Complex Data tab 展示 |
| Setup | Save | `save` | 将节点结果保存为新的 dataset/中间表 |
| Setup | Define Variable | `define_variable` | 定义变量 |
| Advanced | Custom | `custom` | 自定义 Python/SQL 片段，需安全限制 |
| Advanced | SQL Query | `custom`（执行经后端 `/query` 端点） | 保留 SQL Studio 能力。**注意：`query` 是后端 API 端点，不是 CommandType；节点本身以 `custom` 承载 SQL 文本** |

> 说明：`CommandType` 全集见 `types.ts:3`。本表已覆盖全部 13 个取值，无遗漏。

### 4.4 中心工作流画布

#### 描述

中心区域必须从树形列表改为节点画布。画布节点表达处理步骤，连接线表达主数据流方向。**本期兼容当前树形执行模式（仅 main 主输入链路），完整 DAG 多输入延后**（见 2.1 FIX-06）。

#### 数据兼容规则

| 规则 | 说明 |
|------|------|
| 旧会话兼容 | 如果 session state 中只有 `tree`，前端必须自动生成 `canvas.nodes` 和 `canvas.connections` |
| tree 保留 | 初期后端执行仍可以使用 `tree`，画布操作通过适配器更新 tree |
| layout 持久化 | 节点坐标、缩放、面板状态必须保存 |
| 连接合法性 | 阻止循环、孤立必需输入、重复主输入 |
| 多输入处理 | 【V1.1 修订 FIX-06】Join 节点的第二输入**只通过右侧配置面板选择**，画布连接线本期仅表达单一 main 主输入 |

### 4.5 右侧节点配置面板

#### 描述

右侧配置面板必须承载当前 `CommandEditor` 的核心配置能力，并根据选中节点类型展示对应表单。未选中节点时显示空状态；选中多个节点时显示批量操作或摘要。

**【V1.1 修订 FIX-07】节点粒度约束（原 OQ-02 定稿）：** 一个画布节点对应**一个 `OperationNode`**，该 OperationNode 可包含**多个 Command**（Operation Stack）。`WorkflowCanvasNode.operationNodeId` 为一对一映射；`templateId` 表示创建该节点时使用的模板（决定默认首个 Command 类型）。多 Command 节点在右侧以 Step Outline 形式编辑。

#### 配置内容

| 节点类型 | 配置内容 | 改动范围 |
|----------|----------|----------|
| Data Source | dataset、alias、note、schema 快捷入口 | 前端 + 后端复用 |
| Filter | dataSource、filterRoot、变量选择、条件组 | 前端 |
| Join | join target（含第二输入选择）、join type、ON builder、suffix | 前端 + 后端校验 |
| Transform | mappings、simple/python 模式、输出字段 | 前端 + 后端安全校验 |
| Group | groupBy、aggregations、having、output table | 前端 + 后端 |
| View | view fields、sorts、limit、多表预览 | 前端 + 后端 |
| Export | 输出格式、文件名、导出范围 | 前端 + 后端 |
| Multi-Table | 子表定义、各子表来源 | 前端 + 后端复用 |
| Save | 目标 dataset 名称、覆盖策略 | 前端 + 后端复用 |
| Custom/SQL | SQL/Python 编辑、预览、风险提示 | 前端 + 后端 |

### 4.6 底部输出面板

#### 描述

底部输出面板必须学习 KNIME NodeOutput 模式，集中显示选中节点或最近执行节点的结果、端口输出、SQL、日志、错误和诊断。

#### 输出标签

【V1.1 修订 FIX-05】统一端点为 `/sessions/{session_id}/...`。

| 标签 | 内容 | 数据来源 |
|------|------|----------|
| Data | `DataPreview` 或 `ComplexDataPreview` | `/execute` |
| SQL | 当前节点或命令生成 SQL | `/generate_sql` |
| Logs | 执行耗时、状态、后端错误 | `/execute` 响应和前端日志 |
| Diagnostics | 数据源解析、节点警告、session 检查 | `/sessions/{session_id}/diagnostics` |
| History | SQL history 和 workflow run history | `sqlHistory`，新增 run history（后端 session 文件持久化，见 FIX-09） |

### 4.7 顶部工具栏

#### 描述

顶部工具栏必须整合当前 `TopBar` 的 session、设置、导入、后端状态能力，并新增画布常用操作。

#### 工具栏按钮

| 按钮 | 操作 | 状态规则 | 改动范围 |
|------|------|----------|----------|
| Save | 保存 session state | 有 session 时可用 | 前端 + 后端复用 |
| Run Node | 运行选中节点 | 单选可执行节点时可用 | 前端 + 后端复用 |
| Run All | 运行当前工作流 | 工作流校验通过时可用 | 前端 + 后端 |
| Stop | 中断执行 | 有运行中任务时可用，初期可仅预留 | 前端 + 后端可选 |
| Undo/Redo | 撤销/重做画布操作 | 有历史栈时可用 | 前端 |
| Zoom In/Out/Fit | 缩放画布 | 画布加载后可用 | 前端 |
| Import Data | 打开导入弹窗（`DataImportModal`） | 有 session 时可用 | 前端 + 后端复用 |
| Settings | 打开设置 | 始终可用 | 前端 |
| SQL Studio | 打开 SQL 面板/模式 | 有 session 时可用 | 前端 + 后端复用 |
| AI（预留） | 【V1.1 修订 FIX-12】AI 助手入口 | 本期置灰/占位，不必交付 | 前端（预留） |

### 4.8 后端执行与持久化

#### 描述

后端必须在兼容现有 API 的基础上支持新的工作流文档结构、画布布局保存、节点状态诊断和图结构校验。初期执行仍可通过适配后的 `tree` 完成。

**【V1.1 修订 FIX-04】现状说明：** `backend/main.py` 的 `POST /sessions/{session_id}/state` 以 `state: dict = Body(...)` 原样接收，`GET` 直接返回存储的 dict，**没有 pydantic 模型过滤**。因此新增 `canvas`、`panelState`、`runHistory` 字段**天然可透传持久化**，无需扩展模型。相关检查项的工作内容应为「确认透传生效并补回归测试」，而非「扩展模型放行字段」。

#### 数据对象建议

| 对象 | 字段 | 说明 |
|------|------|------|
| WorkflowDocument | `version`, `tree`, `canvas`, `panelState`, `sqlHistory`, `runHistory` | 保存完整工作台状态 |
| WorkflowCanvasState | `nodes`, `connections`, `viewport` | 保存画布节点、连接、缩放和平移 |
| WorkflowCanvasNode | `id`, `operationNodeId`, `templateId`, `position`, `size`, `state`, `ports` | 可视化节点 |
| WorkflowConnection | `id`, `sourceNodeId`, `sourcePortId`, `targetNodeId`, `targetPortId`, `kind` | 节点连接 |
| WorkflowNodeStatus | `configured`, `dirty`, `running`, `success`, `error`, `disabled` | 节点状态 |
| WorkflowRunHistoryItem | `id`, `nodeId`, `startedAt`, `durationMs`, `status`, `rowCount`, `errorMessage` | 执行历史 |

### 4.9 迁移与兼容

#### 描述

历史会话必须可打开。没有画布布局的数据，系统应自动从 `tree` 生成节点坐标和连接，并标记为兼容迁移。

#### 迁移规则

| 场景 | 处理方式 | 检查点 |
|------|----------|--------|
| 只有 tree | 自动生成 canvas | 节点数量等于 tree 非 root 节点数量 |
| tree 中 setup 节点 | 映射为 Data Setup/Data Source 节点组 | setup 下游连接正确 |
| commands 多于 1 个 | 节点显示为 Operation Stack，右侧保留 Step Outline | 命令顺序不变 |
| 缺少 datasets | 节点显示 unresolved | 不阻止打开 session |
| 保存后再打开 | 使用 canvas 布局 | 坐标、缩放、面板状态恢复 |

## 五、逐项工作检查清单

> 【V1.1 修订 FIX-10】每个 P0 项补充「验收样例」列，给出可断言的最小输入/输出。

### 5.1 调研与设计

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| RD-01 | [ ] 待检查 | 产品/前端 | 对照 KNIME `WorkflowPage.vue` 梳理工作台区域 | 顶部、左侧、中心、右侧、底部均有明确映射 |
| RD-02 | [ ] 待检查 | 产品/前端 | 对照 KNIME `Sidebar.vue` 梳理左侧 tab 模式 | Info、Nodes、Explorer、Monitor 四类入口明确 |
| RD-03 | [ ] 待检查 | 产品/前端 | 对照 KNIME `NodeRepository.vue` 梳理节点资源库 | 搜索、分类、描述、拖拽创建规则明确 |
| RD-04 | [ ] 待检查 | 产品/前端 | 对照 KNIME `WorkflowPanel.vue` 梳理画布和右侧配置面板 | 画布、上下文菜单、SplitPanel 规则明确 |
| RD-05 | [ ] 待检查 | 产品/后端 | 梳理现有 `/execute`、`/generate_sql`、`/sessions/{session_id}/state` API | 确认哪些 API 可复用、哪些需扩展 |
| RD-06 | [ ] 待检查 | 产品/测试 | 为每个模块定义验收标准 | PRD 中每个核心模块有验收项 |

### 5.2 数据模型与状态管理

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 | 验收样例 |
|----|------|----------|----------|------------|----------|
| DM-01 | [ ] 待检查 | 前端 | 在 `types.ts` 增加 `WorkflowDocument`、`WorkflowCanvasState`、`WorkflowCanvasNode`、`WorkflowConnection` 类型 | 类型可表达节点位置、连接、端口、状态、viewport | `tsc --noEmit` 通过；类型可构造含 2 节点 1 连接的对象 |
| DM-02 | [ ] 待检查 | 前端 | 保留现有 `OperationNode` 和 `Command` 类型 | 现有命令编辑器不因类型变更失效 | `CommandEditor` 单测不回退 |
| DM-03 | [ ] 待检查 | 前端 | 实现 tree 到 canvas 的适配器 | 旧 session 打开后自动生成节点和连接 | 输入含 3 个非 root 节点的 tree → 输出 3 个 canvas 节点、2 条 main 连接 |
| DM-04 | [ ] 待检查 | 前端 | 实现 canvas 操作回写 tree 的适配器 | 新增、删除、重命名、连接后 tree 可用于现有执行 | 画布加 1 filter 节点 → tree 中对应 OperationNode 存在且 command.type=filter |
| DM-05 | [ ] 待检查 | 前后端 | 扩展 session state 保存 `canvas` 和 `panelState` | 保存并刷新后画布布局恢复 | POST 含 canvas 的 state → GET 返回相同 canvas |
| DM-06 | [ ] 待检查 | 后端 | 【V1.1 FIX-04】**确认** state 接口已原样透传新增字段（非扩展模型） | 旧请求不报错，新字段不丢失 | POST `{tree, canvas, panelState}` → GET 完整返回三字段 |
| DM-07 | [ ] 待检查 | 后端 | `storage.py` 保存和读取新增 workflow 字段 | `state.json` 中包含 tree、canvas、panelState | 落盘文件 JSON 含三个 key |
| DM-08 | [ ] 待检查 | 前端 | 引入节点状态模型 | 节点可显示 idle、dirty、running、success、error、disabled | 6 种状态各有对应渲染样式 |
| DM-09 | [ ] 待检查 | 前端 | 引入选择状态模型 | 支持选中节点、连接、空画布、多选 | 多选 2 节点 → selectedObjectIds 长度为 2 |
| DM-10 | [ ] 待检查 | 前端 | 引入撤销/重做状态栈 | 新增、删除、移动、连接、配置变更可撤销 | 新增节点后 undo → 节点消失，redo → 复现 |

### 5.3 工作台外壳和布局

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| UI-01 | [ ] 待检查 | 前端 | 新建或重构 `WorkflowShell` | 页面结构为 toolbar/sidebar/canvas/right/bottom |
| UI-02 | [ ] 待检查 | 前端 | 重构 `App.tsx` 中工作台相关状态 | session、datasets、tree、canvas、panel 状态边界清晰 |
| UI-03 | [ ] 待检查 | 前端 | 顶部工具栏替代或重组 `TopBar` | 原有 session、settings、backend status 功能保留 |
| UI-04 | [ ] 待检查 | 前端 | 实现左侧图标导航栏 | 图标按钮有 active、hover、tooltip、键盘可达 |
| UI-05 | [ ] 待检查 | 前端 | 实现左侧可折叠内容面板 | 宽度可调整，折叠后不影响画布 |
| UI-06 | [ ] 待检查 | 前端 | 实现右侧配置 SplitPanel | 宽度可调整，关闭后可通过节点重新打开 |
| UI-07 | [ ] 待检查 | 前端 | 实现底部输出 SplitPanel | 高度可调整，运行后自动展开 |
| UI-08 | [ ] 待检查 | 前端 | 实现面板状态保存 | 刷新后保留宽度、高度、折叠、激活 tab |
| UI-09 | [ ] 待检查 | 前端 | 响应式布局检查 | 1366x768、1440x900、移动端不出现文字重叠 |
| UI-10 | [ ] 待检查 | 前端 | 视觉风格统一 | 颜色、边框、字号与现有 Tailwind 风格一致，不一味照搬 KNIME |

### 5.4 左侧 Info / Nodes / Explorer / Monitor

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| LP-01 | [ ] 待检查 | 前端 | 实现 Info 面板 | 空画布、节点、连接分别显示不同摘要 |
| LP-02 | [ ] 待检查 | 前端 | Info 面板显示选中节点错误 | 未配置数据源、字段缺失、断连能显示 |
| LP-03 | [ ] 待检查 | 前端 | 实现 Nodes 面板搜索框 | 可按名称、分类、命令类型搜索 |
| LP-04 | [ ] 待检查 | 前端 | 实现节点模板分类 | Input、Prepare、Combine、Aggregate、Output、Setup、Advanced |
| LP-05 | [ ] 待检查 | 前端 | 实现节点模板拖拽到画布 | 拖拽后创建节点并选中 |
| LP-06 | [ ] 待检查 | 前端 | 实现点击节点模板创建节点 | 不支持拖拽环境仍可创建 |
| LP-07 | [ ] 待检查 | 前端 | 实现节点模板描述面板 | 显示输入、输出、参数和注意事项 |
| LP-08 | [ ] 待检查 | 前端 + 后端复用 | Explorer 显示 sessions 和 datasets | 可打开、导入、删除、编辑 schema |
| LP-09 | [ ] 待检查 | 前端 + 后端复用 | Explorer 保留 `DataImportModal`（`DataImport.tsx`）和 `DatasetSchemaModal` | 导入和 schema 修改行为不回退 |
| LP-10 | [ ] 待检查 | 前端 + 后端 | Monitor 显示最近运行历史 | 至少显示节点名、状态、耗时、行数、错误 |
| LP-11 | [ ] 待检查 | 后端 | 新增 run history 保存（后端 session 文件，见 FIX-09） | 刷新后可查看最近运行历史 |

### 5.5 中心画布

> 【V1.1 修订 FIX-08】本期画布**自研 SVG/HTML 实现，不引入 React Flow 等第三方画布库**（原 OQ-03 定稿）。理由：保持 bundle 可控、与现有 Tailwind 风格统一、便于深度定制端口与状态。性能目标：**单工作流不少于 100 个节点时拖拽/缩放仍流畅（交互帧不明显卡顿）**。

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| CV-01 | [ ] 待检查 | 前端 | 实现 `WorkflowCanvas` 基础渲染 | 能显示节点、连接、空状态 |
| CV-02 | [ ] 待检查 | 前端 | 实现画布节点组件 | 名称、类型图标、状态、端口、错误标记清晰 |
| CV-03 | [ ] 待检查 | 前端 | 实现连接线组件 | 连接线方向明确，选中态清晰 |
| CV-04 | [ ] 待检查 | 前端 | 实现节点拖拽移动 | 坐标保存，移动不误触配置 |
| CV-05 | [ ] 待检查 | 前端 | 实现画布平移和缩放 | 支持滚轮缩放、拖拽平移、fit view |
| CV-06 | [ ] 待检查 | 前端 | 实现节点选择 | 单选打开右侧配置，多选显示摘要 |
| CV-07 | [ ] 待检查 | 前端 | 实现连接创建（仅 main 主输入） | 从输出端口拖到输入端口可连线 |
| CV-08 | [ ] 待检查 | 前端 | 实现连接合法性校验 | 阻止循环、重复主输入、不兼容端口 |
| CV-09 | [ ] 待检查 | 前端 | 实现节点删除 | 节点和相关连接同步删除，可撤销 |
| CV-10 | [ ] 待检查 | 前端 | 实现右键菜单 | 至少支持 run、configure、delete、duplicate、view SQL |
| CV-11 | [ ] 待检查 | 前端 | 实现自动布局 | 旧 tree 迁移或用户点击 auto layout 后布局合理 |
| CV-12 | [ ] 待检查 | 前端 | 实现空画布引导 | 不使用营销式大卡片，提供实际创建入口 |
| CV-13 | [ ] 待检查 | 前端 | 实现 disabled 节点展示 | 与当前 `enabled` 语义一致 |
| CV-14 | [ ] 待检查 | 前端 | 实现节点状态刷新 | 运行时 running，成功 success，失败 error |

### 5.6 右侧节点配置面板

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| RC-01 | [ ] 待检查 | 前端 | 将 `CommandEditor` 嵌入右侧 NodeConfigPanel | 现有命令配置功能可访问 |
| RC-02 | [ ] 待检查 | 前端 | 为单命令节点提供简化配置视图 | 创建 Filter 节点时优先显示 Filter 配置 |
| RC-03 | [ ] 待检查 | 前端 | 保留多命令 Operation Stack 能力 | 历史多 command 节点可继续编辑 |
| RC-04 | [ ] 待检查 | 前端 | 实现节点基础信息编辑 | name、operationType、enabled 可编辑 |
| RC-05 | [ ] 待检查 | 前端 | 实现配置校验提示 | 错误同时显示在表单和画布节点上 |
| RC-06 | [ ] 待检查 | 前端 | 实现生成 SQL 入口 | 对当前节点/命令生成 SQL 并在底部 SQL tab 显示 |
| RC-07 | [ ] 待检查 | 前端 + 后端 | Python/custom 配置增加风险提示和执行限制说明 | 用户能看到风险，后端异常能返回明确错误 |
| RC-08 | [ ] 待检查 | 前端 | 多选时显示批量摘要 | 不误展示单节点表单 |
| RC-09 | [ ] 待检查 | 前端 | 未选中时显示空状态 | 提示选择节点，不出现空白白屏 |
| RC-10 | [ ] 待检查 | 前端 | 大面板模式 | 复杂配置可放大编辑，退出后状态保持 |

### 5.7 底部输出面板

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| OP-01 | [ ] 待检查 | 前端 | 新建 `NodeOutputPanel` 或重组现有右侧结果面板 | 输出从右侧迁移到底部 |
| OP-02 | [ ] 待检查 | 前端 + 后端复用 | Data tab 复用 `DataPreview` | 分页、列、行数正确 |
| OP-03 | [ ] 待检查 | 前端 + 后端复用 | Complex Data tab 复用 `ComplexDataPreview` | multi_table 结果可切换子表 |
| OP-04 | [ ] 待检查 | 前端 + 后端复用 | SQL tab 显示 `/generate_sql` 结果 | 错误时显示错误摘要 |
| OP-05 | [ ] 待检查 | 前端 | Logs tab 显示本次运行摘要 | 节点、命令、耗时、状态、行数 |
| OP-06 | [ ] 待检查 | 前端 + 后端 | Diagnostics tab 显示 session 诊断 | `/sessions/{session_id}/diagnostics` 可触发并展示 |
| OP-07 | [ ] 待检查 | 前端 | 运行后自动切到 Data 或 Logs | 成功显示 Data，失败显示 Logs |
| OP-08 | [ ] 待检查 | 前端 | 底部面板折叠时保留结果状态 | 重新展开结果不丢失 |

### 5.8 顶部工具栏

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| TB-01 | [ ] 待检查 | 前端 | 重组 `TopBar` 为 WorkflowToolbar | 原有 session 选择、设置入口保留 |
| TB-02 | [ ] 待检查 | 前端 + 后端复用 | Run Node 调用 `/execute` | 选中节点执行结果正确 |
| TB-03 | [ ] 待检查 | 前端 + 后端 | Run All 支持运行主流程 | 能执行到最后可达节点或显示待确认范围 |
| TB-04 | [ ] 待检查 | 前端 | Save 调用现有 state 保存 | 保存后状态无丢失 |
| TB-05 | [ ] 待检查 | 前端 | Undo/Redo 管理画布历史 | 节点新增、移动、删除、连线可撤销 |
| TB-06 | [ ] 待检查 | 前端 | Zoom 控件 | 放大、缩小、适配屏幕可用 |
| TB-07 | [ ] 待检查 | 前端 | Backend Status 显示 | mock/online/offline/checking 状态准确 |
| TB-08 | [ ] 待检查 | 前端 | SQL Studio 入口 | 可打开 SQL 工作区，不阻断画布 |

### 5.9 后端 API 和执行引擎

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| BE-01 | [ ] 待检查 | 后端 | 【V1.1 FIX-04】**确认** `/sessions/{session_id}/state` 已保存新增字段（接口为 raw dict，无需放行改造） | 新增 canvas/panelState 不被过滤 |
| BE-02 | [ ] 待检查 | 后端 | 【V1.1 FIX-04】仅在确有需要时为新字段补 pydantic 模型；否则保持 raw dict 并补测试 | 旧字段和新字段均可读写 |
| BE-03 | [ ] 待检查 | 后端 | 增加工作流图校验逻辑 | 可返回循环、断连、缺数据源、未知节点 |
| BE-04 | [ ] 待检查 | 后端 | `/execute` 支持画布目标节点上下文 | targetNodeId 与画布节点映射正确 |
| BE-05 | [ ] 待检查 | 后端 | 如需要，新增 graph-to-tree 转换服务（本期仅 main 链路） | 后端可接收 WorkflowDocument 并执行 |
| BE-06 | [ ] 待检查 | 后端 | `/generate_sql` 支持画布选中命令 | 生成 SQL 对应当前节点/命令 |
| BE-07 | [ ] 待检查 | 后端 | 扩展 `/sessions/{session_id}/diagnostics` | 包含 canvas 节点、连接、状态、source resolution |
| BE-08 | [ ] 待检查 | 后端 | 增加 workflow run history 保存（session 文件） | Monitor 刷新后仍有历史 |
| BE-09 | [ ] 待检查 | 后端 | 导出接口保持兼容 | `/export` 对目标节点结果仍可用 |
| BE-10 | [ ] 待检查 | 后端 | SQL Studio 不回退 | `/query` 和 `sqlHistory` 行为保持 |
| BE-11 | [ ] 待检查 | 后端 | 自定义 Python 执行安全复核 | 明确限制、错误返回和测试覆盖 |
| BE-12 | [ ] 待检查 | 后端 | 大数据预览分页不回退 | page、pageSize、totalCount 正确 |

### 5.10 迁移、导入导出和兼容

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| MG-01 | [ ] 待检查 | 前端 | 旧 session 自动生成画布 | 无 canvas 的 session 可打开 |
| MG-02 | [ ] 待检查 | 前端 | 旧 OperationTree 命令顺序保持 | 多 command 节点顺序不变 |
| MG-03 | [ ] 待检查 | 前端 + 后端 | 保存后 state.json 包含迁移后的 canvas | 刷新布局不重新随机生成 |
| MG-04 | [ ] 待检查 | 前端 | 操作导入导出支持新结构 | 导出的 JSON 可再导入 |
| MG-05 | [ ] 待检查 | 前端 | 数据集删除后的节点显示缺失状态 | 不导致应用崩溃 |
| MG-06 | [ ] 待检查 | 前端 + 后端 | schema 修改后相关节点重新校验 | 字段变化能反映在错误提示中 |

### 5.11 测试和质量

> 实际可用脚本（`package.json`）：`npm run test:frontend`（vitest --run）、`npm run test:backend`（cd backend && pytest -q）、`npm run test:ci`、`npm run test:e2e`（playwright）。旧 session 测试数据位于 `DataModelBuildeV2-main/test_data/test_sessions`。

| ID | 状态 | 改动范围 | 工作内容 | 逐项检查点 |
|----|------|----------|----------|------------|
| QA-01 | [ ] 待检查 | 测试/前端 | 增加 canvas 数据适配器单元测试 | tree-to-canvas、canvas-to-tree 覆盖 |
| QA-02 | [ ] 待检查 | 测试/前端 | 增加面板状态测试 | 折叠、尺寸、tab 保存恢复 |
| QA-03 | [ ] 待检查 | 测试/前端 | 增加节点创建和连接测试 | 模板创建、连线、删除、撤销 |
| QA-04 | [ ] 待检查 | 测试/前端 | 增加右侧配置面板测试 | 配置修改能更新节点命令 |
| QA-05 | [ ] 待检查 | 测试/前端 | 增加底部输出面板测试 | 成功/失败运行切换 tab 正确 |
| QA-06 | [ ] 待检查 | 测试/后端 | 增加 workflow state 保存读取测试 | 新旧 state 兼容 |
| QA-07 | [ ] 待检查 | 测试/后端 | 增加图校验测试 | 循环、断连、缺数据源可识别 |
| QA-08 | [ ] 待检查 | 测试/后端 | 增加 execute/generate_sql 兼容测试 | 原有 API 行为不回退 |
| QA-09 | [ ] 待检查 | 测试/E2E | 增加完整流程 Playwright 测试（`npm run test:e2e`） | 导入数据、创建节点、连接、配置、运行、查看结果 |
| QA-10 | [ ] 待检查 | 测试/E2E | 增加旧 session 迁移测试 | 加载 `test_data/test_sessions` 旧数据成功 |
| QA-11 | [ ] 待检查 | 测试/UI | 增加响应式和视觉检查 | 主要尺寸无重叠、画布非空、面板可用 |
| QA-12 | [ ] 待检查 | 测试/回归 | 运行现有 frontend/backend 测试 | `npm run test:frontend` 和 `npm run test:backend` 通过 |

## 六、接口和数据字典

### 6.1 WorkflowDocument

| 字段名 | 类型 | 必填 | 说明 | 示例值 |
|--------|------|------|------|--------|
| version | string | 是 | 工作流文档结构版本 | `"workflow-document-1"` |
| tree | OperationNode | 是 | 兼容现有执行引擎的操作树 | `{ id: "root", ... }` |
| canvas | WorkflowCanvasState | 是 | 画布节点、连接和视口 | `{ nodes: [], connections: [] }` |
| panelState | WorkflowPanelState | 否 | 面板尺寸、折叠、激活 tab | `{ leftTab: "nodes" }` |
| selectedObjectIds | string[] | 否 | 最近选择对象 | `["node_1"]` |
| runHistory | WorkflowRunHistoryItem[] | 否 | 工作流运行历史（后端 session 文件持久化，见 FIX-09） | `[]` |

### 6.2 WorkflowCanvasNode

> 【V1.1 修订 FIX-07】`operationNodeId` 与 `OperationNode` 一对一；一个节点可含多个 Command。

| 字段名 | 类型 | 必填 | 说明 | 示例值 |
|--------|------|------|------|--------|
| id | string | 是 | 画布节点 ID | `"canvas_node_1"` |
| operationNodeId | string | 是 | 对应 `OperationNode.id`（一对一） | `"op_123"` |
| templateId | string | 是 | 节点模板 ID（决定默认首个 Command 类型） | `"filter"` |
| x | number | 是 | 画布横坐标 | `240` |
| y | number | 是 | 画布纵坐标 | `120` |
| width | number | 否 | 节点宽度 | `180` |
| height | number | 否 | 节点高度 | `72` |
| state | WorkflowNodeStatus | 是 | 节点状态 | `"dirty"` |
| inputPorts | WorkflowPort[] | 否 | 输入端口 | `[]` |
| outputPorts | WorkflowPort[] | 否 | 输出端口 | `[]` |

### 6.3 WorkflowConnection

> 【V1.1 修订 FIX-06】本期画布仅创建和校验 `kind: "main"` 连接；`reference`、`variable` 仅作结构预留，不在画布交互中产生。

| 字段名 | 类型 | 必填 | 说明 | 示例值 |
|--------|------|------|------|--------|
| id | string | 是 | 连接 ID | `"conn_1"` |
| sourceNodeId | string | 是 | 来源节点 ID | `"node_a"` |
| sourcePortId | string | 是 | 来源端口 ID | `"out"` |
| targetNodeId | string | 是 | 目标节点 ID | `"node_b"` |
| targetPortId | string | 是 | 目标端口 ID | `"in"` |
| kind | string | 是 | 连接类型：main（本期使用）、reference、variable（预留） | `"main"` |

### 6.4 API 调整建议

【V1.1 修订 FIX-04、FIX-05】统一路由前缀；澄清 state 接口现状。

| API | 当前状态 | 调整要求 | 改动范围 |
|-----|----------|----------|----------|
| `GET /sessions/{session_id}/state` | 已存在，返回 raw dict | 旧数据缺字段时已不报错（返回 `{}`），无需改造 | 后端（确认+测试） |
| `POST /sessions/{session_id}/state` | 已存在，`Body(dict)` 原样接收 | 新增 `canvas`、`panelState`、`runHistory` 天然透传，无需放行 | 后端（确认+测试） |
| `POST /execute` | 已存在 | 支持画布节点目标映射；保持旧请求兼容 | 后端 |
| `POST /generate_sql` | 已存在 | 支持从右侧配置或底部 SQL tab 调用 | 前端 + 后端 |
| `GET /sessions/{session_id}/diagnostics` | 已存在 | 增加 canvas 图校验和节点状态信息 | 后端 |
| `POST /query` | 已存在 | SQL Studio / SQL Query 节点执行入口（非 CommandType），保持不回退 | 后端 |
| `POST /workflow/validate` | 建议新增 | 返回图结构、配置和数据源校验结果 | 后端 |
| `GET /workflow/node_templates` | 可选新增 | 如模板需后端动态提供时使用 | 后端可选 |

## 七、验收标准

| 模块 | 验收条件 | 优先级 |
|------|----------|--------|
| 工作台外壳 | 应用默认显示顶部工具栏、左侧图标栏、中心画布、右侧配置、底部输出 | P0 |
| 旧会话兼容 | 加载 `test_data/test_sessions` 中只有 `tree` 的历史 session 能打开并自动生成画布，节点数=tree 非 root 节点数 | P0 |
| 节点资源库 | 用户可以搜索并创建 Source、Filter、Join、Group、Transform、View、Save、Multi-Table 节点（覆盖全部 CommandType） | P0 |
| 画布 | 用户可以移动节点、创建 main 连接、选择节点、删除节点、缩放和平移；100 节点下交互流畅 | P0 |
| 右侧配置 | 选中节点后可以编辑对应命令配置，且原有 CommandEditor 核心能力不丢失 | P0 |
| 执行 | 选中节点运行后，底部输出面板显示正确数据、行数、错误或日志 | P0 |
| SQL | 当前节点可以生成 SQL 并在底部 SQL tab 查看 | P0 |
| 保存 | 刷新后 session、节点位置、连接、面板状态、命令配置不丢失 | P0 |
| 后端兼容 | 原有 `/upload`、`/execute`、`/query`、`/generate_sql`、session API 不回退 | P0 |
| 图校验 | 循环、断连、缺数据源、缺字段可被识别并提示 | P0 |
| Monitor | 最近执行记录能显示节点、状态、耗时、行数和错误，刷新后仍存在 | P1 |
| 撤销重做 | 节点新增、移动、删除、连接支持撤销重做 | P1 |
| 响应式 | 常见桌面尺寸无文本重叠、面板不可达、画布空白问题 | P1 |
| 测试 | `npm run test:frontend`、`npm run test:backend` 通过，关键 E2E 通过 | P0 |

## 八、里程碑

【V1.1 修订 FIX-11】重排里程碑，拉开到 2026/06–08，避免阶段堆叠。

| 阶段 | 范围 | 计划时间 | 状态 |
|------|------|----------|------|
| 阶段 1 | PRD、技术调研、数据模型设计、开放问题定稿、改造方案确认 | 2026/06 上旬 | 进行中 |
| 阶段 2 | 工作台外壳、左侧面板、画布基础、旧 session 自动布局 | 2026/06 下旬 | 规划中 |
| 阶段 3 | 节点资源库、右侧配置面板、底部输出面板 | 2026/07 上旬 | 规划中 |
| 阶段 4 | 后端状态扩展确认、图校验、run history、诊断增强 | 2026/07 下旬 | 规划中 |
| 阶段 5 | E2E、回归测试、响应式 QA、文档和交付 | 2026/08 | 规划中 |

## 九、开放问题

【V1.1 修订】OQ-01、OQ-02、OQ-03、OQ-07 已在本版定稿并移入正文，下表保留剩余开放问题。

| ID | 问题 | 影响 | 建议 owner | 状态 |
|----|------|------|------------|------|
| OQ-01 | 初期多输入/DAG 执行范围 | 影响后端执行引擎改造范围 | 产品 + 后端 | 已定稿：仅 tree-compatible 主输入（见 2.1） |
| OQ-02 | 画布节点粒度（Command vs OperationNode） | 影响节点资源库和右侧配置复杂度 | 产品 + 前端 | 已定稿：节点=1 OperationNode（见 4.5） |
| OQ-03 | 是否引入 React Flow 等画布库 | 影响开发速度、bundle 和自定义程度 | 前端 | 已定稿：自研 SVG/HTML（见 5.5） |
| OQ-04 | Run All 的范围是全画布、当前连通分量，还是当前选中节点的下游 | 影响工具栏和执行语义 | 产品 + 后端 | 待定 |
| OQ-05 | Custom/Python 节点是否保留，是否需要沙箱限制 | 影响安全和测试 | 后端 | 待定 |
| OQ-06 | 操作导入导出是否导出 canvas 布局 | 影响兼容和用户迁移 | 产品 + 前端 | 待定 |
| OQ-07 | 运行历史存前端 state 还是后端 session 文件 | 影响刷新后的可恢复性 | 前端 + 后端 | 已定稿：后端 session 文件（见 6.1） |
| OQ-08 | 移动端是否只提供查看能力，还是允许编辑画布 | 影响响应式范围 | 产品 | 待定 |

## 十、修订历史

| 版本 | 时间 | 修订内容 |
|------|------|----------|
| V1.0.0 | 2026/06/06 | 创建文档，完成 KNIME 面板式工作流参考、DataModel 兼容策略、前后端逐项检查清单 |
| V1.1.0 | 2026/06/06 | 对照实际代码库修订：更正 CommandType（去除误用的 `query`、补 `save`/`multi_table`）、更正 DataImport 文件命名、澄清 state 接口已透传无需扩展模型、统一 `/sessions/{session_id}` 路由、前置定稿 OQ-01/02/03/07、补验收样例与性能目标、重排里程碑、统一品牌名。本版为过渡版，最终定稿版另存为 `prd-v1-final.md`。 |
