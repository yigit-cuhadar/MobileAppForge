import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';
import '../theme/forge_theme.dart';
import 'choice_grid.dart';
import 'forge_button.dart';
import 'forge_icon_button.dart';
import 'forge_tag.dart';
import 'intro_carousel.dart';
import 'step_progress.dart';
import 'page_body.dart';

/// A page of a one-question-per-page flow (onboarding, a guided setup):
/// Back ([backLabel] to screen readers), a progress bar of [count] parts up
/// to [step] and the [counterLabel] ("step / count") on top, the
/// question as [body] (an [OnboardingQuestionBody]) and its action
/// ([actionLabel], Continue) full width at the bottom, with a spinner
/// while [loading].
class OnboardingQuestion extends StatelessWidget {
  const OnboardingQuestion({
    super.key,
    required this.step,
    required this.count,
    required this.onBack,
    required this.backLabel,
    required this.counterLabel,
    required Widget this.body,
    required this.actionLabel,
    required this.onAction,
    this.loading = false,
  }) : slide = null;

  /// A page between questions: the [slide] edge to edge, the top part
  /// (Back, progress, counter) drawn on its stage in light colours.
  const OnboardingQuestion.staged({
    super.key,
    required this.step,
    required this.count,
    required this.onBack,
    required this.backLabel,
    required this.counterLabel,
    required IntroSlide this.slide,
    required this.actionLabel,
    required this.onAction,
    this.loading = false,
  }) : body = null;

  /// The question on screen, from 0.
  final int step;
  final int count;

  /// Null leaves Back to the route, which pops.
  final VoidCallback? onBack;
  final String backLabel;

  /// The counter after the progress bar, as "3 / 9".
  final String counterLabel;
  final Widget? body;
  final IntroSlide? slide;
  final String actionLabel;

  /// Null while the question waits for an answer.
  final VoidCallback? onAction;
  final bool loading;

  Widget _top(BuildContext context, {required bool staged}) {
    final colors = ForgeStyle.of(context).colors;
    return SizedBox(
      height: ForgeTheme.tapMin,
      child: Row(
        spacing: Gap.sm,
        children: [
          Transform.translate(
            offset: Offset(
              Directionality.of(context) == TextDirection.rtl ? 10 : -10,
              0,
            ),
            child: ForgeIconButton(
              icon: ForgeIcons.chevronLeft,
              label: backLabel,
              onPressed: onBack ?? () => Navigator.maybePop(context),
              variant: staged
                  ? ForgeIconButtonVariant.onFeatured
                  : ForgeIconButtonVariant.ink,
            ),
          ),
          Expanded(
            child: StepProgress(
              count: count,
              current: step + 1,
              onFeatured: staged,
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: Gap.xs),
            child: Text(
              counterLabel,
              style: ForgeStyle.of(context).data.copyWith(
                fontSize: 13,
                color: staged
                    ? colors.onFeatured.withValues(alpha: _stageMuted)
                    : colors.inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The counter's opacity on the stage, as muted text there.
  static const double _stageMuted = 0.7;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: switch (slide) {
      final slide? => StagedPage(
        slide: slide,
        header: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _top(context, staged: true),
        ),
      ),
      null => PageBody(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, Gap.sm, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _top(context, staged: false),
                Expanded(child: body!),
              ],
            ),
          ),
        ),
      ),
    },
    // In the bar, so a snackbar shows above it rather than over it.
    bottomNavigationBar: PageBody(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
          child: ForgeButton(
            label: actionLabel,
            onPressed: onAction,
            loading: loading,
            size: ForgeButtonSize.large,
          ),
        ),
      ),
    ),
  );
}

/// A question: its [title] under an optional [eyebrow] (the flow's name)
/// and the line under it ([info]) at the top. With [scrolls] the [answer]
/// follows right under them and the page scrolls when it is taller;
/// without, the answer must fit and sits at the bottom, near the thumb (a
/// ruler or a wheel, whose drags a scrolling page would take).
class OnboardingQuestionBody extends StatelessWidget {
  const OnboardingQuestionBody({
    super.key,
    required this.title,
    required this.answer,
    this.eyebrow,
    this.info,
    this.scrolls = true,
  }) : _fills = false;

  /// The [answer] takes all the height under the header: a body model.
  const OnboardingQuestionBody.filled({
    super.key,
    required this.title,
    required this.answer,
    this.eyebrow,
    this.info,
  }) : scrolls = false,
       _fills = true;

  final String title;
  final Widget answer;
  final String? eyebrow;
  final String? info;
  final bool scrolls;
  final bool _fills;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final info = this.info;
    final eyebrow = this.eyebrow;
    final muted = ForgeStyle.of(context).colors.inkMuted;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.sm, Gap.xs, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (eyebrow != null) Text(eyebrow, style: text.titleSmall),
          Text(title, style: ForgeStyle.of(context).heading),
          if (info != null)
            Text(info, style: text.bodyMedium!.copyWith(color: muted)),
        ],
      ),
    );
    if (_fills) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 12),
          Expanded(child: answer),
        ],
      );
    }
    if (!scrolls) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const SizedBox(height: 12), const Spacer(), answer],
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Padding(
            padding: const EdgeInsets.only(top: Gap.md),
            child: answer,
          ),
        ],
      ),
    );
  }
}

/// One answer of [values] as Forge's outlined choice rows: each its
/// [title] and, when it has them, an [icon] tile at the start, a soft [tag]
/// after the title and the line under it ([subtitle]). A value not
/// [enabled] is faded and takes no tap. Null may be one of them, e.g.
/// "none".
class OnboardingChoices<T> extends StatelessWidget {
  const OnboardingChoices({
    super.key,
    required this.values,
    required this.selected,
    required this.title,
    required this.onChanged,
    this.subtitle,
    this.tag,
    this.icon,
    this.enabled,
  });

  final List<T> values;
  final T? selected;
  final String Function(T value) title;
  final String? Function(T value)? subtitle;
  final String? Function(T value)? tag;
  final ForgeIconData? Function(T value)? icon;
  final bool Function(T value)? enabled;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final index = values.indexWhere((value) => value == selected);
    return ChoiceGrid.list(
      form: ChoiceListForm.outlined,
      options: [
        for (final value in values)
          ChoiceOption(
            label: title(value),
            hint: subtitle?.call(value),
            icon: icon?.call(value),
            tag: switch (tag?.call(value)) {
              final tag? => ForgeTag(tag, kind: ForgeTagKind.record),
              null => null,
            },
            enabled: enabled?.call(value) ?? true,
          ),
      ],
      selected: index < 0 ? null : index,
      onSelected: (i) => onChanged(values[i]),
    );
  }
}
