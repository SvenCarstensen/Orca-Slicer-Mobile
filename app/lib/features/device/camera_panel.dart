import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'printer_controller.dart';

class CameraPanel extends StatefulWidget {
  final PrinterController printer;
  const CameraPanel({super.key, required this.printer});
  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> with WidgetsBindingObserver {
  bool playing = false;
  String mode = 'auto';
  int revision = 0;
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
          Row(
            children: [
              FilledButton.icon(
                onPressed: () => playing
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
