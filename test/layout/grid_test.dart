import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

// ignore: avoid_relative_lib_imports
import '../../example/lib/sheets/layout_sheet.dart';
import '../support/harness.dart';
import 'layout_util.dart';

Widget _cell(String id, {int span = 4, int rows = 4, KkSpanBuilder? spanBuilder}) =>
    KkCell(span: span, rows: rows, spanBuilder: spanBuilder, child: box(id));

Future<RenderKkGrid> _pump(WidgetTester tester, double width, KkGrid grid) async {
  await pumpRaw(
    tester,
    KeikaiTheme(
      data: const KeikaiThemeData(),
      child: SizedBox(width: width, child: grid),
    ),
    size: Size(width < 800 ? 800 : width, 2000),
  );
  return tester.renderObject<RenderKkGrid>(find.byType(KkGrid));
}

/// Pumps [grid] at [width] on a screen that has [ratio] device pixels to the
/// logical pixel. The grid reads the ratio from the media query of the view.
Future<RenderKkGrid> _pumpAt(WidgetTester tester, double ratio, double width, Widget grid) async {
  tester.view.devicePixelRatio = ratio;
  tester.view.physicalSize = Size(width < 800 ? 800 : width, 2000) * ratio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: KeikaiTheme(
          data: const KeikaiThemeData(),
          child: SizedBox(width: width, child: grid),
        ),
      ),
    ),
  );
  return tester.renderObject<RenderKkGrid>(find.byType(KkGrid));
}

/// A row of single columns, then cells of every span the grid allows. Dense
/// packing starts them at many different columns.
List<Widget> _ruler(int columns) => <Widget>[
  for (int c = 0; c < columns; c++) _cell('t$c', span: 1, rows: 1),
  for (int span = 2; span <= columns; span++) _cell('s$span', span: span, rows: 1),
  for (int span = columns - 1; span >= 1; span--) _cell('r$span', span: span, rows: 1),
];

/// Where the last layout put every child of [grid]: its first column, the
/// columns it spans and its left and right edges.
List<({int column, int span, double left, double right})> _placed(RenderKkGrid grid) {
  final List<({int column, int span, double left, double right})> cells =
      <({int column, int span, double left, double right})>[];
  for (RenderBox? child = grid.firstChild; child != null; child = grid.childAfter(child)) {
    final KkGridParentData pd = child.parentData! as KkGridParentData;
    cells.add((column: pd.column, span: pd.placedSpan, left: pd.offset.dx, right: pd.offset.dx + child.size.width));
  }
  return cells;
}

/// Where the last layout put every child of [grid] down its height: its
/// first row and its top and bottom edges.
List<({int row, double top, double bottom})> _placedRows(RenderKkGrid grid) {
  final List<({int row, double top, double bottom})> cells = <({int row, double top, double bottom})>[];
  for (RenderBox? child = grid.firstChild; child != null; child = grid.childAfter(child)) {
    final KkGridParentData pd = child.parentData! as KkGridParentData;
    cells.add((row: pd.row, top: pd.offset.dy, bottom: pd.offset.dy + child.size.height));
  }
  return cells;
}

/// Checks a laid out [_ruler]: its first row is the tracks of the grid. They
/// start at the left edge and end at [width], [gutter] apart (give or take
/// [gutterSlack], where the gutter is not a whole number of pixels), and
/// every other cell starts with its first track and ends with its last one.
/// Returns the tracks.
List<({int column, int span, double left, double right})> _expectTiled(
  RenderKkGrid grid,
  double width, {
  double gutter = 8,
  double tolerance = 0,
  double? gutterSlack,
}) {
  final String at = 'at width $width';
  final int columns = grid.resolvedColumns;
  final List<({int column, int span, double left, double right})> cells = _placed(grid);
  final List<({int column, int span, double left, double right})> tracks = cells.sublist(0, columns);
  for (int c = 0; c < columns; c++) {
    expect((tracks[c].column, tracks[c].span), (c, 1), reason: 'track $c $at');
    expect(tracks[c].right, greaterThanOrEqualTo(tracks[c].left), reason: 'track $c $at');
    if (c > 0) {
      final double gap = tracks[c].left - tracks[c - 1].right;
      expect(gap, closeTo(gutter, gutterSlack ?? tolerance), reason: 'gutter $c $at');
    }
  }
  expect(tracks.first.left, 0, reason: at);
  expect(tracks.last.right, closeTo(width, tolerance), reason: at);
  for (final ({int column, int span, double left, double right}) cell in cells) {
    final String which = 'span ${cell.span} from column ${cell.column} $at';
    expect(cell.left, closeTo(tracks[cell.column].left, tolerance), reason: which);
    expect(cell.right, closeTo(tracks[cell.column + cell.span - 1].right, tolerance), reason: which);
  }
  return tracks;
}

/// The red channel of what the repaint boundary [id] painted: of row [y], or
/// of column [x], one value for every pixel. With a [pixelRatio] the pixels,
/// and [y] or [x], are those of a screen with that many device pixels to the
/// logical pixel.
Future<List<int>> _redLine(WidgetTester tester, String id, {int? x, int? y, double pixelRatio = 1}) async {
  final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(byId(id));
  late ByteData bytes;
  late int width;
  late int height;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    width = image.width;
    height = image.height;
    bytes = (await image.toByteData())!;
    image.dispose();
  });
  if (y != null) return <int>[for (int i = 0; i < width; i++) bytes.getUint8((y * width + i) * 4)];
  return <int>[for (int i = 0; i < height; i++) bytes.getUint8((i * width + x!) * 4)];
}

/// The red channel of row [y] of what the repaint boundary [id] painted.
Future<List<int>> _redRow(WidgetTester tester, String id, int y, {double pixelRatio = 1}) =>
    _redLine(tester, id, y: y, pixelRatio: pixelRatio);

/// The runs of lit pixels in [line]: where each starts, and its values.
List<({int start, List<int> values})> _lit(List<int> line) {
  final List<({int start, List<int> values})> runs = <({int start, List<int> values})>[];
  for (int i = 0; i < line.length; i++) {
    if (line[i] == 0) continue;
    if (i == 0 || line[i - 1] == 0) runs.add((start: i, values: <int>[]));
    runs.last.values.add(line[i]);
  }
  return runs;
}

/// Logs when its state is made, taken out of the tree, put back into it and
/// thrown away, and notes the stagger index it is built with.
class _Probe extends StatefulWidget {
  const _Probe({super.key, required this.id, required this.log, this.seen});

  final String id;
  final List<String> log;
  final Map<String, int>? seen;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.log.add('init ${widget.id}');
  }

  @override
  void activate() {
    super.activate();
    widget.log.add('activate ${widget.id}');
  }

  @override
  void deactivate() {
    widget.log.add('deactivate ${widget.id}');
    super.deactivate();
  }

  @override
  void dispose() {
    widget.log.add('dispose ${widget.id}');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    widget.seen?[widget.id] = KkStagger.of(context);
    return const SizedBox.shrink();
  }
}

void main() {
  group('columns', () {
    testChecked('4 / 8 / 12 / 16 / 24 by the width of the grid itself', (WidgetTester tester) async {
      const List<(double, int)> expected = <(double, int)>[
        (320, 4),
        (599, 4),
        (600, 8),
        (839, 8),
        (840, 12),
        (1200, 12),
        (1599, 12),
        (1600, 16),
        (2559, 16),
        (2560, 24),
        (3840, 24),
      ];
      for (final (double width, int columns) in expected) {
        final RenderKkGrid r = await _pump(tester, width, KkGrid(children: <Widget>[_cell('a')]));
        expect(r.resolvedColumns, columns, reason: 'width $width');
      }
    });

    testChecked('a fixed column count overrides the width', (WidgetTester tester) async {
      final RenderKkGrid r = await _pump(tester, 1000, KkGrid(columns: 5, children: <Widget>[_cell('a', span: 2)]));
      expect(r.resolvedColumns, 5);
      // Two columns of (1000 − 4×8) / 5 = 193.6px and the gutter between them, in whole pixels.
      expect(rectOf(tester, 'a').width, 395);
    });
  });

  group('cells', () {
    testChecked('a cell spans columns and rows: n×48 + (n−1)×8 tall', (WidgetTester tester) async {
      await _pump(tester, 840, KkGrid(children: <Widget>[_cell('a', span: 4, rows: 2), _cell('b', span: 8, rows: 1)]));
      // A column is (840 − 11×8) / 12 = 62.67px: four of them and three gutters come to 274.67px, and the fifth
      // column starts 8px further on. Both are placed on whole pixels.
      expect(rectOf(tester, 'a').left, 0);
      expect(rectOf(tester, 'a').width, 275);
      expect(rectOf(tester, 'a').height, 104);
      expect(rectOf(tester, 'b').left, 283);
      expect(rectOf(tester, 'b').right, 840);
      expect(rectOf(tester, 'b').height, 48);
      for (int n = 1; n <= 8; n++) {
        await _pump(tester, 840, KkGrid(children: <Widget>[_cell('a', rows: n)]));
        expect(rectOf(tester, 'a').height, n * 48.0 + (n - 1) * 8.0);
        expect(const KkMetrics().rowsHeight(n), n * 48.0 + (n - 1) * 8.0);
      }
    });

    testChecked('a child that is not a KkCell is 4 columns by 4 rows', (WidgetTester tester) async {
      await _pump(tester, 840, KkGrid(children: <Widget>[box('a')]));
      expect(rectOf(tester, 'a').height, 4 * 48 + 3 * 8);
      // Four columns of (840 − 11×8) / 12 = 62.67px and three gutters, in whole pixels.
      expect(rectOf(tester, 'a').width, 275);
    });

    testChecked('a span never exceeds the columns the grid has', (WidgetTester tester) async {
      await _pump(tester, 400, KkGrid(children: <Widget>[_cell('a', span: 12, rows: 1), _cell('b', span: 8, rows: 1)]));
      expect(rectOf(tester, 'a').width, 400);
      expect(rectOf(tester, 'b'), const Rect.fromLTWH(0, 56, 400, 48));
    });

    testChecked('spanBuilder picks the span from the column count', (WidgetTester tester) async {
      int half(int columns) => columns ~/ 2;
      await _pump(tester, 400, KkGrid(children: <Widget>[_cell('a', spanBuilder: half, rows: 1)]));
      expect(rectOf(tester, 'a').width, closeTo((400 - 24) / 4 * 2 + 8, 1e-6));
      await _pump(tester, 1600, KkGrid(children: <Widget>[_cell('a', spanBuilder: half, rows: 1)]));
      expect(rectOf(tester, 'a').width, closeTo((1600 - 15 * 8) / 16 * 8 + 7 * 8, 1e-6));
    });

    testChecked('the grid is as tall as the rows it used', (WidgetTester tester) async {
      await _pump(
        tester,
        400,
        KkGrid(key: const ValueKey<String>('g'), children: <Widget>[_cell('a', rows: 2), _cell('b', rows: 3)]),
      );
      // Two full-width cells in a 4-column grid: 2 rows, then 3 rows.
      expect(rectOf(tester, 'b').top, 2 * 56.0);
      expect(rectOf(tester, 'g').height, 5 * 48 + 4 * 8);
      await _pump(tester, 400, const KkGrid(key: ValueKey<String>('g'), children: <Widget>[]));
      expect(rectOf(tester, 'g').height, 0);
    });

    testChecked('gutter and row unit can be overridden', (WidgetTester tester) async {
      await _pump(
        tester,
        400,
        KkGrid(
          key: const ValueKey<String>('g'),
          gutter: 4,
          rowUnit: 20,
          children: <Widget>[_cell('a', span: 2, rows: 2), _cell('b', span: 2, rows: 1), _cell('c', span: 2, rows: 1)],
        ),
      );
      expect(rectOf(tester, 'a'), const Rect.fromLTWH(0, 0, 198, 44));
      expect(rectOf(tester, 'b'), const Rect.fromLTWH(202, 0, 198, 20));
      expect(rectOf(tester, 'c'), const Rect.fromLTWH(202, 24, 198, 20));
      expect(rectOf(tester, 'g').height, 44);
    });

    testChecked('changing a cell relays the grid out', (WidgetTester tester) async {
      await _pump(tester, 400, KkGrid(children: <Widget>[_cell('a', span: 2, rows: 1)]));
      expect(rectOf(tester, 'a').width, closeTo(196, 1e-6));
      await _pump(tester, 400, KkGrid(children: <Widget>[_cell('a', span: 4, rows: 2)]));
      expect(rectOf(tester, 'a').size, const Size(400, 104));
    });
  });

  group('whole pixels', () {
    testChecked('columns that do not divide evenly start and end on whole pixels', (WidgetTester tester) async {
      // 12 columns of (840 − 11×8) / 12 = 62.67px: six cells of two columns.
      final RenderKkGrid r = await _pump(
        tester,
        840,
        KkGrid(children: <Widget>[for (int i = 0; i < 6; i++) _cell('c$i', span: 2, rows: 1)]),
      );
      final List<({int column, int span, double left, double right})> cells = _placed(r);
      expect(cells.map((({int column, int span, double left, double right}) c) => c.left), <double>[
        0,
        141,
        283,
        424,
        565,
        707,
      ]);
      expect(cells.map((({int column, int span, double left, double right}) c) => c.right), <double>[
        133,
        275,
        416,
        557,
        699,
        840,
      ]);
    });

    testChecked('at every width the gutters are exact, the tracks fill the grid and a span is its tracks', (
      WidgetTester tester,
    ) async {
      final List<double> widths = <double>[
        for (double w = 300; w <= 2700; w += 37) w,
        // Every remainder of each column count.
        for (double w = 320; w < 324; w++) w,
        for (double w = 600; w < 608; w++) w,
        for (double w = 840; w < 852; w++) w,
        for (double w = 1600; w < 1616; w++) w,
        for (double w = 2560; w < 2584; w++) w,
      ];
      for (final double width in widths) {
        final int columns = const KkMetrics().columnsFor(width);
        final RenderKkGrid r = await _pump(tester, width, KkGrid(children: _ruler(columns)));
        expect(r.resolvedColumns, columns);
        final List<({int column, int span, double left, double right})> tracks = _expectTiled(r, width);
        // No track is more than half a pixel from its exact share, so no two differ by more than a pixel.
        final double share = (width - 8 * (columns - 1)) / columns;
        for (int c = 0; c < columns; c++) {
          final String which = 'track $c at width $width';
          expect(tracks[c].left, tracks[c].left.roundToDouble(), reason: which);
          expect(tracks[c].right, tracks[c].right.roundToDouble(), reason: which);
          expect(tracks[c].left, closeTo(c * (share + 8), 0.5 + 1e-9), reason: which);
          expect(tracks[c].right - tracks[c].left, closeTo(share, 1), reason: which);
        }
      }
    });

    testChecked('a width that divides evenly is laid out in equal columns, as it always was', (
      WidgetTester tester,
    ) async {
      for (final (double width, int columns, double track) in <(double, int, double)>[
        (400, 4, 94),
        (616, 8, 70),
        (1336, 12, 104),
        (1816, 16, 106),
        (2584, 24, 100),
      ]) {
        final RenderKkGrid r = await _pump(tester, width, KkGrid(children: _ruler(columns)));
        expect(r.resolvedColumns, columns);
        _expectTiled(r, width);
        for (final ({int column, int span, double left, double right}) cell in _placed(r)) {
          final String which = 'span ${cell.span} from column ${cell.column} at width $width';
          expect(cell.left, cell.column * (track + 8), reason: which);
          expect(cell.right - cell.left, track * cell.span + 8 * (cell.span - 1), reason: which);
        }
      }
    });

    testChecked('a fixed column count shares the width in whole pixels too', (WidgetTester tester) async {
      // (1000 − 4×8) / 5 = 193.6px a column.
      final RenderKkGrid r = await _pump(tester, 1000, KkGrid(columns: 5, children: _ruler(5)));
      final List<({int column, int span, double left, double right})> tracks = _expectTiled(r, 1000);
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.right - t.left), <double>[
        194,
        193,
        194,
        193,
        194,
      ]);
    });

    testChecked('a grid of a fractional width keeps the fraction in its last column', (WidgetTester tester) async {
      for (final double width in <double>[840.5, 1365.25, 2001.75, 613.3]) {
        final int columns = const KkMetrics().columnsFor(width);
        final RenderKkGrid r = await _pump(tester, width, KkGrid(children: _ruler(columns)));
        final List<({int column, int span, double left, double right})> tracks = _expectTiled(
          r,
          width,
          tolerance: 1e-9,
        );
        for (int c = 0; c < columns; c++) {
          expect(tracks[c].left, tracks[c].left.roundToDouble(), reason: 'track $c at width $width');
        }
        expect(r.size.width, width);
      }
    });

    testChecked('an edge that falls exactly between two pixels goes to the later one', (WidgetTester tester) async {
      // 12 columns of (850 − 11×8) / 12 = 63.5px, one every 71.5px: every other one would start on a half, and
      // every other one would end on a half.
      RenderKkGrid r = await _pump(tester, 850, KkGrid(children: _ruler(12)));
      List<({int column, int span, double left, double right})> tracks = _expectTiled(r, 850);
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.left), <double>[
        0,
        72,
        143,
        215,
        286,
        358,
        429,
        501,
        572,
        644,
        715,
        787,
      ]);
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.right), <double>[
        64,
        135,
        207,
        278,
        350,
        421,
        493,
        564,
        636,
        707,
        779,
        850,
      ]);
      // 4 columns of (430 − 3×8) / 4 = 101.5px, one every 109.5px.
      r = await _pump(tester, 430, KkGrid(children: _ruler(4)));
      tracks = _expectTiled(r, 430);
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.left), <double>[0, 110, 219, 329]);
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.right), <double>[
        102,
        211,
        321,
        430,
      ]);
      // Counted in device pixels it is the same: at a ratio of 1.5, 12 columns of (844 − 88) × 1.5 / 12 = 94.5
      // device pixels, one every 106.5.
      r = await _pumpAt(tester, 1.5, 844, KkGrid(children: _ruler(12)));
      tracks = _expectTiled(r, 844, tolerance: 1e-9);
      for (int c = 0; c < 12; c++) {
        expect(
          tracks[c].left * 1.5,
          closeTo(<double>[0, 107, 213, 320, 426, 533, 639, 746, 852, 959, 1065, 1172][c], 1e-9),
          reason: 'track $c',
        );
        expect(
          tracks[c].right * 1.5,
          closeTo(<double>[95, 201, 308, 414, 521, 627, 734, 840, 947, 1053, 1160, 1266][c], 1e-9),
          reason: 'track $c',
        );
      }
    });

    testChecked('with a gutter of a fraction of a pixel the columns still start and end on whole pixels', (
      WidgetTester tester,
    ) async {
      // 12 columns, one every (1000 + 4.5) / 12 = 83.71px. Each edge goes to the pixel nearest to its exact place, so
      // the gutters are 4px in some places and 5px in others.
      final RenderKkGrid r = await _pump(tester, 1000, KkGrid(gutter: 4.5, children: _ruler(12)));
      final List<({int column, int span, double left, double right})> tracks = _expectTiled(
        r,
        1000,
        gutter: 4.5,
        gutterSlack: 0.5,
      );
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.left), <double>[
        0,
        84,
        167,
        251,
        335,
        419,
        502,
        586,
        670,
        753,
        837,
        921,
      ]);
      expect(tracks.map((({int column, int span, double left, double right}) t) => t.right), <double>[
        79,
        163,
        247,
        330,
        414,
        498,
        581,
        665,
        749,
        833,
        916,
        1000,
      ]);
    });

    testChecked('rows start and end on whole pixels, whatever the gutter and the row unit', (
      WidgetTester tester,
    ) async {
      List<Widget> rows() => <Widget>[for (int i = 0; i < 4; i++) _cell('r$i', span: 4, rows: 1)];
      // Rows of 48px, 4.5px apart: one every 52.5px. The last one ends with the grid.
      RenderKkGrid r = await _pump(tester, 400, KkGrid(gutter: 4.5, children: rows()));
      expect(_placedRows(r).map((({int row, double top, double bottom}) c) => c.top), <double>[0, 53, 105, 158]);
      expect(_placedRows(r).map((({int row, double top, double bottom}) c) => c.bottom), <double>[48, 101, 153, 205.5]);
      expect(r.size.height, 4 * 48 + 3 * 4.5);
      // Rows of 20.5px, 4px apart: one every 24.5px.
      r = await _pump(tester, 400, KkGrid(rowUnit: 20.5, gutter: 4, children: rows()));
      expect(_placedRows(r).map((({int row, double top, double bottom}) c) => c.top), <double>[0, 25, 49, 74]);
      expect(_placedRows(r).map((({int row, double top, double bottom}) c) => c.bottom), <double>[21, 45, 70, 94]);
      expect(r.size.height, 4 * 20.5 + 3 * 4);
      // A cell of several rows starts with its first row and ends with its last one.
      r = await _pump(
        tester,
        400,
        KkGrid(
          gutter: 4.5,
          children: <Widget>[
            _cell('a', span: 2, rows: 3),
            _cell('b', span: 2, rows: 1),
            _cell('c', span: 2, rows: 2),
            _cell('d', span: 4, rows: 1),
          ],
        ),
      );
      expect(_placedRows(r), <({int row, double top, double bottom})>[
        (row: 0, top: 0, bottom: 153),
        (row: 0, top: 0, bottom: 48),
        (row: 1, top: 53, bottom: 153),
        (row: 3, top: 158, bottom: 205.5),
      ]);
    });

    testChecked('with whole rows and gutters every row is where it always was', (WidgetTester tester) async {
      for (final (double unit, double gutter) in <(double, double)>[(48, 8), (20, 4), (33, 0), (7, 13)]) {
        final RenderKkGrid r = await _pump(
          tester,
          400,
          KkGrid(
            rowUnit: unit,
            gutter: gutter,
            children: <Widget>[for (int rows = 1; rows <= 6; rows++) _cell('r$rows', span: 4, rows: rows)],
          ),
        );
        double top = 0;
        final List<({int row, double top, double bottom})> cells = _placedRows(r);
        for (int rows = 1; rows <= 6; rows++) {
          expect(cells[rows - 1].top, top, reason: 'unit $unit, gutter $gutter');
          expect(cells[rows - 1].bottom, top + rows * unit + (rows - 1) * gutter, reason: 'unit $unit, gutter $gutter');
          top += rows * (unit + gutter);
        }
        expect(r.size.height, 21 * unit + 20 * gutter);
      }
    });

    testChecked('a grid with less room than a pixel a column never makes a cell of negative width', (
      WidgetTester tester,
    ) async {
      for (final (double width, int columns) in <(double, int)>[
        (88.6, 12),
        (89.5, 12),
        (24.6, 4),
        (30, 4),
        (7, 4),
        // The gutters are closed up to a tenth, a fifth and three tenths of a pixel, and leave no room at all.
        (2.3, 24),
        (4.6, 24),
        (0.3, 4),
        (4.5, 16),
      ]) {
        final RenderKkGrid r = await _pump(tester, width, KkGrid(columns: columns, children: _ruler(columns)));
        expect(tester.takeException(), isNull, reason: 'width $width');
        // The gutters close up when there is no room for them, and each edge is still on a pixel: a gutter is the
        // pixels between two edges that have moved by half a pixel at most.
        final double gutter = width < 8.0 * (columns - 1) ? width / (columns - 1) : 8;
        final List<({int column, int span, double left, double right})> tracks = _expectTiled(
          r,
          width,
          gutter: gutter,
          tolerance: 1e-9,
          gutterSlack: 1,
        );
        for (int c = 0; c < columns; c++) {
          final String which = 'track $c at width $width';
          expect(tracks[c].left, anyOf(tracks[c].left.roundToDouble(), width), reason: which);
          expect(tracks[c].right, anyOf(tracks[c].right.roundToDouble(), width), reason: which);
          expect(tracks[c].right, lessThanOrEqualTo(width), reason: which);
          if (c > 0) expect(tracks[c].left, greaterThanOrEqualTo(tracks[c - 1].right), reason: which);
        }
      }
    });

    testChecked('the 1px border of a cell covers one column of pixels', (WidgetTester tester) async {
      const Color white = Color(0xFFFFFFFF);
      await pumpRaw(
        tester,
        KeikaiTheme(
          data: const KeikaiThemeData(),
          child: RepaintBoundary(
            key: const ValueKey<String>('paint'),
            child: SizedBox(
              width: 840,
              child: KkGrid(
                children: <Widget>[
                  for (int i = 0; i < 6; i++) KkCell(span: 2, rows: 1, child: KkBox(edges: KkEdges.line(white))),
                ],
              ),
            ),
          ),
        ),
        size: const Size(840, 100),
      );
      // Half way down the cells: only their left and right borders.
      final List<int> row = await _redRow(tester, 'paint', 24);
      final List<int> lit = <int>[
        for (int x = 0; x < row.length; x++)
          if (row[x] != 0) x,
      ];
      expect(lit, <int>[0, 132, 141, 274, 283, 415, 424, 556, 565, 698, 707, 839]);
      expect(lit.map((int x) => row[x]), everyElement(255));
    });

    testChecked('with a gutter of a fraction of a pixel every 1px border is still one pixel at full strength', (
      WidgetTester tester,
    ) async {
      const Color white = Color(0xFFFFFFFF);
      await pumpRaw(
        tester,
        KeikaiTheme(
          data: const KeikaiThemeData(),
          child: RepaintBoundary(
            key: const ValueKey<String>('paint'),
            child: SizedBox(
              width: 1000,
              child: KkGrid(
                gutter: 4.5,
                children: <Widget>[
                  for (int i = 0; i < 48; i++) KkCell(span: 1, rows: 1, child: KkBox(edges: KkEdges.line(white))),
                ],
              ),
            ),
          ),
        ),
        size: const Size(1000, 300),
      );
      // Half way down the first row: the left and right borders of twelve cells.
      final List<({int start, List<int> values})> across = _lit(await _redRow(tester, 'paint', 24));
      expect(across.map((({int start, List<int> values}) run) => run.start), <int>[
        for (final (int left, int right) in <(int, int)>[
          (0, 79),
          (84, 163),
          (167, 247),
          (251, 330),
          (335, 414),
          (419, 498),
          (502, 581),
          (586, 665),
          (670, 749),
          (753, 833),
          (837, 916),
          (921, 1000),
        ]) ...<int>[left, right - 1],
      ]);
      expect(across.map((({int start, List<int> values}) run) => run.values), everyElement(<int>[255]));
      // Half way along the first column: the top and bottom borders of four cells.
      final List<({int start, List<int> values})> down = _lit(await _redLine(tester, 'paint', x: 40));
      expect(down.map((({int start, List<int> values}) run) => run.start), <int>[0, 47, 53, 100, 105, 152, 158, 204]);
      expect(down.map((({int start, List<int> values}) run) => run.values), <List<int>>[
        for (int i = 0; i < 7; i++) <int>[255],
        // The grid is 205.5px tall: its last row ends with it, half way through a pixel.
        <int>[128, 128],
      ]);
    });
  });

  group('device pixels', () {
    // Ratios of desktop scaling (125%, 150%, 175%) and of common phones.
    const List<double> fractional = <double>[1.25, 1.5, 1.75, 2.625, 2.75, 3.5];

    testChecked('where the pixel ratio is not whole, columns start and end on device pixels', (
      WidgetTester tester,
    ) async {
      // 12 columns of (840 − 11×8) / 12 = 62.67px, which are 109.67 device pixels at a ratio of 1.75: six cells of
      // two columns. Counted in device pixels they start and end on whole numbers.
      final RenderKkGrid r = await _pumpAt(
        tester,
        1.75,
        840,
        KkGrid(children: <Widget>[for (int i = 0; i < 6; i++) _cell('c$i', span: 2, rows: 1)]),
      );
      expect(r.devicePixelRatio, 1.75);
      final List<({int column, int span, double left, double right})> cells = _placed(r);
      for (int i = 0; i < 6; i++) {
        expect(cells[i].left * 1.75, closeTo(<double>[0, 247, 495, 742, 989, 1237][i], 1e-9), reason: 'cell $i');
        expect(cells[i].right * 1.75, closeTo(<double>[233, 481, 728, 975, 1223, 1470][i], 1e-9), reason: 'cell $i');
      }
    });

    testChecked(
      'at every fractional ratio the lines are on device pixels, half a device pixel from their place at most',
      (WidgetTester tester) async {
        final List<double> widths = <double>[
          for (double w = 300; w <= 2700; w += 173) w,
          // Every remainder of 12 columns.
          for (double w = 840; w < 852; w++) w,
        ];
        for (final double ratio in fractional) {
          for (final double width in widths) {
            final int columns = const KkMetrics().columnsFor(width);
            final RenderKkGrid r = await _pumpAt(tester, ratio, width, KkGrid(children: _ruler(columns)));
            // The gutters stay 8px, the tracks fill the grid and a span is its tracks.
            final List<({int column, int span, double left, double right})> tracks = _expectTiled(
              r,
              width,
              tolerance: 1e-9,
            );
            final double share = (width - 8 * (columns - 1)) / columns;
            for (int c = 0; c < columns; c++) {
              final String which = 'track $c at width $width and ratio $ratio';
              final double left = tracks[c].left * ratio;
              final double right = tracks[c].right * ratio;
              expect(left, closeTo(left.roundToDouble(), 1e-9), reason: which);
              // The last track ends where the grid does, on a device pixel or not.
              if (c < columns - 1) expect(right, closeTo(right.roundToDouble(), 1e-9), reason: which);
              expect(left, closeTo(c * (share + 8) * ratio, 0.5 + 1e-9), reason: which);
              expect(right - left, closeTo(share * ratio, 1 + 1e-9), reason: which);
            }
            // At these ratios 48px and 8px are whole numbers of device pixels: the rows are where they always were.
            for (final ({int row, double top, double bottom}) cell in _placedRows(r)) {
              final String which = 'row ${cell.row} at width $width and ratio $ratio';
              expect(cell.top, cell.row * 56, reason: which);
              expect(cell.bottom, cell.row * 56 + 48, reason: which);
            }
          }
        }
      },
    );

    testChecked('a gutter and a row that are not whole numbers of device pixels give way, the cells do not', (
      WidgetTester tester,
    ) async {
      // At a ratio of 1.1 the 8px gutter is 8.8 device pixels and the 48px row 52.8: each is a device pixel more in
      // some places than in others. The second ratio is what a browser reports at a zoom of 110%.
      for (final double ratio in <double>[1.1, 1.100000023841858, 1.3, 2.2, 0.9]) {
        for (final double width in <double>[473, 840, 847, 1176, 1365]) {
          final int columns = const KkMetrics().columnsFor(width);
          final RenderKkGrid r = await _pumpAt(tester, ratio, width, KkGrid(children: _ruler(columns)));
          final List<({int column, int span, double left, double right})> tracks = _expectTiled(
            r,
            width,
            tolerance: 1e-9,
            gutterSlack: 1 / ratio,
          );
          final double share = (width - 8 * (columns - 1)) / columns;
          for (int c = 0; c < columns; c++) {
            final String which = 'track $c at width $width and ratio $ratio';
            final double left = tracks[c].left * ratio;
            final double right = tracks[c].right * ratio;
            expect(left, closeTo(left.roundToDouble(), 1e-9), reason: which);
            expect(left, closeTo(c * (share + 8) * ratio, 0.5 + 1e-9), reason: which);
            if (c == columns - 1) continue;
            // The last track ends where the grid does, on a device pixel or not.
            expect(right, closeTo(right.roundToDouble(), 1e-9), reason: which);
            expect(right, closeTo(((c + 1) * (share + 8) - 8) * ratio, 0.5 + 1e-9), reason: which);
            final double gap = tracks[c + 1].left * ratio - right;
            expect(gap, anyOf(closeTo((8 * ratio).floorToDouble(), 1e-9), closeTo((8 * ratio).ceilToDouble(), 1e-9)));
          }
          for (final ({int row, double top, double bottom}) cell in _placedRows(r)) {
            final String which = 'row ${cell.row} at width $width and ratio $ratio';
            final double top = cell.top * ratio;
            final double bottom = cell.bottom * ratio;
            expect(top, closeTo(top.roundToDouble(), 1e-9), reason: which);
            expect(top, closeTo(cell.row * 56 * ratio, 0.5 + 1e-9), reason: which);
            // The cells of the ruler are one row tall. The last row ends where the grid does.
            if (cell.row == r.resolvedRows - 1) {
              expect(cell.bottom, closeTo(r.size.height, 1e-9), reason: which);
            } else {
              expect(bottom, closeTo(bottom.roundToDouble(), 1e-9), reason: which);
              expect(bottom, closeTo((cell.row * 56 + 48) * ratio, 0.5 + 1e-9), reason: which);
            }
          }
          expect(r.size.height, r.resolvedRows * 48 + (r.resolvedRows - 1) * 8);
        }
      }
    });

    testChecked('at a whole ratio the lines stay on whole logical pixels', (WidgetTester tester) async {
      for (final double ratio in <double>[1, 2, 3, 4]) {
        final RenderKkGrid r = await _pumpAt(
          tester,
          ratio,
          840,
          KkGrid(children: <Widget>[for (int i = 0; i < 6; i++) _cell('c$i', span: 2, rows: 1)]),
        );
        final List<({int column, int span, double left, double right})> cells = _placed(r);
        expect(cells.map((({int column, int span, double left, double right}) c) => c.left), <double>[
          0,
          141,
          283,
          424,
          565,
          707,
        ], reason: 'ratio $ratio');
        expect(cells.map((({int column, int span, double left, double right}) c) => c.right), <double>[
          133,
          275,
          416,
          557,
          699,
          840,
        ], reason: 'ratio $ratio');
      }
    });

    testChecked('at a fractional ratio the 1px border of a cell covers as few device pixels as it can', (
      WidgetTester tester,
    ) async {
      const Color white = Color(0xFFFFFFFF);
      // At the last three ratios the gutter is not a whole number of device pixels either.
      for (final double ratio in <double>[...fractional, 1.1, 1.3, 2.2]) {
        for (final double width in <double>[840, 1176, 1365]) {
          await _pumpAt(
            tester,
            ratio,
            width,
            RepaintBoundary(
              key: const ValueKey<String>('paint'),
              child: KkGrid(
                children: <Widget>[
                  for (int i = 0; i < 12; i++) KkCell(span: 1, rows: 1, child: KkBox(edges: KkEdges.line(white))),
                ],
              ),
            ),
          );
          // Half way down the cells: only their left and right borders, 24 runs of lit pixels.
          final List<int> row = await _redRow(tester, 'paint', (24 * ratio).round(), pixelRatio: ratio);
          final List<List<int>> borders = <List<int>>[];
          for (int x = 0; x < row.length; x++) {
            if (row[x] == 0) continue;
            if (x == 0 || row[x - 1] == 0) borders.add(<int>[]);
            borders.last.add(row[x]);
          }
          expect(borders, hasLength(24), reason: 'width $width at ratio $ratio');
          // The last border ends where the grid does: 1365px are not a whole number of device pixels.
          final bool wholeEnd = width * ratio == (width * ratio).roundToDouble();
          for (int i = 0; i < (wholeEnd ? 24 : 23); i++) {
            // A line of 1.75 device pixels that starts or ends on one fills that pixel and three quarters of the
            // next. Anywhere else it is spread over three.
            final String which = 'border $i ${borders[i]} at width $width and ratio $ratio';
            expect(borders[i], hasLength(ratio.ceil()), reason: which);
            expect(borders[i].where((int v) => v == 255), hasLength(ratio.floor()), reason: which);
          }
        }
      }
    });

    testChecked('the ratio is that of the nearest media query, and a new one lays the grid out again', (
      WidgetTester tester,
    ) async {
      KkGrid grid() => KkGrid(children: <Widget>[for (int i = 0; i < 6; i++) _cell('c$i', span: 2, rows: 1)]);
      final RenderKkGrid r = await _pumpAt(tester, 1.75, 840, grid());
      expect(_placed(r)[1].left, closeTo(247 / 1.75, 1e-9));
      // The screen changes: the same grid, on whole logical pixels now.
      expect(await _pumpAt(tester, 2, 840, grid()), same(r));
      expect(r.devicePixelRatio, 2);
      expect(_placed(r)[1].left, 141);
      // A media query further in wins over that of the view.
      await _pumpAt(tester, 2, 840, MediaQuery(data: const MediaQueryData(devicePixelRatio: 1.25), child: grid()));
      final RenderKkGrid inner = tester.renderObject<RenderKkGrid>(find.byType(KkGrid));
      expect(inner.devicePixelRatio, 1.25);
      // 12 columns of 78.33 device pixels and gutters of 10: the third column starts at 157 + 20.
      expect(_placed(inner)[1].left, closeTo(177 / 1.25, 1e-9));
    });

    testChecked('without a media query, and with a ratio that is no ratio, the grid keeps to logical pixels', (
      WidgetTester tester,
    ) async {
      expect(RenderKkGrid().devicePixelRatio, 1);
      tester.view.devicePixelRatio = 1.75;
      tester.view.physicalSize = const Size(840, 200) * 1.75;
      addTearDown(tester.view.reset);
      Widget tree(Widget grid) => Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: KeikaiTheme(
            data: const KeikaiThemeData(),
            child: SizedBox(width: 840, child: grid),
          ),
        ),
      );
      KkGrid grid() => KkGrid(children: <Widget>[for (int i = 0; i < 6; i++) _cell('c$i', span: 2, rows: 1)]);
      await tester.pumpWidget(RawView(view: tester.view, child: tree(grid())), wrapWithView: false);
      final RenderKkGrid r = tester.renderObject<RenderKkGrid>(find.byType(KkGrid));
      expect(r.devicePixelRatio, 1);
      expect(_placed(r).map((({int column, int span, double left, double right}) c) => c.left), <double>[
        0,
        141,
        283,
        424,
        565,
        707,
      ]);
      for (final double ratio in <double>[0, -1.75, double.infinity, double.nan]) {
        r.devicePixelRatio = ratio;
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'ratio $ratio');
        expect(_placed(r)[1].left, 141, reason: 'ratio $ratio');
      }
    });
  });

  group('packing', () {
    // In 4 columns: A takes 3, B needs 2 and wraps, C needs 1.
    List<Widget> abc() => <Widget>[
      _cell('a', span: 3, rows: 1),
      _cell('b', span: 2, rows: 1),
      _cell('c', span: 1, rows: 1),
    ];

    testChecked('dense: a later, smaller cell moves up into the hole', (WidgetTester tester) async {
      await _pump(tester, 400, KkGrid(children: abc()));
      expect(rectOf(tester, 'a').topLeft, Offset.zero);
      expect(rectOf(tester, 'b').topLeft, const Offset(0, 56));
      expect(rectOf(tester, 'c').top, 0);
      expect(rectOf(tester, 'c').right, 400);
    });

    testChecked('ordered: cells never move back', (WidgetTester tester) async {
      await _pump(tester, 400, KkGrid(dense: false, children: abc()));
      expect(rectOf(tester, 'b').topLeft, const Offset(0, 56));
      expect(rectOf(tester, 'c').top, 56);
      expect(rectOf(tester, 'c').left, closeTo(2 * (94 + 8), 1e-6));
    });

    testChecked('a tall cell blocks the rows under it', (WidgetTester tester) async {
      await _pump(
        tester,
        400,
        KkGrid(
          children: <Widget>[
            _cell('tall', span: 2, rows: 3),
            _cell('a', span: 2, rows: 1),
            _cell('b', span: 2, rows: 1),
            _cell('wide', span: 4, rows: 1),
            _cell('c', span: 2, rows: 1),
          ],
        ),
      );
      expect(rectOf(tester, 'tall'), const Rect.fromLTWH(0, 0, 196, 160));
      expect(rectOf(tester, 'a').topLeft, const Offset(204, 0));
      expect(rectOf(tester, 'b').topLeft, const Offset(204, 56));
      // The wide cell cannot fit beside the tall one.
      expect(rectOf(tester, 'wide').topLeft, const Offset(0, 168));
      // Dense packing puts the last cell into the hole in row 2.
      expect(rectOf(tester, 'c').topLeft, const Offset(204, 112));
    });

    testChecked('no two cells overlap in a busy grid', (WidgetTester tester) async {
      final List<Widget> cells = <Widget>[
        for (int i = 0; i < 24; i++) _cell('c$i', span: 1 + (i * 7) % 5, rows: 1 + (i * 3) % 4),
      ];
      for (final bool dense in <bool>[true, false]) {
        await _pump(tester, 1000, KkGrid(dense: dense, children: cells));
        final List<Rect> rects = <Rect>[for (int i = 0; i < 24; i++) rectOf(tester, 'c$i')];
        for (int i = 0; i < rects.length; i++) {
          expect(rects[i].left, greaterThanOrEqualTo(0));
          expect(rects[i].right, lessThanOrEqualTo(1000 + 1e-6));
          for (int j = i + 1; j < rects.length; j++) {
            expect(rects[i].deflate(0.01).overlaps(rects[j].deflate(0.01)), isFalse, reason: 'cells $i and $j');
          }
        }
      }
    });
  });

  group('stagger', () {
    testChecked('each cell is told its index', (WidgetTester tester) async {
      final Map<String, int> seen = <String, int>{};
      Widget probe(String id) => Builder(
        builder: (BuildContext context) {
          seen[id] = KkStagger.of(context);
          return const SizedBox.shrink();
        },
      );
      await _pump(
        tester,
        840,
        KkGrid(
          children: <Widget>[
            KkCell(child: probe('a')),
            probe('b'),
            KkCell(span: 2, child: probe('c')),
          ],
        ),
      );
      expect(seen, <String, int>{'a': 0, 'b': 1, 'c': 2});
    });

    testChecked('indices continue from an outer stagger, and can be turned off', (WidgetTester tester) async {
      final Map<String, int> seen = <String, int>{};
      Widget probe(String id) => Builder(
        builder: (BuildContext context) {
          seen[id] = KkStagger.of(context);
          return const SizedBox.shrink();
        },
      );
      await pumpRaw(
        tester,
        KkStagger(
          index: 10,
          child: SizedBox(
            width: 840,
            child: KkGrid(
              children: <Widget>[
                KkCell(child: probe('a')),
                KkCell(child: probe('b')),
              ],
            ),
          ),
        ),
        size: const Size(840, 2000),
      );
      expect(seen, <String, int>{'a': 10, 'b': 11});
      seen.clear();
      await pumpRaw(
        tester,
        KkStagger(
          index: 10,
          child: SizedBox(
            width: 840,
            child: KkGrid(
              stagger: false,
              children: <Widget>[
                KkCell(child: probe('a')),
                KkCell(child: probe('b')),
              ],
            ),
          ),
        ),
        size: const Size(840, 2000),
      );
      expect(seen, <String, int>{'a': 10, 'b': 10});
    });

    testChecked('a cell keeps its span, rows and key when it is given its index', (WidgetTester tester) async {
      await _pump(
        tester,
        840,
        KkGrid(
          children: <Widget>[KkCell(key: const ValueKey<String>('cell'), span: 6, rows: 2, child: box('a'))],
        ),
      );
      expect(find.byKey(const ValueKey<String>('cell')), findsOneWidget);
      expect(rectOf(tester, 'a').height, 104);
      expect(rectOf(tester, 'a').width, closeTo((840 - 88) / 12 * 6 + 5 * 8, 1e-6));
    });

    testChecked('a keyed child that is not a KkCell keeps its state when the children change', (
      WidgetTester tester,
    ) async {
      for (final bool stagger in <bool>[true, false]) {
        final List<String> log = <String>[];
        final Map<String, int> seen = <String, int>{};
        KkGrid grid(List<String> ids) => KkGrid(
          stagger: stagger,
          children: <Widget>[
            for (final String id in ids) _Probe(key: ValueKey<String>(id), id: id, log: log, seen: seen),
          ],
        );
        await _pump(tester, 840, grid(<String>['a', 'b']));
        expect(log, <String>['init a', 'init b'], reason: 'stagger $stagger');
        // The key is that of the child alone: it finds one widget.
        final State<StatefulWidget> a = tester.state(byId('a'));
        log.clear();

        // Swapped: nothing is made or thrown away, and each child is told its new place.
        await _pump(tester, 840, grid(<String>['b', 'a']));
        expect(log, isEmpty, reason: 'stagger $stagger');
        expect(tester.state(byId('a')), same(a));
        expect(seen, stagger ? <String, int>{'b': 0, 'a': 1} : <String, int>{'b': 0, 'a': 0});

        // One more in front, then one taken out of the middle.
        await _pump(tester, 840, grid(<String>['c', 'b', 'a']));
        expect(log, <String>['init c'], reason: 'stagger $stagger');
        await _pump(tester, 840, grid(<String>['c', 'a']));
        expect(log, <String>['init c', 'deactivate b', 'dispose b'], reason: 'stagger $stagger');
        expect(tester.state(byId('a')), same(a));
        expect(seen['a'], stagger ? 1 : 0);

        await _pump(tester, 840, const KkGrid(children: <Widget>[]));
      }
    });

    testChecked('keyed cells and other keyed children move together, each with its state', (WidgetTester tester) async {
      final List<String> log = <String>[];
      Widget child(String id) => id.startsWith('cell')
          ? KkCell(
              key: ValueKey<String>(id),
              span: 2,
              rows: 1,
              child: _Probe(id: id, log: log),
            )
          : _Probe(key: ValueKey<String>(id), id: id, log: log);
      KkGrid grid(List<String> ids) => KkGrid(children: <Widget>[for (final String id in ids) child(id)]);
      await _pump(tester, 840, grid(<String>['cell 1', 'a', 'cell 2', 'b']));
      expect(log, hasLength(4));
      log.clear();
      await _pump(tester, 840, grid(<String>['b', 'cell 2', 'a', 'cell 1']));
      expect(log, isEmpty);
      await _pump(tester, 840, grid(<String>['a', 'cell 1']));
      expect(log, unorderedEquals(<String>['deactivate b', 'dispose b', 'deactivate cell 2', 'dispose cell 2']));
    });

    testChecked('children with global keys keep their state, and no key is used twice', (WidgetTester tester) async {
      final List<String> log = <String>[];
      final Map<String, GlobalKey> keys = <String, GlobalKey>{
        for (final String id in <String>['a', 'b', 'c']) id: GlobalKey(debugLabel: id),
      };
      KkGrid grid(List<String> ids) => KkGrid(
        children: <Widget>[for (final String id in ids) _Probe(key: keys[id], id: id, log: log)],
      );
      await _pump(tester, 840, grid(<String>['a', 'b', 'c']));
      expect(tester.takeException(), isNull);
      final State<StatefulWidget> a = keys['a']!.currentState!;
      log.clear();
      // A global key keeps the state of a child whatever happens to the scope around it: the framework takes the
      // child out of the scope it was in and puts it into another. With a scope that moves with its child nothing
      // is taken out at all, and that is what the log shows.
      await _pump(tester, 840, grid(<String>['c', 'a', 'b']));
      expect(tester.takeException(), isNull);
      expect(log, isEmpty);
      expect(keys['a']!.currentState, same(a));
      // The first one goes: the two behind it move up as they are.
      await _pump(tester, 840, grid(<String>['a', 'b']));
      expect(tester.takeException(), isNull);
      expect(log, <String>['deactivate c', 'dispose c']);
      expect(keys['a']!.currentState, same(a));
      expect(keys['c']!.currentState, isNull);
    });
  });

  group('measuring', () {
    testChecked('intrinsic height and dry layout match the real layout', (WidgetTester tester) async {
      final RenderKkGrid r = await _pump(
        tester,
        840,
        KkGrid(
          children: <Widget>[_cell('a', span: 8, rows: 2), _cell('b', span: 8, rows: 3), _cell('c', span: 4, rows: 1)],
        ),
      );
      expect(r.size.height, 5 * 48 + 4 * 8);
      expect(r.resolvedRows, 5);
      expect(r.getMinIntrinsicHeight(840), r.size.height);
      expect(r.getMaxIntrinsicHeight(840), r.size.height);
      expect(r.getDryLayout(r.constraints), r.size);
      // Narrower: 4 columns, every cell is full width.
      expect(r.getMinIntrinsicHeight(400), 6 * 48 + 5 * 8);
      // Measuring at another width must not disturb the real placement.
      await tester.pump();
      expect(rectOf(tester, 'c').top, 0);
    });

    testChecked('inside a scroll view it takes its content height', (WidgetTester tester) async {
      await pumpRaw(
        tester,
        SizedBox(
          width: 400,
          height: 300,
          child: KkScroll(
            child: KkGrid(
              key: const ValueKey<String>('g'),
              children: <Widget>[_cell('a', rows: 4), _cell('b', rows: 4)],
            ),
          ),
        ),
      );
      expect(tester.getSize(byId('g')).height, 8 * 48 + 7 * 8);
      expect(tester.takeException(), isNull);
    });

    testChecked('a zero-width grid does not throw', (WidgetTester tester) async {
      await pumpRaw(tester, SizedBox(width: 0, child: KkGrid(children: <Widget>[_cell('a'), _cell('b', span: 1)])));
      expect(tester.takeException(), isNull);
      expect(rectOf(tester, 'a').width, 0);
    });
  });

  group('the grid specimens of the layout sheet', () {
    setUpAll(loadKkFonts);

    Finder named(String type) => find.byWidgetPredicate((Widget w) => w.runtimeType.toString() == type);
    RenderBox boxOf(Element element) => element.renderObject! as RenderBox;
    Rect rect(RenderBox box) => box.localToGlobal(Offset.zero) & box.size;

    /// Pumps the sheet [width] wide and checks the ruler of its three specimens, the last of which has [columns]
    /// columns. Returns the tracks of that one, counted from its left edge.
    Future<List<Rect>> expectRuled(WidgetTester tester, double width, int columns, {double ratio = 1}) async {
      // On whole pixels the sums are exact.
      final double slack = ratio == 1 ? 0 : 1e-9;
      await pumpKkSheet(tester, const LayoutSheet(), width: width, pixelRatio: ratio);
      expect(tester.takeException(), isNull, reason: 'sheet $width');
      final Finder specimens = named('_GridSpecimen');
      expect(specimens, findsNWidgets(3));
      expect(tester.getSize(specimens.at(2)).width, width - 64);
      late List<Rect> last;
      for (final (int index, int count) in <(int, int)>[(0, 4), (1, 8), (2, columns)]) {
        final String which = 'specimen $index of sheet $width';
        final Finder specimen = specimens.at(index);
        final Rect whole = tester.getRect(specimen);
        // The ruler is the boxes filled with the colour of the grid lines: one a column, from the top of the
        // specimen to its bottom, a gutter apart.
        final Color ruled = KeikaiTheme.of(tester.element(specimen)).colors.grid;
        final List<Rect> tracks = <Rect>[
          for (final Element e
              in find
                  .descendant(
                    of: specimen,
                    matching: find.byWidgetPredicate((Widget w) => w is KkBox && w.fill == ruled),
                  )
                  .evaluate())
            rect(boxOf(e)),
        ]..sort((Rect a, Rect b) => a.left.compareTo(b.left));
        expect(tracks, hasLength(count), reason: which);
        expect(tracks.first.left, whole.left, reason: which);
        expect(tracks.last.right, closeTo(whole.right, slack), reason: which);
        for (int c = 0; c < count; c++) {
          expect((tracks[c].top, tracks[c].bottom), (whole.top, whole.bottom), reason: 'track $c of $which');
          if (c > 0) expect(tracks[c].left - tracks[c - 1].right, closeTo(8, slack), reason: 'track $c of $which');
        }
        // Every cell starts with the track of its first column and ends with the track of its last one.
        final List<RenderBox> cells = <RenderBox>[
          for (final Element e in find.descendant(of: specimen, matching: named('_GridCell')).evaluate()) boxOf(e),
        ];
        expect(cells, hasLength(8), reason: which);
        for (int i = 0; i < cells.length; i++) {
          final KkGridParentData placed = cells[i].parentData! as KkGridParentData;
          final Rect cell = rect(cells[i]);
          expect(cell.left, tracks[placed.column].left, reason: 'left edge of cell $i of $which');
          expect(
            cell.right,
            closeTo(tracks[placed.column + placed.placedSpan - 1].right, slack),
            reason: 'right edge of cell $i of $which',
          );
        }
        last = <Rect>[for (final Rect track in tracks) track.shift(Offset(-whole.left, -whole.top))];
      }
      return last;
    }

    testChecked('the column ruler behind the cells starts and ends where the cells do', (WidgetTester tester) async {
      // The full-width specimen is 64px narrower than the sheet. At the first width its columns divide evenly; at
      // the others they are 107.33, 72.67, 148.5 and 69.63px, which a grid shares out in whole pixels.
      for (final (double width, int columns) in <(double, int)>[
        (1400, 12),
        (1440, 12),
        (1024, 12),
        (2560, 16),
        (677, 8),
      ]) {
        final List<Rect> tracks = await expectRuled(tester, width, columns);
        for (final Rect track in tracks) {
          expect((track.left, track.right), (track.left.roundToDouble(), track.right.roundToDouble()));
        }
      }
    });

    testChecked('the ruler stays under the cells where the pixel ratio is not whole', (WidgetTester tester) async {
      // 12 columns of 107.33px are 187.83 device pixels at a ratio of 1.75: grid and ruler share them out alike.
      final List<Rect> tracks = await expectRuled(tester, 1440, 12, ratio: 1.75);
      for (final Rect track in tracks) {
        expect(track.left * 1.75, closeTo((track.left * 1.75).roundToDouble(), 1e-9));
        expect(track.right * 1.75, closeTo((track.right * 1.75).roundToDouble(), 1e-9));
      }
      expect(tracks[1].left * 1.75, closeTo(202, 1e-9));
      expect(tracks[11].left * 1.75, closeTo(2220, 1e-9));
    });
  });
}
