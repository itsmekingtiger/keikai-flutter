import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart' hide KkSlider, KkSliderMark;

import '../../layout/layout_util.dart' show testChecked;
import '../../support/harness.dart';
import '../../controls/util.dart';
import 'mut_slider.dart';

/// The 22px track row of the slider under test.
Finder _track() => find.descendant(of: find.byType(KkSlider), matching: find.byType(CustomPaint)).first;

/// The focus node of the slider under test.
FocusNode _node(WidgetTester tester) => Focus.of(tester.element(_track()));

/// Whether the focus ring of the slider under test shows.
bool _ring(WidgetTester tester) => ringOf(tester, find.byType(KkSlider)).visible;

/// One press and release of the left mouse button at [at].
Future<void> _click(WidgetTester tester, Offset at) async {
  final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: at);
  await mouse.down(at);
  await mouse.up();
  await mouse.removePointer();
}

/// A 208px wide slider: 8px thumb, so 200px of travel, 2px per unit on 0…100.
Widget _slider({
  double initial = 20,
  double min = 0,
  double max = 100,
  int? divisions,
  ValueChanged<double>? onChanged,
  ValueChanged<double>? onStart,
  ValueChanged<double>? onEnd,
  bool autofocus = false,
  FocusNode? focusNode,
}) {
  return KkBox(
    width: 208,
    child: Hold<double>(
      initial: initial,
      onChanged: onChanged,
      builder: (BuildContext context, double value, ValueChanged<double> set) => KkSlider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        en: 'gain',
        autofocus: autofocus,
        focusNode: focusNode,
        onChanged: set,
        onChangeStart: onStart,
        onChangeEnd: onEnd,
      ),
    ),
  );
}

void main() {
  setUpAll(loadKkFonts);

  group('KkSlider maths', () {
    test('snap clamps to the range and snaps to divisions', () {
      expect(KkSlider.snap(50), 50);
      expect(KkSlider.snap(-10), 0);
      expect(KkSlider.snap(140), 100);
      expect(KkSlider.snap(double.nan), 0);
      expect(KkSlider.snap(double.infinity), 100);
      expect(KkSlider.snap(44, divisions: 10), 40);
      expect(KkSlider.snap(45, divisions: 10), 50);
      expect(KkSlider.snap(2.4, min: -6, max: 6, divisions: 12), 2);
      expect(KkSlider.snap(-5.6, min: -6, max: 6, divisions: 12), -6);
      expect(KkSlider.snap(0.34, min: 0, max: 1, divisions: 4), 0.25);
      expect(KkSlider.snap(99.9, divisions: 3), 100);
    });

    test('valueAt: the centre of the thumb follows the pointer', () {
      expect(KkSlider.valueAt(4, 208), 0);
      expect(KkSlider.valueAt(0, 208), 0);
      expect(KkSlider.valueAt(-50, 208), 0);
      expect(KkSlider.valueAt(104, 208), 50);
      expect(KkSlider.valueAt(204, 208), 100);
      expect(KkSlider.valueAt(999, 208), 100);
      expect(KkSlider.valueAt(54, 208, divisions: 4), 25);
      expect(KkSlider.valueAt(104, 208, min: -6, max: 6), 0);
      // No travel at all: the value stays at the minimum.
      expect(KkSlider.valueAt(10, 8), 0);
      expect(KkSlider.valueAt(10, 0, min: 3, max: 9), 3);
    });

    test('formatValue keeps a fixed digit count', () {
      expect(KkSlider.formatValue(42), '042');
      expect(KkSlider.formatValue(100), '100');
      expect(KkSlider.formatValue(0), '000');
      expect(KkSlider.formatValue(7, max: 10), '07');
      expect(KkSlider.formatValue(2, min: -6, max: 6), '2');
      expect(KkSlider.formatValue(-2, min: -6, max: 6), '-2');
      expect(KkSlider.formatValue(42.66, fractionDigits: 1), '042.7');
      expect(KkSlider.formatValue(0.5, max: 1, fractionDigits: 2), '0.50');
      expect(KkSlider.formatValue(-0.001, min: -6, max: 6), '0', reason: 'no negative zero');
      expect(KkSlider.formatValue(-40, min: -100, max: 0), '-040');
    });

    test('a slider needs max > min and positive divisions', () {
      expect(() => KkSlider(value: 0, min: 5, max: 5), throwsAssertionError);
      expect(() => KkSlider(value: 0, divisions: 0), throwsAssertionError);
    });
  });

  group('KkSlider', () {
    testWidgets('a tap moves the thumb there', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(onChanged: changes.add));
      final Offset origin = tester.getTopLeft(_track());
      await tester.tapAt(origin + const Offset(104, 11));
      await tester.pump();
      expect(changes, <double>[50]);
      expect(find.text('050'), findsOneWidget);
      await tester.tapAt(origin + const Offset(2, 11));
      await tester.pump();
      expect(changes.last, 0);
      await tester.tapAt(origin + const Offset(207, 11));
      await tester.pump();
      expect(changes.last, 100);
    });

    testWidgets('a drag follows the pointer and reports start and end', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      final List<double> starts = <double>[];
      final List<double> ends = <double>[];
      await pumpKk(tester, _slider(onChanged: changes.add, onStart: starts.add, onEnd: ends.add));
      final Offset origin = tester.getTopLeft(_track());
      await tester.dragFrom(origin + const Offset(54, 11), const Offset(100, 0));
      await tester.pump();
      expect(changes.last, 75);
      expect(starts, <double>[20]);
      expect(ends, <double>[75]);
      // Every reported value lies on the way.
      expect(changes.every((double v) => v >= 20 && v <= 75), isTrue);
    });

    testWidgets('a tap is a whole gesture: start, change, end', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        _slider(
          onChanged: (double v) => log.add('change $v'),
          onStart: (double v) => log.add('start $v'),
          onEnd: (double v) => log.add('end $v'),
        ),
      );
      final Offset origin = tester.getTopLeft(_track());
      await tester.tapAt(origin + const Offset(104, 11));
      await tester.pump();
      expect(log, <String>['start 20.0', 'change 50.0', 'end 50.0']);

      // A press on the thumb changes nothing, but it is still a gesture.
      log.clear();
      await tester.tapAt(origin + const Offset(104, 11));
      await tester.pump();
      expect(log, <String>['start 50.0', 'end 50.0']);
    });

    testWidgets('a press that turns into a drag starts once and ends once', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        _slider(
          onChanged: (double v) => log.add('change $v'),
          onStart: (double v) => log.add('start $v'),
          onEnd: (double v) => log.add('end $v'),
        ),
      );
      final Offset origin = tester.getTopLeft(_track());
      final TestGesture gesture = await tester.startGesture(origin + const Offset(104, 11));
      // Held still, the press is recognised and the thumb jumps under it.
      await tester.pump(const Duration(milliseconds: 150));
      expect(log, <String>['start 20.0', 'change 50.0']);
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(log.first, 'start 20.0');
      expect(log.last, 'end 75.0');
      expect(log.where((String line) => line.startsWith('start')), hasLength(1));
      expect(log.where((String line) => line.startsWith('end')), hasLength(1));
      expect(find.text('075'), findsOneWidget);
    });

    testWidgets('a press held still and let go ends with the value it set', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        _slider(
          onChanged: (double v) => log.add('change $v'),
          onStart: (double v) => log.add('start $v'),
          onEnd: (double v) => log.add('end $v'),
        ),
      );
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(164, 11));
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.up();
      await tester.pump();
      expect(log, <String>['start 20.0', 'change 80.0', 'end 80.0']);
    });

    testWidgets('a press lost to a scroll view still ends', (WidgetTester tester) async {
      final List<String> log = <String>[];
      final ScrollController scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pumpKk(
        tester,
        KkScroll(
          controller: scroll,
          child: KkColumn(
            shrinkWrap: true,
            cross: KkCrossAlign.start,
            children: <Widget>[
              _slider(
                onChanged: (double v) => log.add('change $v'),
                onStart: (double v) => log.add('start $v'),
                onEnd: (double v) => log.add('end $v'),
              ),
              const KkBox(width: 10, height: 1200),
            ],
          ),
        ),
      );
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      expect(log, <String>['start 20.0', 'change 50.0']);
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(log, <String>['start 20.0', 'change 50.0', 'end 50.0']);
      expect(scroll.offset, greaterThan(0));
      await gesture.up();
      await tester.pump();
      expect(log, hasLength(3));
    });

    testWidgets('a key step is a whole gesture too', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        _slider(
          initial: 99,
          autofocus: true,
          onChanged: (double v) => log.add('change $v'),
          onStart: (double v) => log.add('start $v'),
          onEnd: (double v) => log.add('end $v'),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(log, <String>['start 99.0', 'change 100.0', 'end 100.0']);
      // At the end of the range there is nothing to start.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(log, hasLength(3));
    });

    testWidgets('a key during a press belongs to that press', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        _slider(
          autofocus: true,
          onChanged: (double v) => log.add('change $v'),
          onStart: (double v) => log.add('start $v'),
          onEnd: (double v) => log.add('end $v'),
        ),
      );
      await tester.pump();
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(log, <String>['start 20.0', 'change 50.0', 'change 51.0', 'end 51.0']);
    });

    testWidgets('an owner that declines a change is asked again from the value shown', (WidgetTester tester) async {
      final List<double> asked = <double>[];
      // The owner records the request and never rebuilds.
      await pumpKk(
        tester,
        KkBox(
          width: 208,
          child: KkSlider(value: 50, en: 'gain', autofocus: true, onChanged: asked.add),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(asked, <double>[51, 51, 49]);
      expect(find.text('050'), findsOneWidget);
      // The same for a pointer: the declined value can be asked for again.
      asked.clear();
      final Offset at = tester.getTopLeft(_track()) + const Offset(164, 11);
      await tester.tapAt(at);
      await tester.pump();
      await tester.tapAt(at);
      await tester.pump();
      expect(asked, <double>[80, 80]);
    });

    testWidgets('removed with a pointer on it: it ends quietly', (WidgetTester tester) async {
      final List<String> log = <String>[];
      bool show = true;
      double value = 20;
      late StateSetter rebuild;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            if (!show) return const KkBox(width: 208, height: 22);
            return KkBox(
              width: 208,
              child: KkSlider(
                value: value,
                en: 'gain',
                onChanged: (double v) => setState(() => value = v),
                onChangeStart: (double v) => log.add('start $v'),
                // An owner that rebuilds when the gesture ends, as one that
                // commits the value would.
                onChangeEnd: (double v) => setState(() => log.add('end $v')),
              ),
            );
          },
        ),
      );
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      expect(log, <String>['start 20.0']);
      expect(value, 50);
      rebuild(() => show = false);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(log, <String>['start 20.0']);
    });

    testWidgets('disabled under the pointer: the gesture ends there, and its owner is told', (
      WidgetTester tester,
    ) async {
      final List<String> log = <String>[];
      bool enabled = true;
      double value = 20;
      late StateSetter rebuild;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkBox(
              width: 208,
              child: KkSlider(
                value: value,
                en: 'gain',
                enabled: enabled,
                onChanged: (double v) => setState(() => value = v),
                onChangeStart: (double v) => log.add('start $v'),
                // An owner that rebuilds when the gesture ends, as one that
                // commits the value would. It cannot be called while it builds.
                onChangeEnd: (double v) => setState(() => log.add('end $v')),
              ),
            );
          },
        ),
      );
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      expect(value, 50);
      expect(log, <String>['start 20.0']);
      rebuild(() => enabled = false);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(log, <String>['start 20.0', 'end 50.0'], reason: 'the start is answered once the frame is built');
      // What the pointer does from here on is nobody's business.
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      rebuild(() {});
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(value, 50);
      expect(log, <String>['start 20.0', 'end 50.0']);
      // Enabled again, it works as before.
      rebuild(() => enabled = true);
      await tester.pump();
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(164, 11));
      await tester.pump();
      expect(value, 80);
      expect(log, <String>['start 20.0', 'end 50.0', 'start 50.0', 'end 80.0']);
    });

    testWidgets('disabled during a drag: an owner that commits on release is not left with the value', (
      WidgetTester tester,
    ) async {
      // The owner shows the value under the thumb while it moves and hands it
      // on when the gesture ends.
      double? moving;
      double committed = 20;
      bool offline = false;
      late StateSetter rebuild;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkBox(
              width: 208,
              child: KkSlider(
                value: moving ?? committed,
                en: 'limit',
                // Both ways of switching a slider off.
                enabled: !offline,
                onChanged: offline ? null : (double v) => setState(() => moving = v),
                onChangeEnd: (double v) => setState(() {
                  committed = v;
                  moving = null;
                }),
              ),
            );
          },
        ),
      );
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(moving, 80);
      expect(committed, 20);

      rebuild(() => offline = true);
      await tester.pump();
      expect(moving, isNull, reason: 'the gesture is over: its end was due');
      expect(committed, 80, reason: 'with the last value the pointer set');
      await tester.pump();
      expect(find.text('080'), findsOneWidget);
      await gesture.up();
      await tester.pump();
      rebuild(() => offline = false);
      await tester.pump();
      expect(moving, isNull);
      expect(committed, 80);
      expect(tester.takeException(), isNull);
    });

    testWidgets('disabled and removed in one frame: it ends quietly', (WidgetTester tester) async {
      final List<String> log = <String>[];
      bool enabled = true;
      double value = 20;
      late StateSetter rebuild;
      final ScrollController scroll = ScrollController();
      addTearDown(scroll.dispose);
      // A lazy list drops its items while it is laid out, which comes after
      // the build of the frame: the slider is rebuilt disabled and then taken
      // away in one and the same frame, by a jump of the list.
      await pumpKk(
        tester,
        CustomScrollView(
          controller: scroll,
          slivers: <Widget>[
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (BuildContext context, int index) => SizedBox(
                  height: 200,
                  child: index != 0
                      ? null
                      : StatefulBuilder(
                          builder: (BuildContext context, StateSetter setState) {
                            rebuild = setState;
                            return Align(
                              alignment: Alignment.topLeft,
                              child: KkBox(
                                width: 208,
                                child: KkSlider(
                                  value: value,
                                  en: 'gain',
                                  enabled: enabled,
                                  onChanged: (double v) => setState(() => value = v),
                                  onChangeStart: (double v) => log.add('start $v'),
                                  onChangeEnd: (double v) => setState(() => log.add('end $v')),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                childCount: 20,
                addAutomaticKeepAlives: false,
              ),
            ),
          ],
        ),
      );
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      expect(log, <String>['start 20.0']);
      expect(value, 50);
      rebuild(() => enabled = false);
      scroll.jumpTo(2400);
      await tester.pump();
      expect(find.byType(KkSlider), findsNothing);
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(log, <String>['start 20.0'], reason: 'its owner is gone and cannot be called');
    });

    testWidgets('dragging past the ends clamps', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(onChanged: changes.add));
      final Offset origin = tester.getTopLeft(_track());
      await tester.dragFrom(origin + const Offset(44, 11), const Offset(600, 0));
      await tester.pump();
      expect(changes.last, 100);
      await tester.dragFrom(origin + const Offset(204, 11), const Offset(-600, 0));
      await tester.pump();
      expect(changes.last, 0);
    });

    testWidgets('a vertical drag is left to the scroll view', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      final ScrollController scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pumpKk(
        tester,
        KkScroll(
          controller: scroll,
          child: KkColumn(
            shrinkWrap: true,
            cross: KkCrossAlign.start,
            children: <Widget>[
              _slider(onChanged: changes.add),
              const KkBox(width: 10, height: 1200),
            ],
          ),
        ),
      );
      await tester.dragFrom(tester.getTopLeft(_track()) + const Offset(150, 11), const Offset(0, -120));
      await tester.pump();
      expect(changes, isEmpty);
      expect(scroll.offset, greaterThan(0));
    });

    testWidgets('divisions snap taps and drags to the steps', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(initial: 0, divisions: 4, onChanged: changes.add));
      final Offset origin = tester.getTopLeft(_track());
      await tester.tapAt(origin + const Offset(70, 11));
      await tester.pump();
      expect(changes, <double>[25]);
      await tester.tapAt(origin + const Offset(140, 11));
      await tester.pump();
      expect(changes.last, 75);
    });

    testWidgets('keys: arrows step, Page keys step ten, Home and End jump', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(initial: 50, autofocus: true, onChanged: changes.add));
      await tester.pump();
      Future<double> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
        return changes.last;
      }

      expect(await press(LogicalKeyboardKey.arrowRight), 51);
      expect(await press(LogicalKeyboardKey.arrowUp), 52);
      expect(await press(LogicalKeyboardKey.arrowLeft), 51);
      expect(await press(LogicalKeyboardKey.arrowDown), 50);
      expect(await press(LogicalKeyboardKey.pageUp), 60);
      expect(await press(LogicalKeyboardKey.pageDown), 50);
      expect(await press(LogicalKeyboardKey.home), 0);
      final int count = changes.length;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(changes.length, count, reason: 'already at the minimum: nothing to report');
      expect(await press(LogicalKeyboardKey.end), 100);
      expect(ringOf(tester, find.byType(KkSlider)).visible, isTrue);
      expect(ringOf(tester, find.byType(KkSlider)).offset, 4);
    });

    testWidgets('with a directional pad the up and down arrows move the focus, not the thumb', (
      WidgetTester tester,
    ) async {
      final FocusNode first = FocusNode(debugLabel: 'first');
      final FocusNode second = FocusNode(debugLabel: 'second');
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final List<String> changes = <String>[];
      // A remote control or a game pad: no Tab key, the arrows are all there is to move the focus with.
      await pumpKk(
        tester,
        Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(navigationMode: NavigationMode.directional),
            child: KkColumn(
              shrinkWrap: true,
              cross: KkCrossAlign.start,
              gap: 16,
              children: <Widget>[
                _slider(initial: 40, focusNode: first, onChanged: (double v) => changes.add('first $v')),
                _slider(initial: 40, focusNode: second, onChanged: (double v) => changes.add('second $v')),
              ],
            ),
          ),
        ),
      );
      first.requestFocus();
      await tester.pump();
      expect(first.hasPrimaryFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(second.hasPrimaryFocus, isTrue, reason: 'arrow down goes to the slider below');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(first.hasPrimaryFocus, isTrue, reason: 'and arrow up back');
      expect(changes, isEmpty);

      // Left and right are the slider's, as are the keys a pad does not have.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(changes, <String>['first 41.0', 'first 40.0', 'first 50.0', 'first 40.0', 'first 100.0', 'first 0.0']);
      // At the end of its range the slider keeps the left arrow: the focus stays.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(first.hasPrimaryFocus, isTrue);
      expect(changes, hasLength(6));
    });

    testWidgets('two key presses before a rebuild move two steps', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(initial: 50, autofocus: true, onChanged: changes.add));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes, <double>[51, 52]);
    });

    testWidgets('keys move one division at a time', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(
        tester,
        _slider(initial: 0, min: -6, max: 6, divisions: 12, autofocus: true, onChanged: changes.add),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes.last, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pump();
      expect(changes.last, -6, reason: 'ten divisions down, clamped');
    });

    testWidgets('disabled: nothing moves it', (WidgetTester tester) async {
      await pumpKk(tester, const KkBox(width: 208, child: KkSlider(value: 40, en: 'output')));
      final Offset origin = tester.getTopLeft(_track());
      await tester.tapAt(origin + const Offset(150, 11));
      await tester.dragFrom(origin + const Offset(84, 11), const Offset(60, 0));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.text('040'), findsOneWidget);
      expect(tester.takeException(), isNull);

      int calls = 0;
      await pumpKk(
        tester,
        KkBox(width: 208, child: KkSlider(value: 40, enabled: false, onChanged: (double v) => calls++)),
      );
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(150, 11));
      expect(calls, 0);
    });

    testWidgets('layout: 200 wide at least, a 22px track row, 12px marks, 8px gaps', (WidgetTester tester) async {
      // In a row the width is unbounded, so the slider falls back to its minimum.
      await pumpKk(
        tester,
        KkRow(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSlider(
              value: 62,
              cjk: '冷却流量',
              en: 'coolant flow',
              unit: '%',
              marks: const <KkSliderMark>[KkSliderMark(0), KkSliderMark(50, 'MID'), KkSliderMark(100)],
              onChanged: (double v) {},
            ),
          ],
        ),
      );
      expect(tester.getSize(find.byType(KkSlider)).width, 200);
      final Finder paints = find.descendant(of: find.byType(KkSlider), matching: find.byType(CustomPaint));
      expect(paints, findsNWidgets(2));
      final Rect track = tester.getRect(paints.at(0));
      final Rect marks = tester.getRect(paints.at(1));
      expect(track.size, const Size(200, 22));
      expect(marks.size, const Size(200, 12));
      expect(marks.top - track.bottom, 8);
      final Rect head = tester.getRect(find.descendant(of: find.byType(KkSlider), matching: find.byType(KkRow)).first);
      expect(track.top - head.bottom, 8);
      expect(find.text('062'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
      expect(find.text('COOLANT FLOW'), findsOneWidget);
      // The value ends flush with the right edge; its unit follows 3px after the digits.
      expect(tester.getRect(find.text('%')).right, moreOrLessEquals(200, epsilon: 0.01));
      expect(
        tester.getRect(find.text('%')).left - tester.getRect(find.text('062')).right,
        moreOrLessEquals(3, epsilon: 0.01),
      );
    });

    testChecked('a long label wraps under itself and leaves the value whole', (WidgetTester tester) async {
      // What a short label looks like, to compare with.
      await pumpKk(
        tester,
        KkBox(
          width: 200,
          child: KkSlider(value: 62, cjk: '冷却流量', en: 'coolant flow', unit: '%', onChanged: (double v) {}),
        ),
      );
      final Rect oneLine = tester.getRect(find.text('COOLANT FLOW'));
      final Rect shortDigits = tester.getRect(find.text('062'));
      final double valueWidth = tester.getRect(find.text('%')).right - shortDigits.left;
      final double shortHeight = tester.getSize(find.byType(KkSlider)).height;

      // The same content in a 200px wide slider of the web system: the label is 149.14px wide, its Latin part two
      // lines high, and the value runs from 157.14 to 200.
      await pumpKk(
        tester,
        KkBox(
          width: 200,
          child: KkSlider(value: 62, cjk: '冷却流量', en: 'coolant flow setpoint', unit: '%', onChanged: (double v) {}),
        ),
      );
      final Rect cjk = tester.getRect(find.text('冷却流量'));
      final Rect en = tester.getRect(find.text('COOLANT FLOW SETPOINT'));
      final Rect digits = tester.getRect(find.text('062'));
      final Rect unit = tester.getRect(find.text('%'));
      expect(unit.right, moreOrLessEquals(200, epsilon: 0.01), reason: 'the value ends at the right edge');
      expect(digits.left, moreOrLessEquals(200 - valueWidth, epsilon: 0.01), reason: 'and is as wide as ever');
      expect(digits.left, moreOrLessEquals(157.14, epsilon: 0.05));
      expect(cjk.left, 0);
      expect(cjk.width, moreOrLessEquals(44.8, epsilon: 0.01), reason: 'the title is not what gives way');
      expect(en.left, moreOrLessEquals(52.8, epsilon: 0.01));
      expect(en.right, moreOrLessEquals(digits.left - 8, epsilon: 0.01), reason: 'the label ends 8px before the value');
      expect(en.right, moreOrLessEquals(149.14, epsilon: 0.05));
      expect(en.height, moreOrLessEquals(2 * oneLine.height, epsilon: 0.01), reason: 'two lines');
      // The first line stays on the line of the title and the value.
      expect(en.top, moreOrLessEquals(oneLine.top, epsilon: 0.01));
      expect(digits.top, moreOrLessEquals(shortDigits.top, epsilon: 0.01));
      // The track moves down by the second line and keeps its 8px.
      final Rect track = tester.getRect(_track());
      expect(track.top, moreOrLessEquals(en.bottom + 8, epsilon: 0.01));
      expect(
        tester.getSize(find.byType(KkSlider)).height,
        moreOrLessEquals(shortHeight + oneLine.height, epsilon: 0.01),
      );

      // Three lines where two are not enough.
      await pumpKk(
        tester,
        KkBox(
          width: 200,
          child: KkSlider(
            value: 62,
            cjk: '冷却流量',
            en: 'secondary coolant loop flow setpoint',
            unit: '%',
            onChanged: (double v) {},
          ),
        ),
      );
      final Rect longer = tester.getRect(find.text('SECONDARY COOLANT LOOP FLOW SETPOINT'));
      expect(longer.height, moreOrLessEquals(3 * oneLine.height, epsilon: 0.01));
      expect(longer.right, moreOrLessEquals(200 - valueWidth - 8, epsilon: 0.01));
      expect(tester.getRect(find.text('062')).left, moreOrLessEquals(200 - valueWidth, epsilon: 0.01));
      expect(tester.getRect(find.text('%')).right, moreOrLessEquals(200, epsilon: 0.01));
      expect(tester.takeException(), isNull);
    });

    testChecked('a label without a value wraps at the width of the slider', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 200,
          child: KkSlider(
            value: 62,
            cjk: '冷却流量',
            en: 'secondary coolant loop flow setpoint',
            showValue: false,
            onChanged: (double v) {},
          ),
        ),
      );
      final Rect en = tester.getRect(find.text('SECONDARY COOLANT LOOP FLOW SETPOINT'));
      expect(en.left, moreOrLessEquals(52.8, epsilon: 0.01));
      expect(en.right, moreOrLessEquals(200, epsilon: 0.01));
      expect(en.height, moreOrLessEquals(2 * 17, epsilon: 0.01));
    });

    testChecked('where the width is free the slider is as wide as its head, with 8px before the value', (
      WidgetTester tester,
    ) async {
      await pumpKk(
        tester,
        KkRow(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSlider(value: 62, cjk: '冷却流量', en: 'coolant flow setpoint', unit: '%', onChanged: (double v) {}),
          ],
        ),
      );
      final Rect en = tester.getRect(find.text('COOLANT FLOW SETPOINT'));
      final Rect digits = tester.getRect(find.text('062'));
      final Rect unit = tester.getRect(find.text('%'));
      expect(en.height, moreOrLessEquals(17, epsilon: 0.01), reason: 'nothing makes the label wrap');
      expect(en.left, moreOrLessEquals(52.8, epsilon: 0.01));
      expect(digits.left - en.right, moreOrLessEquals(8, epsilon: 0.01), reason: 'one gap, as between any two parts');
      final double width = tester.getSize(find.byType(KkSlider)).width;
      expect(width, greaterThan(200));
      expect(unit.right, moreOrLessEquals(width, epsilon: 0.01));
      expect(tester.getSize(_track()).width, width);
    });

    testChecked('without a label the value keeps to the right', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 208,
          child: KkSlider(value: 62, unit: '%', onChanged: (double v) {}),
        ),
      );
      expect(tester.getRect(find.text('%')).right, moreOrLessEquals(208, epsilon: 0.01));
      expect(tester.getRect(find.text('062')).top, 0);
      expect(tester.getSize(find.byType(KkSlider)).height, 18 + 8 + 22);
    });

    testChecked('with too little room the label is cut, the value stays, and no word is broken', (
      WidgetTester tester,
    ) async {
      Future<void> pumpAt(double width, {String cjk = '時間倍率', String en = 'time scale'}) => pumpKk(
        tester,
        KkBox(
          width: width,
          child: KkSlider(value: 62, cjk: cjk, en: en, unit: '×', onChanged: (double v) {}),
        ),
      );
      RenderBox paragraph(String text) => tester.renderObject<RenderBox>(find.text(text));
      // The part of the Latin label that shows. The box around the paragraph cuts what it has no room for, and the
      // row of the label cuts what leaves the row.
      Rect shown(String text) {
        final RenderBox box = paragraph(text).parent! as RenderBox;
        final Finder row = find.ancestor(of: find.text(text), matching: find.byType(KkRow)).first;
        expect(tester.renderObject<RenderKkFlex>(row).clip, Clip.hardEdge);
        return (box.localToGlobal(Offset.zero) & box.size).intersect(tester.getRect(row));
      }

      // Everything fits on one line, with one 8px gap before the value.
      await pumpAt(160);
      final double valueWidth = tester.getRect(find.text('×')).right - tester.getRect(find.text('062')).left;
      expect(tester.getRect(find.text('×')).right, moreOrLessEquals(160, epsilon: 0.01));
      expect(paragraph('TIME SCALE').size.height, moreOrLessEquals(17, epsilon: 0.01));
      final double head = tester.getSize(find.byType(KkSlider)).height;
      final double word = paragraph('TIME SCALE').getMinIntrinsicWidth(double.infinity);

      for (final double width in <double>[150, 140, 130, 120, 110, 100, 90, 60]) {
        await pumpAt(width);
        final Rect digits = tester.getRect(find.text('062'));
        final Rect unit = tester.getRect(find.text('×'));
        expect(
          unit.right,
          moreOrLessEquals(width, epsilon: 0.01),
          reason: 'the value ends at the right edge at $width',
        );
        expect(digits.left, moreOrLessEquals(width - valueWidth, epsilon: 0.01), reason: 'and is whole at $width');
        // Room for the longer word or not: one word a line, never a letter a line.
        final RenderBox text = paragraph('TIME SCALE');
        expect(text.size.height, moreOrLessEquals(2 * 17, epsilon: 0.01), reason: 'two words, two lines at $width');
        expect(text.size.width, greaterThanOrEqualTo(word - 0.01), reason: 'no word is broken at $width');
        expect(shown('TIME SCALE').right, lessThanOrEqualTo(digits.left - 8 + 0.01), reason: 'cut before the value');
        expect(tester.getSize(find.byType(KkSlider)).height, moreOrLessEquals(head + 17, epsilon: 0.01));
        expect(tester.takeException(), isNull);
      }

      // With room for the longer word the label is whole, with less it is cut at the edge of its room.
      await pumpAt(130);
      expect(shown('TIME SCALE').width, greaterThanOrEqualTo(word));
      expect(shown('TIME SCALE').width, moreOrLessEquals(paragraph('TIME SCALE').size.width, epsilon: 0.01));
      await pumpAt(120);
      expect(shown('TIME SCALE').width, lessThan(word));
      expect(shown('TIME SCALE').width, moreOrLessEquals(120 - valueWidth - 8 - 52.8, epsilon: 0.01));
      expect(paragraph('TIME SCALE').size.width, moreOrLessEquals(word, epsilon: 0.01));

      // A title that is too long itself is cut 8px before the value.
      await pumpAt(200, cjk: '冷却流量設定値上限下限警報値設定', en: 'limit');
      final Rect digits = tester.getRect(find.text('062'));
      expect(tester.getRect(find.text('×')).right, moreOrLessEquals(200, epsilon: 0.01));
      expect(digits.left, moreOrLessEquals(200 - valueWidth, epsilon: 0.01));
      expect(tester.getRect(find.text('冷却流量設定値上限下限警報値設定')).right, greaterThan(digits.left));
      final Finder label = find.ancestor(of: find.text('冷却流量設定値上限下限警報値設定'), matching: find.byType(KkRow)).first;
      expect(tester.getRect(label).right, moreOrLessEquals(digits.left - 8, epsilon: 0.01));
      expect(tester.renderObject<RenderKkFlex>(label).clip, Clip.hardEdge);
      expect(shown('LIMIT').width, lessThanOrEqualTo(0), reason: 'nothing of it shows');
      expect(tester.getSize(find.byType(KkSlider)).height, moreOrLessEquals(head, epsilon: 0.01));
      expect(tester.takeException(), isNull);
    });

    testChecked('the gap before the value gives way before the value does', (WidgetTester tester) async {
      Future<void> pumpAt(double width) => pumpKk(
        tester,
        KkBox(
          width: width,
          child: KkSlider(value: 62, cjk: '出力', en: 'output', unit: '%', onChanged: (double v) {}),
        ),
      );
      await pumpAt(208);
      final double valueWidth = tester.getRect(find.text('%')).right - tester.getRect(find.text('062')).left;
      // From room for the value and the gap down to room for the value alone.
      for (final double extra in <double>[30, 8, 5, 1, 0]) {
        final double width = valueWidth + extra;
        await pumpAt(width);
        expect(tester.getRect(find.text('%')).right, moreOrLessEquals(width, epsilon: 0.01), reason: '$extra to spare');
        expect(
          tester.getRect(find.text('062')).left,
          moreOrLessEquals(extra, epsilon: 0.01),
          reason: '$extra to spare',
        );
        // The label is cut 8px before the value for as long as it has any room at all.
        final Finder label = find.ancestor(of: find.text('出力'), matching: find.byType(KkRow)).first;
        expect(
          tester.getRect(label).right,
          moreOrLessEquals(extra > 8 ? extra - 8 : 0, epsilon: 0.01),
          reason: '$extra to spare',
        );
        expect(tester.takeException(), isNull);
      }
    });

    testChecked('an empty title, subtitle or unit is laid out as one that is not given', (WidgetTester tester) async {
      Finder at(String id) => find.byKey(ValueKey<String>(id));
      Widget slider(String id, {String? cjk, String? en, String? unit, bool showValue = true}) => KkBox(
        key: ValueKey<String>(id),
        width: 208,
        child: KkSlider(value: 40, cjk: cjk, en: en, unit: unit, showValue: showValue, onChanged: (double v) {}),
      );
      Rect textIn(String id, String text) => tester.getRect(find.descendant(of: at(id), matching: find.text(text)));
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 16,
          children: <Widget>[
            slider('empty title', cjk: '', en: 'alpha'),
            slider('no title', en: 'alpha'),
            slider('empty subtitle', cjk: '出力', en: ''),
            slider('no subtitle', cjk: '出力'),
            slider('empty unit', en: 'alpha', unit: ''),
            slider('no unit', en: 'alpha'),
            slider('empty head', cjk: '', en: '', unit: '', showValue: false),
            slider('no head', showValue: false),
          ],
        ),
      );
      // No gap before the subtitle for a title that is not there, and no taller line.
      expect(textIn('empty title', 'ALPHA').left, 0);
      expect(textIn('empty title', 'ALPHA').left, textIn('no title', 'ALPHA').left);
      expect(tester.getSize(at('empty title')), tester.getSize(at('no title')));
      expect(tester.getSize(at('empty subtitle')), tester.getSize(at('no subtitle')));
      // No room kept for a unit after the digits.
      expect(textIn('empty unit', '040').right, moreOrLessEquals(208, epsilon: 0.01));
      expect(textIn('empty unit', '040').right, textIn('no unit', '040').right);
      // And no head line above the track for nothing at all.
      expect(tester.getSize(at('empty head')), const Size(208, 22));
      expect(tester.getSize(at('no head')), const Size(208, 22));
      for (final String id in <String>['empty title', 'empty subtitle', 'empty unit', 'empty head']) {
        expect(
          find.descendant(of: at(id), matching: find.text('')),
          findsNothing,
          reason: id,
        );
      }
    });

    testWidgets('track only: no head, just the 22px row', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkRow(shrinkWrap: true, children: <Widget>[KkSlider(value: 20, showValue: false, onChanged: (double v) {})]),
      );
      expect(tester.getSize(find.byType(KkSlider)), const Size(200, 22));
    });

    testWidgets('takes the width it is offered, with or without a head', (WidgetTester tester) async {
      await pumpKk(tester, KkSlider(value: 20, showValue: false, onChanged: (double v) {}));
      expect(tester.getSize(find.byType(KkSlider)), const Size(800, 22));
      await pumpKk(tester, KkSlider(value: 20, en: 'gain', onChanged: (double v) {}));
      expect(tester.getSize(find.byType(KkSlider)).width, 800);
    });

    testWidgets('fills the width it is given and respects a narrower parent', (WidgetTester tester) async {
      await pumpKk(tester, KkBox(width: 480, child: KkSlider(value: 20, onChanged: (double v) {})));
      expect(tester.getSize(_track()).width, 480);
      await pumpKk(tester, KkBox(width: 90, child: KkSlider(value: 20, onChanged: (double v) {})));
      expect(tester.getSize(_track()).width, 90);
      expect(tester.takeException(), isNull);
    });

    testWidgets('format, unit and fraction digits', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSlider(value: 0.5, max: 1, fractionDigits: 2, onChanged: (double v) {}),
            KkSlider(value: 3, max: 6, format: (double v) => 'T+${v.round()}', unit: 'min', onChanged: (double v) {}),
          ],
        ),
      );
      expect(find.text('0.50'), findsOneWidget);
      expect(find.text('T+3'), findsOneWidget);
      expect(find.text('min'), findsOneWidget, reason: 'units keep their case');
    });

    testWidgets('values outside the range are shown clamped, never thrown on', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSlider(value: 150, onChanged: (double v) {}),
            KkSlider(value: -20, onChanged: (double v) {}),
            KkSlider(value: double.nan, max: 10, onChanged: (double v) {}),
            KkSlider(
              value: 5,
              max: 10,
              marks: const <KkSliderMark>[KkSliderMark(-40, 'LOW'), KkSliderMark(900, 'HIGH')],
              onChanged: (double v) {},
            ),
            KkSlider(value: 5, max: 10, marks: const <KkSliderMark>[KkSliderMark(5)], onChanged: (double v) {}),
            KkSlider(value: 5, max: 10, marks: const <KkSliderMark>[], onChanged: (double v) {}),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('100'), findsOneWidget);
      expect(find.text('000'), findsOneWidget);
      expect(find.text('00'), findsOneWidget);
    });

    testWidgets('accessibility: a slider with a value that can be stepped', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final List<double> changes = <double>[];
      await pumpKk(
        tester,
        Hold<double>(
          initial: 40,
          onChanged: changes.add,
          builder: (BuildContext context, double value, ValueChanged<double> set) =>
              KkSlider(value: value, en: 'gain', unit: 'dB', onChanged: set),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('gain')),
        isSemantics(
          isSlider: true,
          label: 'gain',
          value: '040 dB',
          increasedValue: '041 dB',
          decreasedValue: '039 dB',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      tester.semantics.increase(find.semantics.byLabel('gain'));
      await tester.pump();
      tester.semantics.decrease(find.semantics.byLabel('gain'));
      await tester.pump();
      expect(changes, <double>[41, 40]);
      handle.dispose();
    });

    testWidgets('accessibility: a step is announced as the value it leads to', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      SemanticsData data() => tester.getSemantics(find.bySemanticsLabel('gain')).getSemanticsData();
      Future<void> pumpSlider({
        required double initial,
        double min = 0,
        double max = 100,
        int? divisions,
        int fractionDigits = 0,
        String? unit,
        String Function(double value)? format,
      }) async {
        // A new holder each time, so that the slider starts from [initial].
        await pumpKk(tester, const KkBox(width: 10, height: 10));
        await pumpKk(
          tester,
          Hold<double>(
            initial: initial,
            builder: (BuildContext context, double value, ValueChanged<double> set) => KkSlider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              fractionDigits: fractionDigits,
              format: format,
              unit: unit,
              en: 'gain',
              onChanged: set,
            ),
          ),
        );
      }

      // Up through the whole range and down again: what a reader is told the
      // step leads to is what the slider then says its value is.
      Future<void> sweep(int steps) async {
        for (int i = 0; i < steps; i++) {
          final String announced = data().increasedValue;
          tester.semantics.increase(find.semantics.byLabel('gain'));
          await tester.pump();
          expect(data().value, announced, reason: 'step $i up');
        }
        expect(data().increasedValue, data().value, reason: 'at the end of the range there is nowhere to go');
        for (int i = 0; i < steps; i++) {
          final String announced = data().decreasedValue;
          tester.semantics.decrease(find.semantics.byLabel('gain'));
          await tester.pump();
          expect(data().value, announced, reason: 'step $i down');
        }
      }

      // The unit is part of all three.
      await pumpSlider(initial: 97, unit: 'dB');
      expect('${data().value} | ${data().increasedValue} | ${data().decreasedValue}', '097 dB | 098 dB | 096 dB');
      await sweep(3);
      expect(data().value, '097 dB');

      // And so is a format of the owner's.
      await pumpSlider(initial: 3, max: 6, divisions: 6, unit: 'min', format: (double v) => 'T+${v.round()}');
      expect('${data().value} | ${data().increasedValue} | ${data().decreasedValue}', 'T+3 min | T+4 min | T+2 min');

      // Without a unit there is nothing to add.
      await pumpSlider(initial: 0, min: -6, max: 6, divisions: 12);
      expect('${data().value} | ${data().increasedValue} | ${data().decreasedValue}', '0 | 1 | -1');

      // Steps that are no round numbers: the value a step away is taken on the
      // same division as the step takes it, not one last digit beside it,
      // which would round to another text here and there.
      await pumpSlider(initial: 0, max: 1, divisions: 24, fractionDigits: 2);
      await sweep(24);
      expect('${data().value} | ${data().increasedValue} | ${data().decreasedValue}', '0.00 | 0.04 | 0.00');
      await pumpSlider(initial: 0, max: 1, divisions: 20, fractionDigits: 1, unit: '×');
      await sweep(20);
      await pumpSlider(initial: 0.9, min: 0.9, max: 1.3, divisions: 8, fractionDigits: 2, unit: '×');
      await sweep(8);
      handle.dispose();
    });

    testWidgets('accessibility: an empty string names nothing and adds nothing to the value', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 16,
          children: <Widget>[
            // An empty subtitle does not stand in the way of the title.
            KkSlider(value: 40, cjk: '出力', en: '', unit: '', onChanged: (double v) {}),
            // Nor an empty label of its own in the way of the subtitle.
            KkSlider(value: 60, cjk: '音量', en: 'volume', unit: '%', semanticLabel: '', onChanged: (double v) {}),
            KkSlider(value: 80, cjk: '', en: '', semanticLabel: 'Gain', onChanged: (double v) {}),
          ],
        ),
      );
      final List<String> sliders = <String>[
        for (final SemanticsNode node
            in find.semantics
                .byPredicate((SemanticsNode n) => n.getSemanticsData().flagsCollection.isSlider)
                .evaluate())
          '${node.label}: "${node.value}"',
      ];
      expect(sliders, <String>['出力: "040"', 'volume: "060 %"', 'Gain: "080"']);
      handle.dispose();
    });

    testWidgets('accessibility: the slider node is the one that takes the focus', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final FocusNode node = FocusNode(debugLabel: 'gain');
      addTearDown(node.dispose);
      await pumpKk(
        tester,
        KkBox(
          width: 208,
          child: KkSlider(value: 40, en: 'gain', unit: 'dB', focusNode: node, onChanged: (double v) {}),
        ),
      );
      // Every node a screen reader is told can hold the keyboard focus.
      final FinderBase<SemanticsNode> focusable = find.semantics.byPredicate(
        (SemanticsNode n) => n.getSemanticsData().flagsCollection.isFocused != Tristate.none,
      );
      SemanticsData slider() => tester.getSemantics(find.bySemanticsLabel('gain')).getSemanticsData();
      expect(focusable, findsOne);
      expect(slider().flagsCollection.isSlider, isTrue);
      expect(slider().flagsCollection.isFocused, Tristate.isFalse);
      expect(slider().hasAction(SemanticsAction.focus), isTrue);

      node.requestFocus();
      // One frame takes the focus, the next one reports it.
      await tester.pump();
      await tester.pump();
      expect(focusable, findsOne, reason: 'no nameless node holds the focus in front of the slider');
      expect(slider().flagsCollection.isFocused, Tristate.isTrue);
      expect(slider().value, '040 dB');
      expect(slider().hasAction(SemanticsAction.increase), isTrue);

      // A screen reader that moves its focus to the slider gives it the keyboard.
      node.unfocus();
      await tester.pump();
      await tester.pump();
      expect(slider().flagsCollection.isFocused, Tristate.isFalse);
      tester.semantics.performAction(find.semantics.byLabel('gain'), SemanticsAction.focus);
      await tester.pump();
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      expect(slider().flagsCollection.isFocused, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('accessibility: a slider that cannot be moved cannot take the focus', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        const KkBox(
          width: 208,
          child: KkSlider(value: 40, en: 'output', unit: '%'),
        ),
      );
      final SemanticsData data = tester.getSemantics(find.bySemanticsLabel('output')).getSemanticsData();
      expect(data.flagsCollection.isSlider, isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isFalse);
      expect(data.flagsCollection.isFocused, Tristate.none);
      expect(data.hasAction(SemanticsAction.focus), isFalse);
      expect(data.hasAction(SemanticsAction.increase), isFalse);
      expect(data.value, '040 %');
      expect(
        find.semantics.byPredicate(
          (SemanticsNode n) => n.getSemanticsData().flagsCollection.isFocused != Tristate.none,
        ),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('the alert theme and a forced hover do not break it', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkStateOverride(
          hovered: true,
          focused: true,
          pressed: true,
          child: KkSlider(value: 40, onChanged: (double v) {}),
        ),
        condition: KkCondition.alert,
      );
      expect(tester.takeException(), isNull);
      expect(ringOf(tester, find.byType(KkSlider)).visible, isTrue);
      expect(ringOf(tester, find.byType(KkSlider)).color, KkColors.alertTheme.focus);
    });
  });

  group('KkSlider focus', () {
    testWidgets('a press on the track takes the keyboard focus', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(onChanged: changes.add));
      expect(_node(tester).hasPrimaryFocus, isFalse);
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump();
      expect(changes, <double>[50]);
      expect(_node(tester).hasPrimaryFocus, isTrue);
      // The keys go on from where the pointer left the thumb.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes, <double>[50, 51]);
    });

    testWidgets('a press that is still held has the focus already', (WidgetTester tester) async {
      await pumpKk(tester, _slider());
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump(const Duration(milliseconds: 150));
      expect(_node(tester).hasPrimaryFocus, isTrue);
      await gesture.up();
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
    });

    testWidgets('a drag takes the focus when it starts', (WidgetTester tester) async {
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(onChanged: changes.add));
      // The drag is recognised before the press is: there is no tap down.
      final TestGesture gesture = await tester.startGesture(tester.getTopLeft(_track()) + const Offset(54, 11));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(changes, isNotEmpty);
      expect(_node(tester).hasPrimaryFocus, isTrue);
      await gesture.up();
      await tester.pump();
      final double left = changes.last;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(changes.last, left - 1);
    });

    testWidgets('after a press the arrow keys move the slider, not the control that had the focus', (
      WidgetTester tester,
    ) async {
      String mode = 'auto';
      double value = 20;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) => KkColumn(
            shrinkWrap: true,
            cross: KkCrossAlign.start,
            gap: 16,
            children: <Widget>[
              KkSegmented<String>(
                segments: const <KkSegment<String>>[
                  KkSegment<String>(value: 'auto', label: 'auto'),
                  KkSegment<String>(value: 'manual', label: 'manual'),
                  KkSegment<String>(value: 'hold', label: 'hold'),
                ],
                value: mode,
                onChanged: (String next) => setState(() => mode = next),
              ),
              KkBox(
                width: 208,
                child: KkSlider(value: value, en: 'gain', onChanged: (double v) => setState(() => value = v)),
              ),
            ],
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isFalse, reason: 'the segmented control comes first');
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(mode, 'auto');
      expect(value, 51);
    });

    testWidgets('a slider that was given a node takes the focus with that node', (WidgetTester tester) async {
      useTraditionalHighlights();
      final FocusNode node = FocusNode(debugLabel: 'gain');
      addTearDown(node.dispose);
      final List<double> changes = <double>[];
      // An owner may ask for the focus itself when a change starts. That does no harm.
      await pumpKk(
        tester,
        _slider(onChanged: changes.add, focusNode: node, onStart: (double v) => node.requestFocus()),
      );
      expect(_node(tester), same(node));
      await _click(tester, tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump();
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse, reason: 'the mouse took the focus: :focus-visible would not match');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes, <double>[50, 51]);
      expect(_ring(tester), isTrue);
    });

    testWidgets('the ring shows for the keyboard, not for a press of a pointer', (WidgetTester tester) async {
      // As on a desktop, where the framework takes the mouse for the same kind of input as keys.
      useTraditionalHighlights();
      final List<double> changes = <double>[];
      await pumpKk(tester, _slider(onChanged: changes.add));
      final Offset origin = tester.getTopLeft(_track());

      await _click(tester, origin + const Offset(104, 11));
      await tester.pump();
      await tester.pump();
      expect(changes, <double>[50]);
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse);

      // The next key press shows where the focus is.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes, <double>[50, 51]);
      expect(_ring(tester), isTrue);

      // Moving the mouse is not a press.
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 400));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(origin + const Offset(20, 11));
      await tester.pump();
      expect(_ring(tester), isTrue);

      // A press on the slider hides the ring again, and so does a drag.
      await mouse.down(origin + const Offset(20, 11));
      await tester.pump();
      expect(_ring(tester), isFalse);
      await mouse.moveBy(const Offset(40, 0));
      await mouse.up();
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_ring(tester), isTrue);

      // A press anywhere else hides it as well. The focus stays.
      await mouse.down(const Offset(400, 400));
      await mouse.up();
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse);

      // A finger is a pointer too.
      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_ring(tester), isTrue);
      await tester.tapAt(origin + const Offset(104, 11));
      await tester.pump();
      expect(_ring(tester), isFalse);
    });

    testWidgets('the Tab key shows the ring, and the ring goes with the focus', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 16,
          children: <Widget>[
            _slider(),
            KkButton(label: 'arm', onPressed: () {}),
          ],
        ),
      );
      expect(_ring(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isFalse);
      expect(_ring(tester), isFalse);
    });

    testWidgets('on a touch screen no ring shows until a key is pressed', (WidgetTester tester) async {
      await pumpKk(tester, _slider());
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump();
      expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_ring(tester), isTrue);
    });

    testWidgets('a slider that cannot be moved leaves the focus where it is', (WidgetTester tester) async {
      final FocusNode button = FocusNode(debugLabel: 'arm');
      addTearDown(button.dispose);
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 16,
          children: <Widget>[
            KkButton(label: 'arm', focusNode: button, onPressed: () {}),
            const KkBox(width: 208, child: KkSlider(value: 40, en: 'output')),
          ],
        ),
      );
      button.requestFocus();
      await tester.pump();
      expect(button.hasPrimaryFocus, isTrue);
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(150, 11));
      await tester.dragFrom(tester.getTopLeft(_track()) + const Offset(84, 11), const Offset(60, 0));
      await tester.pump();
      expect(button.hasPrimaryFocus, isTrue);
      expect(_node(tester).hasFocus, isFalse);
    });

    testWidgets('the ring follows the node the slider is given', (WidgetTester tester) async {
      useTraditionalHighlights();
      final FocusNode a = FocusNode(debugLabel: 'a');
      final FocusNode b = FocusNode(debugLabel: 'b');
      FocusNode? given = a;
      late StateSetter rebuild;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkColumn(
              shrinkWrap: true,
              cross: KkCrossAlign.start,
              gap: 16,
              children: <Widget>[
                _slider(focusNode: given),
                // The node that is not on the slider is on something else.
                Focus(focusNode: given == a ? b : a, child: const KkBox(width: 40, height: 40)),
              ],
            );
          },
        ),
      );
      a.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_node(tester), same(a));
      expect(_ring(tester), isTrue);

      // The slider gets the other node, which does not have the focus.
      rebuild(() => given = b);
      await tester.pump();
      await tester.pump();
      expect(_node(tester), same(b));
      expect(b.hasFocus, isFalse);
      expect(_ring(tester), isFalse);
      b.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_ring(tester), isTrue);
      a.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_ring(tester), isFalse);

      // Left without a node, the slider goes back to one of its own.
      rebuild(() => given = null);
      await tester.pump();
      await tester.pump();
      expect(_node(tester), isNot(anyOf(same(a), same(b))));
      expect(_ring(tester), isFalse);
      await tester.tapAt(tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_ring(tester), isTrue);
      expect(find.text('051'), findsOneWidget);

      // The nodes it was given are not the slider's to dispose.
      await pumpKk(tester, const KkBox(width: 10, height: 10));
      a.dispose();
      b.dispose();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a key that repeats or is let go is not a press, nor is one that nobody pressed', (
      WidgetTester tester,
    ) async {
      useTraditionalHighlights();
      await pumpKk(tester, _slider());
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isTrue);

      // A click with Shift held down, the way a selection is extended.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_ring(tester), isTrue);
      await _click(tester, tester.getTopLeft(_track()) + const Offset(104, 11));
      await tester.pump();
      expect(_ring(tester), isFalse);
      // On some platforms a key that is held down repeats, a modifier too.
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_ring(tester), isFalse, reason: 'the key was pressed before the mouse');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse, reason: 'the last thing that was pressed is the mouse');

      // A modifier that went down while the window was not looking: the
      // platform notices at the next event and makes the missing one up.
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.shiftLeft,
          logicalKey: LogicalKeyboardKey.shiftLeft,
          timeStamp: Duration.zero,
          synthesized: true,
        ),
      );
      await tester.pump();
      expect(_ring(tester), isFalse, reason: 'nobody pressed a key');
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.shiftLeft,
          logicalKey: LogicalKeyboardKey.shiftLeft,
          timeStamp: Duration.zero,
          synthesized: true,
        ),
      );
      await tester.pump();
      expect(_ring(tester), isFalse);

      // A key that is pressed does show the focus again.
      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_ring(tester), isTrue);
    });

    testWidgets('focus given by the program shows as the last input says', (WidgetTester tester) async {
      useTraditionalHighlights();
      final FocusNode node = FocusNode(debugLabel: 'gain');
      final FocusNode other = FocusNode(debugLabel: 'other');
      addTearDown(node.dispose);
      addTearDown(other.dispose);
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 16,
          children: <Widget>[
            _slider(focusNode: node),
            Focus(focusNode: other, child: const KkBox(width: 40, height: 40)),
          ],
        ),
      );
      // Nothing was pressed yet: a slider that is given the focus shows it, as
      // an autofocused one does when the app starts.
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_ring(tester), isTrue);

      // After a press of the mouse the program moves the focus: no ring.
      other.requestFocus();
      await tester.pump();
      await _click(tester, const Offset(400, 400));
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse);

      // After a key it does show.
      other.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_ring(tester), isTrue);
    });

    testWidgets('highlights forced off for the whole app never show the ring', (WidgetTester tester) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      await pumpKk(tester, _slider());
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_node(tester).hasPrimaryFocus, isTrue);
      expect(_ring(tester), isFalse);
    });

    testWidgets('what the pointer did in one test does not reach the next', (WidgetTester tester) async {
      useTraditionalHighlights();
      final FocusNode node = FocusNode();
      addTearDown(node.dispose);
      await pumpKk(tester, _slider(focusNode: node));
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_ring(tester), isTrue);
      // This test ends on a press.
      await tester.tapAt(const Offset(400, 400));
      await tester.pump();
      expect(_ring(tester), isFalse);
    });

    testWidgets('and again: a press in the test before does not hide the ring here', (WidgetTester tester) async {
      useTraditionalHighlights();
      final FocusNode node = FocusNode();
      addTearDown(node.dispose);
      await pumpKk(tester, _slider(focusNode: node));
      node.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_ring(tester), isTrue);
    });
  });
}
