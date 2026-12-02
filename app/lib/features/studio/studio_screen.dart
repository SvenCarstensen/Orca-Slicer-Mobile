import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../platform/model_viewport.dart';
import 'studio_controller.dart';
import 'settings_panel.dart';
import 'toolpath_view.dart';
import '../device/device_panel.dart';

class StudioScreen extends StatefulWidget {
  final StudioController? controller;
  const StudioScreen({super.key, this.controller});
  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen>
    with WidgetsBindingObserver {
  late final c = widget.controller ?? StudioController();
  final scaffold = GlobalKey<ScaffoldState>();
  int cameraReset = 0;
  String camera = 'iso';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller == null) c.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) c.cloud.resume();
    if (state == AppLifecycleState.paused) {
      c.network.suspend();
      c.cloud.suspend();
    }
  }

  Future<void> share(String? path) async {
    if (path == null || !mounted) return;
    try {
      final box = context.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          sharePositionOrigin:
              box.localToGlobal(const Offset(20, 20)) & const Size(100, 50),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export fehlgeschlagen: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (_, _) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): c.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            c.redo,
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true):
            c.importModels,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () async =>
            share(await c.saveProject()),
        const SingleActivator(LogicalKeyboardKey.keyD, meta: true): c.duplicate,
        const SingleActivator(LogicalKeyboardKey.delete): c.remove,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: scaffold,
          drawer: Drawer(
            width: 340,
            child: SafeArea(child: SettingsPanel(controller: c)),
          ),
          body: SafeArea(
            child: Column(
              children: [
                _titlebar(),
                _navigation(),
                if (c.error != null)
                  Container(
                    width: double.infinity,
                    color: const Color(0xff6a382e),
                    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c.error!,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        IconButton(
                          onPressed: c.clearError,
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      final editing = c.selectedTab < 2,
                          wide = constraints.maxWidth >= 780;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (editing && wide)
                            SizedBox(
                              width: 310,
                              child: SettingsPanel(controller: c),
                            ),
                          if (editing && wide)
                            const VerticalDivider(width: 1, color: lineColor),
                          Expanded(
                            child: switch (c.selectedTab) {
                              0 => _prepare(!wide),
                              1 => ToolpathView(controller: c),
                              2 => _device(),
                              3 => _project(),
                              _ => _calibration(),
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
                _status(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  Widget _titlebar() => Container(
    height: 48,
    color: const Color(0xff24252a),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        PopupMenuButton<String>(
          tooltip: 'Datei',
          icon: const Icon(Icons.menu, size: 22),
          onSelected: (v) async {
            switch (v) {
              case 'new':
                c.newProject();
              case 'import':
                await c.importModels();
              case 'save':
                await share(await c.saveProject());
              case 'stl':
                await share(await c.exportStl());
              case 'gcode':
                await c.importGcode();
              case 'about':
                _about();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'new', child: Text('Neues Projekt')),
            const PopupMenuItem(
              value: 'import',
              child: Text('Modelle / 3MF öffnen …'),
            ),
            const PopupMenuItem(
              value: 'save',
              child: Text('Projekt als 3MF speichern …'),
            ),
            const PopupMenuItem(
              value: 'stl',
              child: Text('Platte als STL exportieren …'),
            ),
            const PopupMenuItem(value: 'gcode', child: Text('G-Code öffnen …')),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'about',
              child: Text('Über Bambu Studio for iPad'),
            ),
          ],
        ),
        const Icon(Icons.layers_outlined, size: 22, color: studioGreen),
        const SizedBox(width: 8),
        const Flexible(
          child: Text(
            'Bambu Studio for iPad',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        if (MediaQuery.sizeOf(context).width > 700) ...[
          const SizedBox(width: 24),
          Text(
            c.projectName,
            style: const TextStyle(fontSize: 12, color: Colors.white54),
          ),
        ],
        const Spacer(),
        IconButton(
          tooltip: 'Rückgängig',
          onPressed: c.canUndo ? c.undo : null,
          icon: const Icon(Icons.undo, size: 20),
        ),
        IconButton(
          tooltip: 'Wiederholen',
          onPressed: c.canRedo ? c.redo : null,
          icon: const Icon(Icons.redo, size: 20),
        ),
      ],
    ),
  );
  Widget _navigation() => Container(
    color: const Color(0xff292a2f),
    height: 56,
    child: Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (i, tab) in [
                  (Icons.view_in_ar, 'Vorbereiten'),
                  (Icons.layers_outlined, 'Vorschau'),
                  (Icons.print_outlined, 'Gerät'),
                  (Icons.folder_outlined, 'Projekt'),
                  (Icons.tune, 'Kalibrierung'),
                ].indexed)
                  InkWell(
                    onTap: () => c.setTab(i),
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      color: c.selectedTab == i
                          ? studioGreen
                          : Colors.transparent,
                      child: Row(
                        children: [
                          Icon(tab.$1, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            tab.$2,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 1080)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _sliceButtons(),
          ),
      ],
    ),
  );
  Widget _sliceButtons() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (c.slicing)
        OutlinedButton(onPressed: c.cancel, child: const Text('Abbrechen'))
      else
        FilledButton.icon(
          onPressed: c.busy || c.plateObjects.where((o) => o.printable).isEmpty
              ? null
              : c.slice,
          icon: const Icon(Icons.layers, size: 16),
          label: const Text('Platte slicen'),
        ),
      const SizedBox(width: 8),
      OutlinedButton.icon(
        onPressed: c.output != null && !c.busy
            ? () => share(c.printPackage ?? c.output)
            : null,
        icon: const Icon(Icons.ios_share, size: 16),
        label: const Text('Exportieren'),
      ),
    ],
  );
  Widget _prepare(bool narrow) => Column(
    children: [
      Container(
        height: 52,
        color: const Color(0xff38393f),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              if (narrow)
                _tool(
                  'Einstellungen',
                  Icons.tune,
                  () => scaffold.currentState!.openDrawer(),
                ),
              _tool(
                'Importieren',
                Icons.add_box_outlined,
                c.busy ? null : c.importModels,
              ),
              _tool(
                'Beispielwürfel',
                Icons.crop_square,
                c.busy ? null : c.demo,
              ),
              const SizedBox(width: 8),
              _tool(
                'Verschieben',
                Icons.open_with,
                c.selection == null || c.busy
                    ? null
                    : () => _transform('Verschieben', c.selection!.position),
              ),
              _tool(
                'Drehen',
                Icons.rotate_right,
                c.selection == null || c.busy
                    ? null
                    : () => _transform('Drehen', c.selection!.rotation),
              ),
              _tool(
                'Skalieren',
                Icons.aspect_ratio,
                c.selection == null || c.busy
                    ? null
                    : () => _transform(
                        'Skalieren',
                        c.selection!.scale.map((v) => v * 100).toList(),
                      ),
              ),
              _tool(
                'Auf Druckplatte ablegen',
                Icons.vertical_align_bottom,
                c.selection == null || c.busy ? null : c.ground,
              ),
              _tool(
                'Spiegeln X',
                Icons.flip,
                c.selection == null || c.busy ? null : () => c.mirror(0),
              ),
              _tool(
                'Duplizieren',
                Icons.copy_all_outlined,
                c.selection == null || c.busy ? null : c.duplicate,
              ),
              _tool(
                'Automatisch anordnen',
                Icons.grid_view,
                c.busy ? null : c.arrange,
              ),
              _tool(
                'Löschen',
                Icons.delete_outline,
                c.selection == null || c.busy ? null : c.remove,
              ),
              PopupMenuButton<String>(
                tooltip: 'Modellwerkzeuge',
                icon: const Icon(Icons.handyman_outlined),
                enabled: !c.busy,
                onSelected: _geometry,
                itemBuilder: (_) => [
                  for (final entry in {
                    'cube': 'Quader hinzufügen',
                    'cylinder': 'Zylinder hinzufügen',
                    'sphere': 'Kugel hinzufügen',
                    'text': 'Text hinzufügen',
                    'cut': 'Schneiden',
                    'layers': 'Variable Schichthöhen',
                    'split': 'In Teile zerlegen',
                    'union': 'Vereinigung',
                    'difference': 'Differenz',
                    'intersection': 'Schnittmenge',
                  }.entries)
                    PopupMenuItem(
                      value: entry.key,
                      enabled:
                          [
                            'cube',
                            'cylinder',
                            'sphere',
                            'text',
                          ].contains(entry.key) ||
                          c.selection != null,
                      child: Text(entry.value),
                    ),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'Kamera',
                icon: const Icon(Icons.view_in_ar, size: 21),
                onSelected: (v) => setState(() {
                  camera = v;
                  cameraReset++;
                }),
                itemBuilder: (_) => [
                  for (final v in {
                    'iso': 'Isometrisch',
                    'top': 'Oben',
                    'front': 'Vorne',
                    'rear': 'Hinten',
                    'left': 'Links',
                    'right': 'Rechts',
                  }.entries)
                    PopupMenuItem(value: v.key, child: Text(v.value)),
                ],
              ),
            ],
          ),
        ),
      ),
      Expanded(
        child: Stack(
          children: [
            Positioned.fill(
              child: ModelViewport(
                mesh: c.renderedMesh,
                objects: c.viewportObjects,
                selectedId: c.selectedId,
                onSelect: c.select,
                scale: 1,
                rotation: 0,
                bed: c.printer.bed,
                depth: c.printer.depth,
                revision: c.revision,
                cameraReset: cameraReset,
                camera: camera,
              ),
            ),
            Positioned(
              left: 12,
              top: 12,
              right: 12,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < c.plates.length; i++)
                    InputChip(
                      avatar: const Icon(Icons.crop_square, size: 14),
                      label: Text(c.plates[i]),
                      selected: c.activePlate == i,
                      onSelected: c.busy ? null : (_) => c.selectPlate(i),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 15),
                    label: const Text('Platte'),
                    onPressed: c.busy ? null : c.addPlate,
                  ),
                ],
              ),
            ),
            if (c.plateObjects.isEmpty)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xe628292e),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.view_in_ar,
                        size: 42,
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 14),
                      const Text('Modelle zur Druckplatte hinzufügen'),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: c.busy ? null : c.importModels,
                        icon: const Icon(Icons.add),
                        label: const Text('Modell importieren'),
                      ),
                      TextButton(
                        onPressed: c.busy ? null : c.demo,
                        child: const Text('Mit Beispiel ausprobieren'),
                      ),
                    ],
                  ),
                ),
              ),
            if (c.plateObjects.isNotEmpty)
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  width: 260,
                  constraints: const BoxConstraints(maxHeight: 230),
                  decoration: BoxDecoration(
                    color: const Color(0xee292a2f),
                    border: Border.all(color: lineColor),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'Objekte',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: c.plateObjects
                              .map(
                                (o) => Material(
                                  color: Colors.transparent,
                                  child: ListTile(
                                    dense: true,
                                    selected: c.selectedId == o.id,
                                    selectedTileColor: const Color(0xff25583b),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    leading: Checkbox(
                                      value: o.printable,
                                      onChanged: c.busy
                                          ? null
                                          : (v) {
                                              c.select(o.id);
                                              c.editObject(printable: v);
                                            },
                                    ),
                                    title: Text(
                                      o.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    onTap: () => c.select(o.id),
                                    onLongPress: () {
                                      c.select(o.id);
                                      _objectProperties();
                                    },
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(
              right: 12,
              bottom: 14,
              child: Text(
                '${c.printer.label}\n${c.printer.bed.toInt()} × ${c.printer.depth.toInt()} mm',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ),
          ],
        ),
      ),
    ],
  );
  Widget _tool(String title, IconData icon, VoidCallback? action) => Tooltip(
    message: title,
    child: IconButton(onPressed: action, icon: Icon(icon, size: 22)),
  );
  Future<void> _layerRanges() async {
    final object = c.selection;
    if (object == null) return;
    final text = TextEditingController(
      text: object.layerRanges.map((r) => r.join(';')).join('\n'),
    );
    String? error;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Variable Schichthöhen'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Eine Zeile pro Bereich: von Z; bis Z; Schichthöhe (mm). Außerhalb gilt die Prozesseinstellung. Leere Eingabe entfernt alle Bereiche.',
                ),
                TextField(
                  controller: text,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: '0;10;0.12\n10;30;0.20',
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final ranges = text.text
                      .split('\n')
                      .where((s) => s.trim().isNotEmpty)
                      .map(
                        (s) => s
                            .split(';')
                            .map(
                              (v) =>
                                  double.parse(v.trim().replaceAll(',', '.')),
                            )
                            .toList(),
                      )
                      .toList();
                  c.setLayerRanges(ranges);
                  Navigator.pop(ctx);
                } catch (e) {
                  set(
                    () => error =
                        'Bitte aufsteigende Bereiche und gültige Schichthöhen eingeben.',
                  );
                }
              },
              child: const Text('Anwenden'),
            ),
          ],
        ),
      ),
    );
    text.dispose();
  }

  Future<void> _geometry(String action) async {
    if (action == 'layers') {
      await _layerRanges();
      return;
    }
    final object = c.selection;
    if (action == 'split') {
      await c.geometryAction(action);
      return;
    }
    final boolean = ['union', 'difference', 'intersection'].contains(action);
    final choices = c.plateObjects.where((o) => o.id != object?.id).toList();
    if (boolean && choices.isEmpty) {
      c.error = 'Für diese Operation wird ein zweites Objekt benötigt.';
      c.notifyListeners();
      return;
    }
    final size = TextEditingController(text: '20'),
        height = TextEditingController(text: action == 'text' ? '2' : '20'),
        text = TextEditingController(text: 'Bambu Studio');
    final cut = TextEditingController(
      text: object == null
          ? '10'
          : ((object.bounds[2] + object.bounds[5]) / 2).toStringAsFixed(2),
    );
    String? other = choices.firstOrNull?.id, error;
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(
            {
              'cube': 'Quader',
              'sphere': 'Kugel',
              'cylinder': 'Zylinder',
              'text': 'Extrudierter Text',
              'cut': 'Horizontal schneiden',
              'union': 'Vereinigung',
              'difference': 'Ausgewähltes Objekt minus …',
              'intersection': 'Schnittmenge',
            }[action]!,
          ),
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (boolean)
                  DropdownButtonFormField<String>(
                    initialValue: other,
                    items: choices
                        .map(
                          (o) => DropdownMenuItem(
                            value: o.id,
                            child: Text(o.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => other = v,
                  ),
                if (action == 'text')
                  TextField(
                    controller: text,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Text'),
                  ),
                if (!boolean && action != 'cut') ...[
                  TextField(
                    controller: size,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: action == 'text'
                          ? 'Schriftgröße (mm)'
                          : 'Breite / Durchmesser (mm)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (action != 'sphere')
                    TextField(
                      controller: height,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Höhe / Extrusion (mm)',
                      ),
                    ),
                ],
                if (action == 'cut') ...[
                  TextField(
                    controller: cut,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Z der Schnittebene (mm)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Beide Teile bleiben erhalten. Anschließend auflegen und anordnen.',
                  ),
                ],
                if (error != null)
                  Text(
                    error!,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                double? parse(String s) =>
                    double.tryParse(s.replaceAll(',', '.'));
                if ([
                  size.text,
                  height.text,
                  cut.text,
                ].any((s) => parse(s) == null || !parse(s)!.isFinite)) {
                  set(() => error = 'Bitte gültige Zahlen eingeben.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Anwenden'),
            ),
          ],
        ),
      ),
    );
    if (apply == true) {
      await c.geometryAction(
        action,
        otherId: boolean ? other : null,
        size: double.parse(size.text.replaceAll(',', '.')),
        height: double.parse(height.text.replaceAll(',', '.')),
        z: double.parse(cut.text.replaceAll(',', '.')),
        text: text.text,
      );
    }
    size.dispose();
    height.dispose();
    cut.dispose();
    text.dispose();
  }

  Future<void> _transform(String title, List<double> original) async {
    final controllers = original
        .map((v) => TextEditingController(text: v.toStringAsFixed(2)))
        .toList();
    String? error;
    final result = await showDialog<List<double>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 370,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: controllers[i],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            '${['X', 'Y', 'Z'][i]} ${title == 'Skalieren'
                                ? '%'
                                : title == 'Drehen'
                                ? '°'
                                : 'mm'}',
                      ),
                    ),
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.orange)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                final values = controllers
                    .map((v) => double.tryParse(v.text.replaceAll(',', '.')))
                    .toList();
                if (values.any(
                  (v) =>
                      v == null ||
                      !v.isFinite ||
                      v.abs() > 100000 ||
                      (title == 'Skalieren' && v.abs() < .01),
                )) {
                  set(() => error = 'Bitte gültige Werte eingeben.');
                  return;
                }
                Navigator.pop(ctx, values.cast<double>());
              },
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      if (title == 'Verschieben') {
        c.editObject(position: result);
      } else if (title == 'Drehen') {
        c.editObject(rotation: result);
      } else {
        c.editObject(scale: result.map((v) => v / 100).toList());
      }
    }
    for (final controller in controllers) {
      controller.dispose();
    }
  }

  Future<void> _objectProperties() async {
    final object = c.selection;
    if (object == null) return;
    final name = TextEditingController(text: object.name);
    var plate = object.plate;
    var filament = object.filament;
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Objekteigenschaften'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: plate,
                items: [
                  for (var i = 0; i < c.plates.length; i++)
                    DropdownMenuItem(value: i, child: Text(c.plates[i])),
                ],
                onChanged: (v) => plate = v!,
                decoration: const InputDecoration(labelText: 'Druckplatte'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: filament,
                decoration: const InputDecoration(labelText: 'Filament'),
                items: [
                  for (var i = 0; i < c.filamentNames.length; i++)
                    DropdownMenuItem(
                      value: i + 1,
                      child: Text(
                        '${i + 1} · ${c.filamentNames[i]}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                isExpanded: true,
                onChanged: (v) => filament = v!,
              ),

              const SizedBox(height: 16),
              Text(
                '${object.mesh.triangleCount} Dreiecke · ${object.mesh.dimensions.map((v) => v.toStringAsFixed(1)).join(' × ')} mm',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );
    if (save == true) {
      c.editObject(name: name.text, plate: plate, filament: filament);
    }
    name.dispose();
  }

  Widget _project() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Row(
        children: [
          const Icon(Icons.folder_outlined, color: studioGreen),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              c.projectName,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
          OutlinedButton.icon(
            onPressed: c.busy ? null : c.importModels,
            icon: const Icon(Icons.folder_open),
            label: const Text('Öffnen'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: c.busy || c.objects.isEmpty
                ? null
                : () async => share(await c.saveProject()),
            icon: const Icon(Icons.save_outlined),
            label: const Text('3MF speichern'),
          ),
        ],
      ),
      const SizedBox(height: 24),
      Text('${c.plates.length} Druckplatten · ${c.objects.length} Objekte'),
      const SizedBox(height: 16),
      for (var i = 0; i < c.plates.length; i++)
        Card(
          child: ExpansionTile(
            initiallyExpanded: true,
            title: Text(c.plates[i]),
            subtitle: Text(
              '${c.objects.where((o) => o.plate == i).length} Objekte',
            ),
            children: [
              for (final o in c.objects.where((o) => o.plate == i))
                ListTile(
                  leading: const Icon(Icons.view_in_ar),
                  title: Text(o.name),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () {
                    c.select(o.id);
                    _objectProperties();
                  },
                ),
              OverflowBar(
                children: [
                  TextButton(
                    onPressed: () {
                      c.selectPlate(i);
                      c.setTab(0);
                    },
                    child: const Text('Bearbeiten'),
                  ),
                  if (c.plates.length > 1)
                    TextButton(
                      onPressed: () {
                        c.selectPlate(i);
                        c.removePlate();
                      },
                      child: const Text('Platte entfernen'),
                    ),
                ],
              ),
            ],
          ),
        ),
      OutlinedButton.icon(
        onPressed: c.busy ? null : c.addPlate,
        icon: const Icon(Icons.add),
        label: const Text('Druckplatte hinzufügen'),
      ),
    ],
  );
  Widget _device() => DevicePanel(studio: c);
  Widget _calibration() => ListView(
    padding: const EdgeInsets.all(28),
    children: [
      const Text(
        'Kalibrierung',
        style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 20),
      Card(
        child: ListTile(
          leading: const Icon(Icons.straighten, color: studioGreen),
          title: const Text('Maßhaltigkeit'),
          subtitle: const Text(
            '30-mm-Würfel hinzufügen und mit dem gewählten Druckprofil slicen.',
          ),
          trailing: FilledButton(
            onPressed: c.busy
                ? null
                : () {
                    c.demo();
                    c.setTab(0);
                  },
            child: const Text('Modell hinzufügen'),
          ),
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'Noch nicht portiert: automatische Durchflussdynamik, Durchflussrate und die geräteabhängigen Kalibrierabläufe der Desktop-Version. Die erweiterten Slicer-Einstellungen sind im Prozessbereich zugänglich.',
        style: TextStyle(color: Colors.white60),
      ),
    ],
  );
  Widget _status() => Container(
    decoration: const BoxDecoration(
      color: Color(0xff24252a),
      border: Border(top: BorderSide(color: lineColor)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Column(
      children: [
        if (c.busy)
          LinearProgressIndicator(
            value: c.slicing && c.progress > 0 ? c.progress : null,
            minHeight: 2,
          ),
        Row(
          children: [
            if (MediaQuery.sizeOf(context).width < 780 && c.selectedTab < 2)
              IconButton(
                tooltip: 'Einstellungen',
                onPressed: () => scaffold.currentState!.openDrawer(),
                icon: const Icon(Icons.tune),
              ),
            Expanded(
              child: Text(
                c.status,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
            if (MediaQuery.sizeOf(context).width < 1080) _sliceButtons(),
            if (MediaQuery.sizeOf(context).width >= 1080)
              Text(
                '${c.plateObjects.length} Objekte · Platte ${c.activePlate + 1}',
                style: const TextStyle(fontSize: 11, color: Colors.white38),
              ),
          ],
        ),
      ],
    ),
  );
  void _about() => showAboutDialog(
    context: context,
    applicationName: 'Bambu Studio for iPad',
    applicationVersion: '0.3 · Community-Version',
    applicationLegalese:
        'Bambu Studio / PrusaSlicer / Slic3r · AGPL-3.0\nKein offizielles Produkt von Bambu Lab.',
  );
}
