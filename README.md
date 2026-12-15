# MyWallet 3.0.28+428

Native Flutter version of MyWallet. Application ID `com.auditcafe.mywallet`.
Changes in this release: see RELEASE_NOTES_AR.md. Validation: see VALIDATION_AR.md.

Signing files are NOT stored in this repository. See GITHUB_BUILD_AR.md.

## Requirements

Flutter 3.24.5 (Dart 3.5.4), a full JDK 17 and Android SDK 35 (some plugins also use SDK 34).

## Build

```sh
flutter pub get
flutter build apk --release --target-platform android-arm64 --split-debug-info=build/symbols
```

Or run `python3 tool/build_arm64.py`. Release builds need `signing/credentials.json` and
`signing/mywallet-release.jks` in the project root; without them the release build stops
with an error instead of producing an unsigned APK.

## Tests

```sh
flutter analyze lib
flutter test --concurrency=1
```

Screenshot tests write their images to `$MYWALLET_INSPECTION` (default: a folder in the
system temp directory). The emoji font is taken from `$MYWALLET_EMOJI_FONT`, then the usual
system locations. Standalone comparisons with the original JavaScript are in `tool/*_parity.dart`.

## Data on the device

The wallet (`wallet.enc`) and PIN settings (`security.enc`) are encrypted with AES-256-GCM.
The data key is wrapped by an Android Keystore key and never leaves the device. The previous
generation is kept as `wallet.enc.bak` and offered by the recovery screen if the file is damaged.
Plain files from versions up to 3.0.27 are migrated automatically on first launch.
