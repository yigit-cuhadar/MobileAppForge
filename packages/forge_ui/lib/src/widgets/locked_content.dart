import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';
import 'forge_button.dart';

/// Real [child] content behind a lock: while [locked] it is drawn blurred
/// and faded, cannot be tapped or read by a screen reader, and a compact
/// [title], an optional muted [detail] and a small [actionLabel] button sit
/// centred over it. A tap anywhere on it, like the button, calls [onAction].
/// A child shorter than the overlay grows to the overlay's height. Unlocked,
/// it is [child] alone.
class LockedContent extends StatelessWidget {
  const LockedContent({
    super.key,
    required this.child,
    required this.locked,
    required this.title,
    this.detail,
    required this.actionLabel,
    required this.onAction,
  });

  final Widget child;
  final bool locked;
  final String title;
  final String? detail;
  final String actionLabel;
  final VoidCallback onAction;

  static const double _sigma = 5.5;
  static const double _fade = 0.7;

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    final text = Theme.of(context).textTheme;
    final detail = this.detail;
    return Semantics(
      container: true,
      button: true,
      label: detail == null ? title : '$title. $detail',
      onTap: onAction,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onAction,
        child: Stack(
          alignment: Alignment.center,
          children: [
            IgnorePointer(
              child: Opacity(
                opacity: _fade,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma),
                  child: child,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Gap.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: Gap.sm,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: text.titleSmall!.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: text.bodySmall!.copyWith(
                        color: ForgeStyle.of(context).colors.inkMuted,
                      ),
                    ),
                  ForgeButton(
                    label: actionLabel,
                    onPressed: onAction,
                    size: ForgeButtonSize.small,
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
