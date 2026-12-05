import 'package:equatable/equatable.dart';

/// One sound of a mix, as the app's manifest describes it. Files are asset
/// keys (OGG or FLAC: MP3 and AAC pad their ends and break a gapless loop).
sealed class SoundLayer extends Equatable {
  const SoundLayer(this.id);

  /// Unique within a mix.
  final String id;
}

/// A bed that never stops: [takes] are seamless loops of the same sound
/// (two or three of about 30 seconds), crossfaded at random so no cycle is
/// heard. One take simply loops.
final class LoopLayer extends SoundLayer {
  LoopLayer(super.id, {required this.takes}) {
    if (takes.isEmpty) throw ArgumentError.value(takes, 'takes', 'empty');
  }

  final List<String> takes;

  @override
  List<Object?> get props => [id, takes];
}

/// Occasional sounds: one of [shots] at a random gap between [minGap] and
/// [maxGap], at a random volume and pan, never the same one twice running.
final class ScatterLayer extends SoundLayer {
  ScatterLayer(
    super.id, {
    required this.shots,
    required this.minGap,
    required this.maxGap,
  }) {
    if (shots.isEmpty) throw ArgumentError.value(shots, 'shots', 'empty');
    if (minGap.isNegative || maxGap < minGap) {
      throw ArgumentError('Gap $minGap to $maxGap');
    }
  }

  final List<String> shots;
  final Duration minGap;
  final Duration maxGap;

  @override
  List<Object?> get props => [id, shots, minGap, maxGap];
}

/// A [layer] in a mix at [volume], 0 to 1.
final class MixLayer extends Equatable {
  MixLayer(this.layer, this.volume) {
    if (volume < 0 || volume > 1) {
      throw ArgumentError.value(volume, 'volume', 'not in 0..1');
    }
  }

  final SoundLayer layer;
  final double volume;

  String get id => layer.id;

  MixLayer withVolume(double volume) => MixLayer(layer, volume);

  @override
  List<Object?> get props => [layer, volume];
}
