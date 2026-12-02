import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:plate_studio/main.dart';
import 'package:plate_studio/domain/mesh.dart';
import 'package:plate_studio/domain/print_settings.dart';
import 'package:plate_studio/services/slicer_engine.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final gcode = <String, String>{};
  binding.reportData = {'gcode': gcode};
  testWidgets(
    'real Bambu engine slices the demo through the Flutter UI',
    (tester) async {
      await tester.pumpWidget(const PlateStudioApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mit Beispiel ausprobieren'));
      await tester.pumpAndSettle();
      expect(find.text('Kalibrierwürfel.stl'), findsOneWidget);
      await tester.tap(find.text('Platte slicen'));
      final deadline = DateTime.now().add(const Duration(minutes: 3));
      while (find.text('Exportieren').evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 250));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (find.text('Slicing fehlgeschlagen').evaluate().isNotEmpty) break;
      }
      expect(find.text('Exportieren'), findsOneWidget);
      final dir = await getApplicationDocumentsDirectory();
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.gcode'))
          .toList();
      expect(files, isNotEmpty);
      files.sort((a, b) => a.path.compareTo(b.path));
      final text = await files.last.readAsString();
      expect(text.length, greaterThan(10000));
      expect(
        RegExp(r'^G1 .*E', multiLine: true).allMatches(text).length,
        greaterThan(100),
      );
      expect(text, contains('M104'));
      expect(text, contains('M140'));
      expect(
        RegExp(r'\b(nan|inf)\b', caseSensitive: false).hasMatch(text),
        isFalse,
      );
      gcode['p1s'] = text;
      expect(
        dir.listSync().where((f) => f.path.endsWith('.partial.gcode')),
        isEmpty,
      );
      await tester.pumpAndSettle();
      await binding.takeScreenshot('ipad-sliced-plate');
      // Editing after export must invalidate the old G-code and re-enable controls.
      if (find.text('0°').evaluate().isNotEmpty) {
        await tester.tap(find.text('0°'));
        await tester.pumpAndSettle();
        expect(find.text('45°'), findsOneWidget);
        expect(find.text('Exportieren'), findsNothing);
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  for (final printer in PrinterProfile.values.where(
    (p) => p != PrinterProfile.p1s,
  )) {
    testWidgets(
      '${printer.label} exports with its actual upstream profile',
      (tester) async {
        final dir = await getApplicationDocumentsDirectory();
        final profile = File('${dir.path}/test-${printer.id}.json');
        await profile.writeAsString(
          await rootBundle.loadString('assets/profiles/${printer.id}.json'),
        );
        final output = '${dir.path}/test-${printer.id}.gcode';
        await SlicerEngine().slice(
          MeshData.demo().transformed(1, 45, printer.bed),
          profile.path,
          '{"layer_height":0.28,"infill":20,"walls":3,"supports":true}',
          output,
          (_) {},
        );
        final text = await File(output).readAsString();
        expect(text.length, greaterThan(10000));
        expect(
          RegExp(r'^G1 .*E', multiLine: true).allMatches(text).length,
          greaterThan(100),
        );
        expect(
          RegExp(r'\b(nan|inf)\b', caseSensitive: false).hasMatch(text),
          isFalse,
        );
        expect(text, contains(printer.label));
        gcode[printer.id] = text;
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }

  testWidgets('a missing profile fails without creating output', (
    tester,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final output = '${dir.path}/invalid-profile.gcode';
    await expectLater(
      SlicerEngine().slice(
        MeshData.demo().transformed(1, 0, 256),
        '${dir.path}/does-not-exist.json',
        '{}',
        output,
        (_) {},
      ),
      throwsStateError,
    );
    expect(File(output).existsSync(), isFalse);
  });

  testWidgets('native cancellation returns cleanly without a final file', (
    tester,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final profile = File('${dir.path}/cancel-profile.json');
    await profile.writeAsString(
      await rootBundle.loadString('assets/profiles/p1s.json'),
    );
    final engine = SlicerEngine();
    final output = '${dir.path}/cancelled.gcode';
    final result = engine.slice(
      MeshData.demo().transformed(1, 0, 256),
      profile.path,
      '{}',
      output,
      (_) {},
    );
    engine.cancel();
    await expectLater(result, throwsA(isA<SlicingCancelled>()));
    expect(File(output).existsSync(), isFalse);
  });
}
