import 'package:flutter/widgets.dart';

/// Closes the keyboard the way users expect on a phone: a drag of any
/// scroll view below closes it, and so does a tap outside the focused text
/// field. A tap on another text field moves the focus there and keeps the
/// keyboard up; the tap itself still reaches what it lands on.
///
/// The app puts it around everything in `MaterialApp.builder`, so dialogs
/// and sheets are covered too. A scroll view or text field that sets its own
/// `keyboardDismissBehavior` or `onTapOutside` keeps it.
class KeyboardDismissal extends StatelessWidget {
  const KeyboardDismissal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    ),
    // Text fields ask for this on a tap outside; Flutter's own answer
    // ignores touches on iOS and Android. Every text field shares one tap
    // region, so a tap on another field is not outside.
    child: Actions(
      actions: {
        EditableTextTapOutsideIntent:
            CallbackAction<EditableTextTapOutsideIntent>(
              onInvoke: (intent) {
                intent.focusNode.unfocus();
                return null;
              },
            ),
      },
      child: child,
    ),
  );
}
