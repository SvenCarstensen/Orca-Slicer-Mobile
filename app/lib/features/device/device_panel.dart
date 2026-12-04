import 'package:flutter/material.dart';
import 'camera_panel.dart';
import 'ams_controls.dart';
import 'device_controls.dart';
import 'cloud_panel.dart';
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
            CloudPanel(
              cloud: widget.studio.cloud,
              printerModel: widget.studio.printer.label,
              onPrint: widget.studio.printPackage == null || widget.studio.busy
                  ? null
                  : (device) => _sendCloud(device),
              onUseLan: (device) {
                serial.text = '${device['dev_id'] ?? ''}';
                code.text = '${device['access_code'] ?? ''}';
                setState(() {});
              },
            ),
            if (c.connected) ...[
              CameraPanel(printer: c),
              DeviceControls(printer: c),
            ],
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
              AmsControls(printer: c),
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
    final slots = List<int>.filled(studio.filamentNames.length, -1);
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
                  '${studio.printer.presetName}\n${studio.filamentNames.join('\n')}\n${studio.processName}',
                ),
                const SizedBox(height: 16),
                for (var filament = 0; filament < slots.length; filament++)
                  DropdownButtonFormField<int>(
                    initialValue: slots[filament],
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Filament ${filament + 1}: Quelle',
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
                    onChanged: (v) => set(() => slots[filament] = v ?? -1),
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
              onPressed: start && slots.length > 1 && slots.any((s) => s < 0)
                  ? null
                  : () => Navigator.pop(ctx, true),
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
        amsMapping: slots.every((s) => s < 0) ? <int>[] : slots,
        leveling: leveling,
      );
    }
  }

  Future<void> _sendCloud(Map<String, dynamic> device) async {
    final studio = widget.studio, cloud = studio.cloud;
    final path = studio.printPackage, profile = studio.printer;
    final name = studio.projectName, revision = studio.revision;
    if (path == null || cloud.printBlockReason(device, profile.label) != null) {
      return;
    }
    final filaments = List<String>.of(studio.filamentNames);
    final slots = List<int>.filled(filaments.length, -1),
        trays = cloud.trays('${device['dev_id']}');
    bool leveling = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Über Bambu Cloud drucken'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${device['name'] ?? device['dev_product_name']}\n${device['dev_id']}\n${profile.presetName}\n$name · ${studio.processName}',
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < slots.length; i++)
                    DropdownButtonFormField<int>(
                      initialValue: slots[i],
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Filament ${i + 1}: ${filaments[i]}',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: -1,
                          child: Text('Externe Spule'),
                        ),
                        for (final tray in trays)
                          DropdownMenuItem(
                            value: tray['slot'] as int,
                            child: Text(
                              '${tray['label']} · ${tray['tray_type'] ?? 'Unbekannt'}',
                            ),
                          ),
                      ],
                      onChanged: (v) => set(() => slots[i] = v ?? -1),
                    ),
                  CheckboxListTile(
                    value: leveling,
                    onChanged: (v) => set(() => leveling = v ?? true),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Druckbett nivellieren'),
                  ),
                  const Text(
                    'Das vollständige 3MF-Druckpaket wird in die Bambu-Cloud hochgeladen. Der ausgewählte Drucker erhält anschließend den Druckstart. Druckbett freiräumen und Filament sowie Düse prüfen.',
                  ),
                  if (slots.length > 1 && slots.any((s) => s < 0))
                    const Text(
                      'Ordne bei mehreren Filamenten jede Quelle einem AMS-Slot zu.',
                      style: TextStyle(color: Colors.orangeAccent),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Zurück'),
            ),
            FilledButton(
              onPressed: slots.length > 1 && slots.any((s) => s < 0)
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Hochladen und Druck starten'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    if (studio.printPackage != path ||
        studio.revision != revision ||
        studio.printer != profile ||
        studio.busy) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Das Projekt hat sich geändert. Bitte den Druckdialog erneut öffnen.',
          ),
        ),
      );
      return;
    }
    await cloud.sendPrint(
      path: path,
      name: name,
      device: device,
      printerModel: profile.label,
      amsMapping: slots.every((s) => s < 0) ? [] : slots,
      leveling: leveling,
      bedType: switch (studio.setting('curr_bed_type')) {
        'SuperTack Plate' => 'supertack_plate',
        'Cool Plate' => 'cool_plate',
        'Engineering Plate' => 'eng_plate',
        'High Temp Plate' => 'hot_plate',
        'Textured PEI Plate' => 'textured_plate',
        '3D Effect Plate' => '3d_effect_plate',
        _ => 'auto',
      },
    );
  }
}
