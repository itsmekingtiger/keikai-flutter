import 'dart:typed_data';
import 'dart:ui' as ui show Image;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import 'layout_util.dart';

const Color _red = Color(0xFFFF0000);
const Color _green = Color(0xFF00FF00);
const Color _blue = Color(0xFF0000FF);

/// The picture of a repaint boundary, read as one mark for every pixel: `R`
/// for red, `G` for green, `B` for blue and `.` for anything else.
class _Shot {
  _Shot(this._bytes, this.width, this.height);

  final ByteData _bytes;
  final int width;
  final int height;

  String _mark(int x, int y) => switch (_bytes.getUint32((y * width + x) * 4)) {
    0xFF0000FF => 'R',
    0x00FF00FF => 'G',
    0x0000FFFF => 'B',
    _ => '.',
  };

  String row(int y) => <String>[for (int x = 0; x < width; x++) _mark(x, y)].join();

  String column(int x) => <String>[for (int y = 0; y < height; y++) _mark(x, y)].join();

  /// The red, green, blue and alpha of one pixel, 0 to 255 each. A pixel that
  /// two colours share holds a blend of them, which no mark stands for.
  List<int> pixel(int x, int y) => <int>[for (int i = 0; i < 4; i++) _bytes.getUint8((y * width + x) * 4 + i)];

  /// The pixels of the middle row, left to right.
  List<List<int>> get middleRow => <List<int>>[for (int x = 0; x < width; x++) pixel(x, height ~/ 2)];

  /// The pixels of the middle column, top to bottom.
  List<List<int>> get middleColumn => <List<int>>[for (int y = 0; y < height; y++) pixel(width ~/ 2, y)];
}

/// What the repaint boundary [id] painted, at [pixelRatio] pixels for a
/// logical pixel.
Future<_Shot> _shoot(WidgetTester tester, String id, {double pixelRatio = 1}) async {
  final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(byId(id));
  late _Shot shot;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    shot = _Shot((await image.toByteData())!, image.width, image.height);
    image.dispose();
  });
  return shot;
}

/// A child that is larger than any box around it and overflows it on every
/// side.
Widget _spill(Widget child) => OverflowBox(minWidth: 300, maxWidth: 300, minHeight: 300, maxHeight: 300, child: child);

void main() {
  group('KkBox layout', () {
    testChecked('border and padding take space inside the box (border-box)', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(
          key: const ValueKey<String>('box'),
          width: 100,
          height: 36,
          edges: KkEdges.line(_red),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: box('c'),
        ),
      );
      expect(rectOf(tester, 'box').size, const Size(100, 36));
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(13, 1, 74, 34));
    });

    testChecked('unequal border widths inset each side by its own width', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(
          width: 100,
          height: 50,
          edges: const KkEdges(top: KkSide(_red, width: 4), left: KkSide(_red, width: 2)),
          child: box('c'),
        ),
      );
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(2, 4, 98, 46));
    });

    testChecked('without a child it is as large as its insets, or its fixed size', (WidgetTester tester) async {
      await pumpRaw(tester, const KkBox(key: ValueKey<String>('box')));
      expect(rectOf(tester, 'box').size, Size.zero);
      await pumpRaw(tester, const KkBox(key: ValueKey<String>('box'), padding: EdgeInsets.all(8)));
      expect(rectOf(tester, 'box').size, const Size(16, 16));
      await pumpRaw(tester, const KkBox(key: ValueKey<String>('box'), width: 40, height: 20));
      expect(rectOf(tester, 'box').size, const Size(40, 20));
      await pumpRaw(tester, const KkBox(key: ValueKey<String>('box'), alignment: Alignment.center));
      expect(rectOf(tester, 'box').size, const Size(800, 600));
    });

    testChecked('hugs its child when it has no alignment', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(key: const ValueKey<String>('box'), padding: const EdgeInsets.all(8), child: box('c', 40, 20)),
      );
      expect(rectOf(tester, 'box').size, const Size(56, 36));
      expect(rectOf(tester, 'c').topLeft, const Offset(8, 8));
    });

    testChecked('with an alignment it fills bounded space and places the child', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(key: const ValueKey<String>('box'), alignment: Alignment.center, child: box('c', 40, 20)),
      );
      expect(rectOf(tester, 'box').size, const Size(800, 600));
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(380, 290, 40, 20));
      await pumpRaw(
        tester,
        KkBox(
          key: const ValueKey<String>('box'),
          width: 100,
          height: 60,
          padding: const EdgeInsets.all(10),
          alignment: Alignment.bottomRight,
          child: box('c', 40, 20),
        ),
      );
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(50, 30, 40, 20));
    });

    testChecked('with an alignment and no bound it hugs the child', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        UnconstrainedBox(
          alignment: Alignment.topLeft,
          child: KkBox(
            key: const ValueKey<String>('box'),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(4),
            child: box('c', 40, 20),
          ),
        ),
      );
      expect(rectOf(tester, 'box').size, const Size(48, 28));
    });

    testChecked('shrinkWrap makes an aligned box hug its child', (WidgetTester tester) async {
      // A tag: fixed height, content width, child centred.
      await pumpRaw(
        tester,
        KkBox(
          key: const ValueKey<String>('box'),
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          shrinkWrap: true,
          child: box('c', 40, 10),
        ),
      );
      expect(rectOf(tester, 'box').size, const Size(56, 22));
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(8, 6, 40, 10));
      // A minimum width larger than the child: the alignment places it.
      await pumpRaw(
        tester,
        KkBox(
          key: const ValueKey<String>('box'),
          minWidth: 100,
          alignment: Alignment.centerRight,
          shrinkWrap: true,
          child: box('c', 40, 10),
        ),
      );
      expect(rectOf(tester, 'box').size, const Size(100, 10));
      expect(rectOf(tester, 'c').left, 60);
      // Without a child it is as small as its insets allow.
      await pumpRaw(
        tester,
        const KkBox(key: ValueKey<String>('box'), alignment: Alignment.center, shrinkWrap: true, padding: EdgeInsets.all(3)),
      );
      expect(rectOf(tester, 'box').size, const Size(6, 6));
      // Tight constraints still win.
      await pumpRaw(
        tester,
        SizedBox(
          width: 200,
          height: 50,
          child: KkBox(
            key: const ValueKey<String>('box'),
            alignment: Alignment.center,
            shrinkWrap: true,
            child: box('c', 40, 10),
          ),
        ),
      );
      expect(rectOf(tester, 'box').size, const Size(200, 50));
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(80, 20, 40, 10));
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.shrinkWrap, isTrue);
      expect(r.getDryLayout(r.constraints), r.size);
      // Without an alignment the flag changes nothing.
      await pumpRaw(tester, KkBox(key: const ValueKey<String>('box'), shrinkWrap: true, child: box('c', 40, 10)));
      expect(rectOf(tester, 'box').size, const Size(40, 10));
    });

    testChecked('aligned boxes in a wrap: filling ones take a run each, hugging ones share it', (
      WidgetTester tester,
    ) async {
      Widget chip(String id, {required bool shrinkWrap}) => KkBox(
        key: ValueKey<String>(id),
        height: 20,
        alignment: Alignment.center,
        shrinkWrap: shrinkWrap,
        child: const SizedBox(width: 30, height: 10),
      );
      await pumpRaw(
        tester,
        SizedBox(
          width: 100,
          child: KkWrap(gap: 4, children: <Widget>[chip('a', shrinkWrap: false), chip('b', shrinkWrap: false)]),
        ),
      );
      expect(rectOf(tester, 'a').width, 100);
      expect(rectOf(tester, 'b').top, 24);
      await pumpRaw(
        tester,
        SizedBox(
          width: 100,
          child: KkWrap(gap: 4, children: <Widget>[chip('a', shrinkWrap: true), chip('b', shrinkWrap: true)]),
        ),
      );
      expect(rectOf(tester, 'a').width, 30);
      expect(rectOf(tester, 'b').topLeft, const Offset(34, 0));
    });

    testChecked('min and max sizes', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(key: const ValueKey<String>('box'), minWidth: 100, minHeight: 50, child: box('c', 40, 20)),
      );
      expect(rectOf(tester, 'box').size, const Size(100, 50));
      await pumpRaw(
        tester,
        KkBox(key: const ValueKey<String>('box'), maxWidth: 30, maxHeight: 10, child: box('c', 40, 20)),
      );
      expect(rectOf(tester, 'box').size, const Size(30, 10));
      // The parent's constraints win over the box's own.
      await pumpRaw(
        tester,
        const SizedBox(width: 60, height: 60, child: KkBox(key: ValueKey<String>('box'), width: 200, height: 10)),
      );
      expect(rectOf(tester, 'box').size, const Size(60, 60));
    });

    testChecked('infinite width and height expand to the parent', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        const SizedBox(
          width: 300,
          height: 200,
          child: KkBox(
            alignment: Alignment.topLeft,
            child: KkBox(key: ValueKey<String>('box'), width: double.infinity, height: double.infinity),
          ),
        ),
      );
      expect(rectOf(tester, 'box').size, const Size(300, 200));
    });

    testChecked('padding larger than the box does not throw', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(
          key: const ValueKey<String>('box'),
          width: 10,
          height: 10,
          padding: const EdgeInsets.all(20),
          child: box('c', 40, 20),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(rectOf(tester, 'box').size, const Size(10, 10));
      expect(rectOf(tester, 'c').size, Size.zero);
    });

    testChecked('intrinsic sizes include the insets and respect the fixed and min sizes', (WidgetTester tester) async {
      Future<RenderKkBox> pump(KkBox box) async {
        await pumpRaw(tester, box);
        return tester.renderObject<RenderKkBox>(find.byType(KkBox));
      }

      RenderKkBox r = await pump(
        KkBox(padding: const EdgeInsets.all(8), edges: KkEdges.line(_red), child: box('c', 40, 20)),
      );
      expect(r.getMaxIntrinsicWidth(double.infinity), 58);
      expect(r.getMinIntrinsicWidth(double.infinity), 58);
      expect(r.getMaxIntrinsicHeight(double.infinity), 38);
      expect(r.getMinIntrinsicHeight(double.infinity), 38);
      r = await pump(KkBox(width: 100, height: 70, child: box('c', 40, 20)));
      expect(r.getMaxIntrinsicWidth(double.infinity), 100);
      expect(r.getMinIntrinsicHeight(double.infinity), 70);
      r = await pump(KkBox(minWidth: 80, minHeight: 60, child: box('c', 40, 20)));
      expect(r.getMaxIntrinsicWidth(double.infinity), 80);
      expect(r.getMaxIntrinsicHeight(double.infinity), 60);
      r = await pump(KkBox(maxWidth: 30, maxHeight: 15, child: box('c', 40, 20)));
      expect(r.getMaxIntrinsicWidth(double.infinity), 30);
      expect(r.getMaxIntrinsicHeight(double.infinity), 15);
      r = await pump(const KkBox(padding: EdgeInsets.all(3)));
      expect(r.getMaxIntrinsicWidth(double.infinity), 6);
    });

    testChecked('an infinite size is not an intrinsic size: the child is asked instead', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        SizedBox(
          width: 300,
          height: 200,
          child: KkBox(
            key: const ValueKey<String>('box'),
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.all(5),
            child: box('c', 40, 20),
          ),
        ),
      );
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.size, const Size(300, 200));
      expect(r.getMinIntrinsicWidth(double.infinity), 50);
      expect(r.getMaxIntrinsicWidth(double.infinity), 50);
      expect(r.getMinIntrinsicHeight(double.infinity), 30);
      expect(r.getMaxIntrinsicHeight(double.infinity), 30);
      // Only one of the two infinite: the other is still the fixed answer.
      await pumpRaw(
        tester,
        SizedBox(
          width: 300,
          height: 200,
          child: KkBox(key: const ValueKey<String>('box'), width: double.infinity, height: 64, child: box('c', 40, 20)),
        ),
      );
      final RenderKkBox wide = tester.renderObject<RenderKkBox>(byId('box'));
      expect(wide.getMaxIntrinsicWidth(double.infinity), 40);
      expect(wide.getMaxIntrinsicHeight(double.infinity), 64);
      // An expanding box inside an intrinsic-sized parent takes the parent's
      // intrinsic size instead of blowing it up.
      await pumpRaw(
        tester,
        UnconstrainedBox(
          alignment: Alignment.topLeft,
          child: IntrinsicWidth(
            child: KkColumn(
              key: const ValueKey<String>('col'),
              shrinkWrap: true,
              children: <Widget>[
                box('wide', 120, 10),
                KkSized(width: double.infinity, height: 10, child: box('fill')),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(rectOf(tester, 'col').width, 120);
      expect(rectOf(tester, 'fill').width, 120);
    });

    testChecked('the child is measured at the width the box would give it', (WidgetTester tester) async {
      // Twenty 10px glyphs: one line at 200 and wider, two lines at 100.
      final Widget text = Text('A' * 20, style: testStyle(10));
      await pumpRaw(tester, KkBox(key: const ValueKey<String>('box'), width: 100, child: text));
      RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.size.height, 20);
      // Asked for its height with 800px on offer, it still wraps at its own 100.
      expect(r.getMinIntrinsicHeight(800), 20);
      expect(r.getMaxIntrinsicHeight(double.infinity), 20);
      // On offer is less than its own width: that is what it would get.
      expect(r.getMaxIntrinsicHeight(50), 40);
      await pumpRaw(
        tester,
        KkBox(key: const ValueKey<String>('box'), maxWidth: 110, padding: const EdgeInsets.all(5), child: text),
      );
      r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.getMaxIntrinsicHeight(double.infinity), 30);
      expect(r.getMaxIntrinsicHeight(800), 30);
      // The other way round: a fixed height decides the width of a child that
      // keeps a ratio.
      await pumpRaw(
        tester,
        const UnconstrainedBox(
          alignment: Alignment.topLeft,
          child: KkBox(key: ValueKey<String>('box'), height: 50, child: KkAspect(ratio: 2)),
        ),
      );
      r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.getMaxIntrinsicWidth(double.infinity), 100);
    });

    testChecked('dry layout equals real layout', (WidgetTester tester) async {
      for (final Alignment? alignment in <Alignment?>[null, Alignment.center]) {
        for (final BoxConstraints c in <BoxConstraints>[
          const BoxConstraints(),
          const BoxConstraints(maxWidth: 300, maxHeight: 200),
          BoxConstraints.tight(const Size(120, 80)),
          const BoxConstraints(minWidth: 90, maxWidth: 400),
        ]) {
          await pumpRaw(
            tester,
            UnconstrainedBox(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: c,
                child: KkBox(
                  key: const ValueKey<String>('box'),
                  padding: const EdgeInsets.all(8),
                  edges: KkEdges.line(_red, width: 2),
                  alignment: alignment,
                  child: box('c', 40, 20),
                ),
              ),
            ),
          );
          final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
          expect(r.getDryLayout(r.constraints), r.size, reason: '$alignment under $c');
        }
      }
    });

    testChecked('the child baseline is offset by the top inset', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkRow(
          cross: KkCrossAlign.baseline,
          shrinkWrap: true,
          children: <Widget>[
            KkBox(
              key: const ValueKey<String>('box'),
              padding: const EdgeInsets.only(top: 10, bottom: 3),
              edges: const KkEdges(top: KkSide(_red, width: 2)),
              child: Text('A', key: const ValueKey<String>('in'), style: testStyle(20)),
            ),
            Text('B', key: const ValueKey<String>('out'), style: testStyle(20)),
          ],
        ),
      );
      // Same font size, so the inner text top must equal the outer text top.
      expect(rectOf(tester, 'in').top, rectOf(tester, 'out').top);
      expect(rectOf(tester, 'in').top, 12);
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      final double textBase = baselineOf(tester.renderObject<RenderBox>(byId('in')))!;
      expect(baselineOf(r), closeTo(12 + textBase, 1e-6));
    });

    testChecked('a decoration that keeps the border widths repaints without a new layout', (
      WidgetTester tester,
    ) async {
      Widget build(Color fill, double border) => KkBox(
        key: const ValueKey<String>('box'),
        width: 50,
        height: 50,
        decoration: KkDecoration(fill: fill, edges: KkEdges.line(_red, width: border)),
        child: box('c'),
      );
      await pumpRaw(tester, build(_red, 1));
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      await pumpRaw(tester, build(_blue, 1));
      expect(rectOf(tester, 'c').size, const Size(48, 48));
      expect(r.decoration!.fill, _blue);
      await pumpRaw(tester, build(_blue, 5));
      expect(rectOf(tester, 'c').size, const Size(40, 40));
    });

    test('fill or edges together with a decoration is an error', () {
      expect(() => KkBox(fill: _red, decoration: const KkDecoration()), throwsAssertionError);
      expect(() => KkBox(edges: KkEdges.none, decoration: const KkDecoration()), throwsAssertionError);
    });
  });

  group('KkBox hit testing', () {
    Future<List<String>> tapOver(WidgetTester tester, Widget over) async {
      final List<String> log = <String>[];
      await pumpRaw(
        tester,
        SizedBox(
          width: 100,
          height: 100,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => log.add('behind')),
              ),
              Positioned.fill(child: over),
            ],
          ),
        ),
      );
      await tester.tapAt(const Offset(50, 50));
      return log;
    }

    testChecked('a filled box blocks what is behind it', (WidgetTester tester) async {
      expect(await tapOver(tester, const KkBox(fill: _red)), isEmpty);
    });

    testChecked('an empty box lets taps through', (WidgetTester tester) async {
      expect(await tapOver(tester, const KkBox()), <String>['behind']);
      expect(await tapOver(tester, KkBox(edges: KkEdges.line(_red))), <String>['behind']);
      expect(await tapOver(tester, const KkBox(fill: Color(0x00FF0000))), <String>['behind']);
    });

    testChecked('opaque overrides the default', (WidgetTester tester) async {
      expect(await tapOver(tester, const KkBox(opaque: true)), isEmpty);
      expect(await tapOver(tester, const KkBox(fill: _red, opaque: false)), <String>['behind']);
    });

    testChecked('the child is hit at its padded position', (WidgetTester tester) async {
      int taps = 0;
      await pumpRaw(
        tester,
        KkBox(
          padding: const EdgeInsets.all(30),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox(width: 40, height: 40),
          ),
        ),
      );
      await tester.tapAt(const Offset(10, 10));
      expect(taps, 0);
      await tester.tapAt(const Offset(50, 50));
      expect(taps, 1);
    });
  });

  group('KkBox paint', () {
    testChecked('clips an oversized child and still composites repaint boundaries', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        const KkBox(
          key: ValueKey<String>('box'),
          width: 50,
          height: 50,
          clip: true,
          fill: _red,
          child: OverflowBox(
            maxWidth: 100,
            maxHeight: 100,
            alignment: Alignment.topLeft,
            child: RepaintBoundary(child: ColoredBox(color: _blue, child: SizedBox(width: 100, height: 100))),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.describeApproximatePaintClip(r.child!), const Rect.fromLTWH(0, 0, 50, 50));
      expect(r.clip, isTrue);
    });

    testChecked('the clip is the padding box: a child that overflows leaves the border alone', (
      WidgetTester tester,
    ) async {
      // Every side has its own width. The child covers the whole box and more,
      // once in the picture of the box and once in a layer of its own.
      for (final bool layer in <bool>[false, true]) {
        const Widget ink = ColoredBox(color: _green);
        await pumpRaw(
          tester,
          RepaintBoundary(
            key: const ValueKey<String>('shot'),
            child: KkBox(
              key: const ValueKey<String>('box'),
              width: 100,
              height: 50,
              clip: true,
              decoration: const KkDecoration(
                fill: _blue,
                edges: KkEdges(
                  top: KkSide(_red, width: 4),
                  right: KkSide(_red, width: 3),
                  bottom: KkSide(_red, width: 2),
                  left: KkSide(_red, width: 1),
                ),
              ),
              child: _spill(layer ? const RepaintBoundary(child: ink) : ink),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final _Shot shot = await _shoot(tester, 'shot');
        expect(shot.column(50), 'R' * 4 + 'G' * 44 + 'R' * 2, reason: 'layer: $layer');
        expect(shot.row(25), 'R' * 1 + 'G' * 96 + 'R' * 3, reason: 'layer: $layer');
        // The corners belong to the border as well.
        expect(shot.row(0), 'R' * 100, reason: 'layer: $layer');
        expect(shot.row(49), 'R' * 100, reason: 'layer: $layer');
        final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
        expect(r.describeApproximatePaintClip(r.child!), const Rect.fromLTRB(1, 4, 97, 48));
      }
    });

    testChecked('padding is inside the clip, and a box without a clip is not cut at all', (WidgetTester tester) async {
      Widget build({required bool clip}) => Padding(
        padding: const EdgeInsets.all(10),
        child: RepaintBoundary(
          key: const ValueKey<String>('shot'),
          child: KkBox(
            key: const ValueKey<String>('box'),
            width: 40,
            height: 20,
            clip: clip,
            padding: const EdgeInsets.all(5),
            decoration: KkDecoration(fill: _blue, edges: KkEdges.line(_red, width: 2)),
            child: _spill(const ColoredBox(color: _green)),
          ),
        ),
      );
      await pumpRaw(tester, build(clip: true));
      _Shot shot = await _shoot(tester, 'shot');
      expect(shot.row(10), 'R' * 2 + 'G' * 36 + 'R' * 2);
      expect(shot.column(20), 'R' * 2 + 'G' * 16 + 'R' * 2);
      await pumpRaw(tester, build(clip: false));
      shot = await _shoot(tester, 'shot');
      expect(shot.row(10), 'G' * 40);
      expect(shot.column(20), 'G' * 20);
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.describeApproximatePaintClip(r.child!), isNull);
    });

    testChecked('between two pixels the clip is alike on opposite sides and takes no pixel from a child that fits', (
      WidgetTester tester,
    ) async {
      // A box of 40 by 20 with a border of 1, moved [at] into the picture. Its
      // sides fall between two pixels on a half and on a quarter pixel, and on
      // a whole one where a logical pixel is one and a half pixels.
      Future<_Shot> shot(double at, double pixelRatio, {required bool clip, required Widget child}) async {
        await pumpRaw(
          tester,
          RepaintBoundary(
            key: const ValueKey<String>('shot'),
            child: Padding(
              padding: EdgeInsets.all(at),
              child: KkBox(
                width: 40,
                height: 20,
                clip: clip,
                decoration: KkDecoration(fill: _blue, edges: KkEdges.line(_red)),
                child: child,
              ),
            ),
          ),
        );
        return _shoot(tester, 'shot', pixelRatio: pixelRatio);
      }

      // The child paints into the picture of the box, or into a layer of its
      // own that the clip is then a layer around.
      for (final (double at, double pixelRatio, bool mirrored, bool layer) in <(double, double, bool, bool)>[
        (10.5, 1, true, false),
        (10.5, 1, true, true),
        (10, 1.5, true, false),
        (10, 1.5, true, true),
        (10.25, 1, false, false),
      ]) {
        const Widget green = ColoredBox(color: _green);
        final Widget ink = layer ? const RepaintBoundary(child: green) : green;
        // The child that fills the padding box and nothing else, not clipped:
        // this is what the room inside the border looks like when it is full.
        final _Shot full = await shot(at, pixelRatio, clip: false, child: ink);
        final _Shot spilled = await shot(at, pixelRatio, clip: true, child: _spill(ink));
        final _Shot fitted = await shot(at, pixelRatio, clip: true, child: ink);

        void check(String line, List<List<int>> want, List<List<int>> cut, List<List<int>> kept) {
          final String where = 'at $at, pixel ratio $pixelRatio, layer: $layer, middle $line';
          for (int i = 0; i < want.length; i++) {
            // A child that overflows is cut to exactly that room, so every
            // pixel it shares with the border keeps its share of the border.
            for (int channel = 0; channel < 4; channel++) {
              expect(cut[i][channel], closeTo(want[i][channel], 2), reason: '$where: pixel $i is ${cut[i]}');
            }
            // A child that overflows nowhere is cut out of no pixel it is in.
            if (want[i][1] > 0) expect(kept[i][1], greaterThan(0), reason: '$where: pixel $i is ${kept[i]}');
          }
          // Opposite sides are the same picture.
          if (mirrored) expect(kept, kept.reversed.toList(), reason: where);
        }

        check('row', full.middleRow, spilled.middleRow, fitted.middleRow);
        check('column', full.middleColumn, spilled.middleColumn, fitted.middleColumn);
      }
    });

    testChecked('without a border the clip stays hard: boxes side by side cut what overflows at one pixel edge', (
      WidgetTester tester,
    ) async {
      // Two boxes of 20 that meet halfway between two pixels, and on a quarter
      // of one. The child of each overflows it on every side.
      for (final double at in <double>[10.5, 10.25]) {
        await pumpRaw(
          tester,
          RepaintBoundary(
            key: const ValueKey<String>('shot'),
            child: Padding(
              padding: EdgeInsets.all(at),
              child: KkRow(
                shrinkWrap: true,
                children: <Widget>[
                  KkBox(width: 20, height: 20, clip: true, child: _spill(const ColoredBox(color: _green))),
                  KkBox(width: 20, height: 20, clip: true, child: _spill(const ColoredBox(color: _red))),
                ],
              ),
            ),
          ),
        );
        final _Shot shot = await _shoot(tester, 'shot');
        // Every pixel is all of one box or of neither: the two share none, and
        // the ground shows through nowhere between them.
        expect(shot.row(shot.height ~/ 2), matches(RegExp(r'^\.+G{20}R{20}\.+$')), reason: 'at $at');
      }
    });

    testChecked('a clipped box that is all border shows nothing of its child', (WidgetTester tester) async {
      // 6 wide with a border of 4 on either side: the left side takes 4 and
      // the right side the 2 that are left.
      await pumpRaw(
        tester,
        RepaintBoundary(
          key: const ValueKey<String>('shot'),
          child: KkBox(
            key: const ValueKey<String>('box'),
            width: 6,
            height: 30,
            clip: true,
            decoration: KkDecoration(fill: _blue, edges: KkEdges.line(_red, width: 4)),
            child: _spill(const ColoredBox(color: _green)),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final _Shot shot = await _shoot(tester, 'shot');
      for (int y = 0; y < 30; y++) {
        expect(shot.row(y), 'R' * 6, reason: 'row $y');
      }
      final RenderKkBox r = tester.renderObject<RenderKkBox>(byId('box'));
      expect(r.describeApproximatePaintClip(r.child!), const Rect.fromLTRB(4, 4, 4, 26));
    });

    testChecked('a child is not hit where the clip hides it', (WidgetTester tester) async {
      // The child is moved 10 up, over the top border and out of the box, and
      // is still as large as the room inside the border.
      int taps = 0;
      Widget build({required bool clip}) => Padding(
        padding: const EdgeInsets.all(20),
        child: KkBox(
          width: 100,
          height: 50,
          clip: clip,
          edges: KkEdges.line(_red, width: 4),
          child: Transform.translate(
            offset: const Offset(0, -10),
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
          ),
        ),
      );
      await pumpRaw(tester, build(clip: true));
      // On the top border, where the clip hides the child.
      await tester.tapAt(const Offset(70, 22));
      expect(taps, 0);
      // Inside the border.
      await tester.tapAt(const Offset(70, 25));
      expect(taps, 1);
      // Without a clip the child shows over the border and is hit there.
      await pumpRaw(tester, build(clip: false));
      await tester.tapAt(const Offset(70, 22));
      expect(taps, 2);
      // Outside the box it is not hit either way.
      await tester.tapAt(const Offset(70, 15));
      expect(taps, 2);
    });

    testChecked('paints a full decoration in both orders without error', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkBox(
          width: 120,
          height: 64,
          decoration: KkDecoration(
            fill: _red,
            pattern: const KkPattern.grid(color: _blue),
            edges: KkEdges.line(_blue, dashed: true),
            brackets: const KkBracketSpec(color: _blue),
            glow: const KkGlow(color: _blue),
            overlay: const KkPattern.scanlines(color: _blue),
          ),
          child: box('c'),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('KkSurface', () {
    testChecked('is exactly as large as its child', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        KkSurface(key: const ValueKey<String>('s'), shape: const KkShape.plate(10), fill: _red, child: box('c', 80, 36)),
      );
      expect(rectOf(tester, 's').size, const Size(80, 36));
    });

    Future<List<String>> tapAt(WidgetTester tester, KkShape shape, Offset point) async {
      final List<String> log = <String>[];
      await pumpRaw(
        tester,
        SizedBox(
          width: 100,
          height: 100,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => log.add('behind')),
              ),
              Positioned.fill(
                child: KkSurface(
                  shape: shape,
                  fill: _red,
                  child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => log.add('surface')),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.tapAt(point);
      return log;
    }

    testChecked('a hexagon takes taps in its body and not in its cut corners', (WidgetTester tester) async {
      expect(await tapAt(tester, const KkShape.hex(), const Offset(50, 50)), <String>['surface']);
      expect(await tapAt(tester, const KkShape.hex(), const Offset(3, 3)), <String>['behind']);
      expect(await tapAt(tester, const KkShape.hex(), const Offset(97, 97)), <String>['behind']);
    });

    testChecked('a chamfered plate does not take taps in the cut', (WidgetTester tester) async {
      const KkShape plate = KkShape.plate(30);
      expect(await tapAt(tester, plate, const Offset(4, 4)), <String>['behind']);
      expect(await tapAt(tester, plate, const Offset(96, 96)), <String>['behind']);
      expect(await tapAt(tester, plate, const Offset(96, 4)), <String>['surface']);
      expect(await tapAt(tester, plate, const Offset(50, 50)), <String>['surface']);
    });

    testChecked('a slant and an arrow follow their outline', (WidgetTester tester) async {
      expect(await tapAt(tester, const KkShape.slant(40), const Offset(95, 95)), <String>['behind']);
      expect(await tapAt(tester, const KkShape.slant(40), const Offset(95, 5)), <String>['surface']);
      expect(await tapAt(tester, const KkShape.arrow(head: 30), const Offset(5, 50)), <String>['behind']);
      expect(await tapAt(tester, const KkShape.arrow(head: 30), const Offset(95, 50)), <String>['surface']);
      expect(await tapAt(tester, const KkShape.arrow(head: 30), const Offset(97, 4)), <String>['behind']);
      expect(await tapAt(tester, const KkShape.arrow(head: 30, notch: false), const Offset(5, 50)), <String>['surface']);
    });

    testChecked('a surface with no fill and no edge still passes taps to its child', (WidgetTester tester) async {
      int taps = 0;
      await pumpRaw(
        tester,
        KkSurface(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox(width: 40, height: 40),
          ),
        ),
      );
      await tester.tapAt(const Offset(20, 20));
      expect(taps, 1);
    });

    testChecked('paints every shape, clipped or not, with a glow', (WidgetTester tester) async {
      for (final KkShape shape in const <KkShape>[
        KkShape.rect(),
        KkShape.chamfer(tl: 6, tr: 4, br: 10, bl: 2),
        KkShape.plate(10),
        KkShape.slant(14),
        KkShape.hex(),
        KkShape.arrow(),
        KkShape.arrow(notch: false),
      ]) {
        for (final bool clip in <bool>[false, true]) {
          await pumpRaw(
            tester,
            KkSurface(
              key: const ValueKey<String>('s'),
              shape: shape,
              fill: _red,
              edge: _blue,
              edgeWidth: 2,
              glow: const KkGlow(color: _blue),
              clip: clip,
              child: const RepaintBoundary(child: SizedBox(width: 60, height: 40)),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
      final RenderKkSurface r = tester.renderObject<RenderKkSurface>(byId('s'));
      expect(r.edgeWidth, 2);
      expect(r.clip, isTrue);
    });
  });
}
