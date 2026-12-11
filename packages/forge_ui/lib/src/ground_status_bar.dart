import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme/forge_style.dart';

/// Status bar icons in the contrast of the page's ground wherever nothing
/// nearer sets them: a [HeroStage] or a [ForgeAppBar] under the status bar
/// wins while it is there, and a page without either (an onboarding
/// question, a paywall scrolled past its stage) falls back to this instead
/// of keeping the last style shown.
///
/// The app puts it around everything in `MaterialApp.builder`.
class GroundStatusBar extends StatelessWidget {
  const GroundStatusBar({super.key, required this.child});

  final Widget child;

  /// The style for icons on [ground], over a clear status bar.
  static SystemUiOverlayStyle styleOn(Color ground) =>
      (ThemeData.estimateBrightnessForColor(ground) == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent);

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: styleOn(ForgeStyle.of(context).colors.ground),
    child: child,
  );
}
