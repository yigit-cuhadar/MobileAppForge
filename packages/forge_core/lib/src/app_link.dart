/// The longest link [isAppLink] accepts.
const maxAppLinkLength = 256;

final _appLink = RegExp(r'^/(?![/\\])[^\s\\\x00-\x1f\x7f]*$');

/// Whether [link] is a path inside the app, such as `/programs/p1?tab=2`:
/// it starts with one `/` (never `//` or `/\`, which browsers and URL
/// parsers read as another host), so it has no scheme or host, holds no
/// whitespace, control character or backslash, is at most
/// [maxAppLinkLength] long, and every `%` escape decodes (two hex digits,
/// together valid UTF-8). The same rule as forge_functions' `isAppLink`.
bool isAppLink(String link) {
  if (link.length > maxAppLinkLength || !_appLink.hasMatch(link)) {
    return false;
  }
  try {
    Uri.decodeFull(link);
    return true;
  } on ArgumentError {
    return false;
  } on FormatException {
    return false;
  }
}
