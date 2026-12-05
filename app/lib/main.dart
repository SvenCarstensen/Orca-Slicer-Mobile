import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'features/studio/studio_screen.dart';
import 'features/studio/studio_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'OrcaSlicer / Bambu Studio / PrusaSlicer / Slic3r',
    ], await rootBundle.loadString('assets/licenses/OrcaSlicer-AGPL-3.0.txt'));
    yield LicenseEntryWithLineBreaks(
      ['Open Bamboo Networking — Alexey Cluster and contributors'],
      await rootBundle.loadString(
        'assets/licenses/OpenBambooNetworking-AGPL-3.0.txt',
      ),
    );
    yield LicenseEntryWithLineBreaks(
      ['OpenSSL / Eclipse Mosquitto / cJSON'],
      await rootBundle.loadString(
        'assets/licenses/Networking-Dependencies.txt',
      ),
    );
    yield LicenseEntryWithLineBreaks([
      'Native slicing dependencies',
    ], await rootBundle.loadString('assets/licenses/Native-Dependencies.txt'));
  });
  runApp(const PlateStudioApp());
}

class PlateStudioApp extends StatelessWidget {
  final StudioController? controller;
  const PlateStudioApp({super.key, this.controller});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Orca Slicer Mobile',
    locale: const Locale('en'),
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff009688),
        brightness: Brightness.dark,
        surface: const Color(0xff2e2f34),
        primary: const Color(0xff009688),
      ),
      scaffoldBackgroundColor: const Color(0xff45464c),
      fontFamily: 'Helvetica Neue',
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff009688),
          minimumSize: const Size(44, 42),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 42),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xff292a2f),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: const BorderSide(color: Color(0xff55565c)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
      ),
    ),
    home: StudioScreen(controller: controller),
  );
}
