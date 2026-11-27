import '../utils/json.dart';

/// Pagination envelope used by all list endpoints:
/// `{ items, page, per_page, total, pages }`.
class Paginated<T> {
  const Paginated({
    required this.items,
    required this.page,
    required this.perPage,
    required this.total,
    required this.pages,
    this.cachedAt,
  });

  /// Accepts the paginated envelope or, defensively, a plain JSON array.
  factory Paginated.fromJson(
    Object? json,
    T Function(Json json) parseItem, {
    DateTime? cachedAt,
  }) {
    if (json is List) {
      final items = asList(json, parseItem);
      return Paginated(
        items: items,
        page: 1,
        perPage: items.length,
        total: items.length,
        pages: 1,
        cachedAt: cachedAt,
      );
    }
    final map = asJson(json);
    return Paginated(
      items: asList(map['items'], parseItem),
      page: asInt(map['page'], 1),
      perPage: asInt(map['per_page'], 20),
      total: asInt(map['total']),
      pages: asInt(map['pages'], 1),
      cachedAt: cachedAt,
    );
  }

  final List<T> items;
  final int page;
  final int perPage;
  final int total;
  final int pages;

  /// Set when the data comes from the offline cache.
  final DateTime? cachedAt;

  bool get hasMore => page < pages;
}
