> **Unofficial, independent community project. This is not a Bambu Lab project. It is not developed, officially supported, or endorsed by Bambu Lab.**

# Open Bamboo Slicer

Previously named **Bambu Studio for iPad**. The project was renamed on December 5, 2026; the new name also covers the planned Android version. The already-uploaded TestFlight build 0.3.0 (5) still contains the former name; the new name applies to subsequent builds.

A standalone slicer for **11-inch and 13-inch Apple Silicon iPads running iPadOS 18 or later**, with a Flutter interface and the original Bambu Studio C++ slicing engine. Model processing and slicing run locally on the iPad; no running desktop application or slicing server is required.

The app will be **free**. An **Android version is planned**, but only the iPad platform integration is implemented today. The app interface and project documentation are in **English**, which is also the language for future documentation.

## Early development snapshot — testers wanted

**Development snapshot updated December 5, 2026; latest uploaded build: 0.3.0 (5).** This is an initial public development snapshot, not a finished product or a complete replacement for desktop Bambu Studio. Validation so far uses automated tests and the iPad Simulator. Real iPads, Apple Pencil, and the different printer/firmware combinations need further testing.

**Interested in trying it? Contact the maintainer for a TestFlight invitation.** Register your interest in a [GitHub issue](https://github.com/SvenCarstensen/Open-Bamboo-Slicer/issues). **This first beta excludes testers in France.** The maintainer can invite eligible testers once a test build is approved. There is no public TestFlight link. The first signed tester build, **0.3.0 (5)**, was uploaded to App Store Connect on December 4, 2026, and has now been submitted to Beta App Review for the **Early iPad Testers** group. Its last verified status on December 4 was **Waiting for Review**. Export-compliance answers have been saved for distribution outside France; Approval must be confirmed before external invitations. See the [TestFlight release notes](docs/testflight.md) and [privacy information](docs/privacy.md).

Please include your iPad model, iPadOS version, printer model, and firmware. Feedback on interaction, import/export, slicing, LAN connectivity, AMS, and camera behavior is welcome. Report bugs with reproducible steps and, where useful, a non-confidential model file. Please do not post invitation email addresses or credentials in public issues.

## Screenshots

Five genuine captures of the English app running in the **13-inch iPad Simulator**. These demonstrate the current interface, not physical printer or Apple Pencil validation. The device screen is intentionally disconnected.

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

## Current capabilities

| Area | Implemented in this snapshot | Limits / remaining work |
| --- | --- | --- |
| Workspace | Desktop-style Prepare, Preview, Device, Project, and Calibration tabs; multiple plates/objects; undo/redo; long-press plate menu; automatic arrangement/orientation; object labels | Not full desktop feature parity |
| Touch and Apple Pencil | Hold and drag; direct move, rotate, and scale handles for single or multiple selections; copy/paste, center, fit, align, distribute | Input paths checked automatically and in the simulator; physical Pencil testing pending |
| Model editing | Primitives and extruded text; Boolean union, difference, intersection; simplification; splitting; adaptive layer heights | No text on curved surfaces, manually painted layer height curve, or several other desktop tools |
| Painting and volumes | Filament, support, seam, and fuzzy skin painting; editable parts, negative volumes, parameter modifiers, support enforcers/blockers | Paints existing triangles; no Smart Fill or adaptive brush subdivision |
| Cuts and connectors | Interactive tilted cut plane; touch/Pencil handles; up to 16 positionable dowels with sockets; one movable/rotatable through dovetail; numeric fit clearances | Parent objects without additional volumes only; cuts reset painting and layer profiles, with undo; printed fits not yet tested |
| Files and projects | STL import/export; native readers for 3MF, STEP, OBJ, AMF, SVG; iPad 3MF preserves plates, transforms, presets, filaments, painting, volumes, settings | STEP/OBJ/AMF need more test files. Desktop 3MF import does not preserve all presets, painting, modifiers, or assets. iPad plate mapping uses a custom 3MF extension |
| Presets and slicing | 64 printer/nozzle presets, 265 process presets, 2,247 filament presets from pinned upstream; up to 16 project filaments; local user presets; native slicing of all plates; G-code and Bambu `.gcode.3mf` | Preset availability is not physical compatibility validation. No automatic AMS preset matching or complete multi-nozzle mapping |
| Preview | Actual G-code moves; rotatable 3D and top views; **two layer handles** with inclusive lower/upper bounds; colors by line type, filament, speed; travel moves | Lines rather than volumetric extrusion tubes; additional desktop filters, pause/color-change editing, detailed costs missing |
| LAN and AMS | Open Bamboo Networking MQTT/TLS, status, temperatures, fans, lights, speed, pause/resume/cancel; FTPS upload/start; AMS mapping, load/unload, RFID, spool options | Checked against local test servers; physical printer/firmware tests pending. One active connection, manual IP/serial; no file download/deletion |
| AMS drying | Detected AMS 2 Pro and AMS HT; temperature, humidity, time remaining, blocking reasons; start/stop gated by firmware telemetry | Offline validation only, no real heating test. No start during printing, rack/multizone dryers, or humidity-controlled programs |
| Camera | LAN MJPEG and RTSPS/H.264; full screen and reception diagnostics; printer recording/timelapse controls | Local test streams checked; physical cameras/firmware pending. No cloud live camera, local iPad recording, or media management |
| Cloud | Global/China web sign-in, token refresh, iOS Keychain, account devices, telemetry, print history; prepared upload/start code | **Cloud printing is not currently available:** an officially accepted mobile print identity/API is missing. Real account/cloud tests pending; no MakerWorld/preset synchronization |
| Calibration | Dimensional cube; commands for internal bed, vibration, motor noise calibration | Commands checked offline; flow/pressure-advance test series and other device-specific assistants missing |
| Android | Reusable Flutter UI, Dart domain, native C ABI | NDK build, GPU/camera/login adapters, Keystore, device testing not implemented |

The requested **P1S, P2S, X1 Carbon, H2D, H3C, A1, and A1 mini** are in the preset catalog. Broad Bambu printer support is the goal; this does not claim successful testing on every model. Device capabilities also depend on model, firmware, and LAN/Developer Mode settings.

Current resource limits: 600,000 triangles per project, import files up to 100 MB, Boolean operations up to 300,000 input triangles, and up to three million preview segments. External desktop post-processing programs are not executed on iPadOS.

Details: [Desktop parity and validation](docs/desktop-parity.md) · [User guide and workflows](docs/user-guide.md).

## Cloud printing and the Bambu Lab inquiry

Cloud sign-in and cloud print authorization are separate operations. An account token alone is insufficient for the implemented signed print-start flow. The code can validate a slicer certificate, private key, and revocation list, but contains **no production private slicer keys** and supplies no officially approved mobile cloud-print identity.

A partnership inquiry for an official cloud interface for this free iPad app and the planned Android version has been sent to Bambu Lab; a response is pending. Until this is resolved, cloud printing is not advertised as available. Local model editing, slicing, and the LAN implementation do not require this cloud identity.

## Technical architecture

- `app/lib`: Flutter UI, shared Dart domain, project state, tools, device controls.
- `app/ios/Runner`: UIKit/Metal viewport, transform/cut handles, file sharing, camera display, sign-in, Keychain.
- `Core`: C ABI/JSON bridge to the original C++ slicer, model editing, project format; CoreText outlines for text.
- `Core/Networking`: statically linked OBN networking/camera components, Apple HTTPS transport, mobile adapters.
- `scripts`: reproducible source adjustments, preset preparation, native builds, packaging.
- `Vendor/BambuStudio`: unchanged Git submodule at `cf1945fdbcd4b12545b6c32d6d1bc220a032834e` (02.09.02.62).
- `Vendor/OpenBambooNetworking`: unchanged Git submodule at `7292dc23c492fabc2874ce614690595ef430d779` (v2.4.1).

Apple adaptations are generated in `Build/engine-source` and `Build/network-source`; upstream submodules remain unchanged. Native project/slicing operations are serialized. Networking and camera have separate state. Android is intended to reuse the domain and slicer bridge with its own platform adapters.

## Build it yourself

Prerequisites: macOS, configured Xcode with iOS Simulator, Flutter with Dart SDK **3.12.2 or newer**, Python 3, Git, Perl, and Ruby/Gem. The first native build needs several GB of storage and takes substantially longer than a Flutter-only build. CMake, Ninja, and native dependencies are pinned in the build scripts.

```sh
git clone --recurse-submodules https://github.com/SvenCarstensen/Open-Bamboo-Slicer.git
cd Open-Bamboo-Slicer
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

For a physical iPad, run again from the project directory:

```sh
python3 scripts/build_engine.py --sdk iphoneos --jobs 8
python3 scripts/build_network.py --sdk iphoneos --jobs 8
python3 scripts/package_engine.py --sdk iphoneos
cd app
flutter build ios --release --no-codesign
open ios/Runner.xcworkspace
```

The release bundle ID is `de.appcreation.bambustudioipad`. For a fork, choose your own signing team and bundle ID in Xcode and adjust `scripts/configure_xcode.rb`. The [TestFlight release guide](docs/testflight.md) documents the app-scoped manual signing settings. An unsigned build cannot be installed directly on a physical iPad. TestFlight also requires Apple signing, App Store Connect configuration, and an approved test build; publishing this repository does not complete those steps.

After changes to `Core/`, rebuild and package the native libraries. Run Flutter/Xcode builds that generate the same SwiftPM files sequentially.

## Validation

The December 5 **Open Bamboo Slicer** rename passed `flutter analyze`, **75 unit/widget tests**, and **six native slicing integration tests** on the 13-inch iPad Simulator. The slicing checks verify the new G-code producer name and preview compatibility with both desktop and pre-rename iPad exports. The documentation capture integration also passed and regenerated all five screenshots with the new app name. The bundle ID is unchanged. No renamed device archive or replacement TestFlight upload was produced in this update.

The English UI/documentation update passed **`flutter analyze` with no issues, 75 unit/widget tests**, a normal simulator debug build and a **13-inch simulator integration run** covering the real Metal viewport, transforms, cut controls, native slicing, full/ranged previews, and the disconnected device screen. Native simulator libraries were rebuilt with English errors. Screenshots use the actual simulator compositor; account storage reads are suppressed only in the capture harness, preserving any existing credentials. The system status-bar date follows the simulator system language.

The December 4 layer-range snapshot passed `flutter analyze`, **75 unit/widget tests**, and a simulator debug build. The five focused preview tests cover touch/stylus input, rotation/zoom, and the actual rendered layers at both handles, including a single layer. Manual checks in the 13-inch simulator selected layers 29–71 and then restored the full model (1–100).

The preceding connector snapshot that day passed **18 native UIKit/Metal tests and eight simulator integration tests**, native simulator/device builds, and an unsigned device release build. That device release was not repeated after the subsequent preview changes. Other geometry, network, camera, and cloud-protocol test results are recorded in the [validation history](docs/desktop-parity.md).

```sh
cd app
flutter analyze
flutter test
flutter test integration_test/cut_connector_test.dart -d <iPad-Simulator-ID>
flutter test integration_test/model_editing_test.dart integration_test/cut_plane_test.dart -d <iPad-Simulator-ID>
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -destination 'platform=iOS Simulator,id=<iPad-Simulator-ID>' -parallel-testing-enabled NO -only-testing:RunnerTests CODE_SIGNING_ALLOWED=NO
```

Automated network checks use local test servers or simulated telemetry. They do not sign in to a real Bambu account or trigger physical prints/heating. The explicitly identified test key pair in `app/integration_test/network_fixture.dart` belongs only to the local test printer and is not a trust anchor for the production app.

## Licensing and attribution

These additions use **AGPL-3.0**, like [Bambu Studio](https://github.com/bambulab/BambuStudio) and [Open Bamboo Networking](https://github.com/ClusterM/open-bamboo-networking); see [LICENSE](LICENSE). Dependencies retain their respective licenses. License texts are in `app/assets/licenses`, upstream sources, and the app license dialog. `app/assets/profiles/sources.json` records preset provenance.

Bambu Lab and Bambu Studio are names belonging to their respective rights holders. Open Bamboo Slicer is an independent project with no official Bambu Lab affiliation.
