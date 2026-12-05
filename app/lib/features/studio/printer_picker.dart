import 'package:flutter/material.dart';
import '../../domain/print_settings.dart';

/// The full Orca catalog stays searchable instead of creating a 1,200-row menu.
Future<PrinterProfile?> showPrinterPicker(
  BuildContext context,
  PrinterProfile selected,
) => showDialog<PrinterProfile>(
  context: context,
  builder: (_) => _PrinterPicker(selected: selected),
);

class _PrinterPicker extends StatefulWidget {
  final PrinterProfile selected;
  const _PrinterPicker({required this.selected});
  @override
  State<_PrinterPicker> createState() => _PrinterPickerState();
}

class _PrinterPickerState extends State<_PrinterPicker> {
  String query = '', vendor = 'All manufacturers';
  @override
  Widget build(BuildContext context) {
    final vendors = PrinterProfile.values.map((p) => p.vendor).toSet().toList()
      ..sort();
    final words = query.toLowerCase().trim().split(RegExp(r'\s+'));
    final matches = PrinterProfile.values
        .where(
          (p) =>
              (vendor == 'All manufacturers' || p.vendor == vendor) &&
              words.every(
                (word) =>
                    '${p.vendor} ${p.presetName}'.toLowerCase().contains(word),
              ),
        )
        .toList();
    return Dialog(
      child: SizedBox(
        width: 720,
        height: 640,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Select printer',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                '${PrinterProfile.values.length} printer and nozzle presets · OrcaSlicer 2.5.3 + Bambu additions',
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 16),
              TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Search printer or nozzle',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: vendor,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Manufacturer'),
                items: ['All manufacturers', ...vendors]
                    .map(
                      (v) => DropdownMenuItem(
                        value: v,
                        child: Text(v == 'BBL' ? 'Bambu Lab' : v),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => vendor = v!),
              ),
              const SizedBox(height: 12),
              Text('${matches.length} presets'),
              const Divider(),
              Expanded(
                child: matches.isEmpty
                    ? const Center(child: Text('No matching printers'))
                    : ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (_, i) {
                          final p = matches[i];
                          return ListTile(
                            selected: p == widget.selected,
                            leading: const Icon(Icons.print_outlined),
                            title: Text(p.presetName),
                            subtitle: Text(
                              '${p.vendor == 'BBL' ? 'Bambu Lab' : p.vendor} · ${p.bed.toStringAsFixed(0)} × ${p.depth.toStringAsFixed(0)} × ${p.height.toStringAsFixed(0)} mm · ${p.gcodeFlavor}',
                            ),
                            trailing: p == widget.selected
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(context, p),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
