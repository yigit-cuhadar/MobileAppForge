enum DownloadStatus { enqueued, running, paused, complete, failed, canceled }

/// One file to fetch into the app support directory.
class DownloadJob {
  const DownloadJob({
    required this.taskId,
    required this.url,
    required this.directory,
    required this.filename,
    required this.metaData,
  });

  final String taskId;
  final String url;

  /// Relative to the app support directory.
  final String directory;
  final String filename;

  /// Kept with the task so a download can be picked up after a restart.
  final String metaData;
}

/// A change of one task: [status] and/or [progress] (0 to 1) is set.
class DownloadUpdate {
  const DownloadUpdate({
    required this.taskId,
    required this.metaData,
    this.status,
    this.progress,
  });

  final String taskId;
  final String metaData;
  final DownloadStatus? status;
  final double? progress;
}

/// The downloader behind the store, a seam so that tests need no plugin.
abstract interface class DownloadEngine {
  Stream<DownloadUpdate> get updates;

  /// Starts tracking tasks and returns those an earlier launch left
  /// unfinished. Updates that arrived while the app was away follow on
  /// [updates]; listen before calling.
  Future<List<DownloadUpdate>> start();

  /// False when the task could not be queued.
  Future<bool> enqueue(DownloadJob job);

  /// False when the task cannot be paused.
  Future<bool> pause(String taskId);

  /// False when there is nothing to resume.
  Future<bool> resume(String taskId);

  /// Stops the task and forgets it.
  Future<void> cancel(String taskId);

  /// Drops the record of a finished task.
  Future<void> forget(String taskId);
}
