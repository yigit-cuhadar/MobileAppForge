import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';
import 'hero_stage.dart';
import 'progress.dart';

/// Where a step-by-step flow stands: a thin bar of [count] parts, the done
/// ones and the [current] one (from 1) in accent, and an optional
/// [caption] under it. [onFeatured], on a [HeroStage], it is drawn in the
/// on-featured colour on a faint track.
class StepProgress extends StatelessWidget {
  const StepProgress({
    super.key,
    required this.count,
    required this.current,
    this.caption,
    this.onFeatured = false,
  });

  final int count;
  final int current;
  final String? caption;
  final bool onFeatured;

  static const double _thin = 4;

  /// The faint track's opacity on the stage.
  static const double _stageTrack = 0.18;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    return Semantics(
      container: true,
      value: '$current/$count',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          Row(
            spacing: Gap.xs,
            children: [
              for (var i = 1; i <= count; i++)
                Expanded(
                  child: onFeatured
                      ? Container(
                          height: _thin,
                          decoration: BoxDecoration(
                            color: i <= current
                                ? colors.onFeatured
                                : colors.onFeatured.withValues(
                                    alpha: _stageTrack,
                                  ),
                            borderRadius: BorderRadius.circular(_thin / 2),
                          ),
                        )
                      : Progress.track(value: i <= current ? 1 : 0, thin: true),
                ),
            ],
          ),
          if (caption != null)
            Text(
              caption!,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                fontWeight: FontWeight.w400,
                color: colors.inkMuted,
              ),
            ),
        ],
      ),
    );
  }
}
