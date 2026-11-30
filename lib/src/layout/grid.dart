import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../foundation/theme.dart';
import '../foundation/tokens.dart';
import '../motion/stagger.dart';

/// Chooses a column span from the grid's current column count.
typedef KkSpanBuilder = int Function(int columns);

/// Parent data of a child of [KkGrid].
class KkGridParentData extends ContainerBoxParentData<RenderBox> {
  int span = 4;
  int rows = 4;
  KkSpanBuilder? spanBuilder;

  /// Where the last layout placed this child: first column, first row and the
  /// number of columns it spans (after clamping to the grid).
  int column = 0;
  int row = 0;
  int placedSpan = 0;
}

/// The KEIKAI panel grid.
///
/// The column count follows the grid's own width: 4 below 600px, 8 from 600,
/// 12 from 840, 16 from 1600 and 24 from 2560. Rows are [KkMetrics.rowUnit]
/// (48px) high and the gutter is a fixed 8px at every size. Cells are packed
/// densely: a later, smaller cell moves up into a hole left by an earlier one.
///
/// Every edge of a cell is on a whole pixel, where its 1px lines are as thin
/// as the screen can draw them, as long as the grid itself starts on one. No
/// edge is more than half a pixel from its exact place: where the width does
/// not divide evenly, some columns are a pixel wider than their neighbours,
/// and a gutter or a row unit that is not a whole number of pixels is a pixel
/// more in some places than in others. The last column and the last row end
/// on the grid's own edge.
///
/// The pixels are logical pixels wherever those are whole device pixels: at a
/// pixel ratio of 1, 2 or 3. Where the ratio is not a whole number (1.25,
/// 1.75, 2.625) a logical pixel is not a pixel of the screen, and the pixels
/// are device pixels: a cell may start on a fraction of a logical pixel
/// there. The ratio is that of the nearest [MediaQuery]; without one the grid
/// keeps to logical pixels.
///
/// Whatever has to line up with the columns belongs in a second grid of the
/// same width, column count and gutter. An even split of the width, such as a
/// `KkRow` of `KkExpanded` boxes, is up to half a pixel off.
///
/// Wrap children in [KkCell] to give them a column span and a row count. Each
/// cell is told its index, so panels wipe in one after another, 60ms apart.
///
/// The grid is as wide as it is allowed to be and as tall as its rows, so it
/// needs a width limit: in a `KkRow` wrap it in a `KkExpanded`, and put it in
/// a vertical scroll view rather than a horizontal one.
class KkGrid extends StatelessWidget {
  const KkGrid({
    super.key,
    this.columns,
    this.gutter,
    this.rowUnit,
    this.dense = true,
    this.stagger = true,
    required this.children,
  });

  /// Fixed column count. By default it follows the width.
  final int? columns;

  /// Gap between cells. Defaults to [KkMetrics.gridGutter].
  final double? gutter;

  /// Height of one row. Defaults to [KkMetrics.rowUnit].
  final double? rowUnit;

  /// Fill holes with later cells.
  final bool dense;

  /// Give each child its index as a stagger delay for entrance motion.
  final bool stagger;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final KkMetrics m = KeikaiTheme.of(context).metrics;
    final int base = KkStagger.of(context);
    return _KkGridLayout(
      columns: columns,
      metrics: m,
      gutter: gutter ?? m.gridGutter,
      rowUnit: rowUnit ?? m.rowUnit,
      dense: dense,
      devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
      children: <Widget>[
        for (int i = 0; i < children.length; i++)
          if (stagger) _wrap(children[i], base + i) else children[i],
      ],
    );
  }

  static Widget _wrap(Widget child, int index) {
    // The stagger scope has to sit inside the KkCell (a parent data widget must
    // be a direct child of the grid).
    if (child is KkCell) {
      return KkCell(
        key: child.key,
        span: child.span,
        rows: child.rows,
        spanBuilder: child.spanBuilder,
        child: KkStagger(index: index, child: child.child),
      );
    }
    // Any other child sits inside its stagger scope, where the grid cannot
    // see its key. The scope carries a key made from it, or the scopes would
    // be matched by position and a keyed child that moved would be thrown away
    // and built again.
    final Key? key = child.key;
    return KkStagger(key: key == null ? null : _StaggerKey(key), index: index, child: child);
  }
}

/// The key of the stagger scope around a keyed child of [KkGrid] that is not a
/// [KkCell].
///
/// It is made from the child's key and is not that key a second time: the
/// child's own key still finds the child alone, and a global key is used only
/// once.
class _StaggerKey extends ValueKey<Key> {
  const _StaggerKey(super.value);
}

/// Places a child of [KkGrid]: [span] columns wide (never more than the grid
/// has) and [rows] row units tall. The child fills the cell.
class KkCell extends ParentDataWidget<KkGridParentData> {
  const KkCell({super.key, this.span = 4, this.rows = 4, this.spanBuilder, required super.child})
    : assert(span > 0),
      assert(rows > 0);

  final int span;
  final int rows;

  /// Picks the span from the current column count; overrides [span].
  final KkSpanBuilder? spanBuilder;

  @override
  void applyParentData(RenderObject renderObject) {
    final KkGridParentData pd = renderObject.parentData! as KkGridParentData;
    bool dirty = false;
    if (pd.span != span) {
      pd.span = span;
      dirty = true;
    }
    if (pd.rows != rows) {
      pd.rows = rows;
      dirty = true;
    }
    if (pd.spanBuilder != spanBuilder) {
      pd.spanBuilder = spanBuilder;
      dirty = true;
    }
    if (dirty) renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _KkGridLayout;
}

class _KkGridLayout extends MultiChildRenderObjectWidget {
  const _KkGridLayout({
    required this.columns,
    required this.metrics,
    required this.gutter,
    required this.rowUnit,
    required this.dense,
    required this.devicePixelRatio,
    super.children,
  });

  final int? columns;
  final KkMetrics metrics;
  final double gutter;
  final double rowUnit;
  final bool dense;
  final double devicePixelRatio;

  @override
  RenderKkGrid createRenderObject(BuildContext context) => RenderKkGrid(
    columns: columns,
    metrics: metrics,
    gutter: gutter,
    rowUnit: rowUnit,
    dense: dense,
    devicePixelRatio: devicePixelRatio,
  );

  @override
  void updateRenderObject(BuildContext context, RenderKkGrid renderObject) {
    renderObject
      ..columns = columns
      ..metrics = metrics
      ..gutter = gutter
      ..rowUnit = rowUnit
      ..dense = dense
      ..devicePixelRatio = devicePixelRatio;
  }
}

/// The render object behind [KkGrid].
class RenderKkGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, KkGridParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, KkGridParentData> {
  RenderKkGrid({
    int? columns,
    KkMetrics metrics = const KkMetrics(),
    double gutter = 8,
    double rowUnit = 48,
    bool dense = true,
    double devicePixelRatio = 1,
  }) : _columns = columns,
       _metrics = metrics,
       _gutter = gutter,
       _rowUnit = rowUnit,
       _dense = dense,
       _devicePixelRatio = devicePixelRatio;

  int? _columns;
  int? get columns => _columns;
  set columns(int? value) {
    if (value == _columns) return;
    _columns = value;
    markNeedsLayout();
  }

  KkMetrics _metrics;
  KkMetrics get metrics => _metrics;
  set metrics(KkMetrics value) {
    if (value == _metrics) return;
    _metrics = value;
    markNeedsLayout();
  }

  double _gutter;
  double get gutter => _gutter;
  set gutter(double value) {
    if (value == _gutter) return;
    _gutter = value;
    markNeedsLayout();
  }

  double _rowUnit;
  double get rowUnit => _rowUnit;
  set rowUnit(double value) {
    if (value == _rowUnit) return;
    _rowUnit = value;
    markNeedsLayout();
  }

  bool _dense;
  bool get dense => _dense;
  set dense(bool value) {
    if (value == _dense) return;
    _dense = value;
    markNeedsLayout();
  }

  double _devicePixelRatio;

  /// How many device pixels the screen has to the logical pixel. [KkGrid]
  /// takes it from the media query.
  ///
  /// It decides which pixels the edges of the cells are placed on: whole
  /// logical pixels where the ratio is a whole number, device pixels where it
  /// is not.
  double get devicePixelRatio => _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    markNeedsLayout();
  }

  /// How many of the pixels the edges of the cells are placed on make one
  /// logical pixel.
  ///
  /// At a whole ratio a logical pixel is a whole number of device pixels, and
  /// a line on one is sharp. At any other ratio (1.25, 1.75, 2.625) most
  /// logical pixels start between two device pixels, so the edges go on device
  /// pixels instead. A ratio that is not a ratio at all counts as 1.
  double get _pixelScale {
    final double ratio = _devicePixelRatio;
    return ratio.isFinite && ratio > 0 && ratio != ratio.roundToDouble() ? ratio : 1;
  }

  /// The column count used by the last layout.
  int get resolvedColumns => _resolvedColumns;
  int _resolvedColumns = 4;

  /// The number of rows used by the last layout.
  int get resolvedRows => _resolvedRows;
  int _resolvedRows = 0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! KkGridParentData) child.parentData = KkGridParentData();
  }

  int _columnsFor(double width) => math.max(1, _columns ?? _metrics.columnsFor(width));

  /// Works out a column and a row for every child, in child order, without
  /// touching the children. Returns the placements and the number of rows used.
  ({List<({int column, int row, int span, int rows})> cells, int rowCount}) _place(int cols) {
    final List<List<bool>> taken = <List<bool>>[];
    bool free(int row, int col, int span, int rows) {
      for (int r = row; r < row + rows; r++) {
        if (r >= taken.length) continue;
        for (int c = col; c < col + span; c++) {
          if (taken[r][c]) return false;
        }
      }
      return true;
    }

    void take(int row, int col, int span, int rows) {
      while (taken.length < row + rows) {
        taken.add(List<bool>.filled(cols, false));
      }
      for (int r = row; r < row + rows; r++) {
        for (int c = col; c < col + span; c++) {
          taken[r][c] = true;
        }
      }
    }

    final List<({int column, int row, int span, int rows})> cells = <({int column, int row, int span, int rows})>[];
    int cursorRow = 0;
    int cursorCol = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child)) {
      final KkGridParentData pd = child.parentData! as KkGridParentData;
      final int span = (pd.spanBuilder?.call(cols) ?? pd.span).clamp(1, cols);
      final int rows = math.max(1, pd.rows);
      int row = _dense ? 0 : cursorRow;
      int col = _dense ? 0 : cursorCol;
      while (true) {
        if (col + span > cols) {
          col = 0;
          row++;
          continue;
        }
        if (free(row, col, span, rows)) break;
        col++;
      }
      take(row, col, span, rows);
      cells.add((column: col, row: row, span: span, rows: rows));
      cursorRow = row;
      cursorCol = col + span;
    }
    return (cells: cells, rowCount: taken.length);
  }

  double _heightFor(int rows) => rows <= 0 ? 0 : rows * _rowUnit + (rows - 1) * _gutter;

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => _heightFor(_place(_columnsFor(width)).rowCount);

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final double width = constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth;
    return constraints.constrain(Size(width, _heightFor(_place(_columnsFor(width)).rowCount)));
  }

  /// A grid of panels has no baseline of its own.
  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => null;

  @override
  void performLayout() {
    final double width = constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth;
    final int cols = _columnsFor(width);
    final ({List<({int column, int row, int span, int rows})> cells, int rowCount}) placed = _place(cols);
    _resolvedColumns = cols;
    _resolvedRows = placed.rowCount;
    // A grid narrower than its own gutters closes them up instead of letting
    // the cells spill out.
    final double gutterX = cols > 1 ? math.min(_gutter, width / (cols - 1)) : 0;
    final double scale = _pixelScale;
    final _Tracks across = _Tracks(
      count: cols,
      room: math.max(0, width - gutterX * (cols - 1)),
      gutter: gutterX,
      extent: width,
      scale: scale,
    );
    final _Tracks down = _Tracks(
      count: placed.rowCount,
      room: placed.rowCount * _rowUnit,
      gutter: _gutter,
      extent: _heightFor(placed.rowCount),
      scale: scale,
    );
    int i = 0;
    for (RenderBox? child = firstChild; child != null; child = childAfter(child), i++) {
      final ({int column, int row, int span, int rows}) cell = placed.cells[i];
      final KkGridParentData pd = child.parentData! as KkGridParentData;
      pd
        ..column = cell.column
        ..row = cell.row
        ..placedSpan = cell.span;
      final double left = across.start(cell.column);
      final double top = down.start(cell.row);
      final double w = across.end(cell.column + cell.span) - left;
      final double h = down.end(cell.row + cell.rows) - top;
      child.layout(BoxConstraints.tightFor(width: w, height: h));
      pd.offset = Offset(left, top);
    }
    size = constraints.constrain(Size(width, down.extent));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

/// The tracks of a grid along one axis, its columns or its rows: [count] of
/// them, [gutter] apart, share the [room] that the gutters leave in a grid
/// [extent] long.
///
/// Track k would start after k shares of the room and k gutters. That is
/// rarely a whole number, and a cell between two pixels has its 1px lines
/// painted across both. So every edge is moved to the pixel nearest to its
/// exact place, an exact half to the later one: some tracks are a pixel longer
/// than others, and so are some gutters when a gutter is not a whole number of
/// pixels. No edge moves by more than half a pixel. The pixels are those of
/// which [scale] make a logical one.
///
/// Only the last track ends where it would anyway, on the edge of the grid:
/// that is between two pixels when the size of the grid is a fraction.
class _Tracks {
  const _Tracks({
    required this.count,
    required this.room,
    required this.gutter,
    required this.extent,
    required this.scale,
  });

  final int count;
  final double room;
  final double gutter;
  final double extent;
  final double scale;

  /// Where track [k] starts.
  double start(int k) => k <= 0 ? 0 : _after(k, k);

  /// Where the track before track [k] ends: a gutter before track [k] starts,
  /// or on the edge of the grid when there is no track [k].
  double end(int k) => k >= count ? extent : _after(k, k - 1);

  /// The pixel nearest to the end of [tracks] shares of the room and [gutters]
  /// gutters. Rounding may not pass the edge of the grid.
  ///
  /// Both edges of a track are worked out here from one more share or one
  /// more gutter than the edge before, so that they come out in order, however
  /// little room there is.
  double _after(int tracks, int gutters) =>
      math.min((room * tracks * scale / count + gutter * gutters * scale).roundToDouble() / scale, extent);
}
