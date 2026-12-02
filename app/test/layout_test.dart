import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/main.dart';

void main() {
  for (final size in [
    const Size(1210, 834),
    const Size(834, 1210),
    const Size(1376, 1032),
    const Size(1032, 1376),
    const Size(600, 900),
  ]) {
    testWidgets('plate layout fits ${size.width} × ${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(const PlateStudioApp());
      expect(find.text('Bambu Studio for iPad'), findsOneWidget);
      await tester.tap(find.text('Mit Beispiel ausprobieren'));
      await tester.pumpAndSettle();
      expect(find.text('Kalibrierwürfel.stl'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
