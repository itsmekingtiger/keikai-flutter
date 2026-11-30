import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../controls/status_tag.dart';
import '../foundation/colors.dart';
import '../foundation/icons.dart';
import '../foundation/level.dart';
import '../foundation/theme.dart';
import '../foundation/tokens.dart';
import '../layout/box.dart';
import '../layout/flex.dart';
import '../layout/scroll.dart';
import '../motion/effects.dart';
import '../motion/entrances.dart';
import '../painting/decoration.dart';
import '../painting/shapes.dart';
import '../widgets/icon.dart';
import '../widgets/pressable.dart';
import '../widgets/text.dart';
import 'fill_column.dart';

/// The looks of a [KkPanel].
enum KkPanelVariant {
  /// The head band is filled with the frame colour.
  standard,

  /// A secondary panel: the head band is a quiet bg-200 with ink text.
  quiet,

  /// The selected panel: signal border and the signal glow.
  active,
}

const ColorFilter _greyscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// The KEIKAI panel: a bracketed frame with a 32px head band.
///
/// The head carries a code block (`SEC-04`), the title in two languages and
/// meta at the right. The body is whatever you give it. A panel fills a grid
/// cell when its height is fixed, and is as tall as its content otherwise.
///
/// * [level] critical turns the frame red, adds the alarm glow and a running
///   hazard strip at the end of the head; offline dashes the border and drains
///   the body of colour. Nominal and caution leave the frame as it is.
/// * [spine] adds a 24px column of upright vertical text down the left side.
/// * [collapsible] adds a toggle that hides the body.
///
/// On entry the panel wipes in from the left, the head band grows and the
/// body flickers on.
class KkPanel extends StatefulWidget {
  const KkPanel({
    super.key,
    this.code,
    this.cjk,
    this.en,
    this.meta,
    this.trailing = const <Widget>[],
    this.level,
    this.variant = KkPanelVariant.standard,
    this.spine,
    this.flush = false,
    this.padding,
    this.scrollBody = false,
    this.collapsible = false,
    this.collapsed,
    this.initiallyCollapsed = false,
    this.onToggle,
    this.brackets = true,
    this.boot = true,
    this.frameColor,
    this.fill,
    this.squeeze = 0.8,
    this.semanticLabel,
    this.child,
  });

  /// The identifier in the black code block, such as `SEC-04`.
  final String? code;

  /// The CJK title (2 to 6 characters reads best).
  final String? cjk;

  /// The Latin subtitle; shown in capitals.
  final String? en;

  /// Short mono text at the right of the head (a time, a count).
  final String? meta;

  /// Widgets at the right of the head, after [meta]: tags, small buttons.
  /// Plain text and icons among them take the head's ink.
  ///
  /// So does a [KkStatusTag] in this list, whose level colour would vanish on
  /// the filled band: an outline tag is written in the on-fill ink there, and
  /// a solid one is a plate in the screen ground with text in the frame
  /// colour. On the quiet band a tag keeps its level colour, and a solid one
  /// is a ground plate too. A tag that was given a `color` or an `onColor`
  /// keeps its own, and so does a tag inside another widget: give that one
  /// its colours yourself.
  final List<Widget> trailing;

  /// Critical and offline change the frame; other levels do not.
  final KkLevel? level;
  final KkPanelVariant variant;

  /// Upright vertical text down the left edge of the body.
  final String? spine;

  /// Remove the body padding (for a chart or a table that brings its own).
  final bool flush;

  /// Body padding; 16 all round unless [flush].
  final EdgeInsets? padding;

  /// Let the body scroll when the content is taller than the panel. Leave it
  /// off for content that should fill the body, such as a chart.
  ///
  /// Without it, content that is taller than a panel of fixed height is cut
  /// off at the body: it is never painted over the frame or past it.
  final bool scrollBody;

  /// Show a toggle in the head that hides the body and the spine. In a head
  /// too narrow for all its parts the toggle keeps the end of the band, and
  /// the meta and the code are cut off where it begins.
  ///
  /// A hidden body stays in the tree and keeps its State. It is laid out and
  /// it moves on out of sight, only not painted: a countdown counts, a meter
  /// steps to its new value, a strobe keeps time with the rest of the screen.
  /// So the body is up to date in the frame it comes back.
  ///
  /// The entrances of what is in the body (the wipe of a readout, the bars of
  /// a chart) play once, when the body is built, shown or not: in a panel
  /// that starts collapsed they play out of sight. They are not played again
  /// when the body comes back. With [boot], the body itself flickers on each
  /// time.
  final bool collapsible;

  /// Whether the body is hidden. When null the panel keeps this state itself.
  final bool? collapsed;

  /// The state a self-managed panel starts in.
  final bool initiallyCollapsed;

  /// Called with the new collapsed state when the toggle is pressed.
  final ValueChanged<bool>? onToggle;

  /// Draw the four corner brackets.
  final bool brackets;

  /// Play the entrance (wipe, head grow, body flicker) when first shown, and
  /// the body flicker again each time a collapsed body comes back.
  final bool boot;

  /// Overrides the frame colour (signal; alert when critical; offline).
  final Color? frameColor;

  /// Overrides the panel ground (bg-100).
  final Color? fill;

  /// Horizontal compression of the CJK title; 1.0 turns it off.
  final double squeeze;

  /// Read by screen readers instead of the code and the title.
  ///
  /// The head band is the heading of the panel: it says this, or [code],
  /// [cjk] and [en] as one name. [meta], [trailing] and the body are read
  /// after it, each for itself.
  ///
  /// A string that is empty or blank says nothing. Such a label is no label,
  /// such a code or title is left out of the name, and a panel with nothing
  /// left to say has no heading.
  final String? semanticLabel;

  /// The body.
  final Widget? child;

  @override
  State<KkPanel> createState() => _KkPanelState();
}

class _KkPanelState extends State<KkPanel> {
  late bool _collapsed = widget.initiallyCollapsed;
  bool _toggled = false;

  bool get _isCollapsed => widget.collapsible && (widget.collapsed ?? _collapsed);

  void _toggle() {
    final bool next = !_isCollapsed;
    setState(() {
      _toggled = true;
      if (widget.collapsed == null) _collapsed = next;
    });
    widget.onToggle?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    final bool critical = widget.level == KkLevel.critical;
    final bool offline = widget.level == KkLevel.offline;
    final bool quiet = widget.variant == KkPanelVariant.quiet;
    final bool active = widget.variant == KkPanelVariant.active;
    final Color frame =
        widget.frameColor ??
        (critical
            ? c.alert
            : offline
            ? c.offline
            : c.signal);
    final Color border = critical
        ? c.alert
        : offline
        ? c.offline
        : active
        ? c.signal
        : c.line;
    final KkGlow? glow = critical
        ? c.glowAlert
        : active
        ? c.glowSignal
        : null;

    Widget head = _head(theme, frame, quiet: quiet, critical: critical);
    if (widget.boot) {
      head = KkGrow(delay: const Duration(milliseconds: 100), child: head);
    }

    Widget? body;
    final Widget? child = widget.child;
    final bool collapsed = _isCollapsed;
    if (child != null) {
      final String? spine = widget.spine;
      final EdgeInsets pad = widget.flush ? EdgeInsets.zero : (widget.padding ?? EdgeInsets.all(m.space4));
      Widget content = widget.scrollBody ? KkScroll(padding: pad, child: child) : KkBox(padding: pad, child: child);
      if (spine != null) content = KkBox(padding: EdgeInsets.only(left: m.space6), child: content);
      // The same widgets at every level: one more around the content while it
      // is offline would build the content again, and lose its State.
      body = _PanelBody(
        spineWidth: m.space6,
        drained: offline,
        children: <Widget>[
          content,
          if (spine != null)
            KkBox(
              width: m.space6,
              padding: EdgeInsets.symmetric(vertical: m.space3),
              edges: KkEdges(right: KkSide(c.line, width: m.stroke1)),
              alignment: Alignment.topLeft,
              clip: true,
              child: KkTate(spine, size: 14, color: frame, columnWidth: m.space6 - m.stroke1 - 1, spacing: 0.12),
            ),
        ],
      );
      if (widget.boot) {
        // The body flickers on again each time it comes back. After the first
        // toggle it does so at once, without waiting for its place in the
        // boot sequence.
        body = KkFlicker(
          delay: _toggled ? Duration.zero : const Duration(milliseconds: 300),
          stagger: !_toggled,
          trigger: collapsed,
          child: body,
        );
      }
      // A collapsed body is hidden, not removed: it takes no room and is not
      // painted, hit, read or focused, but its State is kept, so a countdown
      // in it counts on and a list stays scrolled.
      //
      // Its tickers are left running. A muted ticker is not paused: its clock
      // runs on and only its callbacks stop, so everything in the body would
      // be one frame behind when it came back. A number that changed out of
      // sight would stand at its old value in that frame, a strobe would be
      // out of step, and an entrance would be blank and then done.
      body = Visibility(visible: !collapsed, maintainState: true, maintainAnimation: true, child: body);
    }

    Widget panel = KkBox(
      decoration: KkDecoration(
        fill: widget.fill ?? c.bg100,
        edges: KkEdges.line(border, width: m.stroke1, dashed: offline),
        brackets: widget.brackets
            ? KkBracketSpec(color: frame, length: m.space3, width: m.stroke2, outset: 0)
            : null,
        glow: glow,
      ),
      child: KkFillColumn(leading: <Widget>[head], body: body),
    );
    if (widget.boot) panel = KkBoot(child: panel);
    // The panel says nothing itself. It keeps its parts together, each in a
    // node of its own: the head names it, and nothing of the body is merged
    // into that name.
    return Semantics(container: true, explicitChildNodes: true, child: panel);
  }

  Widget _head(KeikaiThemeData theme, Color frame, {required bool quiet, required bool critical}) {
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    final Color ink = quiet ? c.ink : c.onFill;
    final Color dim = quiet ? c.inkDim : c.onFill;
    final String? code = widget.code;
    final String? cjk = widget.cjk;
    final String? en = widget.en;
    final String? meta = widget.meta;
    final bool hasMeta = meta != null || widget.trailing.isNotEmpty;
    // The band is the heading of the panel and says its code and title once,
    // as one name, whatever room the title has: the code block and the title
    // are never read for themselves. Meta, the widgets after it and the toggle
    // are nodes of their own under it. A panel with no name has no heading,
    // and a string that is empty or blank names nothing: joined into the name
    // it would leave a heading that says a blank.
    final String name = _said(widget.semanticLabel) ?? <String>[?_said(code), ?_said(cjk), ?_said(en)].join(' ');
    final bool named = name.isNotEmpty;
    final Widget band = KkBox(
      height: m.space8,
      fill: quiet ? c.bg200 : frame,
      edges: quiet ? KkEdges(bottom: KkSide(c.line, width: m.stroke1)) : null,
      // Code, meta, toggle and hazard keep their widths. What a narrow panel
      // has no room for is cut off at the band, not painted beside it, and the
      // toggle is the last to go.
      child: _HeadRow(
        children: <Widget>[
          if (code != null)
            ExcludeSemantics(
              child: KkSurface(
                shape: KkShape.slant(m.chamferLg),
                fill: quiet ? frame : c.bg000,
                edgeWidth: 0,
                child: KkBox(
                  padding: EdgeInsets.only(left: m.space3, right: m.space2 + m.chamferLg),
                  alignment: Alignment.center,
                  child: KkText.num(
                    code,
                    size: 11,
                    weight: FontWeight.w600,
                    spacing: 0.06,
                    color: quiet ? c.onFill : frame,
                  ),
                ),
              ),
            ),
          KkExpanded(
            child: KkBox(
              padding: EdgeInsets.only(left: m.space2, right: m.space3),
              alignment: Alignment.centerLeft,
              clip: true,
              child: ExcludeSemantics(
                child: KkRow(
                  shrinkWrap: true,
                  cross: KkCrossAlign.baseline,
                  gap: m.space2,
                  clip: Clip.hardEdge,
                  children: <Widget>[
                    if (cjk != null) KkText.cjk(cjk, size: 21, color: ink, squeeze: widget.squeeze),
                    if (en != null)
                      KkText.en(en, size: 11, weight: FontWeight.w700, height: 1.55, spacing: 0.14, color: dim),
                  ],
                ),
              ),
            ),
          ),
          if (hasMeta)
            KkBox(
              padding: EdgeInsets.only(left: m.space3, right: m.space2),
              alignment: Alignment.center,
              child: DefaultTextStyle(
                style: theme.type.mono(11, weight: FontWeight.w600, color: dim),
                child: KkRow(
                  shrinkWrap: true,
                  gap: m.space2,
                  children: <Widget>[
                    if (meta != null) KkText.num(meta, size: 11, weight: FontWeight.w600, color: dim),
                    for (final Widget item in widget.trailing) _onBand(item, c, frame, quiet: quiet),
                  ],
                ),
              ),
            ),
          if (widget.collapsible)
            _HeadPin(
              child: _PanelToggle(collapsed: _isCollapsed, quiet: quiet, onPressed: _toggle),
            ),
          if (critical)
            KkHazard(
              // Dark stripes on the filled band; on the quiet band they take
              // the frame colour so they stay visible.
              color: quiet ? frame : c.onFill,
              background: const Color(0x00000000),
              running: true,
              width: m.space12,
            ),
        ],
      ),
    );
    return Semantics(
      container: named,
      explicitChildNodes: named,
      header: named ? true : null,
      label: named ? name : null,
      child: band,
    );
  }
}

/// [text] as a screen reader says it: without the blanks around it, or null
/// when it is empty or blank and says nothing.
String? _said(String? text) {
  final String? said = text?.trim();
  return said == null || said.isEmpty ? null : said;
}

/// [item] of [KkPanel.trailing] as it is shown in the head: a status tag in
/// the ink of the band, anything else as it is.
///
/// `.kk-panel__head .kk-tag` of the stylesheet. On the band in the frame
/// colour an outline tag is on-fill and a solid tag is a ground plate with
/// frame-coloured text, whatever its level. On the quiet band an outline tag
/// keeps its level colour, and a solid tag is a ground plate with its text in
/// that colour.
Widget _onBand(Widget item, KkColors c, Color frame, {required bool quiet}) {
  if (item.runtimeType != KkStatusTag) return item;
  final KkStatusTag tag = item as KkStatusTag;
  // Colours that were chosen for this tag stay.
  if (tag.color != null || tag.onColor != null) return tag;
  final bool solid = tag.variant == KkStatusTagVariant.solid;
  if (quiet && !solid) return tag;
  final Color color = solid ? c.bg000 : c.onFill;
  final Color? onColor = solid ? (quiet ? c.level(tag.level) : frame) : null;
  final String? text = tag.text;
  if (text == null) {
    return KkStatusTag.status(
      tag.level,
      key: tag.key,
      variant: tag.variant,
      size: tag.size,
      glyph: tag.glyph,
      showCjk: tag.showCjk,
      color: color,
      onColor: onColor,
    );
  }
  return KkStatusTag(
    text,
    key: tag.key,
    cjk: tag.cjk,
    level: tag.level,
    variant: tag.variant,
    size: tag.size,
    glyph: tag.glyph,
    icon: tag.icon,
    color: color,
    onColor: onColor,
  );
}

class _PanelToggle extends StatelessWidget {
  const _PanelToggle({required this.collapsed, required this.quiet, required this.onPressed});

  final bool collapsed;
  final bool quiet;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    return KkPressable(
      onPressed: onPressed,
      semanticLabel: collapsed ? 'Expand panel' : 'Collapse panel',
      excludeSemantics: true,
      builder: (BuildContext context, KkStates states) {
        return KkFocusRing(
          visible: states.focused,
          offset: -2,
          // On the signal band the usual light ring would vanish.
          color: quiet ? null : c.bg000,
          child: KkSurface(
            shape: KkShape.chamfer(tl: m.chamferSm),
            fill: states.hovered ? kkFade(c.bg000, 0.22) : null,
            child: KkBox(
              width: m.space8,
              height: m.space8,
              alignment: Alignment.center,
              child: KkIcon(collapsed ? KkIcons.chevronDown : KkIcons.chevronUp, color: quiet ? c.inkDim : c.onFill),
            ),
          ),
        );
      },
    );
  }
}

/// The row of the head band: a [KkRow] that cuts its parts off at its right
/// edge and keeps the toggle.
///
/// In the stylesheet the code block, the meta, the toggle and the hazard strip
/// keep their widths (`flex: none`) and the band hides what does not fit
/// (`overflow: hidden`): a narrow band loses its hazard strip, then its
/// toggle, then its meta. A button that is cut off there can still be reached
/// by a screen reader. Here it could not be: what is not painted is not in
/// the semantics tree, and the pointer does not reach it either. So the row
/// differs from the stylesheet in one thing. A [_HeadPin] that would be cut
/// off is moved back to the end of the row, and what comes before it ends
/// where it begins.
class _HeadRow extends KkFlex {
  const _HeadRow({super.children}) : super(direction: Axis.horizontal, cross: KkCrossAlign.stretch);

  @override
  RenderKkFlex createRenderObject(BuildContext context) => _RenderHeadRow();
}

/// Marks the child of a [_HeadRow] that stays in the row: the toggle.
class _HeadPin extends SingleChildRenderObjectWidget {
  const _HeadPin({required Widget super.child});

  @override
  _RenderHeadPin createRenderObject(BuildContext context) => _RenderHeadPin();
}

class _RenderHeadPin extends RenderProxyBox {}

/// Lays the head out as a row and then puts a [_RenderHeadPin] that reaches
/// past the right edge back inside. The clipping is done here, not by the row:
/// the parts before a child that was moved are cut off at its left edge.
class _RenderHeadRow extends RenderKkFlex {
  _RenderHeadRow() : super(direction: Axis.horizontal, cross: KkCrossAlign.stretch);

  /// Whether a child reaches out of the row as the row laid it out.
  bool _overflows = false;

  /// The child that was moved back into the row, and its new left edge.
  RenderBox? _pinned;
  double _pinnedLeft = 0;

  @override
  void performLayout() {
    super.performLayout();
    _overflows = false;
    _pinned = null;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      final KkFlexParentData pd = child.parentData! as KkFlexParentData;
      final Rect box = pd.offset & child.size;
      if (box.right > size.width + 0.01 || box.top < -0.01 || box.bottom > size.height + 0.01) _overflows = true;
      if (child is! _RenderHeadPin || _pinned != null) continue;
      // The end of the row, or its start when the row is narrower than the child.
      final double left = size.width > child.size.width ? size.width - child.size.width : 0;
      if (box.left > left + 0.01) {
        pd.offset = Offset(left, box.top);
        _pinned = child;
        _pinnedLeft = left;
      }
    }
  }

  /// What [child] is cut off at: the row, or for a part that comes before a
  /// child that was moved, the left edge of that child.
  Rect _clipFor(RenderObject child) {
    final RenderBox? pinned = _pinned;
    if (pinned != null && child != pinned) {
      for (RenderBox? before = firstChild; before != null && before != pinned; before = childAfter(before)) {
        if (before == child) return Rect.fromLTWH(0, 0, _pinnedLeft, size.height);
      }
    }
    return Offset.zero & size;
  }

  final LayerHandle<ClipRectLayer> _rowLayer = LayerHandle<ClipRectLayer>();
  final LayerHandle<ClipRectLayer> _beforeLayer = LayerHandle<ClipRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_overflows) {
      _rowLayer.layer = null;
      _beforeLayer.layer = null;
      defaultPaint(context, offset);
      return;
    }
    _rowLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      _paintParts,
      oldLayer: _rowLayer.layer,
    );
  }

  void _paintParts(PaintingContext context, Offset offset) {
    final RenderBox? pinned = _pinned;
    if (pinned == null) {
      _beforeLayer.layer = null;
      defaultPaint(context, offset);
      return;
    }
    // What comes after the child that was moved lies past the edge of the row.
    _beforeLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTWH(0, 0, _pinnedLeft, size.height),
      _paintBefore,
      oldLayer: _beforeLayer.layer,
    );
    context.paintChild(pinned, offset + (pinned.parentData! as KkFlexParentData).offset);
  }

  /// Paints the parts that come before the child that was moved.
  void _paintBefore(PaintingContext context, Offset offset) {
    for (RenderBox? child = firstChild; child != null && child != _pinned; child = childAfter(child)) {
      context.paintChild(child, offset + (child.parentData! as KkFlexParentData).offset);
    }
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => _overflows ? _clipFor(child) : null;

  @override
  void dispose() {
    _rowLayer.layer = null;
    _beforeLayer.layer = null;
    super.dispose();
  }
}

class _PanelBodyParentData extends ContainerBoxParentData<RenderBox> {}

/// Lays the panel body out and pins the spine (the optional second child)
/// over its left edge, as tall as the body.
///
/// With [drained] the content is painted without colour; the spine keeps its
/// own. A body whose height is fixed from outside, as in a panel that fills a
/// grid cell, cuts off what is painted outside it.
class _PanelBody extends MultiChildRenderObjectWidget {
  const _PanelBody({required this.spineWidth, required this.drained, super.children});

  final double spineWidth;
  final bool drained;

  @override
  _RenderPanelBody createRenderObject(BuildContext context) => _RenderPanelBody(spineWidth, drained: drained);

  @override
  void updateRenderObject(BuildContext context, _RenderPanelBody renderObject) {
    renderObject
      ..spineWidth = spineWidth
      ..drained = drained;
  }
}

class _RenderPanelBody extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PanelBodyParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PanelBodyParentData> {
  _RenderPanelBody(this._spineWidth, {required bool drained}) : _drained = drained;

  double _spineWidth;
  double get spineWidth => _spineWidth;
  set spineWidth(double value) {
    if (value == _spineWidth) return;
    _spineWidth = value;
    markNeedsLayout();
  }

  bool _drained;
  bool get drained => _drained;
  set drained(bool value) {
    if (value == _drained) return;
    final bool composited = alwaysNeedsCompositing;
    _drained = value;
    if (composited != alwaysNeedsCompositing) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  /// The greyscale filter is a layer of its own.
  @override
  bool get alwaysNeedsCompositing => _drained && firstChild != null;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PanelBodyParentData) child.parentData = _PanelBodyParentData();
  }

  @override
  double computeMinIntrinsicWidth(double height) => firstChild?.getMinIntrinsicWidth(height) ?? 0;

  @override
  double computeMaxIntrinsicWidth(double height) => firstChild?.getMaxIntrinsicWidth(height) ?? 0;

  @override
  double computeMinIntrinsicHeight(double width) => firstChild?.getMinIntrinsicHeight(width) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => firstChild?.getMaxIntrinsicHeight(width) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(firstChild?.getDryLayout(constraints) ?? Size.zero);

  /// The content's baseline; the spine is upright text and has none.
  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      firstChild?.getDryBaseline(constraints, baseline);

  @override
  void performLayout() {
    final RenderBox? content = firstChild;
    if (content == null) {
      size = constraints.smallest;
      return;
    }
    content.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(content.size);
    final RenderBox? spine = childAfter(content);
    spine?.layout(BoxConstraints.tightFor(width: _spineWidth, height: size.height));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToFirstActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  /// Whether the body is given its height. Content that is taller than a
  /// panel in a grid cell is then cut off at the body, the way the stylesheet
  /// clips the panels of a cell, and not painted over the frame and the
  /// gutter. A body that is as tall as its content has nothing to cut off.
  bool get _clips => constraints.hasTightHeight;

  final LayerHandle<ClipRectLayer> _clipLayer = LayerHandle<ClipRectLayer>();
  final LayerHandle<ColorFilterLayer> _drainLayer = LayerHandle<ColorFilterLayer>();

  void _paintChildren(PaintingContext context, Offset offset) {
    final RenderBox? content = firstChild;
    if (content == null) {
      _drainLayer.layer = null;
      return;
    }
    void paintContent(PaintingContext context, Offset offset) =>
        context.paintChild(content, offset + (content.parentData! as _PanelBodyParentData).offset);
    if (_drained) {
      _drainLayer.layer = context.pushColorFilter(offset, _greyscale, paintContent, oldLayer: _drainLayer.layer);
    } else {
      _drainLayer.layer = null;
      paintContent(context, offset);
    }
    final RenderBox? spine = childAfter(content);
    if (spine != null) context.paintChild(spine, offset + (spine.parentData! as _PanelBodyParentData).offset);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_clips && firstChild != null) {
      _clipLayer.layer = context.pushClipRect(
        needsCompositing,
        offset,
        Offset.zero & size,
        _paintChildren,
        oldLayer: _clipLayer.layer,
      );
    } else {
      _clipLayer.layer = null;
      _paintChildren(context, offset);
    }
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => _clips ? Offset.zero & size : null;

  @override
  void dispose() {
    _clipLayer.layer = null;
    _drainLayer.layer = null;
    super.dispose();
  }
}
