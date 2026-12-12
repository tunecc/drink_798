# 目标

把「账号管理」页面和首页右上角设置打开的底部弹层，从默认 Material 风格改成与首页主体一致的视觉语言：复用 `lib/features/home/home_palette.dart` 的 `HomeT` / `HomePalette` token（page/card/tint/brandInk/hairline/ink/neutralGlyph/radius），让这两处看起来是同一个 App 的一部分。只改视觉与布局，不改任何账号、设备或设置行为。

# 范围

## 现状

- `AccountPage`：`Scaffold` + 原生 `AppBar('账号管理')`；添加卡片、空态、账号条目分别使用主题的 `cardTheme`、`outlineVariant`、`colorScheme.primary`，与首页的浅蓝 page、白卡片、tint 图标块、品牌描边不是一套。
- 设置弹层：`showCupertinoModalBottomSheet` 内已有 `HomePalette` 卡片面、拖拽条和标题，但三个选项仍是原生 `ListTile`（默认内边距、水波纹、无行分隔），与首页设备条目的圆角卡片语言不一致。

## 设计

### 账号管理页（`lib/features/account/account_page.dart`）

- 页面背景改用 `HomePalette.of(context).page`；`Scaffold` 去掉 `AppBar`，body 改为 `SafeArea` + 自定义顶部栏 + `Expanded(ListView)`。
- 自定义顶部栏：左侧返回按钮（新增 `accountBackKey`，tint 圆底 + `Ionicons.chevron_back_outline`，点击 `Navigator.maybePop`）、标题「账号管理」20/w700 `p.ink`；保持原有「账号管理」文案。
- 添加卡片（`accountAddCardKey`）：`p.card` 面、`HomeT.radiusCard=24` 圆角、`p.hairline` 1px 描边、轻阴影；标题/副标题用 `p.ink` / `p.inkSecondary`；两个按钮保留 `FilledButton` / `OutlinedButton` 与既有 key，只换 token（填充按钮沿用白色文字对品牌蓝 ≥4.5 的组合）。
- 空态卡片（`accountEmptyKey`）：同一套卡片面 + 圆角 + 描边，图标放进 tint 圆角块。
- 账号条目（`accountTileKey`）：`Material` + `RoundedRectangleBorder`，圆角 `radiusCard`，当前账号用「淡品牌填充 + `p.brandInk` 1.5px 描边」两个通道与其它卡片区分；深色下填充用 `p.selected`，确保卡片色 ≠ 全局 scaffold 背景。
- 条目内部：左侧 40×40 tint 圆形首字头像（首字符取 `runes.first`，`p.brandInk` 16/w700）；名称、掩码 token 用 `p.ink` / `p.inkSecondary`（token 保持 `maskToken` 与 monospace）；「当前」「有效/已过期」徽章保留原文案与现有高对比配色，圆角收成 chip；四个操作由裸 `IconButton` 改为 tint 圆底图标按钮（半径 10、最小 44×44），删除用 `p.destructive`，四个 key 和回调不变。
- 账号数据、排序、当前标记、复制/重命名/检测/删除、手机号登录与 Token 导入逻辑全部不动。

### 设置弹层（`lib/features/home/home_page.dart` 的 `_showSettingsSheet`）

- 保留弹层结构：`settingsSheetKey` 的 `Material(color: p.card, 顶部圆角 24)`、`sheetGrabberKey` 拖拽条、标题「设置」与 20 底部留白。
- 三个 `ListTile` 换成自定义行：整行 `p.tint` 填充、半径 `radiusTile=14`、水平 12 / 垂直 12 内边距；左侧 20px 品牌色图标、中间 15/w600 `p.ink` 文本、右侧 `Ionicons.chevron_forward_outline` 16 `p.neutralGlyph`；行间 8，水平外边距 16。
- 行为与 key 不变：`settingsRefreshKey`（整个行容器可点）→ 关闭弹层并 `controller.loadDevices()`；「账号管理」→ 关闭并 `Get.to(AccountPage)`；「关于」→ 关闭并 `_showAboutDialog`。为后两行新增稳定 key `settingsAccountsKey`、`settingsAboutKey`，供测试定位行结构。
- 不改「关于」对话框。

## 目录结构

### 修改

- `lib/features/account/account_page.dart`：页面背景与自定义顶部栏、添加/空态/账号卡片、头像、徽章、操作按钮；新增 `accountBackKey` 等定位 key。
- `lib/features/home/home_page.dart`：`_showSettingsSheet` 的三行选项改为 tint 圆角行；新增 `settingsAccountsKey`、`settingsAboutKey`。
- `test/features/account/account_page_cards_test.dart`：按新结构调整查找，保留并继续断言文字对比度 ≥4.5、当前卡可区分、深色卡面与描边。
- `test/features/account/account_page_test.dart`：只调整受结构影响的查找方式，行为断言不放宽。
- `test/features/home/home_page_ui_test.dart`：把依赖 `ListTile` 祖先的行定位改为新 key/容器；补充返回按钮与设置行视觉结构的用例。

### 明确不建

- 不新建页面、路由或共享主题文件；不修改 `HomeT` / `HomePalette` 数值，不修改全局 `AppTheme`。

# 关键决定

- D1：复用 `HomePalette` 而不是改全局 `AppTheme`。理由：全局主题同时服务登录页与扫码页，改它会扩大用户可见变化范围。
- D2：设置行不用 `ListTile` 微调，而是自绘 tint 圆角行。理由：`ListTile` 的默认高度、内边距和水波纹无法贴合首页条目语言。
- D3：账号页顶部保留返回按钮并新增稳定 key，方便测试直接验证返回行为；不加新操作。
- D4：重命名/导入/删除对话框与「关于」对话框不在本次范围，继续保持现有 Material 样式，后续可单独统一。

# 非目标

- 不改任何文案、账号模型、存储、导入解析、检测与切换逻辑。
- 不改首页其余布局、设备条目与底部导航。
- 不改配色 token 数值与对比度基线。
- 不引入新依赖、不新建文件。

# 约束与不变量

- 保留全部既有 key：`accountPageKey`、`accountAddCardKey`、`accountPhoneAddKey`、`accountImportButtonKey`、`accountEmptyKey`、`accountRenameFieldKey`、`accountImportFieldKey`、`accountTileKey(id)`、`accountCurrentBadgeKey(id)`、`accountStatusKey(id)`、`accountCopyKey(id)`、`accountRenameKey(id)`、`accountRecheckKey(id)`、`accountDeleteKey(id)`、`settingsSheetKey`、`settingsRefreshKey`、`sheetGrabberKey`。
- 账号页测试的硬断言必须继续成立：添加按钮与徽章文字对比度 ≥4.5；当前卡与其它卡 `Material.color` 不同且有圆角与描边；深色下卡片色 ≠ `theme.scaffoldBackgroundColor`，标题与掩码 token 对卡面对比度 ≥4.5。
- 设置弹层测试的硬断言继续成立：弹层 `Material.color` 与页面底色对比 ≥1.15；「关于」「账号管理」「刷新设备」可见且可点击；`settingsRefreshKey` 触发设备刷新。
- 小屏（320×568）与 `textScale 1.3` 下两处不出现 RenderFlex overflow。

# 验收示例

- A1：账号管理页背景使用 `HomePalette.page`、不再渲染 `AppBar`，顶部为自定义返回标题栏；点击新增的 `accountBackKey` 能返回上一页并保留原页面栈行为。
- A2：添加卡片、空态卡片与账号卡片统一为 `HomeT.radiusCard` 圆角 + `hairline` 描边 + 轻阴影；当前账号卡在填充与描边上与其它卡可区分，深色模式卡面色不等于全局 scaffold 背景色。
- A3：账号条目展示 tint 圆形首字头像；「当前」「有效/已过期」徽章文案与 ≥4.5 对比度不变；复制/重命名/检测/删除为 tint 圆底图标按钮，四个 key 与点击行为不变。
- A4：设置弹层三个选项改为 tint 圆角行（左图标、右 chevron、整行可点），保留拖拽条、标题与 `settingsSheetKey`；刷新设备、进入账号管理、打开关于对话框三条行为不变，后两行可通过新增 key 定位。
- A5：深色、320×568、textScale 1.3 下两处无溢出，主要文字对比度 ≥4.5；`fvm flutter analyze --no-pub` 0 errors，`fvm flutter test` 全量通过，既有账号页与设置弹层行为用例无回归。

# Open questions

（无）
