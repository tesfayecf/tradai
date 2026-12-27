/// The scrolling list of a conversation: the newest entry is always shown
/// whole, and no line of text is ever cut in half.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// The part of the newest entry's text that is being read aloud.
@immutable
class ReadAloud {
  /// Creates the part from [start] to [end], heard for [length].
  const ReadAloud({
    required this.clip,
    required this.start,
    required this.end,
    required this.length,
  });

  /// Names what is being played: the same words played again are another clip.
  final Object clip;

  /// The first character, in the text of [ConversationList.textKey].
  final int start;

  /// After the last character.
  final int end;

  /// How long the voice needs for it.
  final Duration length;
}

/// The entries of a conversation, newest at the bottom.
///
/// At rest the newest entry stands whole at the bottom edge. One that is
/// taller than the list starts at its top instead ([keepTop]) and turns page
/// by page as the voice reads it ([reading]). Lines of text that do not fit
/// whole at an edge are not drawn at all. People can scroll back; the list
/// returns to the newest entry when another one arrives.
class ConversationList extends StatefulWidget {
  /// Creates the list. Entry 0 is the newest.
  const ConversationList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.newest,
    this.keepTop = true,
    this.textKey,
    this.reading,
    this.padding = EdgeInsets.zero,
  });

  /// Number of entries.
  final int itemCount;

  /// Builds the entries.
  final IndexedWidgetBuilder itemBuilder;

  /// Names the newest entry; a change returns the list to it.
  final Object? newest;

  /// Whether the newest entry shows its top when it does not fit; otherwise
  /// its end, as for the words someone is saying.
  final bool keepTop;

  /// The [Text] of the newest entry that is read aloud.
  final GlobalKey? textKey;

  /// What the voice reads now; null when it is silent.
  final ReadAloud? reading;

  /// Around the entries.
  final EdgeInsets padding;

  @override
  State<ConversationList> createState() => _ConversationListState();
}

class _ConversationListState extends State<ConversationList>
    with SingleTickerProviderStateMixin {
  final _Resting _resting = _Resting();
  late final _Controller _scroll = _Controller(_resting);
  late final AnimationController _page = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  )..addListener(_onPage);
  Tween<double> _pageTurn = Tween(begin: 0, end: 0);
  final List<Timer> _lineTimers = [];

  @override
  void initState() {
    super.initState();
    _configure();
    if (widget.reading != null) _read();
  }

  @override
  void didUpdateWidget(ConversationList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.newest != oldWidget.newest) {
      _stopReading();
      _page.stop();
      _resting
        ..following = true
        ..skipped = 0;
    }
    _configure();
    if (widget.reading?.clip != oldWidget.reading?.clip) {
      _stopReading();
      if (widget.reading != null) _read();
    }
  }

  @override
  void dispose() {
    _stopReading();
    _page.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _configure() => _resting
    ..keepTop = widget.keepTop
    ..below = widget.padding.bottom;

  void _stopReading() {
    for (final timer in _lineTimers) {
      timer.cancel();
    }
    _lineTimers.clear();
  }

  /// Follows the voice through the lines of [ConversationList.reading].
  void _read() {
    // The lines are known once the text is laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final reading = widget.reading;
      final entry = _resting.newest;
      final text = widget.textKey?.currentContext?.findRenderObject();
      if (!mounted ||
          reading == null ||
          entry == null ||
          text is! RenderParagraph) {
        return;
      }
      final toEntry = text.getTransformTo(entry);
      final lines = [
        for (final line in linesOf(text, reading.start, reading.end))
          MatrixUtils.transformRect(toEntry, line),
      ];
      if (lines.isEmpty) return;
      _stopReading();
      final (top, bottom) = _resting.window(_scroll.position);
      if (lines.first.top < top || lines.last.bottom > bottom) {
        // From its first line; the first sentence with the top of the entry.
        _turnTo(reading.start == 0 ? 0 : lines.first.top);
      }
      for (var i = 1; i < lines.length; i++) {
        _lineTimers.add(
          Timer(reading.length * (i / lines.length), () {
            final (_, bottom) = _resting.window(_scroll.position);
            // One line stays, for the eye to hold on to.
            if (lines[i].bottom > bottom + 1) _turnTo(lines[i - 1].top);
          }),
        );
      }
    });
  }

  /// Makes the list start [skipped] below the top of the newest entry.
  void _turnTo(double skipped) {
    _pageTurn = Tween(begin: _resting.skipped, end: skipped);
    if (MediaQuery.disableAnimationsOf(context)) {
      _page.value = 1;
      _onPage();
    } else {
      unawaited(_page.forward(from: 0));
    }
  }

  void _onPage() {
    _resting.skipped = _pageTurn.transform(
      Curves.easeInOut.transform(_page.value),
    );
    if (_scroll.hasClients) _scroll.position.rest();
  }

  /// People scroll: the list stays where they leave it.
  bool _onScroll(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _resting.following = false;
    } else if (notification is ScrollEndNotification &&
        _scroll.hasClients &&
        _scroll.position.atRest) {
      _resting.following = true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _WholeLines(
        scroll: _scroll,
        resting: _resting,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          // Reversed, the list is anchored to its bottom edge: the offset
          // of the newest entry never depends on the older ones.
          child: ListView.builder(
            controller: _scroll,
            reverse: true,
            // The mask looks at the entries when it paints.
            addRepaintBoundaries: false,
            padding: widget.padding,
            itemCount: widget.itemCount,
            itemBuilder: (context, index) {
              final child = widget.itemBuilder(context, index);
              return _Entry(
                key: child.key,
                resting: _resting,
                index: index,
                child: child,
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The boxes of the lines of [paragraph] that hold the characters from
/// [start] to [end], top to bottom.
List<Rect> linesOf(RenderParagraph paragraph, [int start = 0, int? end]) {
  final length = paragraph.text.toPlainText().length;
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: end ?? length),
    boxHeightStyle: ui.BoxHeightStyle.max,
  );
  final lines = <Rect>[];
  for (final box in boxes) {
    final rect = box.toRect();
    // Words of one line in several boxes (another font, for example).
    if (lines.isNotEmpty && rect.center.dy < lines.last.bottom) {
      lines.last = lines.last.expandToInclude(rect);
    } else {
      lines.add(rect);
    }
  }
  return lines;
}

/// Where the list rests, shared by its parts.
class _Resting {
  final Set<_RenderEntry> entries = {};

  /// Whether the list shows the newest entry, not a place people scrolled to.
  bool following = true;

  /// [ConversationList.keepTop].
  bool keepTop = true;

  /// The empty space under the newest entry.
  double below = 0;

  /// How much of the top of the newest entry the voice has left behind.
  double skipped = 0;

  /// Told when the list was laid out: its lines may have moved.
  VoidCallback? onLayout;

  _RenderEntry? get newest =>
      entries.where((entry) => entry.index == 0).firstOrNull;

  /// The scroll offset at rest in a list [viewport] high.
  double offset(double viewport) => keepTop
      ? math.max(0, (newest?.extent ?? 0) + below - viewport - skipped)
      : 0;

  /// The part of the newest entry that shows at rest, from its top.
  (double, double) window(ScrollPosition position) {
    final viewport = position.viewportDimension;
    final top = (newest?.extent ?? 0) + below - viewport - offset(viewport);
    return (top, top + viewport);
  }
}

class _Controller extends ScrollController {
  _Controller(this.resting);

  final _Resting resting;

  @override
  _Position get position => super.position as _Position;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _Position(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    resting: resting,
  );
}

class _Position extends ScrollPositionWithSingleContext {
  _Position({
    required super.physics,
    required super.context,
    required this.resting,
    super.oldPosition,
  }) : super(keepScrollOffset: false);

  final _Resting resting;

  double get _target =>
      resting.offset(viewportDimension).clamp(minScrollExtent, maxScrollExtent);

  /// Whether the list stands where it rests.
  bool get atRest => (pixels - _target).abs() < 1;

  /// Returns to where the list rests, unless people scrolled away.
  void rest() {
    if (resting.following && haveDimensions) jumpTo(_target);
  }

  /// While the newest entry grows it stays in place, in the same frame.
  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (!super.applyContentDimensions(minScrollExtent, maxScrollExtent)) {
      return false;
    }
    resting.onLayout?.call();
    if (!resting.following || atRest) return true;
    correctPixels(_target);
    return false;
  }
}

/// One entry of the list, which knows its height while the list is laid out.
class _Entry extends SingleChildRenderObjectWidget {
  const _Entry({
    super.key,
    required this.resting,
    required this.index,
    required super.child,
  });

  final _Resting resting;
  final int index;

  @override
  _RenderEntry createRenderObject(BuildContext context) =>
      _RenderEntry(resting, index);

  @override
  void updateRenderObject(BuildContext context, _RenderEntry renderObject) =>
      renderObject.index = index;
}

class _RenderEntry extends RenderProxyBox {
  _RenderEntry(this.resting, this.index);

  final _Resting resting;
  int index;
  double extent = 0;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    resting.entries.add(this);
  }

  @override
  void detach() {
    resting.entries.remove(this);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    extent = size.height;
  }
}

/// Hides the lines of text that an edge would cut in half.
class _WholeLines extends SingleChildRenderObjectWidget {
  const _WholeLines({
    required this.scroll,
    required this.resting,
    required super.child,
  });

  final ScrollController scroll;
  final _Resting resting;

  @override
  RenderWholeLines createRenderObject(BuildContext context) =>
      RenderWholeLines._(scroll, resting);
}

/// Draws the part of its child between the first and the last whole line of
/// text; the lines cut by the top or the bottom edge fade away entirely.
class RenderWholeLines extends RenderProxyBox {
  RenderWholeLines._(this._scroll, this._resting);

  final Listenable _scroll;
  final _Resting _resting;

  /// How far the background of an entry takes to fade next to a hidden line.
  /// Less than the empty space above the letters of a line.
  static const double _fadeIn = 4;

  /// The same after the last whole line. An icon fills all of its line.
  static const double _fadeOut = 2;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    // The list paints by itself, so this box is told when it moved.
    _scroll.addListener(markNeedsPaint);
    _resting.onLayout = markNeedsPaint;
  }

  @override
  void detach() {
    _scroll.removeListener(markNeedsPaint);
    _resting.onLayout = null;
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  /// The top and the bottom of what was drawn last: the edges of the box, or
  /// the first and the last whole line when an edge cuts one.
  @visibleForTesting
  (double, double) get band => _band;
  (double, double) _band = (0, 0);

  (double, double) _findBand() {
    final height = size.height;
    // The lines of each entry that is on the screen.
    final entries = <(Rect, List<Rect>)>[];
    for (final entry in _resting.entries) {
      final box = _toThis(entry, Offset.zero & entry.size);
      if (box.bottom <= 0 || box.top >= height) continue;
      final lines = <Rect>[];
      void collect(RenderObject object) {
        if (object is RenderParagraph) {
          for (final line in linesOf(object)) {
            lines.add(_toThis(object, line));
          }
        } else {
          object.visitChildren(collect);
        }
      }

      collect(entry);
      entries.add((box, lines));
    }
    // A hair's breadth is rounding, not a cut line.
    const hair = 0.5;
    var top = 0.0;
    var bottom = height;
    // Moving an edge past one line can cut another beside it.
    for (var moved = true; moved;) {
      moved = false;
      for (final (box, lines) in entries) {
        for (final line in lines) {
          if (line.top < top - hair && line.bottom > top + hair) {
            top = line.bottom;
            moved = true;
          }
          if (line.top < bottom - hair && line.bottom > bottom + hair) {
            bottom = line.top;
            moved = true;
          }
        }
        // The empty end of an entry whose last line is hidden says nothing.
        if (box.top < top - hair &&
            box.bottom > top + hair &&
            lines.every((line) => line.top < top - hair)) {
          top = box.bottom;
          moved = true;
        }
      }
    }
    return (top, math.max(top, bottom));
  }

  Rect _toThis(RenderObject object, Rect rect) =>
      MatrixUtils.transformRect(object.getTransformTo(this), rect);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    final (top, bottom) = _band = _findBand();
    if (top == 0 && bottom == size.height) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    const clear = Color(0x00000000);
    const solid = Color(0xFF000000);
    final height = size.height;
    // Both fades lie above the letters of a line: at the top of the first
    // one that shows and of the first one that does not.
    final from = math.min(top + (top > 0 ? _fadeIn : 0), bottom);
    final to = math.min(bottom + _fadeOut, height);
    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    layer = mask
      ..blendMode = BlendMode.dstIn
      ..maskRect = offset & size
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, height),
        [
          if (top > 0) ...[clear, clear],
          solid,
          solid,
          if (bottom < height) ...[clear, clear],
        ],
        [
          if (top > 0) ...[0, top / height],
          from / height,
          bottom / height,
          if (bottom < height) ...[to / height, 1],
        ],
      );
    context.pushLayer(mask, super.paint, offset);
  }
}
