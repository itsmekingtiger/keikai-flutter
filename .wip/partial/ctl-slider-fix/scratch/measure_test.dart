import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../../support/harness.dart';

String _r(Rect r) =>
    '(${r.left.toStringAsFixed(3)}, ${r.top.toStringAsFixed(3)}, ${r.right.toStringAsFixed(3)}, ${r.bottom.toStringAsFixed(3)})';

void main() {
  setUpAll(loadKkFonts);

  final List<(String, double?, String?, String?, String?, bool)> cases = <(String, double?, String?, String?, String?, bool)>[
    ('short 208', 208, '冷却流量', 'coolant flow', '%', true),
    ('short 200', 200, '冷却流量', 'coolant flow', '%', true),
    ('short 480', 480, '冷却流量', 'coolant flow', '%', true),
    ('en only 208', 208, null, 'gain', 'dB', true),
    ('cjk only 208', 208, '出力', null, '%', true),
    ('value only 208', 208, null, null, '%', true),
    ('no value 208', 208, '出力', 'output', null, false),
    ('row short', null, '冷却流量', 'coolant flow', '%', true),
    ('row long', null, '冷却流量', 'coolant flow setpoint', '%', true),
    ('row longer', null, '冷却流量', 'secondary coolant loop flow setpoint', '%', true),
    ('long 200', 200, '冷却流量', 'coolant flow setpoint', '%', true),
    ('longer 200', 200, '冷却流量', 'secondary coolant loop flow setpoint', '%', true),
    ('long 160', 160, '時間倍率', 'time scale', '×', true),
    ('long 120', 120, '時間倍率', 'time scale', '×', true),
    ('long 100', 100, '時間倍率', 'time scale', '×', true),
    ('long 60', 60, '時間倍率', 'time scale', '×', true),
    ('long cjk 200', 200, '冷却流量設定値上限下限警報', 'limit', '%', true),
    ('en only long 200', 200, null, 'secondary coolant loop flow setpoint', '%', true),
    ('no value long 200', 200, '冷却流量', 'secondary coolant loop flow setpoint', null, false),
  ];

  for (final (String name, double? width, String? cjk, String? en, String? unit, bool showValue) in cases) {
    testWidgets('measure $name', (WidgetTester tester) async {
      final Widget slider = KkSlider(
        value: 62,
        cjk: cjk,
        en: en,
        unit: unit,
        showValue: showValue,
        marks: const <KkSliderMark>[KkSliderMark(0), KkSliderMark(100)],
        onChanged: (double v) {},
      );
      await pumpKk(
        tester,
        width == null
            ? KkRow(shrinkWrap: true, cross: KkCrossAlign.start, children: <Widget>[slider])
            : KkBox(width: width, child: slider),
      );
      final StringBuffer out = StringBuffer('[$name] slider=${_r(tester.getRect(find.byType(KkSlider)))}');
      for (final String? t in <String?>[cjk, en?.toUpperCase(), showValue ? '062' : null, showValue ? unit : null]) {
        if (t == null) continue;
        out.write(' "$t"=${_r(tester.getRect(find.text(t)))}');
      }
      final Finder paints = find.descendant(of: find.byType(KkSlider), matching: find.byType(CustomPaint));
      out.write(' track=${_r(tester.getRect(paints.at(0)))}');
      debugPrint(out.toString());
      expect(tester.takeException(), isNull);
    });
  }
}
