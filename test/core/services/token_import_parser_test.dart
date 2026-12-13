import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/services/token_import_parser.dart';

void main() {
  group('TokenImportParser', () {
    test('parses a bare token as a main token', () {
      final parsed = TokenImportParser.parse('  bare-token  ');

      expect(parsed.errors, isEmpty);
      expect(parsed.candidates, hasLength(1));
      final candidate = parsed.candidates.single;
      expect(candidate.lineNumber, 1);
      expect(candidate.mainToken, 'bare-token');
      expect(candidate.appToken, isEmpty);
      expect(candidate.phone, isEmpty);
    });

    test('parses a qlife line into phone, main, and app tokens', () {
      final parsed = TokenImportParser.parse(
        '13800138000#main-token#app-token',
      );

      expect(parsed.errors, isEmpty);
      final candidate = parsed.candidates.single;
      expect(candidate.phone, '13800138000');
      expect(candidate.mainToken, 'main-token');
      expect(candidate.appToken, 'app-token');
    });

    test('ignores a # header line before a qlife data line', () {
      final parsed = TokenImportParser.parse(
        '# 13800138000#你的主token#你的appToken\n'
        '13900000000#main-token#app-token',
      );

      expect(parsed.errors, isEmpty);
      expect(parsed.candidates, hasLength(1));
      final candidate = parsed.candidates.single;
      expect(candidate.lineNumber, 2);
      expect(candidate.phone, '13900000000');
      expect(candidate.mainToken, 'main-token');
      expect(candidate.appToken, 'app-token');
    });

    test('treats an empty third segment as no app token', () {
      final parsed = TokenImportParser.parse('13800138000#main-token#');

      expect(parsed.errors, isEmpty);
      expect(parsed.candidates.single.appToken, isEmpty);
    });

    test('ignores blank lines and surrounding whitespace', () {
      final parsed = TokenImportParser.parse(
        '\n  13800138000 # main-token # app-token  \n\n',
      );

      expect(parsed.errors, isEmpty);
      expect(parsed.candidates, hasLength(1));
      expect(parsed.candidates.single.mainToken, 'main-token');
    });

    test('reports a two-segment line and still parses the valid lines', () {
      final parsed = TokenImportParser.parse(
        '13800138000#main-token\nvalid-token',
      );

      expect(parsed.candidates, hasLength(1));
      expect(parsed.candidates.single.mainToken, 'valid-token');
      expect(parsed.errors, hasLength(1));
      expect(parsed.errors.single.lineNumber, 1);
      expect(parsed.errors.single.message, contains('格式'));
    });

    test('reports more than three segments', () {
      final parsed = TokenImportParser.parse('a#b#c#d');

      expect(parsed.candidates, isEmpty);
      expect(parsed.errors, hasLength(1));
      expect(parsed.errors.single.message, contains('格式'));
    });

    test('reports empty input as no token', () {
      final parsed = TokenImportParser.parse('  \n\n  ');

      expect(parsed.candidates, isEmpty);
      expect(parsed.errors.single.message, contains('No token'));
    });

    test('reports a qlife line whose phone has no digits', () {
      final parsed = TokenImportParser.parse('phone#main-token#app-token');

      expect(parsed.candidates, isEmpty);
      expect(parsed.errors, hasLength(1));
      expect(parsed.errors.single.message, contains('phone'));
    });

    test('reports a qlife line with an empty main token', () {
      final parsed = TokenImportParser.parse('13800138000##app-token');

      expect(parsed.candidates, isEmpty);
      expect(parsed.errors, hasLength(1));
      expect(parsed.errors.single.message, contains('main token'));
    });
  });
}
