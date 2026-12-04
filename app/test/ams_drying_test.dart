import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/features/device/ams_drying.dart';
import 'package:plate_studio/features/device/printer_controller.dart';

class FakePrinter extends PrinterController {
  final commands = <Map<String, Object?>>[];
  @override
  Future<void> control(Map<String, Object?> options) async {
    commands.add(options);
  }
}

void main() {
  testWidgets(
    'drying settings validate temperature and duration before confirming',
    (tester) async {
      final p = FakePrinter();
      addTearDown(p.dispose);
      p.state = {
        'connection': 'connected',
        'dryers': [
          {
            'id': 128,
            'name': 'AMS HT',
            'status': 0,
            'startable': true,
            'supported': true,
            'minTemp': 45,
            'maxTemp': 85,
            'minutes': 0,
            'temperature': '24',
            'humidity': '35',
          },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AmsDryingPanel(printer: p)),
        ),
      );
      await tester.tap(find.text('Trocknung einstellen'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), '86');
      await tester.tap(find.text('Trocknung starten'));
      await tester.pumpAndSettle();
      expect(p.commands, isEmpty);
      expect(find.textContaining('zulässige Temperatur'), findsOneWidget);
      await tester.enterText(fields.at(1), '70');
      await tester.enterText(fields.at(2), '0');
      await tester.tap(find.text('Trocknung starten'));
      await tester.pumpAndSettle();
      expect(p.commands, isEmpty);
      await tester.enterText(fields.at(0), 'PA-CF');
      await tester.enterText(fields.at(2), '8');
      await tester.tap(find.text('Trocknung starten'));
      await tester.pumpAndSettle();
      expect(p.commands.single, {
        'action': 'amsDrying',
        'ams': 128,
        'enabled': true,
        'temperature': 70,
        'hours': 8,
        'filament': 'PA-CF',
      });
    },
  );
  testWidgets(
    'active drying shows progress and allows stop, not another start',
    (tester) async {
      final p = FakePrinter();
      addTearDown(p.dispose);
      p.state = {
        'connection': 'connected',
        'dryers': [
          {
            'id': 0,
            'name': 'AMS 2 Pro',
            'status': 2,
            'startable': false,
            'supported': true,
            'reason': 'Trocknung aktiv',
            'minutes': 122,
            'temperature': '55',
            'humidity': '18',
          },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AmsDryingPanel(printer: p)),
        ),
      );
      expect(find.textContaining('Trocknet'), findsOneWidget);
      expect(find.textContaining('122 min'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Trocknung stoppen'));
      await tester.pumpAndSettle();
      expect(p.commands.single['enabled'], false);
      p.state['connection'] = 'disconnected';
      p.notifyListeners();
      await tester.pump();
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
    },
  );
}
