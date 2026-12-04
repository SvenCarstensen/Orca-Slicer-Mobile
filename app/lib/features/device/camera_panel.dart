import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'printer_controller.dart';

class CameraPanel extends StatefulWidget {
  final PrinterController printer;
  final bool fullscreen;
  const CameraPanel({
    super.key,
    required this.printer,
    this.fullscreen = false,
  });
  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> with WidgetsBindingObserver {
  bool playing = false;
  String mode = 'auto';
  int revision = 0;
  String? diagnostics;
  MethodChannel? channel;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> stopNative() async {
    try {
      await channel?.invokeMethod<void>('stop');
    } on MissingPluginException {
      // The platform view may already have been disposed by navigation.
    } on PlatformException {
      // Native disposal also stops the worker when the view is removed.
    }
  }

  void stop() {
    unawaited(stopNative());
    channel = null;
    if (mounted) setState(() => playing = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(stopNative());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.videocam_outlined),
              const SizedBox(width: 8),
              const Text('Kamera', style: TextStyle(fontSize: 18)),
              const Spacer(),
              IconButton(
                tooltip: widget.fullscreen ? 'Vollbild schließen' : 'Vollbild',
                icon: Icon(
                  widget.fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                onPressed: () async {
                  await stopNative();
                  if (!context.mounted) return;
                  stop();
                  if (widget.fullscreen) {
                    Navigator.pop(context);
                    return;
                  }
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        body: SafeArea(
                          child: ListView(
                            children: [
                              CameraPanel(
                                printer: widget.printer,
                                fullscreen: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              DropdownButton<String>(
                value: mode,
                items: const [
                  DropdownMenuItem(value: 'auto', child: Text('Automatisch')),
                  DropdownMenuItem(value: 'mjpeg', child: Text('MJPEG')),
                  DropdownMenuItem(
                    value: 'rtsps',
                    child: Text('RTSPS / H.264'),
                  ),
                ],
                onChanged: playing ? null : (v) => setState(() => mode = v!),
              ),
            ],
          ),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: playing && defaultTargetPlatform == TargetPlatform.iOS
                ? UiKitView(
                    key: ValueKey(revision),
                    viewType: 'plate_studio/camera',
                    creationParams: widget.printer.cameraParameters(mode),
                    creationParamsCodec: const StandardMessageCodec(),
                    onPlatformViewCreated: (id) =>
                        channel = MethodChannel('plate_studio/camera/$id'),
                  )
                : const ColoredBox(
                    color: Colors.black,
                    child: Center(
                      child: Icon(
                        Icons.videocam_off_outlined,
                        size: 48,
                        color: Colors.white38,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in [
                ('cameraRecord', 'Aufnahme'),
                ('cameraTimelapse', 'Zeitraffer'),
              ])
                PopupMenuButton<bool>(
                  enabled: widget.printer.connected && !widget.printer.busy,
                  tooltip: '${item.$2} am Drucker einstellen',
                  onSelected: (v) =>
                      widget.printer.control({'action': item.$1, 'enabled': v}),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: true,
                      child: Text('${item.$2} aktivieren'),
                    ),
                    PopupMenuItem(
                      value: false,
                      child: Text('${item.$2} deaktivieren'),
                    ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('${item.$2} am Drucker'),
                  ),
                ),
              TextButton(
                onPressed: !playing
                    ? null
                    : () async {
                        try {
                          final data = await channel
                              ?.invokeMapMethod<String, dynamic>('diagnostics');
                          if (mounted) {
                            setState(
                              () => diagnostics =
                                  '${data?['width'] ?? 0} × ${data?['height'] ?? 0} · ${data?['framesAccepted'] ?? 0} Bilder empfangen',
                            );
                          }
                        } on PlatformException {
                          if (mounted) {
                            setState(
                              () => diagnostics = 'Kamera nicht erreichbar.',
                            );
                          }
                        }
                      },
                child: const Text('Verbindungsinfo'),
              ),
            ],
          ),
          const Text(
            'Aufnahmen werden auf dem Drucker gespeichert. Verfügbarkeit und Zeitraffer hängen von Modell, Speicherkarte und Druckauftrag ab.',
            style: TextStyle(color: Colors.white60, fontSize: 12),
          ),
          if (diagnostics != null) Text(diagnostics!),
          Row(
            children: [
              FilledButton.icon(
                onPressed: !widget.printer.connected
                    ? null
                    : () => playing
                          ? stop()
                          : setState(() {
                              playing = true;
                              revision++;
                            }),
                icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                label: Text(playing ? 'Kamera stoppen' : 'Livebild starten'),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'LAN-Liveview muss am Drucker aktiviert sein.',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
