import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../../layout/layout_util.dart' show testChecked;
import '../../support/harness.dart';

void main() {
  setUpAll(loadKkFonts);

  testChecked('fuzz widths and labels', (WidgetTester tester) async {
    const List<String?> cjks = <String?>[null, '', '出力', '冷却流量', '冷却流量設定値上限下限警報値設定'];
    const List<String?> ens = <String?>[
      null,
      '',
      'gain',
      'time scale',
      'coolant flow setpoint',
      'secondary coolant loop flow setpoint',
      'counterpressurizationvalve',
      'pre-set point-of-no-return',
      '   ',
      'a\nb',
    ];
    const List<String?> units = <String?>[null, '', '%', 'dBm'];
    int n = 0;
    for (final double scale in <double>[1, 2]) {
      for (final double? width in <double?>[null, 0, 1, 7, 30, 61, 90, 120, 149, 200, 201, 333]) {
        for (final String? cjk in cjks) {
          for (final String? en in ens) {
            for (final String? unit in units) {
              for (final bool showValue in <bool>[true, false]) {
                if (!showValue && unit != null) continue;
                n++;
                final Widget slider = KkSlider(
                  value: 62,
                  cjk: cjk,
                  en: en,
                  unit: unit,
                  showValue: showValue,
                  minWidth: n.isEven ? 200 : 0,
                  marks: n % 3 == 0 ? const <KkSliderMark>[KkSliderMark(0), KkSliderMark(100)] : null,
                  onChanged: (double v) {},
                );
                await pumpKk(
                  tester,
                  MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale), size: const Size(800, 600)),
                    child: width == null
                        ? KkRow(shrinkWrap: true, cross: KkCrossAlign.start, children: <Widget>[slider])
                        : KkBox(width: width, child: slider),
                  ),
                );
                final Object? error = tester.takeException();
                expect(error, isNull, reason: 'scale=$scale width=$width cjk=$cjk en=$en unit=$unit value=$showValue');
                final Size size = tester.getSize(find.byType(KkSlider));
                expect(size.height.isFinite && size.height < 400, isTrue,
                    reason: 'height ${size.height} scale=$scale width=$width cjk=$cjk en=$en unit=$unit');
                if (showValue && width != null) {
                  // The value is whole whenever the slider is at least as wide as the value.
                  final Rect box = tester.getRect(find.byType(KkSlider));
                  final Rect digits = tester.getRect(find.text('062'));
                  final Rect last = (unit != null && unit.isNotEmpty) ? tester.getRect(find.text(unit)) : digits;
                  final double valueWidth = last.right - digits.left;
                  if (valueWidth <= box.width) {
                    expect(last.right, moreOrLessEquals(box.right, epsilon: 0.01),
                        reason: 'value right: scale=$scale width=$width cjk=$cjk en=$en unit=$unit');
                    expect(digits.left, greaterThanOrEqualTo(box.left - 0.01));
                  }
                }
              }
            }
          }
        }
      }
    }
    debugPrint('fuzz cases: $n');
  });
}
