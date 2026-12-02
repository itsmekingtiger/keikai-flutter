import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../../support/harness.dart';

const String _out = '/tmp/claude-0/-home-user-keikai-flutter/f20da2ea-0faa-5ffb-843b-e952279df433/scratchpad/ctl-slider';

void main() {
  setUpAll(loadKkFonts);

  testWidgets('shot heads', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    Widget s(double w, String? cjk, String? en, String unit, {bool value = true}) => KkBox(
      width: w,
      edges: KkEdges.line(const Color(0x40FFFFFF)),
      child: KkSlider(value: 62, cjk: cjk, en: en, unit: unit, showValue: value, onChanged: (double v) {}),
    );
    await pumpKk(
      tester,
      RepaintBoundary(
        key: key,
        child: KkBox(
          fill: const Color(0xFF000000),
          padding: const EdgeInsets.all(16),
          child: KkRow(
            shrinkWrap: true,
            cross: KkCrossAlign.start,
            gap: 24,
            children: <Widget>[
              KkColumn(
                shrinkWrap: true,
                cross: KkCrossAlign.start,
                gap: 16,
                children: <Widget>[
                  s(208, '冷却流量', 'coolant flow', '%'),
                  s(200, '冷却流量', 'coolant flow setpoint', '%'),
                  s(200, '冷却流量', 'secondary coolant loop flow setpoint', '%'),
                  s(200, null, 'secondary coolant loop flow setpoint', '%'),
                  s(200, '冷却流量', 'secondary coolant loop flow setpoint', '%', value: false),
                ],
              ),
              KkColumn(
                shrinkWrap: true,
                cross: KkCrossAlign.start,
                gap: 16,
                children: <Widget>[
                  s(160, '時間倍率', 'time scale', '×'),
                  s(140, '時間倍率', 'time scale', '×'),
                  s(120, '時間倍率', 'time scale', '×'),
                  s(100, '時間倍率', 'time scale', '×'),
                  s(60, '時間倍率', 'time scale', '×'),
                  s(200, '冷却流量設定値上限下限警報値設定', 'limit', '%'),
                ],
              ),
            ],
          ),
        ),
      ),
      size: const Size(520, 560),
    );
    final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/heads.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
