import 'package:flutter/material.dart';
import 'printer_controller.dart';

class AmsDryingPanel extends StatelessWidget {
  final PrinterController printer;
  const AmsDryingPanel({super.key, required this.printer});
  static String statusLabel(int status) => switch (status) {
    0 => 'Aus',
    1 => 'Prüfung',
    2 => 'Trocknet',
    3 => 'Kühlt ab',
    4 => 'Wird gestoppt',
    5 => 'Fehler',
    6 => 'Heizungsfehler',
    7 => 'Gerätetest',
    _ => 'Unbekannt',
  };
  Future<void> start(BuildContext context, Map<String, dynamic> dryer) async {
    final settings = dryer['settings'] as Map? ?? {};
    int setting(String key, int fallback, int min, int max) {
      final value = int.tryParse('${settings[key]}');
      return value != null && value >= min && value <= max ? value : fallback;
    }

    final temperature = TextEditingController(
      text:
          '${setting('dry_temperature', 45, dryer['minTemp'] as int, dryer['maxTemp'] as int)}',
    );
    final hours = TextEditingController(
      text: '${setting('dry_duration', 4, 1, 72)}',
    );
    final material = '${settings['dry_filament'] ?? ''}'.trim();
    final filament = TextEditingController(
      text: material.isEmpty ? 'PLA' : material,
    );
    String? error;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('${dryer['name']} · Trocknen'),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Einstellungen passend zu allen eingelegten Filamenten und Spulen wählen. Der Start heizt das AMS auf.',
                  ),
                  TextField(
                    controller: filament,
                    decoration: const InputDecoration(
                      labelText: 'Material (z. B. PLA, PETG, PA-CF)',
                    ),
                  ),
                  TextField(
                    controller: temperature,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText:
                          'Temperatur (${dryer['minTemp']}–${dryer['maxTemp']} °C)',
                    ),
                  ),
                  TextField(
                    controller: hours,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Dauer (1–72 Stunden)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Die Trocknung wird am Drucker ausgeführt und läuft auch bei geschlossener App weiter.',
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                final t = int.tryParse(temperature.text),
                    h = int.tryParse(hours.text);
                if (t == null ||
                    t < (dryer['minTemp'] as int) ||
                    t > (dryer['maxTemp'] as int) ||
                    h == null ||
                    h < 1 ||
                    h > 72 ||
                    !RegExp(
                      r'^[A-Za-z0-9 _-]{1,32}$',
                    ).hasMatch(filament.text.trim())) {
                  set(
                    () => error =
                        'Material, zulässige Temperatur und 1–72 Stunden eingeben.',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Trocknung starten'),
            ),
          ],
        ),
      ),
    );
    if (approved == true && printer.connected && !printer.busy) {
      await printer.control({
        'action': 'amsDrying',
        'ams': dryer['id'],
        'enabled': true,
        'temperature': int.parse(temperature.text),
        'hours': int.parse(hours.text),
        'filament': filament.text.trim(),
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    temperature.dispose();
    hours.dispose();
    filament.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: printer,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Text(
          'AMS-Trocknung',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        if (printer.dryers.isEmpty)
          const Text('Noch keine AMS-Trocknerdaten empfangen.'),
        for (final dryer in printer.dryers)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${dryer['name']} · ID ${dryer['id']} · ${statusLabel(dryer['status'] as int? ?? -1)}',
                  ),
                  Text(
                    '${dryer['temperature'] ?? '–'} °C · ${dryer['humidity'] ?? '–'} % Feuchte · ${dryer['minutes'] ?? 0} min verbleibend',
                  ),
                  if (dryer['reason'] != null && dryer['reason'] != '')
                    Text(
                      '${dryer['reason']}',
                      style: const TextStyle(color: Colors.white60),
                    ),
                  Wrap(
                    spacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed:
                            !printer.connected ||
                                printer.busy ||
                                dryer['startable'] != true
                            ? null
                            : () => start(context, dryer),
                        icon: const Icon(Icons.air),
                        label: const Text('Trocknung einstellen'),
                      ),
                      OutlinedButton(
                        onPressed:
                            !printer.connected ||
                                printer.busy ||
                                dryer['supported'] != true ||
                                dryer['status'] == 0
                            ? null
                            : () => printer.control({
                                'action': 'amsDrying',
                                'ams': dryer['id'],
                                'enabled': false,
                              }),
                        child: const Text('Trocknung stoppen'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
