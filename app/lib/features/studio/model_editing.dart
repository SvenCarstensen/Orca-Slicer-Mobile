part of 'studio_screen.dart';

extension _ModelEditing on _StudioScreenState {
  Widget _paintBar() => ColoredBox(
    color: panelColor,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            const Icon(Icons.brush),
            const SizedBox(width: 12),
            DropdownButton<String>(
              value: c.paintTool,
              items: [
                for (final e in {
                  'material': 'Filament',
                  'support': 'Stützen',
                  'seam': 'Naht',
                  'fuzzy': 'Fuzzy Skin',
                }.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: c.busy
                  ? null
                  : (v) => c.configurePaint(tool: v, value: 1),
            ),
            const SizedBox(width: 16),
            DropdownButton<int>(
              value: c.paintValue.clamp(
                0,
                c.paintTool == 'material' ? c.filamentNames.length : 2,
              ),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Radierer')),
                if (c.paintTool == 'material')
                  for (var i = 1; i <= c.filamentNames.length; i++)
                    DropdownMenuItem(value: i, child: Text('Filament $i')),
                if (c.paintTool != 'material') ...[
                  const DropdownMenuItem(value: 1, child: Text('Erzwingen')),
                  const DropdownMenuItem(value: 2, child: Text('Verhindern')),
                ],
              ],
              onChanged: c.busy ? null : (v) => c.configurePaint(value: v),
            ),
            SizedBox(
              width: 180,
              child: Slider(
                value: c.brushRadius,
                min: .5,
                max: 30,
                onChanged: c.busy ? null : (v) => c.configurePaint(radius: v),
              ),
            ),
            Text('${c.brushRadius.toStringAsFixed(1)} mm'),
            const SizedBox(width: 16),
            const Text('Flächenpinsel · Zwei Finger: Ansicht'),
            const SizedBox(width: 12),
            TextButton(
              onPressed: c.selection == null || c.busy ? null : c.clearPaint,
              child: const Text('Bemalung löschen'),
            ),
            IconButton(
              tooltip: 'Bemalung beenden',
              onPressed: () => c.configurePaint(tool: 'none'),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _volumeDialog() async {
    final object = c.selection;
    if (object == null) return;
    final editing = object.parentId != null;
    var kind = editing ? object.volumeType : 'modifier', shape = 'cube';
    final size = TextEditingController(text: '10'),
        height = TextEditingController(text: '10');
    final infill = TextEditingController(
      text:
          object.overrides['sparse_infill_density']?.replaceAll('%', '') ??
          '50',
    );
    final walls = TextEditingController(
      text: object.overrides['wall_loops'] ?? '3',
    );
    String? error;
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(
            editing ? 'Zusatzvolumen bearbeiten' : 'Zusatzvolumen hinzufügen',
          ),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    items: [
                      for (final e in StudioController.volumeLabels.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) => set(() => kind = v!),
                  ),
                  if (!editing) ...[
                    DropdownButtonFormField<String>(
                      initialValue: shape,
                      items: [
                        for (final e in {
                          'cube': 'Quader',
                          'sphere': 'Kugel',
                          'cylinder': 'Zylinder',
                        }.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => set(() => shape = v!),
                    ),
                    TextField(
                      controller: size,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Breite / Durchmesser (mm)',
                      ),
                    ),
                    TextField(
                      controller: height,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Höhe (mm)'),
                    ),
                  ],
                  if (kind == 'modifier') ...[
                    TextField(
                      controller: infill,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Fülldichte (%)',
                      ),
                    ),
                    TextField(
                      controller: walls,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Wandlinien',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Text(
                    'Position, Drehung und Größe lassen sich anschließend mit den Modellgriffen verändern. Weitere lokale Einstellungen stehen unter „Objekt“.',
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.orange)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                final a = double.tryParse(size.text.replaceAll(',', '.')),
                    b = double.tryParse(height.text.replaceAll(',', '.')),
                    density = double.tryParse(infill.text.replaceAll(',', '.')),
                    count = int.tryParse(walls.text);
                if (a == null ||
                    b == null ||
                    !a.isFinite ||
                    !b.isFinite ||
                    a < .1 ||
                    b < .1 ||
                    a > 1000 ||
                    b > 1000 ||
                    (kind == 'modifier' &&
                        (density == null ||
                            !density.isFinite ||
                            density < 0 ||
                            density > 100 ||
                            count == null ||
                            count < 0 ||
                            count > 100))) {
                  set(() => error = 'Bitte gültige Werte eingeben.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    if (apply == true && mounted) {
      if (editing) {
        c.changeVolumeType(kind);
      } else {
        await c.addVolume(
          kind,
          shape: shape,
          size: double.parse(size.text.replaceAll(',', '.')),
          height: double.parse(height.text.replaceAll(',', '.')),
        );
      }
      if (c.error == null && kind == 'modifier') {
        c.setSetting(
          'sparse_infill_density',
          '${infill.text.replaceAll(',', '.')}%',
          perObject: true,
        );
        c.setSetting('wall_loops', walls.text, perObject: true);
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (final controller in [size, height, infill, walls]) {
      controller.dispose();
    }
  }

  Widget _cutBar() {
    final plane = c.cutPlane!;
    return Material(
      color: const Color(0xff30363b),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Schnittebene',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            ChoiceChip(
              label: const Text('Ebene verschieben'),
              selected: plane.tool == 'move',
              onSelected: c.busy ? null : (_) => c.setCutTool('move'),
            ),
            ChoiceChip(
              label: const Text('Ebene neigen'),
              selected: plane.tool == 'rotate',
              onSelected: c.busy ? null : (_) => c.setCutTool('rotate'),
            ),
            DropdownButton<String>(
              value: plane.connectorType,
              items: const [
                DropdownMenuItem(value: 'none', child: Text('Ohne Verbinder')),
                DropdownMenuItem(value: 'dowel', child: Text('Steckstifte')),
                DropdownMenuItem(
                  value: 'dovetail',
                  child: Text('Schwalbenschwanz'),
                ),
              ],
              onChanged: c.busy ? null : (v) => c.setCutConnectorType(v!),
            ),
            ChoiceChip(
              label: const Text('Verbinder positionieren'),
              selected: plane.tool == 'connector',
              onSelected: c.busy || plane.connectorType == 'none'
                  ? null
                  : (_) => c.setCutTool('connector'),
            ),
            if (plane.connectorType == 'dowel') ...[
              DropdownButton<int>(
                value: plane.activeConnector,
                items: [
                  for (var i = 0; i < plane.connectorPositions.length; i++)
                    DropdownMenuItem(value: i, child: Text('Stift ${i + 1}')),
                ],
                onChanged: c.busy ? null : (i) => c.selectCutConnector(i!),
              ),
              IconButton(
                tooltip: 'Steckstift hinzufügen',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: c.busy || plane.connectorPositions.length >= 16
                    ? null
                    : c.addCutConnector,
              ),
              IconButton(
                tooltip: 'Ausgewählten Steckstift entfernen',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: c.busy || plane.connectorPositions.length < 2
                    ? null
                    : c.removeCutConnector,
              ),
            ],
            TextButton.icon(
              onPressed: c.busy ? null : _advancedCutDialog,
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('Schnittoptionen'),
            ),
            IconButton(
              tooltip: 'Schnittebene zurücksetzen',
              onPressed: c.busy ? null : c.resetCutPlane,
              icon: const Icon(Icons.restart_alt),
            ),
            TextButton(
              onPressed: c.busy ? null : c.cancelCut,
              child: const Text('Abbrechen'),
            ),
            FilledButton.icon(
              onPressed:
                  c.busy || !plane.intersects || plane.connectorIssue != null
                  ? null
                  : c.applyCut,
              icon: const Icon(Icons.content_cut, size: 18),
              label: const Text('Schneiden'),
            ),
            Text(
              plane.connectorIssue ??
                  (!plane.intersects
                      ? 'Schnittebene außerhalb des Modells'
                      : plane.tool == 'connector'
                      ? 'Marker ziehen · U/V: Achsgriffe · ${plane.connectorType == 'dovetail' ? 'Orange: Richtung drehen' : 'Stift antippen zum Auswählen'}'
                      : 'Griffe direkt ziehen · Blau: obere Hälfte · Orange: untere Hälfte · Z ${plane.origin[2].toStringAsFixed(2)} mm'),
              style: TextStyle(
                fontSize: 12,
                color: plane.intersects && plane.connectorIssue == null
                    ? Colors.white70
                    : Colors.orangeAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _advancedCutDialog() async {
    final draft = c.cutPlane;
    if (draft == null) return;
    final options = draft.options;
    final angles = draft.angles;
    final connector = options['connectorType'] as String? ?? 'none';
    final values = [
      TextEditingController(text: draft.origin[2].toStringAsFixed(3)),
      TextEditingController(text: angles[0].toStringAsFixed(3)),
      TextEditingController(text: angles[1].toStringAsFixed(3)),
      TextEditingController(
        text:
            '${options[connector == 'dowel' ? 'connectorDiameter' : 'dovetailWidth'] ?? 4}',
      ),
      TextEditingController(
        text:
            '${options[connector == 'dowel' ? 'connectorDepth' : 'dovetailDepth'] ?? 4}',
      ),
      TextEditingController(text: '${options['connectorClearance'] ?? .2}'),
      TextEditingController(
        text: '${draft.connectorPositions[draft.activeConnector][0]}',
      ),
      TextEditingController(
        text: '${draft.connectorPositions[draft.activeConnector][1]}',
      ),
      TextEditingController(text: '${options['dovetailAngle'] ?? 60}'),
      TextEditingController(text: '${options['dovetailDirection'] ?? 0}'),
      TextEditingController(text: '${options['dovetailDepthClearance'] ?? .2}'),
      TextEditingController(text: draft.origin[0].toStringAsFixed(3)),
      TextEditingController(text: draft.origin[1].toStringAsFixed(3)),
    ];
    var lower = options['keepLower'] as bool? ?? true,
        upper = options['keepUpper'] as bool? ?? true,
        flat = options['layFlat'] as bool? ?? false;
    var connection = connector;
    String? error;
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Schnittoptionen'),
          content: SizedBox(
            width: 470,
            height: 520,
            child: ListView(
              children: [
                const Text(
                  'Position und Neigung der Vorschau. Die Griffe bewegen nur die Ebene; geschnitten wird anschließend auf der Druckplatte.',
                ),
                for (final i in [11, 12, 0, 1, 2])
                  TextField(
                    controller: values[i],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: InputDecoration(
                      labelText: {
                        0: 'Höhe der Ebene (mm)',
                        1: 'Neigung X (°)',
                        2: 'Neigung Y (°)',
                        11: 'Position X (mm)',
                        12: 'Position Y (mm)',
                      }[i],
                    ),
                  ),
                CheckboxListTile(
                  value: lower,
                  onChanged: (v) => set(() => lower = v!),
                  title: const Text('Untere Hälfte behalten'),
                ),
                CheckboxListTile(
                  value: upper,
                  onChanged: (v) => set(() => upper = v!),
                  title: const Text('Obere Hälfte behalten'),
                ),
                CheckboxListTile(
                  value: flat,
                  onChanged: (v) => set(() => flat = v!),
                  title: const Text('Auf Schnittflächen ablegen'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: connection,
                  decoration: const InputDecoration(labelText: 'Verbindung'),
                  items: const [
                    DropdownMenuItem(
                      value: 'none',
                      child: Text('Ohne Verbinder'),
                    ),
                    DropdownMenuItem(
                      value: 'dowel',
                      child: Text('Steckstift mit Passlöchern'),
                    ),
                    DropdownMenuItem(
                      value: 'dovetail',
                      child: Text('Schwalbenschwanz'),
                    ),
                  ],
                  onChanged: (v) => set(() => connection = v!),
                ),
                if (connection == 'dovetail')
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Durchgehende Schwalbenschwanzführung: Die Hälften werden seitlich ineinandergeschoben. Breite bezeichnet die schmale Seite, Höhe die gesamte Verzahnung.',
                    ),
                  ),
                if (connection == 'dowel')
                  Text(
                    'Position von Stift ${draft.activeConnector + 1}; weitere Stifte bleiben erhalten.',
                  ),
                if (connection != 'none')
                  for (final i in [
                    3,
                    4,
                    5,
                    6,
                    7,
                    if (connection == 'dovetail') ...[8, 9, 10],
                  ])
                    TextField(
                      controller: values[i],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: {
                          3: connection == 'dovetail'
                              ? 'Schmale Breite (mm)'
                              : 'Stiftdurchmesser (mm)',
                          4: connection == 'dovetail'
                              ? 'Verbindungshöhe (mm)'
                              : 'Einstecktiefe je Hälfte (mm)',
                          5: connection == 'dovetail'
                              ? 'Breitenspiel (mm)'
                              : 'Durchmesser-Spiel (mm)',
                          6: 'Verbinder X auf der Ebene (mm)',
                          7: 'Verbinder Y auf der Ebene (mm)',
                          8: 'Flankenwinkel (30–80°)',
                          9: 'Ausrichtung auf der Ebene (°)',
                          10: 'Tiefenspiel (mm)',
                        }[i],
                      ),
                    ),
                const Text(
                  'Nach dem Schnitt die Teile anordnen. Bemalung und Höhenkurven werden für die neue Geometrie zurückgesetzt; Rückgängig erhält das Original.',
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
                final parsed = values
                    .map((c) => double.tryParse(c.text.replaceAll(',', '.')))
                    .toList();
                if (parsed.any((v) => v == null || !v.isFinite) ||
                    (!lower && !upper) ||
                    (connection != 'none' && (!lower || !upper))) {
                  set(
                    () => error =
                        'Gültige Werte eingeben; Steckverbinder benötigen beide Hälften.',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    if (apply == true && mounted) {
      final v = values
              .map((c) => double.parse(c.text.replaceAll(',', '.')))
              .toList(),
          a = double.parse(values[1].text.replaceAll(',', '.')) * math.pi / 180,
          b = double.parse(values[2].text.replaceAll(',', '.')) * math.pi / 180;
      c.updateCutPlane(
        draft.id,
        draft.revision,
        draft.version,
        [v[11], v[12], v[0]],
        [math.sin(b) * math.cos(a), -math.sin(a), math.cos(b) * math.cos(a)],
        options: {
          ...draft.options,
          'keepLower': lower,
          'keepUpper': upper,
          'layFlat': flat,
          'connectorType': connection,
          if (connection == 'dowel') 'connectorDiameter': v[3],
          'dovetailWidth': v[3],
          'dovetailDepth': v[4],
          'dovetailAngle': v[8],
          'dovetailDirection': v[9],
          'dovetailDepthClearance': v[10],
          if (connection == 'dovetail') ...{
            'dovetailX': v[6],
            'dovetailY': v[7],
          },
          'connectorDepth': v[4],
          'connectorClearance': v[5],
          if (connection == 'dowel')
            'connectorPositions': [
              for (
                var i = 0;
                i <
                    (connector == 'dowel'
                        ? draft.connectorPositions.length
                        : 1);
                i++
              )
                if (i == (connector == 'dowel' ? draft.activeConnector : 0))
                  [v[6], v[7]]
                else
                  draft.connectorPositions[i],
            ],
        },
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (final controller in values) {
      controller.dispose();
    }
  }
}
