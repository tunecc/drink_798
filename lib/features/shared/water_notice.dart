import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../home/home_palette.dart';
import '../home/home_prompt_colors.dart';
import 'water_ui.dart';

/// 通知卡片、图标底、图标与文字各自的 key。widget 测试靠它们取实际绘制的
/// 表面与文字颜色，所以改名或删掉会直接让验收断言失效。
const waterNoticeKey = Key('waterNotice');
const waterNoticeIconKey = Key('waterNoticeIcon');
const waterNoticeGlyphKey = Key('waterNoticeGlyph');
const waterNoticeMessageKey = Key('waterNoticeMessage');
const waterNoticeAmountKey = Key('waterNoticeAmount');

/// 轻提示的类型。类型只由图标表达，卡片始终是同一块水主题卡面：
/// 旧的“成功 / 提示 / 错误”标题行不再出现。
enum WaterNoticeKind { success, notice, warning, error }

/// 全 App 轻提示的统一入口：悬浮在页面顶栏下方的水主题卡片。
///
/// 取代各处直接调用的 GetX snackbar。它是插在根 Overlay 里的条目而不是路由，
/// 所以压在对话框、底部弹层和被压栈的页面之上，不遮挡底部操作区，也不随软键盘
/// 上移；同一时刻只显示一条，其余按触发先后排队。没有可用 Overlay（例如脱离
/// 组件树单独运行控制器）时静默跳过，不抛异常。
abstract final class WaterNotice {
  /// 通知上边缘到状态栏安全区的距离。带顶栏的页面下边缘在 56；首页顶部是
  /// 48 高的状态行（上留白 6 / 10），接水时下面还有 2 像素的进度条，下边缘
  /// 最远到 66。通知从 72 开始，离它留 6 像素，不会盖住状态胶囊和进度条。
  static const double topOffset = 72;

  static const double sideMargin = 16;

  /// 宽屏（平板、横屏）下通知的最大宽度，超过后在屏幕内居中。
  static const double maxWidth = 520;

  static const double radius = 18;

  /// 进场与收起的时长。GetX snackbar 两段各 1 秒，短提示还没滑完就要消失。
  static const Duration enterDuration = Duration(milliseconds: 240);
  static const Duration exitDuration = Duration(milliseconds: 180);

  /// 正文最长占屏幕高度的比例，超过后卡片内部滚动。
  static const double maxBodyFraction = 0.4;

  static final _WaterNoticeQueue _queue = _WaterNoticeQueue();

  static void success(String message, {Duration? duration}) => _queue.add(
    _WaterNoticeData(
      kind: WaterNoticeKind.success,
      message: message,
      duration: duration,
    ),
  );

  static void notice(String message, {Duration? duration}) => _queue.add(
    _WaterNoticeData(
      kind: WaterNoticeKind.notice,
      message: message,
      duration: duration,
    ),
  );

  static void warning(String message, {Duration? duration}) => _queue.add(
    _WaterNoticeData(
      kind: WaterNoticeKind.warning,
      message: message,
      duration: duration,
    ),
  );

  static void error(String message, {Duration? duration}) => _queue.add(
    _WaterNoticeData(
      kind: WaterNoticeKind.error,
      message: message,
      duration: duration,
    ),
  );

  /// 接水结算后的消费记录，账单式排版：第一行“本次消费”配放大的金额，其后
  /// 是抵扣明细和估算水量。
  ///
  /// 金额都是不带货币符号的小数字符串，由调用方按原规则格式化；[scoreYuan]
  /// 只在有积分抵扣时传入，[walletYuan] 只在积分之外还有钱包支付时传入，
  /// [estimatedWater] 只在估算可见且水量大于零时传入。没有产生费用时传
  /// [noCharge]，此时只显示“本次未产生费用”。
  static void consumption({
    required bool noCharge,
    String? totalYuan,
    String? scoreYuan,
    String? walletYuan,
    String? estimatedWater,
  }) => _queue.add(
    _WaterNoticeData(
      kind: WaterNoticeKind.notice,
      message: noCharge ? '本次未产生费用' : '本次消费 ¥$totalYuan',
      consumption: !noCharge,
      totalYuan: totalYuan,
      scoreYuan: scoreYuan,
      walletYuan: walletYuan,
      estimatedWater: estimatedWater,
    ),
  );

  /// 关闭正在显示和排队中的通知；正在显示的那条等退场动画播完才返回。
  /// 测试收尾时使用；正常使用靠自动收起或手势关闭。
  static Future<void> dismissAll() => _queue.dismissAll();

  /// 排队等待显示的通知条数，不含正在显示的那条。
  static int get debugPendingCount => _queue.pendingCount;
}

/// 一条通知的内容。排队去重按“类型 + 全部文字”比较。
class _WaterNoticeData {
  const _WaterNoticeData({
    required this.kind,
    required this.message,
    Duration? duration,
    this.consumption = false,
    this.totalYuan,
    this.scoreYuan,
    this.walletYuan,
    this.estimatedWater,
  }) : _duration = duration;

  final WaterNoticeKind kind;
  final String message;

  /// 是否按账单式排版。
  final bool consumption;
  final String? totalYuan;
  final String? scoreYuan;
  final String? walletYuan;
  final String? estimatedWater;

  final Duration? _duration;

  /// 调用点显式指定就用它，否则按类型取默认值。
  Duration get duration =>
      _duration ??
      switch (kind) {
        WaterNoticeKind.success => const Duration(seconds: 2),
        WaterNoticeKind.notice =>
          consumption
              ? const Duration(seconds: 5)
              : const Duration(milliseconds: 3500),
        // 警告和错误通常要读完再处理，留足 5 秒。
        WaterNoticeKind.warning ||
        WaterNoticeKind.error => const Duration(seconds: 5),
      };

  bool sameContent(_WaterNoticeData other) =>
      kind == other.kind &&
      message == other.message &&
      scoreYuan == other.scoreYuan &&
      walletYuan == other.walletYuan &&
      estimatedWater == other.estimatedWater;

  /// 读屏播报用的整句：账单式的各行用逗号连起来。
  String get semanticLabel {
    if (!consumption) return message;
    return [
      message,
      if (scoreYuan != null) '积分抵扣 ¥$scoreYuan',
      if (walletYuan != null) '钱包支付 ¥$walletYuan',
      if (estimatedWater != null) '水量约 $estimatedWater',
    ].join('，');
  }
}

/// 排队与当前显示的那一条。
///
/// 卡片自己管进出场和自动收起；队列只负责“同一时刻一条”和去重。队列是静态
/// 的，卡片被销毁时会回到这里注销自己，上一个测试或上一个页面留下的状态
/// 不会把后面的通知永远压在队列里。
class _WaterNoticeQueue {
  /// 正在显示的那一条。条目和数据在插入时就登记：卡片的 initState 要到
  /// 下一帧才跑，同一帧里接连到达的通知必须靠它们判断“已有通知在显示”。
  OverlayState? _currentOverlay;
  OverlayEntry? _currentEntry;
  _WaterNoticeData? _currentData;
  _WaterNoticeCardState? _currentCard;
  final List<_WaterNoticeData> _pending = [];

  int get pendingCount => _pending.length;

  void add(_WaterNoticeData data) {
    // 插入后还没画出来，整棵树就被拆掉了（应用退出、测试结束）：条目成了
    // 幽灵。不能看 OverlayEntry.mounted，它要到卡片真正建出来才为真，会把
    // 同一帧里刚插入的那条误判成幽灵；看持有它的 Overlay 还在不在。
    final overlay = _currentOverlay;
    if (overlay != null && !overlay.mounted) _forgetCurrent();
    final repeated =
        (_currentData?.sameContent(data) ?? false) ||
        _pending.any((pending) => pending.sameContent(data));
    if (repeated) return;
    if (_currentEntry != null) {
      _pending.add(data);
      return;
    }
    _present(data);
  }

  void _present(_WaterNoticeData data) {
    final overlay = _overlay();
    // 没有组件树就没有地方可画：静默跳过，调用方不需要关心。
    if (overlay == null) return;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder:
          (context) =>
              _WaterNoticeCard(data: data, onClosed: () => _finish(entry)),
    );
    _currentOverlay = overlay;
    _currentEntry = entry;
    _currentData = data;
    overlay.insert(entry);
  }

  /// 根 Overlay：与 GetX snackbar 用的是同一层，所以压在路由（对话框、
  /// 弹层、被压栈的页面）之上。
  OverlayState? _overlay() {
    final overlay = Get.key.currentState?.overlay;
    if (overlay != null) return overlay;
    final context = Get.context;
    if (context == null) return null;
    return Overlay.maybeOf(context, rootOverlay: true);
  }

  void attach(_WaterNoticeCardState card) {
    _currentCard = card;
  }

  /// 卡片因任何原因离开树时回到这里。正常收起已经由 [_finish] 接手；走到
  /// 这里说明整棵树被拆掉了（页面销毁、测试结束），排队中的通知没有地方
  /// 可画，一并丢弃。
  void detach(_WaterNoticeCardState card) {
    if (!identical(_currentCard, card)) return;
    _forgetCurrent();
    _pending.clear();
  }

  void _forgetCurrent() {
    _currentOverlay = null;
    _currentCard = null;
    _currentData = null;
    _currentEntry = null;
  }

  void _finish(OverlayEntry entry) {
    if (!identical(_currentEntry, entry)) return;
    entry.remove();
    _forgetCurrent();
    if (_pending.isEmpty) return;
    _present(_pending.removeAt(0));
  }

  /// 关掉正在显示和排队中的通知。已经画出来的卡片播完退场动画才返回；刚
  /// 插入还没画出来的那一条没有动画可播，直接摘掉条目。
  Future<void> dismissAll() async {
    _pending.clear();
    if (_currentOverlay != null && !_currentOverlay!.mounted) {
      _forgetCurrent();
      return;
    }
    final card = _currentCard;
    if (card != null) {
      await card.close();
      return;
    }
    _currentEntry?.remove();
    _forgetCurrent();
  }
}

/// 顶部悬浮的通知卡片。
class _WaterNoticeCard extends StatefulWidget {
  const _WaterNoticeCard({required this.data, required this.onClosed});

  final _WaterNoticeData data;
  final VoidCallback onClosed;

  @override
  State<_WaterNoticeCard> createState() => _WaterNoticeCardState();
}

class _WaterNoticeCardState extends State<_WaterNoticeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: WaterNotice.enterDuration,
    reverseDuration: WaterNotice.exitDuration,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _motion,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  final ScrollController _scroll = ScrollController();

  Timer? _timer;

  /// 按下时正文已经滚到底（或本来就短得不用滚动），这次按压的上滑才带动
  /// 卡片。从正文中间起手的滑动整个交给正文，避免“想滚到底看看”被当成关闭。
  bool _dragCanDismiss = false;
  double _dragOffset = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WaterNotice._queue.attach(this);
    _motion.forward();
    _timer = Timer(widget.data.duration, close);
  }

  @override
  void dispose() {
    WaterNotice._queue.detach(this);
    _timer?.cancel();
    _scroll.dispose();
    _motion.dispose();
    super.dispose();
  }

  /// 收起：先播退场动画，动画结束再从树上摘掉并放行下一条。
  ///
  /// 退场途中整棵树被拆掉时动画被取消，这里也要返回，等它的调用方不能
  /// 永远挂着。
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    _motion.addStatusListener(_onMotionStatus);
    try {
      await _motion.reverse().orCancel;
    } on TickerCanceled {
      // 卡片已经不在树里，onClosed 不会再被调用。
    }
  }

  void _onMotionStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || !mounted) return;
    _motion.removeStatusListener(_onMotionStatus);
    widget.onClosed();
  }

  /// 正文是否还能继续往下滚。
  bool get _bodyCanScrollDown {
    if (!_scroll.hasClients) return false;
    final position = _scroll.position;
    return position.pixels < position.maxScrollExtent - 0.5;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_closing) return;
    _dragCanDismiss = !_bodyCanScrollDown;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_closing) return;
    // 起手时在底部、但这次按压又把正文往上拖离了底部：整次按压改归正文。
    if (_dragCanDismiss && _bodyCanScrollDown) {
      _dragCanDismiss = false;
      _springBack();
      return;
    }
    if (!_dragCanDismiss) return;
    setState(() {
      _dragOffset = (_dragOffset + event.delta.dy).clamp(-120.0, 0.0);
    });
  }

  void _onPointerUp(PointerUpEvent event) {
    // 上滑超过 28 逻辑像素就关，否则弹回原位。
    if (!_closing && _dragOffset < -28) {
      close();
      return;
    }
    _springBack();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _springBack();
  }

  void _springBack() {
    if (!mounted || _closing) return;
    setState(() => _dragOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final data = widget.data;
    // 长文案（批量导入结果）不能把整屏盖住：超过四成屏高后卡片内部滚动。
    final maxHeight =
        MediaQuery.sizeOf(context).height * WaterNotice.maxBodyFraction;

    return Positioned(
      top: MediaQuery.paddingOf(context).top + WaterNotice.topOffset,
      left: WaterNotice.sideMargin,
      right: WaterNotice.sideMargin,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: WaterNotice.maxWidth,
            maxHeight: maxHeight,
          ),
          child: AnimatedBuilder(
            animation: _motion,
            builder:
                (context, child) => Transform.translate(
                  // 没在上滑时位移只来自进出场：从上方 16 像素处滑入，收起时滑回。
                  offset: Offset(0, _dragOffset - (1 - _motion.value) * 16),
                  child: Opacity(opacity: _opacity.value, child: child),
                ),
            // 文字并进这一个节点：实时区域只播报自己这一层的变化，散在各行
            // 子节点里的文字读屏读不到。
            child: Semantics(
              container: true,
              liveRegion: true,
              label: data.semanticLabel,
              excludeSemantics: true,
              onDismiss: _closing ? null : () => close,
              child: Listener(
                behavior: HitTestBehavior.deferToChild,
                onPointerDown: _onPointerDown,
                onPointerMove: _onPointerMove,
                onPointerUp: _onPointerUp,
                onPointerCancel: _onPointerCancel,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closing ? null : close,
                  // 通知画在根 Overlay 上，没有页面的 Material 祖先：MaterialApp
                  // 会把这种 Text 兜底成等宽字体加黄色双下划线。卡面自己画，
                  // 这里只要一层透明的 Material 把主题的文字样式带进来。
                  child: Material(
                    type: MaterialType.transparency,
                    child: DecoratedBox(
                      key: waterNoticeKey,
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(WaterNotice.radius),
                        border: Border.all(color: p.hairline, width: 1),
                        boxShadow: waterCardShadow(p),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                        child: _buildRow(p, data),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(HomePalette p, _WaterNoticeData data) {
    final tone = _toneOf(p, data.kind);
    return SingleChildScrollView(
      controller: _scroll,
      // 到底即停：否则 iOS 的回弹会和“滚到底后继续上滑关闭”各动各的。
      physics: const ClampingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            key: waterNoticeIconKey,
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tone.fill, shape: BoxShape.circle),
            child: Icon(
              tone.icon,
              key: waterNoticeGlyphKey,
              size: 20,
              color: tone.ink,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child:
                data.consumption
                    ? _buildConsumption(p, data)
                    : Text(
                      data.message,
                      key: waterNoticeMessageKey,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                        color: p.ink,
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  /// 账单式排版：标题行“本次消费 — 金额”，其后是抵扣明细和估算水量。
  Widget _buildConsumption(HomePalette p, _WaterNoticeData data) {
    final line = TextStyle(fontSize: 12.5, height: 1.4, color: p.inkSecondary);
    // 明细行与改造前括号里的内容一致：有积分抵扣才出现，钱包只在积分之外
    // 另有支付时才追加。
    final detail = StringBuffer();
    if (data.scoreYuan != null) {
      detail.write('积分抵扣 ¥${data.scoreYuan}');
      if (data.walletYuan != null) {
        detail.write(' · 钱包支付 ¥${data.walletYuan}');
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '本次消费',
                key: waterNoticeMessageKey,
                style: TextStyle(fontSize: 13, color: p.inkSecondary),
              ),
            ),
            Flexible(
              child: Text(
                '¥${data.totalYuan}',
                key: waterNoticeAmountKey,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.brandInk,
                ),
              ),
            ),
          ],
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(detail.toString(), style: line),
        ],
        if (data.estimatedWater != null) ...[
          const SizedBox(height: 2),
          Text('水量约 ${data.estimatedWater}', style: line),
        ],
      ],
    );
  }
}

/// 一种类型在当前主题下的图标、图标色与图标底色。
///
/// 语义色只出现在图标和它的圆形底上，卡面与正文永远是中性的水主题表面。
/// 成功、警告沿用首页既有的语义色，深色模式换成压在深色卡面上仍够亮的取值；
/// 错误与页面的危险操作、通知与页面的圆形图标底分别同源，同一含义不会出现
/// 第二种颜色。
class _NoticeTone {
  _NoticeTone.semantic(
    HomePalette p, {
    required this.icon,
    required Color light,
    required Color dark,
  }) : ink = p.isDark ? dark : light,
       fill = Color.alphaBlend(
         (p.isDark ? dark : light).withValues(alpha: p.isDark ? 0.18 : 0.14),
         p.card,
       );

  _NoticeTone.brand(HomePalette p, {required this.icon})
    : ink = p.brandInk,
      fill = p.tint;

  final IconData icon;

  /// 图标色。
  final Color ink;

  /// 图标底是实色：测试直接读它和图标比对比度，不用关心压在哪层背景上。
  final Color fill;
}

_NoticeTone _toneOf(HomePalette p, WaterNoticeKind kind) {
  switch (kind) {
    case WaterNoticeKind.success:
      return _NoticeTone.semantic(
        p,
        icon: Ionicons.checkmark_circle,
        light: HomePromptColors.success,
        dark: HomePromptColors.successDark,
      );
    case WaterNoticeKind.notice:
      return _NoticeTone.brand(p, icon: Ionicons.information_circle);
    case WaterNoticeKind.warning:
      return _NoticeTone.semantic(
        p,
        icon: Ionicons.alert_circle,
        light: HomePromptColors.warning,
        dark: HomePromptColors.warningDark,
      );
    case WaterNoticeKind.error:
      return _NoticeTone.semantic(
        p,
        icon: Ionicons.close_circle,
        light: HomePromptColors.error,
        dark: HomeT.destructiveDark,
      );
  }
}
