import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';
import 'hero_stage.dart';
import 'page_body.dart';

/// One item of a [ProgressChecklist]: a small [caption] (what the user
/// answered) over a bold [title] (what follows from it).
typedef ChecklistItem = ({String caption, String title});

/// A whole page while something is prepared for the user, on a
/// [HeroStage] edge to edge (put it in a Scaffold with no SafeArea): the
/// [eyebrow] line with the percent counting 0 to 100 over [duration], the
/// [title], a thin bar filling with it, the [visual] the app draws for the
/// progress from 0 to 1 (decorative), then the [items], which tick one
/// after another at even times, the last as the bar fills. Then [onDone]
/// runs, once. With animations off everything shows ticked and [onDone]
/// runs after the first frame.
class ProgressChecklist extends StatefulWidget {
  const ProgressChecklist({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.visual,
    required this.items,
    required this.duration,
    required this.onDone,
  });

  /// "Building your plan · 72%", from the percent.
  final String Function(int percent) eyebrow;
  final String title;
  final Widget Function(BuildContext context, double progress) visual;
  final List<ChecklistItem> items;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<ProgressChecklist> createState() => _ProgressChecklistState();
}

class _ProgressChecklistState extends State<ProgressChecklist>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _started = false;
  bool _done = false;

  /// The visual's share of the page's height.
  static const double _visualShare = 0.32;
  static const double _bar = 4;

  /// Opacities of muted text and the bar's track on the stage.
  static const double _muted = 0.65;
  static const double _track = 0.15;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    } else {
      _progress
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        })
        ..forward();
    }
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final padding = MediaQuery.paddingOf(context);
    return HeroStage(
      child: PageBody(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              Gap.lg,
              padding.top + Gap.lg,
              Gap.lg,
              padding.bottom + Gap.lg,
            ),
            child: AnimatedBuilder(
              animation: _progress,
              builder: (context, _) {
                final value = _progress.value;
                final count = widget.items.length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.eyebrow((value * 100).round()),
                      style: text.labelSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.onFeatured.withValues(alpha: _muted),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.title,
                      style: style.heading.copyWith(color: colors.onFeatured),
                    ),
                    const SizedBox(height: Gap.md),
                    Container(
                      height: _bar,
                      alignment: AlignmentDirectional.centerStart,
                      decoration: BoxDecoration(
                        color: colors.onFeatured.withValues(alpha: _track),
                        borderRadius: BorderRadius.circular(_bar / 2),
                      ),
                      child: FractionallySizedBox(
                        widthFactor: value,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.onFeatured,
                            borderRadius: BorderRadius.circular(_bar / 2),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: constraints.maxHeight * _visualShare,
                      child: ExcludeSemantics(
                        child: widget.visual(context, value),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: Gap.md,
                      children: [
                        for (final (i, item) in widget.items.indexed)
                          _Item(item, done: value >= (i + 1) / count),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.item, {required this.done});

  final ChecklistItem item;
  final bool done;

  static const double _size = 22;

  /// A waiting item's opacity, and its ring's.
  static const double _waiting = 0.55;
  static const double _ring = 0.35;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Opacity(
        opacity: done ? 1 : _waiting,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Container(
              width: _size,
              height: _size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? colors.success : null,
                border: done
                    ? null
                    : Border.all(
                        color: colors.onFeatured.withValues(alpha: _ring),
                        width: 2,
                      ),
              ),
              child: done
                  ? ForgeIcon(
                      ForgeIcons.check,
                      size: 14,
                      color: colors.onAccent,
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.caption,
                    style: text.labelMedium!.copyWith(
                      fontWeight: FontWeight.w400,
                      color: colors.onFeatured.withValues(
                        alpha: _ProgressChecklistState._muted,
                      ),
                    ),
                  ),
                  Text(
                    item.title,
                    style: text.titleMedium!.copyWith(color: colors.onFeatured),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
