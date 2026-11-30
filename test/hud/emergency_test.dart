import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../layout/layout_util.dart';
import '../support/harness.dart';

/// The painter of the plate (fill, rings).
dynamic _plate(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.ancestor(of: find.text('緊急停止'), matching: find.byType(CustomPaint)).first).painter;

/// Where the plate that carries the headline [cjk] is on the screen.
Rect _plateRect(WidgetTester tester, [String cjk = '緊急停止']) =>
    tester.getRect(find.ancestor(of: find.text(cjk), matching: find.byType(CustomPaint)).first);

/// Whether [inner] lies within [outer], give or take a rounding error.
bool _within(Rect inner, Rect outer) =>
    inner.left >= outer.left - 0.01 &&
    inner.top >= outer.top - 0.01 &&
    inner.right <= outer.right + 0.01 &&
    inner.bottom <= outer.bottom + 0.01;

/// Raises a full-screen alarm on a screen of [size], at the system text scale [textScale]. Its one action closes
/// it with `ack`, which [onClosed] is told.
Future<void> _raise(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  String cjk = '緊急停止',
  String en = 'emergency stop',
  ValueChanged<String?>? onClosed,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  late BuildContext page;
  await pumpKk(
    tester,
    Builder(
      builder: (BuildContext context) {
        page = context;
        return const KkText.en('page');
      },
    ),
    size: size,
  );
  _show(page, cjk: cjk, en: en, onClosed: onClosed ?? (String? result) {});
  await tester.pump();
  await tester.pump();
}

void _show(BuildContext page, {required String cjk, required String en, required ValueChanged<String?> onClosed}) {
  showKkEmergency<String>(
    page,
    code: 'E-4127 · SEC-04',
    cjk: cjk,
    en: en,
    sub: '冷却水圧 低下 · 14:02:31Z',
    actions: (BuildContext context) => <Widget>[
      KkButton(
        label: 'acknowledge',
        style: KkEmergency.actionStyle(context),
        onPressed: () => Navigator.of(context).pop('ack'),
      ),
    ],
  ).then(onClosed);
}

void main() {
  setUpAll(loadKkFonts);

  testWidgets('inline: full width, 420px tall at least, plate in the middle', (WidgetTester tester) async {
    await pumpKk(
      tester,
      const KkEmergency(
        inline: true,
        code: 'E-4127 · SEC-04',
        cjk: '緊急停止',
        en: 'emergency stop',
        sub: '冷却水圧 低下',
      ),
    );
    final Rect box = tester.getRect(find.byType(KkEmergency));
    expect(box.size, const Size(800, 420));
    final Rect cjk = tester.getRect(find.text('緊急停止'));
    expect(cjk.center.dx, closeTo(400, 0.5));
    // Inline sizes: 88px CJK, 24px Latin.
    expect(cjk.height, 88);
    expect(tester.getRect(find.text('EMERGENCY STOP')).height, 24);
    // Hazard bands: 24px high, 24px from the top and the bottom, running.
    final List<KkHazard> bands = tester.widgetList<KkHazard>(find.byType(KkHazard)).toList();
    expect(bands, hasLength(2));
    expect(bands.every((KkHazard h) => h.running && h.color == KkColors.standby.alert), isTrue);
    final List<Rect> bandRects = find.byType(KkHazard).evaluate().map((Element e) => tester.getRect(find.byWidget(e.widget))).toList();
    expect(bandRects[0], const Rect.fromLTWH(0, 24, 800, 24));
    expect(bandRects[1], const Rect.fromLTWH(0, 372, 800, 24));
    // Marquees at 56px from the top and the bottom; the lower one runs backwards.
    final List<KkMarquee> marquees = tester.widgetList<KkMarquee>(find.byType(KkMarquee)).toList();
    expect(marquees.map((KkMarquee m) => m.reverse), <bool>[false, true]);
    expect(marquees.first.text, 'E-4127 · SEC-04  ///  EMERGENCY STOP  ///  冷却水圧 低下');
    expect(tester.getTopLeft(find.byType(KkMarquee).first).dy, 56);
    expect(tester.getBottomLeft(find.byType(KkMarquee).last).dy, 420 - 56);
  });

  testWidgets('grows past 420px when the plate needs it, and honours minHeight', (WidgetTester tester) async {
    await pumpKk(tester, const KkEmergency(inline: true, cjk: '緊急停止', minHeight: 200));
    expect(tester.getSize(find.byType(KkEmergency)).height, 200);
    await pumpKk(
      tester,
      const KkEmergency(
        inline: true,
        cjk: '緊急停止',
        minHeight: 100,
        code: 'E-4127',
        en: 'emergency stop',
        sub: '冷却水圧 低下',
      ),
    );
    // 16 + (16 + 13 + 8 + 88 + 8 + 24 + 8 + 13×1.4 + 24) + 16.
    expect(tester.getSize(find.byType(KkEmergency)).height, closeTo(239.2, 1));
  });

  testWidgets('the plate strobes once a second between the alert fill and its dark phase', (WidgetTester tester) async {
    const KkColors c = KkColors.standby;
    await pumpKk(tester, const KkEmergency(inline: true, cjk: '緊急停止', en: 'emergency stop'), motion: true);
    Color? ink() => tester.widget<Text>(find.text('緊急停止')).style!.color;
    await tester.pump(const Duration(milliseconds: 100));
    // ignore: avoid_dynamic_calls
    expect(_plate(tester).fill, c.alert);
    expect(ink(), c.onFill);
    await tester.pump(const Duration(milliseconds: 500));
    // ignore: avoid_dynamic_calls
    expect(_plate(tester).fill, c.alertDeep);
    expect(ink(), c.ink);
    await tester.pump(const Duration(milliseconds: 500));
    // ignore: avoid_dynamic_calls
    expect(_plate(tester).fill, c.alert);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('actions take the ink of the plate; an empty marquee hides the bands of text', (
    WidgetTester tester,
  ) async {
    await pumpKk(
      tester,
      const KkEmergency(inline: true, cjk: '緊急停止', marquee: '', actions: <Widget>[KkText.en('acknowledge')]),
    );
    expect(find.byType(KkMarquee), findsNothing);
    expect(tester.widget<Text>(find.text('ACKNOWLEDGE')).style!.color, KkColors.standby.onFill);
  });

  testWidgets('says the alarm once; its actions stay nodes of their own', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    const String said = 'E-4127, 緊急停止, emergency stop, coolant low';
    int pressed = 0;
    await pumpKk(
      tester,
      KkEmergency(
        inline: true,
        code: 'E-4127',
        cjk: '緊急停止',
        en: 'emergency stop',
        sub: 'coolant low',
        actions: <Widget>[KkButton(label: 'acknowledge', onPressed: () => pressed++)],
      ),
    );
    // Neither the two marquees nor the lines that are drawn on the plate come after the label a second time.
    expect(find.byType(KkMarquee), findsNWidgets(2));
    expect(tester.getSemantics(find.byType(KkEmergency)), isSemantics(label: said, isLiveRegion: true));
    expect(find.bySemanticsLabel(RegExp('緊急停止')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('E-4127')), findsOneWidget);
    // The action is a button under the alarm.
    expect(
      tester.getSemantics(find.text('ACKNOWLEDGE')),
      isSemantics(label: 'ACKNOWLEDGE', isButton: true, hasTapAction: true),
    );
    expect(tester.getSemantics(find.text('ACKNOWLEDGE')).parent, tester.getSemantics(find.byType(KkEmergency)));
    await tester.tap(find.byType(KkButton));
    expect(pressed, 1);

    // The same over the whole screen, and with a marquee of its own.
    await _raise(tester, size: const Size(800, 600));
    expect(
      tester.getSemantics(find.byType(KkEmergency)),
      isSemantics(label: 'E-4127 · SEC-04, 緊急停止, emergency stop, 冷却水圧 低下 · 14:02:31Z', isLiveRegion: true),
    );
    await tester.tap(find.byType(KkButton));
    await tester.pump();
    await tester.pump();
    expect(find.byType(KkEmergency), findsNothing);
    await pumpKk(
      tester,
      const KkEmergency(inline: true, cjk: '緊急停止', marquee: 'CRITICAL — COOLANT PRESSURE LOW  ///  SEC-04'),
    );
    expect(tester.getSemantics(find.byType(KkEmergency)), isSemantics(label: '緊急停止', isLiveRegion: true));
    handle.dispose();
  });

  testWidgets('showKkEmergency covers the screen and only an action closes it', (WidgetTester tester) async {
    String? result;
    await pumpKk(
      tester,
      Builder(
        builder: (BuildContext context) => KkPressable(
          onPressed: () async {
            result = await showKkEmergency<String>(
              context,
              code: 'E-4127',
              cjk: '緊急停止',
              en: 'emergency stop',
              actions: (BuildContext context) => <Widget>[
                KkPressable(
                  onPressed: () => Navigator.of(context).pop('ack'),
                  builder: (BuildContext context, KkStates states) => const KkText.en('acknowledge'),
                ),
              ],
            );
          },
          builder: (BuildContext context, KkStates states) => const KkText.en('raise alarm'),
        ),
      ),
    );
    expect(find.byType(KkEmergency), findsNothing);
    await tester.tap(find.text('RAISE ALARM'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);
    expect(tester.getSize(find.byType(KkEmergency)), const Size(800, 600));
    // Full-screen sizes: 120px CJK, 30px Latin.
    expect(tester.getRect(find.text('緊急停止')).height, 120);
    expect(tester.getRect(find.text('EMERGENCY STOP')).height, 30);

    // Tapping the veil does nothing.
    await tester.tapAt(const Offset(10, 300));
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);
    // Neither does Escape, nor a system back.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);
    final NavigatorState navigator = tester.state(find.byType(Navigator));
    expect(await navigator.maybePop(), isTrue, reason: 'the route swallows the pop');
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);
    // The page under it cannot be reached.
    await tester.tap(find.text('RAISE ALARM'), warnIfMissed: false);
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);

    await tester.tap(find.text('ACKNOWLEDGE'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(KkEmergency), findsNothing);
    expect(result, 'ack');
  });

  testWidgets('a dismissible alarm closes on Escape, still not on a tap', (WidgetTester tester) async {
    bool closed = false;
    await pumpKk(
      tester,
      Builder(
        builder: (BuildContext context) => KkPressable(
          onPressed: () async {
            await showKkEmergency<void>(context, cjk: '緊急停止', dismissible: true);
            closed = true;
          },
          builder: (BuildContext context, KkStates states) => const KkText.en('raise alarm'),
        ),
      ),
    );
    await tester.tap(find.text('RAISE ALARM'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);
    await tester.tapAt(const Offset(10, 300));
    await tester.pump();
    expect(find.byType(KkEmergency), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    expect(find.byType(KkEmergency), findsNothing);
    expect(closed, isTrue);
  });

  testWidgets('a plate taller than the screen is scaled down to it and its action can be pressed', (
    WidgetTester tester,
  ) async {
    // A phone held sideways at a large system text size, and a low window.
    for (final (Size size, double textScale) in <(Size, double)>[
      (const Size(640, 360), 1.5),
      (const Size(800, 280), 1.0),
    ]) {
      String? result;
      await _raise(tester, size: size, textScale: textScale, onClosed: (String? value) => result = value);
      final Rect room = (Offset.zero & size).deflate(16);
      final Rect plate = _plateRect(tester);
      expect(_within(plate, room), isTrue, reason: 'at $size the plate $plate is inside $room');
      // As tall as the screen lets it be, in the middle, and scaled as a whole: it keeps its proportions.
      expect(plate.height, closeTo(room.height, 0.01));
      expect(plate.center.dx, closeTo(size.width / 2, 0.01));
      final Size natural = tester.getSize(
        find.ancestor(of: find.text('緊急停止'), matching: find.byType(CustomPaint)).first,
      );
      expect(natural.height, greaterThan(room.height));
      expect(plate.width / plate.height, closeTo(natural.width / natural.height, 1e-6));
      final Rect button = tester.getRect(find.byType(KkButton));
      expect(_within(button, plate), isTrue, reason: 'at $size the action $button is on the plate $plate');

      await tester.tap(find.byType(KkButton));
      await tester.pump();
      await tester.pump();
      expect(find.byType(KkEmergency), findsNothing, reason: 'at $size');
      expect(result, 'ack', reason: 'at $size');
    }
  });

  testWidgets('an inline alarm in a box lower than its plate keeps the plate and its action inside', (
    WidgetTester tester,
  ) async {
    int presses = 0;
    await pumpKk(
      tester,
      // As tall as a grid cell of four rows.
      KkBox(
        width: 800,
        height: 216,
        child: KkEmergency(
          inline: true,
          code: 'E-4127 · SEC-04',
          cjk: '緊急停止',
          en: 'emergency stop',
          sub: '冷却水圧 低下 · 14:02:31Z',
          actions: <Widget>[KkButton(label: 'acknowledge', onPressed: () => presses++)],
        ),
      ),
    );
    final Rect box = tester.getRect(find.byType(KkEmergency));
    expect(box.size, const Size(800, 216));
    final Rect plate = _plateRect(tester);
    expect(_within(plate, box.deflate(16)), isTrue, reason: 'the plate $plate is inside $box');
    expect(plate.center, within<Offset>(distance: 0.01, from: box.center));
    expect(_within(tester.getRect(find.byType(KkButton)), plate), isTrue);
    await tester.tap(find.byType(KkButton));
    expect(presses, 1);
  });

  testWidgets('a line wider than the plate is scaled down to it: nothing is cut on a narrow screen', (
    WidgetTester tester,
  ) async {
    // Phones held upright. The second alarm is the one of the example app.
    for (final (Size size, String cjk, String en) in <(Size, String, String)>[
      (const Size(360, 640), '緊急停止', 'emergency stop'),
      (const Size(380, 760), '冷却水圧低下', 'coolant pressure low'),
    ]) {
      await _raise(tester, size: size, cjk: cjk, en: en);
      // The plate takes the width there is and stays in the middle of the screen.
      final Rect plate = _plateRect(tester, cjk);
      expect(plate.width, closeTo(size.width - 32, 0.01), reason: 'at $size');
      expect(plate.center, within<Offset>(distance: 0.01, from: size.center(Offset.zero)), reason: 'at $size');
      // Its lines have the plate without its 48px of padding on either side.
      final Rect inner = Rect.fromLTRB(plate.left + 48, plate.top, plate.right - 48, plate.bottom);
      final String latin = en.toUpperCase();
      for (final String line in <String>[cjk, latin, 'E-4127 · SEC-04', '冷却水圧 低下 · 14:02:31Z']) {
        // Each is laid out as wide as its text and shown whole on the plate.
        final RenderBox text = tester.renderObject(find.text(line));
        expect(
          text.size.width,
          greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity) - 0.01),
          reason: 'at $size "$line" has the width it needs',
        );
        expect(_within(tester.getRect(find.text(line)), inner), isTrue, reason: 'at $size "$line" is on the plate');
      }
      // The headline is as large as the plate lets it be and keeps its 80% compression.
      final Rect headline = tester.getRect(find.text(cjk));
      expect(headline.width, closeTo(inner.width, 0.01), reason: 'at $size');
      expect(headline.width / headline.height, closeTo(cjk.length * 0.8, 0.01), reason: 'at $size');
      expect(headline.height, lessThan(120));
      // A line is scaled by no more than it needs: one that fits keeps its size.
      double scaleOf(Finder line) => tester.getRect(line).height / tester.getSize(line).height;
      final double latinWidth = tester.getSize(find.text(latin)).width;
      expect(scaleOf(find.text(latin)), closeTo(latinWidth > inner.width ? inner.width / latinWidth : 1, 1e-6));
      expect(scaleOf(find.text('E-4127 · SEC-04')), 1);
      expect(scaleOf(find.text('冷却水圧 低下 · 14:02:31Z')), 1);
      expect(tester.getRect(find.byType(KkButton)).height, 36);

      await tester.tap(find.byType(KkButton));
      await tester.pump();
      await tester.pump();
      expect(find.byType(KkEmergency), findsNothing, reason: 'at $size');
    }
  });

  testWidgets('actions wider than the plate are scaled down to it and can be pressed', (WidgetTester tester) async {
    final List<String> presses = <String>[];
    await pumpKk(
      tester,
      KkBox(
        width: 300,
        child: KkEmergency(
          inline: true,
          cjk: '停止',
          actions: <Widget>[
            KkButton(label: 'acknowledge', onPressed: () => presses.add('acknowledge')),
            KkButton(label: 'silence', onPressed: () => presses.add('silence')),
          ],
        ),
      ),
    );
    final Rect plate = _plateRect(tester, '停止');
    final Rect inner = Rect.fromLTRB(plate.left + 48, plate.top, plate.right - 48, plate.bottom);
    final Rect first = tester.getRect(find.byType(KkButton).first);
    final Rect second = tester.getRect(find.byType(KkButton).last);
    // The two buttons need more than the 172px between the paddings of the plate.
    final double needed =
        tester.getSize(find.byType(KkButton).first).width + 8 + tester.getSize(find.byType(KkButton).last).width;
    expect(needed, greaterThan(172));
    expect(inner.width, closeTo(172, 0.01));
    expect(first.left, closeTo(inner.left, 0.01));
    expect(second.right, closeTo(inner.right, 0.01));
    expect(first.height, lessThan(36));
    expect(first.height, second.height);
    // The headline has room and keeps its size.
    expect(tester.getRect(find.text('停止')).height, 88);
    await tester.tapAt(first.centerLeft + const Offset(2, 0));
    await tester.tapAt(second.centerRight - const Offset(2, 0));
    expect(presses, <String>['acknowledge', 'silence']);
  });

  testChecked('a scaled plate agrees with its own dry layout and baseline', (WidgetTester tester) async {
    const KkEmergency alarm = KkEmergency(
      inline: true,
      code: 'E-4127 · SEC-04',
      cjk: '緊急停止',
      en: 'emergency stop',
      sub: '冷却水圧 低下 · 14:02:31Z',
      actions: <Widget>[KkText.en('acknowledge')],
    );
    // Too low, too narrow, both, no room at all, and no limit to the width.
    for (final Size size in const <Size>[Size(800, 216), Size(300, 600), Size(240, 120), Size(40, 30)]) {
      await pumpKk(tester, KkBox(width: size.width, height: size.height, child: alarm));
      expect(tester.takeException(), isNull, reason: 'in a box of $size');
      expect(tester.getSize(find.byType(KkEmergency)), size);
    }
    await pumpKk(tester, const KkRow(shrinkWrap: true, cross: KkCrossAlign.baseline, children: <Widget>[alarm]));
    expect(tester.takeException(), isNull);
    // 16 + 48 + 4 × 88 × 0.8 + 48 + 16: as wide as the headline makes the plate.
    expect(tester.getSize(find.byType(KkEmergency)).width, closeTo(409.6, 0.01));
  });

  testWidgets('long text and tiny boxes do not throw', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 60,
        height: 40,
        child: KkEmergency(
          inline: true,
          code: 'E-4127 · SEC-04 · 14:02:31Z' * 3,
          cjk: '緊急停止' * 4,
          en: 'emergency stop ' * 6,
          sub: '冷却水圧 低下 ' * 12,
          actions: const <Widget>[KkText.en('acknowledge'), KkText.en('silence')],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await pumpKk(tester, const KkEmergency(cjk: '緊急停止'), size: const Size(120, 90));
    expect(tester.takeException(), isNull);
  });
}
