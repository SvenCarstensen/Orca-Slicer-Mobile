import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../domain/print_settings.dart';
import '../../platform/model_viewport.dart';
import 'plate_controller.dart';

const ink = Color(0xff182c24),
    muted = Color(0xff718078),
    green = Color(0xff087f5b);

class PlateScreen extends StatefulWidget {
  const PlateScreen({super.key});
  @override
  State<PlateScreen> createState() => _PlateScreenState();
}

class _PlateScreenState extends State<PlateScreen> {
  final controller = PlateController();
  int cameraReset = 0;
  @override
  void initState() {
    super.initState();
    if (const bool.fromEnvironment('DEMO')) controller.demo();
  }

  @override
  void dispose() {
    controller.cancel();
    controller.dispose();
    super.dispose();
  }

  Future<void> _share(String path) async {
    try {
      final box = context.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          sharePositionOrigin:
              box.localToGlobal(const Offset(40, 40)) & const Size(100, 50),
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

  void _settingsSheet() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _settings(),
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            if (controller.error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Material(
                  color: const Color(0xffffe8dd),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Color(0xffa43a18),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(controller.error!)),
                        IconButton(
                          onPressed: controller.dismissError,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, size) {
                  final wide = size.maxWidth >= 900;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Row(
                      children: [
                        if (wide) SizedBox(width: 300, child: _settings()),
                        if (wide) const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(child: _canvas()),
                              const SizedBox(height: 14),
                              _actionBar(!wide),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(26, 16, 24, 20),
    child: Row(
      children: [
        Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: ink,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(
            Icons.layers_outlined,
            color: Color(0xffa6edbb),
            size: 28,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Text(
            'Bambu Studio for iPad',
            maxLines: 2,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -.7,
              color: ink,
            ),
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          tooltip: 'Über Bambu Studio for iPad',
          onPressed: () => showAboutDialog(
            context: context,
            applicationName: 'Bambu Studio for iPad',
            applicationVersion: '0.1 · Community-Version',
            applicationLegalese:
                'Flutter · Bambu Studio / PrusaSlicer / Slic3r\nAGPL-3.0\nKein offizielles Produkt von Bambu Lab.',
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text(
                  'Diese erste Version verarbeitet eine STL-Datei mit PLA und einer 0,4-mm-Düse. Druckdateien werden lokal erzeugt. Direkte Druckeranbindung und AMS sind noch nicht enthalten.',
                ),
              ),
            ],
          ),
          icon: const Icon(Icons.info_outline, color: muted),
        ),
      ],
    ),
  );
  Widget _section(String eyebrow, String title, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          style: const TextStyle(
            color: ink,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 15),
        child,
      ],
    ),
  );
  Widget _settings() => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section(
          '01 / DRUCKER',
          'Deine Druckplatte',
          DropdownButtonFormField<PrinterProfile>(
            initialValue: controller.settings.printer,
            key: ValueKey(controller.settings.printer),
            isExpanded: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.print_outlined, size: 21),
            ),
            items: PrinterProfile.values
                .map(
                  (p) => DropdownMenuItem(
                    value: p,
                    child: Text(p.label, style: const TextStyle(fontSize: 13)),
                  ),
                )
                .toList(),
            onChanged: controller.busy
                ? null
                : (p) {
                    if (p != null) {
                      controller.updateSettings(
                        controller.settings.copyWith(printer: p),
                      );
                    }
                  },
          ),
        ),
        _section(
          '02 / MATERIAL',
          'Einfach. Solide. PLA.',
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xffdfe6df)),
            ),
            child: const Row(
              children: [
                CircleAvatar(
                  backgroundColor: Color(0xff8ad4a0),
                  radius: 17,
                  child: Icon(Icons.circle_outlined, color: green),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bambu PLA Basic',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        '0,4 mm Düse · Textured PEI',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _section(
          '03 / QUALITÄT',
          'Die richtige Schicht',
          Column(
            children: [
              SegmentedButton<double>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: .12,
                    label: Text('Fein\n0,12', textAlign: TextAlign.center),
                  ),
                  ButtonSegment(
                    value: .2,
                    label: Text('Standard\n0,20', textAlign: TextAlign.center),
                  ),
                  ButtonSegment(
                    value: .28,
                    label: Text('Schnell\n0,28', textAlign: TextAlign.center),
                  ),
                ],
                selected: {controller.settings.layerHeight},
                onSelectionChanged: controller.busy
                    ? null
                    : (s) => controller.updateSettings(
                        controller.settings.copyWith(layerHeight: s.first),
                      ),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11)),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Text('Fülldichte', style: TextStyle(fontSize: 13)),
                  const Spacer(),
                  Text(
                    '${controller.settings.infill} %',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: green,
                    ),
                  ),
                ],
              ),
              Slider(
                value: controller.settings.infill.toDouble(),
                min: 0,
                max: 100,
                divisions: 20,
                label: '${controller.settings.infill} %',
                onChanged: controller.busy
                    ? null
                    : (v) => controller.updateSettings(
                        controller.settings.copyWith(infill: v.round()),
                      ),
              ),
              Row(
                children: [
                  const Text('Wandlinien', style: TextStyle(fontSize: 13)),
                  const Spacer(),
                  IconButton(
                    onPressed: controller.busy || controller.settings.walls <= 1
                        ? null
                        : () => controller.updateSettings(
                            controller.settings.copyWith(
                              walls: controller.settings.walls - 1,
                            ),
                          ),
                    icon: const Icon(Icons.remove, size: 18),
                  ),
                  Text('${controller.settings.walls}'),
                  IconButton(
                    onPressed: controller.busy || controller.settings.walls >= 8
                        ? null
                        : () => controller.updateSettings(
                            controller.settings.copyWith(
                              walls: controller.settings.walls + 1,
                            ),
                          ),
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Stützstrukturen',
                  style: TextStyle(fontSize: 13),
                ),
                subtitle: const Text(
                  'Für überhängende Bereiche',
                  style: TextStyle(fontSize: 10, color: muted),
                ),
                value: controller.settings.supports,
                onChanged: controller.busy
                    ? null
                    : (v) => controller.updateSettings(
                        controller.settings.copyWith(supports: v),
                      ),
              ),
            ],
          ),
        ),
        if (controller.mesh != null)
          _section(
            '04 / MODELL',
            'Auf die Platte gebracht',
            Column(
              children: [
                Row(
                  children: [
                    const Text('Skalierung', style: TextStyle(fontSize: 13)),
                    const Spacer(),
                    Text(
                      '${(controller.scale * 100).round()} %',
                      style: const TextStyle(
                        color: green,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: controller.scale,
                  min: .1,
                  max: 3,
                  divisions: 58,
                  label: '${(controller.scale * 100).round()} %',
                  onChanged: controller.busy ? null : controller.setScale,
                ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: controller.busy ? null : controller.rotate,
                        icon: const Icon(Icons.rotate_right, size: 18),
                        label: Text('${controller.rotation.round()}°'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: controller.busy
                            ? null
                            : controller.resetTransform,
                        child: const Text(
                          'Zurücksetzen',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const Text(
          'COMMUNITY EDITION  /  0.1',
          style: TextStyle(fontSize: 9, letterSpacing: 1.4, color: muted),
        ),
      ],
    ),
  );
  Widget _canvas() => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: ColoredBox(
      color: const Color(0xff172421),
      child: Stack(
        children: [
          Positioned.fill(
            child: ModelViewport(
              mesh: controller.mesh,
              scale: controller.scale,
              rotation: controller.rotation,
              bed: controller.settings.printer.bed,
              revision: controller.meshRevision,
              cameraReset: cameraReset,
            ),
          ),
          Positioned(
            top: 24,
            left: 24,
            right: 72,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DRUCKPLATTE 01',
                  style: TextStyle(
                    color: Color(0xffb8c5bd),
                    fontSize: 10,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  controller.mesh?.name ?? 'Platz für deine nächste Idee.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 16,
            top: 16,
            child: IconButton.filledTonal(
              tooltip: 'Kamera zurücksetzen',
              onPressed: () => setState(() => cameraReset++),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xff2b3c35),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.center_focus_strong, size: 20),
            ),
          ),
          if (controller.mesh == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: const Color(0xff263c31),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Icon(
                        Icons.view_in_ar_outlined,
                        size: 46,
                        color: Color(0xff9ee3ad),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Vom Modell zum Druck.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.7,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Öffne eine STL-Datei und bereite sie direkt\nauf deinem iPad für den Druck vor.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xffa2b3a9),
                        height: 1.6,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 25),
                    FilledButton.icon(
                      onPressed: controller.busy
                          ? null
                          : controller.importModel,
                      icon: const Icon(Icons.add, size: 21),
                      label: const Text('Modell importieren'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: controller.busy ? null : controller.demo,
                      child: const Text(
                        'Mit Beispiel ausprobieren',
                        style: TextStyle(
                          color: Color(0xffb9d8c3),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (controller.mesh != null)
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xe6253730),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${controller.dimensions.map((v) => v.toStringAsFixed(1)).join(' × ')} mm   ·   ${controller.mesh!.triangleCount} Dreiecke',
                        style: const TextStyle(
                          color: Color(0xffd1e4d7),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Modell entfernen',
                    onPressed: controller.busy ? null : controller.remove,
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Color(0xffacc2b4),
                    ),
                  ),
                ],
              ),
            ),
          if (controller.mesh != null && !controller.fits)
            Positioned(
              top: 90,
              left: 24,
              right: 24,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xfffae0b0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Modell zu groß: Bitte verkleinern oder eine andere Druckplatte wählen.',
                  style: TextStyle(color: Color(0xff714400), fontSize: 12),
                ),
              ),
            ),
          if (controller.mesh == null)
            const Positioned(
              left: 24,
              bottom: 22,
              child: Text(
                'STL  ·  MILLIMETER  ·  OFFLINE',
                style: TextStyle(
                  color: Color(0xff738c7c),
                  fontSize: 9,
                  letterSpacing: 1.6,
                ),
              ),
            ),
        ],
      ),
    ),
  );
  Widget _actionBar(bool compact) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        if (controller.busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: LinearProgressIndicator(
              value: controller.progress > 0 ? controller.progress : null,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        Row(
          children: [
            if (compact)
              IconButton(
                tooltip: 'Druckeinstellungen',
                onPressed: _settingsSheet,
                icon: const Icon(Icons.tune, color: green),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    controller.status,
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    controller.output != null
                        ? 'G-Code · lokal gespeichert'
                        : '${controller.settings.printer.label} · PLA · ${controller.settings.layerHeight.toStringAsFixed(2)} mm',
                    style: const TextStyle(color: muted, fontSize: 10),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (controller.busy)
              OutlinedButton(
                onPressed: controller.cancel,
                child: const Text('Abbrechen'),
              )
            else if (controller.output != null)
              FilledButton.icon(
                onPressed: () => _share(controller.output!),
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('Exportieren'),
              )
            else
              FilledButton.icon(
                onPressed: controller.mesh != null && controller.fits
                    ? controller.slice
                    : null,
                icon: const Icon(Icons.layers_outlined, size: 19),
                label: const Text('Platte slicen'),
              ),
            if (!controller.busy && controller.mesh != null)
              PopupMenuButton<String>(
                tooltip: 'Modellaktionen',
                onSelected: (value) async {
                  if (value == 'import') await controller.importModel();
                  if (value == 'stl') {
                    await _share(await controller.exportModel());
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'import',
                    child: Text('Anderes Modell importieren'),
                  ),
                  const PopupMenuItem(
                    value: 'stl',
                    child: Text('Modell als STL exportieren'),
                  ),
                ],
              ),
          ],
        ),
      ],
    ),
  );
}
