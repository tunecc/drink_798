# water-notice Specification

## Purpose

定义应用内轻提示（开始接水、结算、消费记录，以及登录与账号操作的结果和校验提示）的统一呈现方式：所有轻提示使用同一个悬浮在顶部的水主题通知，而不是各页面各自调用 GetX snackbar。本规格只定义提示的外观、位置、停留、排队和关闭规则，不定义何时应该提示，也不改变各提示的触发条件与文案内容。

## Requirements

### Requirement: All transient prompts use the shared notice

应用内的全部轻提示 SHALL 经由同一个通知组件（`WaterNotice`）显示；`lib/` 中 SHALL NOT 直接调用 `Get.snackbar` 或其它 snackbar / toast 接口。替换调用点时，各提示的触发条件与正文 SHALL 与替换前一致。

#### Scenario: No direct snackbar calls remain

验收：A1

- **WHEN** 在仓库根目录执行 `grep -rn "Get.snackbar" lib`
- **THEN** 没有任何输出
- **AND** 轻提示统一由 `WaterNotice` 提供

#### Scenario: Existing prompts keep their triggers and text

验收：A10

- **WHEN** 登录、账号管理、首页或诊断对话框触发了替换前已有的轻提示
- **THEN** 通知在同样的条件下出现
- **AND** 正文与替换前一致
- **AND** 原标题带有正文之外的信息（如“登录异常”）时，该信息并入正文而不是丢失

#### Scenario: Start and settle success

验收：A5

- **WHEN** 开始接水成功
- **THEN** 顶部出现成功通知“开始接水”
- **WHEN** 结算成功
- **THEN** 顶部出现成功通知“已结算”

### Requirement: Notice uses the water-theme card surface

通知 SHALL 是水主题卡片：卡面使用 `HomePalette.card`，圆角 18，带 1 逻辑像素的 `hairline` 描边和阴影；左侧 SHALL 有一个 36×36 的圆形图标底；正文 SHALL 使用 `HomePalette.ink`。通知 SHALL NOT 显示“成功 / 提示 / 错误 / 失败 / 已复制”这类只表示类型的标题行。

#### Scenario: Card surface in both colour schemes

验收：A3

- **WHEN** 在浅色模式和深色模式下显示一条通知
- **THEN** 卡面颜色等于 `HomePalette.card`，圆角为 18，带 1 像素 `hairline` 描边和阴影
- **AND** 左侧有一个 36×36 的圆形图标底
- **AND** 正文颜色等于 `HomePalette.ink`，且不出现只表示类型的标题文字

#### Scenario: Compact screens and long text

验收：A12

- **WHEN** 在 320×568、textScale 1.3 下显示通知，正文为多行文本
- **THEN** 通知不出现布局溢出，正文自动换行
- **AND** 通知高度超过屏幕高度的 40% 时内部可以滚动
- **AND** 深色模式下同样成立

### Requirement: Notice kinds are distinguishable by icon

通知 SHALL 支持成功、通知、警告、错误四种类型，四者的图标互不相同。图标在各自图标底上的对比度在浅色和深色模式下均 SHALL 不低于 3:1。成功、警告、错误三种语义色 SHALL 两两色相相差不低于 20° 且彩度不低于 0.3；通知类 SHALL 使用品牌蓝（`brandInk`）。正文在卡面上的对比度 SHALL 不低于 4.5:1。

#### Scenario: Four kinds are legible

验收：A4

- **WHEN** 在浅色和深色模式下各显示成功、通知、警告、错误四种类型的通知
- **THEN** 四种类型的图标互不相同
- **AND** 每个图标在其图标底上的对比度不低于 3:1
- **AND** 三种语义色两两色相相差不低于 20°、彩度不低于 0.3，通知类使用品牌蓝
- **AND** 正文在卡面上的对比度不低于 4.5:1

### Requirement: Notice floats at the top below the page header

通知 SHALL 悬浮在屏幕顶部：上边缘位于状态栏安全区下方 72 逻辑像素处（带顶栏的页面下边缘在 56，首页顶部的状态行在接水时连同进度条下边缘在 66，都在它上方），左右各留 16 逻辑像素，宽屏下最大宽度 520 并居中。通知 SHALL 是根 Overlay 条目而不是路由：它显示在对话框、底部弹层和被压栈页面之上，不遮挡底部操作区，也不随软键盘上移；通知显示期间的页面返回与关闭操作 SHALL NOT 被通知拦截。

#### Scenario: Position below the header on every page

验收：A2

- **WHEN** 在首页、带顶栏的页面（如账号管理）或登录页触发一条轻提示
- **THEN** 通知上边缘位于状态栏安全区下方 72 逻辑像素处，左右边距各 16
- **AND** 通知不与首页底部的主操作按钮、底部功能按钮重叠
- **AND** 首页“正在接水中”时通知不遮挡状态胶囊与顶部进度条

#### Scenario: Above dialogs and without blocking navigation

验收：A11

- **WHEN** 在故障诊断对话框内点击“复制全部”
- **THEN** “诊断信息已复制到剪贴板”的通知显示在对话框上方
- **WHEN** 通知显示期间，从账号管理发起的手机号登录成功并返回
- **THEN** 回到账号管理页，返回操作不被通知拦截

### Requirement: Notice stays for a readable time and can be dismissed

通知 SHALL 在触发后 240 毫秒内滑入。默认停留时长 SHALL 为：成功 2 秒；通知 3.5 秒；消费记录、警告、错误 5 秒。成功类提示（包括原先显式指定 1 秒的备注保存提示）SHALL 统一停留 2 秒；其余调用点显式指定时长时 SHALL 使用该时长。显示期间通知 SHALL NOT 有循环动画。轻点通知或向上滑动 SHALL 立即关闭；正文长到可以滚动时，从正文中间起手的上滑 SHALL 先滚动正文，滚到底后继续上滑才关闭，轻点 SHALL 随时关闭。

#### Scenario: Default durations and entrance

验收：A7

- **WHEN** 分别触发成功、通知、消费记录、警告、错误类型的通知
- **THEN** 通知在 240 毫秒内滑入
- **AND** 它们分别在 2 秒、3.5 秒、5 秒、5 秒、5 秒后自动收起
- **AND** 成功类提示（含备注保存提示）为 2 秒，其余显式指定时长的调用点保持原时长，显示期间没有循环动画

#### Scenario: Tap or swipe closes the notice

验收：A8

- **WHEN** 轻点正在显示的通知，或在通知上向上滑动
- **THEN** 通知立即关闭
- **AND** 正文长到可以滚动时，从正文中间起手的上滑先滚动正文，滚到底后继续上滑才关闭；轻点随时关闭

### Requirement: Notices are shown one at a time in order

同一时刻 SHALL 只显示一条通知。一条通知显示期间触发的新通知 SHALL 按触发顺序排队，在前一条收起后依次出现。与正在显示或排队中的通知类型和正文都相同的通知 SHALL NOT 重复排队。

#### Scenario: Prompts queue in order

验收：A9

- **WHEN** 一条通知仍在显示时连续触发两条不同的通知
- **THEN** 同一时刻只有一条通知
- **AND** 三条通知按触发顺序依次出现

#### Scenario: Identical prompts are not repeated

验收：A9

- **WHEN** 正在显示或排队中的通知与再次触发的通知类型和正文都相同
- **THEN** 该通知不重复出现

### Requirement: Consumption record is a bill-style notice

接水结算并取到本次账单后，应用 SHALL 以账单式通知显示本次消费：第一行为“本次消费”与右侧的本次金额，金额放大、加粗并使用品牌蓝；有积分抵扣时第二行显示“积分抵扣 ¥x.xx”，钱包同时支付时该行追加“ · 钱包支付 ¥x.xx”；预估水量可见且估算水量大于 0 时另起一行显示“水量约 …”。预估水量关闭时 SHALL NOT 出现水量文字。本次未产生费用时 SHALL 只显示“本次未产生费用”，不显示金额与水量。金额、抵扣和估算水量的取值 SHALL 与账单式呈现之前一致。

#### Scenario: Consumption with score and wallet

验收：A6

- **WHEN** 结算后取到本次账单，含积分抵扣与钱包支付，且预估水量可见
- **THEN** 第一行显示“本次消费”与放大、加粗的品牌蓝金额
- **AND** 第二行显示“积分抵扣 ¥x.xx · 钱包支付 ¥x.xx”
- **AND** 另起一行显示“水量约 …”

#### Scenario: Estimate hidden

验收：A6

- **WHEN** 预估水量关闭
- **THEN** 通知不出现“水量约”

#### Scenario: Zero-cost session

验收：A6

- **WHEN** 本次接水未产生费用
- **THEN** 通知只显示“本次未产生费用”
- **AND** 不显示金额与水量

### Requirement: Notice is announced to assistive technology

通知 SHALL 带有实时区域（live region）语义，正文 SHALL 可被读屏读取。

#### Scenario: Live region semantics

验收：A13

- **WHEN** 一条通知显示在屏幕上
- **THEN** 通知节点带 `isLiveRegion` 语义
- **AND** 正文可以被读屏读取
