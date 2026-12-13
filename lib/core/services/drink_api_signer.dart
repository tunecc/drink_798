import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 惠生活798 接口签名。
///
/// 算法从官方 App 3.1.8 逆向还原。官方对业务请求追加 `?sign=<MD5>` 查询参数，
/// 服务端据此校验请求合法性。
///
/// 两条签名路径共用同一套序列化与编码规则：
/// 1. 把参数序列化为 `k=v` 以 `&` 连接的字符串（[serialize]）
/// 2. 登录签名（[loginSign]）：追加官方登录固定串后，经 [objcEncode] 编码再取 MD5
///    长签名（[longSign]）：追加时间档位、身份片段与密钥片段后，经 [objcEncode] 编码再取 MD5
///
/// 注意：MD5 的输入是**编码后**的字符串，且编码规则必须匹配 ObjC 的
/// `URLQueryAllowedCharacterSet`（放行 `=`、`&` 等字符），不能使用 Dart 的
/// `Uri.encodeQueryComponent`。
class DrinkApiSigner {
  DrinkApiSigner._();

  /// 序列化请求参数。
  ///
  /// 参数键按字典序升序排列，格式化为 `键=值`，以 `&` 连接。
  /// 布尔值转写为小写的 `true` / `false`。值为 null 或空字符串的参数被跳过。
  static String serialize(Map<String, dynamic> params) {
    final keys = params.keys
        .where((k) => params[k] != null && params[k] != '')
        .toList()
      ..sort();
    return keys.map((k) {
      final value = params[k];
      final text = value is bool ? (value ? 'true' : 'false') : '$value';
      return '$k=$text';
    }).join('&');
  }

  /// ObjC 兼容的百分号编码。
  ///
  /// 放行集对应 ObjC 的 `URLQueryAllowedCharacterSet` 去掉 `{}":,` 后的结果：
  /// 英文字母、数字，以及 `-` `.` `_` `~` `!` `$` `&` `'` `(` `)` `*` `+`
  /// `;` `=` `?` `@` `/`。其余字符按 UTF-8 字节逐字节编码为 `%XX`。
  static String objcEncode(String input) {
    final bytes = utf8.encode(input);
    final buffer = StringBuffer();
    for (final byte in bytes) {
      if (_isAllowed(byte)) {
        buffer.writeCharCode(byte);
      } else {
        buffer.write('%');
        buffer.write(byte.toRadixString(16).toUpperCase().padLeft(2, '0'));
      }
    }
    return buffer.toString();
  }

  static bool _isAllowed(int byte) {
    final isAlphaNumeric = (byte >= 0x30 && byte <= 0x39) ||
        (byte >= 0x41 && byte <= 0x5A) ||
        (byte >= 0x61 && byte <= 0x7A);
    return isAlphaNumeric || _unreservedMarks.contains(byte);
  }

  static const Set<int> _unreservedMarks = {
    0x2D, // -
    0x2E, // .
    0x5F, // _
    0x7E, // ~
    0x21, // !
    0x24, // $
    0x26, // &
    0x27, // '
    0x28, // (
    0x29, // )
    0x2A, // *
    0x2B, // +
    0x3B, // ;
    0x3D, // =
    0x3F, // ?
    0x40, // @
    0x2F, // /
  };

  /// 四个密钥的 MD5 摘要，按序为 k1..k4。
  static final String key1 = md5Hex('eZ');
  static final String key2 = md5Hex('kzyZ');
  static final String key3 = md5Hex('null');
  static final String key4 = md5Hex('hn');

  static String md5Hex(String input) => md5.convert(utf8.encode(input)).toString();

  /// 固定盐值，按官方算法的拼接顺序。
  static const String _salt1 = 'dF6hJ9kL2nP';
  static const String _salt2 = 'rT8wY1';
  static const String _salt3 = 'G';
  static const String _salt4 = 'iM7oQ';
  static const String _salt5 = 'v';

  /// 取摘要字符串中第 [index] 个字符（0-based）。
  ///
  /// 摘要固定 32 位，下标越界返回空串——与官方在密钥异常时的降级行为一致。
  static String _charAt(String source, int index) {
    if (index < 0 || index >= source.length) return '';
    return source[index];
  }

  /// 登录签名固定串：官方登录请求追加的协议常量。
  static const String loginSalt = 'aB3dF6hJ9kL2nP5rT8wY1eG4iM7oQ0v';

  /// 积分登录（ApplicationType=1,5）使用的签名固定串。
  ///
  /// 与设备登录的 [loginSalt] 不同；来自 qlife-798 已验证的 1,5 登录请求。
  static const String pointsLoginSalt = 'K9xP2QnR5T8wY3fA7cE1gJ4mL6oU0sZ';

  /// 登录签名，用于 `acc/login`。
  ///
  /// 序列化参数后追加 [salt]，按官方编码规则编码再取 MD5。
  /// 对 `authCode`/`un` 这类数字参数，编码步骤不改变输入，但保留以对齐官方流程。
  static String loginSign(
    Map<String, dynamic> params, {
    String salt = loginSalt,
  }) {
    return md5Hex(objcEncode('${serialize(params)}$salt'));
  }

  /// 长签名。当前没有生产调用（设备请求不附加签名），保留以保持与官方算法的可比性。
  ///
  /// 在 [_keyFragments] 拼出的密钥片段与盐值之前，于序列化参数之后插入三段：
  /// 时间档位值、token 的后 8 个字符、uid 的后 8 个字符。
  ///
  /// 时间档位值为 `30 * ((nowMillis + lat - lng) / 30000)`，整数除法，
  /// 每 30 秒一档。lat 与 lng 为位置修正值，本项目恒取 0——官方从
  /// `NSUserDefaults` 读取定位缓存，客户端不引入定位权限。
  ///
  /// token 或 uid 长度小于 8 时，对应片段置为空串，与官方降级行为一致。
  static String longSign(
    Map<String, dynamic> params, {
    required String token,
    required String uid,
    int? nowMillis,
  }) {
    final query = serialize(params);
    final tick = _timeTick(nowMillis ?? DateTime.now().millisecondsSinceEpoch);
    final raw = '$query$tick${_tail8(token)}${_tail8(uid)}${_keyFragments()}';
    return md5Hex(objcEncode(raw));
  }

  /// 密钥字符片段与固定盐值的拼接，长签名使用。
  ///
  /// 顺序必须严格对应官方格式串
  /// `%@%@%@%@dF6hJ9kL2nP%@rT8wY1%@G%@iM7oQ%@v`：
  ///
  /// ```
  /// k1[1] k2[25]↑ k3[0] │ dF6hJ9kL2nP │ k4[18] │ rT8wY1 │ k2[21] │ G │ k3[23] │ iM7oQ │ k1[15] │ v
  /// ```
  ///
  /// 字符片段分散插在盐值之间，不能聚成一圈再拼盐值——那样会得到不同
  /// 的 MD5 输入，服务端返回「验签失败」。下标均为 1-based。
  static String _keyFragments() {
    final buffer = StringBuffer()
      ..write(_charAt(key1, 1))
      ..write(_charAt(key2, 25).toUpperCase())
      ..write(_charAt(key3, 0))
      ..write(_salt1) // dF6hJ9kL2nP
      ..write(_charAt(key4, 18))
      ..write(_salt2) // rT8wY1
      ..write(_charAt(key2, 21))
      ..write(_salt3) // G
      ..write(_charAt(key3, 23))
      ..write(_salt4) // iM7oQ
      ..write(_charAt(key1, 15))
      ..write(_salt5); // v
    return buffer.toString();
  }

  /// 时间档位：每 30 秒一档。
  static int _timeTick(int millis) {
    const lat = 0;
    const lng = 0;
    return 30 * ((millis + lat - lng) ~/ 30000);
  }

  /// 取字符串后 8 个字符；不足 8 个时返回空串。
  static String _tail8(String value) {
    if (value.length < 8) return '';
    return value.substring(value.length - 8);
  }
}
