import 'package:flipprint/core/engine/page_range_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PageRangeParser', () {
    test('empty input selects all pages', () {
      final res = PageRangeParser.parse('', totalPages: 4);
      expect(res.isValid, isTrue);
      expect(res.zeroBasedPages, equals([0, 1, 2, 3]));
    });

    test('parses mixed ranges and single pages without duplicates', () {
      final res = PageRangeParser.parse('1-3, 5, 2-4, 7', totalPages: 10);
      expect(res.isValid, isTrue);
      expect(res.zeroBasedPages, equals([0, 1, 2, 4, 3, 6]));
    });

    test('rejects out-of-bounds page numbers', () {
      final res = PageRangeParser.parse('1-12', totalPages: 10);
      expect(res.isValid, isFalse);
      expect(res.errorMessage, isNotNull);
    });

    test('rejects descending ranges', () {
      final res = PageRangeParser.parse('5-2', totalPages: 10);
      expect(res.isValid, isFalse);
    });

    test('rejects garbage input', () {
      final res = PageRangeParser.parse('abc', totalPages: 10);
      expect(res.isValid, isFalse);
    });
  });
}
