import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';
import 'forge_button.dart';
import 'surface_card.dart';

/// One page of an introduction: the [visual] in a [SurfaceCard] at the top,
/// a large [title] and the [body] in muted text, scrolling when the text is
/// large. On its own (a page between questions) its text starts at the
/// leading edge; in an [IntroCarousel] it is centred.
class IntroSlide extends StatelessWidget {
  const IntroSlide({
    super.key,
    required this.visual,
    required this.title,
    required this.body,
  });

  final Widget visual;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final centred =
        context.dependOnInheritedWidgetOfExactType<_InCarousel>() != null;
    final align = centred ? TextAlign.center : TextAlign.start;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.md,
        children: [
          SurfaceCard(
            child: Padding(
              padding: const EdgeInsets.all(Gap.sm),
              child: Center(child: visual),
            ),
          ),
          Text(title, textAlign: align, style: style.heading),
          Text(
            body,
            textAlign: align,
            style: Theme.of(context).textTheme.bodyLarge!
                .copyWith(color: style.colors.inkMuted),
          ),
        ],
      ),
    );
  }
}

/// A page body of [slides] the user swipes or steps through: [top] (a
/// StepProgress) above them, page dots under them when there are several,
/// and a large button at the bottom that reads [nextLabel] and moves to
/// the next slide, and on the last reads [doneLabel] and calls [onDone].
class IntroCarousel extends StatefulWidget {
  const IntroCarousel({
    super.key,
    required this.slides,
    required this.nextLabel,
    required this.doneLabel,
    required this.onDone,
    this.top,
  });

  final List<IntroSlide> slides;
  final String nextLabel;
  final String doneLabel;
  final VoidCallback onDone;
  final Widget? top;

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
      if (widget.top case final top?)
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, 0),
          child: top,
        ),
      Expanded(
        child: _InCarousel(
          child: PageView(
            controller: _pages,
            onPageChanged: (page) => setState(() => _page = page),
            children: widget.slides,
          ),
        ),
      ),
      if (widget.slides.length > 1)
        _PageDots(count: widget.slides.length, current: _page),
      Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: ForgeButton(
          label: _last ? widget.doneLabel : widget.nextLabel,
          onPressed: _next,
          size: ForgeButtonSize.large,
        ),
      ),
    ],
  );
}

class _InCarousel extends InheritedWidget {
  const _InCarousel({required super.child});

  @override
  bool updateShouldNotify(_InCarousel oldWidget) => false;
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
