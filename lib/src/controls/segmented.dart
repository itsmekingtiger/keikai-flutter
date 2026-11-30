import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/colors.dart';
import '../foundation/theme.dart';
import '../foundation/tokens.dart';
import '../layout/box.dart';
import '../layout/flex.dart';
import '../painting/decoration.dart';
import '../painting/shapes.dart';
import '../widgets/pressable.dart';
import '../widgets/text.dart';
import 'control_style.dart';

/// The gap between a segment and the focus ring around it.
const double _ringOffset = 2;

/// One segment of a [KkSegmented].
@immutable
class KkSegment<T> {
  const KkSegment({required this.value, this.label, this.cjk, this.enabled = true, this.semanticLabel})
    : assert(label != null || cjk != null, 'A segment needs a label or a cjk word.');

  final T value;

  /// Latin text; it is upper-cased.
  final String? label;

  /// A 漢字 or Hangul word shown before [label].
  final String? cjk;
  final bool enabled;

  /// Replaces the visible text for screen readers.
  final String? semanticLabel;
}

/// A row of joined segments: pick one (the default) or several
/// ([KkSegmented.multi]).
///
/// Every segment carries a lamp, a small square that fills when the segment
/// is on. The lamp's place is always reserved, so selecting never moves the
/// text. Arrow keys move between segments; in single mode the selection
/// follows the focus, as in a radio group. Home and End go to the first and
/// the last segment. Pressed with Alt, Ctrl or Meta held, these keys are left
/// to the shortcuts of the app.
///
/// The control is as wide as its segments. Where it is offered less than
/// that, the widest segments give way first, so that every segment stays in
/// the frame and can be pressed. A segment that gives way keeps its lamp and
/// its padding, and its label is cut at the end by as much as is missing. To
/// keep the labels whole, put the control in a horizontal `KkScroll`.
class KkSegmented<T> extends StatefulWidget {
  /// Exactly one segment is on.
  const KkSegmented({
    super.key,
    required this.segments,
    required this.value,
    this.onChanged,
    this.lamp = true,
    this.enabled = true,
    this.expand = false,
  }) : multi = false,
       values = null,
       onValuesChanged = null;

  /// Any number of segments are on; each press toggles one.
  const KkSegmented.multi({
    super.key,
    required this.segments,
    required Set<T> this.values,
    this.onValuesChanged,
    this.lamp = true,
    this.enabled = true,
    this.expand = false,
  }) : multi = true,
       value = null,
       onChanged = null;

  final List<KkSegment<T>> segments;

  /// The selected value in single mode: the segment whose value equals it
  /// is on. Null selects nothing, unless a segment's own value is null.
  final T? value;

  /// Called with the newly selected value. Null disables the control.
  final ValueChanged<T>? onChanged;

  /// The selected values in multi mode.
  final Set<T>? values;

  /// Called with the new set after a segment is toggled. Null disables the control.
  final ValueChanged<Set<T>>? onValuesChanged;
  final bool multi;

  /// Show the lamp in every segment.
  final bool lamp;
  final bool enabled;

  /// Share the available width equally between the segments.
  final bool expand;

  @override
  State<KkSegmented<T>> createState() => _KkSegmentedState<T>();
}

class _KkSegmentedState<T> extends State<KkSegmented<T>> {
  final List<FocusNode> _nodes = <FocusNode>[];
  final List<GlobalKey> _keys = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _syncNodes();
  }

  @override
  void didUpdateWidget(KkSegmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncNodes();
  }

  @override
  void dispose() {
    for (final FocusNode node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _syncNodes() {
    final int n = widget.segments.length;
    while (_nodes.length < n) {
      _nodes.add(FocusNode(debugLabel: 'KkSegment'));
      _keys.add(GlobalKey());
    }
    while (_nodes.length > n) {
      _nodes.removeLast().dispose();
      _keys.removeLast();
    }
  }

  bool get _hasCallback => widget.multi ? widget.onValuesChanged != null : widget.onChanged != null;

  bool _isOn(int i) {
    final T v = widget.segments[i].value;
    return widget.multi ? (widget.values?.contains(v) ?? false) : widget.value == v;
  }

  bool _isLive(int i) => widget.enabled && _hasCallback && widget.segments[i].enabled;

  void _activate(int i) {
    if (!_isLive(i)) return;
    final T v = widget.segments[i].value;
    if (widget.multi) {
      final Set<T> next = Set<T>.of(widget.values ?? <T>{});
      if (!next.remove(v)) next.add(v);
      widget.onValuesChanged?.call(next);
    } else if (widget.value != v) {
      widget.onChanged?.call(v);
    }
  }

  int? _step(int from, int direction) {
    final int n = widget.segments.length;
    for (int k = 1; k <= n; k++) {
      final int i = ((from + direction * k) % n + n) % n;
      if (_isLive(i)) return i;
    }
    return null;
  }

  int? _edge({required bool last}) {
    final int n = widget.segments.length;
    for (int k = 0; k < n; k++) {
      final int i = last ? n - 1 - k : k;
      if (_isLive(i)) return i;
    }
    return null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    // With Alt, Ctrl or Meta held the key is not for the control: Alt+Left is
    // a shortcut of the app, or of the browser it runs in.
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed || keyboard.isControlPressed || keyboard.isMetaPressed) return KeyEventResult.ignored;
    final int current = _nodes.indexWhere((FocusNode n) => n.hasPrimaryFocus);
    if (current < 0) return KeyEventResult.ignored;
    final LogicalKeyboardKey key = event.logicalKey;
    int? target;
    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.arrowDown) {
      target = _step(current, 1);
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowUp) {
      target = _step(current, -1);
    } else if (key == LogicalKeyboardKey.home) {
      target = _edge(last: false);
    } else if (key == LogicalKeyboardKey.end) {
      target = _edge(last: true);
    } else {
      return KeyEventResult.ignored;
    }
    if (target != null && target != current) {
      _nodes[target].requestFocus();
      _reveal(target);
      if (!widget.multi) _activate(target);
    }
    return KeyEventResult.handled;
  }

  /// Scrolls the scroll views around the control as far as it takes to show
  /// segment [index] and the focus ring around it, whichever edge the segment
  /// is beyond.
  ///
  /// Tab traversal brings the segment it lands on into view. The keys that
  /// move the focus are handled here, so they have to do it themselves.
  void _reveal(int index) {
    final RenderObject? box = _keys[index].currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final double reach = _ringOffset + KeikaiTheme.of(context).metrics.stroke2;
    box.showOnScreen(rect: (Offset.zero & box.size).inflate(reach));
  }

  @override
  Widget build(BuildContext context) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    final int n = widget.segments.length;
    final List<bool> on = <bool>[for (int i = 0; i < n; i++) _isOn(i)];

    // Single mode keeps one tab stop, like a radio group: the selected
    // segment, or the first live one when nothing is selected.
    int? tabStop;
    if (!widget.multi) {
      for (int i = 0; i < n && tabStop == null; i++) {
        if (on[i] && _isLive(i)) tabStop = i;
      }
      tabStop ??= _edge(last: false);
    }

    // A focus that is pinned from outside (a catalogue, a screenshot) is shown
    // on the tab stop. The focus of the keyboard is not kept here: each
    // segment tells the overlay what its [KkPressable] reports.
    final KkStateOverride? forced = context.dependOnInheritedWidgetOfExactType<KkStateOverride>();
    final int? pinned = (forced?.focused ?? false) ? (tabStop ?? _edge(last: false)) : null;

    final List<Widget> children = <Widget>[for (int i = 0; i < n; i++) _segment(context, i, on[i], tabStop, c, m)];
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: KkBox(
        decoration: KkDecoration(
          fill: c.bg100,
          edges: KkEdges.line(c.inkFaint, width: m.stroke1),
        ),
        child: _SegmentOverlay(
          keys: List<GlobalKey>.of(_keys),
          on: on,
          pinned: pinned,
          line: c.line,
          gap: c.bg000,
          focus: c.focus,
          stroke: m.stroke1,
          ringWidth: m.stroke2,
          child: _SegmentRow(expand: widget.expand, children: children),
        ),
      ),
    );
  }

  Widget _segment(BuildContext context, int i, bool on, int? tabStop, KkColors c, KkMetrics m) {
    final KkSegment<T> seg = widget.segments[i];
    final bool live = _isLive(i);
    _nodes[i].skipTraversal = tabStop != null && tabStop != i;
    Widget child = KkPressable(
      focusNode: _nodes[i],
      enabled: live,
      onPressed: () => _activate(i),
      button: widget.multi,
      toggled: widget.multi ? on : null,
      checked: widget.multi ? null : on,
      semanticLabel: seg.semanticLabel,
      excludeSemantics: seg.semanticLabel != null,
      builder: (BuildContext context, KkStates raw) {
        final KkStates s = KkStateOverride.resolve(context, raw);
        final Color? fill;
        final Color ink;
        if (!live) {
          fill = null;
          ink = c.inkFaint;
        } else if (on) {
          fill = c.signal;
          ink = c.onFill;
        } else if (s.hovered) {
          fill = c.bg300;
          ink = c.ink;
        } else {
          fill = null;
          ink = c.inkDim;
        }
        final String? cjk = seg.cjk;
        final String? label = seg.label;
        return _SegmentCell(
          key: _keys[i],
          // The state as the pressable has it. A pinned one is the control's
          // to show, on one segment, and not every segment's.
          focused: raw.focused,
          child: KkBox(
            height: 30,
            padding: EdgeInsets.only(left: 10, right: m.space3),
            alignment: widget.expand ? Alignment.center : null,
            fill: fill,
            child: KkRow(
              shrinkWrap: true,
              gap: 7,
              clip: Clip.hardEdge,
              children: <Widget>[
                if (widget.lamp)
                  KkBox(
                    width: 12,
                    height: 12,
                    alignment: Alignment.center,
                    child: KkBox(
                      width: 8,
                      height: 8,
                      decoration: KkDecoration(fill: on ? ink : null, edges: KkEdges.line(ink, width: 1.5)),
                    ),
                  ),
                if (cjk != null && cjk.isNotEmpty) KkText.cjk(cjk, size: 14, color: ink, squeeze: 0.8),
                // The label is the part that gives way in a segment that is
                // held to less than its own width. It is cut and not ended
                // in an ellipsis: the labels are short, and a line that has
                // no room for one glyph and the ellipsis is not painted at
                // all, so "6H" would go blank for want of half a pixel.
                if (label != null && label.isNotEmpty)
                  KkFlexible(child: KkText.en(label, size: 13, spacing: 0.1, color: ink)),
              ],
            ),
          ),
        );
      },
    );
    if (!widget.multi) {
      child = MergeSemantics(child: Semantics(inMutuallyExclusiveGroup: true, child: child));
    }
    return child;
  }
}

/// The segments side by side, each as wide as its content and all as tall as
/// the tallest. With [expand] they share the width there is in equal parts.
///
/// When the segments need more width than there is, the widest give way
/// first: they are held to the largest width that lets all of them fit. So
/// no segment is laid out beyond the frame, where it would be painted over
/// what is beside the control and could not be pressed.
class _SegmentRow extends MultiChildRenderObjectWidget {
  const _SegmentRow({required this.expand, super.children});

  final bool expand;

  @override
  _RenderSegmentRow createRenderObject(BuildContext context) => _RenderSegmentRow(expand: expand);

  @override
  void updateRenderObject(BuildContext context, _RenderSegmentRow renderObject) => renderObject.expand = expand;
}

class _SegmentRowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSegmentRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SegmentRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SegmentRowParentData> {
  _RenderSegmentRow({required bool expand}) : _expand = expand;

  /// How far the segments may be over the width there is before they give
  /// way. A box made as wide as the control asked to be is that wide only to
  /// the last digits of a sum, and must not cost a label its last letter.
  static const double _slack = 0.01;

  bool _expand;
  bool get expand => _expand;
  set expand(bool value) {
    if (value == _expand) return;
    _expand = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SegmentRowParentData) child.parentData = _SegmentRowParentData();
  }

  /// The width of the row when each segment is as wide as [of] says: the sum,
  /// or with [expand] the widest one for every segment.
  double _widthFor(double Function(RenderBox child) of) {
    double sum = 0;
    double widest = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      final double width = of(child);
      sum += width;
      widest = math.max(widest, width);
    }
    return _expand ? widest * childCount : sum;
  }

  double _heightFor(double Function(RenderBox child) of) {
    double tallest = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      tallest = math.max(tallest, of(child));
    }
    return tallest;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _widthFor((RenderBox c) => c.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) => _widthFor((RenderBox c) => c.getMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) =>
      _heightFor((RenderBox c) => c.getMinIntrinsicHeight(double.infinity));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _heightFor((RenderBox c) => c.getMaxIntrinsicHeight(double.infinity));

  /// The largest width that lets segments of [widths] fit into [available]
  /// when every wider one is held to it.
  static double _limit(List<double> widths, double available) {
    final List<double> sorted = List<double>.of(widths)..sort();
    double left = available;
    for (int i = 0; i < sorted.length; i++) {
      // What each of the segments from here on gets when they share alike. A
      // narrower one takes less and leaves the rest to the others.
      final double fair = left / (sorted.length - i);
      if (sorted[i] > fair) return fair;
      left -= sorted[i];
    }
    return double.infinity;
  }

  /// The constraints each segment is laid out with under [constraints], in
  /// the order of the children.
  ///
  /// To find them the segments are asked how large they would be. They are
  /// not laid out to see: only the last layout of a child counts for the
  /// framework, and a segment that was measured and then held to a fixed size
  /// would keep it to itself when its content changes. The row would go on
  /// with the widths it worked out for the old content. A segment that was
  /// asked tells the row, whatever it is laid out with afterwards.
  List<BoxConstraints> _plan(BoxConstraints constraints) {
    final List<RenderBox> children = getChildrenAsList();
    final int count = children.length;
    if (count == 0) return const <BoxConstraints>[];
    final double available = constraints.maxWidth;
    // A height the parent fixes is the height of every segment. Otherwise
    // each one says how tall it is, and the others follow the tallest below.
    final double? fixed = constraints.hasTightHeight ? constraints.maxHeight : null;
    BoxConstraints between(double minWidth, double maxWidth) => BoxConstraints(
      minWidth: minWidth,
      maxWidth: maxWidth,
      minHeight: fixed ?? 0,
      maxHeight: fixed ?? constraints.maxHeight,
    );

    final List<BoxConstraints> given;
    if (_expand && available.isFinite) {
      given = List<BoxConstraints>.filled(count, between(available / count, available / count));
    } else {
      final BoxConstraints own = between(0, double.infinity);
      final List<double> widths = <double>[for (final RenderBox child in children) child.getDryLayout(own).width];
      double needed = 0;
      for (final double width in widths) {
        needed += width;
      }
      final double limit = needed > available + _slack ? _limit(widths, available) : double.infinity;
      given = <BoxConstraints>[for (final double width in widths) width > limit ? between(limit, limit) : own];
    }
    if (fixed != null) return given;

    double tallest = 0;
    final List<double> heights = <double>[];
    for (int i = 0; i < count; i++) {
      heights.add(children[i].getDryLayout(given[i]).height);
      tallest = math.max(tallest, heights[i]);
    }
    final double height = constraints.constrainHeight(tallest);
    for (int i = 0; i < count; i++) {
      if ((heights[i] - height).abs() > _slack) given[i] = given[i].tighten(height: height);
    }
    return given;
  }

  /// The size of the row around segments of [sizes].
  Size _sizeAround(BoxConstraints constraints, List<Size> sizes) {
    double width = 0;
    double height = 0;
    for (final Size size in sizes) {
      width += size.width;
      height = math.max(height, size.height);
    }
    final bool shares = _expand && constraints.maxWidth.isFinite;
    return constraints.constrain(Size(shares ? constraints.maxWidth : width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final List<BoxConstraints> given = _plan(constraints);
    final List<Size> sizes = <Size>[];
    int i = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child), i++) {
      sizes.add(child.getDryLayout(given[i]));
    }
    return _sizeAround(constraints, sizes);
  }

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) {
    final List<BoxConstraints> given = _plan(constraints);
    double? highest;
    int i = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child), i++) {
      final double? distance = child.getDryBaseline(given[i], baseline);
      if (distance != null) highest = highest == null ? distance : math.min(highest, distance);
    }
    return highest;
  }

  @override
  void performLayout() {
    final List<BoxConstraints> given = _plan(constraints);
    final List<Size> sizes = <Size>[];
    double x = 0;
    int i = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child), i++) {
      // Once, and with the constraints the segment ends up with.
      child.layout(given[i], parentUsesSize: true);
      (child.parentData! as _SegmentRowParentData).offset = Offset(x, 0);
      x += child.size.width;
      sizes.add(child.size);
    }
    size = _sizeAround(constraints, sizes);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToHighestActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

/// One segment as [_SegmentOverlay] sees it: where it is and whether it shows
/// the keyboard focus.
///
/// A segment cannot draw its own focus ring, the fill of the next segment
/// would cover it. It passes on what its [KkPressable] reports, so the ring
/// shows and hides exactly as it does on every other control, and the overlay
/// draws it over all the segments.
class _SegmentCell extends SingleChildRenderObjectWidget {
  const _SegmentCell({super.key, required this.focused, super.child});

  final bool focused;

  @override
  _RenderSegmentCell createRenderObject(BuildContext context) => _RenderSegmentCell(focused: focused);

  @override
  void updateRenderObject(BuildContext context, _RenderSegmentCell renderObject) => renderObject.focused = focused;
}

class _RenderSegmentCell extends RenderProxyBox {
  _RenderSegmentCell({required bool focused}) : _focused = focused;

  bool _focused;
  bool get focused => _focused;
  set focused(bool value) {
    if (value == _focused) return;
    _focused = value;
    // Nothing of the cell itself looks different. The ring is the overlay's
    // to paint, so that is what paints again.
    for (RenderObject? node = parent; node != null; node = node.parent) {
      if (node is _RenderSegmentOverlay) {
        node.markNeedsPaint();
        return;
      }
    }
  }
}

/// Draws what sits between and over the segments: the hairline between two
/// idle neighbours, the black cut between two lit ones, and the keyboard
/// focus ring (which must not be covered by the next segment's fill).
///
/// The ring goes around the segment whose [_SegmentCell] says it is focused.
/// That is looked up when the overlay paints and kept nowhere, so a segment
/// that is gone cannot leave a ring behind.
class _SegmentOverlay extends SingleChildRenderObjectWidget {
  const _SegmentOverlay({
    required this.keys,
    required this.on,
    required this.pinned,
    required this.line,
    required this.gap,
    required this.focus,
    required this.stroke,
    required this.ringWidth,
    super.child,
  });

  final List<GlobalKey> keys;
  final List<bool> on;

  /// The segment to ring while none has the keyboard focus.
  final int? pinned;
  final Color line;
  final Color gap;
  final Color focus;
  final double stroke;
  final double ringWidth;

  @override
  _RenderSegmentOverlay createRenderObject(BuildContext context) => _RenderSegmentOverlay()
    ..keys = keys
    ..on = on
    ..pinned = pinned
    ..line = line
    ..gap = gap
    ..focus = focus
    ..stroke = stroke
    ..ringWidth = ringWidth;

  @override
  void updateRenderObject(BuildContext context, _RenderSegmentOverlay renderObject) {
    final bool changed =
        !listEquals(renderObject.keys, keys) ||
        !listEquals(renderObject.on, on) ||
        renderObject.pinned != pinned ||
        renderObject.line != line ||
        renderObject.gap != gap ||
        renderObject.focus != focus ||
        renderObject.stroke != stroke ||
        renderObject.ringWidth != ringWidth;
    renderObject
      ..keys = keys
      ..on = on
      ..pinned = pinned
      ..line = line
      ..gap = gap
      ..focus = focus
      ..stroke = stroke
      ..ringWidth = ringWidth;
    if (changed) renderObject.markNeedsPaint();
  }
}

class _RenderSegmentOverlay extends RenderProxyBox {
  List<GlobalKey> keys = const <GlobalKey>[];
  List<bool> on = const <bool>[];
  int? pinned;
  Color line = const Color(0x00000000);
  Color gap = const Color(0x00000000);
  Color focus = const Color(0x00000000);
  double stroke = 1;
  double ringWidth = 2;

  _RenderSegmentCell? _cellOf(int i) {
    if (i < 0 || i >= keys.length) return null;
    final RenderObject? ro = keys[i].currentContext?.findRenderObject();
    return ro is _RenderSegmentCell && ro.attached && ro.hasSize ? ro : null;
  }

  Rect? _rectOf(int i, Offset offset) {
    final _RenderSegmentCell? cell = _cellOf(i);
    return cell == null ? null : (offset + cell.localToGlobal(Offset.zero, ancestor: this)) & cell.size;
  }

  /// The segment to ring: the one that shows the keyboard focus, or else the
  /// pinned one.
  int? get _ring {
    for (int i = 0; i < keys.length; i++) {
      if (_cellOf(i)?.focused ?? false) return i;
    }
    return pinned;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final Canvas canvas = context.canvas;
    final Paint paint = Paint();
    for (int i = 1; i < keys.length && i < on.length; i++) {
      final Rect? r = _rectOf(i, offset);
      if (r == null) continue;
      if (on[i - 1] && on[i]) {
        canvas.drawRect(Rect.fromLTWH(r.left - stroke, r.top, stroke * 2, r.height), paint..color = gap);
      } else if (!on[i - 1] && !on[i] && r.height > 14) {
        canvas.drawRect(Rect.fromLTWH(r.left, r.top + 7, stroke, r.height - 14), paint..color = line);
      }
    }
    final int? index = _ring;
    if (index != null) {
      final Rect? r = _rectOf(index, offset);
      if (r != null) {
        canvas.drawRect(
          r.inflate(_ringOffset + ringWidth / 2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringWidth
            ..color = focus,
        );
      }
    }
  }
}
