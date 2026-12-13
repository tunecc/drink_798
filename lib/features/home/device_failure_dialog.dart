import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/services/diagnostic_log.dart';
import 'home_palette.dart';

const deviceFailureDialogKey = Key('deviceFailureDialog');
const deviceFailureCopyKey = Key('deviceFailureCopy');
const deviceFailureCloseKey = Key('deviceFailureClose');

const diagnosticsHistoryDialogKey = Key('diagnosticsHistoryDialog');
const diagnosticsHistoryCopyKey = Key('diagnosticsHistoryCopy');
const diagnosticsHistoryClearKey = Key('diagnosticsHistoryClear');
const diagnosticsHistoryCloseKey = Key('diagnosticsHistoryClose');

/// Shows a device-operation failure that carries a copyable diagnostic.
///
/// Falls back to a snackbar when no navigator context exists (for example a
/// controller exercised without a widget tree).
Future<void> showDeviceFailureDialog({
  required String title,
  required String message,
  required String diagnosticText,
  BuildContext? context,
}) async {
  final targetContext = context ?? Get.context;
  if (targetContext == null) {
    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 6),
    );
    return;
  }
  await showDialog<void>(
    context: targetContext,
    barrierDismissible: true,
    builder: (_) => _DeviceFailureDialog(
      title: title,
      message: message,
      diagnosticText: diagnosticText,
    ),
  );
}

class _DeviceFailureDialog extends StatefulWidget {
  const _DeviceFailureDialog({
    required this.title,
    required this.message,
    required this.diagnosticText,
  });

  final String title;
  final String message;
  final String diagnosticText;

  @override
  State<_DeviceFailureDialog> createState() => _DeviceFailureDialogState();
}

class _DeviceFailureDialogState extends State<_DeviceFailureDialog> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.diagnosticText));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final hasDiagnostic = widget.diagnosticText.trim().isNotEmpty;

    return AlertDialog(
      key: deviceFailureDialogKey,
      backgroundColor: p.card,
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Text(
          widget.message,
          style: TextStyle(color: p.ink, height: 1.45),
        ),
      ),
      actions: [
        TextButton(
          key: deviceFailureCopyKey,
          onPressed: hasDiagnostic && !_copied ? _copy : null,
          style: TextButton.styleFrom(foregroundColor: p.brandInk),
          child: Text(_copied ? '已复制' : '复制诊断信息'),
        ),
        FilledButton(
          key: deviceFailureCloseKey,
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(backgroundColor: p.brandInk),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

/// Shows the recent device-operation failures kept on this device.
Future<void> showDiagnosticsHistoryDialog({
  required DiagnosticLog log,
  BuildContext? context,
}) async {
  final targetContext = context ?? Get.context;
  if (targetContext == null) return;
  await showDialog<void>(
    context: targetContext,
    builder: (_) => _DiagnosticsHistoryDialog(log: log),
  );
}

class _DiagnosticsHistoryDialog extends StatefulWidget {
  const _DiagnosticsHistoryDialog({required this.log});

  final DiagnosticLog log;

  @override
  State<_DiagnosticsHistoryDialog> createState() =>
      _DiagnosticsHistoryDialogState();
}

class _DiagnosticsHistoryDialogState extends State<_DiagnosticsHistoryDialog> {
  late Future<List<DeviceFailureDiagnostic>> _entries;

  @override
  void initState() {
    super.initState();
    _entries = widget.log.readRecent();
  }

  Future<void> _copy(List<DeviceFailureDiagnostic> entries) async {
    final text = diagnosticsCopyText(entries);
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    Get.snackbar(
      '已复制',
      '诊断信息已复制到剪贴板',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _clear() async {
    await widget.log.clear();
    if (!mounted) return;
    setState(() {
      _entries = Future.value(const <DeviceFailureDiagnostic>[]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);

    return AlertDialog(
      key: diagnosticsHistoryDialogKey,
      backgroundColor: p.card,
      title: const Text('故障诊断'),
      content: SizedBox(
        width: double.maxFinite,
        child: FutureBuilder<List<DeviceFailureDiagnostic>>(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final entries = snapshot.data ?? const <DeviceFailureDiagnostic>[];
            if (entries.isEmpty) {
              return Text(
                '暂无设备操作失败记录',
                style: TextStyle(color: p.inkSecondary),
              );
            }
            return ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                child: SelectableText(
                  diagnosticsCopyText(entries),
                  style: const TextStyle(fontSize: 12, height: 1.4),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        FutureBuilder<List<DeviceFailureDiagnostic>>(
          future: _entries,
          builder: (context, snapshot) {
            final entries = snapshot.data ?? const <DeviceFailureDiagnostic>[];
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  key: diagnosticsHistoryClearKey,
                  onPressed: entries.isEmpty ? null : _clear,
                  style: TextButton.styleFrom(
                    foregroundColor: p.destructive,
                  ),
                  child: const Text('清空'),
                ),
                TextButton(
                  key: diagnosticsHistoryCopyKey,
                  onPressed: entries.isEmpty ? null : () => _copy(entries),
                  style: TextButton.styleFrom(
                    foregroundColor: p.brandInk,
                  ),
                  child: const Text('复制全部'),
                ),
              ],
            );
          },
        ),
        FilledButton(
          key: diagnosticsHistoryCloseKey,
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(backgroundColor: p.brandInk),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
