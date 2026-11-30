import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../support/harness.dart';

KkLogEntry _entry(int i, {KkLevel? level}) => KkLogEntry(
  time: '14:02:${i.toString().padLeft(2, '0')}.000Z',
  source: 'SEC-${i.toString().padLeft(2, '0')}',
  level: level,
  message: 'EVENT $i',
);

/// The fill of the row that shows [message].
Color? _rowFill(WidgetTester tester, String message) {
  final Iterable<KkBox> boxes = tester.widgetList<KkBox>(
    find.ancestor(of: find.text(message), matching: find.byType(KkBox)),
  );
  return boxes.firstWhere((KkBox b) => b.decoration != null).decoration!.fill;
}

/// How much of the row that shows [message] its wipe lets through, 0 to 1.
double _shown(WidgetTester tester, String message) => _shownOf(tester, find.text(message));

/// How much of the row around the one widget that [inRow] finds its wipe lets through, 0 to 1.
double _shownOf(WidgetTester tester, Finder inRow) {
  final RenderClipRect clip = tester.renderObject<RenderClipRect>(
    find.ancestor(of: inRow, matching: find.byType(ClipRect)).first,
  );
  if (clip.clipBehavior == Clip.none) return 1;
  return clip.clipper!.getClip(clip.size).width / clip.size.width;
}

/// The messages of the rows on screen (`EVENT n`, `RETRY n` and `HEARTBEAT`), from the top.
List<String> _messages(WidgetTester tester) {
  final RegExp message = RegExp(r'^(EVENT \d+|RETRY \d+|HEARTBEAT)$');
  final List<Element> texts = find
      .byWidgetPredicate((Widget w) => w is Text && message.hasMatch(w.data ?? ''))
      .evaluate()
      .toList();
  double top(Element e) => (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
  texts.sort((Element a, Element b) => top(a).compareTo(top(b)));
  return <String>[for (final Element e in texts) (e.widget as Text).data!];
}

/// What paints the scrollbar of the log: its thumb is a rectangle, when it is out.
RenderObject _scrollbar(WidgetTester tester) =>
    tester.renderObject(find.descendant(of: find.bySubtype<RawScrollbar>(), matching: find.byType(CustomPaint)).first);

/// Scroll physics that undo what a layout does to a view: the view is put back where it was before.
class _StubbornPhysics extends ClampingScrollPhysics {
  const _StubbornPhysics({super.parent});

  /// How many times a layout has asked where the view should be.
  static int asked = 0;

  @override
  _StubbornPhysics applyTo(ScrollPhysics? ancestor) => _StubbornPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // A viewport lays out again each time its view is moved, for as long as somebody moves it.
    if (++asked > 50) throw StateError('the layout of the view does not come to an end');
    return oldPosition.pixels;
  }
}

class _StubbornBehavior extends KkScrollBehavior {
  const _StubbornBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const _StubbornPhysics();
}

void main() {
  setUpAll(loadKkFonts);

  testWidgets('header is 24px, rows are 26px, columns are 96 / 60 / 92 / rest', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkDataLog(
          entries: <KkLogEntry>[
            _entry(1),
            _entry(2, level: KkLevel.caution),
            _entry(3),
          ],
        ),
      ),
    );
    final Rect log = tester.getRect(find.byType(KkDataLog));
    // 1 border + 24 header + 3 × 26 + 1 border.
    expect(log.size, const Size(600, 104));
    expect(tester.getTopLeft(find.text('TIME')).dx, log.left + 1 + 12);
    expect(tester.getTopLeft(find.text('SRC')).dx, log.left + 1 + 12 + 96 + 12);
    expect(tester.getTopLeft(find.text('LEVEL')).dx, log.left + 1 + 12 + 96 + 12 + 60 + 12);
    expect(tester.getTopLeft(find.text('MESSAGE')).dx, log.left + 1 + 12 + 96 + 12 + 60 + 12 + 92 + 12);
    expect(tester.getTopLeft(find.text('EVENT 1')).dx, tester.getTopLeft(find.text('MESSAGE')).dx);
    final double first = tester.getCenter(find.text('EVENT 1')).dy;
    expect(first, closeTo(log.top + 1 + 24 + 13, 0.6));
    expect(tester.getCenter(find.text('EVENT 2')).dy - first, 26);
    expect(find.text('INFO'), findsNWidgets(2));
    expect(find.text('CAUTION'), findsOneWidget);
  });

  testWidgets('a critical line sits on the deep alert colour with ink text', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkDataLog(
          entries: <KkLogEntry>[
            _entry(1),
            _entry(2, level: KkLevel.critical),
          ],
        ),
      ),
    );
    const KkColors c = KkColors.standby;
    expect(_rowFill(tester, 'EVENT 2'), c.alertDeep);
    expect(_rowFill(tester, 'EVENT 1')!.a, 0);
    expect(tester.widget<Text>(find.text('SEC-02')).style!.color, c.ink);
    expect(tester.widget<Text>(find.text('SEC-01')).style!.color, c.signal);
    expect(tester.widget<Text>(find.text('CRITICAL')).style!.color, c.ink);
  });

  testWidgets('hover raises a line; a critical line keeps its colour', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkDataLog(
          entries: <KkLogEntry>[
            _entry(1),
            _entry(2, level: KkLevel.critical),
          ],
        ),
      ),
    );
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(790, 590));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('EVENT 1')));
    await tester.pump();
    expect(_rowFill(tester, 'EVENT 1'), KkColors.standby.bg300);
    await mouse.moveTo(tester.getCenter(find.text('EVENT 2')));
    await tester.pump();
    expect(_rowFill(tester, 'EVENT 1')!.a, 0);
    expect(_rowFill(tester, 'EVENT 2'), KkColors.standby.alertDeep);
  });

  testWidgets('maxHeight makes it scroll, and it follows new lines at the end', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 10; i++) _entry(i)];
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(entries: entries, maxHeight: 104, controller: controller),
          );
        },
      ),
    );
    expect(tester.getSize(find.byType(KkDataLog)).height, 1 + 24 + 104 + 1);
    expect(controller.position.maxScrollExtent, 10 * 26 - 104);
    expect(controller.offset, 10 * 26 - 104, reason: 'the log starts at its newest line');

    // Not at the end: a new line does not move the view.
    controller.jumpTo(0);
    await tester.pump();
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(10)]);
    await tester.pump();
    await tester.pump();
    expect(controller.offset, 0);

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(11)]);
    await tester.pump();
    await tester.pump();
    expect(controller.position.maxScrollExtent, 12 * 26 - 104);
    expect(controller.offset, controller.position.maxScrollExtent, reason: 'the log follows its newest line');
    expect(find.text('EVENT 11'), findsOneWidget);
  });

  testWidgets('a log first shown with more lines than fit starts at its newest line and follows it', (
    WidgetTester tester,
  ) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
    double height = 130;
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            height: height,
            child: KkDataLog(entries: entries),
          );
        },
      ),
    );
    ScrollPosition position() => tester.state<ScrollableState>(find.byType(Scrollable)).position;
    bool inView(String message) =>
        find.text(message).evaluate().isNotEmpty &&
        tester.getRect(find.byType(KkDataLog)).contains(tester.getCenter(find.text(message)));

    // 130 less the two borders and the 24px header leaves room for four of the thirty lines.
    expect(position().maxScrollExtent, 30 * 26 - 104);
    expect(position().pixels, 30 * 26 - 104);
    expect(inView('EVENT 29'), isTrue);
    expect(find.text('EVENT 0'), findsNothing);

    for (int i = 30; i < 40; i++) {
      rebuild(() => entries = <KkLogEntry>[...entries, _entry(i)]);
      await tester.pump();
    }
    await tester.pump();
    expect(position().maxScrollExtent, 40 * 26 - 104);
    expect(position().pixels, 40 * 26 - 104);
    expect(inView('EVENT 39'), isTrue);

    // The view gets shorter, and the end of the list moves with that: the log stays on its newest line.
    rebuild(() => height = 104);
    await tester.pump();
    await tester.pump();
    expect(position().maxScrollExtent, 40 * 26 - 78);
    expect(position().pixels, 40 * 26 - 78);
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(40)]);
    await tester.pump();
    await tester.pump();
    expect(position().pixels, 41 * 26 - 78);
    expect(inView('EVENT 40'), isTrue);

    // Scrolled away by hand, it stays where the reader put it; back at the end, it follows again.
    await tester.drag(find.byType(Scrollable), const Offset(0, 80));
    await tester.pump();
    final double away = position().pixels;
    expect(away, lessThan(41 * 26 - 78 - 26));
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(41)]);
    await tester.pump();
    await tester.pump();
    expect(position().pixels, away);
    await tester.drag(find.byType(Scrollable), const Offset(0, -200));
    await tester.pump();
    expect(position().pixels, position().maxScrollExtent);
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(42)]);
    await tester.pump();
    await tester.pump();
    expect(position().pixels, 43 * 26 - 78);
    expect(inView('EVENT 42'), isTrue);

    // Scrolled away again, and then lines go until the end of the list is in view: that is the newest line.
    await tester.drag(find.byType(Scrollable), const Offset(0, 80));
    await tester.pump();
    expect(position().pixels, lessThan(position().maxScrollExtent - 26));
    rebuild(() => entries = entries.sublist(0, 2));
    await tester.pump();
    await tester.pump();
    expect(position().pixels, 0);
    for (int i = 43; i < 48; i++) {
      rebuild(() => entries = <KkLogEntry>[...entries, _entry(i)]);
      await tester.pump();
      await tester.pump();
    }
    expect(position().pixels, 7 * 26 - 78);
    expect(inView('EVENT 47'), isTrue);
  });

  testWidgets('a log with more lines than fit is on its newest line in the first frame it is laid out in', (
    WidgetTester tester,
  ) async {
    // Where the first frame is in sight: with motion off, and with motion on for a log that does not wipe in.
    for (final (bool motion, bool newestFirst) in <(bool, bool)>[(false, false), (false, true), (true, false)]) {
      final String which = 'motion: $motion, newestFirst: $newestFirst';
      final List<KkLogEntry> lines = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
      // With the newest line first, the view of this controller starts away from that line.
      final ScrollController controller = ScrollController(initialScrollOffset: newestFirst ? 300 : 0);
      addTearDown(controller.dispose);
      final List<ScrollNotification> scrolls = <ScrollNotification>[];
      // One frame, and no more.
      await tester.pumpWidget(
        kkHarness(
          NotificationListener<ScrollNotification>(
            onNotification: (ScrollNotification notification) {
              scrolls.add(notification);
              return false;
            },
            child: KkBox(
              width: 600,
              height: 130,
              child: KkDataLog(
                key: ValueKey<String>(which),
                entries: newestFirst ? lines.reversed.toList() : lines,
                controller: controller,
                newestFirst: newestFirst,
                boot: !motion,
              ),
            ),
          ),
          motion: motion,
        ),
      );
      expect(controller.position.maxScrollExtent, 30 * 26 - 104, reason: which);
      expect(controller.offset, newestFirst ? 0 : 30 * 26 - 104, reason: which);
      expect(
        _messages(tester),
        newestFirst
            ? <String>['EVENT 29', 'EVENT 28', 'EVENT 27', 'EVENT 26']
            : <String>['EVENT 26', 'EVENT 27', 'EVENT 28', 'EVENT 29'],
        reason: which,
      );

      // The view was laid out there. Nothing scrolled, so no scrollbar thumb comes out either.
      await tester.pump();
      expect(scrolls, isEmpty, reason: which);
      expect(_scrollbar(tester), isNot(paints..rrect()), reason: which);
      expect(controller.offset, newestFirst ? 0 : 30 * 26 - 104, reason: which);
    }
  });

  testWidgets('the frame that brings a line shows it, and so does the frame that changes the size of the view', (
    WidgetTester tester,
  ) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
    double height = 130;
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            height: height,
            child: KkDataLog(entries: entries, controller: controller, boot: false),
          );
        },
      ),
      motion: true,
    );
    List<String> events(int from, int to) => <String>[for (int i = from; i <= to; i++) 'EVENT $i'];

    // A line with every frame, one frame for each.
    for (int i = 30; i < 60; i++) {
      rebuild(() => entries = <KkLogEntry>[...entries, _entry(i)]);
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.offset, (i + 1) * 26 - 104, reason: 'EVENT $i');
      expect(_messages(tester), events(i - 3, i));
    }
    // The log went there by itself. Nobody scrolled, and no scrollbar thumb is out.
    expect(_scrollbar(tester), isNot(paints..rrect()));

    // The view gets shorter and taller: its newest line stays at the foot of it.
    rebuild(() => height = 104);
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.offset, 60 * 26 - 78);
    expect(_messages(tester), events(57, 59));
    rebuild(() => height = 182);
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.offset, 60 * 26 - 156);
    expect(_messages(tester), events(54, 59));

    // Lines go and one comes, in one frame.
    rebuild(() => entries = <KkLogEntry>[...entries.skip(20), _entry(60)]);
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.offset, 41 * 26 - 156);
    expect(_messages(tester), events(55, 60));

    // The reader scrolls away in the very frame that brings a line, and stays where that was.
    await tester.drag(find.byType(Scrollable), const Offset(0, 80));
    final double away = controller.offset;
    expect(away, lessThan(41 * 26 - 156 - 26));
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(61)]);
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.offset, away);
    expect(_messages(tester), isNot(contains('EVENT 61')));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a view that comes back to the end its scroll position knows of goes on to the newest line', (
    WidgetTester tester,
  ) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 60; i++) _entry(i)];
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(entries: entries, maxHeight: 104, controller: controller),
          );
        },
      ),
    );
    // The reader is at the top when three lines arrive at the far end. None of the rows that are built
    // changes, and a list with nothing to lay out does not measure itself again: its scroll position may go on
    // ending at EVENT 59 until the view moves.
    controller.jumpTo(0);
    await tester.pump();
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(60), _entry(61), _entry(62)]);
    await tester.pump();
    expect(controller.offset, 0);

    // Back to the newest line, the way an app does it: to the end that the position knows of.
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(controller.position.maxScrollExtent, 63 * 26 - 104);
    expect(controller.offset, 63 * 26 - 104);
    expect(_messages(tester), <String>['EVENT 59', 'EVENT 60', 'EVENT 61', 'EVENT 62']);
    // The log is held again, and follows.
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(63)]);
    await tester.pump();
    expect(controller.offset, 64 * 26 - 104);
    expect(_messages(tester).last, 'EVENT 63');
  });

  testWidgets('a log that holds its newest line stays on it when the order of the list is turned', (
    WidgetTester tester,
  ) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
    bool newestFirst = false;
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(entries: entries, maxHeight: 104, controller: controller, newestFirst: newestFirst),
          );
        },
      ),
    );
    void turn() => rebuild(() {
      newestFirst = !newestFirst;
      entries = entries.reversed.toList();
    });

    expect(controller.offset, 30 * 26 - 104);
    turn();
    await tester.pump();
    expect(controller.offset, 0);
    expect(_messages(tester), <String>['EVENT 29', 'EVENT 28', 'EVENT 27', 'EVENT 26']);
    turn();
    await tester.pump();
    expect(controller.offset, 30 * 26 - 104);
    expect(_messages(tester), <String>['EVENT 26', 'EVENT 27', 'EVENT 28', 'EVENT 29']);

    // A view that the reader took away from the newest line is left where it is.
    controller.jumpTo(260);
    await tester.pump();
    turn();
    await tester.pump();
    expect(controller.offset, 260);
  });

  testWidgets('scroll physics that put the view back do not keep a log in its layout', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    _StubbornPhysics.asked = 0;
    await pumpKk(
      tester,
      ScrollConfiguration(
        behavior: const _StubbornBehavior(),
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkBox(
              width: 600,
              child: KkDataLog(entries: entries, maxHeight: 104, controller: controller),
            );
          },
        ),
      ),
    );
    // Physics are not asked when a view is first laid out.
    expect(controller.offset, 30 * 26 - 104);
    expect(_StubbornPhysics.asked, 0);

    // The log sends its view to the new line once, the physics take it back, and that is where it stays.
    for (int i = 30; i < 33; i++) {
      rebuild(() => entries = <KkLogEntry>[...entries, _entry(i)]);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(controller.position.maxScrollExtent, (i + 1) * 26 - 104);
      expect(controller.offset, 30 * 26 - 104);
    }
    expect(_StubbornPhysics.asked, 3);
  });

  testWidgets('with autoScroll off a log starts at its first line and only follows once it is on and at the end', (
    WidgetTester tester,
  ) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
    bool auto = false;
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(entries: entries, maxHeight: 104, controller: controller, autoScroll: auto),
          );
        },
      ),
    );
    Future<void> add(int i) async {
      rebuild(() => entries = <KkLogEntry>[...entries, _entry(i)]);
      await tester.pump();
      await tester.pump();
    }

    expect(controller.offset, 0);
    expect(find.text('EVENT 0'), findsOneWidget);
    await add(30);
    expect(controller.offset, 0);

    // Switched on while the view is away from the newest line: there is nothing to hold on to.
    rebuild(() => auto = true);
    await add(31);
    expect(controller.offset, 0);
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await add(32);
    expect(controller.offset, 33 * 26 - 104);

    // Switched off, the view stays behind when a line comes, and is not at the newest line when it is on again.
    rebuild(() => auto = false);
    await add(33);
    expect(controller.offset, 33 * 26 - 104);
    rebuild(() => auto = true);
    await add(34);
    expect(controller.offset, 33 * 26 - 104);
  });

  testWidgets('logs that share a controller each follow in their own view', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)];
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkColumn(
            shrinkWrap: true,
            children: <Widget>[
              KkBox(
                width: 600,
                child: KkDataLog(entries: entries, maxHeight: 104, controller: controller),
              ),
              KkBox(
                width: 600,
                child: KkDataLog(entries: entries, maxHeight: 52, controller: controller),
              ),
            ],
          );
        },
      ),
    );
    expect(controller.positions.map((ScrollPosition p) => p.pixels), <double>[30 * 26 - 104, 30 * 26 - 52]);
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(30)]);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.positions.map((ScrollPosition p) => p.pixels), <double>[31 * 26 - 104, 31 * 26 - 52]);
  });

  testWidgets('newestFirst follows the top; autoScroll: false never moves', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 9; i >= 0; i--) _entry(i)];
    late StateSetter rebuild;
    bool auto = true;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(
              entries: entries,
              maxHeight: 104,
              controller: controller,
              newestFirst: true,
              autoScroll: auto,
            ),
          );
        },
      ),
    );
    rebuild(() => entries = <KkLogEntry>[_entry(10), ...entries]);
    await tester.pump();
    await tester.pump();
    expect(controller.offset, 0);
    expect(find.text('EVENT 10'), findsOneWidget);

    controller.jumpTo(52);
    rebuild(() {
      auto = false;
      entries = <KkLogEntry>[_entry(11), ...entries];
    });
    await tester.pump();
    await tester.pump();
    expect(controller.offset, 52);
  });

  testWidgets('fills a fixed height and scrolls inside it', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(width: 500, height: 130, child: KkDataLog(entries: <KkLogEntry>[for (int i = 0; i < 30; i++) _entry(i)])),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(KkDataLog)), const Size(500, 130));
    expect(find.text('EVENT 29'), findsOneWidget);
    expect(find.text('EVENT 0'), findsNothing, reason: 'off screen lines are not built');
    await tester.dragFrom(tester.getCenter(find.text('EVENT 27')), const Offset(0, 52));
    await tester.pump();
    expect(find.text('EVENT 29'), findsNothing);
  });

  testWidgets('a line that is new to the list wipes in on signal-dim, then clears', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[_entry(1)];
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(width: 600, child: KkDataLog(entries: entries, boot: false));
        },
      ),
      motion: true,
    );
    await tester.pump(const Duration(seconds: 1));
    // Lines that were there from the start do not animate.
    expect(_rowFill(tester, 'EVENT 1')!.a, 0);

    rebuild(() => entries = <KkLogEntry>[...entries, _entry(2)]);
    await tester.pump();
    RenderClipRect clipOf() => tester.renderObject<RenderClipRect>(
      find.ancestor(of: find.text('EVENT 2'), matching: find.byType(ClipRect)).first,
    );
    double shown() => clipOf().clipper!.getClip(clipOf().size).width / clipOf().size.width;

    expect(shown(), 0);
    // The wipe takes the first 0.45s in ten steps; at 0.2s it is 4/10 across.
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown(), closeTo(0.4, 1e-9));
    expect(_rowFill(tester, 'EVENT 2'), KkColors.standby.signalDim);
    expect(_rowFill(tester, 'EVENT 1')!.a, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(clipOf().clipBehavior, Clip.none);
    // Then the ground clears in ten steps over the remaining 0.55s.
    await tester.pump(const Duration(milliseconds: 250));
    final Color mid = _rowFill(tester, 'EVENT 2')!;
    expect(mid.a, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_rowFill(tester, 'EVENT 2')!.a, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the ground of a new line keeps the signal colour while it clears', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[_entry(1)];
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(width: 600, child: KkDataLog(entries: entries, boot: false));
        },
      ),
      motion: true,
    );
    const KkColors c = KkColors.standby;
    List<int> rgb(Color color) => <int>[(color.r * 255).round(), (color.g * 255).round(), (color.b * 255).round()];
    expect(rgb(c.signalDim), <int>[66, 36, 16]);

    // What a browser paints for `.kk-log__row.is-new` at these moments of `kk-row-in`: the colour stays and
    // its alpha goes, because CSS mixes the signal ground with the clear ground of the row premultiplied.
    // 500ms rgb(66, 36, 16) · 600ms rgba(66, 36, 16, 0.8) · 800ms rgba(66, 36, 16, 0.4) · 900ms rgba(66, 36, 16, 0.2)
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(2)]);
    await tester.pump();
    int at = 0;
    for (final (int ms, double alpha) in <(int, double)>[(500, 1), (600, 0.8), (800, 0.4), (900, 0.2), (1000, 0)]) {
      await tester.pump(Duration(milliseconds: ms - at));
      at = ms;
      final Color ground = _rowFill(tester, 'EVENT 2')!;
      expect(ground.a, closeTo(alpha, 1e-9), reason: 'at ${ms}ms');
      if (alpha > 0) expect(rgb(ground), <int>[66, 36, 16], reason: 'at ${ms}ms');
    }

    // A row with a ground of its own goes from the signal ground to that: a critical line to the deep alert
    // colour, a line under the pointer to the hover ground (rgb(59, 35, 21) at 600ms in a browser).
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('EVENT 2')) + const Offset(0, 26));
    addTearDown(mouse.removePointer);
    rebuild(() => entries = <KkLogEntry>[...entries, _entry(3), _entry(4, level: KkLevel.critical)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final Color hovered = _rowFill(tester, 'EVENT 3')!;
    expect(hovered.a, 1);
    expect(rgb(hovered), <int>[59, 35, 21]);
    expect(_rowFill(tester, 'EVENT 4'), Color.lerp(c.alertDeep, c.signalDim, 0.8));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_rowFill(tester, 'EVENT 3'), c.bg300);
    expect(_rowFill(tester, 'EVENT 4'), c.alertDeep);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a line that moves to another place in the list keeps its wipe', (WidgetTester tester) async {
    List<KkLogEntry> entries = <KkLogEntry>[_entry(1)];
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(width: 600, child: KkDataLog(entries: entries, boot: false, newestFirst: true));
        },
      ),
      motion: true,
    );
    rebuild(() => entries = <KkLogEntry>[_entry(2), ...entries]);
    await tester.pump();
    expect(_shown(tester, 'EVENT 2'), 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_shown(tester, 'EVENT 2'), 1);

    // The next line goes in above it: the row of EVENT 2 is now the second one, and carries on.
    rebuild(() => entries = <KkLogEntry>[_entry(3), ...entries]);
    await tester.pump();
    expect(tester.getCenter(find.text('EVENT 2')).dy - tester.getCenter(find.text('EVENT 3')).dy, 26);
    expect(_shown(tester, 'EVENT 3'), 0);
    expect(_shown(tester, 'EVENT 2'), 1, reason: 'the line wiped in half a second ago');
    expect(_rowFill(tester, 'EVENT 2'), KkColors.standby.signalDim);
    // 0.6s after EVENT 2 arrived its ground is clearing; 1s after, it is clear, while EVENT 3 is on its way.
    await tester.pump(const Duration(milliseconds: 300));
    expect(_rowFill(tester, 'EVENT 2')!.a, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_rowFill(tester, 'EVENT 2')!.a, 0);
    expect(_shown(tester, 'EVENT 3'), 1);
    expect(_rowFill(tester, 'EVENT 3'), KkColors.standby.signalDim);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('every line of a log that drops its oldest line settles, however fast lines arrive', (
    WidgetTester tester,
  ) async {
    KkLogEntry line(int i) => KkLogEntry(id: i, time: '14:02:00Z', source: 'SEC-04', message: 'EVENT $i');
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 1; i <= 5; i++) line(i)];
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(width: 600, child: KkDataLog(entries: entries, boot: false));
        },
      ),
      motion: true,
    );
    // A line every 0.3s, and the oldest one goes: every row moves up by one each time.
    for (int i = 6; i <= 15; i++) {
      rebuild(() => entries = <KkLogEntry>[...entries.skip(1), line(i)]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(entries.map((KkLogEntry e) => e.message), <String>[for (int i = 11; i <= 15; i++) 'EVENT $i']);
    // EVENT 11 came 1.5s ago and EVENT 12 1.2s ago: they have settled.
    for (final String message in <String>['EVENT 11', 'EVENT 12']) {
      expect(_shown(tester, message), 1, reason: message);
      expect(_rowFill(tester, message)!.a, 0, reason: message);
    }
    // EVENT 13 (0.9s) and EVENT 14 (0.6s) are wiped in and clearing, EVENT 15 (0.3s) is 6/10 across.
    for (final String message in <String>['EVENT 13', 'EVENT 14']) {
      expect(_shown(tester, message), 1, reason: message);
      expect(_rowFill(tester, message)!.a, inExclusiveRange(0, 1), reason: message);
    }
    expect(_shown(tester, 'EVENT 15'), closeTo(0.6, 1e-9));
    expect(_rowFill(tester, 'EVENT 15'), KkColors.standby.signalDim);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the wipe of a line runs from the moment the line arrived, whenever its row is built', (
    WidgetTester tester,
  ) async {
    KkLogEntry line(int i) => KkLogEntry(id: i, time: '14:02:00Z', source: 'SEC-04', message: 'EVENT $i');
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 40; i++) line(i)];
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    Widget log() => StatefulBuilder(
      builder: (BuildContext context, StateSetter setState) {
        rebuild = setState;
        return KkBox(
          width: 600,
          child: KkDataLog(entries: entries, maxHeight: 104, controller: controller, boot: false),
        );
      },
    );
    await pumpKk(tester, log(), motion: true);
    Future<void> add(int i) async {
      rebuild(() => entries = <KkLogEntry>[...entries, line(i)]);
      await tester.pump();
    }

    Future<void> toEnd() async {
      controller.jumpTo(entries.length * 26 - 104);
      await tester.pump();
    }

    // The reader is at the top of the list, and a line arrives at its end, where no row is built.
    controller.jumpTo(0);
    await tester.pump();
    await add(40);
    expect(find.text('EVENT 40', skipOffstage: false), findsNothing);
    // A minute later the reader goes there: the line is not new any more.
    await tester.pump(const Duration(seconds: 60));
    await toEnd();
    expect(_shown(tester, 'EVENT 40'), 1);
    expect(_rowFill(tester, 'EVENT 40')!.a, 0);

    // A line that comes into view during its second is as far as it would be had it been in view all along.
    controller.jumpTo(0);
    await tester.pump();
    await add(41);
    await tester.pump(const Duration(milliseconds: 200));
    await toEnd();
    expect(_shown(tester, 'EVENT 41'), closeTo(0.4, 1e-9));
    expect(_rowFill(tester, 'EVENT 41'), KkColors.standby.signalDim);
    // Scrolled out of reach and back again, it has gone on meanwhile: at 0.7s the ground is clearing.
    await tester.pump(const Duration(milliseconds: 100));
    controller.jumpTo(0);
    await tester.pump();
    expect(find.text('EVENT 41', skipOffstage: false), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await toEnd();
    expect(_shown(tester, 'EVENT 41'), 1);
    expect(_rowFill(tester, 'EVENT 41')!.a, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_rowFill(tester, 'EVENT 41')!.a, 0);

    // Motion goes off while a line is on its way: the line is there at once.
    await add(42);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_shown(tester, 'EVENT 42'), closeTo(0.4, 1e-9));
    await pumpKk(tester, log());
    expect(_shown(tester, 'EVENT 42'), 1);
    expect(_rowFill(tester, 'EVENT 42')!.a, 0);
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'nothing is left running');
  });

  testWidgets('a line that repeats an earlier one is a new line: it wipes in and the log follows it', (
    WidgetTester tester,
  ) async {
    // The times are in whole seconds, as the design writes them, and two beats can fall into one second.
    KkLogEntry beat(int second) => KkLogEntry(time: '14:02:0${second}Z', source: 'SEC-04', message: 'HEARTBEAT');
    for (final bool newestFirst in <bool>[false, true]) {
      List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 8; i++) beat(i)];
      if (newestFirst) entries = entries.reversed.toList();
      late StateSetter rebuild;
      final ScrollController controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkBox(
              width: 600,
              child: KkDataLog(
                key: ValueKey<bool>(newestFirst),
                entries: entries,
                maxHeight: 104,
                controller: controller,
                newestFirst: newestFirst,
                boot: false,
              ),
            );
          },
        ),
        motion: true,
      );
      Future<void> add(KkLogEntry line) async {
        rebuild(() => entries = newestFirst ? <KkLogEntry>[line, ...entries] : <KkLogEntry>[...entries, line]);
        await tester.pump();
        await tester.pump();
      }

      // The row of the newest line, and of the one before it.
      Finder newest() => newestFirst ? find.text('HEARTBEAT').first : find.text('HEARTBEAT').last;
      Finder second() => newestFirst ? find.text('HEARTBEAT').at(1) : find.text('HEARTBEAT').at(2);
      double end() => newestFirst ? 0 : controller.position.maxScrollExtent;

      await tester.pump(const Duration(seconds: 1));
      expect(controller.offset, end());
      await add(beat(8));
      expect(_shownOf(tester, newest()), 0);
      // Long enough for that line to have settled.
      await tester.pump(const Duration(milliseconds: 1500));

      // The same second again: a line like the newest one.
      await add(beat(8));
      expect(controller.position.maxScrollExtent, 10 * 26 - 104);
      expect(controller.offset, end(), reason: 'newestFirst: $newestFirst');
      expect(_shownOf(tester, newest()), 0, reason: 'newestFirst: $newestFirst');
      expect(_shownOf(tester, second()), 1, reason: 'the line that was there stays as it is');
      await tester.pump(const Duration(milliseconds: 200));
      expect(_shownOf(tester, newest()), closeTo(0.4, 1e-9));
      expect(_shownOf(tester, second()), 1);
      await tester.pump(const Duration(milliseconds: 800));
      expect(_shownOf(tester, newest()), 1);

      // The log goes on following after that.
      await add(beat(9));
      await add(beat(9));
      expect(controller.position.maxScrollExtent, 12 * 26 - 104);
      expect(controller.offset, end(), reason: 'newestFirst: $newestFirst');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a list that its owner changes in place is read again each time the log is built', (
    WidgetTester tester,
  ) async {
    KkLogEntry line(int i, [String word = 'EVENT']) =>
        KkLogEntry(id: i, time: '14:02:00Z', source: 'SEC-04', message: '$word $i');
    final List<KkLogEntry> entries = <KkLogEntry>[for (int i = 0; i < 10; i++) line(i)];
    late StateSetter rebuild;
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(entries: entries, maxHeight: 104, controller: controller, boot: false),
          );
        },
      ),
      motion: true,
    );
    await tester.pump(const Duration(seconds: 1));

    // The usual way to feed a log: one list, add and setState.
    for (int i = 10; i < 13; i++) {
      rebuild(() => entries.add(line(i)));
      await tester.pump();
      await tester.pump();
      expect(controller.position.maxScrollExtent, (i + 1) * 26 - 104);
      expect(controller.offset, controller.position.maxScrollExtent, reason: 'the log follows EVENT $i');
      expect(_shown(tester, 'EVENT $i'), 0, reason: 'EVENT $i is new');
      await tester.pump(const Duration(milliseconds: 200));
      expect(_shown(tester, 'EVENT $i'), closeTo(0.4, 1e-9));
      expect(_rowFill(tester, 'EVENT $i'), KkColors.standby.signalDim);
      await tester.pump(const Duration(milliseconds: 1300));
      expect(_shown(tester, 'EVENT $i'), 1);
    }

    // A rebuild with nothing changed starts nothing.
    rebuild(() {});
    await tester.pump();
    expect(_messages(tester), <String>['EVENT 9', 'EVENT 10', 'EVENT 11', 'EVENT 12']);
    for (int i = 9; i < 13; i++) {
      expect(_shown(tester, 'EVENT $i'), 1);
      expect(_rowFill(tester, 'EVENT $i')!.a, 0);
    }

    // A line that is replaced or removed in place shows as it is now, and is no new line.
    rebuild(() {
      entries[11] = line(11, 'RETRY');
      entries.removeAt(10);
    });
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_messages(tester), <String>['EVENT 8', 'EVENT 9', 'RETRY 11', 'EVENT 12']);
    expect(_shown(tester, 'RETRY 11'), 1);
    expect(_rowFill(tester, 'RETRY 11')!.a, 0);

    // Sixty lines, and the view at the last of them: the list keeps rows for what is in view and for 250px on
    // either side of it, so the first lines have no row now.
    rebuild(() => entries.addAll(<KkLogEntry>[for (int i = 13; i < 61; i++) line(i)]));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(entries, hasLength(60));
    expect(controller.offset, 60 * 26 - 104);
    expect(_messages(tester), <String>['EVENT 57', 'EVENT 58', 'EVENT 59', 'EVENT 60']);
    expect(find.text('EVENT 0', skipOffstage: false), findsNothing);

    // Lines are dropped and the log is not built again yet. The rows that the list has to build meanwhile, as
    // they scroll into view, are those of the list as the log last read it: fourteen of them here, where the
    // list of the owner has ten lines left.
    entries.removeRange(0, 50);
    controller.jumpTo(0);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_messages(tester), <String>['EVENT 0', 'EVENT 1', 'EVENT 2', 'EVENT 3']);
    expect(find.text('EVENT 9', skipOffstage: false), findsOneWidget);
    expect(find.text('EVENT 51', skipOffstage: false), findsNothing);
    rebuild(() {});
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.position.maxScrollExtent, 10 * 26 - 104);
    expect(_messages(tester), <String>['EVENT 51', 'EVENT 52', 'EVENT 53', 'EVENT 54']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a press that is down on a line when another line arrives still lands', (WidgetTester tester) async {
    final List<String> taps = <String>[];
    List<KkLogEntry> entries = <KkLogEntry>[_entry(2), _entry(1)];
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(entries: entries, newestFirst: true, onEntryTap: (KkLogEntry e) => taps.add(e.message)),
          );
        },
      ),
    );
    final TestGesture press = await tester.startGesture(tester.getCenter(find.text('EVENT 2')));
    rebuild(() => entries = <KkLogEntry>[_entry(3), ...entries]);
    await tester.pump();
    await press.up();
    await tester.pump();
    expect(taps, <String>['EVENT 2']);
  });

  testWidgets('equal lines each have a row of their own, whatever comes and goes around them', (
    WidgetTester tester,
  ) async {
    const KkLogEntry beat = KkLogEntry(time: '14:02:31Z', source: 'SEC-04', message: 'HEARTBEAT');
    KkLogEntry line(int i) => KkLogEntry(id: i, time: '14:02:31Z', source: 'SEC-04', message: 'EVENT $i');
    for (final bool newestFirst in <bool>[false, true]) {
      List<KkLogEntry> entries = <KkLogEntry>[beat, line(1), beat, line(2)];
      late StateSetter rebuild;
      await pumpKk(
        tester,
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return KkBox(
              width: 600,
              child: KkDataLog(entries: entries, newestFirst: newestFirst),
            );
          },
        ),
      );
      final List<List<KkLogEntry>> steps = <List<KkLogEntry>>[
        // The oldest line goes and a new one comes, at either end of the list.
        <KkLogEntry>[line(1), beat, line(2), line(3)],
        <KkLogEntry>[line(4), line(1), beat, line(2)],
        // Equal lines come, go and change places with the others.
        <KkLogEntry>[beat, line(4), beat, line(1), beat],
        <KkLogEntry>[line(1), beat, beat, line(4)],
        <KkLogEntry>[beat],
        <KkLogEntry>[beat, beat, beat],
        <KkLogEntry>[line(5), beat, line(6)],
      ];
      for (final List<KkLogEntry> step in steps) {
        rebuild(() => entries = step);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(_messages(tester), <String>[
          for (final KkLogEntry e in step) e.message,
        ], reason: 'newestFirst: $newestFirst');
      }
    }
  });

  testWidgets('lines can be pressed, with the pointer and from the keyboard', (WidgetTester tester) async {
    final List<String> taps = <String>[];
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkDataLog(
          entries: <KkLogEntry>[_entry(1), _entry(2)],
          onEntryTap: (KkLogEntry e) => taps.add(e.message),
        ),
      ),
    );
    await tester.tap(find.text('EVENT 2'));
    expect(taps, <String>['EVENT 2']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, <String>['EVENT 2', 'EVENT 1']);
  });

  testWidgets('a line keeps the keyboard focus when lines arrive and the oldest go', (WidgetTester tester) async {
    final List<String> taps = <String>[];
    List<KkLogEntry> entries = <KkLogEntry>[for (int i = 5; i >= 1; i--) _entry(i)];
    bool newestFirst = true;
    late StateSetter rebuild;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          rebuild = setState;
          return KkBox(
            width: 600,
            child: KkDataLog(
              // A log of its own for each order.
              key: ValueKey<bool>(newestFirst),
              entries: entries,
              newestFirst: newestFirst,
              onEntryTap: (KkLogEntry e) => taps.add(e.message),
            ),
          );
        },
      ),
    );
    // The row that shows the focus ring, by its message.
    List<String> ringed() => <String>[
      for (final Element ring in find.byType(KkFocusRing).evaluate())
        if ((ring.widget as KkFocusRing).visible)
          tester
              .widget<Text>(find.descendant(of: find.byWidget(ring.widget), matching: find.textContaining('EVENT')))
              .data!,
    ];

    // Newest first: the second line has the focus when a line goes in above it.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, <String>['EVENT 4']);
    expect(ringed(), <String>['EVENT 4']);
    final FocusNode? focused = FocusManager.instance.primaryFocus;
    rebuild(() => entries = <KkLogEntry>[_entry(6), ...entries]);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(focused));
    expect(ringed(), <String>['EVENT 4']);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, <String>['EVENT 4', 'EVENT 4']);
    // Tab goes on from that line.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ringed(), <String>['EVENT 3']);

    // Oldest first, with a limit: the third line has the focus when the first goes and a new one comes.
    taps.clear();
    rebuild(() {
      newestFirst = false;
      entries = <KkLogEntry>[for (int i = 1; i <= 5; i++) _entry(i)];
    });
    await tester.pump();
    for (int i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, <String>['EVENT 3']);
    rebuild(() => entries = <KkLogEntry>[...entries.skip(1), _entry(6)]);
    await tester.pump();
    await tester.pump();
    expect(ringed(), <String>['EVENT 3']);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, <String>['EVENT 3', 'EVENT 3']);
  });

  testWidgets('columns can be hidden, renamed and resized', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 600,
        child: KkDataLog(
          entries: <KkLogEntry>[_entry(1)],
          headers: const <String>['UTC', 'NODE'],
          timeWidth: 120,
          levelWidth: 0,
          border: false,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('UTC'), findsOneWidget);
    expect(find.text('NODE'), findsOneWidget);
    expect(find.text('INFO'), findsNothing);
    expect(tester.getTopLeft(find.text('NODE')).dx, 12 + 120 + 12);
    expect(tester.getSize(find.byType(KkDataLog)).height, 24 + 26);

    await pumpKk(tester, KkBox(width: 600, child: KkDataLog(entries: <KkLogEntry>[_entry(1)], showHeader: false)));
    expect(find.text('TIME'), findsNothing);
    expect(tester.getSize(find.byType(KkDataLog)).height, 28);
  });

  testWidgets('empty logs, long text and tiny boxes do not throw', (WidgetTester tester) async {
    await pumpKk(tester, const KkBox(width: 600, child: KkDataLog(entries: <KkLogEntry>[])));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(KkDataLog)).height, 26);
    await pumpKk(
      tester,
      KkBox(
        width: 40,
        height: 20,
        child: KkDataLog(
          entries: <KkLogEntry>[
            KkLogEntry(
              time: '2026-11-24T14:02:31.004Z' * 3,
              source: 'A-VERY-LONG-SOURCE-NAME',
              level: KkLevel.critical,
              levelText: 'CATASTROPHIC FAILURE',
              message: 'COOLANT PRESSURE LOW ' * 20,
            ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('takes a sensible width where none is given', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkScroll(
        axis: Axis.horizontal,
        child: KkDataLog(entries: <KkLogEntry>[_entry(1), _entry(2)]),
      ),
    );
    expect(tester.takeException(), isNull);
    // 96 + 60 + 92 columns, five 12px gaps and paddings, two borders, 280 for the message.
    expect(tester.getSize(find.byType(KkDataLog)).width, 590);
    await pumpKk(
      tester,
      KkRow(
        cross: KkCrossAlign.start,
        children: <Widget>[
          KkDataLog(entries: <KkLogEntry>[_entry(1)], timeWidth: 0, sourceWidth: 0, levelWidth: 0),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(KkDataLog)).width, 342);
  });

  test('entries with the same content are the same entry', () {
    expect(_entry(1), _entry(1));
    expect(_entry(1).hashCode, _entry(1).hashCode);
    expect(_entry(1), isNot(_entry(2)));
    expect(const KkLogEntry(id: 7, time: 't', message: 'm'), isNot(const KkLogEntry(id: 8, time: 't', message: 'm')));
  });
}
