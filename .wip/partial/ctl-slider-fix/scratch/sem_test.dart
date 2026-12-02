import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keikai/keikai.dart';

import '../../support/harness.dart';

void main() {
  setUpAll(loadKkFonts);

  for (final TargetPlatform platform in <TargetPlatform>[TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('semantics dump $platform', (WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final SemanticsHandle handle = tester.ensureSemantics();
        final FocusNode node = FocusNode();
        addTearDown(node.dispose);
        await pumpKk(
          tester,
          KkColumn(
            shrinkWrap: true,
            cross: KkCrossAlign.start,
            gap: 12,
            children: <Widget>[
              KkButton(label: 'arm', onPressed: () {}),
              KkBox(
                width: 208,
                child: KkSlider(
                  value: 40,
                  cjk: '出力',
                  en: 'gain',
                  unit: 'dB',
                  focusNode: node,
                  marks: const <KkSliderMark>[KkSliderMark(0), KkSliderMark(100)],
                  onChanged: (double v) {},
                ),
              ),
              const KkBox(width: 208, child: KkSlider(value: 40, en: 'off', unit: 'dB')),
            ],
          ),
        );
        node.requestFocus();
        await tester.pump();
        await tester.pump();
        debugPrint(
          tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!.toStringDeep(
            childOrder: DebugSemanticsDumpOrder.traversalOrder,
          ),
        );
        handle.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
