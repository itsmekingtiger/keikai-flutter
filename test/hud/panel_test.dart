import 'dart:typed_data';
import 'dart:ui' as ui show Image;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../support/harness.dart';

const Key _body = ValueKey<String>('body');
const Key _shot = ValueKey<String>('shot');

Widget _content([double height = 40]) => KkBox(key: _body, height: height);

/// Logs when its State is made and thrown away.
class _Probe extends StatefulWidget {
  const _Probe(this.log);

  final List<String> log;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.log.add('init');
  }

  @override
  void dispose() {
    widget.log.add('dispose');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const KkBox(height: 20);
}

/// Reads what the repaint boundary [_shot] painted: the result gives the
/// colour at a point of the screen.
Future<Color Function(Offset at)> _shoot(WidgetTester tester) async {
  final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
  late ByteData bytes;
  late int width;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    width = image.width;
    bytes = (await image.toByteData())!;
    image.dispose();
  });
  return (Offset at) {
    final Offset local = boundary.globalToLocal(at);
    // Bytes are red, green, blue, alpha.
    final int i = (local.dy.floor() * width + local.dx.floor()) * 4;
    return Color.fromARGB(bytes.getUint8(i + 3), bytes.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
  };
}

void main() {
  setUpAll(loadKkFonts);

  group('KkPanel layout', () {
    testWidgets('head band is 32px, body is padded by 16, border takes 1px', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 400,
          child: KkPanel(code: 'SEC-01', cjk: '電源系統', en: 'power', meta: '14:02:31Z', child: _content()),
        ),
      );
      final Rect panel = tester.getRect(find.byType(KkPanel));
      final Rect body = tester.getRect(find.byKey(_body));
      expect(panel.width, 400);
      // 1 border + 32 head + 16 padding.
      expect(body.top - panel.top, 1 + 32 + 16);
      expect(body.left - panel.left, 1 + 16);
      expect(panel.right - body.right, 1 + 16);
      // Content height: 1 + 32 + 16 + 40 + 16 + 1.
      expect(panel.height, 106);
      expect(find.text('SEC-01'), findsOneWidget);
      expect(find.text('電源系統'), findsOneWidget);
      expect(find.text('POWER'), findsOneWidget);
      expect(find.text('14:02:31Z'), findsOneWidget);
    });

    testWidgets('fills a fixed height and gives the rest to the body', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkBox(
          width: 300,
          height: 200,
          child: KkPanel(cjk: '冷却', en: 'cooling', flush: true, child: KkBox(key: _body)),
        ),
      );
      expect(tester.getSize(find.byType(KkPanel)), const Size(300, 200));
      // 200 - 2 borders - 32 head.
      expect(tester.getSize(find.byKey(_body)), const Size(298, 166));
    });

    testWidgets('flush removes the padding; padding overrides it', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '冷却', flush: true, child: _content()),
        ),
      );
      Rect panel = tester.getRect(find.byType(KkPanel));
      Rect body = tester.getRect(find.byKey(_body));
      expect(body.left - panel.left, 1);
      expect(body.top - panel.top, 33);

      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '冷却', padding: const EdgeInsets.all(4), child: _content()),
        ),
      );
      panel = tester.getRect(find.byType(KkPanel));
      body = tester.getRect(find.byKey(_body));
      expect(body.left - panel.left, 5);
      expect(body.top - panel.top, 37);
    });

    testWidgets('spine takes a 24px column and is as tall as the body', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkBox(
          width: 300,
          height: 200,
          child: KkPanel(cjk: '接続状態', spine: '第三管区', child: KkBox(key: _body)),
        ),
      );
      final Rect panel = tester.getRect(find.byType(KkPanel));
      final Rect body = tester.getRect(find.byKey(_body));
      final Rect spine = tester.getRect(find.byType(KkTate));
      expect(body.left - panel.left, 1 + 24 + 16);
      // The glyph column is 22 wide inside the 24px spine (1px rule at its right).
      expect(spine.left, panel.left + 1);
      expect(spine.width, 22);
      expect(spine.top, panel.top + 33 + 12);
      expect(find.byType(KkTate), findsOneWidget);
    });

    testWidgets('is as wide as its content when the width is not limited', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkRow(
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkPanel(code: 'SEC-01', cjk: '電源', child: KkBox(key: _body, width: 320, height: 20)),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      // 320 body + 2×16 padding + 2 borders.
      expect(tester.getSize(find.byType(KkPanel)).width, 354);
    });

    testWidgets('free width, fixed height: a body sized by its height gives the panel its width', (
      WidgetTester tester,
    ) async {
      await pumpKk(
        tester,
        const KkRow(
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkBox(
              height: 214,
              child: KkPanel(
                code: 'CAM-01',
                cjk: '映像',
                flush: true,
                child: AspectRatio(aspectRatio: 2, child: KkBox(key: _body)),
              ),
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      // 214 - 2 borders - 32 head, and twice as wide.
      expect(tester.getSize(find.byKey(_body)), const Size(360, 180));
      expect(tester.getSize(find.byType(KkPanel)), const Size(362, 214));
    });

    testWidgets('a long title is clipped, not overflowed', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 180,
          child: KkPanel(
            code: 'SEC-04',
            cjk: '冷却水圧低下警報',
            en: 'coolant pressure low alarm',
            meta: 'E-4127',
            level: KkLevel.critical,
            collapsible: true,
            child: _content(),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(KkPanel)).width, 180);
    });

    testWidgets('a head too narrow for its parts cuts them off at its edge', (WidgetTester tester) async {
      const KkColors c = KkColors.standby;
      // What is painted beside the panel, level with its head.
      Future<List<Color>> beside(KkPanel panel) async {
        await pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: KkBox(
              width: 400,
              height: 120,
              fill: c.bg000,
              alignment: Alignment.topLeft,
              child: KkBox(width: 168, child: panel),
            ),
          ),
        );
        final Rect rect = tester.getRect(find.byType(KkPanel));
        final Color Function(Offset at) seen = await _shoot(tester);
        return <Color>[
          for (double y = rect.top; y < rect.top + 34; y++)
            for (double x = rect.right; x < 400; x++) seen(Offset(x, y)),
        ];
      }

      for (final KkPanelVariant variant in KkPanelVariant.values) {
        for (final KkLevel? level in <KkLevel?>[null, KkLevel.critical]) {
          final List<Color> full = await beside(
            KkPanel(
              code: 'SEC-04',
              cjk: '冷却',
              en: 'coolant',
              meta: '14:02:31Z',
              variant: variant,
              level: level,
              collapsible: true,
              child: _content(),
            ),
          );
          // Code, meta, toggle and hazard keep their widths: 78 + 79 + 32 (+ 48) in 166. The toggle keeps
          // the end of the band, and the hazard is laid out past it.
          final Rect toggle = tester.getRect(find.bySemanticsLabel('Collapse panel'));
          expect((toggle.left, toggle.right), (135, 167), reason: '$variant, $level');
          if (level == KkLevel.critical) expect(tester.getRect(find.byType(KkHazard)).left, greaterThanOrEqualTo(167));
          // The same frame and glow around a head with room to spare.
          final List<Color> bare = await beside(
            KkPanel(code: 'SEC-04', variant: variant, level: level, child: _content()),
          );
          int spilled = 0;
          for (int i = 0; i < full.length; i++) {
            if (full[i] != bare[i]) spilled++;
          }
          expect(spilled, 0, reason: 'pixels of the head beside a $variant panel at $level');
        }
      }
    });

    testWidgets('a head too narrow for its parts keeps its toggle in the band', (WidgetTester tester) async {
      const KkColors c = KkColors.standby;
      final List<bool> calls = <bool>[];
      Future<void> pump(double width, {KkPanelVariant variant = KkPanelVariant.standard, bool bare = false}) {
        return pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: KkBox(
              width: 400,
              height: 120,
              fill: c.bg000,
              alignment: Alignment.topLeft,
              child: KkBox(
                width: width,
                child: KkPanel(
                  code: bare ? null : 'SEC-04',
                  cjk: bare ? null : '冷却',
                  en: bare ? null : 'coolant',
                  meta: bare ? null : '14:02:31Z',
                  variant: variant,
                  collapsible: true,
                  onToggle: calls.add,
                  child: _content(),
                ),
              ),
            ),
          ),
        );
      }

      Rect toggle() => tester.getRect(find.byType(KkPressable));
      Rect code() => tester.getRect(find.ancestor(of: find.text('SEC-04'), matching: find.byType(KkSurface)).first);
      Rect meta() => tester.getRect(find.text('14:02:31Z'));

      // With room for everything the toggle follows the meta, 8px after its
      // text, and ends the band.
      await pump(320);
      expect(toggle().left, closeTo(meta().right + 8, 1e-6));
      expect(toggle().right, closeTo(319, 1e-6));
      expect(toggle().width, 32);

      // Code, meta and toggle are 78 + 79 + 32 wide. In a band of 148 the
      // toggle is not pushed out: it keeps the last 32px.
      for (final KkPanelVariant variant in KkPanelVariant.values) {
        await pump(150, variant: variant);
        expect((toggle().left, toggle().right), (117, 149), reason: '$variant');
        // The code block and the meta are where they would be, at their widths.
        expect(code().left, 1);
        expect(code().width, closeTo(78, 0.5));
        expect(meta().left, closeTo(code().right + 12, 1e-6));
        expect(meta().right, greaterThan(toggle().left), reason: 'the meta reaches under the toggle');
        final Color Function(Offset at) seen = await _shoot(tester);
        final List<Color> narrow = <Color>[
          for (double y = 1; y < 33; y++)
            for (double x = 117; x < 149; x++) seen(Offset(x, y)),
        ];
        // The meta ends where the toggle begins: the toggle looks as it does
        // in a head that has nothing else in it.
        await pump(150, variant: variant, bare: true);
        expect((toggle().left, toggle().right), (117, 149));
        final Color Function(Offset at) alone = await _shoot(tester);
        int differing = 0;
        for (double y = 1; y < 33; y++) {
          for (double x = 117; x < 149; x++) {
            if (alone(Offset(x, y)) != narrow[((y - 1) * 32 + (x - 117)).toInt()]) differing++;
          }
        }
        expect(differing, 0, reason: 'pixels of the meta under the toggle of a $variant panel');
      }

      // It takes the pointer there, and the keyboard focus with a ring in sight.
      await pump(150);
      await tester.tap(find.byType(KkPressable));
      await tester.pump();
      expect(calls, <bool>[true]);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(tester.widget<KkFocusRing>(find.byType(KkFocusRing)).visible, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls, <bool>[true, false]);

      // A band narrower than the toggle shows the start of it.
      await pump(22);
      expect(tester.takeException(), isNull);
      expect(toggle().left, 1);
    });

    testWidgets('the hazard strip of a narrow head is cut off before its toggle is moved', (WidgetTester tester) async {
      Future<void> pump(double width) {
        return pumpKk(
          tester,
          KkBox(
            width: width,
            child: KkPanel(
              code: 'SEC-04',
              cjk: '冷却',
              meta: '14:02:31Z',
              level: KkLevel.critical,
              collapsible: true,
              child: _content(),
            ),
          ),
        );
      }

      Rect toggle() => tester.getRect(find.byType(KkPressable));
      Rect hazard() => tester.getRect(find.byType(KkHazard));
      Rect meta() => tester.getRect(find.text('14:02:31Z'));

      // 78 + 79 + 32 + 48 = 237: all of it fits in a band of 238.
      await pump(240);
      expect(toggle(), rectMoreOrLessEquals(const Rect.fromLTRB(159, 1, 191, 33), epsilon: 1e-6));
      expect(hazard(), rectMoreOrLessEquals(const Rect.fromLTRB(191, 1, 239, 33), epsilon: 1e-6));
      // Room for the toggle, not for all of the strip: the toggle stays after
      // the meta and the strip loses its end.
      await pump(202);
      expect(toggle().left, closeTo(meta().right + 8, 1e-6));
      expect(toggle().right, lessThan(201));
      expect(hazard().left, closeTo(toggle().right, 1e-6));
      expect(hazard().right, greaterThan(201));
      // No room for the toggle either: it keeps the end of the band, and the
      // strip is past it.
      await pump(180);
      expect((toggle().left, toggle().right), (147, 179));
      expect(meta().right, greaterThan(toggle().left));
      expect(hazard().left, greaterThanOrEqualTo(179));
    });

    testWidgets('a panel of fixed height cuts its body off inside the frame', (WidgetTester tester) async {
      const KkColors c = KkColors.standby;
      const Color marker = Color(0xFF00FF00);
      // Eight rows of 30px in a body that is 70px tall.
      Future<Color Function(Offset at)> shoot({double? height, KkLevel? level, String? spine}) async {
        await pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: KkBox(
              width: 400,
              height: 400,
              fill: c.bg000,
              alignment: Alignment.topLeft,
              child: KkBox(
                width: 400,
                height: height,
                child: KkPanel(
                  code: 'SEC-01',
                  cjk: '記録',
                  level: level,
                  spine: spine,
                  brackets: false,
                  child: KkColumn(
                    shrinkWrap: true,
                    children: <Widget>[for (int i = 0; i < 8; i++) const KkBox(height: 30, fill: marker)],
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        return _shoot(tester);
      }

      for (final KkLevel? level in <KkLevel?>[null, KkLevel.offline]) {
        for (final String? spine in <String?>[null, '記録']) {
          final Color Function(Offset at) seen = await shoot(height: 104, level: level, spine: spine);
          final Rect panel = tester.getRect(find.byType(KkPanel));
          expect(panel.height, 104);
          final String where = 'level $level, spine $spine';
          // The rows show down to the border and stop there.
          final bool grey = level == KkLevel.offline;
          expect(seen(Offset(200, panel.bottom - 2)), grey ? isNot(c.bg100) : marker, reason: where);
          expect(seen(Offset(200, panel.bottom - 1)), grey ? c.offline : c.line, reason: where);
          for (double y = panel.bottom; y < 400; y++) {
            expect(seen(Offset(200, y)), c.bg000, reason: '$where, ${y - panel.bottom}px below the panel');
          }
        }
      }

      // A panel that is as tall as its content has nothing to cut off.
      final Color Function(Offset at) free = await shoot();
      final Rect panel = tester.getRect(find.byType(KkPanel));
      expect(panel.height, 1 + 32 + 16 + 240 + 16 + 1);
      expect(free(Offset(200, panel.bottom - 18)), marker);
    });

    testWidgets('only a panel of fixed height clips what its body paints outside itself', (WidgetTester tester) async {
      const KkColors c = KkColors.standby;
      const Color marker = Color(0xFF00FF00);
      Future<Color> below({double? height}) async {
        await pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: KkBox(
              width: 400,
              height: 400,
              fill: c.bg000,
              alignment: Alignment.topLeft,
              child: KkBox(
                width: 400,
                height: height,
                child: KkPanel(
                  cjk: '記録',
                  flush: true,
                  // A mark that is painted 60px below the place it is laid out in.
                  child: Transform.translate(
                    offset: const Offset(0, 60),
                    child: const KkBox(key: _body, height: 40, fill: marker),
                  ),
                ),
              ),
            ),
          ),
        );
        final Rect panel = tester.getRect(find.byType(KkPanel));
        expect(panel.height, 1 + 32 + 40 + 1);
        // The mark is painted from 19px to 59px below the panel.
        final Color Function(Offset at) seen = await _shoot(tester);
        return seen(Offset(200, panel.bottom + 40));
      }

      expect(await below(), marker, reason: 'as tall as its content: nothing is cut off');
      expect(await below(height: 74), c.bg000, reason: 'fixed height: cut off at the body');
    });

    testWidgets('survives being tiny', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 20,
          height: 10,
          child: KkPanel(code: 'A', cjk: '電', en: 'p', meta: 'm', spine: '第', collapsible: true, child: _content()),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('scrollBody scrolls content taller than a fixed panel', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          height: 120,
          child: KkPanel(cjk: '記録', scrollBody: true, child: _content(400)),
        ),
      );
      expect(tester.takeException(), isNull);
      final double before = tester.getTopLeft(find.byKey(_body)).dy;
      await tester.dragFrom(tester.getTopLeft(find.byKey(_body)) + const Offset(20, 20), const Offset(0, -80));
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(_body)).dy, before - 80);
    });
  });

  group('KkPanel looks', () {
    testWidgets('critical runs a hazard strip in the head; other levels do not', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '冷却水圧', level: KkLevel.critical, child: _content()),
        ),
      );
      final KkHazard hazard = tester.widget(find.byType(KkHazard));
      expect(hazard.running, isTrue);
      expect(hazard.width, 48);
      expect(hazard.color, KkColors.standby.onFill);

      for (final KkLevel level in <KkLevel>[KkLevel.nominal, KkLevel.caution, KkLevel.offline]) {
        await pumpKk(
          tester,
          KkBox(
            width: 300,
            child: KkPanel(cjk: '冷却', level: level, child: _content()),
          ),
        );
        expect(find.byType(KkHazard), findsNothing, reason: '$level');
      }
    });

    testWidgets('offline drains the body of colour, and no other level does', (WidgetTester tester) async {
      const KkColors c = KkColors.standby;
      for (final KkLevel? level in <KkLevel?>[null, ...KkLevel.values]) {
        await pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: KkBox(
              width: 300,
              child: KkPanel(
                cjk: '中継局',
                level: level,
                spine: '第三',
                frameColor: c.signal,
                child: KkBox(key: _body, height: 40, fill: c.signal),
              ),
            ),
          ),
        );
        final Color Function(Offset at) seen = await _shoot(tester);
        final Color body = seen(tester.getCenter(find.byKey(_body)));
        if (level == KkLevel.offline) {
          // Signal orange at its own brightness: 0.2126 r + 0.7152 g + 0.0722 b.
          expect((body.r * 255).round(), closeTo(143, 2));
          expect(body.g, body.r);
          expect(body.b, body.r);
        } else {
          expect(body, c.signal, reason: '$level');
        }
        // The spine is not part of the body: its glyphs keep the frame colour.
        final Rect spine = tester.getRect(find.byType(KkTate));
        bool orange = false;
        for (double y = spine.top; y < spine.bottom; y++) {
          for (double x = spine.left; x < spine.right; x++) {
            orange = orange || seen(Offset(x, y)) == c.signal;
          }
        }
        expect(orange, isTrue, reason: 'spine at $level');
      }
    });

    testWidgets('status tags in the head take the ink of the band', (WidgetTester tester) async {
      const KkColors c = KkColors.standby;
      // The text colour, the border and the fill of the tag that says [word].
      ({Color ink, Color edge, Color? fill}) tag(String word) {
        final KkBox box = tester.widget<KkBox>(find.ancestor(of: find.text(word), matching: find.byType(KkBox)).first);
        return (
          ink: tester.widget<Text>(find.text(word)).style!.color!,
          edge: box.decoration!.edges.top.color,
          fill: box.decoration!.fill,
        );
      }

      Future<void> pump({KkPanelVariant variant = KkPanelVariant.standard, KkLevel? level, Color? frameColor}) {
        return pumpKk(
          tester,
          KkBox(
            width: 640,
            child: KkPanel(
              code: 'SEC-01',
              cjk: '記録',
              variant: variant,
              level: level,
              frameColor: frameColor,
              trailing: <Widget>[
                const KkStatusTag('live'),
                const KkStatusTag('rec', variant: KkStatusTagVariant.solid),
                const KkStatusTag.status(KkLevel.caution, showCjk: false),
                const KkStatusTag('hold', level: KkLevel.nominal, variant: KkStatusTagVariant.solid),
                KkStatusTag('own', color: c.series2),
                KkStatusTag('mine', variant: KkStatusTagVariant.solid, onColor: c.ink),
              ],
              child: _content(),
            ),
          ),
        );
      }

      // On the filled band the level colours would vanish or clash: an outline
      // tag is written in the on-fill ink, a solid one is a ground plate with
      // text in the frame colour.
      for (final KkPanelVariant variant in <KkPanelVariant>[KkPanelVariant.standard, KkPanelVariant.active]) {
        await pump(variant: variant);
        expect(tag('LIVE'), (ink: c.onFill, edge: c.onFill, fill: null), reason: '$variant');
        expect(tag('REC'), (ink: c.signal, edge: c.bg000, fill: c.bg000), reason: '$variant');
        expect(tag('CAUTION'), (ink: c.onFill, edge: c.onFill, fill: null), reason: '$variant');
        expect(tag('HOLD'), (ink: c.signal, edge: c.bg000, fill: c.bg000), reason: '$variant');
        // The status icon is written in the same ink as the word.
        for (final KkGlyph glyph in tester.widgetList<KkGlyph>(find.byType(KkGlyph))) {
          expect(glyph.color, isIn(<Color>[c.onFill, c.signal]), reason: '$variant');
        }
        // A tag that was given colours keeps them.
        expect(tag('OWN'), (ink: c.series2, edge: c.series2, fill: null));
        expect(tag('MINE'), (ink: c.ink, edge: c.signal, fill: c.signal));
      }

      await pump(level: KkLevel.critical);
      expect(tag('LIVE'), (ink: c.onFill, edge: c.onFill, fill: null));
      expect(tag('REC'), (ink: c.alert, edge: c.bg000, fill: c.bg000));
      await pump(frameColor: c.series2);
      expect(tag('REC'), (ink: c.series2, edge: c.bg000, fill: c.bg000));

      // On the quiet band a tag keeps its level colour, and a solid one is a
      // ground plate there too.
      await pump(variant: KkPanelVariant.quiet);
      expect(tag('LIVE'), (ink: c.signal, edge: c.signal, fill: null));
      expect(tag('CAUTION'), (ink: c.caution, edge: c.caution, fill: null));
      expect(tag('REC'), (ink: c.signal, edge: c.bg000, fill: c.bg000));
      expect(tag('HOLD'), (ink: c.nominal, edge: c.bg000, fill: c.bg000));
      expect(tag('OWN'), (ink: c.series2, edge: c.series2, fill: null));
      expect(tag('MINE'), (ink: c.ink, edge: c.signal, fill: c.signal));
    });

    testWidgets('a status tag in the head keeps everything but its colours', (WidgetTester tester) async {
      const Key keyed = ValueKey<String>('keyed');
      Future<void> pump({required bool head}) {
        const List<Widget> tags = <Widget>[
          KkStatusTag('rec', key: keyed, cjk: '録画', icon: KkIcons.bolt, size: KkStatusTagSize.lg),
          KkStatusTag('raw', level: KkLevel.caution, glyph: false),
          KkStatusTag.status(KkLevel.nominal, variant: KkStatusTagVariant.solid, showCjk: false),
          KkStatusTag.status(KkLevel.offline, glyph: false),
        ];
        return pumpKk(
          tester,
          KkBox(
            width: 720,
            child: KkPanel(
              cjk: '記録',
              trailing: head ? tags : const <Widget>[],
              child: head ? null : const KkRow(gap: 8, children: tags),
            ),
          ),
        );
      }

      // What can be seen of the tags: their sizes, words, icons and status icons.
      List<Object?> seen() {
        final List<Object?> all = <Object?>[];
        for (final Element tag in find.byType(KkStatusTag).evaluate()) {
          Iterable<T> inTag<T extends Widget>() =>
              tester.widgetList<T>(find.descendant(of: find.byWidget(tag.widget), matching: find.byType(T)));
          all
            ..add(tag.size)
            ..addAll(inTag<Text>().map((Text text) => text.data))
            ..addAll(inTag<KkIcon>().map((KkIcon icon) => icon.icon))
            ..addAll(inTag<KkGlyph>().map((KkGlyph glyph) => glyph.level));
        }
        return all;
      }

      await pump(head: false);
      final List<Object?> inBody = seen();
      expect(inBody.whereType<String>(), <String>['REC', '録画', 'RAW', 'NOMINAL', 'OFFLINE', '断線']);
      expect(inBody.whereType<KkIconData>(), <KkIconData>[KkIcons.bolt]);
      expect(inBody.whereType<KkLevel>(), <KkLevel>[KkLevel.nominal]);
      await pump(head: true);
      expect(seen(), inBody);
      expect(find.byKey(keyed), findsOneWidget);
    });

    testWidgets('frame colours follow variant, level and theme', (WidgetTester tester) async {
      KkDecoration frameOf() {
        final KkBox box = tester.widget<KkBox>(
          find.descendant(of: find.byType(KkPanel), matching: find.byType(KkBox)).first,
        );
        return box.decoration!;
      }

      Future<void> pump(KkPanel panel, {KkCondition condition = KkCondition.standby}) =>
          pumpKk(tester, KkBox(width: 300, child: panel), condition: condition);

      const KkColors s = KkColors.standby;
      await pump(KkPanel(cjk: '電源', child: _content()));
      expect(frameOf().fill, s.bg100);
      expect(frameOf().edges.top.color, s.line);
      expect(frameOf().brackets!.color, s.signal);
      expect(frameOf().brackets!.length, 12);
      expect(frameOf().brackets!.width, 2);
      expect(frameOf().glow, isNull);

      await pump(KkPanel(cjk: '電源', variant: KkPanelVariant.active, child: _content()));
      expect(frameOf().edges.top.color, s.signal);
      expect(frameOf().glow, s.glowSignal);

      await pump(KkPanel(cjk: '電源', level: KkLevel.critical, variant: KkPanelVariant.active, child: _content()));
      expect(frameOf().edges.top.color, s.alert);
      expect(frameOf().brackets!.color, s.alert);
      expect(frameOf().glow, s.glowAlert);

      await pump(KkPanel(cjk: '電源', level: KkLevel.offline, child: _content()));
      expect(frameOf().edges.top.color, s.offline);
      expect(frameOf().edges.top.dashed, isTrue);
      expect(frameOf().brackets!.color, s.offline);

      await pump(KkPanel(cjk: '電源', child: _content()), condition: KkCondition.alert);
      const KkColors a = KkColors.alertTheme;
      expect(frameOf().fill, a.bg100);
      expect(frameOf().edges.top.color, a.line);
      expect(frameOf().brackets!.color, a.signal);

      await pump(KkPanel(cjk: '電源', brackets: false, frameColor: s.series2, child: _content()));
      expect(frameOf().brackets, isNull);
    });
  });

  group('KkPanel keeps what is in its body', () {
    testWidgets('through every level, offline and back included', (WidgetTester tester) async {
      final List<String> log = <String>[];
      for (final KkLevel? level in <KkLevel?>[null, ...KkLevel.values, null, KkLevel.offline, KkLevel.critical]) {
        await pumpKk(
          tester,
          KkBox(
            width: 300,
            child: KkPanel(cjk: '記録', spine: '記録', level: level, child: _Probe(log)),
          ),
        );
        expect(log, <String>['init'], reason: 'after the level turned $level');
      }
    });

    testWidgets('through every variant', (WidgetTester tester) async {
      final List<String> log = <String>[];
      for (final KkPanelVariant variant in <KkPanelVariant>[...KkPanelVariant.values, KkPanelVariant.standard]) {
        await pumpKk(
          tester,
          KkBox(
            width: 300,
            child: KkPanel(cjk: '記録', variant: variant, level: KkLevel.offline, child: _Probe(log)),
          ),
        );
        expect(log, <String>['init'], reason: 'after the variant turned $variant');
      }
    });

    testWidgets('a collapsed panel stays collapsed when its level and variant change', (WidgetTester tester) async {
      Widget panel(KkLevel? level, KkPanelVariant variant) => KkBox(
        width: 300,
        child: KkPanel(cjk: '補助電源', collapsible: true, level: level, variant: variant, child: _content()),
      );
      await pumpKk(tester, panel(null, KkPanelVariant.standard));
      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      for (final KkLevel? level in <KkLevel?>[KkLevel.offline, KkLevel.critical, null]) {
        for (final KkPanelVariant variant in KkPanelVariant.values) {
          await pumpKk(tester, panel(level, variant));
          expect(find.bySemanticsLabel('Expand panel'), findsOneWidget, reason: '$level, $variant');
          expect(tester.getSize(find.byType(KkPanel)).height, 34, reason: '$level, $variant');
        }
      }
    });

    testWidgets('a scrolled body stays where it was when the level turns offline', (WidgetTester tester) async {
      Widget panel(KkLevel? level) => KkBox(
        width: 300,
        height: 160,
        child: KkPanel(cjk: '記録', scrollBody: true, level: level, child: _content(640)),
      );
      await pumpKk(tester, panel(null));
      final double top = tester.getTopLeft(find.byKey(_body)).dy;
      await tester.dragFrom(tester.getCenter(find.byType(KkScroll)), const Offset(0, -200));
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(_body)).dy, top - 200);
      for (final KkLevel? level in <KkLevel?>[KkLevel.offline, null, KkLevel.critical, KkLevel.offline]) {
        await pumpKk(tester, panel(level));
        expect(tester.getTopLeft(find.byKey(_body)).dy, top - 200, reason: 'after the level turned $level');
      }
    });
  });

  group('KkPanel collapse', () {
    testWidgets('the toggle hides the body and reports the new state', (WidgetTester tester) async {
      final List<bool> calls = <bool>[];
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '補助電源', spine: '補助', collapsible: true, onToggle: calls.add, child: _content()),
        ),
      );
      expect(find.byKey(_body), findsOneWidget);
      expect(find.bySemanticsLabel('Collapse panel'), findsOneWidget);
      final double open = tester.getSize(find.byType(KkPanel)).height;

      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      expect(calls, <bool>[true]);
      expect(find.byKey(_body), findsNothing);
      expect(find.byType(KkTate), findsNothing);
      // Only the border and the head are left.
      expect(tester.getSize(find.byType(KkPanel)).height, 34);

      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      expect(calls, <bool>[true, false]);
      expect(find.byKey(_body), findsOneWidget);
      expect(tester.getSize(find.byType(KkPanel)).height, open);
    });

    testWidgets('starts collapsed with initiallyCollapsed', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '排気', collapsible: true, initiallyCollapsed: true, child: _content()),
        ),
      );
      expect(find.byKey(_body), findsNothing);
      expect(find.bySemanticsLabel('Expand panel'), findsOneWidget);
    });

    testWidgets('a controlled panel only changes when its parent says so', (WidgetTester tester) async {
      bool collapsed = false;
      final List<bool> calls = <bool>[];
      late StateSetter rebuild;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkBox(
              width: 300,
              child: KkPanel(
                cjk: '排気',
                collapsible: true,
                collapsed: collapsed,
                onToggle: calls.add,
                child: _content(),
              ),
            );
          },
        ),
      );
      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      expect(calls, <bool>[true]);
      expect(find.byKey(_body), findsOneWidget, reason: 'the parent has not changed collapsed yet');

      rebuild(() => collapsed = true);
      await tester.pump();
      expect(find.byKey(_body), findsNothing);
    });

    testWidgets('without collapsible there is no toggle and collapsed is ignored', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '排気', collapsed: true, child: _content()),
        ),
      );
      expect(find.byKey(_body), findsOneWidget);
      expect(find.bySemanticsLabel('Collapse panel'), findsNothing);
    });

    testWidgets('a collapsed body stays in the tree and keeps its State', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '補助電源', spine: '補助', collapsible: true, child: _Probe(log)),
        ),
      );
      for (int i = 0; i < 2; i++) {
        await tester.tap(find.bySemanticsLabel('Collapse panel'));
        await tester.pump();
        // Hidden, with no room of its own.
        expect(find.byType(_Probe), findsNothing);
        expect(find.byType(_Probe, skipOffstage: false), findsOneWidget);
        expect(tester.getSize(find.byType(KkPanel)).height, 34);
        await tester.tap(find.bySemanticsLabel('Expand panel'));
        await tester.pump();
        expect(find.byType(_Probe), findsOneWidget);
      }
      expect(log, <String>['init']);

      // A panel that starts collapsed has its body from the start.
      final List<String> folded = <String>[];
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          height: 200,
          child: KkPanel(
            key: const ValueKey<String>('folded'),
            cjk: '排気',
            collapsible: true,
            initiallyCollapsed: true,
            child: _Probe(folded),
          ),
        ),
      );
      expect(folded, <String>['init']);
      expect(find.byType(_Probe), findsNothing);
      expect(tester.getSize(find.byType(KkPanel)).height, 200);
      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      expect(find.byType(_Probe), findsOneWidget);
      expect(folded, <String>['init']);
    });

    testWidgets('a countdown in a collapsed body keeps counting', (WidgetTester tester) async {
      final KkTimerController timer = KkTimerController();
      addTearDown(timer.dispose);
      await pumpKk(
        tester,
        KkBox(
          width: 400,
          child: KkPanel(
            cjk: '発進',
            collapsible: true,
            child: KkTimer.countdown(from: const Duration(minutes: 10), controller: timer),
          ),
        ),
        motion: true,
      );
      await tester.pump(const Duration(minutes: 1));
      expect(timer.elapsed, const Duration(minutes: 1));

      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      expect(timer.isRunning, isTrue);
      expect(timer.elapsed, const Duration(seconds: 90));

      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      // The first frame of the body shows the time of that frame.
      expect(find.textContaining('08:30'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(timer.elapsed, const Duration(seconds: 91));
      expect(find.textContaining('08:29'), findsOneWidget);
      // The running clock of the app stops with the tree.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a number that changed in a hidden body is up to date on the frame the body comes back', (
      WidgetTester tester,
    ) async {
      Widget panel({required bool collapsed, required double load}) => KkBox(
        width: 300,
        child: KkPanel(
          cjk: '負荷',
          collapsible: true,
          collapsed: collapsed,
          // No flicker that would cover the first frame of the body.
          boot: false,
          child: KkSteppedValue(
            value: load,
            builder: (BuildContext context, double shown) => KkText('load ${shown.toStringAsFixed(2)}'),
          ),
        ),
      );
      // One frame with the panel as it is described.
      Future<void> show({required bool collapsed, required double load}) =>
          tester.pumpWidget(kkHarness(panel(collapsed: collapsed, load: load), motion: true));

      await pumpKk(tester, panel(collapsed: false, load: 0.4), motion: true);
      expect(find.text('load 0.40'), findsOneWidget);
      await show(collapsed: true, load: 0.4);
      await show(collapsed: true, load: 0.9);
      await tester.pump(const Duration(seconds: 5));
      // One frame, the one that brings the body back.
      await show(collapsed: false, load: 0.9);
      expect(find.text('load 0.90'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('what blinks in a hidden body is in step with the screen when the body comes back', (
      WidgetTester tester,
    ) async {
      const Key inside = ValueKey<String>('inside');
      const Key outside = ValueKey<String>('outside');
      await pumpKk(
        tester,
        const KkColumn(
          shrinkWrap: true,
          children: <Widget>[
            KkBlink(key: outside, child: KkBox(width: 20, height: 20)),
            KkBox(
              width: 300,
              child: KkPanel(
                cjk: '警報',
                collapsible: true,
                boot: false,
                child: KkBlink(key: inside, child: KkBox(width: 20, height: 20)),
              ),
            ),
          ],
        ),
        motion: true,
      );
      double opacity(Key key) =>
          tester.widget<Opacity>(find.descendant(of: find.byKey(key), matching: find.byType(Opacity))).opacity;
      expect(opacity(inside), opacity(outside));

      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      final double before = opacity(outside);
      // Half a period of the blink: the screen has moved on to the other half.
      await tester.pump(const Duration(milliseconds: 600));
      expect(opacity(outside), isNot(before));

      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      expect(find.byKey(inside), findsOneWidget);
      expect(opacity(inside), opacity(outside));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an entrance in a body that starts collapsed never jumps from nothing to done', (
      WidgetTester tester,
    ) async {
      const Key mark = ValueKey<String>('mark');
      await pumpKk(
        tester,
        const KkBox(
          width: 300,
          child: KkPanel(
            cjk: '発進',
            collapsible: true,
            initiallyCollapsed: true,
            boot: false,
            child: KkBoot(stagger: false, child: KkBox(key: mark, width: 100, height: 10)),
          ),
        ),
        motion: true,
      );
      // How much of the mark the wipe shows, in sevenths.
      int wipe() {
        final RenderClipRect clip = tester.renderObject<RenderClipRect>(
          find.ancestor(of: find.byKey(mark, skipOffstage: false), matching: find.byType(ClipRect)).first,
        );
        if (clip.clipBehavior == Clip.none) return 7;
        return (clip.clipper!.getClip(clip.size).width / clip.size.width * 7).round();
      }

      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      final List<int> seen = <int>[wipe()];
      for (int i = 0; i < 7; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        seen.add(wipe());
      }
      // The wipe has played out of sight, or it plays now, step by step. It
      // is never blank in the first frame of the body and whole in the next.
      expect(seen, anyOf(equals(<int>[7, 7, 7, 7, 7, 7, 7, 7]), equals(<int>[0, 1, 2, 3, 4, 5, 6, 7])));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('nothing in a collapsed body takes the focus or is read', (WidgetTester tester) async {
      final FocusNode node = FocusNode();
      addTearDown(node.dispose);
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(
            cjk: '補助電源',
            collapsible: true,
            child: Focus(focusNode: node, child: const KkText('보조 펌프 대기')),
          ),
        ),
      );
      List<String> read() {
        final List<String> labels = <String>[];
        void visit(SemanticsNode node) {
          if (node.label.isNotEmpty) labels.add(node.label);
          node.visitChildren((SemanticsNode child) {
            visit(child);
            return true;
          });
        }

        visit(tester.getSemantics(find.byType(KkPanel)));
        return labels;
      }

      node.requestFocus();
      await tester.pump();
      expect(node.hasFocus, isTrue);
      expect(read().join(' '), contains('보조 펌프 대기'));

      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      expect(node.hasFocus, isFalse, reason: 'the focus does not stay on what is hidden');
      node.requestFocus();
      await tester.pump();
      expect(node.hasFocus, isFalse);
      expect(read().join(' '), isNot(contains('보조 펌프 대기')));
      // A key press goes to the toggle, not into the body.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(node.hasFocus, isFalse);

      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      node.requestFocus();
      await tester.pump();
      expect(node.hasFocus, isTrue);
    });

    testWidgets('a body that comes back flickers on at once', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 280,
          child: KkPanel(cjk: '電源', collapsible: true, child: _content()),
        ),
        motion: true,
        size: const Size(280, 200),
      );
      double opacity() => tester
          .widget<FadeTransition>(
            find.ancestor(of: find.byKey(_body, skipOffstage: false), matching: find.byType(FadeTransition)).first,
          )
          .opacity
          .value;
      await tester.pump(const Duration(seconds: 2));
      expect(opacity(), 1);

      await tester.tap(find.bySemanticsLabel('Collapse panel'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(_body), findsNothing);

      await tester.tap(find.bySemanticsLabel('Expand panel'));
      await tester.pump();
      expect(find.byKey(_body), findsOneWidget);
      expect(opacity(), 0);
      // No 0.3s wait for its place in the boot sequence: at 0.15s of 0.5s the
      // flicker is at its second keyframe, 10%.
      await tester.pump(const Duration(milliseconds: 150));
      expect(opacity(), closeTo(0.1, 1e-9));
      await tester.pump(const Duration(milliseconds: 350));
      expect(opacity(), 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the toggle works from the keyboard', (WidgetTester tester) async {
      final List<bool> calls = <bool>[];
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          child: KkPanel(cjk: '排気', collapsible: true, onToggle: calls.add, child: _content()),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls, <bool>[true]);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(calls, <bool>[true, false]);
    });
  });

  group('KkPanel semantics', () {
    /// What a screen reader says, node by node, in reading order.
    List<String> read(WidgetTester tester) => <String>[
      for (final SemanticsNode node in tester.semantics.simulatedAccessibilityTraversal())
        if (node.label.isNotEmpty) node.label,
    ];

    /// The labels of the nodes that are announced as headings.
    List<String> headings(WidgetTester tester) => <String>[
      for (final SemanticsNode node in tester.semantics.simulatedAccessibilityTraversal())
        if (node.flagsCollection.isHeader) node.label,
    ];

    testWidgets('the title is one heading, read once; meta, toggle and body follow it', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkBox(
          width: 400,
          child: KkPanel(
            code: 'SEC-04',
            cjk: '電源系統',
            en: 'power',
            meta: '14:02:31Z',
            spine: '第三',
            collapsible: true,
            child: KkColumn(shrinkWrap: true, children: <Widget>[KkText('보조 펌프 B 대기 중.'), KkText('수동 기동 가능.')]),
          ),
        ),
      );
      expect(read(tester), <String>[
        'SEC-04 電源系統 power',
        '14:02:31Z',
        'Collapse panel',
        '第三',
        '보조 펌프 B 대기 중.',
        '수동 기동 가능.',
      ]);
      expect(headings(tester), <String>['SEC-04 電源系統 power']);
      // The panel itself says nothing: it only keeps its parts together.
      expect(tester.getSemantics(find.byType(KkPanel)).label, isEmpty);
      expect(tester.getSemantics(find.byType(KkPanel)).flagsCollection.isHeader, isFalse);
    });

    testWidgets('semanticLabel is read instead of the code and the title', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkBox(
          width: 400,
          child: KkPanel(
            code: 'SEC-04',
            cjk: '電源系統',
            en: 'power',
            meta: '14:02:31Z',
            semanticLabel: 'Power system, sector four',
            child: KkText('보조 펌프 B 대기 중.'),
          ),
        ),
      );
      expect(read(tester), <String>['Power system, sector four', '14:02:31Z', '보조 펌프 B 대기 중.']);
      expect(headings(tester), <String>['Power system, sector four']);
    });

    testWidgets('a panel without a title has no heading', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkBox(
          width: 400,
          child: KkPanel(meta: 'CH.12', child: KkText('본문')),
        ),
      );
      expect(read(tester), <String>['CH.12', '본문']);
      expect(headings(tester), isEmpty);
    });

    testWidgets('empty and blank strings name nothing', (WidgetTester tester) async {
      Future<void> pump(KkPanel panel) => pumpKk(tester, KkBox(width: 400, child: panel));

      // A panel whose data has not arrived yet has no heading: a blank is not
      // a name.
      await pump(const KkPanel(code: '', cjk: '', child: KkText('본문')));
      expect(read(tester), <String>['본문']);
      expect(headings(tester), isEmpty);
      await pump(const KkPanel(code: ' ', cjk: '', en: '  ', meta: '', child: KkText('본문')));
      expect(read(tester), <String>['본문']);
      expect(headings(tester), isEmpty);

      // The parts that say something make the name, with nothing between them
      // or after them for the parts that do not.
      await pump(const KkPanel(code: 'SEC-04', cjk: '', en: 'power', child: KkText('본문')));
      expect(headings(tester), <String>['SEC-04 power']);
      await pump(const KkPanel(code: ' SEC-04', cjk: '  ', en: '', child: KkText('본문')));
      expect(headings(tester), <String>['SEC-04']);

      // A label that says nothing is no label: the code and the title name the
      // panel.
      for (final String label in <String>['', ' ']) {
        await pump(KkPanel(code: 'SEC-04', cjk: '電源', semanticLabel: label, child: const KkText('본문')));
        expect(read(tester), <String>['SEC-04 電源', '본문'], reason: 'label "$label"');
        expect(headings(tester), <String>['SEC-04 電源'], reason: 'label "$label"');
      }
      await pump(const KkPanel(code: '', cjk: '', semanticLabel: ' Power system ', child: KkText('본문')));
      expect(headings(tester), <String>['Power system']);
    });

    testWidgets('a head with no room for its title still names the panel', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkBox(
          width: 168,
          child: KkPanel(
            code: 'SEC-04',
            cjk: '冷却',
            en: 'coolant',
            meta: '14:02:31Z',
            collapsible: true,
            child: KkText('본문'),
          ),
        ),
      );
      // Code, meta and toggle take the whole band and more: 78 + 79 + 32 in 166.
      final Finder titleBox = find.ancestor(of: find.text('冷却'), matching: find.byType(KkBox)).first;
      expect(tester.getSize(titleBox).width, 0);
      expect(headings(tester), <String>['SEC-04 冷却 coolant']);
    });

    testWidgets('the toggle of a head too narrow for its parts is still there to be read and pressed', (
      WidgetTester tester,
    ) async {
      final List<bool> calls = <bool>[];
      Future<void> pump(double width) {
        return pumpKk(
          tester,
          KkBox(
            width: width,
            child: KkPanel(
              code: 'SEC-04',
              cjk: '冷却水圧',
              en: 'coolant',
              meta: '14:02:31Z',
              collapsible: true,
              onToggle: calls.add,
              child: const KkText('본문'),
            ),
          ),
        );
      }

      // Code, meta and toggle are 78 + 79 + 32 wide, the band 148.
      await pump(150);
      expect(read(tester), <String>['SEC-04 冷却水圧 coolant', '14:02:31Z', 'Collapse panel', '본문']);
      final SemanticsNode toggle = tester.getSemantics(find.bySemanticsLabel('Collapse panel'));
      expect(toggle, isSemantics(isButton: true, hasTapAction: true));
      // In sight: a node that is hidden may be skipped by a screen reader.
      expect(toggle.flagsCollection.isHidden, isFalse);
      expect(toggle.rect.size, const Size(32, 32));
      // What is left of the meta is read as far as it can be seen.
      final SemanticsNode meta = tester.getSemantics(find.text('14:02:31Z'));
      expect(meta.rect.width, closeTo(117 - tester.getRect(find.text('14:02:31Z')).left, 1e-6));

      // A band of 118: the toggle begins before the text of the meta does, and
      // a meta that cannot be seen is not read.
      await pump(120);
      expect(read(tester), <String>['SEC-04 冷却水圧 coolant', 'Collapse panel', '본문']);

      tester.semantics.tap(find.semantics.byLabel('Collapse panel'));
      await tester.pump();
      expect(calls, <bool>[true]);
      expect(read(tester), <String>['SEC-04 冷却水圧 coolant', 'Expand panel']);
    });

    testWidgets('widgets in the head and in the body keep their own nodes', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 480,
          child: KkPanel(
            code: 'SEC-04',
            cjk: '電源系統',
            trailing: <Widget>[
              const KkStatusTag('live'),
              KkIconButton(icon: KkIcons.close, semanticLabel: 'Close', onPressed: () {}),
            ],
            child: KkButton(label: 'start', onPressed: () {}),
          ),
        ),
      );
      expect(read(tester), <String>['SEC-04 電源系統', 'LIVE', 'Close', 'START']);
      expect(tester.getSemantics(find.bySemanticsLabel('Close')), isSemantics(isButton: true, hasTapAction: true));
      expect(tester.getSemantics(find.bySemanticsLabel('START')), isSemantics(isButton: true, hasTapAction: true));
      expect(headings(tester), <String>['SEC-04 電源系統']);
    });
  });

  group('KkPanel entrance', () {
    testWidgets('wipes in over 0.42s, then the body flickers on', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 280,
          child: KkPanel(code: 'SEC-01', cjk: '電源', child: _content()),
        ),
        motion: true,
        size: const Size(280, 200),
      );
      // Let the page route finish its own wipe first.
      RenderBox clipOf() => tester.renderObject<RenderBox>(
        find.descendant(of: find.byType(KkPanel), matching: find.byType(ClipRect)).first,
      );
      Rect clip() => (clipOf() as RenderClipRect).clipper!.getClip(clipOf().size);
      expect(clip().width, 0, reason: 'hidden before the first step');
      await tester.pump(const Duration(milliseconds: 210));
      // 210 / 420 = 0.5 → floor(0.5 × 7) / 7 = 3/7 of the width.
      expect(clip().width, closeTo(280 * 3 / 7, 0.01));
      await tester.pump(const Duration(milliseconds: 220));
      expect((clipOf() as RenderClipRect).clipBehavior, Clip.none, reason: 'no clipping once the wipe is done');

      final FadeTransition fade = tester.widget(
        find.ancestor(of: find.byKey(_body), matching: find.byType(FadeTransition)).first,
      );
      // The flicker starts 0.3s in and lasts 0.5s: at 0.43s it is under way.
      expect(fade.opacity.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fade.opacity.value, 1);
      expect(tester.takeException(), isNull);
      // The running clock of the app stops with the tree.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('grid cells stagger the entrance by 60ms each', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkGrid(
          columns: 4,
          children: <Widget>[
            for (int i = 0; i < 4; i++)
              KkCell(
                span: 1,
                rows: 2,
                child: KkPanel(key: ValueKey<int>(i), cjk: '電源', child: _content()),
              ),
          ],
        ),
        motion: true,
        size: const Size(800, 200),
      );
      double shown(int i) {
        final RenderClipRect clip = tester.renderObject<RenderClipRect>(
          find.descendant(of: find.byKey(ValueKey<int>(i)), matching: find.byType(ClipRect)).first,
        );
        return clip.clipper!.getClip(clip.size).width / clip.size.width;
      }

      await tester.pump(const Duration(milliseconds: 200));
      // Cell 0 is 200ms in, cell 3 only 20ms.
      expect(shown(0), greaterThan(shown(1)));
      expect(shown(1), greaterThanOrEqualTo(shown(2)));
      expect(shown(3), 0);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('with motion off everything is in its final state at once', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 280,
          child: KkPanel(code: 'SEC-01', cjk: '電源', level: KkLevel.critical, child: _content()),
        ),
      );
      final RenderClipRect clip = tester.renderObject<RenderClipRect>(
        find.descendant(of: find.byType(KkPanel), matching: find.byType(ClipRect)).first,
      );
      expect(clip.clipBehavior, Clip.none);
      await tester.pumpAndSettle();
    });
  });
}
