> **Independent, unofficial community project. This is not an official OrcaSlicer or Bambu Lab project and is not affiliated with or endorsed by either project or company.**

# Orca Slicer Mobile

Previously named Bambu Studio for iPad and Open Bamboo Slicer. On December 5, 2026, the project moved to **OrcaSlicer 2.5.3** as its slicing and preset foundation. Open Bamboo Networking remains integrated for Bambu Lab printers.

A standalone slicer for **11-inch and 13-inch Apple Silicon iPads running iPadOS 18 or later**, with a Flutter interface and the original OrcaSlicer C++ slicing engine. Model processing and slicing run locally on the iPad; no running desktop application or slicing server is required.

The app will be **free**. An **Android version is planned**, but only the iPad platform integration is implemented today. The app interface and project documentation are in **English**, which is also the language for future documentation.

## Early development snapshot — testers wanted

**Development snapshot: 0.4.0, updated December 5, 2026.** This is an initial public development snapshot, not a finished product or a complete replacement for desktop OrcaSlicer. Validation so far uses automated tests and the iPad Simulator. Real iPads, Apple Pencil, and the different printer/firmware combinations need further testing.

**Interested in trying it? Contact the maintainer for a TestFlight invitation.** Register your interest in a [GitHub issue](https://github.com/SvenCarstensen/Orca-Slicer-Mobile/issues). **This first beta excludes testers in France.** The maintainer can invite eligible testers once a test build is approved. There is no public TestFlight link. The previous Apple app record has been removed. Build **0.4.0 (7)**, with Bambu Cloud printing removed, was uploaded and submitted for external Beta App Review on December 5, 2026. Its verified status is **Waiting for Review**, so it is **not yet available to external testers**. The superseded build 6 has been removed from both test groups and withdrawn from review. See the [TestFlight release notes](docs/testflight.md) and [privacy information](docs/privacy.md).

Please include your iPad model, iPadOS version, printer model, and firmware. Feedback on interaction, import/export, slicing, LAN connectivity, AMS, and camera behavior is welcome. Report bugs with reproducible steps and, where useful, a non-confidential model file. Please do not post invitation email addresses or credentials in public issues.

## Screenshots

Six genuine captures of Orca Slicer Mobile 0.4.0 running in the **13-inch iPad Pro (M5) Simulator**, captured December 5, 2026. They demonstrate the implemented workflow, not physical printer or Apple Pencil validation. The device screen is intentionally disconnected. The system status bar follows the simulator's locale; the app interface is English.

### Prepare and transform

![English Prepare workspace with model transform handles](docs/images/01-prepare.png)

### Interactive cut plane and connectors

![Interactive cut plane and connector controls](docs/images/02-cut.png)

### Full 3D toolpath preview

![Full model shown in the rotatable 3D toolpath preview](docs/images/03-preview.png)

### Select a layer range

![Two slider handles select the visible layer range](docs/images/04-layer-range.png)

### Printer connection

![English device interface with LAN connection controls](docs/images/05-device.png)

### Orca printer profiles and round beds

![FLSun delta printer with its round bed in Orca Slicer Mobile](docs/images/06-delta-bed.png)

## Current capabilities

| Area | Implemented in this snapshot | Limits / remaining work |
| --- | --- | --- |
| Workspace | Desktop-style Prepare, Preview, Device, Project, and Calibration tabs; multiple plates/objects; undo/redo; long-press plate menu; automatic arrangement/orientation; object labels | Not full desktop feature parity |
| Touch and Apple Pencil | Hold and drag; direct move, rotate, and scale handles for single or multiple selections; copy/paste, center, fit, align, distribute | Input paths checked automatically and in the simulator; physical Pencil testing pending |
| Model editing | Primitives and extruded text; Boolean union, difference, intersection; simplification; splitting; adaptive layer heights | No text on curved surfaces, manually painted layer height curve, or several other desktop tools |
| Painting and volumes | Filament, support, seam, and fuzzy skin painting; editable parts, negative volumes, parameter modifiers, support enforcers/blockers | Paints existing triangles; no Smart Fill or adaptive brush subdivision |
| Cuts and connectors | Interactive tilted cut plane; touch/Pencil handles; up to 16 positionable dowels with sockets; one movable/rotatable through dovetail; numeric fit clearances | Parent objects without additional volumes only; cuts reset painting and layer profiles, with undo; printed fits not yet tested |
| Files and projects | STL import/export; native readers for 3MF, STEP, OBJ, AMF, SVG; iPad 3MF preserves plates, transforms, presets, filaments, painting, volumes, settings | STEP/OBJ/AMF need more test files. Desktop 3MF import does not preserve all presets, painting, modifiers, or assets. iPad plate mapping uses a custom 3MF extension |
| Presets and slicing | 1,209 printer/nozzle presets, 3,313 process presets, 7,952 filament presets: the pinned OrcaSlicer 2.5.3 catalog plus Bambu H3C/P3C additions; up to 16 project filaments; local user presets; native slicing of all plates; standard G-code for all printer families and Bambu `.gcode.3mf` for Bambu profiles | Preset availability is not physical compatibility validation. No automatic AMS preset matching or complete multi-nozzle mapping |
| Preview | Actual G-code moves; rotatable 3D and top views; **two layer handles** with inclusive lower/upper bounds; colors by line type, filament, speed; travel moves | Lines rather than volumetric extrusion tubes; additional desktop filters, pause/color-change editing, detailed costs missing |
| LAN and AMS | Open Bamboo Networking MQTT/TLS, status, temperatures, fans, lights, speed, pause/resume/cancel; FTPS upload/start; AMS mapping, load/unload, RFID, spool options | Checked against local test servers; physical printer/firmware tests pending. One active connection, manual IP/serial; no file download/deletion |
| AMS drying | Detected AMS 2 Pro and AMS HT; temperature, humidity, time remaining, blocking reasons; start/stop gated by firmware telemetry | Offline validation only, no real heating test. No start during printing, rack/multizone dryers, or humidity-controlled programs |
| Camera | LAN MJPEG and RTSPS/H.264; full screen and reception diagnostics; printer recording/timelapse controls | Local test streams checked; physical cameras/firmware pending. No cloud live camera, local iPad recording, or media management |
| Cloud | Global/China web sign-in, token refresh, iOS Keychain, account devices, telemetry, print history | **Cloud printing has been removed.** Print transfer/start use LAN through Open Bamboo Networking. Real account/cloud tests pending; no MakerWorld/preset synchronization |
| Calibration | Dimensional cube; commands for internal bed, vibration, motor noise calibration | Commands checked offline; flow/pressure-advance test series and other device-specific assistants missing |
| Android | Reusable Flutter UI, Dart domain, native C ABI | NDK build, GPU/camera/login adapters, Keystore, device testing not implemented |

The requested **P1S, P2S, X1 Carbon, H2D, H3C, A1, and A1 mini** are in the preset catalog. The full registered OrcaSlicer FFF catalog (1,201 printer/nozzle profiles) is included, with eight additional H3C/P3C profiles from the pinned Bambu Studio source, with a searchable manufacturer/printer/nozzle selector. This does not claim physical validation of every printer. Non-Bambu printers use G-code export; their vendor cloud and host-upload protocols are not yet integrated. Device capabilities also depend on model, firmware, and LAN/Developer Mode settings.

Current resource limits: 600,000 triangles per project, import files up to 100 MB, Boolean operations up to 300,000 input triangles, and up to three million preview segments. External desktop post-processing programs are not executed on iPadOS.

Details: [Desktop parity and validation](docs/desktop-parity.md) · [User guide and workflows](docs/user-guide.md).

## Printer communication

Bambu Cloud print upload and print start were removed at the maintainer's request on December 5, 2026. The app no longer imports slicer certificates/private keys, installs cloud-print certificates on printers, or sends cloud print jobs. Updating from an earlier build removes the retired feature's signing credentials and pending-job record from the app's Keychain entries; original files selected by the user are untouched.

Optional cloud sign-in, linked-printer status and print history remain. Printing uses the local LAN connection through Open Bamboo Networking; non-Bambu printers use G-code export. Local model editing, slicing and preview work without a cloud account.

## Technical architecture

- `app/lib`: Flutter UI, shared Dart domain, project state, tools, device controls.
- `app/ios/Runner`: UIKit/Metal viewport, transform/cut handles, file sharing, camera display, sign-in, Keychain.
- `Core`: C ABI/JSON bridge to the original C++ slicer, model editing, project format; CoreText outlines for text.
- `Core/Networking`: statically linked OBN networking/camera components, Apple HTTPS transport, mobile adapters.
- `scripts`: reproducible source adjustments, preset preparation, native builds, packaging.
- `Vendor/OrcaSlicer`: unchanged Git submodule at `40c05129f566f3aef354ef4f9a6b3761fc678365` (v2.5.3), the active engine and profile source.
- `Vendor/BambuStudio`: retained dependency recipes, supplemental H3C/P3C profiles, and their start-code compatibility definitions, unchanged Git submodule at `cf1945fdbcd4b12545b6c32d6d1bc220a032834e` (02.09.02.62).
- `Vendor/OpenBambooNetworking`: unchanged Git submodule at `7292dc23c492fabc2874ce614690595ef430d779` (v2.4.1).

Apple adaptations are generated in `Build/orca-engine-source` and `Build/network-source`; upstream submodules remain unchanged. Native project/slicing operations are serialized. Networking and camera have separate state. Android is intended to reuse the domain and slicer bridge with its own platform adapters.

## Build it yourself

Prerequisites: macOS, configured Xcode with iOS Simulator, Flutter with Dart SDK **3.12.2 or newer**, Python 3, Git, Perl, and Ruby/Gem. The first native build needs several GB of storage and takes substantially longer than a Flutter-only build. CMake, Ninja, and native dependencies are pinned in the build scripts.

```sh
git clone --recurse-submodules https://github.com/SvenCarstensen/Orca-Slicer-Mobile.git
cd Orca-Slicer-Mobile
python3 -m venv .tools
.tools/bin/pip install cmake==4.5.1 ninja==1.13.2
GEM_HOME="$PWD/.tools/gems" GEM_PATH="$PWD/.tools/gems" gem install xcodeproj --no-document
python3 scripts/prepare_profiles.py
python3 scripts/build_engine.py --sdk iphonesimulator --jobs 8
python3 scripts/build_network.py --sdk iphonesimulator --jobs 8
python3 scripts/prepare_network_assets.py
python3 scripts/prepare_engine_licenses.py
python3 scripts/package_engine.py --sdk iphonesimulator
GEM_HOME="$PWD/.tools/gems" GEM_PATH="$PWD/.tools/gems" ruby scripts/configure_xcode.rb --link-engine
cd app
flutter pub get
flutter build ios --simulator --debug
```

For a physical iPad, run again from the project directory:

```sh
python3 scripts/build_engine.py --sdk iphoneos --jobs 8
python3 scripts/build_network.py --sdk iphoneos --jobs 8
python3 scripts/package_engine.py --sdk iphoneos
cd app
flutter build ios --release --no-codesign
open ios/Runner.xcworkspace
```

The release bundle ID is `de.appcreation.orcamobile`. For a fork, choose your own signing team and bundle ID in Xcode and adjust `scripts/configure_xcode.rb`. The [TestFlight release guide](docs/testflight.md) documents the app-scoped manual signing settings. An unsigned build cannot be installed directly on a physical iPad. TestFlight also requires Apple signing, App Store Connect configuration, and an approved test build; publishing this repository does not complete those steps.

After changes to `Core/`, rebuild and package the native libraries. Run Flutter/Xcode builds that generate the same SwiftPM files sequentially.

## Validation

The Orca migration passes **73 Flutter unit/widget tests** and static analysis. Every one of the **1,209 printer/nozzle presets** loads in the native engine and produces actual G-code for a small test model. Native regression checks cover geometry, painting, modifier volumes, cut connectors, transforms, adaptive layers, multi-material 3MF, preview, offline MQTT/FTPS, both camera protocols and Keychain. Seven Bambu print packages also pass ZIP/metadata/checksum validation. The retired cloud-print implementation and its signing/dispatch test suite have been removed. Eight focused simulator integration checks pass for the removal and retained LAN/camera/account features, along with a native Keychain cleanup test that preserves account sessions. Official web-login interaction is excluded from unattended tests; no real cloud account, printer or AMS is used.

All **19 native UIKit/Metal tests** pass, including touch/Pencil handles and polygon bed rendering/hit testing. The native engine and networking libraries build for simulator and device arm64. Current validation and the earlier Bambu-engine test history are recorded in [desktop parity](docs/desktop-parity.md). No physical-printer compatibility claim is made.

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/orca_regression_test.dart --dart-define=ALL_PRINTER_PROFILES=true -d <iPad-Simulator-ID>
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -destination 'platform=iOS Simulator,id=<iPad-Simulator-ID>' -parallel-testing-enabled NO -only-testing:RunnerTests
```

Automated network checks use local test servers or simulated telemetry. They do not sign in to a real Bambu account or trigger physical prints/heating. The explicitly identified test key pair in `app/integration_test/network_fixture.dart` belongs only to the local test printer and is not a trust anchor for the production app.

## Licensing and attribution

These additions use **AGPL-3.0**, like [OrcaSlicer](https://github.com/OrcaSlicer/OrcaSlicer), [Bambu Studio](https://github.com/bambulab/BambuStudio) and [Open Bamboo Networking](https://github.com/ClusterM/open-bamboo-networking); see [LICENSE](LICENSE). Dependencies retain their respective licenses. License texts are in `app/assets/licenses`, upstream sources, and the app license dialog. `app/assets/profiles/sources.json` records preset provenance.

OrcaSlicer, Bambu Lab, Bambu Studio, and printer brands belong to their respective rights holders. Orca Slicer Mobile is an independent project. The upstream slicer, profiles, and toolbar icons retain their original attribution.

The profile importer records 378 repairs/fallbacks for missing or inconsistent upstream defaults and layer-change code in `app/assets/profiles/sources.json`. A replacement process must explicitly list the exact printer/nozzle; missing filament references fall back to the shared Generic PLA preset. Plate selection follows the machine default and a supported temperature entry in its default material. Per-layer extrusion resets are reconciled with relative/absolute E addressing. The imported machine start/end sequences otherwise remain upstream code. Review material and machine settings before printing.
