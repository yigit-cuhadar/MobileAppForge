/// What the Support inbox needs of the app: where its users' feedback is,
/// the reply callable, and how replies go out, as that callable's config
/// (forge_functions' `SupportReplyConfig`) has them.
class SupportInboxSetup {
  const SupportInboxSetup({
    required this.functionsRegion,
    required this.feedback,
    required this.replyFunction,
    required this.replyFrom,
    required this.replySubject,
    required this.subtitle,
  });

  /// Where the reply callable is deployed.
  final String functionsRegion;

  /// The id of the users' feedback collections, such as `feedback`.
  final String feedback;

  /// The callable that emails a reply, as the app's `functions/` exports
  /// forge_functions' `sendSupportReplyFunction`.
  final String replyFunction;

  /// The address every reply comes from (`from`).
  final String replyFrom;

  /// The subject of every reply (`subject`).
  final String replySubject;

  /// The page's subtitle: where the messages come from, such as "Messages
  /// from Help & feedback".
  final String subtitle;
}
