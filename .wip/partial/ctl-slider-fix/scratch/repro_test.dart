import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../../controls/util.dart';
import '../../support/harness.dart';

Finder _track() => find.descendant(of: find.byType(KkSlider), matching: find.byType(CustomPaint)).first;

void main() {
  setUpAll(loadKkFonts);

  testWidgets('246a: a press takes the focus', (WidgetTester tester) async {
    final FocusNode node = FocusNode();
    addTearDown(node.dispose);
    double value = 20;
    await pumpKk(
      tester,
      KkBox(
        width: 208,
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) =>
              KkSlider(value: value, en: 'gain', focusNode: node, onChanged: (double v) => setState(() => value = v)),
        ),
      ),
    );
    await tester.tapAt(tester.getTopLeft(_track()) + const Offset(104, 11));
    await tester.pump();
    debugPrint('246a value=$value hasPrimaryFocus=${node.hasPrimaryFocus}');
    expect(value, 50);
    expect(node.hasPrimaryFocus, isTrue);
  });

  testWidgets('246b: arrows after a press go to the slider, not to the control focused before', (
    WidgetTester tester,
  ) async {
    String mode = 'a';
    double value = 20;
    await pumpKk(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) => KkColumn(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            KkSegmented<String>(
              segments: const <KkSegment<String>>[
                KkSegment<String>(value: 'a', label: 'auto'),
                KkSegment<String>(value: 'b', label: 'manual'),
                KkSegment<String>(value: 'c', label: 'hold'),
              ],
              value: mode,
              onChanged: (String v) => setState(() => mode = v),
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
    await tester.tapAt(tester.getTopLeft(_track()) + const Offset(104, 11));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    debugPrint('246b mode=$mode value=$value');
    expect('mode=$mode value=$value', 'mode=a value=51.0');
  });

  testWidgets('246c: a mouse press with the workaround lights the ring', (WidgetTester tester) async {
    useTraditionalHighlights();
    final FocusNode node = FocusNode();
    addTearDown(node.dispose);
    double value = 20;
    await pumpKk(
      tester,
      KkColumn(
        shrinkWrap: true,
        cross: KkCrossAlign.start,
        children: <Widget>[
          KkButton(label: 'arm', onPressed: () {}),
          KkBox(
            width: 208,
            child: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) => KkSlider(
                value: value,
                en: 'gain',
                focusNode: node,
                onChangeStart: (double _) => node.requestFocus(),
                onChanged: (double v) => setState(() => value = v),
              ),
            ),
          ),
        ],
      ),
    );
    final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 500));
    addTearDown(mouse.removePointer);
    await mouse.down(tester.getCenter(find.byType(KkButton)));
    await tester.pump();
    await mouse.up();
    await tester.pump();
    final bool buttonRing = ringOf(tester, find.byType(KkButton)).visible;
    await mouse.down(tester.getTopLeft(_track()) + const Offset(104, 11));
    await tester.pump();
    await mouse.up();
    await tester.pump();
    await tester.pump();
    final bool sliderRing = ringOf(tester, find.byType(KkSlider)).visible;
    debugPrint('246c rings=[button $buttonRing, slider $sliderRing] focus=${node.hasPrimaryFocus}');
    expect(sliderRing, isFalse);
  });

  testWidgets('247: one semantics node that is slider and focusable', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final FocusNode node = FocusNode();
    addTearDown(node.dispose);
    await pumpKk(
      tester,
      KkColumn(
        shrinkWrap: true,
        cross: KkCrossAlign.start,
        children: <Widget>[
          KkButton(label: 'arm', onPressed: () {}),
          KkBox(
            width: 208,
            child: KkSlider(value: 40, en: 'gain', unit: 'dB', focusNode: node, onChanged: (double v) {}),
          ),
        ],
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    final List<String> nodes = <String>[];
    void visit(SemanticsNode n) {
      final SemanticsData d = n.getSemanticsData();
      if (d.flagsCollection.isSlider || d.flagsCollection.isFocused != Tristate.none || d.flagsCollection.isButton) {
        nodes.add(
          '#${n.id} label="${d.label}" value="${d.value}" slider=${d.flagsCollection.isSlider} '
          'focused=${d.flagsCollection.isFocused} actions=${SemanticsAction.values.where(d.hasAction).map((SemanticsAction a) => a.name).toList()}',
        );
      }
      n.visitChildren((SemanticsNode c) {
        visit(c);
        return true;
      });
    }

    visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    debugPrint('247:\n${nodes.join('\n')}');
    handle.dispose();
  });

  testWidgets('248: a long head label', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 200,
        child: KkSlider(value: 62, cjk: '冷却流量', en: 'coolant flow setpoint', unit: '%', onChanged: (double v) {}),
      ),
    );
    final Rect slider = tester.getRect(find.byType(KkSlider));
    final Rect digits = tester.getRect(find.text('062'));
    final Rect unit = tester.getRect(find.text('%'));
    debugPrint('248 slider=$slider digits=$digits unit=$unit');
    for (final String t in <String>['冷却流量', 'COOLANT FLOW SETPOINT']) {
      debugPrint('248 "$t" = ${tester.getRect(find.text(t))}');
    }
    expect(unit.right, lessThanOrEqualTo(slider.right + 0.01));
  });

  testWidgets('248 short: positions for a short label', (WidgetTester tester) async {
    await pumpKk(
      tester,
      KkBox(
        width: 208,
        child: KkSlider(value: 62, cjk: '冷却流量', en: 'coolant flow', unit: '%', onChanged: (double v) {}),
      ),
    );
    for (final String t in <String>['冷却流量', 'COOLANT FLOW', '062', '%']) {
      debugPrint('248s "$t" = ${tester.getRect(find.text(t))}');
    }
    debugPrint('248s slider=${tester.getRect(find.byType(KkSlider))} track=${tester.getRect(_track())}');
  });

  testWidgets('249: disabled while a pointer is on it', (WidgetTester tester) async {
    double? moving;
    double committed = 20;
    bool enabled = true;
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
              en: 'gain',
              enabled: enabled,
              onChanged: (double v) => setState(() => moving = v),
              onChangeEnd: (double v) {
                committed = v;
                setState(() => moving = null);
              },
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
    debugPrint('249 before: moving=$moving committed=$committed');
    rebuild(() => enabled = false);
    await tester.pump();
    await gesture.up();
    await tester.pump();
    rebuild(() => enabled = true);
    await tester.pump();
    debugPrint('249 after: moving=$moving committed=$committed');
    expect(moving, isNull);
  });

  testWidgets('250: directional navigation', (WidgetTester tester) async {
    final FocusNode a = FocusNode(debugLabel: 'a');
    final FocusNode b = FocusNode(debugLabel: 'b');
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    final List<double> changes = <double>[];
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
              KkBox(
                width: 208,
                child: KkSlider(value: 40, en: 'one', focusNode: a, onChanged: changes.add),
              ),
              KkBox(
                width: 208,
                child: KkSlider(value: 40, en: 'two', focusNode: b, onChanged: changes.add),
              ),
            ],
          ),
        ),
      ),
    );
    a.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    debugPrint('250 first focused=${a.hasPrimaryFocus} second focused=${b.hasPrimaryFocus} changes=$changes');
    expect(b.hasPrimaryFocus, isTrue);
  });

  testWidgets('251: empty strings', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pumpKk(
      tester,
      KkColumn(
        shrinkWrap: true,
        cross: KkCrossAlign.start,
        gap: 16,
        children: <Widget>[
          KkBox(
            key: const ValueKey<String>('a'),
            width: 208,
            child: KkSlider(value: 40, cjk: '', en: 'alpha', onChanged: (double v) {}),
          ),
          KkBox(
            key: const ValueKey<String>('b'),
            width: 208,
            child: KkSlider(value: 40, en: 'beta', onChanged: (double v) {}),
          ),
          KkBox(
            key: const ValueKey<String>('c'),
            width: 208,
            child: KkSlider(value: 40, cjk: '', en: '', showValue: false, onChanged: (double v) {}),
          ),
          KkBox(
            key: const ValueKey<String>('d'),
            width: 208,
            child: KkSlider(value: 40, showValue: false, onChanged: (double v) {}),
          ),
          KkBox(
            key: const ValueKey<String>('e'),
            width: 208,
            child: KkSlider(value: 40, cjk: '出力', en: '', unit: '', onChanged: (double v) {}),
          ),
        ],
      ),
    );
    debugPrint(
      '251 en.left with cjk ""=${tester.getRect(find.text('ALPHA')).left} with null=${tester.getRect(find.text('BETA')).left} '
      'sizes: ${tester.getSize(find.byKey(const ValueKey<String>('a')))} / ${tester.getSize(find.byKey(const ValueKey<String>('b')))} '
      'track only: ${tester.getSize(find.byKey(const ValueKey<String>('c')))} / ${tester.getSize(find.byKey(const ValueKey<String>('d')))}',
    );
    final List<String> nodes = <String>[];
    void visit(SemanticsNode n) {
      final SemanticsData d = n.getSemanticsData();
      if (d.flagsCollection.isSlider) nodes.add('label="${d.label}" value="${d.value}"');
      n.visitChildren((SemanticsNode c) {
        visit(c);
        return true;
      });
    }

    visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    debugPrint('251 sliders: $nodes');
    handle.dispose();
  });

  testWidgets('252: increasedValue', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pumpKk(
      tester,
      KkBox(
        width: 208,
        child: KkSlider(value: 40, en: 'gain', unit: 'dB', onChanged: (double v) {}),
      ),
    );
    final SemanticsData d = tester.getSemantics(find.bySemanticsLabel('gain')).getSemanticsData();
    debugPrint('252 ${d.value} | ${d.increasedValue} | ${d.decreasedValue}');
    handle.dispose();
  });
}
