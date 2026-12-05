# TestFlight release

This is an independent, unofficial project, not affiliated with or endorsed by OrcaSlicer or Bambu Lab.

## Release identity

- App: **Orca Slicer Mobile**
- Bundle ID: `de.appcreation.orcamobile`
- App Store Connect app ID: `6843335778`
- Uploaded Orca tester build: **0.4.0 (7)**
- Platform: iPad only, iPadOS 18.0 or later, arm64; testing targets are Apple-silicon 11-inch and 13-inch iPads.
- Price intention: free. Android is planned, not part of this build.

The former Apple app record (`6842894550`, `de.appcreation.bambustudioipad`) was removed on December 5, 2026. Its Bambu-based 0.3.0 (5) upload and review state are historical. The new **Orca Slicer Mobile** record uses its own bundle identifier and the **Orca Slicer Mobile TestFlight 2026** App Store provisioning profile. This is a separate installation and does not inherit the previous app's data or review approval.

Build **0.4.0 (7)** was archived, signed and uploaded successfully on December 5, 2026 at 20:17 CET. It removes Bambu Cloud print upload/start and signing credentials. Apple processing is complete and the replacement build was submitted for external Beta App Review on December 5, 2026. Its verified status is **Waiting for Review**. The English beta description and review notes are saved and describe the removal. The superseded build **0.4.0 (6)** was removed from both tester groups and withdrawn from Beta App Review; it has no assigned groups or individual testers.

Standard encryption outside Apple's operating system remains in the binary for LAN, camera and account connections. Build 7 has saved, accepted export-compliance answers for standard encryption outside Apple’s operating system and **No** distribution in France. Review sign-in is marked not required because local preparation, slicing and preview need no account.

For this beta, invite only testers outside France and confirm eligibility before adding them. The export-compliance answer records the distribution scope; it is not evidence that TestFlight applies a geographic installation block. Keep invitations controlled and do not publish an unrestricted signup link. No ANSSI declaration has been filed. Reassess the French requirements before expanding testing to France.

## Build 7 update

Build **0.4.0 (7)** removes Bambu Cloud upload/start and signing-key import. Account sign-in, status, history and LAN printing remain. Validation passes: 73 Flutter tests, static analysis, eight focused simulator integration tests (one interactive-login test intentionally skipped), and a native Keychain cleanup test. Simulator and device networking libraries rebuild without the cloud-print/signing objects. The replacement TestFlight archive is signed and uploaded. Build 6 has been withdrawn; its review does not apply to build 7.

## Beta description

Orca Slicer Mobile is a free, independent, unofficial iPad slicer project. It is not made by, affiliated with, or endorsed by OrcaSlicer or Bambu Lab.

This first beta brings model preparation, local slicing, and 3D toolpath preview to the iPad without a desktop companion. It includes touch and Apple Pencil controls, move/rotate/scale handles, painting, modifier volumes, cut tools and connectors, multiple plates, and a two-handle layer preview. Optional LAN printer controls, camera streams, AMS tools, and Bambu account features are under active development.

This is an early development snapshot, not complete desktop feature parity. Validation so far is automated and simulator-based; real iPad, Apple Pencil, printer, AMS, and firmware combinations need testing. Bambu Cloud print upload and start have been removed; print transfer uses LAN. Android is planned for later. Source code and known limitations are available on GitHub.

## What to test

This beta is not available to testers in France. The saved export-compliance answers and build-specific testing instructions record this scope.

1. Launch on an 11-inch or 13-inch Apple-silicon iPad and check layout in both orientations.
2. Import a small STL or 3MF, or add a primitive. Move, rotate, and scale models with touch and Apple Pencil, including multiple selections.
3. Try painting, modifier volumes, cut-plane handles, and connector placement. Save and reopen a project.
4. Slice a small model locally. Rotate the Preview bed and adjust both layer-slider handles; only layers within the interval should be visible.
5. If you own a supported printer, optionally test LAN connection, status, camera, AMS controls, and file transfer. Check printer/material/profile settings and inspect the preview before starting a physical print. Physical-device compatibility has not yet been validated.
6. Report the iPad model, iPadOS version, printer and firmware if relevant, reproduction steps, and a screenshot. Do not include account tokens or printer access codes.

Feedback: mail@appcreation.de. Use TestFlight feedback or a GitHub issue for non-sensitive reports.

## Review notes

No account or printer is required for the core app. Open Prepare, use Add primitive to add a cube (or import an STL), then Slice plate and open Preview. Rotate the bed and use the two layer handles. Project import/export uses the system file picker/share sheet. Device and cloud features are optional and require the reviewer's own compatible printer or Bambu account; no shared account is supplied. Bambu Cloud printing is not included; printer upload and start use LAN. No desktop application or external executable download is required for local slicing.

## Release preparation

Build the native `iphoneos` dependencies, engine, and networking libraries using the repository build scripts, then package `Build/iphoneos/libPlateBambu.a`. Run `scripts/configure_xcode.rb --link-engine` with the project's Ruby gems, and `flutter build ios --release --no-codesign` from `app` to generate the Flutter release configuration.

Archive `Runner` from `app/ios/Runner.xcworkspace` for `generic/platform=iOS` with the distribution identity and matching App Store profile installed locally. Export with `method=app-store-connect`, the signing team and profile, `manageAppVersionAndBuildNumber=false`, and `testFlightInternalTestingOnly=false` so the build remains eligible for external testing. Keep credentials, profiles, archives, IPA files, and distribution logs outside Git under `Build/testflight/`.

From the repository root, after generating the Flutter release configuration:

```sh
xcodebuild -workspace app/ios/Runner.xcworkspace -scheme Runner \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath Build/testflight/0.4.0-7/OrcaSlicerMobile.xcarchive archive \
  BAMBU_SIGNING_TEAM=YOUR_TEAM_ID \
  BAMBU_PROVISIONING_PROFILE='Your App Store profile name'
```

The `BAMBU_` build settings apply only to Runner. Do not pass a global `PROVISIONING_PROFILE_SPECIFIER`: Swift package resource bundles do not accept provisioning profiles. The repository does not contain an Apple signing certificate or private key.

The app privacy manifest declares file metadata access for app-container and user-selected files, elapsed-time measurements for local processing/network timers, and disk-space checks before writing temporary files (`Model::get_backup_path`). Flutter and plugins supply their own manifests. See [privacy information](privacy.md). Encryption uses standard TLS and authentication code, including bundled OpenSSL, so export compliance must be answered for the actual binary; it must not be described as using only operating-system encryption. No blanket encryption exemption is hard-coded into Info.plist.

## Verification

The new app record, App Store provisioning profile, archive signature and bundle/version are verified. The release is iPad-only, arm64, iPadOS 18.0+, version 0.4.0 (7), and uses `lib/main.dart` without integration-test defines. Xcode reports `ARCHIVE SUCCEEDED` and `EXPORT SUCCEEDED` for the upload. Source commit: `10d807c0b8f9ed3621ca7662e63ac9f1b3fcf1de`. The device archive contains no former cloud-print certificate-install, PEM import or signing implementation.

The build 6 migration passed 79 Flutter unit/widget tests, static analysis, all 1,209 native machine-profile slicing checks, 19 UIKit/Metal tests, seven Bambu archive/checksum checks and 130 standalone cloud protocol/crypto checks. Existing editing, project, device and camera regressions pass after adapting tilted-object test fixtures to Orca's support requirements. Real devices and printers remain untested. Historical 0.3.0 (5) review results do not transfer to the new app.

Build 7 is assigned to **Internal validation** and **Early testers (outside France)**; both groups contain zero testers. Internal automatic distribution and automatic tester notification for this external submission are disabled. The external group has no public link. Build 6 remains unassigned and was withdrawn from review. No testers have been invited through this update. After Apple approves build 7, enable external testing and invite only eligible testers outside France.
