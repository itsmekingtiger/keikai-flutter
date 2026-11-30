import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../layout/layout_util.dart' show testChecked;
import '../support/harness.dart';
import 'util.dart';

const List<KkSegment<String>> _ranges = <KkSegment<String>>[
  KkSegment<String>(value: '1h', label: '1h'),
  KkSegment<String>(value: '6h', label: '6h'),
  KkSegment<String>(value: '24h', label: '24h', enabled: false),
  KkSegment<String>(value: '7d', label: '7d'),
];

const List<KkRadioOption<String>> _modes = <KkRadioOption<String>>[
  KkRadioOption<String>(value: 'auto', label: 'auto', cjk: '自動'),
  KkRadioOption<String>(value: 'manual', label: 'manual', cjk: '手動'),
  KkRadioOption<String>(value: 'locked', label: 'locked', enabled: false),
  KkRadioOption<String>(value: 'remote', label: 'remote'),
];

/// The box of the segment (or chip) whose label is [text].
RenderKkBox _boxAround(WidgetTester tester, String text) {
  return tester.renderObject<RenderKkBox>(find.ancestor(of: find.text(text), matching: find.byType(KkBox)).first);
}

/// The focus rings painted by the segmented control found by [control], in its own coordinates.
List<Rect> _ringsOf(WidgetTester tester, Finder control) {
  final List<Rect> rings = <Rect>[];
  expect(
    control,
    paints..everything((Symbol method, List<dynamic> arguments) {
      if (method != #drawRect) return true;
      final Paint paint = arguments[1] as Paint;
      // A paint keeps its colour in single precision, so the two are compared as 8-bit channels.
      final bool focus = paint.color.toARGB32() == KkColors.standby.focus.toARGB32();
      if (paint.style == PaintingStyle.stroke && focus) rings.add(arguments[0] as Rect);
      return true;
    }),
  );
  return rings;
}

/// Where the 2px ring around the segment labelled [text] is painted, 2px away from it: the middle of its line.
Rect _ringAround(WidgetTester tester, Finder control, String text) {
  final Rect segment = tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(KkBox)).first);
  return segment.shift(-tester.getTopLeft(control)).inflate(3);
}

const Key _shot = ValueKey<String>('shot');

/// Reads what the repaint boundary with the key [_shot] has on screen, at one device pixel per logical pixel:
/// the result gives the colour at a point of the screen.
Future<Color Function(Offset at)> _shoot(WidgetTester tester) async {
  final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
  late ByteData bytes;
  late int width;
  late int height;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    width = image.width;
    height = image.height;
    bytes = (await image.toByteData())!;
    image.dispose();
  });
  return (Offset at) {
    final Offset local = boundary.globalToLocal(at);
    if (local.dx < 0 || local.dy < 0 || local.dx >= width || local.dy >= height) {
      fail('$at is not on the picture of the boundary, which is $width by $height.');
    }
    // Bytes are red, green, blue, alpha.
    final int i = (local.dy.floor() * width + local.dx.floor()) * 4;
    return Color.fromARGB(bytes.getUint8(i + 3), bytes.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
  };
}

/// How many of the screen pixels that lie wholly in [rect] are not of the colour [ground]: what is painted there.
int _inked(Color Function(Offset at) shot, Rect rect, Color ground) {
  int count = 0;
  for (int y = rect.top.ceil(); y < rect.bottom.floor(); y++) {
    for (int x = rect.left.ceil(); x < rect.right.floor(); x++) {
      if (shot(Offset(x + 0.5, y + 0.5)).toARGB32() != ground.toARGB32()) count++;
    }
  }
  return count;
}

/// How much of the label [text] of a segment is on screen: the pixels inside its box that are not the bare ground
/// of the segment, which is read 4px inside the segment's corner.
int _labelInk(WidgetTester tester, Color Function(Offset at) shot, String text) {
  final Rect segment = tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(KkBox)).first);
  return _inked(shot, tester.getRect(find.text(text)), shot(segment.topLeft + const Offset(4, 4)));
}

void _noop() {}

void _noopBool(bool value) {}

/// Presses [key] and builds the frame that follows.
Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}

/// Presses [key] with [modifier] held and builds the frame that follows. Tells whether anything took the key.
Future<bool> _chord(WidgetTester tester, LogicalKeyboardKey modifier, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(modifier);
  final bool handled = await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await tester.pump();
  return handled;
}

/// What an app binds to a key of its own, Alt+Left here.
class _BackIntent extends Intent {
  const _BackIntent();
}

/// [child] in an app that goes back on Alt+Left and calls [onBack] when it does.
Widget _withBackShortcut({required VoidCallback onBack, required Widget child}) {
  return Shortcuts(
    shortcuts: const <ShortcutActivator, Intent>{
      SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _BackIntent(),
    },
    child: Actions(
      actions: <Type, Action<Intent>>{
        _BackIntent: CallbackAction<_BackIntent>(
          onInvoke: (_BackIntent intent) {
            onBack();
            return null;
          },
        ),
      },
      child: child,
    ),
  );
}

void main() {
  setUpAll(loadKkFonts);

  const KkColors c = KkColors.standby;

  group('KkSegmented, single', () {
    testWidgets('a tap selects; the selected and disabled segments do nothing', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      await pumpKk(
        tester,
        Hold<String>(
          initial: '1h',
          onChanged: changes.add,
          builder: (BuildContext context, String value, ValueChanged<String> set) =>
              KkSegmented<String>(segments: _ranges, value: value, onChanged: set),
        ),
      );
      await tester.tap(find.text('6H'));
      await tester.pump();
      expect(changes, <String>['6h']);
      await tester.tap(find.text('6H'));
      await tester.tap(find.text('24H'));
      await tester.pump();
      expect(changes, <String>['6h']);
      expect(_boxAround(tester, '6H').decoration!.fill, c.signal);
      expect(kkTextOf(tester, '6H').color, c.onFill);
      expect(kkTextOf(tester, '1H').color, c.inkDim);
      expect(kkTextOf(tester, '24H').color, c.inkFaint);
    });

    testWidgets('is 32 high: 30px segments inside a 1px outline', (WidgetTester tester) async {
      await pumpKk(tester, KkSegmented<String>(segments: _ranges, value: '1h', onChanged: (String v) {}));
      expect(tester.getSize(find.byType(KkSegmented<String>)).height, 32);
      expect(_boxAround(tester, '1H').size.height, 30);
      // 10px left of the lamp, 7px between lamp and text, 12px right of the text.
      final Rect seg = tester.getRect(find.ancestor(of: find.text('1H'), matching: find.byType(KkBox)).first);
      final Rect text = tester.getRect(find.text('1H'));
      expect(text.left - seg.left, 10 + 12 + 7);
      expect(seg.right - text.right, 12);
    });

    testWidgets('the lamp keeps its place: selecting never changes a width', (WidgetTester tester) async {
      Widget build(String value) => KkSegmented<String>(segments: _ranges, value: value, onChanged: (String v) {});
      await pumpKk(tester, build('1h'));
      final Size before = tester.getSize(find.byType(KkSegmented<String>));
      final double segBefore = _boxAround(tester, '6H').size.width;
      await tester.pumpWidget(kkHarness(build('6h')));
      expect(tester.getSize(find.byType(KkSegmented<String>)), before);
      expect(_boxAround(tester, '6H').size.width, segBefore);
    });

    testWidgets('without lamps the segments are 19px narrower', (WidgetTester tester) async {
      await pumpKk(tester, KkSegmented<String>(segments: _ranges, value: '1h', onChanged: (String v) {}));
      final double withLamp = _boxAround(tester, '6H').size.width;
      await pumpKk(tester, KkSegmented<String>(segments: _ranges, value: '1h', lamp: false, onChanged: (String v) {}));
      expect(_boxAround(tester, '6H').size.width, withLamp - 19);
    });

    testWidgets('arrow keys move the selection, skip disabled segments and wrap', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      await pumpKk(
        tester,
        Hold<String>(
          initial: '6h',
          onChanged: changes.add,
          builder: (BuildContext context, String value, ValueChanged<String> set) =>
              KkSegmented<String>(segments: _ranges, value: value, onChanged: set),
        ),
      );
      // The group is one tab stop: Tab lands on the selected segment.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes, <String>['7d'], reason: '24h is disabled and is skipped');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes.last, '1h', reason: 'wraps to the start');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(changes.last, '7d');
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(changes.last, '1h');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(changes.last, '7d');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(changes.last, '6h');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the keys bring the segment they move to into view, with its focus ring', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 160,
          child: KkScroll(
            axis: Axis.horizontal,
            child: Hold<int>(
              initial: 0,
              builder: (BuildContext context, int value, ValueChanged<int> set) => KkSegmented<int>(
                segments: <KkSegment<int>>[for (int i = 0; i < 6; i++) KkSegment<int>(value: i, label: 'seg $i')],
                value: value,
                onChanged: set,
              ),
            ),
          ),
        ),
      );
      final ScrollPosition position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      final Rect view = tester.getRect(find.byType(KkScroll));
      Rect segment(int i) => tester.getRect(find.ancestor(of: find.text('SEG $i'), matching: find.byType(KkBox)).first);
      // The ring is 2px away from the segment and 2px wide.
      const double ring = 4;

      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(position.pixels, 0, reason: 'the second segment was in view already');
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(segment(2).right + ring, moreOrLessEquals(view.right, epsilon: 0.01), reason: 'no further than needed');
      final double third = position.pixels;
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(position.pixels, third, reason: 'the second segment is still in view');
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(position.pixels, 0);

      await _press(tester, LogicalKeyboardKey.end);
      expect(position.pixels, position.maxScrollExtent);
      expect(view.left <= segment(5).left - ring && segment(5).right <= view.right, isTrue);
      await _press(tester, LogicalKeyboardKey.home);
      expect(position.pixels, 0);
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(position.pixels, position.maxScrollExtent, reason: 'wraps to the last segment');
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(position.pixels, 0, reason: 'wraps to the first segment');

      // The view was scrolled away from the focus: the next segment is before the view, not after it.
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(segment(1).left - ring, moreOrLessEquals(view.left, epsilon: 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('keys pressed with Alt, Ctrl or Meta held are left to the app', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      int back = 0;
      await pumpKk(
        tester,
        _withBackShortcut(
          onBack: () => back++,
          child: Hold<String>(
            initial: '6h',
            onChanged: changes.add,
            builder: (BuildContext context, String value, ValueChanged<String> set) =>
                KkSegmented<String>(segments: _ranges, value: value, onChanged: set),
          ),
        ),
      );
      await _press(tester, LogicalKeyboardKey.tab);
      await _chord(tester, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.arrowLeft);
      expect(back, 1, reason: 'the shortcut of the app ran');
      expect(await _chord(tester, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.end), isFalse);
      expect(await _chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.arrowRight), isFalse);
      expect(await _chord(tester, LogicalKeyboardKey.altRight, LogicalKeyboardKey.home), isFalse);
      expect(changes, isEmpty);
      // The focus did not move either: a plain arrow goes on from the segment that was selected.
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(changes, <String>['1h']);
      // Shift is not such a key. A browser moves a radio group with it held, too.
      expect(await _chord(tester, LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.arrowRight), isTrue);
      expect(changes, <String>['1h', '6h']);
      expect(back, 1);
    });

    testWidgets('Tab leaves the group in one step', (WidgetTester tester) async {
      final FocusNode after = FocusNode();
      addTearDown(after.dispose);
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {}),
            KkButton(label: 'next', focusNode: after, onPressed: () {}),
          ],
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(after.hasPrimaryFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(after.hasPrimaryFocus, isTrue);
    });

    testWidgets('without a callback, or with enabled false, it is inert', (WidgetTester tester) async {
      await pumpKk(tester, const KkSegmented<String>(segments: _ranges, value: '6h'));
      await tester.tap(find.text('1H'));
      await tester.pump();
      expect(kkTextOf(tester, '6H').color, c.inkFaint);
      expect(_boxAround(tester, '6H').decoration, isNull);

      int calls = 0;
      await pumpKk(
        tester,
        KkSegmented<String>(segments: _ranges, value: '6h', enabled: false, onChanged: (String v) => calls++),
      );
      await tester.tap(find.text('1H'));
      expect(calls, 0);
    });

    testWidgets('expand shares the width equally', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 402,
          child: KkSegmented<String>(segments: _ranges, value: '6h', expand: true, onChanged: (String v) {}),
        ),
      );
      expect(tester.getSize(find.byType(KkSegmented<String>)).width, 402);
      for (final String label in <String>['1H', '6H', '24H', '7D']) {
        expect(_boxAround(tester, label).size.width, 100);
      }
    });

    testChecked('segments that need more width than there is give way and stay in the frame', (
      WidgetTester tester,
    ) async {
      const List<KkSegment<String>> modes = <KkSegment<String>>[
        KkSegment<String>(value: 'auto', cjk: '自動', label: 'auto'),
        KkSegment<String>(value: 'standby', cjk: '平時', label: 'standby'),
        KkSegment<String>(value: 'alert', cjk: '警報', label: 'alert'),
        KkSegment<String>(value: 'drill', cjk: '訓練', label: 'drill'),
      ];
      final List<String> changes = <String>[];
      await pumpKk(
        tester,
        RepaintBoundary(
          key: _shot,
          child: KkBox(
            width: 300,
            alignment: Alignment.topLeft,
            child: KkSegmented<String>(segments: modes, value: 'auto', onChanged: changes.add),
          ),
        ),
      );
      final Color Function(Offset at) shot = await _shoot(tester);
      final Rect frame = tester.getRect(find.byType(KkSegmented<String>));
      expect(frame.size, const Size(300, 32));
      // Each of the four needs more than a quarter of the 298px inside the outline, so each gets a quarter.
      double left = frame.left + 1;
      for (final String label in <String>['AUTO', 'STANDBY', 'ALERT', 'DRILL']) {
        final Rect segment = tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(KkBox)).first);
        expect(segment.left, moreOrLessEquals(left, epsilon: 0.01), reason: label);
        expect(segment.width, moreOrLessEquals(74.5, epsilon: 0.01), reason: label);
        left = segment.right;
        // The label is the part that gives way, 12px before the end of the segment as ever. It is cut there: the
        // few pixels it has left show the start of its first letter.
        final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.size.width, lessThan(text.getMaxIntrinsicWidth(double.infinity)), reason: label);
        expect(segment.right - tester.getRect(find.text(label)).right, moreOrLessEquals(12, epsilon: 0.01));
        expect(_labelInk(tester, shot, label), greaterThan(0), reason: '$label is cut, not left out');
      }
      expect(left, moreOrLessEquals(frame.right - 1, epsilon: 0.01), reason: 'the last one ends at the outline');
      // The lamp and the word before the label are whole.
      final Rect drill = tester.getRect(find.ancestor(of: find.text('DRILL'), matching: find.byType(KkBox)).first);
      expect(tester.getRect(find.text('訓練')).right, lessThan(tester.getRect(find.text('DRILL')).left));
      for (final String word in <String>['自動', '平時', '警報', '訓練']) {
        expect(_labelInk(tester, shot, word), greaterThan(40), reason: word);
      }
      await tester.tapAt(drill.center);
      expect(changes, <String>['drill']);
      expect(tester.takeException(), isNull);
    });

    testChecked('only the widest segments give way, and none when there is room', (WidgetTester tester) async {
      const List<KkSegment<String>> shows = <KkSegment<String>>[
        KkSegment<String>(value: 'all', label: 'all'),
        KkSegment<String>(value: 'up', label: 'nominal'),
        KkSegment<String>(value: 'trouble', label: 'trouble'),
        KkSegment<String>(value: 'offline', label: 'offline'),
      ];
      const List<String> labels = <String>['ALL', 'NOMINAL', 'TROUBLE', 'OFFLINE'];
      Widget build(double? width) => KkBox(
        width: width,
        alignment: Alignment.topLeft,
        child: KkSegmented<String>(segments: shows, value: 'all', onChanged: (String v) {}),
      );
      List<double> widths() => <double>[for (final String label in labels) _boxAround(tester, label).size.width];

      await pumpKk(tester, build(null));
      final List<double> own = widths();
      final double needed = tester.getSize(find.byType(KkSegmented<String>)).width;
      expect(needed, moreOrLessEquals(own.reduce((double a, double b) => a + b) + 2, epsilon: 0.01));

      // With exactly the width it needs, and with more, nothing changes.
      await pumpKk(tester, build(needed));
      expect(widths(), own);
      // A parent that makes the control as wide as it asked to be adds the same widths up in its own way, and
      // may come out a last digit below them. That is not too little room: no segment is touched.
      await pumpKk(tester, build(needed - 0.004));
      expect(widths(), own);
      for (final String label in labels) {
        final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.size.width, text.getMaxIntrinsicWidth(double.infinity), reason: label);
      }
      await pumpKk(tester, IntrinsicWidth(child: build(null)));
      expect(tester.getSize(find.byType(KkSegmented<String>)).width, moreOrLessEquals(needed, epsilon: 0.001));
      expect(widths(), own);
      // A column stretches the frame; the segments keep their widths at its start.
      await pumpKk(
        tester,
        KkBox(
          width: 600,
          child: KkColumn(
            shrinkWrap: true,
            children: <Widget>[KkSegmented<String>(segments: shows, value: 'all', onChanged: (String v) {})],
          ),
        ),
      );
      expect(tester.getSize(find.byType(KkSegmented<String>)).width, 600);
      expect(widths(), own);

      // 30px short: the short one keeps its width, the three long ones share the rest equally.
      await pumpKk(tester, build(needed - 30));
      final List<double> tight = widths();
      expect(tester.getSize(find.byType(KkSegmented<String>)).width, moreOrLessEquals(needed - 30, epsilon: 0.01));
      expect(tight[0], own[0], reason: 'ALL fits as it is');
      final double share = (needed - 30 - 2 - own[0]) / 3;
      for (int i = 1; i < 4; i++) {
        expect(own[i], greaterThan(share), reason: labels[i]);
        expect(tight[i], moreOrLessEquals(share, epsilon: 0.01), reason: labels[i]);
      }
      expect(tester.takeException(), isNull);
    });

    testChecked('segments that gave way are laid out again when their content changes', (WidgetTester tester) async {
      Widget build(List<String> labels, {double scale = 1, bool lamp = true, Key? key}) => Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: KkBox(
            width: 300,
            alignment: Alignment.topLeft,
            child: KkSegmented<int>(
              key: key,
              segments: <KkSegment<int>>[
                for (int i = 0; i < labels.length; i++) KkSegment<int>(value: i, label: labels[i]),
              ],
              value: 0,
              lamp: lamp,
              onChanged: (int v) {},
            ),
          ),
        ),
      );
      // The frame of the control and then each of its segments.
      List<Rect> rects(List<String> labels) => <Rect>[
        tester.getRect(find.byType(KkSegmented<int>)),
        for (final String label in labels)
          tester.getRect(find.ancestor(of: find.text(label.toUpperCase()), matching: find.byType(KkBox)).first),
      ];
      bool whole(String label) {
        final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(label.toUpperCase()));
        return text.size.width == text.getMaxIntrinsicWidth(double.infinity);
      }

      // Turns the control [from] into the one that [to] builds, in the same tree, and compares what comes of it
      // with that control laid out for the first time, under a new key.
      Future<void> change(
        Widget from,
        Widget Function(Key? key) to,
        List<String> labels, {
        required String reason,
      }) async {
        await pumpKk(tester, from);
        await tester.pumpWidget(kkHarness(to(null)));
        final List<Rect> changed = rects(labels);
        await tester.pumpWidget(kkHarness(to(UniqueKey())));
        expect(changed, rects(labels), reason: reason);
      }

      // Two long labels share the width, each held to half of it. One of them becomes short: it takes what it
      // needs now, and the other one, which was cut, is whole.
      const List<String> long = <String>['first long label alpha', 'second long label beta'];
      const List<String> short = <String>['a', 'second long label beta'];
      await pumpKk(tester, build(long));
      expect(rects(long)[1].width, moreOrLessEquals(149, epsilon: 0.01));
      expect(whole(long[1]), isFalse);
      await change(build(long), (Key? key) => build(short, key: key), short, reason: 'a label became short');
      expect(whole(short[1]), isTrue);
      expect(rects(short)[0].width, lessThan(300), reason: 'the control fits now');
      // And long again, in a control that had room for all of it before.
      await change(build(short), (Key? key) => build(long, key: key), long, reason: 'a label became long');
      expect(whole(long[1]), isFalse);

      // All the labels change at once, and the control no longer needs the whole width.
      const List<String> words = <String>['betriebsbereit', 'alarmzustand', 'uebungsbetrieb'];
      const List<String> codes = <String>['ready', 'alert', 'drill'];
      await change(build(words), (Key? key) => build(codes, key: key), codes, reason: 'every label became short');
      expect(rects(codes)[0].width, lessThan(300));

      // Not the words change but the size they are set in.
      const List<String> states = <String>['nominal', 'trouble', 'offline'];
      await change(
        build(states, scale: 1.6),
        (Key? key) => build(states, key: key),
        states,
        reason: 'the text became smaller',
      );
      expect(states.every(whole), isTrue);
      await change(
        build(states),
        (Key? key) => build(states, scale: 1.6, key: key),
        states,
        reason: 'the text became larger',
      );
      expect(states.any(whole), isFalse);

      // Nor the text at all: without their lamps the segments are narrower, and all four fit.
      const List<String> four = <String>['nominal', 'trouble', 'offline', 'standby'];
      await pumpKk(tester, build(four));
      expect(four.any(whole), isFalse);
      await change(
        build(four),
        (Key? key) => build(four, lamp: false, key: key),
        four,
        reason: 'the lamps were taken out',
      );
      expect(four.every(whole), isTrue);
      expect(tester.takeException(), isNull);
    });

    testChecked('expand: the shares stay equal when the labels need more, and the labels give way', (
      WidgetTester tester,
    ) async {
      await pumpKk(
        tester,
        KkBox(
          width: 202,
          height: 40,
          child: KkSegmented<String>(
            segments: _ranges,
            value: '6h',
            expand: true,
            lamp: false,
            onChanged: (String v) {},
          ),
        ),
      );
      // The box fixes the height as well: 38px segments inside the outline.
      expect(tester.getSize(find.byType(KkSegmented<String>)), const Size(202, 40));
      for (final String label in <String>['1H', '6H', '24H', '7D']) {
        expect(_boxAround(tester, label).size, const Size(50, 38), reason: label);
      }
      await pumpKk(
        tester,
        RepaintBoundary(
          key: _shot,
          child: KkBox(
            width: 122,
            child: KkSegmented<String>(
              segments: _ranges,
              value: '6h',
              expand: true,
              lamp: false,
              onChanged: (String v) {},
            ),
          ),
        ),
      );
      final Color Function(Offset at) shot = await _shoot(tester);
      for (final String label in <String>['1H', '6H', '24H', '7D']) {
        expect(_boxAround(tester, label).size.width, 30, reason: label);
        // 30px less the 22px of padding leave 8px for a label. None of the four fits: each is cut after 8px, and
        // what is left of it is painted.
        final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.size.width, moreOrLessEquals(8, epsilon: 0.01), reason: label);
        expect(text.getMaxIntrinsicWidth(double.infinity), greaterThan(8), reason: label);
        expect(_labelInk(tester, shot, label), greaterThan(0), reason: '$label is cut, not left out');
      }
      expect(tester.takeException(), isNull);
    });

    testChecked('a label that is held short is cut at its end, never left out', (WidgetTester tester) async {
      // The range control of the design: two glyphs a label, each narrower than one glyph and an ellipsis.
      const List<String> labels = <String>['1H', '6H', '24H', '7D'];
      Widget build(double? width) => RepaintBoundary(
        key: _shot,
        child: KkBox(
          width: width,
          alignment: Alignment.topLeft,
          child: KkSegmented<String>(segments: _ranges, value: '1h', onChanged: (String v) {}),
        ),
      );
      await pumpKk(tester, build(null));
      final double needed = tester.getSize(find.byType(KkSegmented<String>)).width;
      Color Function(Offset at) shot = await _shoot(tester);
      final Map<String, int> whole = <String, int>{
        for (final String label in labels) label: _labelInk(tester, shot, label),
      };
      final Map<String, double> own = <String, double>{
        for (final String label in labels) label: tester.getSize(find.text(label)).width,
      };

      // Short by a fraction of a pixel, by a few pixels, and by more than a tenth of its width.
      for (final double short in <double>[0.4, 3, 7, 10, 25]) {
        await pumpKk(tester, build(needed - short));
        shot = await _shoot(tester);
        final Rect frame = tester.getRect(find.byType(KkSegmented<String>));
        expect(frame.width, moreOrLessEquals(needed - short, epsilon: 0.01));
        // Half a pixel is too little room already: the last segment ends at the outline, not on it.
        final Rect last = tester.getRect(find.ancestor(of: find.text('7D'), matching: find.byType(KkBox)).first);
        expect(last.right, moreOrLessEquals(frame.right - 1, epsilon: 0.01), reason: '${short}px short');
        for (final String label in labels) {
          final String reason = '$label, ${short}px short';
          final double width = tester.getSize(find.text(label)).width;
          final int ink = _labelInk(tester, shot, label);
          expect(ink, greaterThan(0), reason: reason);
          // What it loses is what it is short by: a label that keeps nine tenths of its width keeps most of its ink.
          if (width >= own[label]! * 0.9) expect(ink, greaterThan(whole[label]! * 0.6), reason: reason);
        }
      }
      expect(tester.takeException(), isNull);
    });

    testChecked('the segments are as tall as the frame, also where a parent makes it taller or lower', (
      WidgetTester tester,
    ) async {
      final Widget control = KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {});
      const List<String> labels = <String>['1H', '6H', '24H', '7D'];
      // A box with a minimum height: the frame is 44 high and the segments fill it inside the outline.
      await pumpKk(tester, KkBox(minHeight: 44, child: control));
      Rect frame = tester.getRect(find.byType(KkSegmented<String>));
      expect(frame.height, 44);
      for (final String label in labels) {
        final Rect segment = tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(KkBox)).first);
        expect(segment.top, frame.top + 1, reason: label);
        expect(segment.height, 42, reason: label);
        // The text stays in the middle of the segment.
        expect(tester.getRect(find.text(label)).center.dy, moreOrLessEquals(frame.center.dy, epsilon: 0.01));
      }
      expect(_boxAround(tester, '6H').decoration!.fill, c.signal, reason: 'the fill is the 42px box');

      // A row that stretches its children to the tallest one fixes the height: 50px, 48px inside the outline.
      await pumpKk(
        tester,
        KkRow(
          shrinkWrap: true,
          cross: KkCrossAlign.stretch,
          children: <Widget>[control, const KkBox(width: 10, height: 50)],
        ),
      );
      frame = tester.getRect(find.byType(KkSegmented<String>));
      expect(frame.height, 50);
      for (final String label in labels) {
        expect(_boxAround(tester, label).size.height, 48, reason: label);
      }
      // And as low as a frame that has less room than they would like: in 20px they are 18px, not cut off at 30.
      await pumpKk(tester, KkBox(height: 20, alignment: Alignment.topLeft, child: control));
      expect(tester.getSize(find.byType(KkSegmented<String>)).height, 20);
      for (final String label in labels) {
        expect(_boxAround(tester, label).size.height, 18, reason: label);
      }
      expect(tester.takeException(), isNull);
    });

    testChecked(
      'asked how wide it would like to be, it says the sum of its segments, or with expand the widest for each',
      (WidgetTester tester) async {
        Widget control({bool expand = false}) =>
            KkSegmented<String>(segments: _ranges, value: '6h', expand: expand, onChanged: (String v) {});
        const List<String> labels = <String>['1H', '6H', '24H', '7D'];
        List<double> widths() => <double>[for (final String label in labels) _boxAround(tester, label).size.width];
        RenderBox box() => tester.renderObject<RenderBox>(find.byType(KkSegmented<String>));

        await pumpKk(tester, control());
        final List<double> own = widths();
        final double sum = own.reduce((double a, double b) => a + b);
        final double widest = own.reduce((double a, double b) => a > b ? a : b);
        expect(widest, own[2], reason: '24H is the widest');
        expect(box().getMinIntrinsicWidth(double.infinity), moreOrLessEquals(sum + 2, epsilon: 0.01));
        expect(box().getMaxIntrinsicWidth(double.infinity), moreOrLessEquals(sum + 2, epsilon: 0.01));
        expect(box().getMinIntrinsicHeight(double.infinity), 32);
        expect(box().getMaxIntrinsicHeight(double.infinity), 32);

        // With expand every segment is as wide as the widest: that is what the control asks for, so a parent that
        // gives it what it asks for does not cut the widest label.
        await pumpKk(tester, IntrinsicWidth(child: control(expand: true)));
        expect(box().getMaxIntrinsicWidth(double.infinity), moreOrLessEquals(widest * 4 + 2, epsilon: 0.01));
        expect(box().getMinIntrinsicWidth(double.infinity), moreOrLessEquals(widest * 4 + 2, epsilon: 0.01));
        expect(tester.getSize(find.byType(KkSegmented<String>)).width, moreOrLessEquals(widest * 4 + 2, epsilon: 0.01));
        for (final String label in labels) {
          expect(_boxAround(tester, label).size.width, moreOrLessEquals(widest, epsilon: 0.01), reason: label);
          final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(label));
          expect(text.size.width, text.getMaxIntrinsicWidth(double.infinity), reason: label);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testChecked('expand: it takes the width there is, and where there is no end to it the segments keep their own', (
      WidgetTester tester,
    ) async {
      Widget control(List<KkSegment<String>> segments) =>
          KkSegmented<String>(segments: segments, value: '6h', expand: true, onChanged: (String v) {});
      const List<String> labels = <String>['1H', '6H', '24H', '7D'];
      List<double> widths() => <double>[for (final String label in labels) _boxAround(tester, label).size.width];
      await pumpKk(tester, KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {}));
      final List<double> own = widths();

      // Offered up to 402px, it takes them all. So does a control without a segment to fill them.
      await pumpKk(tester, KkBox(width: 402, alignment: Alignment.topLeft, child: control(_ranges)));
      expect(tester.getSize(find.byType(KkSegmented<String>)), const Size(402, 32));
      expect(widths(), <double>[100, 100, 100, 100]);
      await pumpKk(
        tester,
        KkBox(width: 402, alignment: Alignment.topLeft, child: control(const <KkSegment<String>>[])),
      );
      expect(tester.getSize(find.byType(KkSegmented<String>)), const Size(402, 2));

      // In a view that scrolls sideways there is no width to share.
      await pumpKk(
        tester,
        KkBox(
          width: 160,
          child: KkScroll(axis: Axis.horizontal, child: control(_ranges)),
        ),
      );
      expect(widths(), own);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a hovered idle segment turns bg-300 with ink text', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkStateOverride(
          hovered: true,
          child: KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {}),
        ),
      );
      expect(_boxAround(tester, '1H').decoration!.fill, c.bg300);
      expect(kkTextOf(tester, '1H').color, c.ink);
      expect(_boxAround(tester, '6H').decoration!.fill, c.signal, reason: 'the selected one keeps its fill');
    });

    testWidgets('the focus ring follows the keyboard and goes when a pointer is pressed', (WidgetTester tester) async {
      await pumpKk(
        tester,
        RepaintBoundary(
          key: _shot,
          child: KkBox(
            padding: const EdgeInsets.all(16),
            child: Hold<String>(
              initial: '6h',
              builder: (BuildContext context, String value, ValueChanged<String> set) =>
                  KkSegmented<String>(segments: _ranges, value: value, onChanged: set),
            ),
          ),
        ),
      );
      final Finder control = find.byType(KkSegmented<String>);
      // Whether the line of a ring is on screen above the segment labelled [text].
      Future<bool> ringOnScreen(String text) async {
        final Rect segment = tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(KkBox)).first);
        final Color Function(Offset at) shot = await _shoot(tester);
        return shot(Offset(segment.center.dx, segment.top - 3)).toARGB32() == c.focus.toARGB32();
      }

      expect(_ringsOf(tester, control), isEmpty);
      await _press(tester, LogicalKeyboardKey.tab);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, '6H')]);
      expect(await ringOnScreen('6H'), isTrue);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, '7D')]);
      expect(await ringOnScreen('6H'), isFalse);
      expect(await ringOnScreen('7D'), isTrue);

      // A mouse leaves the highlight mode as the keyboard set it. The press still hides the focus, as it does
      // on every other control: the segment that was clicked is on, and no ring stays around another one.
      await tester.tap(find.text('1H'), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(_boxAround(tester, '1H').decoration!.fill, c.signal);
      expect(_ringsOf(tester, control), isEmpty);
      expect(await ringOnScreen('7D'), isFalse);

      // The next key that goes down shows it again, around the segment that has the focus.
      await _press(tester, LogicalKeyboardKey.shiftLeft);
      final List<Rect> rings = _ringsOf(tester, control);
      expect(rings, hasLength(1));
      const List<String> live = <String>['1H', '6H', '7D'];
      final String focused = live.singleWhere((String text) => _ringAround(tester, control, text) == rings.single);
      expect(await ringOnScreen(focused), isTrue);
    });

    testWidgets('a pinned focus state rings the tab stop', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkStateOverride(
          focused: true,
          child: KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {}),
        ),
      );
      final Finder control = find.byType(KkSegmented<String>);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, '6H')]);
      await pumpKk(
        tester,
        const KkStateOverride(
          focused: true,
          child: KkSegmented<String>(segments: _ranges, value: '6h'),
        ),
      );
      expect(_ringsOf(tester, control), isEmpty, reason: 'a disabled control never looks focused');
    });

    testWidgets('the focus of the keyboard goes before a pinned one', (WidgetTester tester) async {
      // A catalogue pins the focus of a specimen and does not follow its value. Whoever walks through the
      // specimen with the keyboard still sees where the focus is.
      await pumpKk(
        tester,
        KkStateOverride(
          focused: true,
          child: KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {}),
        ),
      );
      final Finder control = find.byType(KkSegmented<String>);
      await _press(tester, LogicalKeyboardKey.tab);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, '6H')]);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      // The value stayed, and with it the tab stop that the pinned focus is shown on. The focus is on 7D.
      expect(_boxAround(tester, '6H').decoration!.fill, c.signal);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, '7D')]);
    });

    testWidgets('adding and removing segments keeps working', (WidgetTester tester) async {
      Widget build(int n) => KkSegmented<int>(
        segments: <KkSegment<int>>[for (int i = 0; i < n; i++) KkSegment<int>(value: i, label: 'ch.$i')],
        value: 0,
        onChanged: (int v) {},
      );
      await pumpKk(tester, build(4));
      await tester.pumpWidget(kkHarness(build(1)));
      await tester.pumpWidget(kkHarness(build(0)));
      await tester.pumpWidget(kkHarness(build(6)));
      expect(tester.takeException(), isNull);
      expect(find.text('CH.5'), findsOneWidget);
    });

    testWidgets('announces each segment as one of an exclusive group', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(tester, KkSegmented<String>(segments: _ranges, value: '6h', onChanged: (String v) {}));
      expect(
        tester.getSemantics(find.text('6H')),
        isSemantics(isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.text('1H')),
        isSemantics(isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: false),
      );
      handle.dispose();
    });
  });

  group('KkSegmented, multi', () {
    const List<KkSegment<int>> channels = <KkSegment<int>>[
      KkSegment<int>(value: 1, label: 'ch.1'),
      KkSegment<int>(value: 2, label: 'ch.2'),
      KkSegment<int>(value: 3, label: 'ch.3'),
    ];

    testWidgets('each press toggles one segment', (WidgetTester tester) async {
      Set<int>? last;
      await pumpKk(
        tester,
        Hold<Set<int>>(
          initial: const <int>{1},
          onChanged: (Set<int> v) => last = v,
          builder: (BuildContext context, Set<int> values, ValueChanged<Set<int>> set) =>
              KkSegmented<int>.multi(segments: channels, values: values, onValuesChanged: set),
        ),
      );
      await tester.tap(find.text('CH.2'));
      await tester.pump();
      expect(last, <int>{1, 2});
      await tester.tap(find.text('CH.1'));
      await tester.pump();
      expect(last, <int>{2});
      await tester.tap(find.text('CH.2'));
      await tester.pump();
      expect(last, isEmpty);
    });

    testWidgets('arrows move the focus only; Space toggles', (WidgetTester tester) async {
      Set<int>? last;
      await pumpKk(
        tester,
        Hold<Set<int>>(
          initial: const <int>{},
          onChanged: (Set<int> v) => last = v,
          builder: (BuildContext context, Set<int> values, ValueChanged<Set<int>> set) =>
              KkSegmented<int>.multi(segments: channels, values: values, onValuesChanged: set),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(last, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(last, <int>{2});
    });

    testWidgets('the keys bring the segment the focus moves to into view', (WidgetTester tester) async {
      Set<int>? last;
      await pumpKk(
        tester,
        KkBox(
          width: 120,
          child: KkScroll(
            axis: Axis.horizontal,
            child: KkSegmented<int>.multi(
              segments: channels,
              values: const <int>{},
              onValuesChanged: (Set<int> v) => last = v,
            ),
          ),
        ),
      );
      final ScrollPosition position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      expect(position.maxScrollExtent, greaterThan(0));
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.end);
      expect(position.pixels, position.maxScrollExtent);
      await _press(tester, LogicalKeyboardKey.home);
      expect(position.pixels, 0);
      expect(last, isNull, reason: 'the focus moved, nothing was toggled');
    });

    testWidgets('a pinned focus state rings the first segment, until the keyboard has the focus', (
      WidgetTester tester,
    ) async {
      await pumpKk(
        tester,
        KkStateOverride(
          focused: true,
          child: KkSegmented<int>.multi(segments: channels, values: const <int>{3}, onValuesChanged: (Set<int> v) {}),
        ),
      );
      final Finder control = find.byType(KkSegmented<int>);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, 'CH.1')]);
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, 'CH.2')]);
    });

    testWidgets('a segment that is removed with the focus does not leave its ring behind', (WidgetTester tester) async {
      final FocusNode after = FocusNode();
      addTearDown(after.dispose);
      Widget build(int n) => KkColumn(
        shrinkWrap: true,
        cross: KkCrossAlign.start,
        gap: 16,
        children: <Widget>[
          KkSegmented<int>.multi(
            segments: <KkSegment<int>>[for (int i = 0; i < n; i++) KkSegment<int>(value: i, label: 'ch.$i')],
            values: const <int>{},
            onValuesChanged: (Set<int> v) {},
          ),
          KkButton(label: 'next', focusNode: after, onPressed: () {}),
        ],
      );
      await pumpKk(tester, build(3));
      final Finder control = find.byType(KkSegmented<int>);
      after.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_ringsOf(tester, control), <Rect>[_ringAround(tester, control, 'CH.2')]);

      await tester.pumpWidget(kkHarness(build(2)));
      await tester.pump();
      expect(after.hasPrimaryFocus, isTrue, reason: 'the focus went back to where it came from');
      expect(_ringsOf(tester, control), isEmpty);
      await tester.pumpWidget(kkHarness(build(3)));
      await tester.pump();
      expect(_ringsOf(tester, control), isEmpty, reason: 'no segment has the focus');
    });

    testWidgets('announces toggle buttons', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        KkSegmented<int>.multi(segments: channels, values: const <int>{2}, onValuesChanged: (Set<int> v) {}),
      );
      expect(
        tester.getSemantics(find.text('CH.2')),
        isSemantics(isButton: true, hasToggledState: true, isToggled: true),
      );
      handle.dispose();
    });
  });

  group('KkChip', () {
    testWidgets('assist: 28 high, 12px side padding, calls onPressed', (WidgetTester tester) async {
      int presses = 0;
      await pumpKk(tester, KkChip(label: 'add note', icon: KkIcons.plus, onPressed: () => presses++));
      expect(tester.getSize(find.byType(KkChip)).height, 28);
      final Rect chip = tester.getRect(find.byType(KkChip));
      expect(tester.getRect(find.byType(KkIcon)).left - chip.left, 13);
      expect(chip.right - tester.getRect(find.text('ADD NOTE')).right, 13);
      expect(tester.widget<KkIcon>(find.byType(KkIcon)).color, c.signal);
      await tester.tap(find.byType(KkChip));
      expect(presses, 1);
    });

    testWidgets('filter: a press reports the opposite state and the lamp shows it', (WidgetTester tester) async {
      final List<bool> changes = <bool>[];
      await pumpKk(
        tester,
        Hold<bool>(
          initial: false,
          onChanged: changes.add,
          builder: (BuildContext context, bool on, ValueChanged<bool> set) =>
              KkChip.filter(label: 'critical', selected: on, onSelected: set),
        ),
      );
      RenderKkBox chip = _boxAround(tester, 'CRITICAL');
      final double width = chip.size.width;
      expect(chip.decoration!.fill, c.bg100);
      expect(chip.decoration!.edges.top.color, c.inkFaint);
      await tester.tap(find.byType(KkChip));
      await tester.pump();
      expect(changes, <bool>[true]);
      chip = _boxAround(tester, 'CRITICAL');
      expect(chip.decoration!.fill, c.signalDim);
      expect(chip.decoration!.edges.top.color, c.signal);
      expect(chip.size.width, width, reason: 'turning a filter on never changes its width');
      await tester.tap(find.byType(KkChip));
      await tester.pump();
      expect(changes, <bool>[true, false]);
    });

    testWidgets('filter: Enter toggles it from the keyboard', (WidgetTester tester) async {
      bool? last;
      await pumpKk(tester, KkChip.filter(label: 'critical', selected: false, onSelected: (bool v) => last = v));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(last, isTrue);
      expect(ringOf(tester, find.byType(KkChip)).visible, isTrue);
    });

    testWidgets('suggestion: dashed outline, dim ink', (WidgetTester tester) async {
      await pumpKk(tester, KkChip.suggestion(label: 'last 24h', onPressed: () {}));
      final RenderKkBox chip = _boxAround(tester, 'LAST 24H');
      expect(chip.decoration!.edges.top.dashed, isTrue);
      expect(kkTextOf(tester, 'LAST 24H').color, c.inkDim);
    });

    testWidgets('input: only the 20px remove button acts', (WidgetTester tester) async {
      int removed = 0;
      await pumpKk(tester, KkChip.input(label: 'op-07', onRemove: () => removed++));
      await tester.tap(find.text('OP-07'));
      expect(removed, 0);
      final Finder remove = find.byType(KkIcon);
      expect(tester.widget<KkIcon>(remove).icon, KkIcons.close);
      final Rect button = tester.getRect(find.ancestor(of: remove, matching: find.byType(KkBox)).first);
      expect(button.size, const Size(20, 20));
      // 4px right padding inside the 1px outline.
      expect(tester.getRect(find.byType(KkChip)).right - button.right, 5);
      await tester.tap(remove, warnIfMissed: false);
      expect(removed, 1);
      // A chip with nothing to say is the button in its padding, with no gap before it.
      await pumpKk(tester, KkChip.input(label: '', onRemove: () {}));
      expect(tester.getSize(find.byType(KkChip)), const Size(38, 28));
    });

    testWidgets('input: the remove button is reachable by keyboard', (WidgetTester tester) async {
      int removed = 0;
      await pumpKk(tester, KkChip.input(label: 'op-07', onRemove: () => removed++));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(removed, 1);
    });

    testChecked('input: a label too long for the space gives way and the remove button stays in the chip', (
      WidgetTester tester,
    ) async {
      int removed = 0;
      await pumpKk(
        tester,
        KkBox(
          width: 200,
          alignment: Alignment.topLeft,
          child: KkWrap(
            gap: 8,
            children: <Widget>[
              KkChip.input(label: 'operator.seven@command.keikai.example', cjk: '宛先', onRemove: () => removed++),
            ],
          ),
        ),
      );
      final Rect chip = tester.getRect(find.byType(KkChip));
      expect(chip.width, 200, reason: 'the chip takes the width there is');
      final Finder remove = find.byType(KkIcon);
      final Rect button = tester.getRect(find.ancestor(of: remove, matching: find.byType(KkBox)).first);
      expect(button.size, const Size(20, 20));
      expect(chip.right - button.right, 5, reason: 'the button keeps its place at the end of the chip');
      // The word before the label is whole; the label ends in an ellipsis, 6px before the button.
      final Finder label = find.text('OPERATOR.SEVEN@COMMAND.KEIKAI.EXAMPLE');
      final RenderParagraph text = tester.renderObject<RenderParagraph>(label);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.didExceedMaxLines, isTrue);
      expect(button.left - tester.getRect(label).right, moreOrLessEquals(6, epsilon: 0.01));
      expect(tester.getRect(find.text('宛先')).left - chip.left, 13);
      await tester.tapAt(button.center);
      expect(removed, 1);
      expect(tester.takeException(), isNull);
    });

    testChecked('input: a cjk word too long for the space is cut and the remove button stays in the chip', (
      WidgetTester tester,
    ) async {
      // A value the user entered may come as the word alone, and as long as it likes.
      const String word = '非常用ディーゼル発電機二号系統冷却水ポンプ';
      int removed = 0;
      Widget build(double? width, String label) => RepaintBoundary(
        key: _shot,
        child: KkBox(
          fill: c.bg000,
          alignment: Alignment.topLeft,
          child: KkBox(
            width: width,
            alignment: Alignment.topLeft,
            child: KkWrap(
              gap: 8,
              children: <Widget>[KkChip.input(label: label, cjk: word, onRemove: () => removed++)],
            ),
          ),
        ),
      );
      await pumpKk(tester, build(null, ''));
      final double needed = tester.getSize(find.byType(KkChip)).width;
      expect(needed, greaterThan(250));

      // Far too little room, room for the word but not for the button after it, a label behind the word, and
      // then chips that have no room for any of the word: 44px hold the gap and the button, 38px the button.
      for (final (double width, String label) in <(double, String)>[
        (200, ''),
        (120, ''),
        (needed - 12, ''),
        (200, 'pump 2'),
        (44, ''),
        (41, 'pump 2'),
        (38, ''),
      ]) {
        final String reason = '$width wide, label "$label"';
        await pumpKk(tester, build(width, label));
        final Rect chip = tester.getRect(find.byType(KkChip));
        expect(chip.width, width, reason: reason);
        final Finder remove = find.ancestor(of: find.byType(KkIcon), matching: find.byType(KkBox)).first;
        final Rect button = tester.getRect(remove);
        expect(tester.getSize(remove), const Size(20, 20), reason: reason);
        expect(chip.right - button.right, moreOrLessEquals(5, epsilon: 0.01), reason: reason);
        // The word starts where it always does. It is cut 6px before the button: the gap between them is bare,
        // and so is the padding behind the button.
        expect(tester.getRect(find.text(word)).left - chip.left, 13, reason: reason);
        final Color Function(Offset at) shot = await _shoot(tester);
        final Rect inside = chip.deflate(1);
        final double cut = button.left - 6;
        expect(
          _inked(
            shot,
            Rect.fromLTRB(cut < inside.left ? inside.left : cut, inside.top, button.left, inside.bottom),
            c.bg100,
          ),
          0,
          reason: reason,
        );
        expect(
          _inked(shot, Rect.fromLTRB(button.right, inside.top, inside.right, inside.bottom), c.bg100),
          0,
          reason: reason,
        );
        if (width >= 120) {
          expect(
            _inked(shot, Rect.fromLTRB(cut - 24, inside.top, cut, inside.bottom), c.bg100),
            greaterThan(20),
            reason: '$reason: the word runs up to the cut',
          );
        }
        // The whole button is there to be pressed, at its far corners too.
        for (final Offset at in <Offset>[
          button.center,
          button.topLeft + const Offset(1, 1),
          button.bottomRight - const Offset(1, 1),
        ]) {
          removed = 0;
          await tester.tapAt(at);
          expect(removed, 1, reason: '$reason, pressed at $at');
        }
      }

      // A chip without room for the button itself cuts it at its padding. Nothing is painted over the outline
      // or beside the chip.
      await pumpKk(tester, build(30, ''));
      final Rect chip = tester.getRect(find.byType(KkChip));
      expect(chip.width, 30);
      final Color Function(Offset at) shot = await _shoot(tester);
      expect(_inked(shot, Rect.fromLTRB(chip.right - 5, chip.top + 1, chip.right - 1, chip.bottom - 1), c.bg100), 0);
      expect(_inked(shot, Rect.fromLTRB(chip.right, chip.top, chip.right + 40, chip.bottom), c.bg000), 0);
      expect(tester.takeException(), isNull);
    });

    testChecked('a label that fits keeps its own width, whatever the room', (WidgetTester tester) async {
      const List<Widget> chips = <Widget>[
        KkChip(label: 'add note', icon: KkIcons.plus, onPressed: _noop),
        KkChip.filter(label: 'critical', cjk: '警報', selected: true, onSelected: _noopBool),
        KkChip.suggestion(label: 'last 24h', onPressed: _noop),
        KkChip.input(label: 'coolant', cjk: '冷却', onRemove: _noop),
      ];
      // In a wrap each chip is offered the whole width; in a row it is asked how wide it would like to be.
      await pumpKk(tester, const KkWrap(gap: 8, children: chips));
      final List<double> offered = <double>[for (final Element e in find.byType(KkChip).evaluate()) e.size!.width];
      for (final String label in <String>['ADD NOTE', 'CRITICAL', 'LAST 24H', 'COOLANT']) {
        final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.size.width, text.getMaxIntrinsicWidth(double.infinity), reason: label);
        expect(text.didExceedMaxLines, isFalse, reason: label);
      }
      await pumpKk(tester, const KkRow(shrinkWrap: true, gap: 8, children: chips));
      final List<double> asked = <double>[for (final Element e in find.byType(KkChip).evaluate()) e.size!.width];
      expect(offered, asked);
    });

    testWidgets('disabled: offline outline, faint ink, no callbacks', (WidgetTester tester) async {
      await pumpKk(
        tester,
        const KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkChip(label: 'assist'),
            KkChip.filter(label: 'filter', selected: true),
            KkChip.input(label: 'input'),
            KkChip.suggestion(label: 'idea'),
          ],
        ),
      );
      for (final String label in <String>['ASSIST', 'FILTER', 'INPUT', 'IDEA']) {
        final RenderKkBox chip = _boxAround(tester, label);
        expect(chip.decoration!.edges.top.color, c.offline, reason: label);
        expect(chip.decoration!.fill, c.bg100, reason: label);
        expect(kkTextOf(tester, label).color, c.inkFaint, reason: label);
        await tester.tap(find.text(label));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('with enabled false nothing is called', (WidgetTester tester) async {
      int calls = 0;
      await pumpKk(
        tester,
        KkRow(
          shrinkWrap: true,
          children: <Widget>[
            KkChip(label: 'a', enabled: false, onPressed: () => calls++),
            KkChip.input(label: 'b', enabled: false, onRemove: () => calls++),
          ],
        ),
      );
      await tester.tap(find.text('A'));
      await tester.tap(find.byType(KkIcon), warnIfMissed: false);
      expect(calls, 0);
    });

    testWidgets('a semantic label is read instead of the words of the chip', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkChip(label: 'add note', icon: KkIcons.plus, semanticLabel: 'Add a note', onPressed: () {}),
            KkChip.filter(
              label: 'critical',
              cjk: '警報',
              selected: true,
              semanticLabel: 'Only critical',
              onSelected: (bool v) {},
            ),
            KkChip.suggestion(label: 'last 24h', semanticLabel: 'The last day', onPressed: () {}),
            KkChip.input(label: 'op-07', cjk: '宛先', semanticLabel: 'Operator 7', onRemove: () {}),
            KkChip.input(
              label: 'op-08',
              semanticLabel: 'Operator 8',
              removeLabel: 'Remove operator 8',
              onPressed: () {},
              onRemove: () {},
            ),
            KkChip(label: 'plain', cjk: '普通', onPressed: () {}),
          ],
        ),
      );
      SemanticsNode chip(int i) => tester.getSemantics(find.byType(KkChip).at(i));
      expect(chip(0), isSemantics(label: 'Add a note', isButton: true, hasTapAction: true));
      expect(chip(1), isSemantics(label: 'Only critical', hasToggledState: true, isToggled: true, hasTapAction: true));
      expect(chip(2), isSemantics(label: 'The last day', isButton: true));
      // An input chip keeps its remove button, as a node of its own.
      expect(chip(3), isSemantics(label: 'Operator 7'));
      expect(tester.getSemantics(find.bySemanticsLabel('Remove')), isSemantics(isButton: true, hasTapAction: true));
      expect(chip(4), isSemantics(label: 'Operator 8', isButton: true, hasTapAction: true));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Remove operator 8')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      // Without one the words are read.
      expect(chip(5), isSemantics(label: '普通\nPLAIN', isButton: true));
      handle.dispose();
    });
  });

  group('KkCheckbox', () {
    testWidgets('toggles between false and true', (WidgetTester tester) async {
      final List<bool?> changes = <bool?>[];
      await pumpKk(
        tester,
        Hold<bool?>(
          initial: false,
          onChanged: changes.add,
          builder: (BuildContext context, bool? value, ValueChanged<bool?> set) =>
              KkCheckbox(value: value, label: 'log to file', cjk: '記録', onChanged: set),
        ),
      );
      await tester.tap(find.byType(KkCheckbox));
      await tester.pump();
      await tester.tap(find.text('LOG TO FILE'));
      await tester.pump();
      expect(changes, <bool?>[true, false]);
    });

    testWidgets('tristate cycles false, true, mixed', (WidgetTester tester) async {
      final List<bool?> changes = <bool?>[];
      await pumpKk(
        tester,
        Hold<bool?>(
          initial: false,
          onChanged: changes.add,
          builder: (BuildContext context, bool? value, ValueChanged<bool?> set) =>
              KkCheckbox(value: value, tristate: true, onChanged: set, semanticLabel: 'All sectors'),
        ),
      );
      for (int i = 0; i < 4; i++) {
        await tester.tap(find.byType(KkCheckbox));
        await tester.pump();
      }
      expect(changes, <bool?>[true, null, false, true]);
    });

    test('a null value needs tristate', () {
      expect(() => KkCheckbox(value: null, onChanged: (bool? v) {}), throwsAssertionError);
    });

    testWidgets('the box is 16 square with an 8px gap to the label', (WidgetTester tester) async {
      await pumpKk(tester, KkCheckbox(value: true, label: 'notify', onChanged: (bool? v) {}));
      final Rect box = tester.getRect(find.descendant(of: find.byType(KkCheckbox), matching: find.byType(CustomPaint)));
      expect(box.size, const Size(16, 16));
      expect(tester.getRect(find.text('NOTIFY')).left - box.right, 8);
      expect(tester.getSize(find.byType(KkCheckbox)).height, 16);
    });

    testWidgets('Space toggles it and keyboard focus rings the box', (WidgetTester tester) async {
      bool? last;
      await pumpKk(tester, KkCheckbox(value: false, autofocus: true, onChanged: (bool? v) => last = v));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(last, isTrue);
      final RenderKkFocusRing ring = ringOf(tester, find.byType(KkCheckbox));
      expect(ring.visible, isTrue);
      expect(ring.size, const Size(16, 16));
    });

    testWidgets('disabled: no callback, faint label', (WidgetTester tester) async {
      int calls = 0;
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            const KkCheckbox(value: true, label: 'interlock'),
            KkCheckbox(value: false, label: 'purge', enabled: false, onChanged: (bool? v) => calls++),
          ],
        ),
      );
      await tester.tap(find.text('INTERLOCK'));
      await tester.tap(find.text('PURGE'));
      expect(calls, 0);
      expect(kkTextOf(tester, 'INTERLOCK').color, c.inkFaint);
      expect(kkTextOf(tester, 'PURGE').color, c.inkFaint);
    });

    testWidgets('reports checked and mixed to accessibility', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkCheckbox(value: true, onChanged: (bool? v) {}, semanticLabel: 'On'),
            KkCheckbox(value: false, onChanged: (bool? v) {}, semanticLabel: 'Off'),
            KkCheckbox(value: null, tristate: true, onChanged: (bool? v) {}, semanticLabel: 'Some'),
          ],
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('On')),
        isSemantics(hasCheckedState: true, isChecked: true, hasTapAction: true, isEnabled: true),
      );
      expect(tester.getSemantics(find.bySemanticsLabel('Off')), isSemantics(hasCheckedState: true, isChecked: false));
      expect(tester.getSemantics(find.bySemanticsLabel('Some')), isSemantics(isCheckStateMixed: true));
      handle.dispose();
    });
  });

  group('KkRadioGroup', () {
    testWidgets('a tap chooses; the chosen and disabled options do nothing', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      await pumpKk(
        tester,
        Hold<String>(
          initial: 'auto',
          onChanged: changes.add,
          builder: (BuildContext context, String value, ValueChanged<String> set) =>
              KkRadioGroup<String>(options: _modes, value: value, onChanged: set),
        ),
      );
      await tester.tap(find.text('MANUAL'));
      await tester.pump();
      await tester.tap(find.text('MANUAL'));
      await tester.tap(find.text('LOCKED'));
      await tester.pump();
      expect(changes, <String>['manual']);
      expect(kkTextOf(tester, 'LOCKED').color, c.inkFaint);
      expect(kkTextOf(tester, 'MANUAL').color, c.ink);
    });

    testWidgets('column: 16px marks, 8px apart, starting at the left', (WidgetTester tester) async {
      await pumpKk(tester, KkRadioGroup<String>(options: _modes, value: 'auto', onChanged: (String v) {}));
      final Finder marks = find.descendant(of: find.byType(KkRadioGroup<String>), matching: find.byType(CustomPaint));
      expect(marks, findsNWidgets(4));
      expect(tester.getSize(marks.first), const Size(16, 16));
      // A row is as tall as its tallest part: the 16px mark, or the bilingual
      // label (two 15.6px lines sharing a baseline). Rows are 8px apart.
      final double rowHeight = tester.getSize(find.byType(KkOptionLabel).first).height;
      expect(rowHeight, inInclusiveRange(15.6, 19));
      final double step = tester.getTopLeft(marks.at(1)).dy - tester.getTopLeft(marks.at(0)).dy;
      expect(step, moreOrLessEquals((rowHeight < 16 ? 16 : rowHeight) + 8, epsilon: 0.01));
      expect(tester.getTopLeft(marks.first).dx, 0);
      expect(tester.getRect(find.text('自動')).left - tester.getRect(marks.first).right, 8);
    });

    testWidgets('row: options sit 16px apart and wrap', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkBox(
          width: 220,
          child: KkRadioGroup<String>(
            options: _modes,
            value: 'auto',
            direction: Axis.horizontal,
            onChanged: (String v) {},
          ),
        ),
      );
      final Finder marks = find.descendant(of: find.byType(KkRadioGroup<String>), matching: find.byType(CustomPaint));
      expect(tester.getTopLeft(marks.at(1)).dy, tester.getTopLeft(marks.at(0)).dy);
      expect(
        tester.getRect(marks.at(1)).left - tester.getRect(find.text('AUTO')).right,
        moreOrLessEquals(16, epsilon: 0.01),
      );
      expect(tester.getTopLeft(marks.last).dy, greaterThan(tester.getTopLeft(marks.first).dy), reason: 'wraps');
      expect(tester.takeException(), isNull);
    });

    testWidgets('arrow keys move the choice, skip disabled options and wrap', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      await pumpKk(
        tester,
        Hold<String>(
          initial: 'manual',
          onChanged: changes.add,
          builder: (BuildContext context, String value, ValueChanged<String> set) =>
              KkRadioGroup<String>(options: _modes, value: value, onChanged: set),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(changes, <String>['remote'], reason: 'locked is skipped');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(changes.last, 'auto', reason: 'wraps');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(changes.last, 'remote');
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(changes.last, 'auto');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(changes.last, 'remote');
    });

    testWidgets('the keys bring the option they choose into view, with its focus ring', (WidgetTester tester) async {
      final List<int> changes = <int>[];
      await pumpKk(
        tester,
        KkBox(
          width: 300,
          height: 120,
          child: KkScroll(
            child: KkColumn(
              shrinkWrap: true,
              cross: KkCrossAlign.start,
              children: <Widget>[
                Hold<int>(
                  initial: 0,
                  onChanged: changes.add,
                  builder: (BuildContext context, int value, ValueChanged<int> set) => KkRadioGroup<int>(
                    options: <KkRadioOption<int>>[
                      for (int i = 0; i < 8; i++) KkRadioOption<int>(value: i, label: 'bus $i'),
                    ],
                    value: value,
                    onChanged: set,
                  ),
                ),
                KkButton(label: 'apply', onPressed: () {}),
              ],
            ),
          ),
        ),
      );
      final ScrollPosition position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      final Rect view = tester.getRect(find.byType(KkScroll));
      final Finder marks = find.descendant(of: find.byType(KkRadioGroup<int>), matching: find.byType(CustomPaint));
      Rect mark(int i) => tester.getRect(marks.at(i));
      // The ring is 2px away from the mark and 2px wide.
      const double ring = 4;

      await _press(tester, LogicalKeyboardKey.tab);
      for (int i = 1; i <= 4; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown);
        expect(position.pixels, 0, reason: 'option $i was in view already');
      }
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(changes.last, 5);
      expect(mark(5).bottom + ring, moreOrLessEquals(view.bottom, epsilon: 0.01), reason: 'no further than needed');
      final double sixth = position.pixels;
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(position.pixels, sixth, reason: 'option 4 is still in view');

      await _press(tester, LogicalKeyboardKey.end);
      expect(changes.last, 7);
      expect(mark(7).bottom + ring, moreOrLessEquals(view.bottom, epsilon: 0.01));
      await _press(tester, LogicalKeyboardKey.home);
      expect(position.pixels, 0);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(mark(7).bottom + ring, moreOrLessEquals(view.bottom, epsilon: 0.01), reason: 'wraps to the last option');
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(position.pixels, 0, reason: 'wraps to the first option');

      // The view was scrolled away from the focus: the next option is above the view, not below it.
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(changes.last, 1);
      expect(mark(1).top - ring, moreOrLessEquals(view.top, epsilon: 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('keys pressed with Alt, Ctrl or Meta held are left to the app', (WidgetTester tester) async {
      final List<String> changes = <String>[];
      int back = 0;
      await pumpKk(
        tester,
        _withBackShortcut(
          onBack: () => back++,
          child: Hold<String>(
            initial: 'manual',
            onChanged: changes.add,
            builder: (BuildContext context, String value, ValueChanged<String> set) =>
                KkRadioGroup<String>(options: _modes, value: value, onChanged: set),
          ),
        ),
      );
      await _press(tester, LogicalKeyboardKey.tab);
      await _chord(tester, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.arrowLeft);
      expect(back, 1, reason: 'the shortcut of the app ran');
      expect(await _chord(tester, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.arrowDown), isFalse);
      expect(await _chord(tester, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.end), isFalse);
      expect(await _chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.home), isFalse);
      expect(changes, isEmpty);
      // The focus did not move either: a plain arrow goes on from the option that was chosen.
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(changes, <String>['auto']);
      // Shift is not such a key. A browser moves a radio group with it held, too.
      expect(await _chord(tester, LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.arrowDown), isTrue);
      expect(changes, <String>['auto', 'manual']);
      expect(back, 1);
    });

    testWidgets('with nothing chosen Tab lands on the first live option', (WidgetTester tester) async {
      String? chosen;
      await pumpKk(
        tester,
        KkRadioGroup<String>(
          options: const <KkRadioOption<String>>[
            KkRadioOption<String>(value: 'x', label: 'x', enabled: false),
            KkRadioOption<String>(value: 'y', label: 'y'),
            KkRadioOption<String>(value: 'z', label: 'z'),
          ],
          value: null,
          onChanged: (String v) => chosen = v,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(chosen, 'y');
    });

    testWidgets('an option whose value is null is chosen while the value is null', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final List<String?> changes = <String?>[];
      await pumpKk(
        tester,
        Hold<String?>(
          initial: null,
          onChanged: changes.add,
          builder: (BuildContext context, String? value, ValueChanged<String?> set) => KkRadioGroup<String?>(
            options: const <KkRadioOption<String?>>[
              KkRadioOption<String?>(value: null, label: 'none'),
              KkRadioOption<String?>(value: 'a', label: 'bus a'),
            ],
            value: value,
            onChanged: set,
          ),
        ),
      );
      expect(tester.getSemantics(find.text('NONE')), isSemantics(hasCheckedState: true, isChecked: true));
      expect(tester.getSemantics(find.text('BUS A')), isSemantics(hasCheckedState: true, isChecked: false));
      await tester.tap(find.text('NONE'));
      await tester.tap(find.text('BUS A'));
      await tester.pump();
      await tester.tap(find.text('NONE'));
      await tester.pump();
      expect(changes, <String?>['a', null]);
      expect(tester.getSemantics(find.text('NONE')), isSemantics(hasCheckedState: true, isChecked: true));
      handle.dispose();
    });

    testWidgets('a group without a callback is inert', (WidgetTester tester) async {
      await pumpKk(tester, const KkRadioGroup<String>(options: _modes, value: 'auto'));
      await tester.tap(find.text('MANUAL'));
      expect(kkTextOf(tester, 'AUTO').color, c.inkFaint);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the mark: a chosen option keeps its signal outline when it is disabled', (WidgetTester tester) async {
      // What matches the hexagon on its ground, in [edge], with or without the core.
      Object mark(Color edge, {required bool core}) {
        PaintPattern outline() => paints
          ..path(color: c.bg100, style: PaintingStyle.fill)
          ..path(color: edge, style: PaintingStyle.stroke, strokeWidth: 1.5);
        return core
            ? (outline()..path(color: c.signal, style: PaintingStyle.fill))
            : allOf(outline(), isNot(outline()..path()));
      }

      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 16,
          children: <Widget>[
            KkRadioGroup<String>(options: _modes, value: 'manual', onChanged: (String v) {}),
            KkRadioGroup<String>(options: _modes, value: 'locked', onChanged: (String v) {}),
            const KkRadioGroup<String>(options: _modes, value: 'auto'),
          ],
        ),
      );
      final Finder marks = find.descendant(of: find.byType(KkRadioGroup<String>), matching: find.byType(CustomPaint));
      expect(marks, findsNWidgets(12));
      // A live group: the chosen option in signal, the others in faint ink, the disabled one in offline.
      expect(marks.at(0), mark(c.inkFaint, core: false));
      expect(marks.at(1), mark(c.signal, core: true));
      expect(marks.at(2), mark(c.offline, core: false));
      // The disabled option is the chosen one. In the style sheet "checked" is the stronger rule: the hexagon
      // stays in signal around the signal core, and only the label goes faint.
      expect(marks.at(6), mark(c.signal, core: true));
      final Finder label = find.ancestor(of: find.text('LOCKED').at(1), matching: find.byType(KkText));
      expect(tester.widget<KkText>(label.first).color, c.inkFaint);
      // A disabled group: the same for its chosen option, offline for the others.
      expect(marks.at(8), mark(c.signal, core: true));
      expect(marks.at(9), mark(c.offline, core: false));
      expect(marks.at(11), mark(c.offline, core: false));
    });

    testWidgets('the mark: a hovered option is outlined in signal, and a disabled one is never hovered', (
      WidgetTester tester,
    ) async {
      final Finder marks = find.descendant(of: find.byType(KkRadioGroup<String>), matching: find.byType(CustomPaint));
      PaintPattern outline(Color edge) => paints
        ..path(color: c.bg100, style: PaintingStyle.fill)
        ..path(color: edge, style: PaintingStyle.stroke, strokeWidth: 1.5);
      // A pinned hover state shows on every live option. It is not for a disabled one.
      await pumpKk(
        tester,
        KkStateOverride(
          hovered: true,
          child: KkRadioGroup<String>(options: _modes, value: null, onChanged: (String v) {}),
        ),
      );
      expect(marks.at(0), outline(c.signal));
      expect(marks.at(2), outline(c.offline));

      // Nor does a pointer hover over a disabled option: the mark under it stays as it is.
      await pumpKk(tester, KkRadioGroup<String>(options: _modes, value: null, onChanged: (String v) {}));
      expect(marks.at(1), outline(c.inkFaint));
      final TestGesture mouse = await hoverOn(tester, find.text('MANUAL'));
      expect(marks.at(1), outline(c.signal));
      expect(marks.at(0), outline(c.inkFaint), reason: 'only the option under the pointer');
      await mouse.moveTo(tester.getCenter(find.text('LOCKED')));
      await tester.pump();
      expect(marks.at(1), outline(c.inkFaint));
      expect(marks.at(2), outline(c.offline));
    });

    testWidgets('announces radio buttons', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(tester, KkRadioGroup<String>(options: _modes, value: 'manual', onChanged: (String v) {}));
      expect(
        tester.getSemantics(find.text('MANUAL')),
        isSemantics(isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: true),
      );
      expect(
        tester.getSemantics(find.text('LOCKED')),
        isSemantics(isInMutuallyExclusiveGroup: true, isChecked: false, hasEnabledState: true, isEnabled: false),
      );
      handle.dispose();
    });

    testWidgets('empty and changing option lists do not throw', (WidgetTester tester) async {
      Widget build(int n) => KkRadioGroup<int>(
        options: <KkRadioOption<int>>[for (int i = 0; i < n; i++) KkRadioOption<int>(value: i, label: 'bus $i')],
        value: 0,
        onChanged: (int v) {},
      );
      await pumpKk(tester, build(0));
      await tester.pumpWidget(kkHarness(build(3)));
      await tester.pumpWidget(kkHarness(build(1)));
      expect(tester.takeException(), isNull);
    });
  });

  group('KkSwitch', () {
    testWidgets('a press reports the opposite state', (WidgetTester tester) async {
      final List<bool> changes = <bool>[];
      await pumpKk(
        tester,
        Hold<bool>(
          initial: false,
          onChanged: changes.add,
          builder: (BuildContext context, bool value, ValueChanged<bool> set) =>
              KkSwitch(value: value, label: 'aux power', cjk: '補助電源', onChanged: set),
        ),
      );
      await tester.tap(find.text('OFF'));
      await tester.pump();
      await tester.tap(find.text('AUX POWER'));
      await tester.pump();
      expect(changes, <bool>[true, false]);
    });

    testWidgets('the track is 24 high with two cells of at least 34', (WidgetTester tester) async {
      await pumpKk(tester, KkSwitch(value: true, onChanged: (bool v) {}));
      final Size size = tester.getSize(find.byType(KkSwitch));
      expect(size, const Size(70, 24));
      expect(_boxAround(tester, 'ON').size, const Size(34, 22));
      expect(_boxAround(tester, 'OFF').size, const Size(34, 22));
    });

    testWidgets('lights the current cell and outlines the track in signal when on', (WidgetTester tester) async {
      await pumpKk(tester, KkSwitch(value: false, onChanged: (bool v) {}));
      expect(_boxAround(tester, 'OFF').decoration!.fill, c.bg300);
      expect(kkTextOf(tester, 'OFF').color, c.ink);
      expect(_boxAround(tester, 'ON').decoration, isNull);
      expect(kkTextOf(tester, 'ON').color, c.inkFaint);

      await pumpKk(tester, KkSwitch(value: true, onChanged: (bool v) {}));
      expect(_boxAround(tester, 'ON').decoration!.fill, c.signal);
      expect(kkTextOf(tester, 'ON').color, c.onFill);
      expect(kkTextOf(tester, 'OFF').color, c.inkFaint);
      final RenderKkBox track = tester.renderObject<RenderKkBox>(
        find.ancestor(of: find.text('ON'), matching: find.byType(KkBox)).at(1),
      );
      expect(track.decoration!.edges.top.color, c.signal);
    });

    testWidgets('disabled: offline outline, the lit cell turns offline', (WidgetTester tester) async {
      await pumpKk(tester, const KkSwitch(value: true, label: 'bus b'));
      await tester.tap(find.byType(KkSwitch));
      expect(_boxAround(tester, 'ON').decoration!.fill, c.offline);
      expect(kkTextOf(tester, 'BUS B').color, c.inkFaint);
      final RenderKkBox track = tester.renderObject<RenderKkBox>(
        find.ancestor(of: find.text('ON'), matching: find.byType(KkBox)).at(1),
      );
      expect(track.decoration!.edges.top.color, c.offline);
    });

    testWidgets('custom words widen the cells as needed', (WidgetTester tester) async {
      await pumpKk(tester, KkSwitch(value: true, offLabel: 'SAFE', onLabel: 'ARMED', onChanged: (bool v) {}));
      expect(find.text('SAFE'), findsOneWidget);
      expect(_boxAround(tester, 'ARMED').size.width, greaterThan(34));
      expect(tester.getSize(find.byType(KkSwitch)).height, 24);
    });

    testWidgets('the words in the cells are set in capitals, like every Latin label', (WidgetTester tester) async {
      await pumpKk(
        tester,
        KkSwitch(value: true, offLabel: 'safe', onLabel: 'armed', label: 'master arm', onChanged: (bool v) {}),
      );
      expect(find.text('SAFE'), findsOneWidget);
      expect(find.text('ARMED'), findsOneWidget);
      expect(find.text('MASTER ARM'), findsOneWidget);
      // Written in capitals or not, a word takes the same cell.
      final Size typed = _boxAround(tester, 'ARMED').size;
      await pumpKk(
        tester,
        KkSwitch(value: true, offLabel: 'SAFE', onLabel: 'ARMED', label: 'master arm', onChanged: (bool v) {}),
      );
      expect(_boxAround(tester, 'ARMED').size, typed);
      // A word without capitals is left as it is.
      await pumpKk(tester, KkSwitch(value: false, offLabel: '切', onLabel: '入', onChanged: (bool v) {}));
      expect(find.text('切'), findsOneWidget);
      expect(find.text('入'), findsOneWidget);
    });

    testWidgets('Enter toggles it; accessibility sees a switch', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      bool? last;
      await pumpKk(
        tester,
        KkSwitch(value: true, autofocus: true, onChanged: (bool v) => last = v, semanticLabel: 'Coolant pump'),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(last, isFalse);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Coolant pump')),
        isSemantics(hasToggledState: true, isToggled: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('accessibility is told the label and the state, not the words in the cells', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSwitch(value: true, label: 'aux power', cjk: '補助電源', onChanged: (bool v) {}),
            KkSwitch(value: false, offLabel: 'safe', onLabel: 'armed', label: 'master arm', onChanged: (bool v) {}),
            KkSwitch(value: false, onChanged: (bool v) {}),
            KkSwitch(
              value: true,
              label: 'aux power',
              cjk: '補助電源',
              semanticLabel: 'Auxiliary power',
              onChanged: (bool v) {},
            ),
          ],
        ),
      );
      SemanticsNode node(int i) => tester.getSemantics(find.byType(KkSwitch).at(i));
      // Both words are always there, so they say nothing about the state. That is what "toggled" is for.
      expect(
        node(0),
        isSemantics(label: '補助電源\nAUX POWER', hasToggledState: true, isToggled: true, hasTapAction: true),
      );
      expect(node(1), isSemantics(label: 'MASTER ARM', hasToggledState: true, isToggled: false));
      expect(node(2), isSemantics(label: '', hasToggledState: true, isToggled: false, hasTapAction: true));
      // OFF and ON are what "toggled" says already: they are not given a second time, as the value.
      expect(node(0).value, isEmpty);
      expect(node(2).value, isEmpty);
      // A semantic label is read instead of the label beside the track, not with it.
      expect(node(3), isSemantics(label: 'Auxiliary power', hasToggledState: true, isToggled: true));
      handle.dispose();
    });

    testWidgets('accessibility is told a word of your own in the lit cell: it is the value', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpKk(
        tester,
        Hold<bool>(
          initial: false,
          builder: (BuildContext context, bool mi, ValueChanged<bool> set) => KkColumn(
            shrinkWrap: true,
            cross: KkCrossAlign.start,
            children: <Widget>[
              KkSwitch(value: mi, offLabel: 'km', onLabel: 'mi', label: 'units', onChanged: set),
              // The words are not part of a name that replaces the label, and the lit one is still the value.
              KkSwitch(value: true, offLabel: 'safe', onLabel: 'armed', semanticLabel: 'Master arm', onChanged: set),
              const KkSwitch(value: false, offLabel: '切', onLabel: '入', label: 'bus b'),
              // Only one word is custom. The other one is given by the state, like the words of a plain switch.
              KkSwitch(value: false, offLabel: 'standby', label: 'pump', onChanged: set),
              KkSwitch(value: true, offLabel: 'standby', label: 'pump', onChanged: set),
              // The words of a plain switch, typed in small letters.
              KkSwitch(value: true, offLabel: 'off', onLabel: 'on', label: 'aux power', onChanged: set),
            ],
          ),
        ),
      );
      SemanticsNode node(int i) => tester.getSemantics(find.byType(KkSwitch).at(i));
      expect(
        node(0),
        isSemantics(label: 'UNITS', value: 'KM', hasToggledState: true, isToggled: false, hasTapAction: true),
      );
      expect(node(1), isSemantics(label: 'Master arm', value: 'ARMED', hasToggledState: true, isToggled: true));
      expect(node(2), isSemantics(label: 'BUS B', value: '切', hasToggledState: true, isToggled: false));
      expect(node(3), isSemantics(label: 'PUMP', value: 'STANDBY', isToggled: false));
      expect(node(4), isSemantics(label: 'PUMP', isToggled: true));
      expect(node(4).value, isEmpty);
      expect(node(5), isSemantics(label: 'AUX POWER', isToggled: true));
      expect(node(5).value, isEmpty);

      // The value follows the state.
      await tester.tap(find.text('KM'));
      await tester.pump();
      expect(node(0), isSemantics(label: 'UNITS', value: 'MI', hasToggledState: true, isToggled: true));
      handle.dispose();
    });
  });
}
