import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'features/plate/plate_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Bambu Studio / PrusaSlicer / Slic3r',
    ], await rootBundle.loadString('assets/licenses/BambuStudio-AGPL-3.0.txt'));
    yield LicenseEntryWithLineBreaks([
      'Native slicing dependencies',
    ], await rootBundle.loadString('assets/licenses/Native-Dependencies.txt'));
  });
  runApp(const PlateStudioApp());
}

class PlateStudioApp extends StatelessWidget {
  const PlateStudioApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bambu Studio for iPad',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff087f5b),
        surface: const Color(0xfff5f7f5),
      ),
      scaffoldBackgroundColor: const Color(0xfff0f3f0),
      fontFamily: 'Helvetica Neue',
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff087f5b),
          minimumSize: const Size(44, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xffdce4dd)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
      ),
    ),
    home: const PlateScreen(),
  );
}
