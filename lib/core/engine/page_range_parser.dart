/// Parses human-friendly 1-based page range strings like "1-5, 8, 10-12"
/// into a deduplicated, ordered list of 0-based page indices.
class PageRangeResult {
  const PageRangeResult.ok(this.zeroBasedPages) : errorMessage = null;
  const PageRangeResult.error(this.errorMessage) : zeroBasedPages = const [];

  final List<int> zeroBasedPages;
  final String? errorMessage;

  bool get isValid => errorMessage == null;
}

class PageRangeParser {
  static PageRangeResult parse(String input, {required int totalPages}) {
    if (totalPages <= 0) {
      return const PageRangeResult.error('Document has no printable pages.');
    }

    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return PageRangeResult.ok(List<int>.generate(totalPages, (i) => i));
    }

    final seen = <int>{};
    final result = <int>[];
    final segments = trimmed.split(',');

    for (final rawSegment in segments) {
      final segment = rawSegment.trim();
      if (segment.isEmpty) continue;

      if (segment.contains('-')) {
        final parts = segment.split('-');
        if (parts.length != 2) {
          return PageRangeResult.error('Invalid range "$segment". Use e.g. 1-5.');
        }
        final start = int.tryParse(parts[0].trim());
        final end = int.tryParse(parts[1].trim());
        if (start == null || end == null) {
          return PageRangeResult.error('Invalid numbers in "$segment".');
        }
        if (start < 1 || end < 1 || start > totalPages || end > totalPages) {
          return PageRangeResult.error(
            'Range "$segment" is outside 1–$totalPages.',
          );
        }
        if (start > end) {
          return PageRangeResult.error(
            'Range "$segment" must go from smaller to larger page.',
          );
        }
        for (var p = start; p <= end; p++) {
          final idx = p - 1;
          if (seen.add(idx)) result.add(idx);
        }
      } else {
        final page = int.tryParse(segment);
        if (page == null) {
          return PageRangeResult.error('Invalid page number "$segment".');
        }
        if (page < 1 || page > totalPages) {
          return PageRangeResult.error(
            'Page $page is outside 1–$totalPages.',
          );
        }
        final idx = page - 1;
        if (seen.add(idx)) result.add(idx);
      }
    }

    if (result.isEmpty) {
      return const PageRangeResult.error('Enter at least one page to print.');
    }

    return PageRangeResult.ok(result);
  }
}
