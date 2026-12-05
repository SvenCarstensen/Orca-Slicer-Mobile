import 'package:flutter/material.dart';
import 'printer_picker.dart';
import 'studio_controller.dart';

const orcaAccent = Color(0xff009688),
    panelColor = Color(0xff2e2f34),
    lineColor = Color(0xff45464c);

class SettingsPanel extends StatefulWidget {
  final StudioController controller;
  const SettingsPanel({super.key, required this.controller});
  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  String category = 'Quality', query = '';
  bool advanced = true, objectMode = false;
  StudioController get c => widget.controller;
  static const tabs = [
    'Quality',
    'Strength',
    'Speed',
    'Supports',
    'Other',
    'Filament',
    'Printer',
  ];
  String _category(Map<String, dynamic> f) {
    final k = f['key'] as String, cat = (f['category'] as String).toLowerCase();
    if (k.contains('gcode') ||
        k.startsWith('printer') ||
        k.startsWith('machine') ||
        k.contains('printable') ||
        k.contains('bed_type')) {
      return 'Printer';
    }
    if (k.startsWith('filament') ||
        k.contains('temperature') ||
        k.endsWith('_temp') ||
        k.startsWith('nozzle_temperature')) {
      return 'Filament';
    }
    if (k.startsWith('support') ||
        k == 'enable_support' ||
        cat.contains('support')) {
      return 'Supports';
    }
    if (k.contains('speed') || k.contains('accel') || cat.contains('speed')) {
      return 'Speed';
    }
    if (k.contains('infill') ||
        k.contains('wall_loops') ||
        k.contains('shell') ||
        cat.contains('strength')) {
      return 'Strength';
    }
    if (k.contains('layer') ||
        k.contains('seam') ||
        k.contains('line_width') ||
        cat.contains('quality') ||
        k.contains('precision')) {
      return 'Quality';
    }
    return 'Other';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = c.fields
        .where(
          (f) =>
              f['key'] != 'extruder' &&
              (advanced || (f['mode'] as int) == 0) &&
              (query.isNotEmpty
                  ? '${f['label']} ${f['key']} ${f['tooltip']}'
                        .toLowerCase()
                        .contains(query.toLowerCase())
                  : _category(f) == category),
        )
        .toList();
    const order = [
      'layer_height',
      'initial_layer_print_height',
      'line_width',
      'outer_wall_line_width',
      'inner_wall_line_width',
      'seam_position',
      'wall_loops',
      'top_shell_layers',
      'bottom_shell_layers',
      'sparse_infill_density',
      'sparse_infill_pattern',
      'enable_support',
      'support_type',
      'support_style',
    ];
    int rank(Map<String, dynamic> f) {
      final i = order.indexOf(f['key'] as String);
      return i < 0 ? 1000 : i;
    }

    filtered.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r == 0
          ? (a['label'] as String).compareTo(b['label'] as String)
          : r;
    });
    return ColoredBox(
      color: panelColor,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                _heading('Printer', Icons.print_outlined),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: OutlinedButton(
                    onPressed: c.busy
                        ? null
                        : () async {
                            final selected = await showPrinterPicker(
                              context,
                              c.printer,
                            );
                            if (selected != null) {
                              await c.changePrinter(selected);
                            }
                          },
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.printer.presetName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const Icon(Icons.unfold_more),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    '${c.printer.bed.toInt()} × ${c.printer.depth.toInt()} × ${c.printer.height.toInt()} mm · Extruders: ${c.printer.extruders}',
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                ),
                _heading('Project filaments', Icons.adjust),
                for (var slot = 0; slot < c.filamentNames.length; slot++)
                  _preset(
                    '${slot + 1} · ${c.filamentNames[slot]}',
                    c.filaments,
                    true,
                    slot: slot,
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    children: [
                      TextButton.icon(
                        onPressed: c.busy || c.filamentNames.length >= 16
                            ? null
                            : () => _selectPreset(
                                c.filaments,
                                true,
                                slot: c.filamentNames.length,
                              ),
                        icon: const Icon(Icons.add),
                        label: const Text('Filament'),
                      ),
                      if (c.filamentNames.length > 1)
                        IconButton(
                          tooltip: 'Remove last filament',
                          onPressed: c.busy ? null : c.removeLastFilament,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                    ],
                  ),
                ),
                _heading('Process', Icons.tune),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceChip(
                        label: const Text('Global'),
                        selected: !objectMode,
                        onSelected: (_) => setState(() => objectMode = false),
                      ),
                      ChoiceChip(
                        label: const Text('Object'),
                        selected: objectMode,
                        onSelected: c.selection == null
                            ? null
                            : (_) => setState(() => objectMode = true),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Advanced',
                            style: TextStyle(fontSize: 10),
                          ),
                          Switch(
                            value: advanced,
                            onChanged: (v) => setState(() => advanced = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (objectMode && c.selection != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      c.selection!.name,
                      style: const TextStyle(color: orcaAccent),
                    ),
                  ),
                _preset(
                  c.processName.isEmpty ? 'Select process' : c.processName,
                  c.processes,
                  false,
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search, size: 18),
                      hintText: 'Search settings',
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: tabs
                        .map(
                          (t) => InkWell(
                            onTap: () => setState(() => category = t),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: t == category
                                        ? orcaAccent
                                        : Colors.transparent,
                                    width: 3,
                                  ),
                                ),
                              ),
                              child: Text(
                                t,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: t == category
                                      ? Colors.white
                                      : Colors.white60,
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      c.fields.isEmpty
                          ? 'Loading presets …'
                          : 'No matching settings.',
                    ),
                  ),
                for (final field in filtered) _field(field),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: lineColor)),
            ),
            child: Row(
              children: [
                const Icon(Icons.tune, size: 15, color: Colors.white54),
                const SizedBox(width: 8),
                Text(
                  '${c.fields.length} engine settings',
                  style: const TextStyle(fontSize: 10, color: Colors.white54),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heading(String label, IconData icon) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    color: const Color(0xff393a40),
    child: Row(
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 9),
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ],
    ),
  );
  Widget _preset(
    String label,
    List<Map<String, dynamic>> entries,
    bool filament, {
    int slot = 0,
  }) => Padding(
    padding: const EdgeInsets.all(12),
    child: OutlinedButton(
      onPressed: c.busy || entries.isEmpty
          ? null
          : () => _selectPreset(entries, filament, slot: slot),
      child: Row(
        children: [
          if (filament) ...[
            const Icon(Icons.circle, color: orcaAccent, size: 16),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const Icon(Icons.expand_more, size: 17),
          IconButton(
            tooltip: filament ? 'Save filament preset' : 'Save process preset',
            icon: const Icon(Icons.save_outlined, size: 18),
            onPressed: c.busy ? null : () => _savePreset(filament, slot),
          ),
        ],
      ),
    ),
  );
  Future<void> _savePreset(bool filament, int slot) async {
    final controller = TextEditingController(
      text:
          '${filament ? c.filamentNames[slot] : c.processName} · Custom preset',
    );
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(filament ? 'Save filament preset' : 'Save process preset'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Name',
              helperText:
                  'Using the same name replaces the custom preset for this printer.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final name = controller.text;
    // Let the closing route release its focused field before disposing it.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (apply == true && mounted) {
      await c.saveUserPreset(name, filament: filament, slot: slot);
    }
  }

  Future<void> _selectPreset(
    List<Map<String, dynamic>> entries,
    bool filament, {
    int slot = 0,
  }) async {
    String search = '';
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(filament ? 'Filament preset' : 'Process preset'),
          content: SizedBox(
            width: 580,
            height: 470,
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search presets',
                  ),
                  onChanged: (v) => set(() => search = v),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    children: entries
                        .where(
                          (e) => (e['name'] as String).toLowerCase().contains(
                            search.toLowerCase(),
                          ),
                        )
                        .map(
                          (e) => ListTile(
                            title: Text(e['name'] as String),
                            subtitle: e['user'] == true
                                ? const Text('Custom preset · On this iPad')
                                : null,
                            trailing: e['user'] == true
                                ? IconButton(
                                    tooltip: 'Delete custom preset',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () async {
                                      final remove = await showDialog<bool>(
                                        context: ctx,
                                        builder: (dialog) => AlertDialog(
                                          title: const Text(
                                            'Delete user preset?',
                                          ),
                                          content: Text(e['name'] as String),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialog),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialog, true),
                                              child: const Text('Delete'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (remove != true) return;
                                      await c.deleteUserPreset(
                                        e['id'] as String,
                                      );
                                      if (ctx.mounted &&
                                          !c.userPresets.any(
                                            (p) => p['id'] == e['id'],
                                          )) {
                                        set(() => entries.remove(e));
                                      }
                                    },
                                  )
                                : null,
                            onTap: () => Navigator.pop(ctx, e),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
    if (selected != null) {
      if (filament) {
        await c.setFilament(selected, slot);
      } else {
        await c.choosePreset(selected, false);
      }
    }
  }

  Widget _field(Map<String, dynamic> f) {
    final key = f['key'] as String,
        value = c.setting(key, perObject: objectMode),
        type = f['type'] as int;
    final modified = objectMode
        ? c.selection?.overrides.containsKey(key) ?? false
        : c.overrides.containsKey(key);
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xff393a40))),
      ),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: f['tooltip'] as String,
              child: Text(
                f['label'] as String,
                style: TextStyle(
                  fontSize: 12,
                  color: modified ? const Color(0xffffbd62) : Colors.white70,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (type == 8)
            Switch(
              value: value == '1',
              onChanged: c.busy || f['readonly'] == true
                  ? null
                  : (v) =>
                        c.setSetting(key, v ? '1' : '0', perObject: objectMode),
            )
          else
            SizedBox(
              width: 105,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 42),
                ),
                onPressed: c.busy || f['readonly'] == true
                    ? null
                    : () => _edit(f, value),
                child: Text(
                  value.replaceAll('\n', ' ↵ '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          SizedBox(
            width: 28,
            child: modified
                ? IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: 'Reset to preset value',
                    onPressed: () => c.resetSetting(key, perObject: objectMode),
                    icon: const Icon(Icons.undo, size: 15),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _edit(Map<String, dynamic> f, String value) async {
    final controller = TextEditingController(text: value);
    String? validation;
    final choices = (f['enumValues'] as List).cast<String>();
    final type = f['type'] as int;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(f['label'] as String),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    f['tooltip'] as String,
                    style: const TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  const SizedBox(height: 18),
                  if (type == 9 && choices.contains(controller.text))
                    DropdownButtonFormField<String>(
                      initialValue: controller.text,
                      isExpanded: true,
                      items: choices
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text(v, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => controller.text = v!,
                    )
                  else
                    TextField(
                      controller: controller,
                      autofocus: true,
                      minLines: f['multiline'] == true ? 5 : 1,
                      maxLines: f['multiline'] == true ? 12 : 1,
                      decoration: InputDecoration(
                        labelText: f['unit'] as String,
                        errorText: validation,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    f['key'] as String,
                    style: const TextStyle(fontSize: 10, color: Colors.white38),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if ([1, 2, 4, 5].contains(type)) {
                  final number = double.tryParse(
                    controller.text.replaceAll('%', ''),
                  );
                  if (number == null ||
                      !number.isFinite ||
                      (f['min'] != null && number < (f['min'] as num)) ||
                      (f['max'] != null && number > (f['max'] as num))) {
                    set(() => validation = 'Value is outside the valid range');
                    return;
                  }
                }
                Navigator.pop(ctx, controller.text);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      c.setSetting(f['key'] as String, result, perObject: objectMode);
    }
    controller.dispose();
  }
}
