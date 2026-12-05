# User guide and workflows

This is an early development snapshot. See the [README](../README.md) and [desktop parity report](desktop-parity.md) for current capabilities and limitations. The app and documentation use English.

## Printer and material profiles

Choose the printer button in Prepare to search by manufacturer, model or nozzle. The catalog contains all 1,201 registered OrcaSlicer 2.5.3 printer/nozzle presets plus eight Bambu H3C/P3C additions. Processes and materials load for the selected manufacturer. Round beds and printers with a centered origin are shown using their actual outline; the exported G-code uses the printer's physical coordinates.

Select the intended nozzle, process, material and plate type before slicing. Profile presence does not imply a physical printer has been tested. Bambu profiles can create a printer package for the optional Open Bamboo Networking connection. Other printers currently export standard G-code for transfer using their usual workflow.

Orca rejects objects with an empty first layer. If a tilted object only touches the bed at a point or edge, enable supports, orient it on a suitable face, or cut the bottom before slicing again. The app preserves the native check and shows its per-object explanation.

## Workspace and transformations

Touch and hold an object for approximately 0.35 seconds with a finger or Apple Pencil, then drag it on the plate. Height and orientation are preserved; releasing creates one undo step. A brief drag rotates the view, and two fingers zoom. **New project** opens an empty plate without an import overlay. **Import** and **Example cube** remain available in the toolbar.

Select one object, or use **Select all** in the plate menu, then activate **Move**, **Rotate**, or **Scale**. Red/green/blue represent X/Y/Z. Arrows move along printer axes; rings rotate about those axes through the model center. Square handles scale along local model axes; the white XYZ handle scales uniformly. Touch targets are at least 44 points wide. Camera-parallel axes use offset handles with dashed connections. Drag a handle directly, without holding first; an overlay displays millimeters, degrees, or percentages. Tap the active tool again to hide its handles.

For multiple objects, handles appear at the center of the combined world bounds. Move, rotate, axis scaling, and uniform scaling affect the whole selection, including spacing. Group scaling uses printer axes. **Enter transform values** displays absolute values for individual objects and relative changes for groups.

Rotation and scaling preserve the model/selection center; height remains editable. **Drop to bed** restores bed contact. Native GPU previews do not modify geometry buffers. Releasing commits one undo step and invalidates outdated slices. Cancellation, zoom during a gesture, selection/tool changes, new scene data, or backgrounding discard the active preview. Shared Dart logic applies the whole selection atomically, preserving mirroring and object settings for 3MF and slicing. Nonuniform group scaling of rotated objects can produce shear, which is baked exactly into new local geometry; undo restores the original buffers. Uniform and axis-aligned scaling remain normal scale values. Unselected objects and other plates remain unchanged. Selection and scene revision are both checked at release.

## Plate menu and labels

Touch and hold an empty plate area to open its menu: select/delete all, arrange, expand/collapse the object list, remove/reorder plates, add primitives/text, edit the name, and lock. The corresponding desktop-style icons are beside the plate. Locking prevents automatic arrangement/orientation but allows manual editing. Plate name, order, and lock state support undo/redo and iPad 3MF persistence. Plate settings currently contain the name and lock.

**Auto orient** uses the original Bambu algorithm to minimize support area, considering the preset overhang angle and auxiliary fan. It processes printable objects on the active unlocked plate in the background, retains their XY centers, and places them on the bed. Geometry, scale, mirroring, and settings remain editable. Results commit together in one undo step. Cancellation waits for the current object, then discards all intermediate results; invalid models also leave the plate unchanged. Use **Arrange** afterward to resolve any overlaps.

**Show layer labels** displays object names on models, as in the desktop command. Labels follow the camera and objects, indicate selection, and do not intercept touch/Pencil input. Toggling them does not change the project or slicing result.

## Selection, presets, and multiple plates

**Multi-select** toggles objects into/out of the selection by tapping either the viewport or object list. **Selection tools** provides an in-app clipboard, center, fit, align/distribute, and move to another plate. Cmd+A/C/X/V and Escape are supported. **Duplicate** and **Drop to bed** apply to the whole selection. This clipboard is not system-wide 3MF exchange.

Under **Model tools**, **Adaptive layer heights** uses the original Bambu algorithm with quality/speed and smoothing controls. The saved curve is displayed and preserved in 3MF. Printer changes, rotation, scaling, and geometry changes remove affected curves; recalculate them for the new geometry. **Simplify model** uses the original quadric method and supports undo.

The save icon beside Process or Filament creates a user preset from the effective settings. Preset selection marks user presets and allows deletion. **Project** imports/exports the local library. Imports create independent copies. The library uses an app-specific JSON format and does not synchronize with the Bambu account.

**Slice all plates**, beside **Slice plate** and in Project, skips empty plates and creates separate G-code/3MF packages and previews. Preview includes a plate selector. Cancellation preserves completed plates; later scene/settings edits invalidate result mappings. **Export completed plates** opens the share sheet with individual packages and does not start a print.

## Painting, volumes, and cutting

**Paint model** supports filament, support, seam, and fuzzy skin painting on existing triangles, with radius, eraser, and undo. Two fingers move the view. Marks reach the original slicer and standard Bambu 3MF data, not only the iPad metadata. Adaptive subdivision and Smart Fill are not implemented.

Additional parts, negative volumes, parameter modifiers, and support enforcers/blockers remain individually editable with handles and follow their parent. Infill density and wall loops can be set locally; other valid settings are available under Object. STL export of projects with additional volumes is rejected with a recommendation to save 3MF, so cutouts/local settings are not silently lost. Lossless re-import applies to the app's own projects, not arbitrary desktop 3MF files.

**Cut** and **Advanced cut / connectors** open an interactive mode for one printable parent without additional volumes. XYZ arrows move the plane; X/Y rings tilt it. Yellow shows the plane/intersection, blue the upper half, orange the lower half. **Cut options** provides numeric position/tilt, which halves to keep, and **Lay on cut faces**. **Reset cut plane** restores a horizontal plane through the center while preserving connector options.

Choose **Dowels** or **Dovetail**, then **Position connectors**. Drag numbered markers on the plane, or use local U/V handles. Up to 16 dowels are supported; at least one remains while that type is active. Select a marker or **Dowel 1 …** in the toolbar, then add/remove/move it. Numeric options edit only the selected position; diameter, insertion depth, and clearance apply to all dowels. The orange handle rotates the single through dovetail. Width is its narrow side, height its full joint height; the halves slide together sideways. Position, flank angle, direction, width clearance, and depth clearance are adjustable.

Handles have 44-point targets. On nearly edge-on planes, free dragging follows the visible axis; offset U/V handles expose the other axis. U/V are plane axes, not bed X/Y. The preview and native cut use the same explicit basis, including tilted/downward-facing planes. The model changes only when **Cut** is pressed, in one undo step. Cancel/Escape discards the draft. Selection, plate/tab, or geometry changes leave cut mode. Camera, zoom, resize, or background changes cancel an active gesture but preserve its last committed draft. Scene/draft revisions reject late callbacks.

Cuts outside model bounds, overlapping dowels, and sockets outside the bounds disable cutting. Native geometry validation also requires sufficient material over the insertion depth in both halves, so cavities or unsuitable cross-sections may be rejected at execution. Cuts reset painting and layer-height curves; undo restores them. Arrange the parts afterward. Printed connector fits still need physical testing.

## Preview

Preview opens in 3D after slicing or G-code import. Drag with a finger/Pencil to rotate the bed and toolpaths, pinch to zoom. **Top view** switches to flat panning; **3D** returns to rotation. **Reset view** restores the starting perspective and zoom without changing layer selection.

The vertical slider has two handles. The lower handle selects the first visible layer, the upper handle the last; both are included. The full range shows the complete model. Moving the handles together shows one layer; they can be separated again. A one-layer result remains visible with the slider disabled. Layers outside the range are hidden, and selected layers retain full color. The layer and Z ranges are shown. Camera changes do not alter the range, and preview changes do not alter the model or print file.

## Direct printer communication

The app statically links [Open Bamboo Networking](https://github.com/ClusterM/open-bamboo-networking), v2.4.1, commit `7292dc23c492fabc2874ce614690595ef430d779`. MQTT, FTPS, TLS verification, cloud authentication/session, MJPEG/RTSPS, SSDP parsing, and print-command generation come from OBN. HTTPS uses an Apple transport for OBN's original HTTP contract.

In Device, enter IP address, serial number, and LAN access code. Configure the reachable printer for LAN/Developer Mode as required by its firmware. OBN describes Developer Mode as required for unsigned LAN print commands on current firmware. LAN does not use private Bambu slicer credentials. The bundled **public** `printer.cer` verifies the printer CA and supplied serial number; TLS verification is not disabled.

**Upload only** saves the sliced file. **Print plate** displays printer/profile, process, material, and filament sources before sending. A sent command is distinguished from the printer response. The access code stays in memory. Backgrounding disconnects and cancels uploads; an already-started print continues on the printer. Reconnect after returning.

Passive SSDP discovery exists at the native interface, but the UI uses manual addresses pending iOS multicast entitlement checks. Port-6000 file management and automatic AMS preset matching are not integrated.

AMS includes load/unload with a temperature dialog and optional extruder, RFID rereading, reader settings, automatic spool switching, and current-operation controls. Load/unload, RFID, and reader settings are blocked during printing. Offline command checks cover AMS addresses 0–15 and slots 0–3. “Sent” does not confirm execution.

Detected AMS 2 Pro (45–65 °C) and AMS HT (45–85 °C) support drying start/stop, material, duration (1–72 hours), and telemetry. Firmware capability and blocking reasons are checked before sending. Settings must suit every loaded filament and spool. Drying continues on the printer after the app closes. Rack dryers, spool rotation, and starting drying during printing remain unsupported. Physical hardware/firmware validation is pending.

## Camera and account sign-in

**Start live view** in the connected device panel starts the LAN camera. Automatic mode chooses MJPEG for P1/A1 and RTSPS for X1/X2/P2/P3/H2/H3; it can be overridden. TLS verifies printer CA and serial number. H.264 is rendered natively; permission for the iPad's own camera is unnecessary. Disconnecting or backgrounding closes the stream.

Full screen and reception diagnostics are available. Recording/timelapse commands target storage on the printer; availability depends on model, media, and job. The cloud panel offers paginated print history with a device filter. These workflows still need real-device/account testing.

**Sign in with Bambu Lab** opens the official login page in a dedicated web view without persistent web cookies. Password and two-factor authentication remain on that page. Native messages are accepted only from the main HTTPS frame on a Bambu domain. The system-browser callback is limited to `127.0.0.1`, a random path, and five minutes. A confirmed account profile is required before saving the session. Access/refresh tokens use iOS Keychain `WhenUnlockedThisDeviceOnly`, not project settings. After restart, use **Load printers** to reconnect to the cloud. Backgrounding disconnects cloud MQTT.

### Cloud upload and print start: prepared implementation

**Not currently available as usable cloud printing.** An officially accepted mobile identity/API is missing; a Bambu Lab partnership response is pending. This section documents offline-tested code, not a confirmed end-user setup procedure.

**Set up cloud printing** provides combined import of `slicer_cert.pem`, `slicer_key.pem`, and `slicer_crl.pem` from Files. After sign-in and **Load printers**, **Print via cloud** is intended for compatible account devices, but requires an identity accepted by the service. Its dialog lists target, preset, filaments, and AMS sources; **Upload and start print** submits. No desktop agent is involved. Unlike LAN **Upload only**, this cloud flow uploads and starts printing.

According to [OBN's cloud-mode documentation](https://github.com/ClusterM/open-bamboo-networking#option-b-cloud-mode-without-developer-mode), private slicer credentials are required. The app neither supplies nor obtains them. A self-generated certificate or account token is not a substitute for an accepted slicer identity. The key must match the certificate chain and be unencrypted RSA PEM with at least 2048 bits. Local checks cover parsing, validity period, signature usage, key match, CRL issuer, and revocation. When the issuer certificate is provided, leaf/CRL signatures are verified. An expired CRL nextUpdate produces a warning following OBN; an expired/revoked leaf is rejected. Local validation does not establish Bambu's trust.

PEM data is stored separately from account sessions in Keychain `WhenUnlockedThisDeviceOnly`. The private key is read only for the operation and excluded from projects, logs, and uploads. **Remove slicer files** deletes the imported set. Validation is repeated before each job; the original user-selected files remain in place.

The prepared flow checks account ownership, online status, and model; installs public certificate/CRL through cloud MQTT `security.app_cert_install` with `c_type=studio` and `c_capability=1`; waits for matching positive acknowledgment; creates the project; uploads the configuration 3MF and waits for processing; uploads print 3MF; registers URL/MD5; and sends exactly one `POST /my/task` with `mode=cloud_file`. There is no additional MQTT print-start command. Following OBN, the complete package also serves as configuration 3MF, resulting in two streamed uploads, each limited to 512 MB. HTTPS uses system trust without redirects or disabled TLS checks; S3 receives neither account nor signing credentials.

OBN's HTTP proof of possession uses raw RSA/PKCS#1-v1.5 on the current Unix time in milliseconds and an `issuer:serial` certificate identifier. Upload/dispatch use consistent Apple OS headers and `X-BBL-Client-Name: BambuStudio`; OBN documents rejection of its default client name. Acceptance of an imported identity and platform association must be checked with Bambu. Arbitrary credentials from other platforms are not a confirmed substitute; the account token remains a separate credential.

Progress and cancellation are visible. Backgrounding cancels transfer. After print-start POST begins, cancellation/lost responses cannot prove that no print started: the app reports uncertainty, stores the last job without secrets in Keychain, and blocks resending until **Printer status checked**. Dispatch is never automatically retried. Printer feedback remains authoritative even after cloud acceptance. Cancelling the app does not stop an already-started physical print.

Cloud printing has been checked against local protocol responses and test certificates, **not a real Bambu account, production slicer credentials, or physical printer firmware**. Firmware without the certificate-acknowledgment flow needs compatibility work. Multiple physical nozzles/extruders remain limited, and remote camera is not integrated.

Run `python3 scripts/test_cloud_network.py` for reproducible offline checks. It creates temporary identities only in `Build/cloud-tests` and checks X.509/RSA processing, protocol ordering, AMS, failures, cancellation, and uncertain dispatch. Test identities are never sent to Bambu. `app/integration_test/cloud_print_test.dart` uses `Build/cloud-tests/dart-defines.json` via `--dart-define-from-file` to check native validation, Keychain, and UI. Normal builds do not receive those test definitions.
