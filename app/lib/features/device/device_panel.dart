import 'package:flutter/material.dart';
import '../../domain/print_settings.dart';
import '../studio/studio_controller.dart';
import '../studio/settings_panel.dart';

class DevicePanel extends StatefulWidget {
  final StudioController studio;
  const DevicePanel({super.key, required this.studio});
  @override
  State<DevicePanel> createState() => _DevicePanelState();
}

class _DevicePanelState extends State<DevicePanel> {
  final host = TextEditingController(),
      serial = TextEditingController(),
      code = TextEditingController();
  String? model;
  @override
  void dispose() {
    host.dispose();
    serial.dispose();
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.studio.network;
    return ListenableBuilder(
      listenable: c,
      builder: (_, _) {
        final p = c.telemetry;
        final running = [
          'RUNNING',
          'PAUSE',
          'PREPARE',
        ].contains(p['gcode_state']);
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                const Icon(Icons.print_outlined, color: studioGreen),
                const SizedBox(width: 12),
                const Text(
                  'Drucker',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Chip(
                  label: Text(switch (c.connection) {
                    'connected' => 'Verbunden',
                    'connecting' => 'Verbinden …',
                    'reconnecting' => 'Verbinde erneut …',
                    _ => 'Nicht verbunden',
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Direkte LAN-Verbindung · Open Bamboo Networking',
              style: TextStyle(color: Colors.white60),
            ),
            if (c.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  c.error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              ),
            if (!c.connected)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Drucker im selben Netzwerk verbinden',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Aktiviere am Drucker den LAN-Modus. Für Steuerung und Druckstart benötigt aktuelle Firmware zusätzlich den Entwicklermodus. IP-Adresse, Seriennummer und LAN-Zugriffscode findest du am Drucker.',
                      ),
                      const SizedBox(height: 18),
                      DropdownButtonFormField<String>(
                        initialValue: model ?? widget.studio.printer.label,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Druckermodell',
                        ),
                        items: PrinterProfile.values
                            .map((p) => p.label)
                            .toSet()
                            .map(
                              (p) => DropdownMenuItem(value: p, child: Text(p)),
                            )
                            .toList(),
                        onChanged: c.busy
                            ? null
                            : (v) => setState(() => model = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: host,
                        enabled: !c.busy,
                        autocorrect: false,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'IP-Adresse',
                          hintText: '192.168.1.100',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: serial,
                        enabled: !c.busy,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Seriennummer',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: code,
                        enabled: !c.busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'LAN-Zugriffscode',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: c.busy
                            ? null
                            : () async {
                                await c.connect(
                                  host: host.text,
                                  serial: serial.text,
                                  code: code.text,
                                  printer: model ?? widget.studio.printer.label,
                                );
                                code.clear();
                              },
                        icon: const Icon(Icons.link),
                        label: const Text('Verbinden'),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Der Zugriffscode wird nur für die aktuelle Verbindung im Arbeitsspeicher gehalten.',
                        style: TextStyle(fontSize: 11, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
              ),
            if (c.connected) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _metric(
                    'Status',
                    '${p['gcode_state'] ?? 'Warte auf Status'}',
                  ),
                  _metric(
                    'Fortschritt',
                    p['mc_percent'] == null ? '—' : '${p['mc_percent']} %',
                  ),
                  _metric(
                    'Düse',
                    p['nozzle_temper'] == null
                        ? '—'
                        : '${p['nozzle_temper']} / ${p['nozzle_target_temper'] ?? '—'} °C',
                  ),
                  _metric(
                    'Druckbett',
                    p['bed_temper'] == null
                        ? '—'
                        : '${p['bed_temper']} / ${p['bed_target_temper'] ?? '—'} °C',
                  ),
                  _metric(
                    'Restzeit',
                    p['mc_remaining_time'] == null
                        ? '—'
                        : '${p['mc_remaining_time']} min',
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: c.busy || !running
                        ? null
                        : () => c.command('pause'),
                    icon: const Icon(Icons.pause),
                    label: const Text('Pause'),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.busy || p['gcode_state'] != 'PAUSE'
                        ? null
                        : () => c.command('resume'),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Fortsetzen'),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.busy || !running ? null : () => _stop(),
                    icon: const Icon(Icons.stop),
                    label: const Text('Druck abbrechen'),
                  ),
                  TextButton(
                    onPressed: c.busy ? null : c.disconnect,
                    child: const Text('Trennen'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'AMS',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              if (c.trays.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Noch keine AMS-Daten vom Drucker empfangen.'),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tray in c.trays)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${tray['label']}'),
                            const SizedBox(height: 8),
                            Text('${tray['tray_type'] ?? 'Leer / unbekannt'}'),
                            if (tray['remain'] != null)
                              Text('${tray['remain']} % verbleibend'),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Aktuelle Druckplatte',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                widget.studio.printPackage == null
                    ? 'Slice zuerst eine Druckplatte unter „Vorbereiten“.'
                    : '${widget.studio.projectName} · ${widget.studio.printer.presetName}',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed:
                        c.busy || running || widget.studio.printPackage == null
                        ? null
                        : () => _send(true),
                    icon: const Icon(Icons.print),
                    label: const Text('Platte drucken'),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.busy || widget.studio.printPackage == null
                        ? null
                        : () => _send(false),
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Nur übertragen'),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.busy ? null : c.loadFiles,
                    icon: const Icon(Icons.folder_open),
                    label: const Text('Druckerdateien laden'),
                  ),
                ],
              ),
              if (c.files.isNotEmpty) ...[
                const SizedBox(height: 18),
                for (final file in c.files)
                  ListTile(
                    leading: Icon(
                      file['directory'] == true
                          ? Icons.folder
                          : Icons.insert_drive_file_outlined,
                    ),
                    title: Text(file['name'] as String),
                    subtitle: Text('${file['size']} Bytes'),
                  ),
              ],
            ],
            const SizedBox(height: 18),
            if (c.busy)
              LinearProgressIndicator(
                value: (c.state['progress'] as num?)?.toDouble(),
              ),
            const SizedBox(height: 8),
            Text(
              c.message,
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
            if (c.busy)
              TextButton(
                onPressed: c.cancel,
                child: const Text('Übertragung abbrechen'),
              ),
          ],
        );
      },
    );
  }

  Widget _metric(String label, String value) => SizedBox(
    width: 180,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white60)),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontSize: 18)),
          ],
        ),
      ),
    ),
  );
  Future<void> _stop() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Laufenden Druck abbrechen?'),
        content: const Text('Der Drucker beendet den laufenden Auftrag.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Zurück'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Druck abbrechen'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.studio.network.command('stop');
  }

  Future<void> _send(bool start) async {
    final studio = widget.studio, c = studio.network;
    if (c.model != studio.printer.label) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Das Druckprofil passt nicht zum verbundenen Druckermodell.',
          ),
        ),
      );
      return;
    }
    int? slot;
    bool leveling = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(start ? 'Druckauftrag senden' : 'Druckdatei übertragen'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${studio.printer.presetName}\n${studio.filamentName}\n${studio.processName}',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: -1,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Filamentquelle',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: -1,
                      child: Text('Externe Spule'),
                    ),
                    for (final t in c.trays)
                      DropdownMenuItem(
                        value: t['slot'] as int,
                        child: Text(
                          '${t['label']} · ${t['tray_type'] ?? 'Unbekannt'}',
                        ),
                      ),
                  ],
                  onChanged: (v) =>
                      set(() => slot = v == null || v < 0 ? null : v),
                ),
                if (start)
                  CheckboxListTile(
                    value: leveling,
                    onChanged: (v) => set(() => leveling = v ?? true),
                    title: const Text('Druckbett nivellieren'),
                    contentPadding: EdgeInsets.zero,
                  ),
                const SizedBox(height: 10),
                Text(
                  start
                      ? 'Druckbett freiräumen und passendes Filament einsetzen. Der Auftrag startet nach der Übertragung am verbundenen Drucker.'
                      : 'Die Datei wird gespeichert, ohne den Druck zu starten.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Zurück'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(start ? 'Druck starten' : 'Übertragen'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && studio.printPackage != null) {
      await c.sendPrint(
        studio.printPackage!,
        studio.projectName,
        start: start,
        amsSlot: slot,
        leveling: leveling,
      );
    }
  }
}
