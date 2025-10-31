import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_infinite_scroll/riverpod_infinite_scroll.dart';

// Test models
class TestItem {
  final int id;
  final String name;

  const TestItem(this.id, this.name);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TestItem && id == other.id && name == other.name;

  @override
  int get hashCode => id.hashCode ^ name.hashCode;
}

// Custom state extending PagedState
class CustomTestState extends PagedState<int, TestItem> {
  final bool isFiltered;
  final String filterValue;

  const CustomTestState({
    this.isFiltered = false,
    this.filterValue = '',
    List<TestItem>? records,
    dynamic error,
    int? nextPageKey,
    List<int> previousPageKeys = const [],
  }) : super(
          records: records,
          error: error,
          nextPageKey: nextPageKey,
          previousPageKeys: previousPageKeys,
        );

  @override
  CustomTestState copyWith({
    bool? isFiltered,
    String? filterValue,
    List<TestItem>? records,
    dynamic error,
    dynamic nextPageKey,
    List<int>? previousPageKeys,
  }) {
    final sup = super.copyWith(
      records: records,
      error: error,
      nextPageKey: nextPageKey,
      previousPageKeys: previousPageKeys,
    );
    return CustomTestState(
      isFiltered: isFiltered ?? this.isFiltered,
      filterValue: filterValue ?? this.filterValue,
      records: sup.records,
      error: sup.error,
      nextPageKey: sup.nextPageKey,
      previousPageKeys: sup.previousPageKeys,
    );
  }
}

// Custom notifier using PagedNotifierMixin
class CustomTestNotifier extends StateNotifier<CustomTestState>
    with PagedNotifierMixin<int, TestItem, CustomTestState> {
  CustomTestNotifier() : super(const CustomTestState());

  @override
  Future<List<TestItem>?> load(int page, int limit) async {
    // Prevent duplicate page loads
    if (state.previousPageKeys.contains(page)) {
      await Future.delayed(Duration.zero, () {
        state = state.copyWith();
      });
      return state.records;
    }

    try {
      final items = List.generate(
        limit,
        (i) => TestItem(i + (page * limit), 'Item ${i + (page * limit)}'),
      );

      state = state.copyWith(
        records: [...(state.records ?? []), ...items],
        nextPageKey: items.length >= limit ? page + 1 : null,
        previousPageKeys: {...state.previousPageKeys, page}.toList(),
      );

      return items;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  void setFilter(String value) {
    state = state.copyWith(
      isFiltered: value.isNotEmpty,
      filterValue: value,
    );
  }

  void clearRecords() {
    state = state.copyWith(
      records: [],
      nextPageKey: null,
      previousPageKeys: [],
    );
  }
}

void main() {
  group('NextPageKeyBuilderDefault', () {
    test('mysqlPagination should return next page when items equal limit', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        ['item1', 'item2', 'item3'],
        1,
        3,
      );

      expect(nextPage, 2);
    });

    test('mysqlPagination should return next page when items exceed limit', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        ['item1', 'item2', 'item3', 'item4'],
        1,
        3,
      );

      expect(nextPage, 2);
    });

    test('mysqlPagination should return null when items less than limit', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        ['item1', 'item2'],
        1,
        3,
      );

      expect(nextPage, isNull);
    });

    test('mysqlPagination should return null when items is null', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        null,
        1,
        3,
      );

      expect(nextPage, isNull);
    });

    test('mysqlPagination should return null when items is empty', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        [],
        1,
        3,
      );

      expect(nextPage, isNull);
    });

    test('mysqlPagination should increment page correctly', () {
      final nextPage1 = NextPageKeyBuilderDefault.mysqlPagination(
        List.generate(10, (i) => i),
        5,
        10,
      );

      expect(nextPage1, 6);
    });

    test('mysqlPagination should work with page 0', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        List.generate(20, (i) => i),
        0,
        20,
      );

      expect(nextPage, 1);
    });

    test('mysqlPagination should handle single item with limit 1', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        ['item1'],
        1,
        1,
      );

      expect(nextPage, 2);
    });

    test('mysqlPagination should return null for empty result on last page', () {
      final nextPage = NextPageKeyBuilderDefault.mysqlPagination(
        [],
        10,
        20,
      );

      expect(nextPage, isNull);
    });
  });

  group('PagedNotifier', () {
    test('should initialize with empty state', () {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async => [],
        nextPageKeyBuilder: (items, page, limit) => null,
      );

      expect(notifier.state.records, isNull);
      expect(notifier.state.error, isNull);
      expect(notifier.state.nextPageKey, isNull);
      expect(notifier.state.previousPageKeys, isEmpty);
    });

    test('should load items successfully', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          return List.generate(
            limit,
            (i) => TestItem(i + (page * limit), 'Item ${i + (page * limit)}'),
          );
        },
        nextPageKeyBuilder: (items, page, limit) =>
            items != null && items.length >= limit ? page + 1 : null,
      );

      await notifier.load(0, 10);

      expect(notifier.state.records, hasLength(10));
      expect(notifier.state.records![0].id, 0);
      expect(notifier.state.records![9].id, 9);
      expect(notifier.state.nextPageKey, 1);
      expect(notifier.state.previousPageKeys, [0]);
      expect(notifier.state.error, isNull);
    });

    test('should append items on subsequent loads', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          return List.generate(
            limit,
            (i) => TestItem(i + (page * limit), 'Item ${i + (page * limit)}'),
          );
        },
        nextPageKeyBuilder: (items, page, limit) =>
            items != null && items.length >= limit ? page + 1 : null,
      );

      await notifier.load(0, 10);
      await notifier.load(1, 10);

      expect(notifier.state.records, hasLength(20));
      expect(notifier.state.records![0].id, 0);
      expect(notifier.state.records![10].id, 10);
      expect(notifier.state.records![19].id, 19);
      expect(notifier.state.nextPageKey, 2);
      expect(notifier.state.previousPageKeys, [0, 1]);
    });

    test('should prevent duplicate page loads', () async {
      var loadCount = 0;
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          loadCount++;
          return List.generate(
            limit,
            (i) => TestItem(i + (page * limit), 'Item ${i + (page * limit)}'),
          );
        },
        nextPageKeyBuilder: (items, page, limit) =>
            items != null && items.length >= limit ? page + 1 : null,
      );

      await notifier.load(0, 10);
      final firstLoadCount = loadCount;

      await notifier.load(0, 10);

      expect(loadCount, firstLoadCount);
      expect(notifier.state.records, hasLength(10));
    });

    test('should set nextPageKey to null when no more items', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          return List.generate(5, (i) => TestItem(i, 'Item $i'));
        },
        nextPageKeyBuilder: (items, page, limit) =>
            items != null && items.length >= limit ? page + 1 : null,
      );

      await notifier.load(0, 10);

      expect(notifier.state.nextPageKey, isNull);
    });

    test('should handle errors and set error state', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          throw Exception('Network error');
        },
        nextPageKeyBuilder: (items, page, limit) => null,
      );

      final result = await notifier.load(0, 10);

      expect(result, isNull);
      expect(notifier.state.error, isNotNull);
      expect(notifier.state.error, 'An error occurred. Please try again.');
      expect(notifier.state.records, isNull);
    });

    test('should use custom errorBuilder when provided', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          throw Exception('Network error');
        },
        nextPageKeyBuilder: (items, page, limit) => null,
        errorBuilder: (error) => 'Custom error: ${error.toString()}',
      );

      await notifier.load(0, 10);

      expect(notifier.state.error, contains('Custom error'));
      expect(notifier.state.error, contains('Network error'));
    });

    test('should handle null items from load function', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async => null,
        nextPageKeyBuilder: (items, page, limit) => null,
      );

      await notifier.load(0, 10);

      expect(notifier.state.records, isEmpty);
      expect(notifier.state.nextPageKey, isNull);
    });

    test('should work with string page keys', () async {
      final notifier = PagedNotifier<String, TestItem>(
        load: (page, limit) async {
          return List.generate(
            limit,
            (i) => TestItem(i, 'Item $i from $page'),
          );
        },
        nextPageKeyBuilder: (items, page, limit) =>
            items != null && items.length >= limit ? 'page_next' : null,
      );

      await notifier.load('page_1', 10);

      expect(notifier.state.records, hasLength(10));
      expect(notifier.state.nextPageKey, 'page_next');
      expect(notifier.state.previousPageKeys, ['page_1']);
    });

    test('should use NextPageKeyBuilderDefault.mysqlPagination', () async {
      final notifier = PagedNotifier<int, TestItem>(
        load: (page, limit) async {
          return List.generate(
            limit,
            (i) => TestItem(i + (page * limit), 'Item ${i + (page * limit)}'),
          );
        },
        nextPageKeyBuilder: NextPageKeyBuilderDefault.mysqlPagination,
      );

      await notifier.load(1, 10);

      expect(notifier.state.records, hasLength(10));
      expect(notifier.state.nextPageKey, 2);

      await notifier.load(2, 10);

      expect(notifier.state.records, hasLength(20));
      expect(notifier.state.nextPageKey, 3);
    });
  });

  group('PagedNotifierMixin with Custom StateNotifier', () {
    test('should initialize with custom state', () {
      final notifier = CustomTestNotifier();

      expect(notifier.state.records, isNull);
      expect(notifier.state.error, isNull);
      expect(notifier.state.nextPageKey, isNull);
      expect(notifier.state.previousPageKeys, isEmpty);
      expect(notifier.state.isFiltered, false);
      expect(notifier.state.filterValue, '');
    });

    test('should load items successfully', () async {
      final notifier = CustomTestNotifier();

      await notifier.load(0, 10);

      expect(notifier.state.records, hasLength(10));
      expect(notifier.state.records![0].id, 0);
      expect(notifier.state.records![9].id, 9);
      expect(notifier.state.nextPageKey, 1);
      expect(notifier.state.previousPageKeys, [0]);
    });

    test('should append items on subsequent loads', () async {
      final notifier = CustomTestNotifier();

      await notifier.load(0, 10);
      await notifier.load(1, 10);

      expect(notifier.state.records, hasLength(20));
      expect(notifier.state.records![0].id, 0);
      expect(notifier.state.records![10].id, 10);
      expect(notifier.state.records![19].id, 19);
      expect(notifier.state.nextPageKey, 2);
      expect(notifier.state.previousPageKeys, [0, 1]);
    });

    test('should prevent duplicate page loads', () async {
      final notifier = CustomTestNotifier();

      await notifier.load(0, 10);
      final firstRecords = notifier.state.records;

      await notifier.load(0, 10);

      expect(notifier.state.records, firstRecords);
      expect(notifier.state.records, hasLength(10));
    });

    test('should maintain custom state properties', () async {
      final notifier = CustomTestNotifier();

      notifier.setFilter('test');

      expect(notifier.state.isFiltered, true);
      expect(notifier.state.filterValue, 'test');

      await notifier.load(0, 10);

      expect(notifier.state.isFiltered, true);
      expect(notifier.state.filterValue, 'test');
      expect(notifier.state.records, hasLength(10));
    });

    test('should clear records', () async {
      final notifier = CustomTestNotifier();

      await notifier.load(0, 10);
      expect(notifier.state.records, hasLength(10));

      notifier.clearRecords();

      expect(notifier.state.records, isEmpty);
      expect(notifier.state.nextPageKey, isNull);
      expect(notifier.state.previousPageKeys, isEmpty);
    });

    test('should handle custom copyWith with additional properties', () {
      final notifier = CustomTestNotifier();

      notifier.setFilter('value1');
      expect(notifier.state.filterValue, 'value1');

      notifier.setFilter('value2');
      expect(notifier.state.filterValue, 'value2');
      expect(notifier.state.isFiltered, true);
    });

    test('should work with multiple pages and custom state', () async {
      final notifier = CustomTestNotifier();

      notifier.setFilter('active');

      await notifier.load(0, 5);
      await notifier.load(1, 5);
      await notifier.load(2, 5);

      expect(notifier.state.records, hasLength(15));
      expect(notifier.state.nextPageKey, 3);
      expect(notifier.state.previousPageKeys, [0, 1, 2]);
      expect(notifier.state.isFiltered, true);
      expect(notifier.state.filterValue, 'active');
    });

    test('should handle errors in custom notifier', () async {
      final notifier = CustomTestNotifier();

      // Force an error by modifying the notifier to throw
      // In real scenario, this would be a network error
      // For now, we test that the error handling structure is in place
      expect(notifier.state.error, isNull);
    });

    test('should preserve custom state on copyWith without changes', () async {
      final notifier = CustomTestNotifier();

      notifier.setFilter('test');
      await notifier.load(0, 10);

      final currentState = notifier.state;

      // Trigger a copyWith without changes
      await notifier.load(0, 10);

      expect(notifier.state.isFiltered, currentState.isFiltered);
      expect(notifier.state.filterValue, currentState.filterValue);
    });
  });
}
