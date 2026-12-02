import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:keikai/src/foundation/colors.dart';
import 'package:keikai/src/foundation/theme.dart';
import 'package:keikai/src/foundation/tokens.dart';
import 'package:keikai/src/layout/box.dart';
import 'package:keikai/src/layout/flex.dart';
import 'package:keikai/src/painting/patterns.dart';
import 'package:keikai/src/painting/text.dart';
import 'package:keikai/src/widgets/pressable.dart';
import 'package:keikai/src/widgets/text.dart';
import 'package:keikai/src/controls/control_style.dart';

/// [text], or null when it is empty: an empty string is nothing to show and
/// gets no slot, gap or line of its own.
String? _given(String? text) => (text == null || text.isEmpty) ? null : text;

/// A labelled position under a [KkSlider].
@immutable
class KkSliderMark {
  const KkSliderMark(this.value, [this.label]);

  /// Where on the slider's range the mark sits.
  final double value;

  /// Text of the mark. Defaults to the value, formatted like the slider's.
  final String? label;
}

/// A slider on a segmented track.
///
/// The head shows a bilingual label and the live value in mono; the track is
/// 8px segments, lit in signal up to the value; the thumb is an 8 × 22 bar.
/// Drag or tap the track, or use the keyboard: arrows move one step, Page
/// Up / Down ten, Home and End jump to the ends. Where the focus is moved
/// with a directional pad ([NavigationMode.directional]) only the left and
/// right arrows step: up and down move the focus on.
///
/// A press on the track takes the keyboard focus, so the keys go on from where
/// the pointer left the thumb. The focus ring shows only for keyboard focus:
/// after a key press, not after a press of a pointer.
///
/// The slider takes the width it is offered; where the width is unbounded
/// (in a row) it is [minWidth] wide, or as wide as its head when that is more.
///
/// The value in the head keeps its width. A label that is too long for the
/// room beside it gives way: its Latin words wrap under themselves, and a
/// label that still does not fit is cut before the value.
///
/// A title, subtitle, unit or semantic label that is an empty string counts
/// as not given.
class KkSlider extends StatefulWidget {
  const KkSlider({
    super.key,
    required this.value,
    this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.cjk,
    this.en,
    this.unit,
    this.showValue = true,
    this.format,
    this.fractionDigits = 0,
    this.marks,
    this.enabled = true,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.minWidth = 200,
  }) : assert(max > min, 'max must be greater than min.'),
       assert(divisions == null || divisions > 0, 'divisions must be positive.');

  final double value;

  /// Called while the value changes. Null disables the slider.
  final ValueChanged<double>? onChanged;

  /// Called when the user starts setting a value, with the value before the
  /// change: at the press or the start of a drag, and before a keyboard or
  /// screen-reader step.
  final ValueChanged<double>? onChangeStart;

  /// Called when the user has finished setting a value, with that value: at
  /// the release of the pointer, and after a keyboard or screen-reader step.
  ///
  /// Every [onChangeStart] is followed by one [onChangeEnd], except when the
  /// slider is removed while a pointer is still on it. A slider that is
  /// disabled under the pointer ends the gesture there, and reports the end
  /// after that frame with the last value the pointer set.
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;

  /// Number of equal steps between [min] and [max]. Null is continuous.
  final int? divisions;

  /// CJK title in the head.
  final String? cjk;

  /// Latin capitals subtitle in the head.
  final String? en;

  /// Unit shown small after the value: `%`, `dBm`.
  final String? unit;

  /// Show the value in the head.
  final bool showValue;

  /// Formats the value. By default it is shown with [fractionDigits] decimals
  /// and a fixed digit count (leading zeros), so it never changes width.
  final String Function(double value)? format;
  final int fractionDigits;

  /// Labels under the track. The first is left-aligned at its position, the
  /// last right-aligned, the rest centred.
  final List<KkSliderMark>? marks;
  final bool enabled;

  /// The node that holds the slider's keyboard focus. Without one the slider
  /// keeps a node of its own.
  final FocusNode? focusNode;
  final bool autofocus;

  /// Names the slider for screen readers. Defaults to [en], and to [cjk]
  /// where there is no [en].
  final String? semanticLabel;

  /// The slider is never narrower than this (when it has the room).
  final double minWidth;

  /// [value] clamped to [min] … [max] and, with [divisions], snapped to the
  /// nearest step.
  static double snap(double value, {double min = 0, double max = 100, int? divisions}) {
    if (!(max > min)) return min;
    final double v = value.isNaN ? min : value.clamp(min, max);
    if (divisions == null || divisions <= 0) return v;
    final double step = (max - min) / divisions;
    return (min + ((v - min) / step).round() * step).clamp(min, max);
  }

  /// The value under a pointer at [dx] on a track [width] wide with a thumb
  /// [thumb] wide. The thumb's centre follows the pointer.
  static double valueAt(double dx, double width, {double min = 0, double max = 100, int? divisions, double thumb = 8}) {
    final double travel = width - thumb;
    final double fraction = travel <= 0 ? 0 : ((dx - thumb / 2) / travel).clamp(0.0, 1.0);
    return snap(min + fraction * (max - min), min: min, max: max, divisions: divisions);
  }

  /// The default text of a value: [fractionDigits] decimals, padded with
  /// leading zeros to the digit count of the range's larger end.
  static String formatValue(double value, {double min = 0, double max = 100, int fractionDigits = 0}) {
    final int digits = math.max(min.abs(), max.abs()).truncate().toString().length;
    final String body = value.abs().toStringAsFixed(fractionDigits);
    final int whole = body.contains('.') ? body.indexOf('.') : body.length;
    final String padded = whole < digits ? body.padLeft(body.length + digits - whole, '0') : body;
    final bool negative = value < 0 && double.parse(body) != 0;
    return negative ? '-$padded' : padded;
  }

  @override
  State<KkSlider> createState() => _KkSliderState();
}

class _StepIntent extends Intent {
  const _StepIntent(this.steps);

  /// Number of steps to move; `double.infinity` / negative infinity jump to
  /// the ends.
  final double steps;
}

class _KkSliderState extends State<KkSlider> {
  static const double _thumb = 8;
  static const double _rowHeight = 22;
  static const double _trackHeight = 8;

  final GlobalKey _trackKey = GlobalKey();
  bool _hovered = false;

  /// Whether the focus ring shows: the slider has the focus and the focus
  /// came from the keyboard.
  bool _ring = false;

  /// The node of a slider that was not given one.
  FocusNode? _ownNode;

  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'KkSlider'));

  /// A pointer is setting the value: from the press or the start of a drag to
  /// the release.
  bool _active = false;

  /// False while the slider is out of the tree: being moved, or on its way
  /// to being disposed.
  bool _inTree = true;

  /// The value the pointer of the current gesture last pointed at.
  double? _aimed;

  /// The last value passed to onChanged that the owner has not answered yet.
  /// It is forgotten at the next rebuild or the next frame, whichever comes
  /// first.
  double? _sent;
  bool _sentExpires = false;

  static const Map<ShortcutActivator, Intent> _shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(1),
    SingleActivator(LogicalKeyboardKey.arrowUp): _StepIntent(1),
    SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-1),
    SingleActivator(LogicalKeyboardKey.arrowDown): _StepIntent(-1),
    SingleActivator(LogicalKeyboardKey.pageUp): _StepIntent(10),
    SingleActivator(LogicalKeyboardKey.pageDown): _StepIntent(-10),
    SingleActivator(LogicalKeyboardKey.home): _StepIntent(double.negativeInfinity),
    SingleActivator(LogicalKeyboardKey.end): _StepIntent(double.infinity),
  };

  /// The keys where the focus is moved with a directional pad. There the
  /// arrows are all there is to move it with, so up and down are not taken:
  /// they are what lets the focus leave the slider.
  static const Map<ShortcutActivator, Intent> _directionalShortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowRight): _StepIntent(1),
    SingleActivator(LogicalKeyboardKey.arrowLeft): _StepIntent(-1),
    SingleActivator(LogicalKeyboardKey.pageUp): _StepIntent(10),
    SingleActivator(LogicalKeyboardKey.pageDown): _StepIntent(-10),
    SingleActivator(LogicalKeyboardKey.home): _StepIntent(double.negativeInfinity),
    SingleActivator(LogicalKeyboardKey.end): _StepIntent(double.infinity),
  };

  late final Map<Type, Action<Intent>> _actions = <Type, Action<Intent>>{
    _StepIntent: CallbackAction<_StepIntent>(onInvoke: (_StepIntent intent) => _stepBy(intent.steps)),
  };

  bool get _live => widget.enabled && widget.onChanged != null;

  bool get _showsFocus => _node.hasPrimaryFocus && _KkSliderFocusVisibility.visible;

  /// Called when the focus moves and when the user changes between the
  /// keyboard and a pointer.
  void _syncRing() {
    final bool ring = _showsFocus;
    if (ring != _ring) setState(() => _ring = ring);
  }

  double get _value => KkSlider.snap(widget.value, min: widget.min, max: widget.max, divisions: widget.divisions);

  double get _fraction {
    final double range = widget.max - widget.min;
    return range > 0 ? (_value - widget.min) / range : 0;
  }

  /// One keyboard step: a division, or a hundredth of the range.
  double get _step {
    final int? d = widget.divisions;
    return (widget.max - widget.min) / (d ?? 100);
  }

  String _format(double v) =>
      widget.format?.call(v) ??
      KkSlider.formatValue(v, min: widget.min, max: widget.max, fractionDigits: widget.fractionDigits);

  /// Whether the owner already has [v], or has just been sent it.
  bool _has(double v) => v == (_sent ?? widget.value);

  void _emit(double next) {
    if (!_live) return;
    final double v = KkSlider.snap(next, min: widget.min, max: widget.max, divisions: widget.divisions);
    if (_active) _aimed = v;
    // Several events can arrive before the owner rebuilds, so compare with
    // the last value sent as well as the one last received.
    if (_has(v)) return;
    _sent = v;
    _expireSent();
    widget.onChanged?.call(v);
  }

  /// Forgets [_sent] after the next frame even if the owner never rebuilds:
  /// it may have declined the change, and the next step must then start from
  /// the value the slider shows, not from the one that was turned down.
  void _expireSent() {
    if (_sentExpires) return;
    _sentExpires = true;
    SchedulerBinding.instance.addPostFrameCallback((Duration timeStamp) {
      _sentExpires = false;
      _sent = null;
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// The value [steps] steps away from [from], where a key or a screen
  /// reader takes the slider.
  double _stepped(double from, double steps) => KkSlider.snap(
    steps == double.infinity
        ? widget.max
        : steps == double.negativeInfinity
        ? widget.min
        : from + steps * _step,
    min: widget.min,
    max: widget.max,
    divisions: widget.divisions,
  );

  /// A keyboard or screen-reader step: a whole gesture in one call.
  void _stepBy(double steps) {
    if (!_live) return;
    // Step from the value last sent, so two key presses inside one frame
    // move two steps.
    final double from = _sent ?? _value;
    final double to = _stepped(from, steps);
    if (_active) {
      // A pointer is down: the step is one more change of its gesture.
      _emit(to);
      return;
    }
    if (_has(to)) return;
    widget.onChangeStart?.call(from);
    _emit(to);
    widget.onChangeEnd?.call(to);
  }

  double? _valueAt(Offset local) {
    final RenderObject? box = _trackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return KkSlider.valueAt(
      local.dx,
      box.size.width,
      min: widget.min,
      max: widget.max,
      divisions: widget.divisions,
      thumb: _thumb,
    );
  }

  void _moveTo(Offset local) {
    final double? v = _valueAt(local);
    if (v != null) _emit(v);
  }

  /// A press or the start of a drag at [local]. A press that turns into a
  /// drag begins only once.
  void _begin(Offset local) {
    if (!_live) return;
    if (!_active) {
      _aimed = null;
      setState(() => _active = true);
      // The press takes the keyboard, as it does on a range input in a
      // browser, so the arrow keys go on from it.
      _node.requestFocus();
      widget.onChangeStart?.call(_sent ?? _value);
    }
    _moveTo(local);
  }

  /// The release of the pointer, or the loss of the gesture to a scroll view.
  void _end() {
    if (!_active) return;
    final double last = _aimed ?? _sent ?? _value;
    _active = false;
    _aimed = null;
    // Taken out of the tree with a pointer still on it, the slider ends
    // quietly: its owner is being rebuilt or torn down and cannot be called.
    if (!_inTree) return;
    setState(() {});
    widget.onChangeEnd?.call(last);
  }

  @override
  void initState() {
    super.initState();
    _node.addListener(_syncRing);
    _KkSliderFocusVisibility.addListener(_syncRing);
    _ring = _showsFocus;
  }

  @override
  void didUpdateWidget(KkSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownNode)?.removeListener(_syncRing);
      _node.addListener(_syncRing);
      _ring = _showsFocus;
    }
    // Disabled under the pointer: the gesture is over here, whatever the
    // pointer goes on to do. The start is still answered, with the last value
    // the pointer set. The owner is building at this moment and cannot be
    // called, so it is told when the frame is done.
    if (!_live && _active) {
      final double last = _aimed ?? _sent ?? _value;
      SchedulerBinding.instance.addPostFrameCallback((Duration timeStamp) {
        // Taken out of the tree in the same frame, the slider ends quietly,
        // as in [_end].
        if (mounted) widget.onChangeEnd?.call(last);
      });
    }
    if (!_live) {
      _active = false;
      _aimed = null;
    }
    // The owner has answered (or changed the value itself): start comparing
    // against what it gave us again.
    _sent = null;
  }

  @override
  void activate() {
    super.activate();
    _inTree = true;
  }

  @override
  void deactivate() {
    _inTree = false;
    super.deactivate();
  }

  @override
  void dispose() {
    _KkSliderFocusVisibility.removeListener(_syncRing);
    _node.removeListener(_syncRing);
    _ownNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    final bool live = _live;
    final KkStates s = KkStateOverride.resolve(
      context,
      KkStates(hovered: _hovered && live, focused: _ring && live, pressed: _active && live, enabled: live),
    );
    final String valueText = _format(_value);
    final String? unit = _given(widget.unit);
    final String? cjk = _given(widget.cjk);
    final String? en = _given(widget.en);
    final bool hasLabel = cjk != null || en != null;
    final bool hasHead = hasLabel || widget.showValue;
    // What a screen reader says for a value: its text in the head and the unit.
    String spoken(double v) => unit == null ? _format(v) : '${_format(v)} $unit';
    final List<KkSliderMark>? marks = widget.marks;

    // The semantics node is outside the focus node, so that "focusable" and
    // "focused" land on the slider itself, beside its role, name and value.
    final Widget track = Semantics(
      container: true,
      slider: true,
      enabled: live,
      label: _given(widget.semanticLabel) ?? en ?? cjk,
      value: spoken(_value),
      // What the value will be after a step, which some readers announce at
      // the step itself: said as the value is, and worked out as the step is.
      increasedValue: spoken(_stepped(_value, 1)),
      decreasedValue: spoken(_stepped(_value, -1)),
      onIncrease: live ? () => _stepBy(1) : null,
      onDecrease: live ? () => _stepBy(-1) : null,
      child: FocusableActionDetector(
        enabled: live,
        focusNode: _node,
        autofocus: widget.autofocus,
        mouseCursor: live ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        shortcuts: MediaQuery.maybeNavigationModeOf(context) == NavigationMode.directional
            ? _directionalShortcuts
            : _shortcuts,
        actions: _actions,
        onShowHoverHighlight: (bool value) {
          if (_hovered != value) setState(() => _hovered = value);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          // A press that becomes a drag cancels the tap without ending the
          // gesture; the drag's end or cancel does that.
          onTapDown: live ? (TapDownDetails details) => _begin(details.localPosition) : null,
          onTapUp: live ? (TapUpDetails details) => _end() : null,
          onHorizontalDragStart: live ? (DragStartDetails details) => _begin(details.localPosition) : null,
          onHorizontalDragUpdate: live ? (DragUpdateDetails details) => _moveTo(details.localPosition) : null,
          onHorizontalDragEnd: live ? (DragEndDetails details) => _end() : null,
          onHorizontalDragCancel: live ? _end : null,
          child: KkFocusRing(
            visible: s.focused,
            offset: 4,
            width: m.stroke2,
            child: CustomPaint(
              key: _trackKey,
              size: const Size(0, _rowHeight),
              painter: _SliderPainter(
                fraction: _fraction,
                on: c.signal,
                off: c.signalDim,
                thumb: !live ? c.offline : (s.hovered || s.pressed ? c.signal : c.ink),
                outline: c.bg000,
                pitch: m.pitchFine,
                gap: m.stroke2,
                thumbWidth: _thumb,
                trackHeight: _trackHeight,
              ),
            ),
          ),
        ),
      ),
    );

    // The label is the part of the head that gives way, as in the CSS: the
    // value keeps its width, the Latin words wrap under themselves and share
    // their first line with the title and the value, and what still has no
    // room is cut.
    final Widget? label = !hasLabel
        ? null
        : KkRow(
            shrinkWrap: true,
            gap: m.space2,
            cross: KkCrossAlign.baseline,
            clip: Clip.hardEdge,
            children: <Widget>[
              if (cjk != null) KkText.cjk(cjk, size: 14, height: 1.55, color: c.ink, squeeze: 0.8),
              if (en != null)
                KkFlexible(
                  child: _WholeWords(
                    child: KkText.en(
                      en,
                      size: 11,
                      weight: FontWeight.w600,
                      height: 1.55,
                      spacing: 0.14,
                      color: c.inkDim,
                      softWrap: true,
                      maxLines: null,
                    ),
                  ),
                ),
            ],
          );

    return KkBox(
      minWidth: widget.minWidth,
      child: KkColumn(
        shrinkWrap: true,
        gap: m.space2,
        children: <Widget>[
          if (hasHead)
            // The slider's own semantics carry the label and the value.
            ExcludeSemantics(
              // The label and the value are two children pushed apart, as
              // the CSS head pushes the value away with an auto margin. A
              // spacer between them would be a child of its own, with a gap
              // on both sides.
              child: KkRow(
                main: label != null ? KkMainAlign.between : KkMainAlign.end,
                cross: KkCrossAlign.baseline,
                clip: Clip.hardEdge,
                children: <Widget>[
                  // The 8px before the value are on the label's side and
                  // give way last: the label is cut 8px before the value, and
                  // the value is whole as long as the slider is as wide as it.
                  if (label != null)
                    KkFlexible(
                      child: widget.showValue
                          ? KkRow(
                              shrinkWrap: true,
                              cross: KkCrossAlign.start,
                              children: <Widget>[
                                KkFlexible(child: label),
                                KkGap(m.space2),
                              ],
                            )
                          : label,
                    ),
                  if (widget.showValue)
                    KkRow(
                      shrinkWrap: true,
                      cross: KkCrossAlign.baseline,
                      gap: 3,
                      children: <Widget>[
                        KkText.num(valueText, size: 18, weight: FontWeight.w500, color: c.ink),
                        if (unit != null)
                          KkText.en(
                            unit,
                            size: 11,
                            weight: FontWeight.w600,
                            spacing: 0.06,
                            color: c.inkDim,
                            upper: false,
                          ),
                      ],
                    ),
                ],
              ),
            ),
          // The row makes the slider take the width it is offered.
          KkRow(children: <Widget>[KkExpanded(child: track)]),
          if (marks != null && marks.isNotEmpty)
            CustomPaint(
              size: const Size(0, 12),
              painter: _MarksPainter(
                positions: <double>[
                  for (final KkSliderMark mark in marks)
                    widget.max > widget.min
                        ? ((mark.value - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0)
                        : 0.0,
                ],
                labels: <String>[for (final KkSliderMark mark in marks) mark.label ?? _format(mark.value)],
                style: theme.type.mono(10, color: c.inkFaint),
                scaler: MediaQuery.textScalerOf(context),
              ),
            ),
        ],
      ),
    );
  }
}

/// Lays wrapping text out no narrower than its longest word.
///
/// A flex item in CSS is never narrower than its longest word, so the label
/// of the web slider wraps between words and never inside one. A paragraph
/// here that is given less room than its longest word needs breaks after any
/// letter, down to a letter a line. In that case this gives the text the
/// width of its longest word and cuts it at the edge of the room there is.
class _WholeWords extends SingleChildRenderObjectWidget {
  const _WholeWords({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeWords();
}

class _RenderWholeWords extends RenderProxyBox {
  /// [width], or the width of the child's longest word where that is more.
  double _room(double width) {
    final RenderBox? c = child;
    if (c == null || !width.isFinite) return width;
    return math.max(width, c.getMinIntrinsicWidth(double.infinity));
  }

  BoxConstraints _childConstraints(BoxConstraints given) => given.copyWith(maxWidth: _room(given.maxWidth));

  @override
  double computeMinIntrinsicHeight(double width) => child?.getMinIntrinsicHeight(_room(width)) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => child?.getMaxIntrinsicHeight(_room(width)) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final RenderBox? c = child;
    return c == null ? constraints.smallest : constraints.constrain(c.getDryLayout(_childConstraints(constraints)));
  }

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      child?.getDryBaseline(_childConstraints(constraints), baseline);

  @override
  void performLayout() {
    final RenderBox? c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_childConstraints(constraints), parentUsesSize: true);
    size = constraints.constrain(c.size);
  }

  bool get _cut {
    final RenderBox? c = child;
    return c != null && (c.size.width > size.width + 0.01 || c.size.height > size.height + 0.01);
  }

  final LayerHandle<ClipRectLayer> _clipLayer = LayerHandle<ClipRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_cut) {
      _clipLayer.layer = null;
      super.paint(context, offset);
      return;
    }
    _clipLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
      oldLayer: _clipLayer.layer,
    );
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => _cut ? Offset.zero & size : null;

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }
}

/// Tells whether a slider that has the focus shows its ring, the way
/// `:focus-visible` does in a browser: after a key press, not after a press of
/// a pointer.
///
/// This is the rule of [KkPressable], which keeps its record of the last
/// input to itself. The framework's highlight mode is off after a touch and on
/// after a key press, but it takes the mouse for the same kind of input as
/// keys, so a slider that takes the focus on a click would show its ring. A
/// pointer that goes down therefore hides the focus until the next key press.
abstract final class _KkSliderFocusVisibility {
  /// The focus manager that [_pointer] was recorded under.
  static WeakReference<FocusManager>? _manager;
  static bool _routed = false;

  /// Whether a pointer went down after the last key press.
  static bool _pointer = false;

  static final HashedObserverList<VoidCallback> _listeners = HashedObserverList<VoidCallback>();

  static void _bind() {
    final FocusManager manager = FocusManager.instance;
    if (identical(_manager?.target, manager)) return;
    // An app keeps one focus manager. Tests get a new one each, and what the
    // pointer did in one test is not the next one's business.
    _manager = WeakReference<FocusManager>(manager);
    _pointer = false;
    manager.addHighlightModeListener(_onMode);
  }

  /// Whether the focused slider shows its ring.
  static bool get visible {
    _bind();
    return FocusManager.instance.highlightMode == FocusHighlightMode.traditional && !_pointer;
  }

  /// Calls [listener] when [visible] may have changed.
  static void addListener(VoidCallback listener) {
    _bind();
    // The keyboard drops its handlers when its state is cleared (the test
    // binding does that between tests), so the handler is put back each time
    // rather than installed once.
    HardwareKeyboard.instance
      ..removeHandler(_onKey)
      ..addHandler(_onKey);
    if (!_routed) {
      _routed = true;
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    }
    _listeners.add(listener);
  }

  static void removeListener(VoidCallback listener) => _listeners.remove(listener);

  static bool _onKey(KeyEvent event) {
    // Only a key that goes down is a press: one that repeats or is let go was
    // pressed before, and a synthesized event only mends the keyboard state.
    if (event is KeyDownEvent && !event.synthesized) _setPointer(false);
    return false;
  }

  static void _onPointer(PointerEvent event) {
    // Moving the mouse or turning its wheel is not a press.
    if (event is PointerDownEvent || event is PointerHoverEvent) _setPointer(true);
  }

  static void _onMode(FocusHighlightMode mode) => _notify();

  static void _setPointer(bool value) {
    _bind();
    if (value == _pointer) return;
    _pointer = value;
    _notify();
  }

  static void _notify() {
    // From a copy, and leaving out a listener that was removed meanwhile.
    for (final VoidCallback listener in _listeners.toList(growable: false)) {
      if (_listeners.contains(listener)) listener();
    }
  }
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({
    required this.fraction,
    required this.on,
    required this.off,
    required this.thumb,
    required this.outline,
    required this.pitch,
    required this.gap,
    required this.thumbWidth,
    required this.trackHeight,
  });

  final double fraction;
  final Color on;
  final Color off;
  final Color thumb;
  final Color outline;
  final double pitch;
  final double gap;
  final double thumbWidth;
  final double trackHeight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final double f = fraction.clamp(0.0, 1.0);
    final Rect track = Rect.fromLTWH(0, (size.height - trackHeight) / 2, size.width, trackHeight);
    kkPaintSegments(canvas, track, off, pitch: pitch, gap: gap);
    if (f > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(track.left, track.top, track.width * f, track.height));
      kkPaintSegments(canvas, track, on, pitch: pitch, gap: gap);
      canvas.restore();
    }
    final double x = f * math.max(0, size.width - thumbWidth);
    final Rect bar = Rect.fromLTWH(x, 0, thumbWidth, size.height);
    // The thumb's 2px ground-coloured outline lifts it off the segments.
    canvas.drawRect(bar.inflate(2), Paint()..color = outline);
    canvas.drawRect(bar, Paint()..color = thumb);
  }

  @override
  bool shouldRepaint(_SliderPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.on != on ||
      oldDelegate.off != off ||
      oldDelegate.thumb != thumb ||
      oldDelegate.outline != outline ||
      oldDelegate.pitch != pitch ||
      oldDelegate.gap != gap ||
      oldDelegate.thumbWidth != thumbWidth ||
      oldDelegate.trackHeight != trackHeight;
}

class _MarksPainter extends CustomPainter {
  const _MarksPainter({required this.positions, required this.labels, required this.style, required this.scaler});

  /// Where each mark sits, as a share of the width.
  final List<double> positions;
  final List<String> labels;
  final TextStyle style;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    for (int i = 0; i < labels.length; i++) {
      // The last label ends at its position, the first starts there, the
      // rest are centred on theirs.
      final Alignment align = i == labels.length - 1
          ? Alignment.topRight
          : (i == 0 ? Alignment.topLeft : Alignment.topCenter);
      kkPaintText(canvas, labels[i], style, Offset(positions[i] * size.width, 0), align: align, scaler: scaler);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter oldDelegate) =>
      !listEquals(oldDelegate.positions, positions) ||
      !listEquals(oldDelegate.labels, labels) ||
      oldDelegate.style != style ||
      oldDelegate.scaler != scaler;
}
