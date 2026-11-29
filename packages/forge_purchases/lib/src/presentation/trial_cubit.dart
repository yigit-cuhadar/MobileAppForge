import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/purchases_models.dart';
import '../domain/purchases_usecases.dart';

/// The free trial to name before the paywall opens, e.g. on a card; null
/// while it is not known, when the store cannot be reached and when there
/// is none. Call [load] after creating it.
class TrialCubit extends Cubit<OfferPeriod?> {
  TrialCubit(this._getTrial) : super(null);

  final GetTrial _getTrial;

  Future<void> load() async {
    final trial = (await _getTrial()).valueOrNull;
    if (trial != null && !isClosed) emit(trial);
  }
}
