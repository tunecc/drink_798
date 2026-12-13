import '../models/account.dart';

/// Parses one token per line, or the qlife form `phone#mainToken#appToken`.
class TokenImportParser {
  static final RegExp _nonDigits = RegExp(r'[^0-9]');

  static ParsedTokenInput parse(String raw) {
    final candidates = <TokenCandidate>[];
    final errors = <ImportLineError>[];
    final lines = raw.split('\n');

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index].trim();
      if (line.isEmpty) continue;
      // Exported credential blocks often carry a header such as
      // `# 13800138000#主token#appToken`; it is documentation, not data.
      if (line.startsWith('#')) continue;

      final parts = line.split('#').map((part) => part.trim()).toList();
      if (parts.length == 1) {
        if (parts[0].isEmpty) {
          errors.add(
            ImportLineError(
              lineNumber: index + 1,
              raw: line,
              message: 'Token 为空',
            ),
          );
          continue;
        }
        candidates.add(
          TokenCandidate(
            lineNumber: index + 1,
            raw: line,
            phone: '',
            mainToken: parts[0],
            appToken: '',
          ),
        );
        continue;
      }

      if (parts.length != 3) {
        errors.add(
          ImportLineError(
            lineNumber: index + 1,
            raw: line,
            message: '格式无效：每行应为 token 或 手机号#主token#appToken',
          ),
        );
        continue;
      }

      final phone = parts[0].replaceAll(_nonDigits, '');
      if (phone.isEmpty) {
        errors.add(
          ImportLineError(
            lineNumber: index + 1,
            raw: line,
            message: '格式无效：phone 必须包含数字',
          ),
        );
        continue;
      }
      if (parts[1].isEmpty) {
        errors.add(
          ImportLineError(
            lineNumber: index + 1,
            raw: line,
            message: '格式无效：main token 不能为空',
          ),
        );
        continue;
      }

      candidates.add(
        TokenCandidate(
          lineNumber: index + 1,
          raw: line,
          phone: phone,
          mainToken: parts[1],
          appToken: parts[2],
        ),
      );
    }

    if (candidates.isEmpty && errors.isEmpty) {
      errors.add(
        const ImportLineError(
          lineNumber: 0,
          raw: '',
          message: 'No token provided',
        ),
      );
    }

    return ParsedTokenInput(candidates: candidates, errors: errors);
  }
}
