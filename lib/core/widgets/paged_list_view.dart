import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../network/paginated.dart';
import 'common.dart';
import 'state_views.dart';

typedef PageFetcher<T> = Future<Paginated<T>> Function(int page);

/// Infinite-scroll list with pull-to-refresh and loading / empty / error
/// states. Give it a new [Key] to restart from page 1 (e.g. filters changed).
class PagedListView<T> extends StatefulWidget {
  const PagedListView({
    super.key,
    required this.fetch,
    required this.itemBuilder,
    this.emptyMessage,
    this.emptyIcon = Icons.inbox_outlined,
    this.padding = const EdgeInsets.only(bottom: 88),
    this.separated = true,
  });

  final PageFetcher<T> fetch;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String? emptyMessage;
  final IconData emptyIcon;
  final EdgeInsets padding;
  final bool separated;

  @override
  State<PagedListView<T>> createState() => PagedListViewState<T>();
}

class PagedListViewState<T> extends State<PagedListView<T>> {
  final _items = <T>[];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;
  DateTime? _cachedAt;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> refresh() => _load(reset: true);

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.fetch(reset ? 1 : _page + 1);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(result.items);
        _page = result.page;
        _hasMore = result.hasMore && result.items.isNotEmpty;
        _cachedAt = result.cachedAt;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.pixels > n.metrics.maxScrollExtent - 300 &&
        _hasMore &&
        !_loading &&
        _error == null) {
      _load();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      if (_loading) return const LoadingView();
      if (_error != null) {
        return RefreshIndicator(
          onRefresh: refresh,
          child: ErrorView(error: _error!, onRetry: refresh),
        );
      }
      return RefreshIndicator(
        onRefresh: refresh,
        child: EmptyView(message: widget.emptyMessage, icon: widget.emptyIcon),
      );
    }
    final hasBanner = _cachedAt != null;
    final count = _items.length + 1 + (hasBanner ? 1 : 0);
    return RefreshIndicator(
      onRefresh: refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: widget.padding,
          itemCount: count,
          separatorBuilder: (_, i) => widget.separated &&
                  i < count - 2 &&
                  !(hasBanner && i == 0)
              ? const Divider(height: 1)
              : const SizedBox.shrink(),
          itemBuilder: (context, index) {
            if (hasBanner && index == 0) return CachedDataBanner(_cachedAt!);
            final i = index - (hasBanner ? 1 : 0);
            if (i < _items.length) return widget.itemBuilder(context, _items[i]);
            return _footer(context);
          },
        ),
      ),
    );
  }

  Widget _footer(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(errorMessage(context, _error!), textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: Text(context.tr('retry'))),
        ]),
      );
    }
    return const SizedBox(height: 8);
  }
}
