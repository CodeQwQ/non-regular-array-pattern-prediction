> 文件基本信息：修改方案-工程上传_UI编码修复.md  
> 用途：记录服务器测试阶段发现的工程上传、UI 偏离和 PowerShell 编码问题的修改方案。  
> 状态：实现与本地门禁完成；真实 HFSS/服务器验收待执行。  
> 基线：requirements.md v0.2、architecture.md v0.4、api.md v0.5、UI.html、验证规范.md v0.2。  
> 维护：方案状态、审批结论、实现 commit、测试证据和发布结论必须持续回填；修改本文件时同步根目录索引、变更追踪矩阵和验收场景清单。

# 工程上传、UI 和控制台编码修改方案

## 1. 方案状态与审批门禁

| 项目 | 内容 |
|---|---|
| 方案编号 | CHG-001～CHG-004 |
| 当前状态 | 已批准 |
| 提出日期 | 2026-11-30 |
| 当前代码基线 | `8a00b1c` |
| 审批人 | 用户 |
| 审批时间 | 2026-11-30 |
| 批准结论 | 全部同意 |
| 实现分支 | 审批后创建 `feature/fix-project-upload-ui-encoding` |
| 发布状态 | 本地门禁完成；服务器人工验收待执行；远端推送待本次文档回填后执行 |

用户已批准本方案，允许按本文件修改基线、实现代码、执行测试和推送远端。

本次实现已按批准范围完成。开发机未伪造真实 HFSS/COM 结果；相关场景继续标记为 `pending_external`，必须在服务器交互式 Windows/HFSS 会话中执行。

## 2. 已确认的问题

### CHG-001 工程绑定方式不符合实际使用流程

`requirements.md`、`api.md` 的业务流程要求用户通过资源管理器选择 HFSS 工程。当前 Vue 页面只有绝对路径文本框，无法按设计完成选择。

当前 `api.md` 的 API-001 还规定系统不上传、不复制工程文件，现有 `RealHFSSAdapter` 直接使用服务器绝对路径。这与“用户在本地浏览器选择文件，后端复制到固定目录”的新方案冲突，必须在审批后同步修改基线。

### CHG-002 正式页面偏离 UI 原型

当前 `frontend/src/App.vue` 和 `frontend/src/style.css` 是简化的浅色双栏卡片页面，没有落实 `UI.html` 中的侧边栏、项目列表、顶部状态区、工程文件卡片、训练区、任务状态区和结果工具栏。该偏离属于实现缺陷。

### CHG-003 PowerShell 中文错误不可读

HTTP JSON 和磁盘日志已有 UTF-8 设置，但 Python 标准输出、标准错误、HFSS worker 输出和启动脚本没有统一设置 Windows UTF-8 控制台编码。绑定失败时需要同时保证 PowerShell、前端错误区和 `arraylab.log` 可读。

### CHG-004 测试维护阶段的变更追踪缺口

本次修改需要先经过本方案审批，再进入实现、测试和远端推送。实现期间必须保留方案编号、commit、测试报告、服务器验收记录和回滚信息。

## 3. 目标业务流程

```text
本地浏览器资源管理器选择 .aedt
        ↓
浏览器上传文件内容
        ↓
后端写入项目固定目录
        ↓
后端使用服务器副本执行路径校验和 HFSS COM 绑定
        ↓
项目进入 ready_to_train
```

浏览器只负责选择和上传文件内容，不需要读取客户端绝对路径。HFSS 始终打开服务器上的副本。服务器上的项目目录建议使用以下结构：

```text
data/
└─ projects/
   └─ <project_id>/
      └─ hfss/
         └─ <原始文件名>.aedt
```

第一阶段上传对象为单个 `.aedt` 文件。若工程引用外部三维模型、材料库、数据文件或脚本，服务器仍必须预先具备这些依赖；工程压缩包上传属于后续扩展，不在本次默认范围内。

## 4. 修改内容

### 4.1 工程上传和绑定

拟修改后端和接口如下：

- `POST /api/v1/projects` 增加 `multipart/form-data` 输入，字段为 `project_file` 和可选 `project_name`。
- 保留现有 JSON 绝对路径输入作为服务器本地维护和兼容入口，避免破坏已有自动化契约测试。
- 上传成功后先写入临时文件，校验扩展名和文件可读性，再原子移动到项目固定目录。
- 生成项目记录后，将服务器副本路径传给现有 HFSS 适配层。
- 上传失败、文件无效、磁盘不可写和 HFSS 绑定失败都返回统一错误结构，并清理未完成的临时文件。
- 项目记录保存服务器副本路径和原始文件名，训练 runner 使用服务器副本。
- 前端提供“选择 HFSS 工程”和“绑定工程”两个明确动作，选择完成后展示文件名和绑定状态。

拟新增错误码：

```text
PROJECT_UPLOAD_INVALID
PROJECT_UPLOAD_FAILED
PROJECT_FILE_UNAVAILABLE
```

### 4.2 UI 按原型重构

以 `UI.html` 的页面结构、颜色变量、间距、状态样式和控件层级为视觉基线，重构 `frontend/src/App.vue` 和 `frontend/src/style.css`：

- 恢复左侧项目导航、搜索和项目状态列表。
- 恢复顶部项目标题、说明、连接状态和状态 pill。
- 恢复 HFSS 文件卡片、文件图标、文件名、绑定状态和选择按钮。
- 恢复训练控制区、任务阶段、分支状态和操作按钮。
- 恢复阵列输入、模式选择、结果工具栏、方向图和预测/验证对比区域。
- 所有状态和结果来自真实 API。
- 删除固定路径、演示数据、演示任务、`setTimeout` 模拟流程和原型提示语。
- 保留 JSON 优先、手工表输入、结果下载、部分成功和错误恢复行为。
- 错误区域显示错误码、中文消息和可追溯的任务标识。

### 4.3 UTF-8 控制台和日志

- 在 `backend/server.py` 启动服务前配置 `sys.stdout`、`sys.stderr` 为 UTF-8，并使用可控的错误替换策略。
- 在正式启动脚本设置 `chcp 65001`、`PYTHONUTF8=1` 和 `PYTHONIOENCODING=utf-8`。
- 将启动脚本纳入版本化部署文件，避免服务器继续使用临时旧脚本。
- 为 `arraylab` logger 增加 UTF-8 控制台 handler，同时保留 UTF-8 文件 handler。
- PowerShell 输出包含时间、级别、项目 ID、任务 ID、错误码和中文消息。
- HTTP JSON 继续使用 `ensure_ascii=False` 和 `charset=utf-8`。
- 不修改实验 `hfss.py` 的业务算法，只处理主进程和 worker 的输出编码。

### 4.4 文档和索引

审批通过并实现后同步：

- `requirements.md` 的工程绑定流程和输入说明。
- `architecture.md` 的项目源文件存储、上传边界和 HFSS 副本路径。
- `api.md`、`openapi.yaml` 的 multipart 请求、错误码和响应行为。
- `UI.html` 相关交互说明或补充 UI 追踪编号。
- `变更追踪矩阵.md`、`验收场景清单.md`、根目录索引和前端/后端目录索引。
- 部署说明、启动脚本和服务器人工验收记录模板。

## 5. 测试方案

### 自动化测试

- 上传成功后固定目录存在 `.aedt` 副本，项目绑定使用副本路径。
- 空文件、非 `.aedt`、上传中断、目录不可写和 HFSS 绑定失败均能恢复。
- 保留 JSON 绝对路径兼容入口的契约测试。
- OpenAPI 请求体、响应和错误码契约测试。
- 前端选择文件、显示文件名、绑定、取消、错误和状态恢复 E2E 测试。
- UI 原型主要结构、控件名称、加载态、错误态和真实 API 调用 E2E 测试。
- 中文 HTTP 错误按 UTF-8 解码测试。
- UTF-8 控制台 handler 和启动脚本静态检查。
- `arraylab.log` 中包含中文消息、错误码、项目 ID、任务 ID 和 traceback。

### 服务器人工验收

- `AC-001`：服务器交互式 Windows 会话和 HFSS 环境。
- `AC-002`：浏览器选择并上传真实 `.aedt`，后端复制到固定目录并成功绑定。
- `AC-006`：注入绑定失败，PowerShell、页面和日志均能读出中文原因。
- `AC-015`、`AC-021`、`AC-024`、`AC-027`：按 UI 原型检查真实状态、结果和失败恢复。

## 6. 实施顺序和交付门禁

审批后使用独立分支 `feature/fix-project-upload-ui-encoding`，实现 Agent 与独立验证 Agent 分离。

建议分为以下可回退 commit：

1. `feat(api): add project upload and server copy [CHG-001]`
2. `refactor(ui): align workbench with UI prototype [CHG-002]`
3. `fix(runtime): normalize Windows UTF-8 output [CHG-003]`
4. `test(docs): record regression evidence and indexes [CHG-004]`

每个 commit 都必须同步文件头、目录索引、追踪矩阵和受影响测试。实现完成后依次执行：

```text
pytest -q
python scripts/check_project_controls.py
npm run build
npm run test:e2e
```

HFSS 真实绑定、COM、训练、验证和数值结果仍需在服务器执行并归档 `RUN-YYYYMMDD-HHMM-<AC>` 证据。所有自动化门禁通过、服务器人工验收记录完整且无 P0/P1 缺陷后，才允许推送远端。

## 7. 审批记录

审批确认内容：

1. 是否同意改为“浏览器选择 `.aedt` 并上传，后端复制到固定项目目录后绑定 HFSS”。
2. 是否接受第一阶段只上传单个 `.aedt`，外部依赖文件由服务器预先准备。
3. 是否同意保留 JSON 绝对路径作为兼容入口。
4. 是否同意按 `UI.html` 重构正式 Vue 页面，并删除全部演示逻辑。
5. 是否同意将启动脚本纳入项目并统一使用 UTF-8 控制台设置。

审批结论：全部同意。  
审批意见：按本方案执行。  
批准日期：2026-11-30。

## 8. 实施回填与本地门禁证据

### 8.1 原子提交

| Commit | 目的 | 关联 |
|---|---|---|
| `ae0c9e2` | 工程上传副本、multipart API、UTF-8 运行时和启动脚本 | CHG-001、CHG-003 |
| `5d488de` | 按 `UI.html` 重构 Vue 工作台、文件选择和真实 API 流程 | CHG-002 |
| `a4626a0` | 修复评价路由 JSON payload 解析并补充 HTTP 回归测试 | CHG-001、CHG-004 |

### 8.2 开发机验证结果

执行目录：仓库根目录 `E:\非规则阵列前后端开发`；前端命令在 `frontend/` 执行。

```text
py -3.12 -m pytest -q                 60 passed, 1 deselected
py -3.12 scripts/check_project_controls.py  PROJECT CONTROLS PASSED
npm run build                         passed
npm run test:e2e                      5 passed
```

`pytest` 仅产生 Python 3.12 `cgi` 弃用警告；当前服务器基线为 Python 3.11/3.12，不影响本次门禁。独立验证 Agent 在不修改工作区的情况下复跑以上门禁并确认一致。

### 8.3 未完成的发布前验收

- `AC-001～AC-006`、`AC-020`、`AC-025～AC-027` 的真实 HFSS/COM、并发和方向图数值验收仍为 `pending_external`。
- `QA-CHG-001` 的真实工程绑定和 `QA-CHG-004` 的服务器 PowerShell 中文显示仍需人工记录 `RUN-YYYYMMDD-HHMM-<AC>`、commit、环境、路径、日志和审批结论。
- `QA-CHG-003` 的自动化流程已 5/5 通过；UI 视觉复核仍需按 `UI.html` 在服务器浏览器完成。
