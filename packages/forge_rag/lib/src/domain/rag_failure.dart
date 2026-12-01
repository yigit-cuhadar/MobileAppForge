import 'package:forge_core/forge_core.dart';

/// The document has no text to index: a scan, or empty.
final class NoTextFailure extends Failure {
  const NoTextFailure([super.message = 'The document contains no text']);
}

/// The file could not be read or parsed.
final class ExtractionFailure extends Failure {
  const ExtractionFailure(super.message, {super.cause});
}
