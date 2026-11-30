import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';

import '../announcements_setup.dart';

class ItemSearchState extends Equatable {
  const ItemSearchState({
    this.query = '',
    this.items,
    this.loading = true,
    this.failure,
  });

  final String query;

  /// The last answer's items; null until the first.
  final List<AnnouncementItem>? items;

  /// An answer for [query] is awaited.
  final bool loading;

  /// Why the last search failed; [items] keep the answer before it.
  final Failure? failure;

  @override
  List<Object?> get props => [query, items, loading, failure];
}

/// Searches a destination's items with the app's [AnnouncementItemSearch]:
/// at once for the empty query, then [delay] after typing stops. Only the
/// latest query's answer is shown.
class ItemSearchCubit extends Cubit<ItemSearchState> {
  ItemSearchCubit(
    this._search, {
    this._delay = const Duration(milliseconds: 250),
  }) : super(const ItemSearchState()) {
    unawaited(_run(''));
  }

  final AnnouncementItemSearch _search;
  final Duration _delay;
  Timer? _timer;

  void setQuery(String query) {
    if (query == state.query) return;
    _timer?.cancel();
    emit(ItemSearchState(query: query, items: state.items));
    _timer = Timer(_delay, () => unawaited(_run(query)));
  }

  Future<void> _run(String query) async {
    final result = await _search(query.trim());
    if (isClosed || query != state.query) return;
    emit(switch (result) {
      Ok(value: final items) => ItemSearchState(
        query: query,
        items: items,
        loading: false,
      ),
      Err(:final failure) => ItemSearchState(
        query: query,
        items: state.items,
        loading: false,
        failure: failure,
      ),
    });
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
