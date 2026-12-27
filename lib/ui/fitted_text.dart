/// Text that adapts to the room it has.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Text as large as [style] says, or smaller when it does not fit whole.
class FittedText extends StatelessWidget {
  /// Creates the text.
  const FittedText(
    this.text, {
    super.key,
    required this.style,
    required this.smallest,
    required this.height,
    this.textKey,
    this.textAlign,
  });

  /// The text.
  final String text;

  /// How it looks, with the largest size it may have. The phone's text size
  /// is not applied to it.
  final TextStyle style;

  /// How the lines are aligned.
  final TextAlign? textAlign;

  /// The size below which the text is scrolled instead.
  final double smallest;

  /// The height it should fit in.
  final double height;

  /// The key of the [Text].
  final GlobalKey? textKey;

  double _size(BuildContext context, double width) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(textDirection: TextDirection.ltr);
    try {
      var size = style.fontSize!;
      while (true) {
        painter
          ..text = TextSpan(
            text: text,
            style: base.copyWith(fontSize: size),
          )
          ..layout(maxWidth: width);
        // No word is broken in two: the width of the longest one counts.
        final longest = painter.minIntrinsicWidth;
        if (longest <= width && painter.height <= height) return size;
        if (size <= smallest) {
          // Letters do not shrink quite evenly.
          return longest <= width ? size : size * width / longest * 0.97;
        }
        size = math.max(smallest, size * 0.92);
      }
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Text(
      text,
      key: textKey,
      textAlign: textAlign,
      style: style.copyWith(fontSize: _size(context, constraints.maxWidth)),
      textScaler: TextScaler.noScaling,
    ),
  );
}

/// The end of a [text] that goes on: as many of the last words as fit
/// [maxLines] lines.
class LastWords extends StatelessWidget {
  /// Creates the text.
  const LastWords(
    this.text, {
    super.key,
    required this.style,
    required this.maxLines,
    this.textAlign,
  });

  /// The words so far; empty while there are none yet.
  final String text;

  /// How they look. The phone's text size is not applied to it.
  final TextStyle style;

  /// How many lines they may take.
  final int maxLines;

  /// How the lines are aligned.
  final TextAlign? textAlign;

  String _end(BuildContext context, double width) {
    if (text.isEmpty) return '…';
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
    );
    final base = DefaultTextStyle.of(context).style.merge(style);
    bool fits(String shown) {
      painter
        ..text = TextSpan(text: shown, style: base)
        ..layout(maxWidth: width);
      return !painter.didExceedMaxLines;
    }

    final words = text.split(' ');
    String from(int word) =>
        word == 0 ? '$text …' : '… ${words.sublist(word).join(' ')} …';
    // The first word from which the rest fits.
    var low = 0;
    var high = words.length - 1;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (fits(from(middle))) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    painter.dispose();
    return from(low);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Text(
      _end(context, constraints.maxWidth),
      style: style,
      textAlign: textAlign,
      textScaler: TextScaler.noScaling,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
