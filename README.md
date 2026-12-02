# Bambu Studio for iPad

Community-Port mit Flutter für Apple-Silicon-iPads in 11 und 13 Zoll, ab iPadOS 18. Kein offizielles Produkt von Bambu Lab. Der Quellcode des Bambu-Slicers ist als Git-Submodul auf `cf1945fdbcd4b12545b6c32d6d1bc220a032834e` festgelegt (02.09.02.62).

## Umfang dieser ersten Version

- Binäre und ASCII-STL aus der Dateien-App importieren; Beispielwürfel zum Ausprobieren.
- Native Metal-3D-Ansicht: Kamera drehen, zoomen, zurücksetzen.
- Modell zentrieren, auf die Platte setzen, skalieren und in 45°-Schritten drehen.
- P1S, X1 Carbon, A1 und A1 mini; 0,4-mm-Düse, PLA und strukturierte PEI-Platte.
- Schichthöhe, Füllung, Wandanzahl und Stützstrukturen einstellen.
- Bambu-C++-Slicer über Dart FFI, Fortschritt, Abbruch und G-Code-Export über das Teilen-Menü.
- Hoch-/Querformat sowie ein schmales App-Fenster.

Die App ist ein erster Port, kein vollständiger Ersatz der Desktop-Anwendung. Noch nicht enthalten: 3MF-Projekte, mehrere Modelle/Platten, Schichtvorschau, freie Positionierung, AMS, Netzwerk-/Cloud-Anbindung und direkte Druckersteuerung. Importgrenzen: 100 MB und 600.000 Dreiecke. Das Modell bleibt auf der Platte zentriert; bei P1S/X1C ist die Platzprüfung bewusst konservativ. Ein physischer Probedruck gehört noch zur Gerätevalidierung.

## Aufbau und spätere Android-Version

```
app/lib/domain                 STL, Geometrie, Einstellungen (Dart)
app/lib/features/plate         gemeinsame Flutter-Oberfläche und Auftragssteuerung
app/lib/services               asynchrone Dart-FFI-Anbindung
app/lib/platform               austauschbare 3D-Plattformansicht
app/ios/Runner/MetalViewport.swift  iPad-Metal-Renderer
Core/BambuBridge.h             plattformneutrale C-Schnittstelle
Core/BambuBridge.cpp           echter Bambu-Slicing-Auftrag
Core/LogIOS.cpp, Core/compat   Apple-Adapter
scripts                       reproduzierbare Builds und Profilauflösung
Vendor/BambuStudio            unverändertes Upstream-Submodul
```

Oberfläche, Dateiverarbeitung, Druckeinstellungen und FFI-Vertrag werden für Android weiterverwendet. `SlicerEngine` unterstützt bereits den Bibliotheksnamen `libplate_bambu.so`. Ein Android-Build ist noch **nicht** implementiert: dafür fehlen NDK-Builds der Abhängigkeiten, ein Android-Renderer hinter demselben View-Vertrag sowie Android-Adapter für Logging, Hashing und Plattformfunktionen. Die jetzigen CMake-Builds erzeugen ausschließlich Apple-arm64-Bibliotheken. Es gibt keine Cloud-Abhängigkeit für das Slicing.

## Lokal bauen (macOS auf Apple Silicon)

Voraussetzungen: Xcode mit iOS-SDK/Simulator, Flutter 3.44.7 / Dart 3.12.2, Python 3, Ruby und CocoaPods. Der erste native Build lädt die anhand der Upstream-Rezepte geprüften Abhängigkeiten und benötigt mehrere GB sowie deutlich mehr Zeit als ein Flutter-Build. Xcode muss einmal gestartet und eingerichtet sein.

Vom Projektverzeichnis aus:

```sh
git submodule update --init --recursive
python3 -m venv .tools
.tools/bin/pip install cmake==4.5.1 ninja==1.13.2
GEM_HOME="$PWD/.tools/gems" GEM_PATH="$PWD/.tools/gems" gem install xcodeproj --no-document
python3 scripts/prepare_profiles.py
python3 scripts/build_engine.py --sdk iphonesimulator --jobs 8
python3 scripts/package_engine.py --sdk iphonesimulator
GEM_HOME="$PWD/.tools/gems" GEM_PATH="$PWD/.tools/gems" ruby scripts/configure_xcode.rb --link-engine
cd app
flutter pub get
flutter build ios --simulator --no-codesign
```

Dann `flutter devices` und `flutter run -d <iPad-Simulator-ID>`. Die App befindet sich unter `app/build/ios/iphonesimulator/Bambu Studio for iPad.app`.

Für ein echtes iPad, erneut vom Projektverzeichnis:

```sh
python3 scripts/build_engine.py --sdk iphoneos --jobs 8
python3 scripts/package_engine.py --sdk iphoneos
cd app
flutter build ios --release --no-codesign
open ios/Runner.xcworkspace
```

In Xcode unter „Signing & Capabilities“ das eigene Team und gegebenenfalls eine eigene Bundle-ID wählen. Das unsignierte Build allein lässt sich nicht auf einem iPad installieren. Für einen signierten Export kann anschließend Xcodes Archive/Distribute verwendet werden. Es wurde nichts im App Store oder bei TestFlight veröffentlicht.

## Prüfungen

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/slicing_test.dart -d <iPad-Simulator-ID>
```

Die Integrationstests benötigen die verlinkte native Engine. Sie prüfen den Weg über die Flutter-Oberfläche bis zu einer G-Code-Datei sowie den nativen Abbruch. Änderungen an Flutter-Code erfordern keinen erneuten C++-Build. Änderungen in `Core/` benötigen einen Engine-Build und erneutes `package_engine.py`; Änderungen an den Quellkopie-Anpassungen in `scripts/prepare_sources.py` ebenfalls.

Mit dem erweiterten Driver werden zusätzlich Screenshot und die vier erzeugten Beispieldateien unter `Artifacts/` gespeichert:

```sh
flutter drive --target=integration_test/slicing_test.dart --driver=test_driver/integration_driver.dart -d <iPad-Simulator-ID>
```

Am 02.12.2026 geprüft: `flutter analyze` ohne Befund; zehn STL-/Layout-Tests; erfolgreicher Slicing-/Abbruch-Test auf iPad Pro 11 Zoll (M5) sowie sechs Integrationstests auf iPad Pro 13 Zoll (M5), einschließlich aller vier Druckerprofile und eines fehlenden Profils. Der Release-Build für echte arm64-iPads ist unsigniert erfolgreich erstellt (31,5 MB). Die Gerätevalidierung auf physischer Hardware und ein Probedruck stehen noch aus.

Die Apple-Anpassungen werden in `Build/engine-source` erzeugt. Upstream-Dateien im Submodul bleiben unverändert. Desktop-Postprocessing mit externen Programmen wird nicht unterstützt; Resin-Hollowing mit OpenVDB ist nicht Teil dieses FFF-Ports. Die gemeinsam genutzte DrainHole-Geometrie bleibt aus den Originalquellen erhalten.

Die Brücke initialisiert Konfigurationswerte über ihre Definitionen (damit Enum-Tabellen erhalten bleiben) und verwendet eine TBB-Arena mit vier Threads passend zur globalen Grenze. Letzteres ist für die Thread-Locale-Barriere des Upstream-Kerns erforderlich. Ein globaler Mutex serialisiert native Aufträge; die Oberfläche wartet asynchron und besitzt den nativen Auftrag bis zum Abschluss des Workers.

## Quellen und Lizenztexte

Die Anwendung verwendet Bambu Studio / PrusaSlicer / Slic3r unter AGPL-3.0; siehe `LICENSE`. Das ist auch die Lizenz der Ergänzungen dieses Projekts. Abhängigkeiten behalten ihre jeweiligen Lizenzen. Die mitgelieferten Texte stehen in `app/assets/licenses` und im Lizenzdialog der App; Flutter ergänzt die Lizenztexte seiner Pakete. Die Maschinen-, Prozess- und Filamentprofile stammen aus dem angehefteten Upstream-Stand; `app/assets/profiles/sources.json` dokumentiert die vier aufgelösten Kombinationen.

Upstream: https://github.com/bambulab/BambuStudio
