import 'package:flutter/material.dart';
import 'printer_controller.dart';
import 'ams_drying.dart';

class AmsControls extends StatelessWidget {
  final PrinterController printer;
  const AmsControls({super.key, required this.printer});
  bool get idle => ![
    'RUNNING',
    'PREPARE',
    'PAUSE',
  ].contains(printer.telemetry['gcode_state']);

  Future<void> change(
    BuildContext context,
    Map<String, dynamic> tray,
    bool unload,
  ) async {
    final temperature = TextEditingController(
      text: '${tray['nozzle_temp_min'] ?? 220}',
    );
    String? error;
    int? extruder;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(unload ? 'Unload filament' : 'Load ${tray['label']}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'The printer heats the nozzle and moves the filament. Choose a temperature suitable for the material.',
                ),
                TextField(
                  controller: temperature,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Target temperature in °C',
                    errorText: error,
                  ),
                ),
                DropdownButton<int>(
                  value: extruder ?? -1,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: -1, child: Text('Active extruder')),
                    DropdownMenuItem(
                      value: 0,
                      child: Text('Extruder 0 (dual nozzle)'),
                    ),
                    DropdownMenuItem(
                      value: 1,
                      child: Text('Extruder 1 (dual nozzle)'),
                    ),
                  ],
                  onChanged: (v) =>
                      setState(() => extruder = v == -1 ? null : v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = int.tryParse(temperature.text);
                if (value == null || value < 170 || value > 320) {
                  setState(() => error = 'Enter 170–320 °C');
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(unload ? 'Unload' : 'Load'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && printer.connected && !printer.busy && idle) {
      await printer.control({
        'action': unload ? 'amsUnload' : 'amsLoad',
        'ams': tray['ams'],
        'slot': tray['tray'],
        'temperature': int.parse(temperature.text),
        'current': (printer.telemetry['nozzle_temper'] as num?)?.round() ?? 0,
        'extruder': ?extruder,
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    temperature.dispose();
  }

  Future<void> settings(BuildContext context, int ams) async {
    bool startup = false, insertion = true, remaining = true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('AMS ${ams + 1} · Reader settings'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('These settings will be sent to the printer.'),
                CheckboxListTile(
                  title: const Text('Read at startup'),
                  value: startup,
                  onChanged: (v) => setState(() => startup = v!),
                ),
                CheckboxListTile(
                  title: const Text('Read on insertion'),
                  value: insertion,
                  onChanged: (v) => setState(() => insertion = v!),
                ),
                CheckboxListTile(
                  title: const Text('Estimate remaining filament'),
                  value: remaining,
                  onChanged: (v) => setState(() => remaining = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && printer.connected && idle) {
      await printer.control({
        'action': 'amsSettings',
        'ams': ams,
        'startup': startup,
        'insertion': insertion,
        'remaining': remaining,
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (printer.trays.isEmpty)
        const Text('No AMS data received from the printer yet.'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tray in printer.trays)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${tray['label']} · ${tray['tray_type'] ?? 'Empty / unknown'}',
                    ),
                    if (tray['remain'] != null)
                      Text('${tray['remain']} % remaining'),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed:
                              printer.busy || !idle || (tray['ams'] as int) > 15
                              ? null
                              : () => change(context, tray, false),
                          child: const Text('Load'),
                        ),
                        TextButton(
                          onPressed:
                              printer.busy || !idle || (tray['ams'] as int) > 15
                              ? null
                              : () => change(context, tray, true),
                          child: const Text('Unload'),
                        ),
                        TextButton(
                          onPressed:
                              printer.busy || !idle || (tray['ams'] as int) > 15
                              ? null
                              : () => printer.control({
                                  'action': 'amsRfid',
                                  'ams': tray['ams'],
                                  'slot': tray['tray'],
                                }),
                          child: const Text('Read RFID'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      if (printer.trays.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final ams
                in printer.trays
                    .map((t) => t['ams'] as int)
                    .toSet()
                    .where((id) => id <= 15))
              TextButton(
                onPressed: printer.busy || !idle
                    ? null
                    : () => settings(context, ams),
                child: Text('Configure AMS ${ams + 1}'),
              ),
            PopupMenuButton<bool>(
              enabled: !printer.busy,
              tooltip: 'Automatic spool switching',
              onSelected: (v) =>
                  printer.control({'action': 'amsBackup', 'enabled': v}),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: true,
                  child: Text('Enable spool switching'),
                ),
                PopupMenuItem(
                  value: false,
                  child: Text('Disable spool switching'),
                ),
              ],
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Automatic spool switching'),
              ),
            ),
            for (final pair in [
              ('pause', 'Pause AMS'),
              ('resume', 'Resume AMS'),
              ('abort', 'Cancel AMS operation'),
            ])
              TextButton(
                onPressed: printer.busy
                    ? null
                    : () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(pair.$2),
                            content: const Text(
                              'Apply to the current AMS operation?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Back'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Apply'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && printer.connected) {
                          await printer.control({
                            'action': 'amsControl',
                            'value': pair.$1,
                          });
                        }
                      },
                child: Text(pair.$2),
              ),
          ],
        ),
      AmsDryingPanel(printer: printer),
      if (printer.state['lastCommand'] case final Map reply)
        Text(
          'Printer response: ${reply['command'] ?? ''} · ${reply['result'] ?? ''} ${reply['reason'] ?? ''}',
        ),
    ],
  );
}
