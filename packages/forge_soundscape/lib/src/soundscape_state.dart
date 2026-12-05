import 'package:equatable/equatable.dart';

import 'sound_layer.dart';

enum SoundscapeStatus {
  stopped,
  playing,

  /// Fading to silence, by the timer or a stop; stopped next.
  fadingOut,
}

final class SoundscapeState extends Equatable {
  const SoundscapeState({
    this.status = SoundscapeStatus.stopped,
    this.mix = const [],
    this.timer,
    this.endsAt,
  });

  final SoundscapeStatus status;

  /// The layers playing, or last played, with their volumes.
  final List<MixLayer> mix;

  /// The sleep timer's length; null plays until stopped.
  final Duration? timer;

  /// When the timer stops playback, its fade done; set while playing.
  final DateTime? endsAt;

  bool get isPlaying => status != SoundscapeStatus.stopped;

  @override
  List<Object?> get props => [status, mix, timer, endsAt];
}
