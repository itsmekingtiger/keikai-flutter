import 'dart:typed_data';
import 'dart:ui' as ui show Image;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../layout/layout_util.dart';
import '../support/harness.dart';

const List<KkAlarmTile> _tiles = <KkAlarmTile>[
  KkAlarmTile(code: 'A-01', cjk: '電源', en: 'power'),
  KkAlarmTile(code: 'A-02', cjk: '水圧', en: 'pressure', state: KkAlarmState.alarm),
  KkAlarmTile(code: 'A-03', cjk: '水温', en: 'coolant temp', state: KkAlarmState.ack, level: KkLevel.caution),
  KkAlarmTile(code: 'A-04', cjk: '通信', en: 'comms', state: KkAlarmState.rtn),
  KkAlarmTile(code: 'A-05', cjk: '排気', en: 'exhaust'),
  KkAlarmTile(code: 'A-06', cjk: '試験', en: 'lamp test', state: KkAlarmState.test),
];

/// The ground of the window titled [cjk].
Color? _fill(WidgetTester tester, String cjk) =>
    tester.widget<KkBox>(find.ancestor(of: find.text(cjk), matching: find.byType(KkBox)).first).fill;

Color? _ink(WidgetTester tester, String cjk) => tester.widget<Text>(find.text(cjk)).style!.color;

/// Where the window titled [cjk] is on the screen.
Rect _window(WidgetTester tester, String cjk) =>
    tester.getRect(find.ancestor(of: find.text(cjk), matching: find.byType(KkBox)).first);

const Key _shot = ValueKey<String>('shot');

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

/// The wall of six windows in a grid cell of [rows] row units (48px each, 8px apart), 409px wide.
Widget _inCell(int rows, {ValueChanged<int>? onTileTap}) => KkGrid(
  columns: 4,
  children: <Widget>[
    KkCell(
      span: 4,
      rows: rows,
      child: KkAnnunciator(tiles: _tiles, columns: 3, boot: false, onTileTap: onTileTap),
    ),
  ],
);

void main() {
  setUpAll(loadKkFonts);

  group('KkAlarmState', () {
    test('acknowledge, clear and reset walk the annunciator sequence', () {
      expect(KkAlarmState.alarm.acknowledged, KkAlarmState.ack);
      expect(KkAlarmState.ack.cleared, KkAlarmState.rtn);
      expect(KkAlarmState.rtn.reset, KkAlarmState.normal);
      // The whole loop.
      expect(KkAlarmState.alarm.acknowledged.cleared.reset, KkAlarmState.normal);
    });

    test('steps taken out of turn change nothing', () {
      for (final KkAlarmState s in KkAlarmState.values) {
        if (s != KkAlarmState.alarm) expect(s.acknowledged, s);
        if (s != KkAlarmState.ack) expect(s.cleared, s);
        if (s != KkAlarmState.rtn) expect(s.reset, s);
      }
      // An alarm nobody acknowledged keeps flashing when the condition clears.
      expect(KkAlarmState.alarm.cleared, KkAlarmState.alarm);
    });

    test('an alarm whose condition is gone rings back as soon as it is acknowledged', () {
      // The condition cleared while the window was still flashing: that changes nothing yet.
      final KkAlarmState latched = KkAlarmState.alarm.cleared;
      expect(latched, KkAlarmState.alarm);
      // Acknowledged as standing, it would stay lit for a condition that does not clear a second time.
      expect(latched.acknowledge(standing: false), KkAlarmState.rtn);
      expect(latched.acknowledge(standing: false).reset, KkAlarmState.normal);
      // While the condition stands it is the plain acknowledgement, and out of turn it changes nothing.
      for (final KkAlarmState s in KkAlarmState.values) {
        expect(s.acknowledge(), s.acknowledged);
        if (s != KkAlarmState.alarm) expect(s.acknowledge(standing: false), s);
      }
    });

    test('only flashing and ring-back windows are actionable', () {
      expect(
        KkAlarmState.values.where((KkAlarmState s) => s.isActionable),
        <KkAlarmState>[KkAlarmState.alarm, KkAlarmState.rtn],
      );
    });

    test('withState keeps everything else', () {
      const KkAlarmTile t = KkAlarmTile(code: 'A-02', cjk: '水圧', en: 'pressure', level: KkLevel.caution);
      expect(
        t.withState(KkAlarmState.alarm),
        const KkAlarmTile(code: 'A-02', cjk: '水圧', en: 'pressure', level: KkLevel.caution, state: KkAlarmState.alarm),
      );
    });
  });

  testWidgets('lays windows out in equal columns, 3px apart, 68px tall at least', (WidgetTester tester) async {
    await pumpKk(tester, const KkBox(width: 409, child: KkAnnunciator(tiles: _tiles, columns: 3)));
    final Rect grid = tester.getRect(find.byType(KkAnnunciator));
    // 1 border + 3 padding + 2 rows of 68 + 3 gap + 3 padding + 1 border.
    expect(grid.size, const Size(409, 147));
    Rect window(String cjk) => tester.getRect(find.ancestor(of: find.text(cjk), matching: find.byType(KkBox)).first);
    // (409 − 2 − 6 − 2×3) / 3 = 131.67.
    expect(window('電源').width, closeTo(131.667, 0.01));
    expect(window('電源').height, 68);
    expect(window('電源').topLeft, grid.topLeft + const Offset(4, 4));
    expect(window('水圧').left - window('電源').right, closeTo(3, 1e-6));
    expect(window('通信').top - window('電源').bottom, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a parent lower than the rows cuts them off at the edge of the wall', (WidgetTester tester) async {
    const KkColors c = KkColors.standby;
    final List<int> taps = <int>[];
    await pumpKk(
      tester,
      RepaintBoundary(
        key: _shot,
        // A cell of two row units is 104px high; the two rows of windows need 147px.
        child: KkBox(
          width: 409,
          height: 200,
          alignment: Alignment.topLeft,
          child: _inCell(2, onTileTap: taps.add),
        ),
      ),
    );
    final Rect wall = tester.getRect(find.byType(KkAnnunciator));
    expect(wall, const Rect.fromLTWH(0, 0, 409, 104));
    // The rows keep their height. The second one starts 3px under the first and would end 39px under the wall.
    expect(_window(tester, '電源'), const Rect.fromLTRB(4, 4, 135.66666666666666, 72));
    final Rect last = _window(tester, '試験');
    expect(last.top, 75);
    expect(last.height, 68);

    // The lamp test window is filled with ink. It shows down to the border of the wall and nowhere under it.
    final Color Function(Offset at) at = await _shoot(tester);
    final double x = last.left + 12;
    expect(at(Offset(x, 90)), c.ink, reason: 'inside the wall');
    expect(at(Offset(x, 101.5)), c.ink, reason: 'over the padding of the wall');
    expect(at(Offset(x, 103.5)), c.line, reason: 'the border of the wall');
    const Color nothing = Color(0x00000000);
    expect(at(Offset(x, 110)), nothing, reason: 'under the wall');
    expect(at(Offset(x, 140)), nothing, reason: 'under the wall, where the row would end');

    // What shows is pressed, what is cut off is not.
    await tester.tapAt(Offset(x, 90));
    expect(taps, <int>[5]);
    await tester.tapAt(Offset(x, 101.5));
    expect(taps, <int>[5, 5]);
    await tester.tapAt(Offset(x, 110));
    await tester.tapAt(Offset(x, 140));
    expect(taps, <int>[5, 5]);
  });

  testWidgets('a parent taller than the rows makes every row taller by the same amount', (WidgetTester tester) async {
    final List<int> taps = <int>[];
    // A cell of five row units is 272px high: 125px more than the two rows of windows need.
    await pumpKk(tester, KkBox(width: 409, child: _inCell(5, onTileTap: taps.add)));
    expect(tester.getRect(find.byType(KkAnnunciator)), const Rect.fromLTWH(0, 0, 409, 272));
    // 62.5px each, to the whole pixel: 63 and 62. The last row ends 4px above the bottom of the wall.
    for (final String cjk in <String>['電源', '水圧', '水温']) {
      expect(_window(tester, cjk).top, 4, reason: cjk);
      expect(_window(tester, cjk).height, 68 + 63, reason: cjk);
    }
    for (final String cjk in <String>['通信', '排気', '試験']) {
      expect(_window(tester, cjk).top, 4 + 131 + 3, reason: cjk);
      expect(_window(tester, cjk).bottom, 272 - 4, reason: cjk);
    }
    // The titles stay in the middle of their window (between its 14px and 8px of padding).
    final Rect first = _window(tester, '電源');
    final double title = (tester.getRect(find.text('電源')).top + tester.getRect(find.text('POWER')).bottom) / 2;
    expect(title, closeTo(first.center.dy + 3, 0.01));
    // All of a window is pressed.
    await tester.tapAt(first.bottomLeft + const Offset(3, -3));
    await tester.tapAt(_window(tester, '試験').bottomRight - const Offset(3, 3));
    expect(taps, <int>[0, 5]);

    // A minimum height does the same as a fixed one.
    await pumpKk(
      tester,
      const KkBox(width: 409, minHeight: 200, child: KkAnnunciator(tiles: _tiles, columns: 3, boot: false)),
    );
    expect(tester.getSize(find.byType(KkAnnunciator)).height, 200);
    // (200 − 147) / 2 = 26.5: 27 and 26.
    expect(_window(tester, '電源').height, 68 + 27);
    expect(_window(tester, '試験').bottom, 200 - 4);
  });

  testWidgets('the focus ring of a window at the edge of the wall is not cut off', (WidgetTester tester) async {
    const KkColors c = KkColors.standby;
    await pumpKk(
      tester,
      RepaintBoundary(
        key: _shot,
        child: KkBox(width: 409, child: _inCell(5, onTileTap: (int index) {})),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final Rect first = _window(tester, '電源');
    final Color Function(Offset at) at = await _shoot(tester);
    // 2px wide, 1px away from the window: it lies on the 3px of padding between the window and the border.
    for (final Offset point in <Offset>[
      Offset(first.left - 1.5, first.center.dy),
      Offset(first.left - 2.5, first.center.dy),
      Offset(first.center.dx, first.top - 2.5),
    ]) {
      expect(at(point), c.focus, reason: 'at $point');
    }
    expect(at(Offset(first.left - 3.5, first.center.dy)), c.line, reason: 'the border stays');
  });

  testChecked('the wall agrees with its own dry layout and baseline in any parent', (WidgetTester tester) async {
    const KkAnnunciator wall = KkAnnunciator(tiles: _tiles, columns: 4, boot: false);
    // Lower than the rows, taller, neither, and a height that is only limited.
    for (final Widget parent in const <Widget>[
      KkBox(width: 500, height: 90, child: wall),
      KkBox(width: 500, height: 301, child: wall),
      KkBox(width: 500, child: wall),
      KkBox(width: 500, maxHeight: 100, child: wall),
    ]) {
      await pumpKk(tester, parent);
      expect(tester.takeException(), isNull);
    }
    expect(tester.getSize(find.byType(KkAnnunciator)), const Size(500, 100));
    // No windows: the border and the 3px inside it, whether the wall is given a size or not.
    await pumpKk(tester, const KkBox(width: 500, child: KkAnnunciator(tiles: <KkAlarmTile>[], boot: false)));
    expect(tester.getSize(find.byType(KkAnnunciator)), const Size(500, 8));
    await pumpKk(tester, const KkAnnunciator(tiles: <KkAlarmTile>[], boot: false));
    expect(tester.getSize(find.byType(KkAnnunciator)), const Size(8, 8));
    await pumpKk(
      tester,
      const KkBox(width: 500, height: 60, child: KkAnnunciator(tiles: <KkAlarmTile>[], boot: false)),
    );
    expect(tester.getSize(find.byType(KkAnnunciator)), const Size(500, 60));
    expect(tester.takeException(), isNull);
    // No limit to the width: every row is as wide as the widest. The second row has two windows and two gaps.
    await pumpKk(tester, const KkRow(shrinkWrap: true, cross: KkCrossAlign.baseline, children: <Widget>[wall]));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(KkAnnunciator)).height, 147);
    expect(_window(tester, '排気').left, _window(tester, '電源').left);
    expect(_window(tester, '排気').width, closeTo(_window(tester, '電源').width, 1e-6));
    expect(_window(tester, '通信').right, tester.getRect(find.byType(KkAnnunciator)).right - 4);
  });

  testWidgets('each state has its own look', (WidgetTester tester) async {
    await pumpKk(tester, const KkBox(width: 600, child: KkAnnunciator(tiles: _tiles, columns: 3)));
    const KkColors c = KkColors.standby;
    expect(_fill(tester, '電源'), c.bg200);
    expect(_ink(tester, '電源'), c.inkFaint);
    // Alarm in its lit phase (motion is off, so it stays lit).
    expect(_fill(tester, '水圧'), c.alert);
    expect(_ink(tester, '水圧'), c.onFill);
    // Acknowledged, with a caution level.
    expect(_fill(tester, '水温'), c.caution);
    expect(_ink(tester, '水温'), c.onFill);
    // Ring-back: dark ground, coloured text.
    expect(_fill(tester, '通信'), c.bg200);
    expect(_ink(tester, '通信'), c.alert);
    // Lamp test.
    expect(_fill(tester, '試験'), c.ink);
    expect(_ink(tester, '試験'), c.bg000);
  });

  testWidgets('an alarm flashes every 0.5s and a ring-back blinks its border every 1.2s', (
    WidgetTester tester,
  ) async {
    await pumpKk(
      tester,
      const KkBox(width: 600, child: KkAnnunciator(tiles: _tiles, columns: 3, boot: false)),
      motion: true,
    );
    const KkColors c = KkColors.standby;
    bool ringBack() {
      final CustomPaint paint = tester.widget(
        find.ancestor(of: find.text('通信'), matching: find.byType(CustomPaint)).first,
      );
      // ignore: avoid_dynamic_calls
      return (paint.foregroundPainter! as dynamic).inset != null;
    }

    await tester.pump(const Duration(milliseconds: 100));
    expect(_fill(tester, '水圧'), c.alert);
    expect(_ink(tester, '水圧'), c.onFill);
    expect(ringBack(), isTrue);

    await tester.pump(const Duration(milliseconds: 250)); // 0.35s
    expect(_fill(tester, '水圧'), c.bg200);
    expect(_ink(tester, '水圧'), c.alert);
    expect(ringBack(), isTrue);

    await tester.pump(const Duration(milliseconds: 250)); // 0.60s
    expect(_fill(tester, '水圧'), c.alert);
    expect(ringBack(), isFalse);

    await tester.pump(const Duration(milliseconds: 700)); // 1.30s
    expect(ringBack(), isTrue);
    // Steady states never change.
    expect(_fill(tester, '水温'), c.caution);
    expect(_fill(tester, '電源'), c.bg200);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pressing a flashing window acknowledges; pressing a ring-back resets', (WidgetTester tester) async {
    final List<String> calls = <String>[];
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkAnnunciator(
          tiles: _tiles,
          columns: 3,
          onAcknowledge: (int i) => calls.add('ack $i'),
          onReset: (int i) => calls.add('reset $i'),
        ),
      ),
    );
    await tester.tap(find.text('電源'));
    await tester.tap(find.text('水温'));
    await tester.tap(find.text('試験'));
    expect(calls, isEmpty, reason: 'normal, acknowledged and test windows do nothing');
    await tester.tap(find.text('水圧'));
    expect(calls, <String>['ack 1']);
    await tester.tap(find.text('通信'));
    expect(calls, <String>['ack 1', 'reset 3']);
  });

  testWidgets('drives a full alarm cycle through its callbacks', (WidgetTester tester) async {
    List<KkAlarmTile> tiles = <KkAlarmTile>[const KkAlarmTile(code: 'A-02', cjk: '水圧', state: KkAlarmState.alarm)];
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 300,
            child: KkAnnunciator(
              tiles: tiles,
              columns: 1,
              onAcknowledge: (int i) => setState(() => tiles = <KkAlarmTile>[tiles[i].withState(tiles[i].state.acknowledged)]),
              onReset: (int i) => setState(() => tiles = <KkAlarmTile>[tiles[i].withState(tiles[i].state.reset)]),
            ),
          );
        },
      ),
    );
    const KkColors c = KkColors.standby;
    await tester.tap(find.text('水圧'));
    await tester.pump();
    expect(tiles.single.state, KkAlarmState.ack);
    expect(_fill(tester, '水圧'), c.alert);

    // Pressing an acknowledged window does nothing; the process has to clear.
    await tester.tap(find.text('水圧'));
    await tester.pump();
    expect(tiles.single.state, KkAlarmState.ack);

    rebuild(() => tiles = <KkAlarmTile>[tiles.single.withState(tiles.single.state.cleared)]);
    await tester.pump();
    expect(_fill(tester, '水圧'), c.bg200);
    expect(_ink(tester, '水圧'), c.alert);

    await tester.tap(find.text('水圧'));
    await tester.pump();
    expect(tiles.single.state, KkAlarmState.normal);
    expect(_ink(tester, '水圧'), c.inkFaint);
  });

  testWidgets('an alarm that clears before it is acknowledged goes out through the callbacks', (
    WidgetTester tester,
  ) async {
    const KkColors c = KkColors.standby;
    KkAlarmTile tile = const KkAlarmTile(code: 'A-02', cjk: '水圧', state: KkAlarmState.alarm);
    // What the plant says: whether the pressure is still low.
    bool standing = true;
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 300,
            child: KkAnnunciator(
              tiles: <KkAlarmTile>[tile],
              columns: 1,
              onAcknowledge: (int i) =>
                  setState(() => tile = tile.withState(tile.state.acknowledge(standing: standing))),
              onReset: (int i) => setState(() => tile = tile.withState(tile.state.reset)),
            ),
          );
        },
      ),
    );
    // The pressure comes back by itself. Nobody has seen the alarm yet, so the window keeps flashing.
    rebuild(() {
      standing = false;
      tile = tile.withState(tile.state.cleared);
    });
    await tester.pump();
    expect(tile.state, KkAlarmState.alarm);
    expect(_fill(tester, '水圧'), c.alert);

    // Acknowledged, it has nothing left to wait for: it rings back at once and can be reset.
    await tester.tap(find.text('水圧'));
    await tester.pump();
    expect(tile.state, KkAlarmState.rtn);
    expect(_fill(tester, '水圧'), c.bg200);
    expect(_ink(tester, '水圧'), c.alert);
    await tester.tap(find.text('水圧'));
    await tester.pump();
    expect(tile.state, KkAlarmState.normal);
    expect(_ink(tester, '水圧'), c.inkFaint);
  });

  testWidgets('onTileTap hears every window', (WidgetTester tester) async {
    final List<int> taps = <int>[];
    await pumpKk(
      tester,
      KkBox(width: 600, child: KkAnnunciator(tiles: _tiles, columns: 3, onTileTap: taps.add)),
    );
    await tester.tap(find.text('電源'));
    await tester.tap(find.text('試験'));
    expect(taps, <int>[0, 5]);
  });

  testWidgets('arrow keys move between windows; Enter presses the focused one', (WidgetTester tester) async {
    final List<String> calls = <String>[];
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkAnnunciator(
          tiles: _tiles,
          columns: 3,
          onAcknowledge: (int i) => calls.add('ack $i'),
          onReset: (int i) => calls.add('reset $i'),
        ),
      ),
    );
    int focused() {
      final List<Element> windows = find
          .descendant(of: find.byType(KkAnnunciator), matching: find.byType(FocusableActionDetector))
          .evaluate()
          .toList();
      return windows.indexWhere((Element e) => Focus.of(e, scopeOk: true).hasPrimaryFocus || _hasFocus(e));
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focused(), 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused(), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(calls, <String>['ack 1']);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focused(), 4);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(focused(), 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls, <String>['ack 1', 'reset 3']);
    // Up from the second row goes to the first; further up stays put.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focused(), 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focused(), 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(focused(), 5);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused(), 5);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(focused(), 0);
  });

  testWidgets('at the edges of the wall the arrow keys take the focus on to what lies beyond', (
    WidgetTester tester,
  ) async {
    final Map<String, FocusNode> nodes = <String, FocusNode>{
      for (final String name in <String>['above', 'before', 'after', 'below']) name: FocusNode(debugLabel: name),
    };
    addTearDown(() {
      for (final FocusNode node in nodes.values) {
        node.dispose();
      }
    });
    Widget button(String name) => KkButton(label: name, focusNode: nodes[name], onPressed: () {});
    Widget page(List<KkAlarmTile> tiles) => KkBox(
      width: 600,
      child: KkColumn(
        shrinkWrap: true,
        gap: 8,
        cross: KkCrossAlign.center,
        children: <Widget>[
          button('above'),
          KkRow(
            gap: 8,
            children: <Widget>[
              button('before'),
              KkExpanded(child: KkAnnunciator(tiles: tiles, columns: 3)),
              button('after'),
            ],
          ),
          button('below'),
        ],
      ),
    );
    String? focus() => FocusManager.instance.primaryFocus?.debugLabel;
    Future<String?> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
      return focus();
    }

    await pumpKk(tester, page(_tiles));
    nodes['above']!.requestFocus();
    await tester.pump();
    // Down the middle column and out at the bottom.
    expect(await press(LogicalKeyboardKey.arrowDown), 'KkAnnunciator tile 1');
    expect(await press(LogicalKeyboardKey.arrowDown), 'KkAnnunciator tile 4');
    expect(await press(LogicalKeyboardKey.arrowDown), 'below');
    // And back up, out at the top.
    expect(await press(LogicalKeyboardKey.arrowUp), 'KkAnnunciator tile 4');
    expect(await press(LogicalKeyboardKey.arrowUp), 'KkAnnunciator tile 1');
    expect(await press(LogicalKeyboardKey.arrowUp), 'above');
    // Left of the first window and right of the last one.
    expect(await press(LogicalKeyboardKey.arrowDown), 'KkAnnunciator tile 1');
    expect(await press(LogicalKeyboardKey.home), 'KkAnnunciator tile 0');
    expect(await press(LogicalKeyboardKey.arrowLeft), 'before');
    expect(await press(LogicalKeyboardKey.arrowRight), 'KkAnnunciator tile 0');
    expect(await press(LogicalKeyboardKey.end), 'KkAnnunciator tile 5');
    expect(await press(LogicalKeyboardKey.arrowRight), 'after');
    // Inside the wall the keys still go from window to window, row after row.
    expect(await press(LogicalKeyboardKey.arrowLeft), 'KkAnnunciator tile 5');
    expect(await press(LogicalKeyboardKey.arrowLeft), 'KkAnnunciator tile 4');
    expect(await press(LogicalKeyboardKey.arrowLeft), 'KkAnnunciator tile 3');
    expect(await press(LogicalKeyboardKey.arrowLeft), 'KkAnnunciator tile 2');
    expect(await press(LogicalKeyboardKey.arrowRight), 'KkAnnunciator tile 3');

    // A last row that is not full: there is no window under the third column, so the app's traversal takes
    // the nearest thing below it, which is the last window.
    await pumpKk(tester, page(_tiles.sublist(0, 5)));
    expect(await press(LogicalKeyboardKey.arrowLeft), 'KkAnnunciator tile 2');
    expect(await press(LogicalKeyboardKey.arrowDown), 'KkAnnunciator tile 4');
    expect(await press(LogicalKeyboardKey.arrowDown), 'below');
  });

  testWidgets('a window is one semantics node: its name, its role and the focus go together', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pumpKk(
      tester,
      KkBox(
        width: 520,
        child: KkAnnunciator(
          columns: 2,
          tiles: const <KkAlarmTile>[
            KkAlarmTile(code: 'A-01', cjk: '電源', en: 'power'),
            KkAlarmTile(code: 'A-02', cjk: '水圧', en: 'pressure', state: KkAlarmState.alarm),
          ],
          onAcknowledge: (int index) {},
        ),
      ),
    );
    const String normal = 'A-01 電源 power normal';
    const String alarm = 'A-02 水圧 pressure alarm';
    SemanticsNode window(String label) => tester.getSemantics(find.bySemanticsLabel(label));

    // Both can take the focus, the one that can be pressed is a button.
    expect(
      window(normal),
      isSemantics(label: normal, isButton: false, hasTapAction: false, isFocusable: true, hasFocusAction: true),
    );
    expect(
      window(alarm),
      isSemantics(label: alarm, isButton: true, hasTapAction: true, isFocusable: true, hasFocusAction: true),
    );
    expect(window(normal), isSemantics(isFocused: false));
    expect(window(alarm), isSemantics(isFocused: false));

    // The node that is focused is the one with the name.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(window(normal), isSemantics(label: normal, isFocused: true));
    expect(window(alarm), isSemantics(isFocused: false));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(window(normal), isSemantics(isFocused: false));
    expect(window(alarm), isSemantics(label: alarm, isButton: true, hasTapAction: true, isFocused: true));

    // Nothing else speaks for a window: no node under it, none between it and the wall.
    expect(window(normal).childrenCount, 0);
    expect(window(alarm).childrenCount, 0);
    expect(window(alarm).parent, window(normal).parent);
    expect(window(alarm).parent, isNot(isSemantics(isFocusable: true)));
    handle.dispose();
  });

  testWidgets('the number of windows can change; odd input does not throw', (WidgetTester tester) async {
    await pumpKk(tester, const KkBox(width: 600, child: KkAnnunciator(tiles: _tiles)));
    await pumpKk(tester, KkBox(width: 600, child: KkAnnunciator(tiles: _tiles.sublist(0, 2))));
    expect(tester.takeException(), isNull);
    await pumpKk(tester, const KkBox(width: 600, child: KkAnnunciator(tiles: <KkAlarmTile>[])));
    expect(tester.takeException(), isNull);
    await pumpKk(
      tester,
      KkBox(
        width: 24,
        height: 10,
        child: KkAnnunciator(
          columns: 5,
          tiles: <KkAlarmTile>[
            KkAlarmTile(code: 'A-VERY-LONG-CODE', cjk: '冷却水圧' * 6, en: 'coolant pressure ' * 6, state: KkAlarmState.rtn),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // In a roomy box it stays as tall as its rows need.
    await pumpKk(tester, const KkBox(width: 600, child: KkAnnunciator(tiles: _tiles, columns: 3)));
    expect(tester.getSize(find.byType(KkAnnunciator)).height, 147);
  });
}

bool _hasFocus(Element detector) {
  bool found = false;
  void visit(Element e) {
    final Widget w = e.widget;
    if (w is Focus && w.focusNode != null && w.focusNode!.hasPrimaryFocus) found = true;
    if (!found) e.visitChildren(visit);
  }

  detector.visitChildren(visit);
  return found;
}
