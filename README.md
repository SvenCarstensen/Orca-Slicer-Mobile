# Bambu Studio for iPad

Eigenständiger Community-Port mit Flutter für Apple-Silicon-iPads in 11 und 13 Zoll, ab iPadOS 18. Kein offizielles Produkt von Bambu Lab. Modellverarbeitung, Slicing, Vorschau und LAN-Kommunikation laufen auf dem iPad. Es gibt keinen Desktop-Server und keinen Cloud-Slicing-Dienst.

## Stand 0.2

Die Oberfläche übernimmt die Arbeitsbereiche Vorbereiten, Vorschau, Gerät, Projekt und Kalibrierung der Desktop-Anwendung. Dies ist ein Entwicklungsstand, noch keine vollständige Funktionsgleichheit mit Bambu Studio.

| Bereich | Implementiert | Noch offen / Einschränkung |
| --- | --- | --- |
| Arbeitsfläche | Mehrere Objekte und Platten; XYZ-Position, Rotation, Skalierung; Spiegeln, Duplizieren, Löschen, Auflegen, Anordnen; Undo/Redo | Direkte 3D-Auswahl und Transformationsgriffe, Schnitt, Text, Boolesche Operationen, Verbinder |
| Dateien | STL; native Leser für 3MF, STEP, OBJ, AMF und SVG; STL-Export | STL und 3MF sind automatisiert geprüft; weitere Importformate benötigen zusätzliche Testdateien |
| Projekte | 3MF mit Geometrie, iPad-Platten, Transformationen, Profilen, Objekt- und Prozesseinstellungen; erneutes Öffnen | Desktop-3MF wird als Geometrie und Objekteinstellungen importiert. Bemalungen, Modifikatoren und eingebettete Assets werden nicht übernommen. Die Originaldatei bleibt unverändert. iPad-Plattenzuordnung liegt in einer 3MF-Erweiterung, die Desktop-Studio nicht auswertet. |
| Profile | Alle 64 instantiierbaren Drucker-/Düsenprofile des angehefteten Bambu-Quellstands; 265 Prozess- und 2247 Filamentprofile; natives Einstellungsschema, globale und objektbezogene Werte | Profilverfügbarkeit ist kein physischer Kompatibilitätsnachweis. Ein Projektfilament; keine Mehrfarbenbemalung oder interaktive variable Schichthöhe. |
| Slicing | Originaler Bambu-C++-Kern; mehrere Objekte; Stützen; Prozessparameter; Fortschritt/Abbruch; G-Code und Bambu `.gcode.3mf` | 600.000 Dreiecke pro Projekt, Importdateien bis 100 MB. Externe Postprocessing-Programme werden auf iOS nicht ausgeführt. |
| Vorschau | Tatsächliche G-Code-Bewegungen, Schichtregler, Linien-/Filament-/Geschwindigkeitsfarben, Fahrwege, Zeit | Aktuell Draufsicht, keine räumliche Werkzeugwegdarstellung; bis drei Millionen Segmente |
| LAN | Open Bamboo Networking: MQTT/TLS, Status, Temperaturen, AMS-Telemetrie; Pause/Fortsetzen/Abbruch; FTPS-Dateiliste und Upload; Druckstart mit AMS-Slotwahl für das Projektfilament | Eine aktive Verbindung, manuelle IP/Seriennummer; Hardwaretests auf den einzelnen Druckern noch erforderlich. Keine persistente Speicherung des Zugriffscodes. |
| Kamera / Cloud | Noch nicht implementiert | Die betreffenden OBN-Komponenten sind noch nicht in die iPad-Oberfläche und den mobilen Lebenszyklus portiert. Keine proprietären Slicer-Schlüssel mitgeliefert. |
| Kalibrierung | Maßwürfel | Flow-/Pressure-Advance-Testreihen und automatische Gerätekalibrierung |
| Android | Gemeinsames Dart-Domänenmodell, Flutter-UI und JSON-/Slicing-C-ABI | NDK-Builds, Android-GPU-Ansicht und Android-Gerätevalidierung fehlen noch |

Die gewünschten P1S, P2S, X1 Carbon, H2D, H3C, A1 und A1 mini sind im Profilkatalog enthalten. Auch weitere im Upstream vorhandene Modelle sind sichtbar. Das Modellangebot folgt dem angehefteten Repository und ist keine Zusicherung über Verfügbarkeit oder Firmware dieser Geräte.

## Direkte Druckerkommunikation

Verwendet wird [Open Bamboo Networking](https://github.com/ClusterM/open-bamboo-networking), v2.4.1, Commit `7292dc23c492fabc2874ce614690595ef430d779`. Die LAN-Komponenten werden statisch in die iPad-App eingebaut, statt ein Desktop-Plugin zu laden. MQTT, FTPS, TLS-Prüfung, SSDP-Parser und die Erzeugung des Druckbefehls stammen aus diesem Projekt.

Im Gerätebereich IP-Adresse, Seriennummer und LAN-Zugriffscode eingeben. Der Drucker muss erreichbar und entsprechend seiner Firmware für LAN-/Entwicklerbetrieb eingerichtet sein. Aktuelle Firmware benötigt für unsignierte LAN-Druckbefehle laut OBN den Entwicklermodus. Die App verwendet keine privaten Bambu-Slicer-Zertifikate. Das mitgelieferte **öffentliche** `printer.cer` prüft die Gegenstelle gegen die Bambu-Drucker-CA und die angegebene Seriennummer; TLS-Prüfung wird nicht abgeschaltet.

„Nur übertragen“ speichert die geslicte Datei. „Platte drucken“ zeigt vor dem Senden Modell, Prozess, Material und die Filamentquelle. Die App unterscheidet einen gesendeten Auftrag von der Druckerrückmeldung. Der Zugriffscode bleibt nur im Arbeitsspeicher. Beim Wechsel in den Hintergrund wird die Verbindung getrennt und eine laufende Übertragung abgebrochen; ein bereits gestarteter Druck läuft am Drucker weiter. Nach der Rückkehr erneut verbinden.

Die passive SSDP-Suche ist auf der nativen Schnittstelle vorbereitet; die Oberfläche verwendet zunächst die manuelle Adresse, weil iOS-Multicast-Berechtigungen zusätzlich zu prüfen sind. Cloud-Anmeldung, Kamera, Dateimanagement über Port 6000 und automatisches AMS-Profil-Matching gehören nicht zum derzeitigen LAN-Umfang.

## Architektur und Quellen

- `app/lib/domain`: Geometrie, Szene, Drucker-/Presetkatalog und Werkzeugwege; gemeinsamer Dart-Code.
- `app/lib/features/studio`: Desktop-orientierte Flutter-Arbeitsfläche und Projektsteuerung.
- `app/lib/features/device`: Geräteoberfläche und Verbindungszustand.
- `app/lib/services`: asynchrone Dart-FFI-Aufrufe; rechenintensive Arbeit außerhalb des UI-Isolates.
- `app/lib/platform`, `app/ios/Runner/MetalViewport.swift`: austauschbare GPU-Ansicht; derzeit Metal.
- `Core/BambuBridge.cpp`: Slicing und Bambu-Druckpakete.
- `Core/WorkspaceBridge.cpp`: Einstellungsschema, Import, 3MF und G-Code-Vorschau.
- `Core/Networking`: C-ABI für Open Bamboo Networking; Ereignisse werden thread-sicher gesammelt und von Dart abgefragt.
- `Vendor/BambuStudio`: unverändertes Submodul, Commit `cf1945fdbcd4b12545b6c32d6d1bc220a032834e`, Version 02.09.02.62.
- `Vendor/OpenBambooNetworking`: unverändertes Submodul; Anpassungen werden nachvollziehbar in `Build/network-source` erzeugt.

Das Slicer-Build erzeugt seine Apple-Anpassungen in `Build/engine-source`. Die iOS-Brücke initialisiert Konfigurationswerte über ihre Definitionen und nutzt eine TBB-Arena mit vier Threads passend zur globalen Grenze. Ein Mutex serialisiert Slicing und native Projektoperationen. Die Netzwerkkomponenten haben getrennte Zustände und blockieren den Slicer nicht.

## Bauen

Voraussetzungen: macOS, eingerichtetes Xcode, Flutter/Dart, Python 3, Git, Perl und ein C++-Buildsystem. Der erste native Build benötigt mehrere GB und deutlich länger als ein Flutter-Build. Die Abhängigkeiten werden an festgelegten Versionsständen gebaut. Netzwerk: OpenSSL 3.5.10, Mosquitto 2.1.2 und cJSON 1.7.18.

Vom Projektverzeichnis:

```sh
git submodule update --init --recursive
python3 -m venv .tools
.tools/bin/pip install cmake==4.5.1 ninja==1.13.2
GEM_HOME="$PWD/.tools/gems" GEM_PATH="$PWD/.tools/gems" gem install xcodeproj --no-document
python3 scripts/prepare_profiles.py
python3 scripts/build_engine.py --sdk iphonesimulator --jobs 8
python3 scripts/build_network.py --sdk iphonesimulator --jobs 8
python3 scripts/prepare_network_assets.py
python3 scripts/package_engine.py --sdk iphonesimulator
GEM_HOME="$PWD/.tools/gems" GEM_PATH="$PWD/.tools/gems" ruby scripts/configure_xcode.rb --link-engine
cd app
flutter pub get
flutter build ios --simulator --debug
```

Für ein echtes iPad, erneut vom Projektverzeichnis:

```sh
python3 scripts/build_engine.py --sdk iphoneos --jobs 8
python3 scripts/build_network.py --sdk iphoneos --jobs 8
python3 scripts/package_engine.py --sdk iphoneos
cd app
flutter build ios --release --no-codesign
open ios/Runner.xcworkspace
```

In Xcode ein eigenes Signing-Team und gegebenenfalls eine eigene Bundle-ID auswählen. Ein unsigniertes Build kann nicht unmittelbar auf ein echtes iPad installiert werden. Es wurde nichts im App Store oder bei TestFlight veröffentlicht.

Änderungen in `Core/` benötigen einen erneuten CMake-Build und `package_engine.py`; Änderungen an den Portierungs-Skripten zusätzlich deren Ausführung. Flutter-Befehle, die SwiftPM-Dateien erzeugen, nacheinander ausführen.

## Prüfungen

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/catalog_test.dart -d <iPad-Simulator-ID>
flutter test integration_test/network_test.dart -d <iPad-Simulator-ID>
flutter test integration_test/toolpath_test.dart integration_test/slicing_test.dart -d <iPad-Simulator-ID>
flutter drive --target=integration_test/package_test.dart --driver=test_driver/integration_driver.dart -d <iPad-Simulator-ID>
flutter drive --target=integration_test/studio_test.dart --driver=test_driver/integration_driver.dart -d <iPad-Simulator-ID>
```

`catalog_test.dart` slict mit jedem der 64 Drucker-/Düsenprofile und prüft das native Einstellungsschema, einen 3MF-Durchlauf und G-Code-Verarbeitung. `studio_test.dart` prüft mehrere Objekte/Platten, erneutes Öffnen, Slicing, Bambu-Druckpaket, Vorschau und Geräteoberfläche. `network_test.dart` verwendet ausschließlich einen lokalen TLS-Testdrucker: MQTT-Verbindung, Status/AMS, Befehle, FTPS-Dateiliste, bytegenauer Upload und Druckauftrag; wiederholte Uploads erhalten eigene Dateinamen, ein falscher Zertifikatsname muss scheitern. Die Werkzeugwegtests prüfen Kreisbögen mit anschließender Gerade und G-Code mit Desktop-Kennung; weitere Slicingtests prüfen Abbruch und Fehlerfälle. Diese Tests senden nichts an echte Drucker.

Der Driver speichert Screenshots, G-Code und Druckpakete unter `Artifacts/`. `python3 scripts/verify_print_packages.py` prüft ZIP-Integrität, Metadaten und G-Code-MD5 der sieben gewünschten Druckermodelle. Für native Screenshots einschließlich Metal kann `scripts/capture_simulator.py` einen mit `--dart-define=CAPTURE_NATIVE=true` gestarteten Studio-Test begleiten. Die Unit-/Widgettests decken STL, Transformationen, Spiegelung, Undo/Redo, Anordnung sowie fünf Fenstergrößen ab. Tests auf realer iPad-Hardware und physische Probedrucke mit den jeweiligen Modellen/Firmwareständen stehen aus.

## Lizenzen

Die Ergänzungen stehen wie Bambu Studio und Open Bamboo Networking unter AGPL-3.0; siehe `LICENSE`. Abhängigkeiten behalten ihre jeweiligen Lizenzen. Die Originaltexte befinden sich unter `app/assets/licenses` und im Lizenzdialog der App. `prepare_network_assets.py` übernimmt die Netzwerk-Lizenztexte und das öffentliche Druckerzertifikat aus den angehefteten Quellen. Flutter ergänzt die Texte seiner Pakete. `app/assets/profiles/sources.json` dokumentiert die Maschinenprofile.
