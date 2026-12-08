# MoneyMemo 架构说明

本文档基于当前 `main` 分支代码整理，描述 MoneyMemo 的实际分层、主要数据流、数据约束、现有风险，以及下一阶段的演进方向。它记录的是“代码现在如何工作”，最后一部分才描述“建议如何演进”。

## 1. 架构结论

MoneyMemo 是一个原生 iOS 记账应用，采用以 SwiftUI 为界面、ViewModel 为状态中心、Repository 为远程数据边界的轻量 MVVM 架构：

```text
Screen (SwiftUI View)
        ↓
ViewModel ( ObservableObject )
        ↓
Repository (Supabase / PostgREST)
        ↓
PostgreSQL
```

同时有两条旁路：

- `AIService` 从新增账单页面直接调用智谱 GLM 视觉接口，再把识别结果回填到表单。
- `SettingsView` 直接调用 `SettingsRepository`，重置数据时又直接调用 `TransactionRepository`。

这种结构适合当前单用户原型，功能入口清楚、改动集中；但界面仍然承担了部分业务编排，且用户身份、分类关联、金额精度和统计刷新尚未形成统一约束。

## 2. 功能与代码映射

| 用户能力 | 当前实现 | 主要代码 |
| --- | --- | --- |
| 账本首页 | 收支概览、分类卡片、最近 10 条记录 | `Screen/AccountBook/AccountBookScreen.swift` |
| 新增账单 | 分类、类型、金额、日期、备注 | `Screen/AccountBook/View/Tv/TransactionView.swift` |
| OCR 记账 | 相册选图后调用 GLM，回填表单并由用户确认保存 | `AI/AIService.swift`、`AI/AIResult.swift` |
| 修改账单 | 编辑页按输入变化自动保存 | `TransactionView.swift`、`TransactionRepository.swift` |
| 删除账单 | 首页和列表支持侧滑删除与确认弹窗 | `AccountBookViewModel.swift` |
| 分类查询 | 按收入/支出、预设分类、日期范围筛选 | `SaleFilterView.swift`、`SaleView.swift` |
| 收支统计 | 周/月/年/全部/自定义范围，双系列柱状图 | `Screen/Statistics /StatisticsView.swift` |
| 分类构成 | 收入/支出切换，环形饼图与排行 | `CategoryCompositionView.swift` |
| 外观与显示 | 深色模式、货币符号、0/1/2 位小数 | `AppSettings.swift`、`SettingsView.swift` |
| 其他 | 关于页、重置全部交易 | `AboutView.swift`、`SettingsView.swift` |

说明：

- 货币设置改变的是全局显示符号，当前没有记录每笔交易的币种，也没有汇率换算。
- “分类”是服务端预设数据；客户端支持筛选和选择，但没有完整的新增、编辑、删除分类流程。
- 收支图当前使用 Swift Charts 的双系列 `BarMark`，不是折线图。

## 3. 技术栈

- 界面：SwiftUI、Swift Charts、UIKit 图片选择器
- 状态与异步：`ObservableObject`、`@Published`、Swift Concurrency
- 远程数据：`supabase-swift`、PostgREST、PostgreSQL
- OCR：智谱 `glm-4.6v` HTTP API
- 最低部署版本：iOS 26.2
- 工程形态：单一 App target，无独立测试 target

`supabase-swift` 同时链接了 Auth、Functions、Realtime、Storage 等产品，但当前业务代码只使用 PostgREST 风格的查询和更新能力，没有登录流程。

## 4. 当前运行时结构

```mermaid
flowchart TB
    App[MoneyMemoApp] --> Splash[SplashView]
    App --> Home[HomeView]
    App --> AppSettings[AppSettings]
    App --> AccountBookVM[AccountBookViewModel]

    Home --> AccountBook[账本]
    Home --> Statistics[统计]
    Home --> Settings[设置]

    AccountBook --> AccountBookVM
    AccountBookVM --> AccountBookRepo[AccountBookRepository]
    AccountBookVM --> TransactionRepo[TransactionRepository]

    Statistics --> StatisticsVM[StatisticsViewModel]
    StatisticsVM --> AccountBookRepo

    Settings --> SettingsRepo[SettingsRepository]
    Settings --> TransactionRepo

    TransactionView[新增/编辑账单] --> AccountBookVM
    TransactionView --> AIService[AIService]

    AccountBookRepo --> Supabase[Supabase / PostgREST]
    TransactionRepo --> Supabase
    SettingsRepo --> Supabase
    Supabase --> PostgreSQL[(PostgreSQL)]

    AIService --> GLM[智谱 GLM API]
```

### 4.1 目录职责

| 目录 | 职责 |
| --- | --- |
| `Constant` | 创建 Supabase 客户端，读取本地密钥配置 |
| `Extension` | 金额、颜色、遮罩等无状态扩展 |
| `Model` | 交易、分类、设置、用户及新增/修改请求模型 |
| `Resource` | App Icon、强调色和图片资源 |
| `Screen` | 按账本、统计、设置等业务区域组织的 SwiftUI 页面和组件 |
| `Utils` | 时间范围、金额清洗、货币符号、图片压缩 |
| `AI` | GLM 请求、响应解析和 AI 结果模型 |
| `ViewModel` | 页面状态、聚合计算和数据加载入口 |
| `Repository` | Supabase 表访问与写入命令 |

当前依赖方向总体为 `Screen → ViewModel → Repository`。`Model` 被各层共享，`Extension` 和 `Utils` 处于更低的通用层。

### 4.2 状态归属

- `AppSettings` 由 App 注入，管理深色模式、货币和显示精度。
- `AccountBookViewModel` 由 App 注入，保存交易列表与分类，并被账本、编辑、筛选和设置页面共享。
- `StatisticsViewModel` 由统计页自己创建，独立重新请求交易和分类。
- 账单编辑表单、统计时间范围、筛选条件等短生命周期状态，保存在各自的 SwiftUI 页面中。

这使账本修改后会重新加载共享的 `AccountBookViewModel`，但统计页拥有另一份交易数组；切换页面或重新进入统计页时需要再次刷新。

## 5. 主要数据流

### 5.1 启动

1. `MoneyMemoApp` 创建 `AppSettings` 和共享的 `AccountBookViewModel`。
2. 启动页显示约 2 秒。
3. 并行读取用户 `1` 的远程设置，加载后更新 `AppSettings`。
4. 进入 `HomeView`，由三个 Tab 分别加载所需数据。

启动页计时和设置读取没有建立完成依赖，因此设置读取慢于 2 秒时，首页可能先以默认显示配置出现，随后再切换。

### 5.2 新增、修改和删除账单

```mermaid
sequenceDiagram
    participant V as TransactionView
    participant VM as AccountBookViewModel
    participant TR as TransactionRepository
    participant DB as Supabase

    V->>VM: addTransaction(...)
    VM->>TR: createTransaction(TransactionCreate)
    TR->>DB: INSERT transaction
    VM->>DB: 重新读取交易和分类
    DB-->>VM: 最新数组
    VM-->>V: @Published 更新界面
```

编辑页监听表单快照变化，合法时调用更新接口并重新加载。新增与编辑都由 View 侧组织输入，`AccountBookViewModel` 负责写操作和刷新，这与纯 ViewModel 架构略有偏差。

### 5.3 筛选查询

交易筛选在客户端内存中完成：

1. `SaleFilter` 保存类型、分类集合和可选日期范围。
2. `AccountBookViewModel.filteredTransactions(filter:)` 依次过滤类型、分类和日期。
3. `SaleView` 将结果交给列表渲染。

对于当前数据量，这种方式简单且交互即时；数据增长后，改为服务端筛选和分页更合适。

### 5.4 统计

```mermaid
sequenceDiagram
    participant V as StatisticsView
    participant VM as StatisticsViewModel
    participant R as AccountBookRepository
    participant DB as Supabase

    V->>VM: refresh(range, categoryType)
    VM->>R: fetchCategories()
    VM->>R: fetchTransactions(userID)
    VM->>VM: 时间过滤、收支汇总、按日聚合
    VM->>VM: 按分类汇总
    VM-->>V: 更新图表数组
```

日期切换会重新拉取全部用户交易，分类类型切换只重算已有的分类数据。图表层再把 `Decimal` 转为 `Double` 交给 Swift Charts。

### 5.5 OCR 记账

```mermaid
sequenceDiagram
    participant U as 用户
    participant V as TransactionView
    participant AI as AIService
    participant GLM as GLM API

    U->>V: 选择消费截图
    V->>AI: recognizeTransaction(image)
    AI->>AI: 缩放、JPEG 压缩、Base64
    AI->>GLM: 携带客户端 API Key 请求
    GLM-->>AI: JSON 文本
    AI-->>V: AIResult 回调
    V->>V: 回填金额、日期、分类、标题和类型
    U->>V: 人工确认后保存
```

识别结果不会直接落库，必须经过表单确认，这是正确的交互边界。但当前请求由客户端直连第三方 API，真实 GLM 密钥会进入安装包和运行时请求头。

## 6. 数据模型

根据 Repository 中访问的表名，当前数据至少包括以下三张表。

### `transaction`

| 字段 | 当前含义 |
| --- | --- |
| `id` | 交易主键 |
| `userID` | 用户编号，业务代码固定为 `1` |
| `name` | 交易标题 |
| `categoryID` | 实际保存的是分类名称字符串 |
| `amount` | 金额 |
| `type` | `0 = 支出`，`1 = 收入` |
| `date` | 交易时间 |
| `remark` | 可选备注 |

### `category`

| 字段 | 当前含义 |
| --- | --- |
| `id` | 分类数字主键 |
| `name` | 分类名称，同时被交易表当作关联键 |
| `systemIcon` | SF Symbols 名称 |
| `backgroundColor` | 分类背景色字符串 |
| `color` | 分类颜色字符串 |

### `settings`

| 字段 | 当前含义 |
| --- | --- |
| `id` | 设置主键 |
| `userID` | 用户编号，默认查询 `1` |
| `darkMode` | `0/1` 的布尔存储 |
| `currency` | `CNY`、`USD` 或 `HKD` |
| `decimalDigits` | 显示小数位数 |

Repository 中没有数据库迁移或建表 SQL，因此完整 Schema、外键、索引和行级安全策略无法只从当前仓库复现。

## 7. 现有优点

1. **业务区域清楚**：账本、统计、设置按功能分目录，页面与组件边界易定位。
2. **数据访问集中**：所有远程表访问都经过 Repository，没有在多数 View 中直接拼 SQL 或 PostgREST 查询。
3. **数据模型简单**：Codable 模型直接对应表字段，原型阶段开发速度高。
4. **异步接口一致**：Supabase 调用主要使用 `async/await`，状态对象大多标记 `@MainActor`。
5. **OCR 有人工确认**：AI 只负责草稿回填，最终保存仍由用户控制。
6. **设置即时反馈**：`AppSettings` 使用 `@Published` 和环境对象，显示设置可以直接驱动多个页面。

## 8. 高优先级问题

### P0：服务端密钥进入客户端

`AIService` 直接使用智谱 API Key 请求第三方服务。移动端无法真正隐藏密钥，拿到安装包或抓包即可提取。生产环境应改为：

```text
iOS → Supabase Edge Function → GLM API
```

GLM 密钥只保存在 Edge Function 的服务端 secret 中。客户端只携带可公开的 Supabase 配置，并依赖用户会话与 RLS 鉴权。

同时检查所有曾暴露过的密钥并立即轮换；仅在本地 `.gitignore` 中排除 `Secrets.swift` 不能撤销已经泄露或分发过的值。

### P0：没有真实用户身份

业务代码固定使用 `userID: 1`，`SettingsRepository` 也默认用户 `1`，但 Auth 产品没有被调用。更严重的是：

- 统计和账本只查询固定用户。
- `deleteAllTransactions()` 删除的是所有 `id != 0` 的交易，而不是当前用户的交易。
- 如果数据库没有严格 RLS，任何持有发布密钥的客户端都可能跨用户读写。

在支持多用户或公开发布前，必须接入 Supabase Auth、从会话取得当前用户，并让删除、查询和更新全部带用户条件。

### P1：分类关联使用名称

`Category.id` 是整数，`Transaction.categoryID` 却是字符串并保存分类名称。分类重命名会造成历史交易失联；同名分类也会产生歧义。应改为 `category_id` 数值外键，并让数据库拒绝无效分类。

### P1：金额类型不一致

- 读取模型使用 `Decimal`。
- 新增和更新 DTO 使用 `Double`。
- 图表聚合后再转 `Double`。

浮点转换可能引入舍入误差。建议数据库使用定点数或明确精度的 `NUMERIC`，Swift 内部统一 `Decimal` 或整数最小货币单位，只在图表渲染边界转换。

新增账单页还提供了单笔交易的单位菜单，但 `selectedCurrency` 只改变当前表单文字，`TransactionCreate` 没有币种字段，保存后也不会保留该选择。应暂时移除这个菜单，或把交易币种纳入正式数据契约。

### P1：状态源重复

账本和统计分别持有交易副本。新增、删除或重置后，统计页和其他入口可能短时间显示旧数据。可引入一个共享的 `TransactionStore`，或者建立明确的通知/刷新机制，避免每个页面各拉一次全量数据。

### P1：日期边界不统一

- 账本概览使用左闭右开 `[start, end)`。
- 统计时间范围使用闭区间 `<= end`。
- 自定义筛选在 UI 层把结束日期扩到当天 `23:59:59`。

建议统一采用左闭右开区间，例如 `[dayStart, nextDayStart)`，避免 `23:59:59` 漏掉最后一秒内数据。

### P2：错误被日志吞掉

多数失败路径只执行 `print`，界面没有加载状态、空态区分或可恢复错误提示。编辑自动保存也会使用 `try?` 忽略失败。应把错误转换为页面状态，并提供重试入口。

### P2：统计在客户端全量计算

每次刷新月份或年份时都会拉取该用户全部交易，再在内存中过滤和聚合。数据规模增大后需要：

- 服务端按时间范围过滤。
- 数据库索引 `(userID, date)` 和 `(userID, type, categoryID, date)`。
- 使用 Postgres RPC/视图返回收支汇总与分类汇总。

### P2：缺少可测试边界

Repository 是具体单例，AIService 也是单例，ViewModel 没有协议依赖或依赖注入入口；工程没有测试 target。建议先为 Repository 定义协议，再补时间范围、汇总、金额格式化和 OCR JSON 映射测试。

## 9. 目标架构

在不改变 SwiftUI 技术栈的前提下，建议逐步演进为：

```mermaid
flowchart TB
    View[SwiftUI Views] --> Store[Feature Store / ViewModel]
    Store --> UseCase[Use Cases]
    UseCase --> Repos[Repository Protocols]
    UseCase --> AI[OCR Use Case]

    Repos --> SupabaseRepo[Supabase Repositories]
    AI --> Edge[Supabase Edge Function]

    SupabaseRepo --> API[PostgREST / RPC]
    Edge --> GLM[GLM API]
    API --> DB[(PostgreSQL + RLS)]
```

建议边界：

- **View**：只负责布局和用户事件，不直接调用 Repository。
- **Store/ViewModel**：维护页面加载、选择、错误和结果状态。
- **Use Case**：承载新增账单、汇总统计、筛选和 OCR 回填等业务规则。
- **Repository Protocol**：隔离 Supabase、缓存和测试实现。
- **Edge Function**：持有第三方 OCR 密钥，统一处理限流、超时、返回结构和服务端日志。
- **Database**：通过迁移管理 Schema、外键、索引和 RLS。

一个更稳定的共享数据层可以包含：

```text
SessionStore        当前登录用户与会话
TransactionStore    交易主数据，负责变更后广播
SettingsStore       设置读写与乐观更新
StatisticsStore     只保存派生统计结果
OCRClient           调用 Edge Function，返回可校验 DTO
```

## 10. 建议的演进顺序

### 阶段一：先消除安全问题

1. 轮换已经暴露的 GLM 密钥。
2. 新建 Edge Function 代理 GLM，把密钥放到服务端 secret。
3. 接入 Supabase Auth，或明确把应用限制为受控单用户版本。
4. 为所有表启用并验证 RLS。
5. 修正“清空交易”为用户范围删除。

### 阶段二：稳定数据契约

1. 增加数据库迁移目录与初始 Schema。
2. 交易改用分类数值外键。
3. 金额统一为 `Decimal` 与 `NUMERIC`。
4. 把 AI 的 `1/2` 类型转换为明确 DTO 枚举，避免与交易的 `0/1` 混用。
5. 统一日期区间为左闭右开。

### 阶段三：收敛状态与错误处理

1. 合并账本和统计的交易真相源。
2. 给页面增加 loading、empty、error 状态。
3. 把设置读写从 View 移到设置 Store。
4. 将编辑自动保存失败反馈给用户。

### 阶段四：可测试与可扩展

1. 为 Repository 和 OCR 定义协议。
2. 增加单元测试 target。
3. 补时间范围、汇总、金额格式化和 AI JSON 映射测试。
4. 将统计聚合迁移到 Postgres RPC，并为大列表增加分页。
5. 需要多币种账本时，引入交易币种与汇率快照，而不是只替换显示符号。

## 11. 本地运行与配置

1. 使用 Xcode 打开 `MoneyMemo.xcodeproj`。
2. 从仓库中的 `MoneyMemo/Constant/Secrets.example.swift` 创建本地 `Secrets.swift`。
3. 填写 Supabase 配置和开发期 OCR 配置。
4. 确认数据库已有 `transaction`、`category`、`settings` 表及对应字段。
5. 选择 iOS 26.2 或更高版本模拟器构建。

不要提交真实的 `Secrets.swift`。长期方案是只把可公开的 Supabase URL/发布密钥放在客户端，把第三方服务密钥放在 Edge Function 的服务端环境变量中。

## 12. 工程验证现状

当前仓库没有测试目录或 XCTest/Swift Testing target，因此没有可执行的自动化回归测试。架构文档中的行为结论来自源码静态分析；涉及 Supabase 远程数据的行为仍需使用有效本地配置进行端到端验证。
