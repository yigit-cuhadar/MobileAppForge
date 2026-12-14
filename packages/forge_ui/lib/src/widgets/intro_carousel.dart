import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';
import 'forge_button.dart';
import 'hero_stage.dart';
import 'page_body.dart';
import 'numbered_steps.dart';

/// One staged page of an introduction, a tour page or a page between
/// questions ([OnboardingQuestion.staged]): a [HeroStage] edge to edge at
/// the top, under the status bar, about 55% of the screen's height, with
/// the [visual] on it; under the stage the [answer] the page replies to
/// as a success-soft chip with a check ("You said: …"), the [title], then
/// the [body] or the numbered [steps]. The page scrolls when the text is
/// large. The visual is decorative unless the app gives a [visualLabel].
class IntroSlide extends StatelessWidget {
  const IntroSlide({
    super.key,
    required this.visual,
    required this.title,
    this.body,
    this.steps,
    this.answer,
    this.visualLabel,
  }) : assert(
         (body == null) != (steps == null),
         'Give the slide a body or steps, not both.',
       );

  /// Placed on the stage under its header; it fills the stage's room,
  /// inset by Gap.md.
  final Widget visual;
  final String title;
  final String? body;
  final List<NumberedStep>? steps;
  final String? answer;

  /// What screen readers hear for the visual; without it they skip it.
  final String? visualLabel;

  @override
  Widget build(BuildContext context) => StagedPage(slide: this);
}

/// An [IntroSlide] laid out with an optional [header] on its stage, above
/// the visual (an [OnboardingQuestion.staged]'s back, progress and
/// counter).
class StagedPage extends StatelessWidget {
  const StagedPage({super.key, required this.slide, this.header});

  final IntroSlide slide;
  final Widget? header;

  /// The stage's share of the screen's height.
  static const double _stageShare = 0.55;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final text = Theme.of(context).textTheme;
    final label = slide.visualLabel;
    final visual = ExcludeSemantics(child: slide.visual);
    final body = slide.body;
    final answer = slide.answer;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).height * _stageShare,
            child: HeroStage(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: MediaQuery.paddingOf(context).top),
                  ?header,
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.md),
                      child: label == null
                          ? visual
                          : Semantics(image: true, label: label, child: visual),
                    ),
                  ),
                ],
              ),
            ),
          ),
          PageBody(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.md + Gap.xs,
                Gap.lg,
                Gap.md + Gap.xs,
                Gap.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Gap.sm + 2,
                children: [
                  if (answer != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _AnswerChip(answer),
                    ),
                  Text(slide.title, style: style.heading),
                  if (body != null)
                    Text(
                      body,
                      style: text.bodyLarge!.copyWith(
                        color: style.colors.inkMuted,
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: NumberedSteps(slide.steps!),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The answer a page replies to: a success-soft pill with a check.
class _AnswerChip extends StatelessWidget {
  const _AnswerChip(this.label);

  final String label;

  static const double _height = 28;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    // As ForgeTag's record: the role mixed toward ink as text, for 4.5:1.
    final ink = Color.lerp(colors.ink, colors.success, 0.7)!;
    return Container(
      constraints: const BoxConstraints(minHeight: _height),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: Gap.xs),
      decoration: BoxDecoration(
        color: Color.lerp(colors.surface, colors.success, 0.16),
        borderRadius: BorderRadius.circular(_height / 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ForgeIcon(ForgeIcons.check, size: 14, color: ink),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium!
                  .copyWith(fontWeight: FontWeight.w600, color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The tour: [slides] the user swipes or steps through, each staged edge
/// to edge (put it in a Scaffold with no top SafeArea), page dots under
/// them when there are several, and a large button at the bottom that
/// reads [nextLabel] and moves to the next slide, and on the last reads
/// [doneLabel] and calls [onDone].
class IntroCarousel extends StatefulWidget {
  const IntroCarousel({
    super.key,
    required this.slides,
    required this.nextLabel,
    required this.doneLabel,
    required this.onDone,
  });

  final List<IntroSlide> slides;
  final String nextLabel;
  final String doneLabel;
  final VoidCallback onDone;

  @override
  State<IntroCarousel> createState() => _IntroCarouselState();
}

class _IntroCarouselState extends State<IntroCarousel> {
  final _pages = PageController();
  int _page = 0;

  bool get _last => _page >= widget.slides.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_last) {
      widget.onDone();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: PageView(
          controller: _pages,
          onPageChanged: (page) => setState(() => _page = page),
          children: widget.slides,
        ),
      ),
      if (widget.slides.length > 1)
        _PageDots(count: widget.slides.length, current: _page),
      PageBody(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: ForgeButton(
              label: _last ? widget.doneLabel : widget.nextLabel,
              onPressed: _next,
              size: ForgeButtonSize.large,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Where the carousel is: a dot per slide, the current one a wider accent
/// bar.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.current});

  final int count;
  final int current;

  static const double _dot = 7;
  static const double _currentWidth = 18;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: Gap.xs + 2,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                width: i == current ? _currentWidth : _dot,
                height: _dot,
                decoration: BoxDecoration(
                  color: i == current ? colors.accent : colors.line,
                  borderRadius: BorderRadius.circular(_dot / 2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
