import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/colors.dart';
import '../foundation/level.dart';
import '../foundation/motion.dart';
import '../foundation/theme.dart';
import '../foundation/tokens.dart';
import '../layout/box.dart';
import '../layout/flex.dart';
import '../motion/entrances.dart';
import '../painting/decoration.dart';
import '../painting/shapes.dart';
import '../widgets/pressable.dart';
import '../widgets/text.dart';
import 'fill_column.dart';
import 'state_word.dart';

/// One line of a [KkDataLog].
@immutable
class KkLogEntry {
  const KkLogEntry({this.id, required this.time, this.source = '', this.level, this.levelText, required this.message});

  /// Tells the line from the others when the list changes: a line whose id
  /// was not in the list before is new.
  ///
  /// Without an id a line is known by its content. Lines with the same id, or
  /// with the same content and no id, are told apart by their age: of two
  /// such lines the older one is taken for the one that was there before.
  /// That fits a log that grows at its newest end. Give every line an id of
  /// its own when the log also drops old lines and equal lines can arrive,
  /// or the line that arrives passes for the one that was dropped.
  final Object? id;

  /// The time as text, such as `14:02:31.004Z`.
  final String time;

  /// Where it came from, such as `SEC-04`.
  final String source;
  final KkLevel? level;

  /// The level word. Defaults to the level's word, or `INFO`.
  final String? levelText;
  final String message;

  @override
  bool operator ==(Object other) =>
      other is KkLogEntry &&
      other.id == id &&
      other.time == time &&
      other.source == source &&
      other.level == level &&
      other.levelText == levelText &&
      other.message == message;

  @override
  int get hashCode => Object.hash(id, time, source, level, levelText, message);
}

/// A running log in tabular mono: time, source, level, message.
///
/// A critical line sits on the deep alert colour. A line that was not in the
/// list before wipes in on a signal ground that then clears (1s). That second
/// starts when the line arrives, in view or not: a line that is scrolled to
/// later shows what is left of it. The log fills a grid cell and scrolls
/// inside it; on its own it is as tall as its lines, up to [maxHeight]. It
/// shows its newest line from the start and follows new lines as they arrive,
/// until the reader scrolls away from that end of the list: see [autoScroll].
class KkDataLog extends StatefulWidget {
  const KkDataLog({
    super.key,
    required this.entries,
    this.headers = const <String>['TIME', 'SRC', 'LEVEL', 'MESSAGE'],
    this.timeWidth = 96,
    this.sourceWidth = 60,
    this.levelWidth = 92,
    this.rowHeight = 26,
    this.maxHeight,
    this.showHeader = true,
    this.newestFirst = false,
    this.autoScroll = true,
    this.animateNew = true,
    this.onEntryTap,
    this.controller,
    this.border = true,
    this.boot = true,
  });

  /// The lines, oldest first (or newest first with [newestFirst]).
  ///
  /// The list is read each time the log is built with it, so its owner can
  /// keep one list, add to it and build again as well as pass a new list
  /// every time.
  final List<KkLogEntry> entries;

  /// Column head labels, in order: time, source, level, message.
  final List<String> headers;

  /// Width of the time column. 0 hides it.
  final double timeWidth;

  /// Width of the source column. 0 hides it.
  final double sourceWidth;

  /// Width of the level column. 0 hides it.
  final double levelWidth;
  final double rowHeight;

  /// Limits the height of the lines area; taller logs scroll.
  final double? maxHeight;
  final bool showHeader;

  /// Whether [entries] has the newest line first; it decides which end the
  /// log follows.
  final bool newestFirst;

  /// Keep the newest line in view. The log starts at the end of the list
  /// that the newest line is at, and a view that is at that end stays on it
  /// when lines arrive, when the view changes size and when [newestFirst]
  /// changes. Scrolling away from that end lets go of it, by hand or with the
  /// [controller]; the log follows again once the view is back at that end.
  ///
  /// The log puts its view there while it is laid out, so the frame that
  /// brings a line shows it. That is not a scroll: the listeners of the
  /// [controller] are not called and no scrollbar comes out for it. A
  /// `ScrollMetricsNotification` tells of it, as of any change of the list.
  ///
  /// With false the log starts at the top of the list and only moves when it
  /// is scrolled.
  final bool autoScroll;

  /// Play the wipe on lines that are new to the list.
  final bool animateNew;

  /// Makes lines focusable and pressable.
  final ValueChanged<KkLogEntry>? onEntryTap;
  final ScrollController? controller;
  final bool border;

  /// Wipe in when first shown.
  final bool boot;

  @override
  State<KkDataLog> createState() => _KkDataLogState();
}

class _KkDataLogState extends State<KkDataLog> {
  ScrollController? _own;

  /// The lines as they were when the log was last given its list, their keys (see [_keysOf]) and where the line
  /// with each key is. The rows are built from these and new lines are found against them, not against
  /// [KkDataLog.entries]: that may be one list which its owner adds to, and the widget before this one then
  /// holds the very same lines.
  List<KkLogEntry> _entries = const <KkLogEntry>[];
  List<Object> _keys = const <Object>[];
  Map<Object, int> _indexOf = const <Object, int>{};

  /// The new lines by their keys, and when each of them arrived, on the clock of [kkFrameTime]. The wipe of a
  /// line runs from that moment whether or not the line has a row: a row that is built later, or again, shows
  /// what is left of the wipe, which is nothing once [KkMotion.rowIn] has passed.
  final Map<Object, Duration> _fresh = <Object, Duration>{};

  /// Whether the view is held at the newest line. It is from the start, lets go when the reader scrolls away
  /// from that end of the list, and holds on again when the view is back there, scrolled or because the list
  /// got shorter. The layout of the list reads it and keeps it: see [_RenderLogHold].
  final _LogHold _hold = _LogHold();

  ScrollController get _controller => widget.controller ?? (_own ??= ScrollController());

  static Object _idOf(KkLogEntry entry) => entry.id ?? entry;

  /// A key for each of [entries] that no other line of the list has: the id of the line, and for a line whose
  /// id older lines have as well, a [_Repeat] of it.
  ///
  /// A line is known by its key from one list to the next, and the rows of the list are found by these keys:
  /// the list must never hold two rows with one key. The lines that share an id are counted from the oldest
  /// one, so that a new line leaves the keys of the others as they are and has a key that was not there.
  static List<Object> _keysOf(List<KkLogEntry> entries, {required bool newestFirst}) {
    final Map<Object, int> seen = <Object, int>{};
    final List<Object> keys = List<Object>.filled(entries.length, 0);
    for (int n = 0; n < entries.length; n++) {
      final int i = newestFirst ? entries.length - 1 - n : n;
      final Object id = _idOf(entries[i]);
      final int older = seen.update(id, (int count) => count + 1, ifAbsent: () => 0);
      keys[i] = older == 0 ? id : _Repeat(id, older);
    }
    return keys;
  }

  /// Takes note of where the reader leaves the view: on the newest line or away from it.
  ///
  /// A scroll is heard of at once, before the frame is laid out: a reader who scrolls away in the frame that
  /// brings a line is not taken back to it.
  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0 && notification is ScrollUpdateNotification) {
      final ScrollMetrics metrics = notification.metrics;
      final bool newestFirst = widget.newestFirst;
      _hold.held = _LogHold.atNewest(
        metrics.pixels,
        newestFirst ? metrics.minScrollExtent : metrics.maxScrollExtent,
        newestFirst: newestFirst,
      );
    }
    return false;
  }

  /// Whether [KkDataLog.entries] still has the lines that were read last, each in its place. A line that is
  /// equal to the one read last and not the same object takes its place in [_entries].
  ///
  /// The lines are compared and nothing is made, so a log that is built again and again with the lines it has
  /// costs little.
  bool _unchanged() {
    final List<KkLogEntry> entries = widget.entries;
    if (entries.length != _entries.length) return false;
    for (int i = 0; i < entries.length; i++) {
      final KkLogEntry entry = entries[i];
      if (identical(entry, _entries[i])) continue;
      if (entry != _entries[i]) return false;
      _entries[i] = entry;
    }
    return true;
  }

  /// Reads [KkDataLog.entries]. With [findNew], the lines whose key was not there at the last reading are new.
  void _read({required bool findNew}) {
    final List<KkLogEntry> entries = List<KkLogEntry>.of(widget.entries);
    final List<Object> keys = _keysOf(entries, newestFirst: widget.newestFirst);
    final Map<Object, int> indexOf = <Object, int>{for (int i = 0; i < keys.length; i++) keys[i]: i};
    if (findNew && widget.animateNew) {
      final Duration now = kkFrameTime();
      for (final Object key in keys) {
        if (!_indexOf.containsKey(key)) _fresh[key] = now;
      }
    }
    _fresh.removeWhere((Object key, Duration arrived) => !indexOf.containsKey(key));
    _entries = entries;
    _keys = keys;
    _indexOf = indexOf;
  }

  @override
  void initState() {
    super.initState();
    _read(findNew: false);
  }

  @override
  void didUpdateWidget(KkDataLog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_fresh.isNotEmpty) {
      // The lines whose wipe is over are new no longer.
      final Duration over = kkFrameTime() - KeikaiTheme.of(context).motion.scaled(KkMotion.rowIn);
      _fresh.removeWhere((Object key, Duration arrived) => arrived <= over);
    }
    // The list is read whether or not it is the one the log had: its owner may have added to it.
    if (oldWidget.newestFirst == widget.newestFirst && _unchanged()) return;
    _read(findNew: true);
  }

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  Widget _cell(double width, Widget child) =>
      KkBox(width: width, alignment: Alignment.centerLeft, clip: true, child: child);

  @override
  Widget build(BuildContext context) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    // What the rows are built from, also the rows that the list builds later, as they scroll into view.
    final List<KkLogEntry> entries = _entries;
    final List<Object> keys = _keys;
    final Map<Object, int> indexOf = _indexOf;

    Widget head(int column) => KkText.en(
      column < widget.headers.length ? widget.headers[column] : '',
      size: 10,
      weight: FontWeight.w600,
      spacing: 0.16,
      color: c.inkFaint,
    );

    final Widget header = KkBox(
      height: m.space6,
      padding: EdgeInsets.symmetric(horizontal: m.space3),
      decoration: KkDecoration(
        fill: c.bg200,
        edges: KkEdges(bottom: KkSide(c.line, width: m.stroke1)),
      ),
      child: KkRow(
        gap: m.space3,
        children: <Widget>[
          if (widget.timeWidth > 0) _cell(widget.timeWidth, head(0)),
          if (widget.sourceWidth > 0) _cell(widget.sourceWidth, head(1)),
          if (widget.levelWidth > 0) _cell(widget.levelWidth, head(2)),
          KkExpanded(
            child: KkBox(alignment: Alignment.centerLeft, clip: true, child: head(3)),
          ),
        ],
      ),
    );

    Widget rows = CustomScrollView(
      controller: _controller,
      primary: false,
      shrinkWrap: true,
      semanticChildCount: entries.length,
      slivers: <Widget>[
        _LogHoldSliver(
          hold: _hold,
          follow: widget.autoScroll,
          newestFirst: widget.newestFirst,
          extent: entries.length * widget.rowHeight,
        ),
        SliverFixedExtentList(
          itemExtent: widget.rowHeight,
          delegate: SliverChildBuilderDelegate(
            (BuildContext context, int index) {
              final KkLogEntry entry = entries[index];
              final Object key = keys[index];
              return _LogRow(
                key: ValueKey<Object>(key),
                entry: entry,
                height: widget.rowHeight,
                timeWidth: widget.timeWidth,
                sourceWidth: widget.sourceWidth,
                levelWidth: widget.levelWidth,
                last: index == entries.length - 1,
                arrived: _fresh[key],
                onTap: widget.onEntryTap,
              );
            },
            childCount: entries.length,
            // A row goes with its line when lines come and go around it. Left to itself the list matches rows
            // by their place, and a line that moved would get a new row: its wipe would start again, and the
            // press and the focus it had would be gone.
            findChildIndexCallback: (Key key) => key is ValueKey<Object> ? indexOf[key.value] : null,
          ),
        ),
      ],
    );
    rows = NotificationListener<ScrollNotification>(onNotification: _onScroll, child: rows);
    final double? max = widget.maxHeight;
    if (max != null) rows = KkBox(maxHeight: max, child: rows);

    final Widget log = Semantics(
      container: true,
      child: KkBox(
        decoration: KkDecoration(
          fill: c.bg100,
          edges: widget.border ? KkEdges.line(c.line, width: m.stroke1) : KkEdges.none,
        ),
        clip: true,
        child: KkFillColumn(leading: <Widget>[if (widget.showHeader) header], body: rows),
      ),
    );
    // The lines live in a viewport, which needs a width. Where none is given
    // (inside a row, a horizontal scroller) the log takes a sensible one.
    final double fallback =
        widget.timeWidth + widget.sourceWidth + widget.levelWidth + 5 * m.space3 + 2 * m.stroke1 + 280;
    return _FallbackWidth(
      width: fallback,
      child: widget.boot ? KkBoot(child: log) : log,
    );
  }
}

/// The key of a line whose id [older] older lines of the list have as well.
@immutable
class _Repeat {
  const _Repeat(this.id, this.older);

  final Object id;
  final int older;

  @override
  bool operator ==(Object other) => other is _Repeat && other.id == id && other.older == older;

  @override
  int get hashCode => Object.hash(id, older);
}

/// Whether the view of a [KkDataLog] is held at its newest line.
///
/// The log lets go and takes hold as the reader scrolls. The layout of the list does so as lines come and go,
/// and it is the layout that moves a view which is held: see [_RenderLogHold].
class _LogHold {
  /// A log shows its newest line from the start.
  bool held = true;

  /// How far from the newest end of the list a view still counts as being at it.
  static const double _slack = 1;

  /// Whether a view at [pixels] shows the end of the list that the newest line is at, which is at [newest]: the
  /// end of the list, or its start when the list has the newest line first. A view that is past that end shows
  /// it as well.
  static bool atNewest(double pixels, double newest, {required bool newestFirst}) =>
      newestFirst ? pixels <= newest + _slack : pixels >= newest - _slack;
}

/// Puts the view of a [KkDataLog] on its newest line while the log holds it there.
///
/// It goes before the rows and takes no room: see [_RenderLogHold].
class _LogHoldSliver extends LeafRenderObjectWidget {
  const _LogHoldSliver({required this.hold, required this.follow, required this.newestFirst, required this.extent});

  final _LogHold hold;

  /// Whether a view that is held goes with the newest line when that moves: [KkDataLog.autoScroll].
  final bool follow;
  final bool newestFirst;

  /// The height of all the rows together, lines that the list has not measured yet included.
  final double extent;

  @override
  _RenderLogHold createRenderObject(BuildContext context) =>
      _RenderLogHold(hold: hold, follow: follow, newestFirst: newestFirst, extent: extent);

  @override
  void updateRenderObject(BuildContext context, _RenderLogHold renderObject) {
    renderObject
      ..hold = hold
      ..follow = follow
      ..newestFirst = newestFirst
      ..extent = extent;
  }
}

/// The sliver behind [_LogHoldSliver]: no room, nothing to paint, and a say in where the view is.
///
/// A scroll controller can move a view only once the list has been laid out, which shows for one frame what
/// was there before: the oldest lines of a log that is first shown, and the old end of the list in the frame
/// that brings a line. A sliver can ask its viewport to lay out again somewhere else, within the same layout.
/// This one does when the log holds its view at the newest line and the layout finds the view somewhere else:
/// lines came or went, the view changed size, the order of the list was turned, or this is the first layout.
/// It is also what takes a reader on to the newest line who comes back to the end of the list as the scroll
/// position knows it. That end can lie before the newest line, because a list does not measure itself again
/// for lines that arrive out of sight.
///
/// It is the first sliver of the view. That one is told where the view is in its constraints, so it is laid
/// out again whenever the view moves, also after a move it asked for itself.
class _RenderLogHold extends RenderSliver {
  _RenderLogHold({required _LogHold hold, required bool follow, required bool newestFirst, required double extent})
    : _hold = hold,
      _follow = follow,
      _newestFirst = newestFirst,
      _extent = extent;

  _LogHold _hold;
  _LogHold get hold => _hold;
  set hold(_LogHold value) {
    if (identical(value, _hold)) return;
    _hold = value;
    markNeedsLayout();
  }

  bool _follow;
  bool get follow => _follow;
  set follow(bool value) {
    if (value == _follow) return;
    _follow = value;
    markNeedsLayout();
  }

  bool _newestFirst;
  bool get newestFirst => _newestFirst;
  set newestFirst(bool value) {
    if (value == _newestFirst) return;
    _newestFirst = value;
    markNeedsLayout();
  }

  double _extent;
  double get extent => _extent;
  set extent(double value) {
    if (value == _extent) return;
    _extent = value;
    markNeedsLayout();
  }

  /// Where the newest end of the list was at the last layout, as a scroll offset (null before the first
  /// layout), and whether the view has been sent there.
  double? _newest;
  bool _sent = false;

  @override
  void performLayout() {
    final SliverConstraints constraints = this.constraints;
    // How far the view is scrolled, or how far it is pulled past the start of the list.
    final double pixels = constraints.scrollOffset + constraints.overlap;
    // The room of a view that is as tall as its rows has no limit, and such a view does not scroll.
    final double room = constraints.viewportMainAxisExtent;
    final double newest = _newestFirst || _extent <= room ? 0 : _extent - room;
    if (newest != _newest) {
      _newest = newest;
      _sent = false;
    }
    geometry = SliverGeometry.zero;
    if (_LogHold.atNewest(pixels, newest, newestFirst: _newestFirst)) {
      // Also a view that was scrolled away, when lines went and the end of the list came to it.
      _hold.held = true;
    } else if (!_follow) {
      // A view that a new line leaves behind is held no longer, and stays behind when following is switched on.
      _hold.held = false;
    } else if (_hold.held && !_sent) {
      // The view is sent once to each place the newest end moves to. If it is not there at the next layout,
      // the scroll physics of the view have put it elsewhere while the viewport took its new dimensions, and
      // to send it again would have the viewport lay out without end.
      _sent = true;
      geometry = SliverGeometry(scrollOffsetCorrection: newest - pixels);
    }
  }
}

/// Gives its child [width] when the parent sets no limit on the width, and
/// stays out of the way otherwise.
class _FallbackWidth extends SingleChildRenderObjectWidget {
  const _FallbackWidth({required this.width, super.child});

  final double width;

  @override
  _RenderFallbackWidth createRenderObject(BuildContext context) => _RenderFallbackWidth(width);

  @override
  void updateRenderObject(BuildContext context, _RenderFallbackWidth renderObject) => renderObject.fallback = width;
}

class _RenderFallbackWidth extends RenderProxyBox {
  _RenderFallbackWidth(this._fallback);

  double _fallback;
  double get fallback => _fallback;
  set fallback(double value) {
    if (value == _fallback) return;
    _fallback = value;
    markNeedsLayout();
  }

  BoxConstraints _resolve(BoxConstraints c) =>
      c.hasBoundedWidth ? c : c.tighten(width: _fallback < c.minWidth ? c.minWidth : _fallback);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      child?.getDryLayout(_resolve(constraints)) ?? constraints.smallest;

  @override
  void performLayout() {
    final RenderBox? c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_resolve(constraints), parentUsesSize: true);
    size = constraints.constrain(c.size);
  }
}

class _LogRow extends StatefulWidget {
  const _LogRow({
    super.key,
    required this.entry,
    required this.height,
    required this.timeWidth,
    required this.sourceWidth,
    required this.levelWidth,
    required this.last,
    required this.arrived,
    required this.onTap,
  });

  final KkLogEntry entry;
  final double height;
  final double timeWidth;
  final double sourceWidth;
  final double levelWidth;
  final bool last;

  /// When the line arrived, on the clock of [kkFrameTime], for a line that is new. Null for a line that was
  /// there from the start or that settled long ago.
  final Duration? arrived;
  final ValueChanged<KkLogEntry>? onTap;

  @override
  State<_LogRow> createState() => _LogRowState();
}

class _LogRowState extends State<_LogRow> with SingleTickerProviderStateMixin {
  bool _hovered = false;

  static const List<double> _stops = <double>[0, 0.45, 1];
  static const List<double> _wipe = <double>[0, 1, 1];
  static const List<double> _wash = <double>[1, 1, 0];

  /// Builds the row again while its wipe runs.
  Ticker? _ticker;

  /// How much of the row the wipe shows, and how much of the signal ground is left: 1 and 0 for a row at rest.
  double _shown = 1;
  double _ground = 0;

  /// Where the wipe of the row is by now, 0 to 1: the time since the line arrived, of [KkMotion.rowIn]. It is
  /// 1 for a line that is not new and when motion is off.
  double _run() {
    final Duration? arrived = widget.arrived;
    if (arrived == null || !KeikaiTheme.motionOf(context)) return 1;
    final int whole = KeikaiTheme.of(context).motion.scaled(KkMotion.rowIn).inMicroseconds;
    final int passed = (kkFrameTime() - arrived).inMicroseconds;
    if (whole <= 0 || passed >= whole) return 1;
    return passed <= 0 ? 0 : passed / whole;
  }

  /// Puts the row where its wipe is by now, and keeps it going while there is some of it left.
  ///
  /// The clock is asked, not a controller that the row starts: the wipe belongs to the arrival of the line, and
  /// the row may be built late, or go and come back as the list scrolls.
  void _sync() {
    final double t = _run();
    _shown = kkKeyframes(t, _stops, _wipe, steps: 10);
    _ground = t >= 1 ? 0 : kkKeyframes(t, _stops, _wash, steps: 10);
    if (t >= 1) {
      _ticker?.stop();
    } else if (!(_ticker ??= createTicker(_tick)).isActive) {
      _ticker!.start();
    }
  }

  void _tick(Duration _) {
    final double shown = _shown;
    final double ground = _ground;
    _sync();
    // Ten steps each way: the row is built for a step, not for every frame.
    if (_shown != shown || _ground != ground) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_LogRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  Widget _cell(double width, Widget child) =>
      KkBox(width: width, alignment: Alignment.centerLeft, clip: true, child: child);

  Widget _row(BuildContext context, {required double wash, required bool focused}) {
    final KeikaiThemeData theme = KeikaiTheme.of(context);
    final KkColors c = theme.colors;
    final KkMetrics m = theme.metrics;
    final KkLogEntry e = widget.entry;
    final bool critical = e.level == KkLevel.critical;
    final Color base = critical
        ? c.alertDeep
        : _hovered
        ? c.bg300
        : const Color(0x00000000);
    // As `kk-row-in` does it: mixed premultiplied, so that over a clear ground the signal colour stays what it
    // is and only its alpha goes. Channel by channel it would darken toward the black of a clear colour.
    final Color fill = wash <= 0 ? base : kkMix(c.signalDim, wash, base);
    return KkFocusRing(
      visible: focused,
      offset: -2,
      child: KkBox(
        height: widget.height,
        padding: EdgeInsets.symmetric(horizontal: m.space3),
        decoration: KkDecoration(
          fill: fill,
          edges: widget.last ? KkEdges.none : KkEdges(bottom: KkSide(c.bg200, width: m.stroke1)),
        ),
        opaque: true,
        child: KkRow(
          gap: m.space3,
          children: <Widget>[
            if (widget.timeWidth > 0)
              _cell(widget.timeWidth, KkText.num(e.time, size: 12, height: 1.5, color: critical ? c.ink : c.inkDim)),
            if (widget.sourceWidth > 0)
              _cell(
                widget.sourceWidth,
                KkText.num(e.source, size: 12, height: 1.5, color: critical ? c.ink : c.signal),
              ),
            if (widget.levelWidth > 0)
              _cell(
                widget.levelWidth,
                KkStateWord(
                  level: e.level,
                  text: e.levelText,
                  size: 11,
                  gap: 6,
                  spacing: 0.12,
                  color: critical ? c.ink : null,
                ),
              ),
            KkExpanded(
              child: KkText.num(e.message, size: 12, height: 1.5, color: c.ink, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final KkLogEntry e = widget.entry;
    final ValueChanged<KkLogEntry>? tap = widget.onTap;
    final String label = <String>[e.time, e.source, e.levelText ?? e.level?.word ?? 'INFO', e.message].join(' ');

    Widget animated(bool focused) => ClipRect(
      clipBehavior: _shown >= 1 ? Clip.none : Clip.hardEdge,
      clipper: _RowClipper(_shown),
      child: _row(context, wash: _ground, focused: focused),
    );

    Widget row;
    if (tap != null) {
      row = KkPressable(
        onPressed: () => tap(e),
        semanticLabel: label,
        excludeSemantics: true,
        builder: (BuildContext context, KkStates states) => animated(states.focused),
      );
    } else {
      row = Semantics(
        label: label,
        child: ExcludeSemantics(child: animated(false)),
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: row,
    );
  }
}

class _RowClipper extends CustomClipper<Rect> {
  const _RowClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_RowClipper oldClipper) => oldClipper.fraction != fraction;
}
