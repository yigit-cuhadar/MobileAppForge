import 'dart:async';

import 'package:forge_model_store/src/data/download_engine.dart';

class FakeDownloadEngine implements DownloadEngine {
  final _updates = StreamController<DownloadUpdate>.broadcast(sync: true);
  final enqueued = <DownloadJob>[];

  /// Task ids without the attempt's stamp: `m:model`.
  final cancelled = <String>[];
  final forgotten = <String>[];
  final paused = <String>[];

  /// What [start] reports as left over by an earlier launch.
  List<DownloadUpdate> leftovers = [];
  bool pausable = true;
  bool canResume = true;
  bool canEnqueue = true;

  @override
  Stream<DownloadUpdate> get updates => _updates.stream;

  void emit(DownloadUpdate update) => _updates.add(update);

  static String kindOf(String taskId) =>
      taskId.substring(0, taskId.lastIndexOf(':'));

  /// The latest job of `m:model`.
  DownloadJob job(String kind) =>
      enqueued.lastWhere((j) => kindOf(j.taskId) == kind);

  void status(String kind, DownloadStatus status) => emit(
    DownloadUpdate(
      taskId: job(kind).taskId,
      metaData: job(kind).metaData,
      status: status,
    ),
  );

  void progress(String kind, double progress) => emit(
    DownloadUpdate(
      taskId: job(kind).taskId,
      metaData: job(kind).metaData,
      progress: progress,
    ),
  );

  @override
  Future<List<DownloadUpdate>> start() async => leftovers;

  @override
  Future<bool> enqueue(DownloadJob job) async {
    if (canEnqueue) enqueued.add(job);
    return canEnqueue;
  }

  @override
  Future<bool> canPause(String taskId) async => pausable;

  @override
  Future<bool> pause(String taskId) async {
    if (pausable) paused.add(kindOf(taskId));
    return pausable;
  }

  @override
  Future<bool> resume(String taskId) async => canResume;

  @override
  Future<void> cancel(String taskId) async => cancelled.add(kindOf(taskId));

  @override
  Future<void> forget(String taskId) async => forgotten.add(kindOf(taskId));
}
