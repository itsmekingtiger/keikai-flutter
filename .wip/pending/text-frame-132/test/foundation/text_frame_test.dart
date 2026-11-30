import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui show Image;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../layout/layout_util.dart' show testChecked;
import '../support/harness.dart';

const Key _shot = ValueKey<String>('shot');

/// The box around the pixels that the repaint boundary [_shot] lit inside [cell] (all of it when null), in the
/// boundary's own coordinates.
///
/// A pixel counts from half coverage up, so the soft edge of a glyph does not decide where the box ends.
Future<Rect> _ink(WidgetTester tester, [Rect? cell]) async {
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
  final Rect area = (cell ?? Rect.largest).intersect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  int left = width;
  int top = height;
  int right = -1;
  int bottom = -1;
  for (int y = area.top.floor(); y < area.bottom.ceil(); y++) {
    for (int x = area.left.floor(); x < area.right.ceil(); x++) {
      // Bytes are red, green, blue, alpha.
      if (bytes.getUint8((y * width + x) * 4 + 3) < 128) continue;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
    }
  }
  if (right < 0) fail('nothing is painted in $area');
  return Rect.fromLTRB(left.toDouble(), top.toDouble(), right + 1.0, bottom + 1.0);
}

/// How much the repaint boundary [_shot] painted inside [area]: the sum of the coverage of its pixels.
Future<int> _inkWeight(WidgetTester tester, Rect area) async {
  final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
  late ByteData bytes;
  late int width;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    width = image.width;
    bytes = (await image.toByteData())!;
    image.dispose();
  });
  int sum = 0;
  for (int y = area.top.floor(); y < area.bottom.ceil(); y++) {
    for (int x = area.left.floor(); x < area.right.ceil(); x++) {
      sum += bytes.getUint8((y * width + x) * 4 + 3);
    }
  }
  return sum;
}

/// A [RenderKkTate] with a style of the test's own.
class _RawTate extends LeafRenderObjectWidget {
  const _RawTate(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  RenderKkTate createRenderObject(BuildContext context) => RenderKkTate(text: text, style: style);

  @override
  void updateRenderObject(BuildContext context, RenderKkTate renderObject) {
    renderObject
      ..text = text
      ..style = style;
  }
}

void main() {
  setUpAll(loadKkFonts);

  group('KkTate sets the vertical forms of its face', () {
    // Large cells, so that the place of a glyph in its em square is a matter of many pixels.
    const double em = 80;

    // A glyph sits a little low on its line: the engine centres the ascent and descent of the face on it, and
    // those are not the em square. The boundary is taller than the text so that nothing is cut off.
    const EdgeInsets room = EdgeInsets.only(bottom: em / 4);

    /// The ink of a column that says [text], cell by cell, each in the coordinates of its own cell. The last
    /// cell is measured to the end of the picture.
    Future<List<Rect>> column(WidgetTester tester, String text) async {
      final int count = text.characters.length;
      await pumpKk(
        tester,
        RepaintBoundary(
          key: _shot,
          child: Padding(
            padding: room,
            child: KkTate(text, size: em),
          ),
        ),
      );
      expect(tester.getSize(find.byType(KkTate)), Size(em, em * count));
      return <Rect>[
        for (int i = 0; i < count; i++)
          (await _ink(
            tester,
            Rect.fromLTWH(0, i * em, em, i == count - 1 ? double.infinity : em),
          )).shift(Offset(0, -i * em)),
      ];
    }

    /// The ink of [text] as horizontal text sets it, in the same face at the same size.
    Future<Rect> horizontal(WidgetTester tester, String text) async {
      await pumpKk(
        tester,
        RepaintBoundary(
          key: _shot,
          child: Padding(
            padding: room,
            child: KkText.cjk(text, size: em),
          ),
        ),
      );
      return _ink(tester);
    }

    testWidgets('the long vowel mark stands on end, in the middle of the column', (WidgetTester tester) async {
      // In a line it is a dash, most of an em wide.
      final Rect dash = await horizontal(tester, 'ー');
      expect(dash.width, greaterThan(em * 0.75));
      expect(dash.height, lessThan(em * 0.25));
      // In a column it is a stroke as long as the dash, and the characters around it are untouched.
      final List<Rect> cells = await column(tester, 'データ');
      final Rect stroke = cells[1];
      expect(stroke.height, closeTo(dash.width, 2));
      expect(stroke.width, lessThan(em * 0.25));
      expect(stroke.center.dx, closeTo(em / 2, 1.5));
      expect(cells[0], await horizontal(tester, 'デ'));
      expect(cells[2], await horizontal(tester, 'タ'));
    });

    testWidgets('comma and full stop sit in the upper right corner of their cell', (WidgetTester tester) async {
      for (final String mark in <String>['、', '。']) {
        final Rect line = await horizontal(tester, mark);
        expect(line.right, lessThan(em / 2), reason: '$mark in a line is at the lower left');
        expect(line.top, greaterThan(em / 2), reason: '$mark in a line is at the lower left');
        final Rect cell = (await column(tester, mark)).single;
        expect(cell.left, greaterThan(em / 2), reason: mark);
        expect(cell.bottom, lessThan(em / 2), reason: mark);
        // The same mark, moved.
        expect(cell.width, closeTo(line.width, 1.5), reason: mark);
        expect(cell.height, closeTo(line.height, 1.5), reason: mark);
      }
    });

    testWidgets('small kana move up and to the right', (WidgetTester tester) async {
      for (final String kana in <String>['っ', 'ャ', 'ォ']) {
        final Rect line = await horizontal(tester, kana);
        final Rect cell = (await column(tester, kana)).single;
        expect(cell.left - line.left, greaterThan(em * 0.05), reason: kana);
        expect(line.top - cell.top, greaterThan(em * 0.05), reason: kana);
        expect(cell.width, closeTo(line.width, 1.5), reason: kana);
        expect(cell.height, closeTo(line.height, 1.5), reason: kana);
      }
    });

    testWidgets('brackets turn to face along the column', (WidgetTester tester) async {
      for (final (String open, String close) in <(String, String)>[('「', '」'), ('（', '）'), ('【', '】')]) {
        final Rect line = await horizontal(tester, open);
        expect(line.height, greaterThan(line.width * 1.5), reason: '$open in a line is upright');
        // The opening bracket lies across the bottom of its cell and the closing one across the top of its
        // own, so the pair holds the characters between them.
        final List<Rect> cells = await column(tester, '$open$close');
        expect(cells[0].width, closeTo(line.height, 2), reason: '$open is as long as it was tall');
        expect(cells[0].height, closeTo(line.width, 2), reason: open);
        expect(cells[0].top, greaterThan(em / 2), reason: open);
        expect(cells[1].width, closeTo(cells[0].width, 1.5), reason: close);
        expect(cells[1].height, closeTo(cells[0].height, 1.5), reason: close);
        expect(cells[1].bottom, lessThan(em / 2), reason: close);
      }
    });

    testWidgets('dashes, the ellipsis and the wave dash run down the column', (WidgetTester tester) async {
      for (final String mark in <String>['—', '…', '〜', '＝']) {
        final Rect line = await horizontal(tester, mark);
        expect(line.width, greaterThan(line.height * 2), reason: '$mark in a line runs along it');
        final Rect cell = (await column(tester, mark)).single;
        expect(cell.height, closeTo(line.width, 2), reason: mark);
        expect(cell.width, closeTo(line.height, 2), reason: mark);
        expect(cell.center.dx, closeTo(em / 2, 1.5), reason: mark);
      }
    });

    testWidgets('the fallback face gives its vertical forms too', (WidgetTester tester) async {
      // Zen Old Mincho has no fullwidth tilde, so it is set in Noto Serif KR, like Hangul.
      final Rect line = await horizontal(tester, '～');
      expect(line.width, greaterThan(line.height * 2));
      final Rect cell = (await column(tester, '～')).single;
      expect(cell.height, closeTo(line.width, 2));
      expect(cell.width, closeTo(line.height, 2));
      expect(cell.center.dx, closeTo(em / 2, 1.5));
    });

    testWidgets('characters without a vertical form are the glyphs of horizontal text', (WidgetTester tester) async {
      for (final String ch in <String>['警', 'あ', 'ア', '：', '！', '・']) {
        final Rect line = await horizontal(tester, ch);
        expect((await column(tester, ch)).single, line, reason: ch);
      }
      // Hangul, Latin letters and figures are narrower than the column: they stay upright, in the middle of it.
      for (final String ch in <String>['한', 'A', '7', '-']) {
        final Rect line = await horizontal(tester, ch);
        final double advance = tester.getSize(find.byType(KkText)).width;
        expect(advance, lessThan(em), reason: ch);
        final Rect cell = (await column(tester, ch)).single;
        expect(cell.size, line.size, reason: ch);
        expect(cell.top, line.top, reason: ch);
        expect(cell.left, closeTo(line.left + (em - advance) / 2, 1), reason: ch);
      }
    });

    testWidgets('a style that turns the feature off keeps the horizontal forms', (WidgetTester tester) async {
      final TextStyle display = const KkTypography().display(em, color: const Color(0xFFFFFFFF));
      Future<Rect> raw(TextStyle style) async {
        await pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: Padding(padding: room, child: _RawTate('ー', style)),
          ),
        );
        return _ink(tester);
      }

      final Rect stroke = await raw(display);
      expect(stroke.height, greaterThan(stroke.width * 4));
      final Rect dash = await raw(display.copyWith(fontFeatures: const <FontFeature>[FontFeature.disable('vert')]));
      expect(dash, await horizontal(tester, 'ー'));
    });

    testWidgets('a panel spine with a long vowel in it', (WidgetTester tester) async {
      // The spine of a panel: 14px in a 24px column, tracked by .12em.
      const double advance = 14 * 1.12;
      await pumpKk(
        tester,
        const RepaintBoundary(key: _shot, child: KkTate('センサー', size: 14, columnWidth: 24, spacing: 0.12)),
      );
      expect(tester.getSize(find.byType(KkTate)), const Size(24, 4 * advance));
      final Rect stroke = await _ink(tester, const Rect.fromLTWH(0, 3 * advance, 24, 14));
      expect(stroke.height, greaterThan(stroke.width * 3));
      expect(stroke.height, greaterThan(10));
      expect(stroke.center.dx, closeTo(12, 1));
    });
  });

  group('KkTate follows its fonts', () {
    testWidgets('a face that arrives after the first layout is drawn in the next frame', (WidgetTester tester) async {
      // A family of the app's own that is not loaded yet. Until it is, the engine sets the text in its stand-in
      // face, where every character is a full em square.
      const String family = 'Kk Late Face';
      const KeikaiThemeData theme = KeikaiThemeData(
        type: KkTypography(displayFamily: family, displayFallback: <String>[], package: null),
      );
      await pumpKk(
        tester,
        const KkRow(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          children: <Widget>[
            RepaintBoundary(key: _shot, child: KkTate('MM', size: 40)),
            KkText.cjk('MM', size: 40),
          ],
        ),
        theme: theme,
      );
      expect(tester.getSize(find.byType(KkTate)), const Size(40, 80));
      expect(tester.getSize(find.byType(KkText)).width, 80);
      expect((await _ink(tester, const Rect.fromLTWH(0, 0, 40, 40))).width, 40);

      await tester.runAsync(() async {
        final String root = Directory('fonts').existsSync() ? 'fonts' : '../fonts';
        final Uint8List bytes = File('$root/SofiaSansExtraCondensed-Bold.ttf').readAsBytesSync();
        final FontLoader loader = FontLoader(family)..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
        await loader.load();
      });
      await tester.pump();

      // Horizontal text is set again in the condensed face, and so is the column: an M is about half an em
      // wide and stands in the middle of its cell.
      final double advance = tester.getSize(find.byType(KkText)).width / 2;
      expect(advance, inInclusiveRange(18, 24));
      expect(tester.getSize(find.byType(KkTate)), const Size(40, 80));
      for (final double top in <double>[0, 40]) {
        final Rect m = await _ink(tester, Rect.fromLTWH(0, top, 40, 40));
        expect(m.width, lessThan(advance), reason: 'the M at $top');
        expect(m.width, greaterThan(advance - 6), reason: 'the M at $top');
        expect(m.center.dx, closeTo(20, 1), reason: 'the M at $top');
      }
    });
  });

  group('KkTate takes pointer events', () {
    testWidgets('a detector around vertical text gets the tap, as one around horizontal text does', (
      WidgetTester tester,
    ) async {
      int vertical = 0;
      int horizontal = 0;
      await pumpKk(
        tester,
        KkRow(
          shrinkWrap: true,
          cross: KkCrossAlign.start,
          gap: 20,
          children: <Widget>[
            GestureDetector(onTap: () => vertical++, child: const KkTate('警戒', size: 40, columnWidth: 60)),
            GestureDetector(onTap: () => horizontal++, child: const KkText.cjk('警戒', size: 40)),
          ],
        ),
      );
      final Rect column = tester.getRect(find.byType(KkTate));
      expect(column, const Rect.fromLTWH(0, 0, 60, 80));
      await tester.tapAt(tester.getCenter(find.byType(KkText)));
      expect(horizontal, 1);
      await tester.tapAt(column.center);
      expect(vertical, 1);
      // The whole column is the text, as the whole line box is for horizontal text: also beside a glyph.
      await tester.tapAt(column.topLeft + const Offset(2, 2));
      await tester.tapAt(column.bottomRight - const Offset(2, 2));
      expect(vertical, 3);
      // Outside it, nothing.
      await tester.tapAt(column.centerRight + const Offset(10, 0));
      await tester.tapAt(column.bottomCenter + const Offset(0, 10));
      expect(vertical, 3);
      expect(horizontal, 1);
    });

    testWidgets('a listener around it sees the pointer', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await pumpKk(
        tester,
        Listener(
          onPointerDown: (_) => log.add('down'),
          onPointerUp: (_) => log.add('up'),
          child: const KkTate('第三管区', size: 14, spacing: 0.12),
        ),
      );
      await tester.tapAt(tester.getCenter(find.byType(KkTate)));
      expect(log, <String>['down', 'up']);
      await tester.tapAt(tester.getRect(find.byType(KkTate)).bottomRight + const Offset(5, 5));
      expect(log, <String>['down', 'up']);
    });
  });

  group('KkWidgetHead', () {
    // The stylesheet: a flex row with an 8px gap and 12px of padding left and right, whose meta is pushed to
    // the right by `margin-left: auto`. The auto margin takes what is left over and nothing more.
    const double gap = 8;
    const double pad = 12;
    const Key tail = ValueKey<String>('tail');

    Rect title(WidgetTester tester) => tester.getRect(find.byType(KkSqueeze));
    Rect rectOf(WidgetTester tester, String text) => tester.getRect(find.text(text));

    /// The width a head takes when nothing holds it to one.
    Future<double> natural(WidgetTester tester, KkWidgetHead head) async {
      await pumpKk(tester, KkRow(shrinkWrap: true, children: <Widget>[head]));
      return tester.getSize(find.byType(KkWidgetHead)).width;
    }

    testChecked('a head as wide as its content has one gap between subtitle and meta', (WidgetTester tester) async {
      final double width = await natural(tester, const KkWidgetHead(cjk: '電源系統', en: 'power', meta: '12 / 16'));
      final Rect cjk = title(tester);
      final Rect en = rectOf(tester, 'POWER');
      final Rect meta = rectOf(tester, '12 / 16');
      expect(cjk.left, pad);
      expect(en.left - cjk.right, closeTo(gap, 1e-6));
      expect(meta.left - en.right, closeTo(gap, 1e-6));
      expect(width, closeTo(pad + cjk.width + gap + en.width + gap + meta.width + pad, 1e-6));
      // The same row is what an intrinsic measure sees.
      final RenderBox box = tester.renderObject<RenderBox>(find.byType(KkWidgetHead));
      expect(box.getMaxIntrinsicWidth(double.infinity), closeTo(width, 1e-6));
      expect(box.getMinIntrinsicWidth(double.infinity), closeTo(width, 1e-6));
    });

    testChecked('a head that is just wide enough shows all of its meta', (WidgetTester tester) async {
      const KkWidgetHead head = KkWidgetHead(cjk: '電源系統', en: 'power', meta: '12 / 16');
      final double width = (await natural(tester, head)).ceilToDouble();
      await pumpKk(tester, SizedBox(width: width, child: head));
      expect(tester.getSize(find.byType(KkWidgetHead)).width, width);
      expect(rectOf(tester, '12 / 16').right, closeTo(width - pad, 1e-6));
      expect(rectOf(tester, '12 / 16').left - rectOf(tester, 'POWER').right, inInclusiveRange(gap, gap + 1));
    });

    testChecked('a head without meta or trailing ends with its titles', (WidgetTester tester) async {
      final double width = await natural(tester, const KkWidgetHead(cjk: '電源系統', en: 'power'));
      expect(width, closeTo(rectOf(tester, 'POWER').right + pad, 1e-6));
      expect(await natural(tester, const KkWidgetHead(cjk: '電源系統')), closeTo(title(tester).right + pad, 1e-6));
    });

    testChecked('meta and trailing follow each other at the right end, one gap apart', (WidgetTester tester) async {
      const Widget box = SizedBox(key: tail, width: 20, height: 10);
      final double width = await natural(
        tester,
        const KkWidgetHead(cjk: '電源系統', en: 'power', meta: '12 / 16', trailing: box),
      );
      Rect meta = rectOf(tester, '12 / 16');
      expect(meta.left - rectOf(tester, 'POWER').right, closeTo(gap, 1e-6));
      expect(tester.getRect(find.byKey(tail)).left - meta.right, closeTo(gap, 1e-6));
      expect(width, closeTo(tester.getRect(find.byKey(tail)).right + pad, 1e-6));

      // With room to spare the free space goes before the meta, and the titles stay where they were.
      await pumpKk(
        tester,
        const SizedBox(
          width: 400,
          child: KkWidgetHead(cjk: '電源系統', en: 'power', meta: '12 / 16', trailing: box),
        ),
      );
      meta = rectOf(tester, '12 / 16');
      expect(title(tester).left, pad);
      expect(rectOf(tester, 'POWER').left - title(tester).right, closeTo(gap, 1e-6));
      expect(tester.getRect(find.byKey(tail)).right, closeTo(400 - pad, 1e-6));
      expect(tester.getRect(find.byKey(tail)).left - meta.right, closeTo(gap, 1e-6));
      // The trailing widget is centred on the line, the meta shares the baseline of the titles.
      final Rect row = tester.getRect(
        find.descendant(of: find.byType(KkWidgetHead), matching: find.byType(KkRow)).first,
      );
      expect(tester.getRect(find.byKey(tail)).center.dy, closeTo(row.center.dy, 1e-6));
    });

    testChecked('meta or trailing alone stands at the right end', (WidgetTester tester) async {
      expect(await natural(tester, const KkWidgetHead(meta: '12 / 16')), closeTo(2 * pad + 50.4, 0.1));
      await pumpKk(tester, const SizedBox(width: 300, child: KkWidgetHead(meta: '12 / 16')));
      expect(rectOf(tester, '12 / 16').right, closeTo(300 - pad, 1e-6));
      const Widget box = SizedBox(key: tail, width: 20, height: 10);
      expect(await natural(tester, const KkWidgetHead(trailing: box)), 2 * pad + 20);
      await pumpKk(
        tester,
        const SizedBox(
          width: 300,
          child: KkWidgetHead(cjk: '冷却', trailing: box),
        ),
      );
      expect(title(tester).left, pad);
      expect(tester.getRect(find.byKey(tail)).right, closeTo(300 - pad, 1e-6));
    });

    testChecked('a head that is too narrow keeps its parts one gap apart and is cut at its edge', (
      WidgetTester tester,
    ) async {
      await pumpKk(
        tester,
        const SizedBox(
          width: 120,
          child: KkWidgetHead(
            cjk: '電源系統',
            en: 'power',
            meta: '12 / 16',
            trailing: SizedBox(key: tail, width: 20, height: 10),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // Nothing gives way, as in the stylesheet: the parts keep their widths and run out of the row.
      final Rect meta = rectOf(tester, '12 / 16');
      expect(title(tester).left, pad);
      expect(rectOf(tester, 'POWER').left - title(tester).right, closeTo(gap, 1e-6));
      expect(meta.left - rectOf(tester, 'POWER').right, closeTo(gap, 1e-6));
      expect(meta.width, closeTo(50.4, 0.1));
      expect(tester.getRect(find.byKey(tail)).left - meta.right, closeTo(gap, 1e-6));
      expect(meta.right, greaterThan(120 - pad));
      final RenderKkFlex row = tester.renderObject<RenderKkFlex>(
        find.descendant(of: find.byType(KkWidgetHead), matching: find.byType(KkRow)).first,
      );
      expect(row.size.width, 120 - 2 * pad);
      expect(row.describeApproximatePaintClip(row.firstChild!), Offset.zero & row.size);
    });
  });

  group('an empty string is no title', () {
    const Key body = ValueKey<String>('body');
    const Key tail = ValueKey<String>('tail');

    /// The width a head takes when nothing holds it to one.
    Future<double> natural(WidgetTester tester, KkWidgetHead head) async {
      await pumpKk(tester, KkRow(shrinkWrap: true, children: <Widget>[head]));
      return tester.getSize(find.byType(KkWidgetHead)).width;
    }

    testChecked('KkWidgetHead leaves no room for an empty title, subtitle or meta', (WidgetTester tester) async {
      // An empty title: the subtitle starts where it does without one.
      final double subtitleOnly = await natural(tester, const KkWidgetHead(en: 'power'));
      expect(tester.getRect(find.text('POWER')).left, 12);
      expect(await natural(tester, const KkWidgetHead(cjk: '', en: 'power')), subtitleOnly);
      expect(tester.getRect(find.text('POWER')).left, 12);
      expect(find.byType(KkSqueeze), findsNothing);

      // An empty subtitle or meta: the head ends with what it has.
      final double titleOnly = await natural(tester, const KkWidgetHead(cjk: '電源系統'));
      expect(await natural(tester, const KkWidgetHead(cjk: '電源系統', en: '')), titleOnly);
      expect(await natural(tester, const KkWidgetHead(cjk: '電源系統', en: '', meta: '')), titleOnly);
      expect(find.byType(Text), findsOneWidget);

      // And the meta is one gap after the title when the subtitle between them is empty.
      await natural(tester, const KkWidgetHead(cjk: '電源系統', en: '', meta: '12 / 16'));
      expect(
        tester.getRect(find.text('12 / 16')).left - tester.getRect(find.byType(KkSqueeze)).right,
        closeTo(8, 1e-6),
      );
    });

    testChecked('KkWidgetFrame has no head band for empty titles', (WidgetTester tester) async {
      Future<double> frameHeight({String? cjk, String? en, String? meta, Widget? trailing}) async {
        await pumpKk(
          tester,
          SizedBox(
            width: 300,
            child: KkWidgetFrame(
              cjk: cjk,
              en: en,
              meta: meta,
              trailing: trailing,
              boot: false,
              child: const SizedBox(key: body, height: 50),
            ),
          ),
        );
        return tester.getSize(find.byType(KkWidgetFrame)).height;
      }

      // The body and the 1px border above and below it.
      expect(await frameHeight(), 52);
      expect(find.byType(KkWidgetHead), findsNothing);
      expect(await frameHeight(cjk: '', en: '', meta: ''), 52);
      expect(find.byType(KkWidgetHead), findsNothing);
      expect(tester.getRect(find.byKey(body)).top, 1);
      expect(await frameHeight(cjk: ''), 52);
      expect(await frameHeight(en: ''), 52);
      expect(await frameHeight(meta: ''), 52);

      // Anything to show brings the head back, as tall as its tallest part.
      expect(await frameHeight(cjk: '通信回線'), greaterThan(52 + 30));
      expect(find.byType(KkWidgetHead), findsOneWidget);
      expect(await frameHeight(cjk: '', en: 'comms'), greaterThan(52 + 25));
      expect(find.byType(KkWidgetHead), findsOneWidget);
      expect(tester.getRect(find.text('COMMS')).left, 1 + 12);
      expect(await frameHeight(cjk: '', en: '', meta: '12 / 16'), greaterThan(52 + 25));
      expect(tester.getRect(find.text('12 / 16')).right, closeTo(300 - 1 - 12, 1e-6));
      expect(
        await frameHeight(
          cjk: '',
          trailing: const SizedBox(key: tail, width: 20, height: 10),
        ),
        52 + 27,
      );
      expect(tester.getRect(find.byKey(tail)).right, 300 - 1 - 12);
    });
  });

  group('KkWidgetKey takes the weight of its foot', () {
    const KkColors c = KkColors.standby;
    const List<Widget> keys = <Widget>[
      KkWidgetKey(label: 'ACTIVE', color: Color(0xFFE8660F)),
      KkWidgetKey(label: 'OFFLINE', swatch: SizedBox(width: 12, height: 8)),
      KkWidgetKey(label: 'BARE'),
      KkWidgetKey(label: 'SHARE', color: Color(0xFF2F9BE0), box: true, value: '42'),
      Text('note'),
    ];

    TextStyle styleOf(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style!;
    TextStyle around(WidgetTester tester, String text) => DefaultTextStyle.of(tester.element(find.text(text))).style;

    testChecked('the foot of a HUD widget is 400, keys and notes alike', (WidgetTester tester) async {
      // .kk-wgt-foot is `font: 400 11px/1` mono in dim ink, and .kk-wgt-key sets no font of its own.
      await pumpKk(tester, const SizedBox(width: 400, child: KkWidgetFoot(children: keys)));
      final TextStyle note = around(tester, 'note');
      expect(note.fontFamily, 'packages/keikai/IBM Plex Mono');
      expect(note.fontSize, 11);
      expect(note.height, 1.0);
      expect(note.fontWeight, FontWeight.w400);
      expect(note.color, c.inkDim);
      for (final String label in <String>['ACTIVE', 'OFFLINE', 'BARE', 'SHARE']) {
        final TextStyle key = styleOf(tester, label);
        expect(key.fontWeight, FontWeight.w400, reason: label);
        expect(key.fontFamily, note.fontFamily, reason: label);
        expect(key.fontSize, note.fontSize, reason: label);
        expect(key.height, note.height, reason: label);
        expect(key.color, note.color, reason: label);
      }
      // The value of a key stays what it was: heavier, in ink.
      expect(styleOf(tester, '42').fontWeight, FontWeight.w600);
      expect(styleOf(tester, '42').color, c.ink);
      // 8 + 11 + 8 and the 1px line above.
      expect(tester.getSize(find.byType(KkWidgetFoot)).height, 28);
    });

    testChecked('a foot of another weight sets its keys and notes in it', (WidgetTester tester) async {
      // .kk-chart__legend is the same band at `font: 500 11px/1`.
      await pumpKk(
        tester,
        const SizedBox(
          width: 400,
          child: KkWidgetFoot(weight: FontWeight.w500, children: keys),
        ),
      );
      expect(around(tester, 'note').fontWeight, FontWeight.w500);
      for (final String label in <String>['ACTIVE', 'OFFLINE', 'BARE', 'SHARE']) {
        expect(styleOf(tester, label).fontWeight, FontWeight.w500, reason: label);
      }
      expect(styleOf(tester, '42').fontWeight, FontWeight.w600);
      expect(tester.getSize(find.byType(KkWidgetFoot)).height, 28);
    });

    testChecked('KkWidgetFrame: the foot is 400 unless footerWeight says otherwise', (WidgetTester tester) async {
      Future<void> pump({FontWeight? footerWeight}) => pumpKk(
        tester,
        SizedBox(
          width: 400,
          child: footerWeight == null
              ? const KkWidgetFrame(cjk: '回線', boot: false, footer: keys, child: SizedBox(height: 20))
              : KkWidgetFrame(
                  cjk: '回線',
                  boot: false,
                  footer: keys,
                  footerWeight: footerWeight,
                  child: const SizedBox(height: 20),
                ),
        ),
      );
      await pump();
      expect(styleOf(tester, 'ACTIVE').fontWeight, FontWeight.w400);
      expect(around(tester, 'note').fontWeight, FontWeight.w400);
      await pump(footerWeight: FontWeight.w500);
      expect(styleOf(tester, 'ACTIVE').fontWeight, FontWeight.w500);
      expect(styleOf(tester, 'BARE').fontWeight, FontWeight.w500);
      expect(around(tester, 'note').fontWeight, FontWeight.w500);
      // And back: the keys follow their foot.
      await pump(footerWeight: FontWeight.w400);
      expect(styleOf(tester, 'ACTIVE').fontWeight, FontWeight.w400);
    });

    testChecked('a key outside a foot is the key of a chart legend: 500', (WidgetTester tester) async {
      // .kk-chart__legend and .kk-catbar__legend are `font: 500 11px/1`. A legend that is not a foot band (the
      // row under a category bar) is made of keys alone.
      await pumpKk(tester, const KkWrap(gap: 14, runGap: 4, children: keys));
      expect(styleOf(tester, 'ACTIVE').fontWeight, FontWeight.w500);
      expect(styleOf(tester, 'SHARE').fontWeight, FontWeight.w500);
      expect(styleOf(tester, '42').fontWeight, FontWeight.w600);
    });

    testWidgets('in a foot the label is drawn in the regular face', (WidgetTester tester) async {
      const String label = 'TERMINAL NODE HUB';
      // The label on its own, in the regular and in the medium face.
      final Map<FontWeight, int> ink = <FontWeight, int>{};
      for (final FontWeight weight in <FontWeight>[FontWeight.w400, FontWeight.w500]) {
        await pumpKk(
          tester,
          RepaintBoundary(
            key: _shot,
            child: KkText.num(label, size: 11, weight: weight, color: c.inkDim),
          ),
        );
        ink[weight] = await _inkWeight(tester, Offset.zero & tester.getSize(find.byKey(_shot)));
      }
      expect(ink[FontWeight.w500], greaterThan(ink[FontWeight.w400]! * 1.05));

      await pumpKk(
        tester,
        const RepaintBoundary(
          key: _shot,
          child: SizedBox(
            width: 400,
            child: KkWidgetFoot(children: <Widget>[KkWidgetKey(label: label)]),
          ),
        ),
      );
      final Rect text = tester.getRect(find.text(label));
      expect(text.topLeft, const Offset(12, 9));
      expect(await _inkWeight(tester, text), ink[FontWeight.w400]);
    });
  });
}
