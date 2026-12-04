import 'package:flutter/material.dart';
import 'cloud_controller.dart';

class CloudPanel extends StatelessWidget {
  final CloudController cloud;
  final void Function(Map<String, dynamic>) onUseLan;
  final void Function(Map<String, dynamic>)? onPrint;
  final String printerModel;
  const CloudPanel({
    super.key,
    required this.cloud,
    required this.onUseLan,
    this.onPrint,
    this.printerModel = '',
  });
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cloud,
    builder: (_, _) => Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.cloud_outlined),
                SizedBox(width: 10),
                Text(
                  'Bambu Cloud',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Cloud-Druck einrichten'),
              subtitle: Text(
                cloud.signingReady
                    ? 'Slicer-Dateien lokal geprüft'
                    : 'Slicer-Zertifikat und Signaturschlüssel erforderlich',
              ),
              children: [
                const Text(
                  'Importiere zusammen slicer_cert.pem, slicer_key.pem und slicer_crl.pem. Die Dateien werden im Schlüsselbund dieses iPads gespeichert. Es werden keine Bambu-Slicer-Zugangsdaten mitgeliefert.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Die lokale Prüfung bestätigt Format und Schlüsselzuordnung. Ob Bambu das Zertifikat für Cloud-Druck akzeptiert, entscheidet der Cloud-Dienst beim Senden.',
                ),
                if (cloud.signingStatus['expires'] != null)
                  Text(
                    'Zertifikat gültig bis ${cloud.signingStatus['expires']}',
                  ),
                if (cloud.signingStatus['reason'] != null)
                  Text(
                    '${cloud.signingStatus['reason']}',
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                for (final warning
                    in cloud.signingStatus['warnings'] as List? ?? [])
                  Text(
                    '$warning',
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                Wrap(
                  spacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: cloud.busy ? null : cloud.importSigningFiles,
                      icon: const Icon(Icons.key),
                      label: const Text('Slicer-Dateien importieren'),
                    ),
                    TextButton(
                      onPressed: cloud.busy || cloud.signingStatus.isEmpty
                          ? null
                          : cloud.removeSigning,
                      child: const Text('Slicer-Dateien entfernen'),
                    ),
                  ],
                ),
              ],
            ),
            if (!cloud.loggedIn) ...[
              const Text(
                'Melde dich direkt bei Bambu Lab an. Die Sitzung wird im Schlüsselbund dieses iPads gespeichert.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<String>(
                    value: cloud.region,
                    items: const [
                      DropdownMenuItem(value: 'GLOBAL', child: Text('Global')),
                      DropdownMenuItem(value: 'CN', child: Text('China')),
                    ],
                    onChanged: cloud.busy
                        ? null
                        : (v) {
                            cloud.region = v!;
                            cloud.notifyListeners();
                          },
                  ),
                  FilledButton.icon(
                    onPressed: cloud.busy ? null : cloud.login,
                    icon: const Icon(Icons.login),
                    label: const Text('Bei Bambu Lab anmelden'),
                  ),
                ],
              ),
            ] else ...[
              Text(
                '${cloud.name} · ${cloud.connection == "connected" ? "Cloud verbunden" : "Cloud getrennt"}',
              ),
              Wrap(
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: cloud.busy ? null : cloud.refreshDevices,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Drucker laden'),
                  ),
                  TextButton(
                    onPressed: cloud.busy ? null : cloud.logout,
                    child: const Text('Abmelden'),
                  ),
                ],
              ),
              for (final device in cloud.devices)
                Builder(
                  builder: (_) {
                    final id = device['dev_id'] as String? ?? '';
                    final telemetry = cloud.telemetry(id);
                    final blocked = cloud.printBlockReason(
                      device,
                      printerModel,
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                device['online'] == true
                                    ? Icons.print
                                    : Icons.print_disabled,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '${device['name'] ?? device['dev_product_name'] ?? id}',
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${device['dev_product_name'] ?? ''} · $id\n${telemetry['gcode_state'] ?? (device['online'] == true ? 'Online' : 'Offline')} · ${telemetry['mc_percent'] ?? 0} % · Düse ${telemetry['nozzle_temper'] ?? '–'} °C',
                          ),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed:
                                    cloud.busy ||
                                        blocked != null ||
                                        onPrint == null
                                    ? null
                                    : () => onPrint!(device),
                                icon: const Icon(Icons.cloud_upload_outlined),
                                label: const Text('Über Cloud drucken'),
                              ),
                              TextButton(
                                onPressed: () => onUseLan(device),
                                child: const Text('LAN-Zugang übernehmen'),
                              ),
                            ],
                          ),
                          if (blocked != null || onPrint == null)
                            Text(
                              blocked ??
                                  'Slice zuerst eine Druckplatte unter „Vorbereiten“.',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ExpansionTile(
                title: const Text('Cloud-Druckverlauf'),
                onExpansionChanged: (open) {
                  if (open && !cloud.historyLoaded && !cloud.busy) {
                    cloud.loadHistory();
                  }
                },
                children: [
                  DropdownButton<String>(
                    value:
                        cloud.devices.any(
                          (d) => d['dev_id'] == cloud.historyDevice,
                        )
                        ? cloud.historyDevice
                        : '',
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Alle Drucker'),
                      ),
                      for (final d in cloud.devices)
                        DropdownMenuItem(
                          value: '${d['dev_id']}',
                          child: Text('${d['name'] ?? d['dev_id']}'),
                        ),
                    ],
                    onChanged: cloud.busy
                        ? null
                        : (v) => cloud.loadHistory(device: v),
                  ),
                  for (final task in cloud.history)
                    ListTile(
                      leading: Icon(
                        task['status'] == 2
                            ? Icons.check_circle_outline
                            : task['status'] == 3
                            ? Icons.error_outline
                            : Icons.print_outlined,
                      ),
                      title: Text(
                        '${task['title'] ?? task['designTitle'] ?? 'Druckauftrag'}',
                      ),
                      subtitle: Text(
                        '${task['deviceName'] ?? task['deviceId'] ?? ''} · ${task['startTime'] ?? ''}\n${switch (task['status']) {
                          1 => 'Druck läuft',
                          2 => 'Abgeschlossen',
                          3 => 'Fehlgeschlagen',
                          4 => 'Druck aktiv',
                          _ => 'Status ${task['status'] ?? 'unbekannt'}',
                        }}',
                      ),
                    ),
                  if (cloud.historyLoaded && cloud.history.isEmpty)
                    const Text('Keine Druckaufträge gefunden.'),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Vorherige Seite',
                        onPressed: cloud.busy || cloud.historyOffset == 0
                            ? null
                            : () => cloud.loadHistory(
                                offset: (cloud.historyOffset - 20).clamp(
                                  0,
                                  100000,
                                ),
                              ),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text(
                        '${cloud.historyOffset + (cloud.history.isEmpty ? 0 : 1)}–${cloud.historyOffset + cloud.history.length} von ${cloud.historyTotal}',
                      ),
                      IconButton(
                        tooltip: 'Nächste Seite',
                        onPressed:
                            cloud.busy ||
                                cloud.historyOffset + 20 >= cloud.historyTotal
                            ? null
                            : () => cloud.loadHistory(
                                offset: cloud.historyOffset + 20,
                              ),
                        icon: const Icon(Icons.chevron_right),
                      ),
                      TextButton(
                        onPressed: cloud.busy
                            ? null
                            : () => cloud.loadHistory(
                                offset: cloud.historyOffset,
                              ),
                        child: const Text('Aktualisieren'),
                      ),
                    ],
                  ),
                ],
              ),
              const Text(
                'Cloud-Druck überträgt die Druckdatei an Bambu. Das Livebild verwendet weiterhin die LAN-Verbindung.',
                style: TextStyle(color: Colors.white60),
              ),
            ],
            if (cloud.printing) ...[
              const SizedBox(height: 12),
              Text(cloud.transferLabel),
              LinearProgressIndicator(
                value: (cloud.transfer['progress'] as num?)?.toDouble(),
              ),
              TextButton(
                onPressed: cloud.cancelPrint,
                child: const Text('Übertragung abbrechen'),
              ),
            ] else if (cloud.busy)
              const LinearProgressIndicator(),
            if (!cloud.printing && cloud.pendingPrint != null) ...[
              const SizedBox(height: 12),
              Text(
                cloud.printMessage ??
                    'Letzten Cloud-Auftrag „${cloud.pendingPrint!['name']}“ am Drucker ${cloud.pendingPrint!['deviceId']} prüfen. Ein erneutes Senden kann einen weiteren Druck starten.',
              ),
              TextButton(
                onPressed: cloud.busy ? null : cloud.acknowledgePrint,
                child: const Text('Druckerstatus geprüft'),
              ),
            ],
            if (cloud.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  cloud.error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
