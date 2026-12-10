import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';

/// A page body while something is prepared for the user: a ring counting
/// 0 to 100% over [duration], the [title] under it and the [items], which
/// tick one after another at even times, the last as the ring fills. Then
/// [onDone] runs, once. With animations off everything shows ticked and
/// [onDone] runs after the first frame.
class ProgressChecklist extends StatefulWidget {
  const ProgressChecklist({
    super.key,
    required this.title,
    required this.items,
    required this.duration,
    required this.onDone,
  });

  final String title;
  final List<String> items;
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

  static const double _ring = 120;
  static const double _stroke = 8;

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
    final percent = NumberFormat.percentPattern();
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.lg),
        child: AnimatedBuilder(
          animation: _progress,
          builder: (context, _) {
            final value = _progress.value;
            final count = widget.items.length;
            return Column(
              mainAxisSize: MainAxisSize.min,
              spacing: Gap.lg,
              children: [
                SizedBox.square(
                  dimension: _ring,
                  child: CustomPaint(
                    painter: _RingPainter(
                      share: value,
                      track: colors.surfaceSunken,
                      fill: colors.accent,
                    ),
                    child: Center(
                      child: Text(
                        percent.format(value),
                        style: text.headlineSmall!.copyWith(
                          fontSize: 26,
                          height: 30 / 26,
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: style.heading,
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Gap.sm + Gap.xs,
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
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.label, {required this.done});

  final String label;
  final bool done;

  static const double _size = 22;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    return Row(
      spacing: Gap.sm + Gap.xs,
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
                : Border.all(color: colors.lineStrong, width: 2),
          ),
          child: done
              ? ForgeIcon(ForgeIcons.check, size: 14, color: colors.onAccent)
              : null,
        ),
        Expanded(
          child: Text(
            label,
            style: text.bodyLarge!.copyWith(
              color: done ? colors.ink : colors.inkMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.share,
    required this.track,
    required this.fill,
  });

  final double share;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(
      _ProgressChecklistState._stroke / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ProgressChecklistState._stroke;
    canvas.drawOval(rect, paint..color = track);
    if (share > 0) {
      canvas.drawArc(
        rect,
        -pi / 2,
        share * 2 * pi,
        false,
        paint
          ..color = fill
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.share != share || old.track != track || old.fill != fill;
}
