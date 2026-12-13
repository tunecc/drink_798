import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/wallet.dart';

/// 拉起支付宝：Android 走原生 SDK，iOS 走 `alipays://` URL Scheme。
///
/// 支付结果只做提示；充值是否到账始终以 `/bill/view-full` 的账单状态为准。
class AlipayService {
  static const MethodChannel _channel = MethodChannel('drink_798/alipay');

  /// 拉起支付宝并返回结果；不可用或异常时返回失败，不抛出。
  Future<AlipayOutcome> pay(String orderInfo) async {
    if (orderInfo.isEmpty) {
      return const AlipayOutcome(AlipayResultKind.failed, '支付参数为空');
    }
    if (kIsWeb) {
      return const AlipayOutcome(AlipayResultKind.failed, '当前平台不支持支付宝支付');
    }

    if (Platform.isAndroid) {
      try {
        final result = await _channel.invokeMethod<Object?>(
          'pay',
          <String, Object?>{'orderInfo': orderInfo},
        );
        if (result is Map) {
          return parseAlipayResult(result);
        }
        return const AlipayOutcome(
          AlipayResultKind.failed,
          '支付宝返回格式异常',
        );
      } on MissingPluginException {
        return const AlipayOutcome(
          AlipayResultKind.failed,
          '当前设备不支持支付宝支付',
        );
      } on PlatformException catch (error) {
        return AlipayOutcome(
          AlipayResultKind.failed,
          '支付宝支付失败：${error.message ?? error.code}',
        );
      } catch (error) {
        return AlipayOutcome(AlipayResultKind.failed, '支付宝支付失败：$error');
      }
    }

    if (Platform.isIOS) {
      final target = Uri.parse(
        'alipays://platformapi/startapp?appId=20000125'
        '&orderSuffix=${Uri.encodeComponent(orderInfo)}',
      );
      try {
        final launched = await launchUrl(
          target,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) {
          return const AlipayOutcome(
            AlipayResultKind.failed,
            '未安装支付宝或无法打开',
          );
        }
        return const AlipayOutcome(
          AlipayResultKind.processing,
          '支付结果确认中，请稍后刷新余额',
        );
      } catch (_) {
        return const AlipayOutcome(
          AlipayResultKind.failed,
          '未安装支付宝或无法打开',
        );
      }
    }

    return const AlipayOutcome(AlipayResultKind.failed, '当前平台不支持支付宝支付');
  }

  /// 解析原生 SDK 返回：`resultStatus` 与 `memo`。
  static AlipayOutcome parseAlipayResult(Map<dynamic, dynamic> result) {
    final status = result['resultStatus']?.toString() ?? '';
    final memo = result['memo']?.toString() ?? '';
    switch (status) {
      case '9000':
        return const AlipayOutcome(AlipayResultKind.success, '充值成功');
      case '8000':
      case '6004':
        return const AlipayOutcome(
          AlipayResultKind.processing,
          '支付结果确认中，请稍后刷新余额',
        );
      case '6001':
        return const AlipayOutcome(AlipayResultKind.cancelled, '已取消支付');
      default:
        return AlipayOutcome(
          AlipayResultKind.failed,
          memo.isEmpty ? '支付失败' : '支付失败：$memo',
        );
    }
  }
}
