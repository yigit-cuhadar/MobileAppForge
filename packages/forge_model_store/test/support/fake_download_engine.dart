import 'dart:async';

import 'package:forge_model_store/src/data/download_engine.dart';

class FakeDownloadEngine implements DownloadEngine {
  final _updates = StreamController<DownloadUpdate>.broadcast(sync: true);
  final enqueued = <DownloadJob>[];
  final cancelled = <String>[];
  final forgotten = <String>[];
  final paused = <String>[];

  /// What [start] reports as left over by an earlier launch.
  List<DownloadUpdate> leftovers = [];
  bool canPause = true;
  bool canResume = true;
  bool canEnqueue = true;

  @override
  Stream<DownloadUpdate> get updates => _updates.stream;

  void emit(DownloadUpdate update) => _updates.add(update);

  DownloadJob job(String taskId) =>
      enqueued.lastWhere((j) => j.taskId == taskId);

  void status(String taskId, DownloadStatus status) => emit(
    DownloadUpdate(
      taskId: taskId,
      metaData: job(taskId).metaData,
      status: status,
    ),
  );

  void progress(String taskId, double progress) => emit(
    DownloadUpdate(
      taskId: taskId,
      metaData: job(taskId).metaData,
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
  Future<bool> pause(String taskId) async {
    if (canPause) paused.add(taskId);
    return canPause;
  }

  @override
  Future<bool> resume(String taskId) async => canResume;

  @override
  Future<void> cancel(String taskId) async => cancelled.add(taskId);

  @override
  Future<void> forget(String taskId) async => forgotten.add(taskId);
}
