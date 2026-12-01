import 'dart:async';

import '../domain/model_state.dart';

/// The current states, and a stream that starts with them and follows every
/// change.
class ModelStateBook {
  final _states = <String, ModelState>{};
  final _changes = StreamController<Map<String, ModelState>>.broadcast(
    sync: true,
  );

  ModelState of(String id) => _states[id] ?? const NotInstalled();

  /// [NotInstalled] drops the id.
  void set(String id, ModelState state) {
    if (state is NotInstalled) {
      _states.remove(id);
    } else {
      _states[id] = state;
    }
    _changes.add(Map.unmodifiable(_states));
  }

  Stream<Map<String, ModelState>> watch() {
    late StreamController<Map<String, ModelState>> out;
    StreamSubscription<Map<String, ModelState>>? sub;
    out = StreamController<Map<String, ModelState>>(
      sync: true,
      onListen: () {
        out.add(Map.unmodifiable(_states));
        sub = _changes.stream.listen(out.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }
}
