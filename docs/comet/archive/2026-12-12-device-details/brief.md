# 目标

给每台饮水设备提供只读的「设备详情」入口：查看设备基础信息，以及每个通道（出水口）的单价与模式。数据来自首页已在调用的 `GET /ui/app/master` 响应里的 `favos[*]`（完整 `DeviceInfo`），不新增接口、不改变现有启动/停止流程。

## 数据来源（已核实）

官方 APK `com.cloudora.android`（慧生活798，versionCode 31007）反汇编确认：

- `MasterData.favos` 是 `List<DeviceInfo>`；`DeviceInfo.bm` 是 `DeviceModelInfo`。
- `DeviceModelInfo`：`dtype:int`、`unit:String`、`parts:List<DevicePartInfo>`、`sensors:List`。
- `DevicePartInfo`：`name:String`、`rate:double`、`mode:int`、`maxT:int`、`whetherOrNotToCheck:boolean`。
- `DevicePartInfo.mode` 与枚举 `DeviceMode` 的整数值比较（`DeviceMode.getMode()`），已知取值：`11 脱水`、`12 快洗`、`13 标准`、`14 大物`、`81 加时`、`82 快烘`、`83 标准`、`84 大物`、`91 脱水`、`92 快洗`、`93 标准`、`94 精洗`、`101 查询工单、取件`、`62 自助消费机登录`。
- 官方模式卡片单价显示为 `￥` + `rate` 原值；`maxT` 按分钟解释（`>=60` 显示 `x时y分`，否则 `x分`）。
- 官方详情页读取 master 缓存的 `favos`，未使用额外详情接口；`dev/status` 轮询固定 `more=false`。

当前 `DrinkApiService.getDeviceList()` 只保留了 `id` 和 `name`，把 `bm`/`addr`/`memo`/`status` 丢掉了，这是本次要补的解析。

# 范围

## 数据层

- `lib/core/models/device_part.dart`（新建）：`DevicePart` 模型，字段 `name`、`rate`（double）、`mode`（int）、`maxT`（int）、`whetherOrNotToCheck`（bool），以及从 `dynamic` 安全解析的 `fromJson`。
- `lib/core/models/device_model.dart`（修改）：新增 `address`、`memo`、`status`、`geneStatus`、`unit`、`parts`，并提供 `hasParts` 判断。
- `lib/core/services/drink_api_service.dart`（修改）：`getDeviceList()` 解析 `bm.parts`、`bm.unit`、`addr`（prov/city/dist/detail）、`memo`、`status`、`gene.status`；字段缺失时保持现有 `{id, name}` 形状，现有精确断言测试不受影响。
- `lib/core/utils/device_mode_label.dart`（新建）：`mode` 整数到中文标签映射，未知值回退 `模式 {code}`。

## UI 层

- `lib/features/device/device_detail_sheet.dart`（新建）：只读底部弹层，展示设备名/备注、地址、设备编号、在线状态、通道列表。
- `lib/features/device/device_detail_controller.dart`（新建，若状态逻辑超过展示范围）：持有当前设备数据与分组展示逻辑；无逻辑时省略。
- `lib/features/home/home_page.dart`（修改）：单列与双列设备条目新增信息按钮（key `deviceDetailKey(id)`），点击打开详情弹层；点击条目选中、长按编辑备注的行为保持不变。
- `lib/features/home/home_controller.dart`（修改）：仅按需暴露已加载的设备数据给详情弹层，不新增网络请求。

## 测试

- `test/core/models/device_part_test.dart`（新建）：字段解析、缺失字段、异常类型。
- `test/core/utils/device_mode_label_test.dart`（新建）：已知 mode 映射与未知值回退。
- `test/features/device/device_detail_sheet_test.dart`（新建）：通道列表、空态、深色、窄屏、textScale。
- `test/features/home/home_page_ui_test.dart`（修改）：信息按钮存在、点击不改变选中、不破坏现有点击/长按断言。
- `test/features/home/fake_home_api_service.dart`（修改）：设备样本补充 `bm.parts` 等详情字段。
- `test/core/services/drink_api_service_session_test.dart`（修改）：补充带详情字段的解析断言，原有精确 map 断言保持。

## 目录结构

### 新建

- `lib/core/models/device_part.dart`：通道（出水口）模型。
- `lib/core/utils/device_mode_label.dart`：模式码到中文标签。
- `lib/features/device/device_detail_sheet.dart`：设备详情只读弹层。
- 对应测试文件（见「测试」）。

### 修改

- `lib/core/models/device_model.dart`：承载详情字段。
- `lib/core/services/drink_api_service.dart`：解析 `favos` 中的详情字段。
- `lib/features/home/home_page.dart`：设备条目新增详情入口。
- `lib/features/home/home_controller.dart`：按需暴露详情数据。
- 对应测试与 fake。

### 明确不建

- 不建独立路由页面（用弹层）；不建新 API 方法；不建详情缓存层。

# 非目标

- 不做模式切换、启动/停止、充值、编辑备注。
- 不新增任何服务端接口，不改 `dev/status` 轮询参数。
- 不做地址导航/地图、不展示经纬度。
- 不改设备列表排序、默认设备、备注存储逻辑。
- 不展示 `sensors`、`ls`、`ep`、`gs` 等未确认用途的字段。

# 约束

- 只读展示：详情弹层不写入服务端，也不修改本地设备偏好。
- `bm`/`parts`/`addr` 缺失或类型异常时降级展示，不得崩溃或出现空白页。
- 深色/浅色、320px 窄屏、textScale 1.0 与 1.3 下不溢出。
- 不提交 `.comet/` 目录；改动只落在实现、测试与本 change 产物。
- 现有首页交互与几何断言（条目高度、编辑按钮、toolbar 命中区）不得回退。

# 验收示例

1. 首页设备条目显示详情入口按钮，点击后打开设备详情弹层，且当前选中设备不变。
2. 详情弹层展示设备名称（有备注时显示备注）、地址、设备编号与在线状态。
3. 通道列表逐项展示通道名称、`￥单价`、模式中文标签；`rate` 按原值显示，不隐藏 0 元通道。
4. `bm.parts` 缺失或为空时显示「暂无通道详情」，不出现空列表或报错。
5. `master` 响应缺少 `addr`/`memo`/`status`/`gene` 等字段时，列表与详情仍正常显示。
6. 深色模式、320px 宽屏、textScale 1.3 下详情弹层内容不溢出、不截断关键信息。
7. 原有「点击条目选中」「长按条目编辑备注」行为保持不变。

# 关键决定（已由用户确认）

- D1 详情入口：设备条目右侧新增信息图标（key `deviceDetailKey(id)`），点击打开只读底部弹层。点击条目选中、长按编辑备注保持不变。
- D2 模式展示：使用中文标签映射（`11 脱水`、`12 快洗`、`13 标准`、`14 大物`、`81 加时`、`82 快烘`、`83 标准`、`84 大物`、`91 脱水`、`92 快洗`、`93 标准`、`94 精洗`、`101 查询工单、取件`、`62 自助消费机登录`）；未收录的码回退为 `模式 {code}`，不隐藏通道。
- D3 详情字段：展示设备名称/备注、地址（省市区+详细地址）、设备编号、在线状态，再展示通道列表（名称 / 单价 / 模式）。
