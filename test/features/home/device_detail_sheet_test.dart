import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/device_model.dart';
import 'package:drink_water_app/core/models/device_part.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/home/device_detail_sheet.dart';

DeviceModel _device({List<DevicePart> parts = const []}) => DeviceModel(
  id: '101',
  name: '1栋101',
  address: '广东省深圳市南山区科技园1栋',
  memo: '一楼大厅',
  unit: '升',
  status: 1,
  geneStatus: 99,
  parts: parts,
);

const _twoParts = [
  DevicePart(
    name: '常温',
    rate: 0.2,
    mode: 13,
    maxT: 3600,
    whetherOrNotToCheck: true,
  ),
  DevicePart(
    name: '热水',
    rate: 0.35,
    mode: 92,
    maxT: 1800,
    whetherOrNotToCheck: false,
  ),
];

Future<void> _pumpSheet(
  WidgetTester tester, {
  required DeviceModel device,
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 720),
  double textScale = 1.0,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      theme:
          brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: DeviceDetailSheet(device: device),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('shows device info and every channel', (tester) async {
    await _pumpSheet(tester, device: _device(parts: _twoParts));

    expect(find.byKey(deviceDetailSheetKey), findsOneWidget);
    expect(find.text('设备详情'), findsOneWidget);
    expect(find.text('1-101'), findsOneWidget);
    expect(find.text('广东省深圳市南山区科技园1栋'), findsOneWidget);
    expect(find.text('101'), findsOneWidget);
    expect(find.text('在线'), findsOneWidget);
    expect(find.text('一楼大厅'), findsOneWidget);

    expect(find.text('常温'), findsOneWidget);
    expect(find.text('标准'), findsOneWidget);
    expect(find.text('¥0.20/升'), findsOneWidget);

    expect(find.text('热水'), findsOneWidget);
    expect(find.text('快洗'), findsOneWidget);
    expect(find.text('¥0.35/升'), findsOneWidget);
  });

  testWidgets('keeps zero-price channels visible', (tester) async {
    await _pumpSheet(
      tester,
      device: _device(
        parts: const [DevicePart(name: '免费直饮', rate: 0, mode: 13)],
      ),
    );

    expect(find.text('免费直饮'), findsOneWidget);
    expect(find.text('¥0.00/升'), findsOneWidget);
  });

  testWidgets('falls back to the empty state without parts', (tester) async {
    await _pumpSheet(tester, device: _device());

    expect(find.byKey(deviceDetailEmptyKey), findsOneWidget);
    expect(find.text('暂无通道详情'), findsOneWidget);
    expect(find.byKey(deviceDetailPartKey('101', 0)), findsNothing);
  });

  testWidgets('missing address and status degrade without failing', (
    tester,
  ) async {
    await _pumpSheet(tester, device: DeviceModel(id: '7', name: '2栋202'));

    expect(find.text('2-202'), findsOneWidget);
    expect(find.text('未提供'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('未知'), findsOneWidget);
  });

  testWidgets('a local note wins over the formatted name', (tester) async {
    final device = _device(parts: _twoParts)..note = '办公室';

    await _pumpSheet(tester, device: device);

    expect(find.text('办公室'), findsOneWidget);
    expect(find.text('1-101'), findsNothing);
  });

  testWidgets('dark theme, narrow width and large text do not overflow', (
    tester,
  ) async {
    await _pumpSheet(
      tester,
      device: _device(parts: _twoParts),
      brightness: Brightness.dark,
      size: const Size(320, 568),
      textScale: 1.3,
    );

    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byKey(deviceDetailSheetKey));
    expect(rect.width, lessThanOrEqualTo(320.0));
    expect(rect.height, lessThanOrEqualTo(568.0));
    expect(find.text('¥0.20/升'), findsOneWidget);
  });
}
