# 目标

对 drink_798（Flutter 智能饮水客户端）做一次「清水主题」驱动的整体 UI 交互与动效升级：在保留现有水主题视觉资产、业务逻辑、无障碍基线与发布能力的前提下，统一两套视觉体系，补齐页面转场、弹层/对话框、状态与数据反馈、列表微交互、加载骨架屏与接水仪式感，让整体观感更精致、交互反馈更明确、动效成体系，并精修深色模式。

## 现状摸底（2026-12-25，只读调查结论）

- **视觉两套体系并存**：首页、账号页、钱包页、积分与消费记录页、用水历史页、设置弹层、设备详情弹层已采用「水主题」——
  令牌见 [home_palette.dart](lib/features/home/home_palette.dart)（`HomeT` / `HomePalette`，配色按 WCAG 相对亮度实算），
  共用组件见 [water_ui.dart](lib/features/shared/water_ui.dart)（`WaterPageScaffold` / `WaterCard` / `WaterIconBadge` / `WaterSelectionMark` / `WaterPillTabs` / `showWaterSheet` 等）。
  而登录页 [login_page.dart](lib/features/login/login_page.dart)、扫码页 [scanner_page.dart](lib/features/scanner/scanner_page.dart)、
  表单控件 [app_form_fields.dart](lib/core/widgets/app_form_fields.dart) 仍走旧 `AppTheme`（[app_theme.dart](lib/core/theme/app_theme.dart) 的 `#2196F3` 蓝），与首页观感割裂。
- **动效覆盖稀薄**：全项目仅约 31 处动画相关代码，集中在：首页接水气泡 `_BubbleAnimation`、下拉刷新水滴 `WaterRefreshIndicator`、
  顶部通知 `WaterNotice`、扫码扫描线、积分记录页折叠 `AnimatedSize`/`AnimatedSwitcher`/`AnimatedRotation`、首页状态胶囊（300ms）与背景（800ms）的 `AnimatedContainer`。
  缺失：统一页面转场（全部 `Get.to` 走默认路由）、自定义底部弹层/对话框动效、列表与卡片入场、按钮按压反馈与触感反馈（未见 `HapticFeedback`）、
  骨架屏（加载态为 `CircularProgressIndicator`）、余额/积分/用水数字变化动效、主题切换平滑过渡。依赖里的 `lottie` 未使用。
- **交互组件不统一**：底部弹层混用 `showCupertinoModalBottomSheet`（home_page：设备管理/设备详情/设置）、`showModalBottomSheet`（water_estimate_settings_sheet）、
  `showWaterSheet`（wallet_page 两处确认弹层）；对话框全部是原生 `showDialog`（M3 默认样式，见 home_page / device_failure_dialog / account_page / login_page）；
  弹层内仍有 `ListTile` 等默认样式控件；启动阶段只有 `FutureBuilder` + `CircularProgressIndicator`（main.dart）。
- **测试约束**：约 9000 行 UI 组件测试锁定现有视觉契约：
  [home_page_ui_test.dart](test/features/home/home_page_ui_test.dart)（4919 行，断言对比度、表面层次 1.15:1、背景渐变锚点、主按钮外观、控件 key）、
  [login_page_ui_test.dart](test/features/login/login_page_ui_test.dart)、[water_notice_test.dart](test/features/shared/water_notice_test.dart)、
  [wallet_page_test.dart](test/features/wallet/wallet_page_test.dart)、[score_records_page_test.dart](test/features/records/score_records_page_test.dart)、
  [usage_history_page_test.dart](test/features/usage/usage_history_page_test.dart)、[account_page_test.dart](test/features/account/account_page_test.dart)、
  [account_page_cards_test.dart](test/features/account/account_page_cards_test.dart)、[device_detail_sheet_test.dart](test/features/home/device_detail_sheet_test.dart)、
  [water_estimate_settings_test.dart](test/features/settings/water_estimate_settings_test.dart)、[app_form_fields_test.dart](test/core/widgets/app_form_fields_test.dart)。
  同时覆盖 320×568 小屏、1.3 倍字号、深色模式。视觉重做必须同步评估/更新这些断言，且不得降低可访问性下限。
- 既有行为文档：[home-page-ui spec](docs/openspec/specs/home-page-ui/spec.md)、[login-page-ui spec](docs/openspec/specs/login-page-ui/spec.md)、
  [account-management spec](docs/openspec/specs/account-management/spec.md)。

# 已确认决策（2026-12-25 用户回答）

- **Q1 改造策略 = A 渐进式全面升级**：保留现有水主题骨架、业务逻辑与控制器，先建统一设计令牌 + 动效体系，再逐页升级；测试同步演进。
- **Q2 视觉风格 = A 深化「清水」主题**：延续浅蓝水感与现有对比度令牌，增加层次光影、玻璃/半透明质感、微渐变、更精致的排版与间距层级。
- **Q3 动效范围（全选）**：转场与弹层、状态与数据反馈、列表与微交互（含触感）、加载与接水仪式感。
- **Q4 统一范围 = 登录页 + 扫码页统一水主题、弹窗·弹层·表单统一、深色模式精修**；明确不选「启动屏与应用图标」。

# 范围

## 目录结构

### 新增

- `lib/core/theme/water_motion.dart`：动效令牌（时长、曲线、错峰间隔）与 `MediaQuery.disableAnimations` 降级判断，供全项目引用。
- `lib/features/shared/water_motion.dart`：水主题页面转场构造、按钮按压反馈包装、触感反馈封装（`HapticFeedback`）。
- `lib/features/shared/water_skeleton.dart`：骨架屏与微光动画组件。
- `lib/features/shared/water_animated_number.dart`：数字滚动/平滑过渡组件（兼容 `--` 占位与现有金额/积分格式化）。
- `lib/features/shared/water_dialog.dart`：统一水主题对话框入口与进退场动效。
- `test/features/shared/` 下新增对应单测（动效令牌/降级、触感调用、骨架屏、转场、对话框）。

### 修改

- `lib/features/home/home_palette.dart`：扩展清水主题令牌（层次、阴影、排版、间距、深色精修），保持现有断言值或同步更新。
- `lib/features/shared/water_ui.dart`：升级 `WaterCard`（按压反馈）、`WaterPillTabs`（选中过渡）、`WaterSelectionMark`、`showWaterSheet`（统一弹性弹层），新增水主题弹层行组件替换 `ListTile`。
- `lib/features/shared/water_notice.dart`：动效时长/曲线对齐动效令牌与深色精修。
- `lib/features/home/home_page.dart`：状态胶囊形变过渡、主按钮状态形变+按压+触感、数字滚动、设备列表错峰入场、接水气泡/背景强化、骨架屏、统一弹层/对话框接入。
- `lib/features/home/water_refresh_indicator.dart`：下拉刷新动效令牌对齐与细节打磨。
- `lib/features/home/device_detail_sheet.dart`、`lib/features/home/device_failure_dialog.dart`：统一弹层/对话框样式与动效。
- `lib/features/settings/water_estimate_settings_sheet.dart`：统一改为 `showWaterSheet` 入口。
- `lib/features/account/account_page.dart`、`lib/features/wallet/wallet_page.dart`、`lib/features/records/score_records_page.dart`、`lib/features/usage/usage_history_page.dart`：视觉深化、入场/数字动效、按压与触感、骨架屏、统一弹层/对话框、深色精修（仅 UI 层，不动控制器逻辑）。
- `lib/features/login/login_page.dart`、`lib/features/scanner/scanner_page.dart`、`lib/core/widgets/app_form_fields.dart`：迁移到清水主题（背景带/卡片/输入框/按钮/扫码框），登录分步切换动效，保留现有流程、key 与文案。
- `lib/core/theme/app_theme.dart`：全局主题与清水主题收口对齐，主题明暗切换使用平滑过渡（`themeAnimationDuration`/`themeAnimationCurve`）。
- `lib/main.dart`：主题切换平滑与加载态骨架化（不新增启动屏）。
- 既有 UI 测试文件：同步视觉断言并补充动效、触感、骨架屏、转场、统一弹层/对话框断言。

### 明确不建

- 不新增启动屏/启动过渡，不更换应用图标、应用名。
- 不新增第三方 UI/动画依赖（沿用 Flutter 自带动画、`ionicons`、`get`；`lottie` 不引入资源）。
- 不改动业务逻辑、网络请求、签名、账号/设备/结算/积分/钱包数据流与本地存储格式。

# 非目标

- 不改变任何业务逻辑、网络请求、签名、账号/设备/结算/积分/钱包数据流与本地存储格式。
- 不新增或改造后端交互；不引入需要联网下载才能显示的自定义字体资源（沿用现有字体方案）。
- 不降低现有可访问性基线（文字对比度 ≥ 4.5:1、表面层次 ≥ 1.15:1 或双通道、320×568 小屏与 1.3 倍字号不溢出、深色模式一致）。
- 不新增启动屏、不更换图标/名称、不加入新的第三方依赖。

# Open questions

（无未决问题；Q1–Q4 已由用户回答）

# 验收示例

- A1 设计令牌集中化：动效时长/曲线、圆角/间距等新增视觉常量集中定义并被各页面引用，新增动画中不出现散落的裸时长/曲线。
- A2 减少动画适配：系统开启减少动画（`MediaQuery.disableAnimations`）时，页面转场、卡片/列表入场、数字滚动、骨架微光等直接到达终态而非连续动画，功能与布局不变。
- A3 页面转场统一：首页→账号/积分记录/用水历史/钱包/扫码、账号页→登录/导入、记录页→钱包/账号、钱包页→账号等跳转统一使用水主题转场（淡入+轻微上移或共享轴），进入/退出时长与曲线来自动效令牌；返回手势、系统返回键与 `pageBack` 正常。
- A4 底部弹层统一：设备管理、设备详情、设置、预估水量设置、钱包充值/兑换确认全部经同一水主题弹层入口打开，统一圆角、拖拽条、遮罩与弹性进出场；弹层内残留的 `ListTile` 等默认样式控件替换为水主题行组件，点击行为、key 与无障碍语义保持。
- A5 对话框统一：重命名、删除确认、备注编辑、Token 导入/登录冲突、设备故障诊断等原生 `showDialog` 全部替换为统一水主题对话框（淡入缩放进退场与统一表面样式），文案、按钮与功能语义保持不变。
- A6 表单控件统一：`AppTextField`、`AppPrimaryButton` 迁移到清水主题令牌（明暗两套），与首页卡片/圆角/字体层级一致，对比度达到 4.5:1。
- A7 登录页统一水主题：登录页采用水主题背景带、卡片面板，手机号/短信/Token 导入分步切换带淡入滑动动效；明暗模式对比度达标，登录流程行为不变。
- A8 扫码页统一水主题：扫码框、遮罩、底部提示与手电筒按钮采用水主题视觉，扫描线动画统一走动效令牌，扫码行为不变。
- A9 首页动效与视觉深化：状态胶囊「准备就绪↔正在接水中」带平滑形变与文字切换过渡；主按钮开始↔结算状态带平滑形变、按压缩放与触感反馈；余额/积分/今日用水数字变化带滚动或平滑过渡；设备列表首次出现错峰入场；接水态背景与气泡带淡入淡出；背景与卡片层次更精致且对比度/表面分离度断言保持通过。
- A10 接水仪式感与结算反馈：接水中的气泡/水波/进度视觉强化，开始与结算操作有明确的视觉+触感成功反馈；无设备禁用态与既有逻辑不变。
- A11 列表与微交互：账号、积分记录、用水历史、钱包列表首次加载错峰入场；可点击主操作（卡片、按钮、pill、弹层操作行）具备按压反馈（缩放/涟漪）；选择设备、切换分段、开始/结算、下拉刷新触发等关键交互触发 `HapticFeedback`。
- A12 加载与骨架屏：首页、积分记录、钱包、用水历史、账号页首屏加载由骨架屏（含微光）替代圆形转圈；骨架在明暗模式下与页面/卡片可区分，加载完成后无明显布局跳动；`--` 占位与错误态行为不变。
- A13 深色模式精修：首页、记录、钱包、账号、登录、扫码在深色模式下的层次、阴影、高亮与浅色同样可辨，明暗切换平滑，相关对比度/可分辨性断言通过。
- A14 自动化验证：`flutter analyze` 无新增告警/错误；`flutter test` 全量通过（含新增/更新的令牌对比度、动效、触感、转场、骨架屏、弹层/对话框统一测试）；输出可执行的运行/安装命令供用户实机确认观感。
