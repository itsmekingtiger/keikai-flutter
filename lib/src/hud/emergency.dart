import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../app/routes.dart';
import '../controls/control_style.dart';
import '../foundation/colors.dart';
import '../foundation/theme.dart';
import '../foundation/tokens.dart';
import '../layout/box.dart';
import '../layout/flex.dart';
import '../layout/layers.dart';
import '../motion/effects.dart';
import '../widgets/frame.dart';
import '../widgets/text.dart';
import 'fill_column.dart';

/// The full-screen alarm.
///
/// A deep red veil, running hazard bands and marquees at the top and bottom,
/// and in the middle a plate that strobes between the alert fill and its dark
/// phase once a second. Use it once per screen and only for a real alarm.
///
/// [inline] places it in the layout (at least 420px tall) instead of over the
/// whole screen; [showKkEmergency] pushes it on top of everything.
///
/// The plate is as large as its lines need. Where the alarm has less room
/// than that (a phone, a low window, large system text) nothing is cut: a
/// line wider than the plate is scaled down to its width, and a plate taller
/// than the room is scaled down as a whole, so the actions at its foot stay
/// on the screen.
class KkEmergency extends StatelessWidget {
  const KkEmergency({
    super.key,
    this.code,
    required this.cjk,
    this.en,
    this.sub,
    this.marquee,
    this.actions = const <Widget>[],
    this.inline = false,
    this.minHeight,
    this.squeeze = 0.8,
  });

  /// The mono line at the top of the plate, such as `E-4127 · SEC-04`.
  final String? code;

  /// The alarm in a few CJK characters, such as `緊急停止`.
  final String cjk;

  /// The alarm in Latin capitals.
  final String? en;

  /// One mono line of detail under the titles.
  final String? sub;

  /// The text of the two marquees. Defaults to the code, Latin line and sub
  /// line joined; an empty string hides them.
  final String? marquee;

  /// Buttons under the titles: acknowledge, silence. The language sets them
  /// black with alert ink. Plain text and icons among them take the plate's
  /// ink.
  final List<Widget> actions;

  /// The plate style of a button on the alarm plate: black plate, alert ink,
  /// the same on hover. Give it to each action:
  /// `KkButton(label: 'acknowledge', style: KkEmergency.actionStyle(context), …)`.
  static KkPlateStyle actionStyle(BuildContext context) {
    final KkColors c = KeikaiTheme.of(context).colors;
    return KkPlateStyle(
      edge: c.bg000,
      fill: c.bg000,
      ink: c.alert,
      hoverEdge: c.bg000,
      hoverFill: c.bg000,
      hoverInk: c.alert,
    );
  }

  /// Part of the layout rather than a full-screen overlay.
  final bool inline;

  /// Minimum height of the inline form. Defaults to 420.
  final double? minHeight;

  /// Horizontal compression of [cjk]; 1.0 turns it off.
  final double squeeze;

  /// A line of the plate at the size it is set in. One that is wider than the
  /// plate can be is scaled down to that width.
  static Widget _line(Widget child) => FittedBox(fit: BoxFit.scaleDown, child: child);

  /// A line of text on the plate. A screen reader has it from the label of
  /// the alarm, so it is not said a second time.
  static Widget _said(Widget text) => ExcludeSemantics(child: _line(text));

  @override
  Widget build(BuildContext context) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    final String? id = code;
    final String? latin = en;
    final String? detail = sub;
    final String ticker = marquee ?? <String>[?id, ?latin?.toUpperCase(), ?detail].join('  ///  ');
    final TextStyle tickerStyle = theme.type.mono(13, weight: FontWeight.w600, spacingEm: 0.08, color: c.ink);

    Widget band() => KkHazard(color: c.alert, background: c.bg000, running: true, height: m.space6);

    final Widget plate = KkStrobe(
      period: const Duration(seconds: 1),
      builder: (BuildContext context, bool lit) {
        final Color ink = lit ? c.onFill : c.ink;
        return CustomPaint(
          painter: _PlatePainter(
            fill: lit ? c.alert : c.alertDeep,
            gap: c.bg000,
            ring: c.alert,
            glow: c.glowAlert,
            gapWidth: m.stroke4,
            ringWidth: m.stroke2,
          ),
          child: KkBox(
            padding: EdgeInsets.fromLTRB(m.space12, m.space4, m.space12, m.space6),
            child: KkInk(
              color: ink,
              child: KkColumn(
                shrinkWrap: true,
                gap: m.space2,
                cross: KkCrossAlign.center,
                children: <Widget>[
                  if (id != null) _said(KkText.num(id, size: 13, weight: FontWeight.w600, spacing: 0.08, color: ink)),
                  _said(KkText.cjk(cjk, size: inline ? 88 : 120, color: ink, squeeze: squeeze)),
                  if (latin != null)
                    _said(KkText.en(latin, size: inline ? 24 : 30, weight: FontWeight.w800, spacing: 0.12, color: ink)),
                  if (detail != null)
                    _said(KkText.num(detail, size: 13, weight: FontWeight.w500, height: 1.4, color: ink)),
                  if (actions.isNotEmpty)
                    KkBox(
                      padding: EdgeInsets.only(top: m.space2),
                      child: _line(KkRow(shrinkWrap: true, gap: m.space2, children: actions)),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return Semantics(
      container: true,
      liveRegion: true,
      label: <String>[?id, cjk, ?latin, ?detail].join(', '),
      child: KkLayers(
        expand: !inline,
        alignment: Alignment.center,
        clip: Clip.hardEdge,
        children: <Widget>[
          KkPositioned.fill(child: KkBox(fill: kkFade(c.alertDeep, 0.72))),
          KkPositioned(left: 0, right: 0, top: m.space6, height: m.space6, child: band()),
          KkPositioned(left: 0, right: 0, bottom: m.space6, height: m.space6, child: band()),
          // The marquees run the alarm past the eye, twice and without end. A
          // screen reader has it from the label.
          if (ticker.isNotEmpty) ...<Widget>[
            KkPositioned(
              left: 0,
              right: 0,
              top: m.space12 + m.space2,
              child: ExcludeSemantics(child: KkMarquee(ticker, style: tickerStyle)),
            ),
            KkPositioned(
              left: 0,
              right: 0,
              bottom: m.space12 + m.space2,
              child: ExcludeSemantics(child: KkMarquee(ticker, style: tickerStyle, reverse: true)),
            ),
          ],
          // Full width; as tall as the screen when it covers it, else as tall
          // as the plate needs (420 at least). The plate sits in the middle.
          KkFillColumn(
            body: KkBox(
              minHeight: inline ? (minHeight ?? 420) : 0,
              padding: EdgeInsets.all(m.space4),
              child: _KkPlateFit(child: plate),
            ),
          ),
        ],
      ),
    );
  }
}

/// Puts the plate in the middle of the room the alarm has.
///
/// The plate is laid out at up to the width of the room and at the height its
/// lines need. One that is taller than the room is scaled down as a whole
/// until it fits.
class _KkPlateFit extends SingleChildRenderObjectWidget {
  const _KkPlateFit({required Widget super.child});

  @override
  _RenderKkPlateFit createRenderObject(BuildContext context) => _RenderKkPlateFit();
}

class _RenderKkPlateFit extends RenderProxyBox {
  /// How much the plate is scaled, and where its top left corner then is.
  double _scale = 1;
  Offset _origin = Offset.zero;

  /// What the plate is given: the width of the room at most, any height.
  static BoxConstraints _forPlate(BoxConstraints constraints) => BoxConstraints(maxWidth: constraints.maxWidth);

  /// The scale at which a plate of [plate] size fits the height of the room.
  static double _scaleFor(Size plate, BoxConstraints constraints) =>
      plate.height > constraints.maxHeight ? constraints.maxHeight / plate.height : 1.0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final RenderBox? c = child;
    if (c == null) return constraints.smallest;
    final Size plate = c.getDryLayout(_forPlate(constraints));
    return constraints.constrain(plate * _scaleFor(plate, constraints));
  }

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) {
    final RenderBox? c = child;
    if (c == null) return null;
    final BoxConstraints given = _forPlate(constraints);
    final double? d = c.getDryBaseline(given, baseline);
    if (d == null) return null;
    final Size plate = c.getDryLayout(given);
    final double scale = _scaleFor(plate, constraints);
    return (constraints.constrain(plate * scale).height - plate.height * scale) / 2 + d * scale;
  }

  @override
  void performLayout() {
    final RenderBox? c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_forPlate(constraints), parentUsesSize: true);
    _scale = _scaleFor(c.size, constraints);
    final Size scaled = c.size * _scale;
    size = constraints.constrain(scaled);
    _origin = Offset((size.width - scaled.width) / 2, (size.height - scaled.height) / 2);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final double? d = child?.getDistanceToActualBaseline(baseline);
    return d == null ? null : _origin.dy + d * _scale;
  }

  Matrix4 get _transform => Matrix4.translationValues(_origin.dx, _origin.dy, 0)..scaleByDouble(_scale, _scale, 1, 1);

  /// A room without any height leaves nothing of the plate.
  @override
  bool paintsChild(RenderBox child) => _scale > 0;

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (paintsChild(child)) {
      transform.multiply(_transform);
    } else {
      transform.setZero();
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_scale <= 0) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) => super.hitTestChildren(result, position: transformed),
    );
  }

  final LayerHandle<TransformLayer> _layer = LayerHandle<TransformLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    final RenderBox? c = child;
    if (c == null || _scale <= 0) {
      _layer.layer = null;
    } else if (_scale == 1) {
      // Nothing to scale: the plate is painted as it is, without a layer.
      _layer.layer = null;
      context.paintChild(c, offset + _origin);
    } else {
      _layer.layer = context.pushTransform(needsCompositing, offset, _transform, super.paint, oldLayer: _layer.layer);
    }
  }

  @override
  void dispose() {
    _layer.layer = null;
    super.dispose();
  }
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter({
    required this.fill,
    required this.gap,
    required this.ring,
    required this.glow,
    required this.gapWidth,
    required this.ringWidth,
  });

  final Color fill;
  final Color gap;
  final Color ring;
  final KkGlow glow;
  final double gapWidth;
  final double ringWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    if (rect.isEmpty) return;
    // From the outside in: the halo, a 2px alert ring, a 4px black gap, the plate.
    canvas.drawRect(
      rect,
      Paint()
        ..color = kkFade(glow.color, glow.alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.outer, glow.blur / 2),
    );
    canvas.drawRect(rect.inflate(gapWidth + ringWidth), Paint()..color = ring);
    canvas.drawRect(rect.inflate(gapWidth), Paint()..color = gap);
    canvas.drawRect(rect, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_PlatePainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.gap != gap ||
      oldDelegate.ring != ring ||
      oldDelegate.glow != glow ||
      oldDelegate.gapWidth != gapWidth ||
      oldDelegate.ringWidth != ringWidth;
}

/// Pushes a [KkEmergency] over everything, including dialogs and sheets.
///
/// Tapping outside the plate never closes it. With [dismissible] true the
/// Escape key and the system back gesture close it; otherwise only an action
/// can, by popping the route. Buttons on the plate are black with alert ink:
///
/// ```dart
/// final KkColors c = context.kk.colors;
/// showKkEmergency<void>(
///   context,
///   cjk: '緊急停止',
///   en: 'emergency stop',
///   actions: (BuildContext context) => <Widget>[
///     KkButton(
///       label: 'acknowledge',
///       style: KkPlateStyle(edge: c.bg000, fill: c.bg000, ink: c.alert),
///       onPressed: () => Navigator.of(context).pop(),
///     ),
///   ],
/// );
/// ```
Future<T?> showKkEmergency<T>(
  BuildContext context, {
  String? code,
  required String cjk,
  String? en,
  String? sub,
  String? marquee,
  List<Widget> Function(BuildContext context)? actions,
  bool dismissible = false,
  bool useRootNavigator = true,
  double squeeze = 0.8,
  RouteSettings? settings,
}) {
  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    KkPopupRoute<T>(
      dismissible: dismissible,
      label: 'Alarm',
      duration: Duration.zero,
      settings: settings,
      builder: (BuildContext context, Animation<double> animation) => PopScope<T>(
        canPop: dismissible,
        child: KkEmergency(
          code: code,
          cjk: cjk,
          en: en,
          sub: sub,
          marquee: marquee,
          actions: actions?.call(context) ?? const <Widget>[],
          squeeze: squeeze,
        ),
      ),
    ),
  );
}
