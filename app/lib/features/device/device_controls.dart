import 'package:flutter/material.dart';
import 'printer_controller.dart';

class DeviceControls extends StatefulWidget {
  final PrinterController printer;
  const DeviceControls({super.key, required this.printer});
  @override
  State<DeviceControls> createState() => _DeviceControlsState();
}

class _DeviceControlsState extends State<DeviceControls> {
  final nozzle = TextEditingController(text: '0'),
      bed = TextEditingController(text: '0');
  double fan = 0;
  int fanIndex = 1, speed = 2;
  @override
  void dispose() {
    nozzle.dispose();
    bed.dispose();
    super.dispose();
  }

  Future<void> heat(String heater, TextEditingController field) async {
    final value = int.tryParse(field.text);
    if (value == null || value < 0 || value > (heater == 'bed' ? 120 : 350)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid target temperature.')),
      );
      return;
    }
    await widget.printer.control({
      'action': 'temperature',
      'heater': heater,
      'value': value,
    });
  }

  Future<void> calibrate() async {
    final selected = <int>{2, 4};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Calibrate printer'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Clear the build plate. The selected routines will start on the connected printer.',
              ),
              for (final item in {
                2: 'Bed leveling',
                4: 'Vibration compensation',
                8: 'Motor noise calibration',
              }.entries)
                CheckboxListTile(
                  value: selected.contains(item.key),
                  title: Text(item.value),
                  onChanged: (v) => set(() {
                    v == true
                        ? selected.add(item.key)
                        : selected.remove(item.key);
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Start calibration'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await widget.printer.control({
        'action': 'calibration',
        'option': selected.fold<int>(0, (a, b) => a | b),
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.printer;
    final running = [
      'RUNNING',
      'PREPARE',
      'PAUSE',
    ].contains(c.telemetry['gcode_state']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Device controls',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: nozzle,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Nozzle (°C)'),
                  ),
                ),
                OutlinedButton(
                  onPressed: c.busy ? null : () => heat('nozzle', nozzle),
                  child: const Text('Set nozzle'),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: bed,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Bed (°C)'),
                  ),
                ),
                OutlinedButton(
                  onPressed: c.busy ? null : () => heat('bed', bed),
                  child: const Text('Set bed'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<int>(
                  value: fanIndex,
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('Part cooling fan')),
                    DropdownMenuItem(value: 2, child: Text('Auxiliary fan')),
                    DropdownMenuItem(value: 3, child: Text('Chamber fan')),
                  ],
                  onChanged: c.busy
                      ? null
                      : (v) => setState(() => fanIndex = v!),
                ),
                SizedBox(
                  width: 220,
                  child: Slider(
                    value: fan,
                    min: 0,
                    max: 100,
                    divisions: 10,
                    label: '${fan.round()} %',
                    onChanged: c.busy ? null : (v) => setState(() => fan = v),
                  ),
                ),
                OutlinedButton(
                  onPressed: c.busy
                      ? null
                      : () => c.control({
                          'action': 'fan',
                          'index': fanIndex,
                          'value': fan.round(),
                        }),
                  child: Text('Fan ${fan.round()} %'),
                ),
              ],
            ),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<int>(
                  value: speed,
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('Silent · 50 %')),
                    DropdownMenuItem(value: 2, child: Text('Standard · 100 %')),
                    DropdownMenuItem(value: 3, child: Text('Sport · 124 %')),
                    DropdownMenuItem(
                      value: 4,
                      child: Text('Ludicrous · 166 %'),
                    ),
                  ],
                  onChanged: c.busy ? null : (v) => setState(() => speed = v!),
                ),
                OutlinedButton(
                  onPressed: c.busy || !running
                      ? null
                      : () => c.control({'action': 'speed', 'value': speed}),
                  child: const Text('Set print speed'),
                ),
                OutlinedButton.icon(
                  onPressed: c.busy
                      ? null
                      : () => c.control({'action': 'light', 'enabled': true}),
                  icon: const Icon(Icons.light_mode),
                  label: const Text('Light on'),
                ),
                OutlinedButton(
                  onPressed: c.busy
                      ? null
                      : () => c.control({'action': 'light', 'enabled': false}),
                  child: const Text('Light off'),
                ),
                OutlinedButton.icon(
                  onPressed: c.busy || running ? null : calibrate,
                  icon: const Icon(Icons.tune),
                  label: const Text('Calibrate printer'),
                ),
              ],
            ),
            const Text(
              'Availability depends on the model and firmware. Check the response from your printer.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }
}
