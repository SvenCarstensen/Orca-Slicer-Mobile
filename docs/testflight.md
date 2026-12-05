# TestFlight release

This is an independent, unofficial project, not a Bambu Lab product or endorsement.

## Release identity

- App: **Open Bamboo Slicer**
- Bundle ID: `de.appcreation.bambustudioipad`
- App Store Connect app ID: `6842894550`
- Initial tester build: **0.3.0 (5)**
- Platform: iPad only, iPadOS 18.0 or later, arm64; testing targets are Apple-silicon 11-inch and 13-inch iPads.
- Price intention: free. Android is planned, not part of this build.

The project was renamed to **Open Bamboo Slicer** on December 5, 2026. Already-uploaded build 0.3.0 (5) contains the former **Bambu Studio for iPad** name in its binary; the renamed interface and executable apply to newly built versions. The existing bundle ID is retained so installations, app data, Keychain entries and the App Store Connect record continue to belong to the same app.

App Store Connect metadata still requires the name change after signing in again; the December 5 check reached the Apple sign-in screen. No replacement TestFlight binary was uploaded as part of this rename.

The App Store Connect record and App Store distribution profile are configured. Builds 4 and 5 were uploaded successfully on December 4, 2026. **Use build 5**: it supersedes build 4 with the native slicer's disk-space API declaration. The external group **Early iPad Testers** and the internal group **Internal Validation** are configured, with no testers invited. English beta metadata and review contact details are saved. Apple processing is complete for build 5. Following the maintainer's revised scope, **France is excluded from this first beta**. Standard encryption outside Apple's OS remains correctly declared, and the France distribution question is saved as **No**. Build 5 is assigned to **Early iPad Testers** and was submitted to Beta App Review on December 4, 2026. Its last verified status on December 4 was **Waiting for Review**. Automatic tester notification was left off, and no public invitation link exists. See [export compliance](export-compliance.md). Apple approval is still required before external installation.

For this beta, invite only testers outside France and confirm eligibility before adding them. The export-compliance answer records the distribution scope; it is not evidence that TestFlight applies a geographic installation block. Keep invitations controlled and do not publish an unrestricted signup link. No ANSSI declaration has been filed. Reassess the French requirements before expanding testing to France.

## Beta description

Open Bamboo Slicer is a free, independent, unofficial iPad slicer project. It is not made by, affiliated with, or endorsed by Bambu Lab.

This first beta brings model preparation, local slicing, and 3D toolpath preview to the iPad without a desktop companion. It includes touch and Apple Pencil controls, move/rotate/scale handles, painting, modifier volumes, cut tools and connectors, multiple plates, and a two-handle layer preview. Optional LAN printer controls, camera streams, AMS tools, and Bambu account features are under active development.

This is an early development snapshot, not complete desktop feature parity. Validation so far is automated and simulator-based; real iPad, Apple Pencil, printer, AMS, and firmware combinations need testing. Cloud printing is unavailable pending an official mobile identity or interface. Android is planned for later. Source code and known limitations are available on GitHub.

## What to test

This beta is not available to testers in France. This restriction is also saved in build 5's TestFlight testing instructions.

1. Launch on an 11-inch or 13-inch Apple-silicon iPad and check layout in both orientations.
2. Import a small STL or 3MF, or add a primitive. Move, rotate, and scale models with touch and Apple Pencil, including multiple selections.
3. Try painting, modifier volumes, cut-plane handles, and connector placement. Save and reopen a project.
4. Slice a small model locally. Rotate the Preview bed and adjust both layer-slider handles; only layers within the interval should be visible.
5. If you own a supported printer, optionally test LAN connection, status, camera, AMS controls, and file transfer. Check printer/material/profile settings and inspect the preview before starting a physical print. Physical-device compatibility has not yet been validated.
6. Report the iPad model, iPadOS version, printer and firmware if relevant, reproduction steps, and a screenshot. Do not include account tokens or printer access codes.

Feedback: mail@appcreation.de. Use TestFlight feedback or a GitHub issue for non-sensitive reports.

## Review notes

No account or printer is required for the core app. Open Prepare, use Add primitive to add a cube (or import an STL), then Slice plate and open Preview. Rotate the bed and use the two layer handles. Project import/export uses the system file picker/share sheet. Device and cloud features are optional and require the reviewer's own compatible printer or Bambu account; no shared account is supplied. Cloud print is intentionally unavailable without an accepted mobile application identity. No desktop application or external executable download is required for local slicing.

## Release preparation

Build the native `iphoneos` dependencies, engine, and networking libraries using the repository build scripts, then package `Build/iphoneos/libPlateBambu.a`. Run `scripts/configure_xcode.rb --link-engine` with the project's Ruby gems, and `flutter build ios --release --no-codesign` from `app` to generate the Flutter release configuration.

Archive `Runner` from `app/ios/Runner.xcworkspace` for `generic/platform=iOS` with the distribution identity and matching App Store profile installed locally. Export with `method=app-store-connect`, the signing team and profile, `manageAppVersionAndBuildNumber=false`, and `testFlightInternalTestingOnly=false` so the build remains eligible for external testing. Keep credentials, profiles, archives, IPA files, and distribution logs outside Git under `Build/testflight/`.

From the repository root, after generating the Flutter release configuration:

```sh
xcodebuild -workspace app/ios/Runner.xcworkspace -scheme Runner \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath Build/testflight/0.3.0-5/BambuStudio.xcarchive archive \
  BAMBU_SIGNING_TEAM=YOUR_TEAM_ID \
  BAMBU_PROVISIONING_PROFILE='Your App Store profile name'
```

The `BAMBU_` build settings apply only to Runner. Do not pass a global `PROVISIONING_PROFILE_SPECIFIER`: Swift package resource bundles do not accept provisioning profiles. The repository does not contain an Apple signing certificate or private key.

The app privacy manifest declares file metadata access for app-container and user-selected files, elapsed-time measurements for local processing/network timers, and disk-space checks before writing temporary files (`Model::get_backup_path`). Flutter and plugins supply their own manifests. See [privacy information](privacy.md). Encryption uses standard TLS and authentication code, including bundled OpenSSL, so export compliance must be answered for the actual binary; it must not be described as using only operating-system encryption. No blanket encryption exemption is hard-coded into Info.plist.

## Verification

The device release build and signed archive succeeded. Code signatures and embedded provisioning were verified; the app is iPad-only, arm64, requires iPadOS 18.0, and is not debuggable. App, Flutter, and plugin privacy manifests are bundled. `flutter analyze` reported no issues and all 75 unit/widget tests passed during preparation. Build 5 changes only version metadata and the disk-space privacy declaration; its archive and signature were rechecked. Physical-iPad and real-printer validation remain outstanding.
