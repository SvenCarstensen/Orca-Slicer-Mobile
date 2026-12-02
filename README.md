# Bambu Studio for iPad

Eigenständiger Community-Port mit Flutter für Apple-Silicon-iPads in 11 und 13 Zoll, ab iPadOS 18. Kein offizielles Produkt von Bambu Lab. Modellverarbeitung, Slicing, Vorschau und LAN-Kommunikation laufen auf dem iPad. Es gibt keinen Desktop-Server und keinen Cloud-Slicing-Dienst.

## Stand 0.3

Die Oberfläche übernimmt die Arbeitsbereiche Vorbereiten, Vorschau, Gerät, Projekt und Kalibrierung der Desktop-Anwendung. Dies ist ein Entwicklungsstand, noch keine vollständige Funktionsgleichheit mit Bambu Studio.

| Bereich | Implementiert | Noch offen / Einschränkung |
| --- | --- | --- |
| Arbeitsfläche | Mehrere Objekte und Platten; Auswahl direkt im Metal-Modell; XYZ-Position, Rotation, Skalierung; Spiegeln, Duplizieren, Löschen, Auflegen, Anordnen; Undo/Redo | Transformationsgriffe und automatische Orientierung fehlen |
| Modellwerkzeuge | Würfel, Kugel, Zylinder, extrudierter Text; horizontaler Schnitt mit geschlossenen Flächen; Aufteilen verbundener Komponenten; Vereinigung, Differenz und Schnittmenge mit dem originalen MCUT-Backend | Freie Schnittebenen, Verbinder, Text auf gekrümmten Flächen, Bemalung und Modifikatorvolumen fehlen. Boolesche Operationen bis 300.000 Eingabedreiecke. |
| Dateien | STL; native Leser für 3MF, STEP, OBJ, AMF und SVG; STL-Export | STL, 3MF und die SVG-basierte Texterzeugung sind automatisiert geprüft; STEP, OBJ und AMF benötigen weitere Testdateien |
| Projekte | 3MF mit Geometrie, iPad-Platten, Transformationen, Profilen, Filamentzuweisungen, Objekt- und Prozesseinstellungen sowie Schichthöhenbereichen; erneutes Öffnen | Desktop-3MF wird als Geometrie und Objekteinstellungen importiert; Drucker- und Materialprofile müssen anschließend passend gewählt werden. Bemalungen, Modifikatoren und eingebettete Assets werden nicht übernommen. Die Originaldatei bleibt unverändert. iPad-Plattenzuordnung liegt in einer 3MF-Erweiterung, die Desktop-Studio nicht auswertet. |
| Profile und Materialien | Alle 64 instantiierbaren Drucker-/Düsenprofile des angehefteten Bambu-Quellstands; 265 Prozess- und 2247 Filamentprofile; natives Einstellungsschema; bis 16 Projektfilamente mit Zuweisung pro Objekt und echter Materialwechsel-Ausgabe | Profilverfügbarkeit ist kein physischer Kompatibilitätsnachweis. Keine Mehrfarbenbemalung, automatische AMS-Profilübernahme oder interaktive Zuordnung mehrerer physischer Extruder/Düsen. Materialslots verwenden zunächst den ersten physischen Extruder. |
| Slicing | Originaler Bambu-C++-Kern; mehrere Objekte; Stützen; Prozessparameter; Schichthöhenbereiche pro Objekt; Fortschritt/Abbruch; G-Code und Bambu `.gcode.3mf` | 600.000 Dreiecke pro Projekt, Importdateien bis 100 MB. Höhenbereiche werden numerisch eingegeben; adaptive Höhenkurven fehlen. Externe Postprocessing-Programme werden auf iOS nicht ausgeführt. |
| Vorschau | Tatsächliche G-Code-Bewegungen; Draufsicht und drehbare räumliche Werkzeugwegdarstellung; Schichtregler, Linien-/Filament-/Geschwindigkeitsfarben, Fahrwege, Zeit | Räumliche Linienansicht, keine volumetrischen Extrusionsröhren; bis drei Millionen Segmente |
| LAN | Open Bamboo Networking: MQTT/TLS, Status, Temperaturen, AMS-Telemetrie; Pause/Fortsetzen/Abbruch; Temperatur-, Lüfter-, Licht- und Geschwindigkeitsbefehle; FTPS-Dateiliste und Upload; Druckstart mit AMS-Zuordnung je Projektfilament | Eine aktive Verbindung, manuelle IP/Seriennummer; Hardwaretests auf den einzelnen Druckern noch erforderlich. Kein Dateilöschen/-download und keine persistente Speicherung des LAN-Zugriffscodes. Gerätefunktionen hängen von Modell und Firmware ab. |
| Kamera | OBN-LAN-Streams: TLS-MJPEG und RTSPS/H.264; native JPEG-Darstellung und AVSampleBufferDisplayLayer; Start/Stopp, Moduswahl und Beenden beim Hintergrundwechsel | LAN-Liveview muss am Drucker aktiviert sein. Keine Remote-Kamera über TUTK, Aufnahme oder Timelapse-Verwaltung. Automatische Moduswahl kann manuell überschrieben werden. |
| Cloud | Offizielle Bambu-Webanmeldung (Global/China), Ticket-Rückkanal für Systembrowser, Token-Austausch/-Erneuerung mit OBN, iOS-Schlüsselbund, Kontoprofil, Druckerliste, Cloud-MQTT-Telemetrie, lokale Abmeldung und Server-Abmeldeversuch | Live-Anmeldung mit einem echten Konto und physische Cloud-Drucker stehen als Test aus. Cloud-Druckstart, Remote-Kamera, MakerWorld und Preset-Synchronisation sind nicht integriert. Keine privaten Bambu-Slicer-Schlüssel mitgeliefert. |
| Kalibrierung | Maßwürfel; Auswahl und Versand der geräteinternen Bett-, Vibrations- und Motorgeräuschkalibrierung | Flow-/Pressure-Advance-Testreihen und modellabhängige weitere Kalibrierungen fehlen; Gerätekalibrierung wurde nur gegen den lokalen Protokolltest geprüft |
| Android | Gemeinsames Dart-Domänenmodell, Flutter-UI und JSON-/Slicing-C-ABI | NDK-Builds, Android-GPU-/Kamera-/Anmeldeansicht, sichere Speicherung und Android-Gerätevalidierung fehlen noch |

Die gewünschten P1S, P2S, X1 Carbon, H2D, H3C, A1 und A1 mini sind im Profilkatalog enthalten. Auch weitere im Upstream vorhandene Modelle sind sichtbar. Das Modellangebot folgt dem angehefteten Repository und ist keine Zusicherung über Verfügbarkeit oder Firmware dieser Geräte.

## Direkte Druckerkommunikation

Verwendet wird [Open Bamboo Networking](https://github.com/ClusterM/open-bamboo-networking), v2.4.1, Commit `7292dc23c492fabc2874ce614690595ef430d779`. Die Netzwerk- und Kamerakomponenten werden statisch in die iPad-App eingebaut. MQTT, FTPS, TLS-Prüfung, Cloud-Authentifizierung, Cloud-Sitzung, MJPEG/RTSPS, SSDP-Parser und die Erzeugung des Druckbefehls stammen aus diesem Projekt. HTTPS verwendet einen Apple-Transport für den ursprünglichen OBN-HTTP-Vertrag.

Im Gerätebereich IP-Adresse, Seriennummer und LAN-Zugriffscode eingeben. Der Drucker muss erreichbar und entsprechend seiner Firmware für LAN-/Entwicklerbetrieb eingerichtet sein. Aktuelle Firmware benötigt für unsignierte LAN-Druckbefehle laut OBN den Entwicklermodus. Die App verwendet keine privaten Bambu-Slicer-Zertifikate. Das mitgelieferte **öffentliche** `printer.cer` prüft die Gegenstelle gegen die Bambu-Drucker-CA und die angegebene Seriennummer; TLS-Prüfung wird nicht abgeschaltet.

„Nur übertragen“ speichert die geslicte Datei. „Platte drucken“ zeigt vor dem Senden Modell, Prozess, Material und die Filamentquelle. Die App unterscheidet einen gesendeten Auftrag von der Druckerrückmeldung. Der Zugriffscode bleibt nur im Arbeitsspeicher. Beim Wechsel in den Hintergrund wird die Verbindung getrennt und eine laufende Übertragung abgebrochen; ein bereits gestarteter Druck läuft am Drucker weiter. Nach der Rückkehr erneut verbinden.

Die passive SSDP-Suche ist auf der nativen Schnittstelle vorbereitet; die Oberfläche verwendet zunächst die manuelle Adresse, weil iOS-Multicast-Berechtigungen zusätzlich zu prüfen sind. Dateimanagement über Port 6000 und automatisches AMS-Profil-Matching sind noch nicht integriert.

## Kamera und Anmeldung

„Livebild starten“ im verbundenen Gerätebereich startet die Druckerkamera direkt im LAN. Automatisch wird für P1/A1 MJPEG und für X1/X2/P2/P3/H2/H3 RTSPS gewählt; der Modus ist umschaltbar. TLS prüft die Drucker-CA und Seriennummer. H.264 wird nativ dargestellt; die App benötigt keine Berechtigung für die eigene iPad-Kamera. Verbindungsabbruch und Hintergrundwechsel schließen den Stream.

„Bei Bambu Lab anmelden“ öffnet die offizielle Anmeldeseite in einer eigenen Webansicht ohne dauerhafte Web-Cookies. Passwort und Zwei-Faktor-Anmeldung bleiben in dieser Seite. Native Nachrichten werden nur aus dem HTTPS-Hauptframe einer Bambu-Domain akzeptiert. Der Systembrowser-Rückkanal ist auf `127.0.0.1` mit zufälligem Pfad begrenzt und endet nach fünf Minuten. Ein bestätigtes Kontoprofil ist Voraussetzung für das Speichern der Sitzung. Access-/Refresh-Token liegen im iOS-Schlüsselbund (`WhenUnlockedThisDeviceOnly`), nicht in Projekteinstellungen. Die App verbindet sich nach einem Neustart erst über „Drucker laden“ wieder mit der Cloud. Bei Hintergrundwechsel wird Cloud-MQTT getrennt.

**Cloud-Anmeldung ist nicht gleich Cloud-Druckfreigabe.** OBN benötigt für signierte Druckbefehle und entfernte TUTK-Verbindungen zusätzliche private Slicer-Zugangsdaten; siehe [OBN: Cloud-Modus](https://github.com/ClusterM/open-bamboo-networking#option-b-cloud-mode-without-developer-mode). Diese App liefert keine solchen Zugangsdaten mit und hat deren Import sowie Cloud-Druck/Remote-Kamera noch nicht integriert. Die Kontodruckerliste kann den LAN-Zugriffscode in das lokale Verbindungsformular übernehmen; IP-Adresse und Modell bleiben zu prüfen. Druckdateien werden derzeit ausschließlich über LAN übertragen.

## Architektur und Quellen

- `app/lib/domain`: Geometrie, Szene, Drucker-/Presetkatalog und Werkzeugwege; gemeinsamer Dart-Code.
- `app/lib/features/studio`: Desktop-orientierte Flutter-Arbeitsfläche und Projektsteuerung.
- `app/lib/features/device`: Geräteoberfläche und Verbindungszustand.
- `app/lib/services`: asynchrone Dart-FFI-Aufrufe; rechenintensive Arbeit außerhalb des UI-Isolates.
- `app/lib/platform`, `app/ios/Runner/MetalViewport.swift`: austauschbare GPU-Ansicht; derzeit Metal.
- `Core/BambuBridge.cpp`: Slicing und Bambu-Druckpakete.
- `Core/WorkspaceBridge.cpp`: Einstellungsschema, Import, 3MF und G-Code-Vorschau.
- `Core/Networking`: C-ABI für Open Bamboo Networking; Ereignisse werden thread-sicher gesammelt und von Dart abgefragt.
- `app/ios/Runner/CameraViewport.swift`: MJPEG- und H.264-Anzeige mit kontrolliertem Stream-Lebenszyklus.
- `app/ios/Runner/MobileServices.swift`: Web-Anmeldung und iOS-Schlüsselbund.
- `Core/TextGeometry.mm`: CoreText-Konturen für native SVG-Extrusion.
- `Vendor/BambuStudio`: unverändertes Submodul, Commit `cf1945fdbcd4b12545b6c32d6d1bc220a032834e`, Version 02.09.02.62.
- `Vendor/OpenBambooNetworking`: unverändertes Submodul; Anpassungen werden nachvollziehbar in `Build/network-source` erzeugt.

Das Slicer-Build erzeugt seine Apple-Anpassungen in `Build/engine-source`. Die iOS-Brücke initialisiert Konfigurationswerte über ihre Definitionen und nutzt eine TBB-Arena mit vier Threads passend zur globalen Grenze. Ein Mutex serialisiert Slicing und native Projektoperationen. Die Netzwerkkomponenten haben getrennte Zustände und blockieren den Slicer nicht. Das Netzwerk-Build erzeugt zusätzlich einen Abbruch-Einstieg für blockierte Kameraleseoperationen und entfernt Kamera-URL-Logging mit Zugangsdaten. Die Desktop-Logweiterleitung zwischen getrennten Bibliotheken wird im statischen iOS-Build deaktiviert, um einen rekursiven TLS-Mutex zu vermeiden. Filamentvektoren und native Extruder-/Volumen-Zuordnungen werden gemeinsam an die Materialanzahl angepasst.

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
flutter test integration_test/network_test.dart integration_test/camera_test.dart -d <iPad-Simulator-ID>
flutter test integration_test/geometry_test.dart integration_test/material_test.dart -d <iPad-Simulator-ID>
flutter test integration_test/toolpath_test.dart integration_test/slicing_test.dart -d <iPad-Simulator-ID>
flutter drive --target=integration_test/package_test.dart --driver=test_driver/integration_driver.dart -d <iPad-Simulator-ID>
flutter drive --target=integration_test/studio_test.dart --driver=test_driver/integration_driver.dart -d <iPad-Simulator-ID>
```

`catalog_test.dart` slict mit jedem der 64 Drucker-/Düsenprofile und prüft das native Einstellungsschema, einen 3MF-Durchlauf und G-Code-Verarbeitung. `studio_test.dart` prüft mehrere Objekte/Platten, erneutes Öffnen, Slicing, Bambu-Druckpaket, Vorschau und Geräteoberfläche. `network_test.dart` verwendet ausschließlich einen lokalen TLS-Testdrucker: MQTT-Verbindung, Status/AMS, Befehle, FTPS-Dateiliste, bytegenauer Upload und Druckauftrag; wiederholte Uploads erhalten eigene Dateinamen, ein falscher Zertifikatsname muss scheitern. Die Werkzeugwegtests prüfen Kreisbögen mit anschließender Gerade und G-Code mit Desktop-Kennung; weitere Slicingtests prüfen Abbruch und Fehlerfälle. Diese Tests senden nichts an echte Drucker. `camera_test.dart` prüft echte TLS-MJPEG- und RTSPS/H.264-Verbindungen gegen lokale Teststreams, falsche Zertifikatsnamen sowie die native JPEG-/Videodekodierung und das Stoppen der Ansicht. `geometry_test.dart` prüft Volumina und Textkonturen. `material_test.dart` prüft tatsächliche Materialwechsel, Druckpakete und variable Schichtabstände einschließlich 3MF-Durchlauf. Cloud-Unit-Tests prüfen die offiziellen Nachrichtenformen, den zufälligen lokalen Rückkanal, Verifikation vor Speicherung, Token-Erneuerung und lokale Abmeldung bei Serverfehlern. `cloud_ui_test.dart` prüft zusätzlich einen nativen Schlüsselbund-Durchlauf, ohne vorhandene Kontodaten zu überschreiben.

Der Driver speichert Screenshots, G-Code und Druckpakete unter `Artifacts/`. `python3 scripts/verify_print_packages.py` prüft ZIP-Integrität, Metadaten und G-Code-MD5 der sieben gewünschten Druckermodelle. Für native Screenshots einschließlich Metal kann `scripts/capture_simulator.py` einen mit `--dart-define=CAPTURE_NATIVE=true` gestarteten Studio-Test begleiten. Die Unit-/Widgettests decken STL, Transformationen, Spiegelung, Undo/Redo, Anordnung sowie fünf Fenstergrößen ab. Die offizielle Anmeldeseite wurde separat ohne Zugangsdaten geöffnet und visuell geprüft (`cloud_ui_test.dart`, nur mit `--dart-define=LIVE_LOGIN_PAGE=true`). Tests mit einem echten Bambu-Konto, auf realer iPad-Hardware und physische Probedrucke mit den jeweiligen Modellen/Firmwareständen stehen aus.

## Lizenzen

Die Ergänzungen stehen wie Bambu Studio und Open Bamboo Networking unter AGPL-3.0; siehe `LICENSE`. Abhängigkeiten behalten ihre jeweiligen Lizenzen. Die Originaltexte befinden sich unter `app/assets/licenses` und im Lizenzdialog der App. `prepare_network_assets.py` übernimmt die Netzwerk-Lizenztexte und das öffentliche Druckerzertifikat aus den angehefteten Quellen. Flutter ergänzt die Texte seiner Pakete. `app/assets/profiles/sources.json` dokumentiert die Maschinenprofile.
