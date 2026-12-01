import 'dart:async';

import 'package:background_downloader/background_downloader.dart';

import 'download_engine.dart';

/// [DownloadEngine] on background_downloader: URLSession on iOS, WorkManager
/// on Android.
class BackgroundDownloaderEngine implements DownloadEngine {
  static const _group = 'forge_model_store';

  final _downloader = FileDownloader();
  final _updates = StreamController<DownloadUpdate>.broadcast();

  @override
  Stream<DownloadUpdate> get updates => _updates.stream;

  @override
  Future<List<DownloadUpdate>> start() async {
    // Callbacks of a group keep this package off the app's own `updates`.
    _downloader.registerCallbacks(
      group: _group,
      taskStatusCallback: (u) => _updates.add(
        DownloadUpdate(
          taskId: u.task.taskId,
          metaData: u.task.metaData,
          status: _statusOf(u.status),
        ),
      ),
      taskProgressCallback: (u) {
        if (u.progress < 0 || u.progress > 1) return;
        _updates.add(
          DownloadUpdate(
            taskId: u.task.taskId,
            metaData: u.task.metaData,
            progress: u.progress,
          ),
        );
      },
    );
    await _downloader.trackTasksInGroup(_group);
    await _downloader.resumeFromBackground();
    final records = await _downloader.database.allRecords(group: _group);
    // A force-quit on iOS drops running tasks from the system queue; the
    // plugin's own rescheduling covers every group, so do it for this one.
    final live = {
      for (final t in await _downloader.allTasks(group: _group)) t.taskId,
    };
    for (final r in records) {
      final unfinished =
          r.status == TaskStatus.enqueued || r.status == TaskStatus.running;
      if (unfinished && !live.contains(r.taskId)) {
        await _downloader.enqueue(r.task);
      }
    }
    return [
      for (final r in records)
        DownloadUpdate(
          taskId: r.taskId,
          metaData: r.task.metaData,
          status: _statusOf(r.status),
          progress: r.progress >= 0 && r.progress <= 1 ? r.progress : null,
        ),
    ];
  }

  @override
  Future<bool> enqueue(DownloadJob job) => _downloader.enqueue(
    DownloadTask(
      taskId: job.taskId,
      url: job.url,
      directory: job.directory,
      filename: job.filename,
      baseDirectory: BaseDirectory.applicationSupport,
      group: _group,
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 3,
      metaData: job.metaData,
    ),
  );

  @override
  Future<bool> canPause(String taskId) async {
    final task = await _taskOf(taskId);
    if (task == null) return false;
    // Completes only once the task runs; a queued one must not block.
    return _downloader
        .taskCanResume(task)
        .timeout(const Duration(seconds: 5), onTimeout: () => false);
  }

  @override
  Future<bool> pause(String taskId) async {
    final task = await _taskOf(taskId);
    return task != null && await _downloader.pause(task);
  }

  @override
  Future<bool> resume(String taskId) async {
    final task = await _taskOf(taskId);
    return task != null && await _downloader.resume(task);
  }

  @override
  Future<void> cancel(String taskId) async {
    await _downloader.cancelTaskWithId(taskId);
    await forget(taskId);
  }

  @override
  Future<void> forget(String taskId) =>
      _downloader.database.deleteRecordWithId(taskId);

  Future<DownloadTask?> _taskOf(String taskId) async {
    final tasks = await _downloader.allTasks(group: _group);
    for (final t in tasks) {
      if (t.taskId == taskId && t is DownloadTask) return t;
    }
    return null;
  }

  static DownloadStatus _statusOf(TaskStatus s) => switch (s) {
    TaskStatus.enqueued => DownloadStatus.enqueued,
    TaskStatus.running || TaskStatus.waitingToRetry => DownloadStatus.running,
    TaskStatus.paused => DownloadStatus.paused,
    TaskStatus.complete => DownloadStatus.complete,
    TaskStatus.failed || TaskStatus.notFound => DownloadStatus.failed,
    TaskStatus.canceled => DownloadStatus.canceled,
  };
}
