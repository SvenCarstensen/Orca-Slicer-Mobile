# Funktionsabgleich mit Bambu Studio

Stand: 4. Dezember 2026. Vergleichsbasis ist der im Projekt enthaltene Desktop-Quellstand `cf1945fdbcd4b12545b6c32d6d1bc220a032834e` (02.09.02.62), kein ungeprüfter Vergleich mit einer späteren Version. Die iPad-App erreicht weiterhin **keine vollständige Desktop-Funktionsgleichheit**.

Geprüft wurden die tatsächlichen Menüs und Implementierungen: `Vendor/BambuStudio/src/slic3r/GUI/GUI_Factories.cpp`, `Plater.cpp`, `Gizmos/`, `GLCanvas3D.cpp`, `Calibration*`, `AMS*`, `MultiMachine*` sowie `libslic3r/Model`, `Slicing`, `Preset` und die iPad-Brücken in `Core/`. Ein vorhandenes Einstellungsfeld oder Druckerprofil allein zählt nicht als Nachweis eines vollständigen Arbeitsablaufs oder einer Hardwarefreigabe.

## In diesem Arbeitsstand ergänzt

| Funktion | Verhalten in der iPad-App | Prüfung |
| --- | --- | --- |
| Beliebige Mehrfachauswahl | Schalter „Mehrfachauswahl“; Tippen auf Modelle oder Objekteinträge nimmt sie in die Auswahl auf bzw. entfernt sie. Gemeinsame Griffe bleiben nutzbar. | Widgettest mit Viewport-Rückkanal; bestehende native Griff-Tests bleiben separat. |
| Kopieren/Ausschneiden/Einfügen | App-interne Objektzwischenablage, auch zwischen Platten und Projekten; gemeinsame Duplikate, eigene IDs, ein Undo-Schritt. Transformation, Material und Objekteinstellungen bleiben erhalten. | Gruppen mit Spiegelung, Drehung, Objekteinstellungen und Höhenbereichen; Undo/Redo. |
| Ausrichten/Verteilen | Minimale Kante, Mitte oder maximale Kante auf X/Y/Z; gleiche Zwischenräume ab drei Objekten, Außenobjekte bleiben fest. | Transformierte Weltgrenzen, Abstände und unberührte Objekte. |
| Zentrieren/Einpassen/Einheiten | Gruppe zentrieren, proportional in den nutzbaren Bauraum einpassen, Zoll/mm umrechnen, Auswahl auf andere Platte verschieben. Einpassen lehnt eine Kollision mit Ausschlusszonen ab. | Bauraum, Bodenkontakt, Umkehrbarkeit, Undo. |
| Eigene Prozess- und Filamentprofile | Effektive Werte über das originale native Konfigurationsmodell erfassen; lokal atomar speichern, wieder wählen, löschen sowie Bibliothek als JSON importieren/exportieren. Ein Filamentprofil erfasst einen Slot. | Persistenz, native Datentypen, zwei Filamentslots, Schutz bestehender Bibliothek bei ungültigen Daten. |
| Alle Platten slicen | Gefüllte Platten nacheinander slicen; je Platte echte `.gcode`-, `.gcode.3mf`- und Vorschau-Dateien. Plattenwechsel erhält Ergebnisse; Szenen-/Profiländerungen verwerfen alle Ergebniszuordnungen. | Zwei native Slices, leere Platte, Navigation, Änderung und Abbruch zwischen Platten. |
| Mehrere Druckpakete exportieren | Fertige Platten gemeinsam über den iPad-Teilen-Dialog ausgeben. Es bleiben einzelne Druckpakete je Platte. | Paketdateien im Integrationstest; der Versand an ein externes Ziel erfolgt durch den Nutzer. |
| Adaptive Schichthöhen | Originaler Bambu-Algorithmus mit Qualitäts-/Geschwindigkeitsfaktor und optionaler Glättung. Anzeige der gespeicherten Kurve, Zurücksetzen, Speicherung im iPad-3MF und Übergabe an den Slicer. | Kugelmodell, echte variable Z-Abstände im G-Code, 3MF-Durchlauf. |
| Modell vereinfachen | Originale Quadric-Edge-Collapse-Implementierung mit Dreiecksziel. Ergebnis wieder slicebar; Undo stellt Original und Schichthöhenprofil wieder her. | Native Reduktion und anschließendes Slicing. |

Die Zwischenablage enthält Modelle innerhalb der laufenden App und ist kein systemweiter 3MF-Austausch. Benutzerprofile sind lokal und an den ausgewählten Drucker-/Düsenpreset gebunden. Der Bibliotheks-JSON-Export ist ein iPad-App-Format, kein behauptetes Desktop-Preset-Bundle. Adaptive Kurven ersetzen numerische Höhenbereiche; Drehung, Skalierung, Geometrie- und Druckerwechsel löschen die betroffene Kurve, damit keine geometrisch veraltete Kurve weiterverwendet wird. Die Vereinfachung übernimmt die sichtbare Geometrie; Transformationswerte werden dabei in die neue Geometrie eingerechnet.

## Verbleibende Unterschiede

| Desktop-Bereich | Bestehender iPad-Stand | Noch fehlend oder eingeschränkt |
| --- | --- | --- |
| Arbeitsfläche | Einzel-/Gruppentransformation, Spiegeln X, Auswahl, Platten, Anordnen, Ausrichten, Objektliste | Flächenauswahl zum Auflegen, freie Auswahlrahmen, Platten automatisch füllen, vollständige Desktop-Packstrategie, einzelne Instanzen als verknüpfte Kopien, komplette Assembly-Hierarchie. |
| Modellaufbau | Hauptobjekte mit editierbaren Bauteilen, negativen Volumen, Parameter-Modifikatoren und Stützverstärkern/-blockern; gemeinsame oder einzelne Transformation, Duplizieren und 3MF-Persistenz | Ein Hierarchielevel; Volumen über Grundkörper erzeugen. Freie Assembly-Hierarchien, importierte Modifikatornetze und Desktop-3MF-Übernahme fehlen. |
| Malwerkzeuge | Facettenpinsel für Filament, Stützen, Naht und Fuzzy Skin; Touch/Pencil, Radius, Radierer, Undo, native Slicer-Annotationen und Bambu-3MF-Ausgabe | Ganze vorhandene Dreiecke statt adaptiver Unterteilung; kein Smart Fill, Höhenband, Konturpinsel oder Texturmalen. Vorschaupalette nutzt derzeit vier wiederholte Farben. |
| Schnitt/Geometrie | Interaktive Schnittebene mit XYZ-Pfeilen und X/Y-Drehringen, numerische Position/Neigung, geschlossene Schnittflächen, Auswahl der Hälften, auf Schnittfläche ablegen, Steckstift mit Passlöchern sowie durchgehender Schwalbenschwanz mit einstellbarer Passung; native Vereinfachung | Keine Schnitte durch Assembly-Volumen. Bis 16 frei positionierbare Steckstifte bzw. eine verschieb- und drehbare durchgehende Schwalbenschwanzführung; keine Sammlung kurzer Schwalbenschwanzverbinder. Topologieänderungen verwerfen Bemalung/Höhenkurven; Undo stellt sie wieder her. Oberflächenglättung, Messwerkzeug, Brim-Ears und Oberflächentext fehlen. |
| Dateien/Projekte | STL, native 3MF/STEP/OBJ/AMF/SVG-Leser, iPad-Projektformat im 3MF | Desktop-3MF wird teilweise abgeflacht: Instanzen eines Objekts können zu einer Geometrie werden, Bemalung/Modifikatoren/Assets fehlen. iPad-Plattenzuordnung liegt in einer eigenen Erweiterung; Desktop wertet sie nicht vollständig aus. STEP/OBJ/AMF benötigen weitere Testabdeckung. |
| Profile | Systemkatalog, native Einstellungen, lokale Prozess-/Filamentbenutzerprofile | Eigene Maschinenprofile mit Assistent, Desktop-Preset-Bundle-Import, Vergleich/Vererbung, Kontosynchronisation, automatischer Abgleich mit physischen AMS-/Düseninventaren. |
| Mehrmaterial/Düsen | Bis 16 Projektfilamente, Materialwechsel, AMS-Quellen im Druckdialog | Vollständiges Mapping mehrerer physischer Extruder/Düsen, automatische Spülvolumen-Berechnung und spezielle Rack-/Laser-/Schneideabläufe. Alle Profile aufzulisten bestätigt diese Funktionen nicht. |
| Slicing | Originaler Kern, mehrere Platten, Stützen, Objekt-/Prozesswerte, variable und adaptive Höhen | Manuelles Malen/Glätten der Höhenkurve direkt am Modell, feinere Hintergrundauftragssteuerung und Desktop-Multiplattenpaket. Begrenzung auf 600.000 Projektdreiecke und 100 MB beim Import. |
| Vorschau | Tatsächliche Werkzeugwege, Schichtwahl, Linien-/Material-/Geschwindigkeitsfarben, drehbare Linienansicht, Plattenwahl | Volumetrische Extrusionsdarstellung, vollständige Desktop-Legenden/Filter, einzelne Werkzeugwegabschnitte, interaktive Pausen/Farbwechsel, genaue Material-/Kostenaufschlüsselung. |
| LAN-Geräte | OBN MQTT/TLS, Status, Temperatur/Lüfter/Licht/Geschwindigkeit, FTPS-Liste/Upload/Druckstart; AMS Laden/Entladen, RFID, Leseroptionen, Spulenwechsel, Pause/Fortsetzen/Abbruch; Trocknung für AMS 2 Pro und AMS HT | Neue AMS-Befehle offline geprüft; Hardwaretest ausstehend. Filamentwechsel: AMS-Adressen 0–15, Slots 0–3. Trocknung verwendet die tatsächlich gemeldete AMS-ID, einschließlich HT-ID 128, und benötigt Firmware-Freigabe. Rack-/separate Trocknermodule, Trocknungsstart während eines Drucks, automatische Materialzuordnung, Dateidownload/-löschen, Firmwareverwaltung und Gerätesuche-UI fehlen. |
| Kamera | LAN-MJPEG-/RTSPS-Liveansicht, Vollbild, Empfangsdiagnose; Aufnahme und Zeitraffer am Drucker schalten | Cloud-Livebild benötigt signierte Freigaben; nicht integriert. Keine lokale iPad-Aufzeichnung oder Medienverwaltung. Aufnahmebefehle müssen mit Modell/Firmware/Speicherkarte geprüft werden. |
| Kalibrierung | Maßwürfel und interne Bett-/Vibrations-/Geräuschkalibrierung | Flow-/Pressure-Advance-Testreihen, Ergebnisbewertung, Persistenz je Material und modellabhängige weitere Assistenten. |
| Cloud/MakerWorld | Anmeldung, sichere Sitzung, Kontogeräte, Telemetrie, paginierter Druckverlauf mit Gerätefilter; vorbereiteter Upload-/Druckstartcode | Offiziell nutzbare mobile Cloud-Druckidentität/API und reale Kontotests fehlen. Verlauf verwendet OBNs bestehenden HTTP-Vertrag und kann serverseitig abgelehnt werden. MakerWorld, Remote-Kamera, Kontoprofile/-projekte und Flottenfunktionen fehlen. Partnerantwort ausstehend. |
| Android | Dart-Domäne und Flutter-UI wiederverwendbar | NDK-Build, GPU-/Kamera-/Login-Adapter, Android-Keystore, Dateiaustausch und Gerätetests. Die iOS-Implementierung ist keine fertige Android-App. |

Die lokalen Modell-, Projekt-, Vorschau- und Kalibrierungsarbeiten sind nicht durch die ausstehende Partnerantwort gesperrt. Die offenen Bereiche benötigen jedoch jeweils echte Datenmodelle, native Anbindungen und Tests; deaktivierte Menüpunkte würden keine Funktionsgleichheit herstellen.

## Reproduzieren

Verifiziert nach Ergänzung von AMS-Trocknung und Schwalbenschwanz: `flutter analyze` ohne Befund; **60 Unit-/Widgettests**, **vier neue Simulator-Integrationstests** für Trocknung/Schwalbenschwanz sowie erneut **vier Simulator-Integrationstests** für Modellbearbeitung/AMS/Kamera erfolgreich. Die **zwölf nativen UIKit-/Metal-Gestentests** waren im vorausgehenden Arbeitsstand erfolgreich. Die zehn früheren Desktop-/Material-/Transformations-/Ausrichtungs-Integrationstests waren im vorausgehenden Arbeitsstand erfolgreich. Native Bibliotheken für Simulator und Gerät, normaler Simulator-Build sowie unsignierter iOS-Release-Build erfolgreich. Im vorausgehenden Arbeitsstand wurde die normale App auf beiden M5-Simulatoren (11 und 13 Zoll, iPadOS 27) installiert und gestartet. In der 13-Zoll-App wurden ein tatsächlicher Pinselstrich mit sichtbarer roter Stützblockierung und das Anlegen eines Parameter-Modifikators geprüft. Reale iPad-Hardware, Pencil-Eingabe und physische Drucker sind damit nicht geprüft; eine Geräteinstallation braucht eigenes Code-Signing.

```sh
# Nach C++-Änderungen, vom Projektverzeichnis:
.tools/bin/cmake --build Build/iphonesimulator/engine --parallel 4
python3 scripts/build_network.py --sdk iphonesimulator
python3 scripts/package_engine.py --sdk iphonesimulator
cd app
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub integration_test/drying_dovetail_test.dart -d <iPad-Simulator-ID>
flutter test --no-pub integration_test/model_editing_test.dart -d <iPad-Simulator-ID>
```

Der Integrationstest verwendet ausschließlich lokale Geometrie, Slicing, Dateien und temporäre Benutzerprofile. Er meldet sich nicht an und sendet nichts an Drucker. Danach die normale App mit `flutter build ios --simulator --debug --no-pub --target lib/main.dart` bauen und installieren; ein Integrationstest startet eine eigene Testanwendung.

## Modell- und Geräteausbau vom 3. Dezember 2026

Unter „Vorbereiten“ → Modellwerkzeuge stehen „Modell bemalen“, „Zusatzvolumen hinzufügen / bearbeiten“ und „Erweiterter Schnitt / Steckverbinder“ zur Verfügung. Beim Malen bewegt ein Finger oder der Pencil den Flächenpinsel, zwei Finger bewegen die Ansicht. Gemalt wird in einem Zug auf einem Bauteil. Die vier Annotationen werden über den originalen `TriangleSelector` in die entsprechende native `FacetsAnnotation` übertragen. Auch die Standarddaten der gespeicherten Bambu-3MF enthalten diese Markierungen, nicht nur `Metadata/ipad-studio.json`.

Zusatzvolumen sind in der Objektliste ihrem Hauptobjekt zugeordnet. Ihre Griffe und numerischen Transformationen bleiben einzeln verwendbar; das Hauptobjekt nimmt sie bei Transformationen und beim Kopieren mit. Parameter-Modifikatoren erlauben insbesondere lokale Fülldichte und Wandanzahl, weitere gültige Optionen über den Objektbereich. Negative Volumen dürfen über das Bauteil hinausragen. STL-Export von Projekten mit Modifikatoren/Negativvolumen wird mit Verweis auf 3MF abgelehnt, statt die Aussparungen stillschweigend zu verlieren. Standard-Desktop-3MF-Import bleibt eingeschränkt; die verlustfreie Rückübernahme gilt für die iPad-eigenen Projekte.

Der Schnitt verwendet eine Position und zwei Neigungswinkel. Optional erzeugt er zwei passende Bohrungen und einen separat druckbaren Steckstift; dessen Durchmesser, Einstecktiefe, Spiel und Position sind einstellbar. Verbinderpositionen außerhalb des Modells werden abgewiesen. Die Teile anschließend anordnen. Dieser Ablauf ist kein vollständiger Ersatz für sämtliche Desktop-Schnittwerkzeuge.

AMS-Filamentwechsel erfordern eine vom Benutzer bestätigte Zieltemperatur, bei Bedarf mit Extruderauswahl. Ein laufender Druck sperrt Laden/Entladen, RFID-Neulesen und Leseroptionen. Die UI zeigt die vom Drucker empfangene Befehlsantwort; „gesendet“ ist keine Bestätigung der Ausführung. Aufnahme und Zeitraffer speichern auf dem Drucker. Der Cloud-Druckverlauf lädt 20 Einträge pro Seite, hält bei Abfragefehlern die letzte Seite und verwendet keine Druck-Signaturschlüssel. Live-Tests dieser neuen Netzwerkabläufe stehen aus.

Neue Prüfungen: `app/test/model_editing_test.dart`, `app/integration_test/model_editing_test.dart`, Verlaufstests in `app/test/cloud_print_test.dart` und native Pinseltests in `app/ios/RunnerTests/RunnerTests.swift`. Der Integrationstest liest gespeicherte Projekte zusätzlich mit dem originalen Bambu-3MF-Leser ohne iPad-Erweiterung, prüft reale Filamentwechsel, lokal geänderte Fülldichte, ausgesparte Bohrungen und slice-bare Schnittteile. Netzwerkprüfungen erzeugen Befehle ohne eine Druckerverbindung.

## AMS-Trocknung und Schwalbenschwanz

Unter „Gerät“ → „AMS-Trocknung“ werden erkannte Einheiten mit Temperatur, relativer Feuchte, Restzeit und Trocknungsphase angezeigt. Start öffnet einen Dialog für Material, Temperatur und Dauer, Stopp sendet `ams_filament_drying` mit Modus 0. Der Start verwendet Modus 1 und 1–72 Stunden. Grenzen aus dem Desktop-Quellstand: AMS 2 Pro 45–65 °C, AMS HT 45–85 °C. Keine automatisch gewählte hohe Materialtemperatur: Vorgaben müssen zu sämtlichen eingelegten Filamenten und Spulen passen.

Die native Brücke prüft beim Senden die aktuelle Telemetrie (`print.fun2`, Bit 5; AMS-Typ und Trocknungsphase aus `info`, Sperrgründe aus `dry_sf_reason`). Bei alten AMS/AMS lite und nicht erkannten Typen bleibt der Start deaktiviert. Leistungs- und Filamentsperren werden angezeigt und nicht überschrieben; `close_power_conflict` und `rotate_tray` bleiben false. Start ist auf einen ruhenden Drucker beschränkt, Stopp bleibt bei laufendem Druck möglich. Die Geräteantwort und Telemetrie entscheiden über Erfolg; keine optimistische Anzeige „Trocknet“ unmittelbar nach dem Senden. Feuchtegesteuertes Trocknen, Spulenrotation und separate Rack-/Mehrzonen-Trockner sind noch nicht angebunden. Die Hardwareprüfung steht aus. Grundlage: `DevDryer.cpp`, `DevFilaSystem.cpp`, `AMSDryControl.cpp` und OBN `research/12.07-ams-filament.md`.

Unter „Vorbereiten“ → „Modellwerkzeuge“ → „Erweiterter Schnitt / Steckverbinder“ → „Schnittoptionen“ lässt sich „Schwalbenschwanz“ als Verbindung wählen. Breite der schmalen Seite, gesamte Verzahnungshöhe, Flankenwinkel, Ausrichtung, Position sowie Breiten- und Tiefenspiel sind numerisch einstellbar. Beide Hälften bleiben erhalten und werden später seitlich ineinandergeschoben. Der originale `Cut::perform_with_groove` erzeugt die Führung; die Berechnung erfolgt im lokalen Koordinatensystem der Führung. Verschweißen mit 0,00001 mm Auflösung und anschließende native Vereinigung entfernen innenliegende Schnittflächen vor dem Zurücktransformieren. Zu große, ungültige oder außerhalb des Schnittbereichs liegende Verbindungen werden ohne Änderung des Projekts abgewiesen. Die gesamte Operation ist rückgängig machbar. Ein echter Passungstest am gedruckten Teil bleibt material- und druckerabhängig.

Prüfdateien: `app/test/ams_drying_test.dart` und `app/integration_test/drying_dovetail_test.dart`. Die AMS-Prüfungen im iPad-Simulator verwenden ausdrücklich simulierte Telemetrie und den echten nativen Befehlsaufbau ohne MQTT-Verbindung. Die Geometrieprüfungen kontrollieren gerade und geneigte Schnitte, geschlossene Netze, Volumenverlust durch Passungsspiel, Undo und anschließendes Slicing.

Abschlussprüfung im 13-Zoll-M5-Simulator (iPadOS 27): Die normale App wurde neu installiert und gestartet. In der Oberfläche wurde ein 20-mm-Quader angelegt, mit Schwalbenschwanz und „Auf Schnittflächen ablegen“ geteilt, angeordnet und erfolgreich geslict (60 Schichten). Der Dialog einschließlich Flankenwinkel, Ausrichtung und Tiefenspiel wurde per Wischgeste geprüft. Simulator-Debug-Build und unsignierter iOS-Release-Build sind erfolgreich; die App bleibt mit dem Testmodell im 13-Zoll-Simulator geöffnet. Reale AMS-Heizung und Passung gedruckter Teile wurden nicht getestet. Prüfprotokolle liegen lokal unter `Build/validation/ams-dovetail/`.


## Interaktive Schnittebene

„Schneiden“ und „Erweiterter Schnitt / Steckverbinder“ starten jetzt einen nichtmodalen Schnittmodus für ein einzelnes druckbares Hauptobjekt ohne Zusatzvolumen. „Ebene verschieben“ bietet XYZ-Pfeile, „Ebene neigen“ zwei Drehringe um die Druckerachsen X und Y. Direkt mit Finger oder Apple Pencil ziehen, ohne langes Halten. Die Treffbereiche sind mindestens 44 Punkte breit; eine zur Kamera gerichtete Achse erhält einen versetzten Griff. Außerhalb der Griffe bleibt das Drehen der Ansicht möglich, zwei Finger zoomen.

Die gelbe Fläche und die gelbe Kontaktlinie am Modell folgen der Ebene; oberhalb wird das ausgewählte Modell blau, unterhalb orange dargestellt. Zusätzliche Drahtkonturen zeigen die Steckstiftbohrungen bzw. das nominelle Schwalbenschwanzprofil; die Materialabtragung und das Passungsspiel werden beim eigentlichen Schnitt berechnet. „Schnittoptionen“ übernimmt numerische Position/Neigung und die bisherigen Hälften-/Steckstift-/Schwalbenschwanzparameter in denselben Entwurf. Die Position bezieht sich auf Druckbettkoordinaten, Verbinderpositionen auf die Schnittebene. „Schnittebene zurücksetzen“ stellt die horizontale Ebene durch die Modellmitte wieder her und erhält die Verbinderoptionen.

Die Griffe verändern nur den Entwurf und keine Modellpuffer. „Schneiden“ führt den nativen Schnitt mit einem Projekt-Undo-Schritt aus. „Abbrechen“ bzw. Escape verwirft den Entwurf. Andere Auswahl, Platten-/Tabwechsel und Geometrieänderungen beenden den Schnittmodus. Kamerawechsel, Zoom, Fenstergrößenwechsel und App-Hintergrund verwerfen eine laufende Griffgeste; die zuletzt übernommene Ebeneneinstellung bleibt erhalten. Szenenrevision und Entwurfsversion verhindern, dass verspätete Gesten eine zurückgesetzte oder inzwischen geänderte Ebene überschreiben. Außerhalb der Modellgrenzen ist „Schneiden“ deaktiviert; zusätzliche Geometrieprüfungen erfolgen im nativen Schnittwerkzeug.

Die Flutter-Daten und Plattformkanal-Schnittstelle sind für eine spätere Android-Ansicht wiederverwendbar. Die native Umsetzung der Griffe und der Vorschau liegt derzeit in UIKit/Metal.

Verifiziert am 3. Dezember 2026: **65 Unit-/Widgettests**, **15 native UIKit-/Metal-Tests** und **ein neuer Simulator-Integrationstest** für den Ebenenentwurf mit anschließendem Schwalbenschwanzschnitt, Slicing und Undo erfolgreich; `flutter analyze` ohne Befund. Simulator-Debug- und unsignierter Geräte-Release-Build erfolgreich. Manueller Test im 13-Zoll-M5-Simulator: Z-Griff von 10,00 auf 13,60 mm verschoben; Außenlage sperrt Schneiden; X-Ring auf −41,427° geneigt und Wert im Optionsdialog geprüft; zwei Teile erzeugt, auf Schnittflächen abgelegt, angeordnet und mit 83 Schichten geslict. Die normale App bleibt mit diesem Ergebnis geöffnet. Die fünf neuen Flutter-Tests umfassen Hoch-/Querformat, veraltete Gesten, Abbruch, Datenvalidierung und unveränderte Modell-/Undo-Daten während der Vorschau. Die drei neuen nativen Tests prüfen Translation, Neigung, kameraseitige Ersatzgriffe, Einmal-Übernahme, Szenenwechsel, Hintergrund und Eingabefreigabe für Touch/Stylus. Ein echter Apple Pencil wurde nicht physisch getestet. Prüfprotokolle: `Build/validation/cut-plane/`.


## Verbinder direkt am Modell positionieren

Im Schnittmodus den Typ „Steckstifte“ oder „Schwalbenschwanz“ wählen und „Verbinder positionieren“ aktivieren. Nummerierte Marker lassen sich mit Finger oder Apple Pencil direkt auf der Schnittebene ziehen. Die roten/grünen U-/V-Griffe begrenzen die Bewegung auf eine lokale Ebenenachse. Der orange Drehgriff ändert die Richtung der Schwalbenschwanzführung. Die Treffbereiche haben 44 Punkte Durchmesser. Bei einer fast seitlich sichtbaren Ebene bewegt freies Ziehen nur die sichtbare Achse; die versetzten U-/V-Griffe machen auch die andere Achse erreichbar. Ziehen außerhalb der Griffe dreht die Ansicht, zwei Finger zoomen.

Bis zu 16 Steckstifte können ergänzt, einzeln ausgewählt, verschoben und entfernt werden; mindestens ein Stift bleibt bei aktivem Steckstifttyp erhalten. Die Auswahl funktioniert auch über „Stift 1 …“ in der Werkzeugleiste. „Schnittoptionen“ bearbeitet nur die Position des ausgewählten Stifts und erhält die anderen Positionen. Durchmesser, Einstecktiefe und Spiel gelten für alle Stifte. Ein Schwalbenschwanz ist weiterhin eine durchgehende Führung pro Schnitt, deren Position und Richtung jetzt direkt einstellbar sind. U/V beziehen sich auf die Schnittebene, nicht auf Druckbett-X/Y.

Griffe und nativer Schnitt verwenden dieselbe explizite Ebenenbasis, auch bei schrägen oder nach unten gerichteten Ebenen. Die Positions- und Winkelvorschau aktualisiert sich während der Geste; erst Loslassen übernimmt sie in den Entwurf. Die Modellgeometrie ändert sich erst mit „Schneiden“. Abbruch, Auswahlwechsel und verspätete Rückmeldungen sind wie bei der Schnittebene abgesichert. Überschneidende Stifte und Bohrungen außerhalb der Modellgrenzen sperren den Schnitt bereits im Entwurf. Die tatsächliche Geometrieprüfung verlangt zusätzlich ausreichendes Material über die Einstecktiefe in beiden Hälften; Hohlräume oder unpassende Querschnitte können deshalb erst beim Schnitt abgewiesen werden.


Verifiziert am 4. Dezember 2026: **70 Unit-/Widgettests**, **18 native UIKit-/Metal-Gestentests**, **drei neue Verbinder-Integrationstests** und erneut **fünf vorhandene Integrationstests** für Modellbearbeitung und Schnittebene erfolgreich. `flutter analyze` ohne Befund; native Bibliotheken für Simulator und Gerät, Simulator-Debug- und unsignierter Geräte-Release-Build erfolgreich. Die neuen Tests prüfen die Positionen real erzeugter Bohrungen auf schrägen Ebenen, gedrehte/versetzte Schwalbenschwanzkanten, geschlossene Netze, Slicing, Undo und atomare Ablehnung ungültiger Verbinder. Die Gestentests prüfen getrennte Stiftauswahl, U/V-Bewegung, Drehwinkel, Abbruch, veraltete Eingaben und unveränderte Modellpuffer. Die Werkzeugleiste ist im Hoch- und Querformat des 11-Zoll-iPads geprüft.

Manuell in der normalen App auf dem 13-Zoll-M5-Simulator: U-Griff auf 4,466 mm verschoben, Stift anschließend frei auf U −4,338 / V −0,783 mm gezogen; zweiten Stift ergänzt und unabhängig verschoben, ersten per Marker wieder ausgewählt und seine unveränderte Position bestätigt. Der Schnitt erzeugte zwei Hälften und zwei Druckstifte; Undo stellte das Original wieder her. Schwalbenschwanz per Mittelgriff auf U 1,252 / V 1,434 mm verschoben, per Drehgriff auf 8,870° gedreht, Werte im Optionsdialog geprüft und zwei Hälften erzeugt. Nach Ablegen und Anordnen erfolgreich mit 60 Schichten geslict. Die normale App bleibt mit diesem Ergebnis geöffnet. Ein physisches iPad und ein echter Apple Pencil sind damit weiterhin nicht geprüft. Prüfprotokolle: `Build/validation/cut-connectors/`.

```sh
cd app
flutter test --no-pub integration_test/cut_connector_test.dart -d <iPad-Simulator-ID>
flutter test --no-pub integration_test/model_editing_test.dart integration_test/cut_plane_test.dart -d <iPad-Simulator-ID>
```


## Drehbare Druckvorschau

Der Tab „Vorschau“ startet nach Slicing bzw. G-Code-Import in der räumlichen Ansicht. Ziehen mit einem Finger oder Apple Pencil dreht Druckbett und Werkzeugwege gemeinsam, zwei Finger zoomen. „Draufsicht“ schaltet ausdrücklich auf die flache Ansicht mit Verschieben um; „3D“ kehrt zur Drehansicht zurück. „Ansicht zurücksetzen“ stellt die anfängliche 3D-Perspektive und den Zoom wieder her. Schichtregler, Fahrwege und Farbmodus bleiben unabhängig von der Kamera bedienbar; die Ansicht verändert keine Modell- oder Slicingdaten.

Die drei neuen Widgettests verwenden tatsächliche Flutter-Gesten für Touch und Stylus und prüfen sofortiges Drehen ohne Umschalten, Pinch-Zoom ohne Kameradrehung, unabhängige Schichtwahl und vollständiges Zurücksetzen. `flutter analyze` ohne Befund und alle **73 Unit-/Widgettests** erfolgreich.


Manuell am 4. Dezember 2026 im 13-Zoll-M5-Simulator geprüft: Quader geslict (100 Schichten), Vorschau startet mit aktivem 3D-Modus. Direktes Ziehen dreht sichtbar Druckbett und Werkzeugwege; der Schichtregler bleibt bedienbar (Schicht 100 → 55). „Ansicht zurücksetzen“ stellt die ursprüngliche räumliche Perspektive wieder her und erhält Schicht 55. Die aktualisierte normale App bleibt in der Vorschau geöffnet. Simulator-Build erfolgreich. Protokolle: `Build/validation/preview-rotation/`.


## Sichtbaren Schichtbereich auswählen

Die Vorschau besitzt einen vertikalen Bereichsregler mit zwei Griffen: unten die erste, oben die letzte sichtbare Schicht. Beide Grenzen sind eingeschlossen. Beim Slicen, Öffnen von G-Code und Laden einer anderen Plattenvorschau wird der gesamte Bereich ausgewählt; unten Schicht 1 und oben die letzte Schicht zeigen das vollständige Modell. Die Anzeige nennt zusätzlich den Schicht- und Z-Bereich. Treffen sich die beiden Griffe, ist genau diese Schicht sichtbar; die Griffe lassen sich anschließend wieder auseinanderziehen. Bei einem Ergebnis mit nur einer Schicht bleibt diese sichtbar und der Regler ist deaktiviert.

Der bisherige Schalter „Bis zur Schicht“ entfällt. Alle ausgewählten Schichten werden mit voller Farbe dargestellt; Schichten unterhalb und oberhalb der Auswahl werden ausgeblendet. Drehen und Zoomen sowie das Zurücksetzen der Kamera ändern den Bereich nicht. Die Auswahl ist reine Vorschau und verändert weder das Modell noch die Druckdatei.


Verifiziert am 4. Dezember 2026: `flutter analyze` ohne Befund, alle **75 Unit-/Widgettests** und Simulator-Debug-Build erfolgreich. Die fünf gezielten Vorschautests wurden anschließend erneut erfolgreich ausgeführt. Die neuen Bereichstests prüfen die tatsächlich gezeichneten Pixel bei Touch- und Stylus-Gesten, beide inklusive Grenzen, Zusammenführen und Trennen der Griffe und den deaktivierten Einzelschichtfall. Manuell im 13-Zoll-M5-Simulator: einen Quader mit 100 Schichten geslict; unteren Griff auf 29 und oberen Griff auf 71 gezogen; nur der mittlere Modellabschnitt war sichtbar. Beide Griffe wieder auf 1 und 100 gestellt, vollständiges Modell sichtbar. Prüfprotokolle lokal unter `Build/validation/layer-range/`.
