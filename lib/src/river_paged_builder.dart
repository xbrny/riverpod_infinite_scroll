import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:riverpod_infinite_scroll/src/paged_notifier_mixin.dart';
import 'package:riverpod_infinite_scroll/src/paged_state.dart';

typedef PagedBuilder<PageKeyType, ItemType> = Widget Function(
    PagingState<PageKeyType, ItemType> state,
    VoidCallback fetchNextPage,
    PagedChildBuilderDelegate<ItemType> builder);

typedef InfiniteScrollProvider<PageKeyType, ItemType> = StateNotifierProvider<
    PagedNotifierMixin<PageKeyType, ItemType,
        PagedState<PageKeyType, ItemType>>,
    PagedState<PageKeyType, ItemType>>;
typedef InfiniteScrollAutoDisposeProvider<PageKeyType, ItemType>
    = StateNotifierProvider<
        PagedNotifierMixin<PageKeyType, ItemType,
            PagedState<PageKeyType, ItemType>>,
        PagedState<PageKeyType, ItemType>>;

/// [RiverPagedBuilder] will build your infinite, scrollable list.
/// It expects a Riverpod [StateNotifierProvider]
class RiverPagedBuilder<PageKeyType, ItemType> extends ConsumerStatefulWidget {
  final InfiniteScrollProvider<PageKeyType, ItemType>? _provider;
  final InfiniteScrollAutoDisposeProvider<PageKeyType, ItemType>?
      _autoDisposeProvider;

  final PageKeyType firstPageKey;
  final int limit;

  /// Choose if to add a Pull to refresh functionality
  /// This wil call `ref.refresh(provider)` internally
  /// Default [false]
  final bool pullToRefresh;

  /// Choose if infinite scrolling functionality should be enabled
  /// Default [true]
  final bool enableInfiniteScroll;

  /// The number of remaining invisible items that should trigger a new fetch.
  final int? invisibleItemsThreshold;

  final ItemWidgetBuilder<ItemType> itemBuilder;
  final PagedBuilder<PageKeyType, ItemType> pagedBuilder;

  final Widget Function(BuildContext context, PagingController controller)?
      firstPageErrorIndicatorBuilder;
  final Widget Function(BuildContext context, PagingController controller)?
      firstPageProgressIndicatorBuilder;
  final Widget Function(BuildContext context, PagingController controller)?
      noItemsFoundIndicatorBuilder;
  final Widget Function(BuildContext context, PagingController controller)?
      newPageErrorIndicatorBuilder;
  final Widget Function(BuildContext context, PagingController controller)?
      newPageProgressIndicatorBuilder;
  final Widget Function(BuildContext context, PagingController controller)?
      noMoreItemsIndicatorBuilder;

  const RiverPagedBuilder(
      {required InfiniteScrollProvider<PageKeyType, ItemType> provider,
      required this.pagedBuilder,
      required this.itemBuilder,
      required this.firstPageKey,
      this.limit = 20,
      this.pullToRefresh = false,
      this.enableInfiniteScroll = true,
      this.firstPageErrorIndicatorBuilder,
      this.firstPageProgressIndicatorBuilder,
      this.noItemsFoundIndicatorBuilder,
      this.newPageErrorIndicatorBuilder,
      this.newPageProgressIndicatorBuilder,
      this.noMoreItemsIndicatorBuilder,
      this.invisibleItemsThreshold,
      super.key})
      : _provider = provider,
        _autoDisposeProvider = null;

  const RiverPagedBuilder.autoDispose(
      {required InfiniteScrollAutoDisposeProvider<PageKeyType, ItemType>
          provider,
      required this.pagedBuilder,
      required this.itemBuilder,
      required this.firstPageKey,
      this.limit = 20,
      this.pullToRefresh = false,
      this.enableInfiniteScroll = true,
      this.firstPageErrorIndicatorBuilder,
      this.firstPageProgressIndicatorBuilder,
      this.noItemsFoundIndicatorBuilder,
      this.newPageErrorIndicatorBuilder,
      this.newPageProgressIndicatorBuilder,
      this.noMoreItemsIndicatorBuilder,
      this.invisibleItemsThreshold,
      super.key})
      : _provider = null,
        _autoDisposeProvider = provider;

  @override
  ConsumerState<RiverPagedBuilder<PageKeyType, ItemType>> createState() =>
      _RiverPagedBuilderState<PageKeyType, ItemType>();
}

class _RiverPagedBuilderState<PageKeyType, ItemType>
    extends ConsumerState<RiverPagedBuilder<PageKeyType, ItemType>> {

  InfiniteScrollAutoDisposeProvider<PageKeyType, ItemType> get _provider => widget._provider ?? widget._autoDisposeProvider!;

  @override
  void initState() {
    super.initState();
    // Trigger the first page load after the first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadFirstPage();
    });
  }

  void _loadFirstPage() {
    final currentState = ref.read<PagedState<PageKeyType, ItemType>>(_provider);
    // Only load if we don't have any records yet
    if (currentState.records == null || currentState.records!.isEmpty) {
      ref.read(_provider.notifier).load(widget.firstPageKey, widget.limit);
    }
  }

  PagingState<PageKeyType, ItemType> _convertToPagingState(PagedState<PageKeyType, ItemType> state) {
    // Convert the flat records list into pages format
    // Each page should be a separate list in the pages array
    final pages = <List<ItemType>>[];
    final keys = <PageKeyType>[];

    if (state.records != null && state.records!.isNotEmpty) {
      // For now, we'll treat all records as a single page
      // This is a simplification - ideally we'd track individual pages
      pages.add(state.records!);
      // The keys list must have the same length as pages
      // Since we're treating all records as one page, we only need one key
      if (state.previousPageKeys.isNotEmpty) {
        keys.add(state.previousPageKeys.first);
      } else {
        keys.add(widget.firstPageKey);
      }
    }

    return PagingState(
      error: state.error,
      pages: pages,
      keys: keys,
      hasNextPage: state.nextPageKey != null,
      isLoading: false,
    );
  }

  Future<void> _fetchNextPage() async {
    final currentState = ref.read<PagedState<PageKeyType, ItemType>>(_provider);

    // Determine the next page key
    PageKeyType? nextPageKey = currentState.nextPageKey;

    // If this is the first load and we have no records yet
    if (currentState.records == null || currentState.records!.isEmpty) {
      nextPageKey = widget.firstPageKey;
    }

    // Check if infinite scroll is disabled and we're not on the first page
    if (!widget.enableInfiniteScroll && nextPageKey != widget.firstPageKey) {
      return;
    }

    if (nextPageKey != null) {
      await ref.read(_provider.notifier).load(nextPageKey, widget.limit);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watch the provider state and convert it to PagingState
    final providerState = ref.watch<PagedState<PageKeyType, ItemType>>(_provider);
    final pagingState = _convertToPagingState(providerState);

    // Allow possibility to customize indicators
    final builderDelegate = PagedChildBuilderDelegate<ItemType>(
      itemBuilder: widget.itemBuilder,
      // Note: Custom indicator builders that require PagingController are not supported in v5.x
      // Users should use the default indicators or create custom ones without PagingController
      invisibleItemsThreshold: widget.invisibleItemsThreshold ?? 3,
    );

    // return a [PagedBuilder]
    var pagedBuilder = widget.pagedBuilder(pagingState, _fetchNextPage, builderDelegate);

    // Add pull to refresh functionality if specified
    if (widget.pullToRefresh) {
      pagedBuilder = RefreshIndicator(
          onRefresh: () async => ref.refresh(_provider), child: pagedBuilder);
    }

    return pagedBuilder;
  }
}
