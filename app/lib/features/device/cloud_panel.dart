import 'package:flutter/material.dart';
import 'cloud_controller.dart';

class CloudPanel extends StatelessWidget {
  final CloudController cloud;
  final void Function(Map<String, dynamic>) onUseLan;
  const CloudPanel({super.key, required this.cloud, required this.onUseLan});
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
                    final report =
                        (cloud.state['devices'] as Map?)?[id] as Map?;
                    final telemetry = report?['print'] as Map? ?? {};
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        device['online'] == true
                            ? Icons.print
                            : Icons.print_disabled,
                      ),
                      title: Text(
                        '${device['name'] ?? device['dev_product_name'] ?? id}',
                      ),
                      subtitle: Text(
                        '$id · ${telemetry['gcode_state'] ?? (device['online'] == true ? 'Online' : 'Offline')}\n${telemetry['mc_percent'] ?? 0} % · Düse ${telemetry['nozzle_temper'] ?? '–'} °C',
                      ),
                      trailing: TextButton(
                        onPressed: () => onUseLan(device),
                        child: const Text('LAN-Zugang übernehmen'),
                      ),
                    );
                  },
                ),
              const Text(
                'Livebild und Druckstart verwenden hier die direkte LAN-Verbindung.',
                style: TextStyle(color: Colors.white60),
              ),
            ],
            if (cloud.busy) const LinearProgressIndicator(),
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
