import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

/// The direction a number and its unit are laid out in, whatever the
/// ambient one: that of the first letter in [unit] (or in the whole figure
/// text), left to right when it has none, as HTML's `dir="auto"`. A Latin
/// or symbol unit stays right of its number in a right-to-left page, and an
/// Arabic or Hebrew unit stays left of it, where each is read after it.
TextDirection unitDirection(String unit) =>
    Bidi.startsWithRtl(unit) ? TextDirection.rtl : TextDirection.ltr;
