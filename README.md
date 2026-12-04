> **Inoffizielles, unabhängiges Community-Projekt. Dies ist kein Projekt der Firma Bambu Lab und wird von Bambu Lab weder entwickelt noch offiziell unterstützt oder bestätigt.**

# Bambu Studio for iPad

Eine eigenständige Slicer-App für Apple-Silicon-iPads in **11 und 13 Zoll ab iPadOS 18**, mit Flutter-Oberfläche und dem originalen Bambu-Studio-C++-Slicer. Modellverarbeitung und Slicing laufen lokal auf dem iPad; eine laufende Desktop-Anwendung oder ein Slicing-Server ist nicht erforderlich.

Die App wird **kostenlos** sein. Eine spätere **Android-Version ist geplant**; derzeit ist nur die iPad-Anbindung implementiert. Die Oberfläche ist überwiegend deutschsprachig.

## Erster Entwicklungsstand – Tester gesucht

**Version 0.3.0+3, Stand 4. Dezember 2026.** Dies ist ein erster öffentlicher Entwicklungsstand, kein fertiges Produkt und noch kein vollständiger Ersatz für Bambu Studio am Desktop. Die bisherigen Prüfungen nutzen automatisierte Tests und den iPad-Simulator. Reale iPads, Apple Pencil und die verschiedenen Drucker-/Firmwarekombinationen benötigen weitere Tests.

**Wer die App ausprobieren möchte, kann für eine TestFlight-Einladung Kontakt aufnehmen.** Bitte das Interesse in einem [GitHub-Issue](https://github.com/SvenCarstensen/BambuStudio-for-iPad/issues) melden. Der Maintainer kann Interessierte zu TestFlight einladen, sobald ein Testbuild freigegeben ist. In diesem Repository gibt es noch keinen öffentlichen TestFlight-Link; aus diesem Entwicklungsstand wurde bisher kein TestFlight-Build veröffentlicht.

Hilfreich sind iPad-Modell, iPadOS-Version, Druckermodell und Firmware sowie Rückmeldungen zu Bedienung, Import/Export, Slicing, LAN-Verbindung, AMS und Kamera. Fehler bitte mit reproduzierbaren Schritten und gegebenenfalls einer nicht vertraulichen Modelldatei melden. E-Mail-Adresse für Einladungen und Zugangsdaten bitte nicht öffentlich in Issues posten.

## Aktueller Funktionsumfang

| Bereich | Im aktuellen Stand implementiert | Grenzen / noch offen |
| --- | --- | --- |
| Arbeitsfläche | Desktop-orientierte Tabs Vorbereiten, Vorschau, Gerät, Projekt und Kalibrierung; mehrere Platten/Objekte; Undo/Redo; Plattenmenü per langem Drücken; automatische Anordnung und Ausrichtung; Objektbeschriftungen | Keine vollständige Desktop-Funktionsgleichheit |
| Touch und Apple Pencil | Gedrückthalten und Verschieben; direkte Griffe zum Verschieben, Drehen und Skalieren, auch für Mehrfachauswahl; Kopieren/Einfügen, Zentrieren, Einpassen, Ausrichten und Verteilen | Eingabepfade automatisiert und im Simulator geprüft; physischer Pencil-Test ausstehend |
| Modellbearbeitung | Grundkörper und extrudierter Text; boolesche Vereinigung, Differenz und Schnittmenge; Vereinfachen; Aufteilen; adaptive Schichthöhen | Text auf gekrümmten Flächen, manuelles Malen der Höhenkurve und weitere Desktop-Werkzeuge fehlen |
| Bemalung und Volumen | Filament-, Stützen-, Naht- und Fuzzy-Skin-Bemalung; editierbare Bauteile, Negativvolumen, Parameter-Modifikatoren und Stützverstärker/-blocker | Bemalung auf vorhandenen Dreiecken; kein Smart Fill oder adaptive Pinselunterteilung |
| Schneiden und Verbinder | Interaktive, neigbare Schnittebene; Touch-/Pencil-Griffe; bis zu 16 positionierbare Steckstifte mit Passlöchern; eine verschiebbare und drehbare Schwalbenschwanzführung; numerisches Passungsspiel | Nur Hauptobjekte ohne Zusatzvolumen; Schnitt setzt Bemalung und Höhenkurve zurück, Undo ist möglich; gedruckte Passungen noch nicht geprüft |
| Dateien und Projekte | STL-Import/-Export; native Leser für 3MF, STEP, OBJ, AMF und SVG; iPad-3MF mit Platten, Transformationen, Profilen, Filamenten, Bemalung, Zusatzvolumen und Einstellungen | STEP/OBJ/AMF brauchen weitere Testdateien. Desktop-3MF-Import übernimmt nicht alle Profile, Bemalungen, Modifikatoren und Assets. iPad-Plattenzuordnung ist eine eigene 3MF-Erweiterung |
| Profile und Slicing | 64 Drucker-/Düsenprofile, 265 Prozess- und 2247 Filamentprofile aus dem angehefteten Upstream; bis 16 Projektfilamente; eigene lokale Profile; natives Slicing aller Platten; G-Code und Bambu `.gcode.3mf` | Profilverfügbarkeit ist kein physischer Kompatibilitätsnachweis. Keine automatische AMS-Profilübernahme oder vollständige Mehrdüsen-Zuordnung |
| Vorschau | Tatsächliche G-Code-Bewegungen; drehbare 3D-Ansicht und Draufsicht; **zwei Schichtgriffe** für den inklusiven Bereich zwischen unterer und oberer Grenze; Farben nach Linientyp, Filament oder Geschwindigkeit; Fahrwege | Linienansicht statt volumetrischer Extrusionsröhren; weitere Desktop-Filter, Pausen-/Farbwechselbearbeitung und detaillierte Kosten fehlen |
| LAN und AMS | Open Bamboo Networking mit MQTT/TLS, Status, Temperaturen, Lüftern, Licht, Geschwindigkeit, Pause/Fortsetzen/Abbruch; FTPS-Upload und Druckstart; AMS-Zuordnung, Laden/Entladen, RFID und Spulenoptionen | Gegen lokale Testserver geprüft; reale Drucker-/Firmwaretests stehen aus. Eine aktive Verbindung, manuelle IP/Seriennummer; keine Dateiverwaltung mit Download/Löschen |
| AMS-Trocknung | Steuerung für erkannte AMS 2 Pro und AMS HT; Temperatur, Feuchte, Restzeit und Sperrgründe; Start/Stopp unter Berücksichtigung der Firmware-Telemetrie | Offline geprüft, kein realer Heiztest. Kein Trocknungsstart während eines Drucks, keine Rack-/Mehrzonentrockner oder feuchtegesteuerten Programme |
| Kamera | LAN-MJPEG und RTSPS/H.264; Vollbild und Empfangsdiagnose; Aufnahme und Zeitraffer am Drucker schalten | Lokale Teststreams geprüft; physische Kameras/Firmware noch zu prüfen. Keine Cloud-Livekamera, lokale iPad-Aufzeichnung oder Medienverwaltung |
| Cloud | Webanmeldung Global/China, Token-Erneuerung, iOS-Schlüsselbund, Kontogeräte, Telemetrie und Druckverlauf; vorbereiteter Upload-/Druckstartcode | **Cloud-Druck derzeit nicht nutzbar:** offiziell akzeptierte mobile Druckidentität/API fehlt. Reale Konto-/Cloudtests stehen aus; keine MakerWorld- oder Preset-Synchronisation |
| Kalibrierung | Maßwürfel; Befehle für geräteinterne Bett-, Vibrations- und Geräuschkalibrierung | Befehle offline geprüft; Flow-/Pressure-Advance-Testreihen und weitere modellabhängige Assistenten fehlen |
| Android | Wiederverwendbare Flutter-UI, Dart-Domäne und native C-ABI | NDK-Build, GPU-/Kamera-/Login-Adapter, Keystore und Android-Gerätetests noch nicht implementiert |

Die angefragten **P1S, P2S, X1 Carbon, H2D, H3C, A1 und A1 mini** sind im Profilkatalog enthalten. Ziel ist eine breite Unterstützung der Bambu-Lab-Drucker; eine erfolgreiche Prüfung auf allen Modellen wird damit nicht behauptet. Gerätefunktionen hängen zusätzlich von Modell, Firmware und LAN-/Entwicklereinstellungen ab.

Aktuelle Schutzgrenzen: 600.000 Dreiecke pro Projekt, Importdateien bis 100 MB, boolesche Operationen bis 300.000 Eingabedreiecke und bis zu drei Millionen Vorschausegmente. Externe Desktop-Postprocessing-Programme werden auf iPadOS nicht ausgeführt.

Details: [Funktionsabgleich und Prüfprotokoll](docs/desktop-parity.md) · [Bedienung und Arbeitsabläufe](docs/bedienung.md).

## Cloud-Druck und Bambu-Lab-Anfrage

Cloud-Anmeldung und ein Cloud-Druckauftrag sind technisch unterschiedliche Vorgänge. Ein Kontotoken allein reicht für den derzeit implementierten signierten Druckstart nicht aus. Der Code kann Slicer-Zertifikat, privaten Schlüssel und Sperrliste prüfen, enthält aber **keine produktiven privaten Slicer-Schlüssel** und liefert keine offiziell freigegebene mobile Cloud-Druckidentität mit.

Eine Partneranfrage für eine offizielle Cloud-Schnittstelle für die kostenlose iPad-App und die geplante Android-Version wurde an Bambu Lab gestellt; die Antwort steht aus. Bis zur Klärung wird Cloud-Druck nicht als verfügbare Funktion beworben. Lokale Modellbearbeitung, Slicing und die LAN-Implementierung benötigen diese Cloud-Identität nicht.

## Technischer Aufbau

- `app/lib`: Flutter-Oberfläche, gemeinsame Dart-Domäne, Projektzustand, Werkzeuglogik und Gerätebedienung.
- `app/ios/Runner`: UIKit-/Metal-Viewport, Transformations-/Schnittgriffe, Dateiaustausch, Kameraanzeige, Anmeldung und Schlüsselbund.
- `Core`: C-ABI/JSON-Brücke zum originalen C++-Slicer, Modellbearbeitung und Projektformat; CoreText für Textkonturen.
- `Core/Networking`: statisch eingebundene OBN-Netzwerk- und Kamerafunktionen, Apple-HTTPS-Transport und mobile Adapter.
- `scripts`: reproduzierbare Quellcodeanpassungen, Profilaufbereitung, native Builds und Paketierung.
- `Vendor/BambuStudio`: unverändertes Git-Submodul, Commit `cf1945fdbcd4b12545b6c32d6d1bc220a032834e` (02.09.02.62).
- `Vendor/OpenBambooNetworking`: unverändertes Git-Submodul, Commit `7292dc23c492fabc2874ce614690595ef430d779` (v2.4.1).

Die Apple-Anpassungen werden in `Build/engine-source` bzw. `Build/network-source` erzeugt; die Upstream-Submodule bleiben unverändert. Native Projekt-/Slicingoperationen sind serialisiert. Netzwerk und Kamera haben getrennte Zustände. Android soll dieselbe Domäne und Slicer-Brücke mit eigenen Plattformadaptern verwenden.

## Selbst bauen

Voraussetzungen: macOS, eingerichtetes Xcode mit iOS-Simulator, Flutter mit Dart SDK **3.12.2 oder neuer**, Python 3, Git, Perl und Ruby/Gem. Der erste native Build benötigt mehrere GB Speicher und dauert deutlich länger als ein reiner Flutter-Build. CMake, Ninja und native Abhängigkeiten sind in den Buildskripten versioniert.

```sh
git clone --recurse-submodules https://github.com/SvenCarstensen/BambuStudio-for-iPad.git
cd BambuStudio-for-iPad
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

In Xcode eigenes Signing-Team und gegebenenfalls eigene Bundle-ID wählen. Ein unsignierter Build ist nicht unmittelbar auf einem echten iPad installierbar. TestFlight benötigt zusätzlich Apple-Signing, App-Store-Connect-Konfiguration und einen freigegebenen Testbuild; diese Schritte sind nicht durch das GitHub-Repository erledigt.

Nach Änderungen an `Core/` native Bibliotheken erneut bauen und paketieren. Flutter-/Xcode-Builds, die dieselben SwiftPM-Dateien erzeugen, nacheinander ausführen.

## Validierung

Am 4. Dezember 2026 für den aktuellen Vorschau-/Schichtbereichsstand erfolgreich: **`flutter analyze` ohne Befund, 75 Unit-/Widgettests, Simulator-Debug-Build**. Die fünf gezielten Vorschautests prüfen Touch/Stylus, Drehen/Zoom und die tatsächlich gezeichneten Schichten bei beiden Griffen, einschließlich einer einzelnen Schicht. Manuell wurde im 13-Zoll-iPad-Simulator der Bereich 29–71 gewählt und anschließend auf das vollständige Modell (1–100) zurückgestellt.

Beim vorausgehenden Verbinderstand am selben Tag bestanden **18 native UIKit-/Metal-Tests und acht Simulator-Integrationstests** sowie native Simulator-/Gerätebuilds und ein unsignierter Geräte-Release-Build. Der Geräte-Release-Build wurde nach den letzten reinen Vorschauänderungen nicht erneut ausgeführt. Weitere Modell-, Netzwerk-, Kamera- und Cloud-Protokolltests sind im Repository vorhanden; ihre zuletzt geprüften Stände stehen im [Prüfprotokoll](docs/desktop-parity.md).

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/cut_connector_test.dart -d <iPad-Simulator-ID>
flutter test integration_test/model_editing_test.dart integration_test/cut_plane_test.dart -d <iPad-Simulator-ID>
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -destination 'platform=iOS Simulator,id=<iPad-Simulator-ID>' -parallel-testing-enabled NO -only-testing:RunnerTests CODE_SIGNING_ALLOWED=NO
```

Die automatisierten Netzwerkprüfungen verwenden lokale Testserver bzw. simulierte Telemetrie. Sie melden sich nicht mit einem echten Bambu-Konto an und lösen keine physischen Drucke oder Heizvorgänge aus. Das ausdrücklich als Testfixture gekennzeichnete Schlüsselpaar in `app/integration_test/network_fixture.dart` gehört nur zu diesem lokalen Testdrucker und wird von der produktiven App nicht als Vertrauensanker verwendet.

## Lizenzen und Herkunft

Die Ergänzungen stehen wie [Bambu Studio](https://github.com/bambulab/BambuStudio) und [Open Bamboo Networking](https://github.com/ClusterM/open-bamboo-networking) unter **AGPL-3.0**; siehe [LICENSE](LICENSE). Abhängigkeiten behalten ihre jeweiligen Lizenzen. Die Texte befinden sich in `app/assets/licenses`, in den Upstream-Quellen und im Lizenzdialog der App. `app/assets/profiles/sources.json` dokumentiert die Profilherkunft.

Bambu Lab und Bambu Studio sind Bezeichnungen ihrer jeweiligen Rechteinhaber. Der Projektname bezeichnet diesen unabhängigen Port und keine offizielle Zugehörigkeit.
