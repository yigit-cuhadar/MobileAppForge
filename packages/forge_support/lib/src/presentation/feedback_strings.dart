/// User-facing text of the feedback form. Apps pass their own instance to
/// localize or reword.
class FeedbackStrings {
  const FeedbackStrings({
    this.title = 'Help & feedback',
    this.message = 'Message',
    this.messageHint = 'Tell us what happened or what you would like…',
    this.email = 'Email for our reply',
    this.note =
        'We add your app version, device and account ID so we can help '
        'faster.',
    this.send = 'Send',
    this.sent = 'Thanks! Your message is on its way.',
    this.failed = "Couldn't send your message. Try again.",
    this.offline = 'No internet connection',
    this.emptyMessage = 'Write a message first',
    this.badEmail = 'Enter a valid email, or leave it empty',
  });

  final String title;
  final String message;
  final String messageHint;
  final String email;

  /// The line under the fields on what is sent along.
  final String note;
  final String send;

  /// The snackbar after sending, as the form closes.
  final String sent;

  /// The snackbar for a failed send, unless [offline].
  final String failed;
  final String offline;
  final String emptyMessage;
  final String badEmail;
}
