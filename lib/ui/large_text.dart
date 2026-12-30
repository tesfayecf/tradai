/// What the screens do when the person chose large text on their phone.
library;

import 'package:material_ui/material_ui.dart';

/// Whether the text is so large that what usually stands side by side has to
/// be stacked: from about 130 %.
bool hasLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 21;

/// A title in one line, made smaller when it is too long for the bar rather
/// than cut off.
class BarTitle extends StatelessWidget {
  /// Creates the title.
  const BarTitle(this.text, {super.key});

  /// The title.
  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text, maxLines: 1),
  );
}
