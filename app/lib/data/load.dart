// A screen's data through the shared cache (ADR 0023): what is already known draws on the first
// frame, and a refresh runs quietly behind it. The Dart twin of the web's useLoad
// (src/app/use-load.ts). A 401 needs nothing here: AnkrApi ends the session, and the app goes back
// to sign-in.

import 'package:flutter/widgets.dart';

import 'data_cache.dart';

/// Ready as soon as anything is known (even while it refreshes, or after a refresh failed);
/// loading only the first time; failed only when nothing was ever loaded.
sealed class Loaded<T> {
  const Loaded();
}

final class Loading<T> extends Loaded<T> {
  const Loading();
}

final class Ready<T> extends Loaded<T> {
  const Ready(this.data);

  final T data;
}

final class Failed<T> extends Loaded<T> {
  const Failed(this.error);

  final Object error;
}

/// What the cache knows for [query], as a screen reads it.
Loaded<T> loadedFrom<T>(CacheEntry<T> entry) {
  if (entry.hasData) return Ready(entry.data as T);
  final error = entry.error;
  if (error != null && !entry.fetching) return Failed(error);
  return Loading<T>();
}

/// Builds with what the cache knows for [query], and asks the server whenever the cache says the
/// answer is new, out of date (a write elsewhere) or older than [freshMs].
class QueryBuilder<T> extends StatefulWidget {
  const QueryBuilder({
    super.key,
    required this.cache,
    required this.query,
    required this.builder,
  });

  final DataCache cache;
  final Query<T> query;
  final Widget Function(BuildContext context, Loaded<T> loaded) builder;

  @override
  State<QueryBuilder<T>> createState() => _QueryBuilderState<T>();
}

class _QueryBuilderState<T> extends State<QueryBuilder<T>> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    widget.cache.addListener(_changed);
  }

  @override
  void didUpdateWidget(QueryBuilder<T> old) {
    super.didUpdateWidget(old);
    if (!identical(old.cache, widget.cache)) {
      old.cache.removeListener(_changed);
      widget.cache.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.cache.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Asks after the frame, never during a build (the cache announces the request).
  void _askIfNeeded() {
    if (_asking || !widget.cache.needsLoad(widget.query)) return;
    _asking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asking = false;
      if (!mounted || !widget.cache.needsLoad(widget.query)) return;
      // Failures are kept in the cache entry, where the screen reads them.
      widget.cache.load(widget.query).ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    _askIfNeeded();
    return widget.builder(context, loadedFrom(widget.cache.peek(widget.query)));
  }
}
