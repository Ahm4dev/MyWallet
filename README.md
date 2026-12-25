# MyWallet 3.1.214+507

Native Flutter version of MyWallet. Application ID `com.auditcafe.mywallet`.
Changes in this release: see RELEASE_NOTES_AR.md. Validation: see VALIDATION_AR.md.

Signing files are NOT stored in this repository. See GITHUB_BUILD_AR.md.

## Requirements

Flutter 3.50.3 (Dart 3.14.3), a full JDK 25 and Android SDK 37.2 (compileSdk 37.2, targetSdk 36). Gradle 9.6.1, Android Gradle Plugin 9.4.1 and Kotlin 2.4.20 (the newest Flutter 3.50 supports). Minimum Android 7.0 (API 24).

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
system locations.

Comparisons with the original JavaScript are in `tool/*_parity.dart`:

```sh
for t in tool/*_parity.dart; do dart run "$t" || echo "FAILED: $t"; done
```

Their fixtures were recorded in Saudi time, so each tool re-runs itself with `TZ=Asia/Riyadh`
on Linux and macOS. On Windows set the system time zone to UTC+3 (Riyadh) first. CI runs
them after the tests.

## Data on the device

The wallet (`wallet.enc`) and PIN settings (`security.enc`) are encrypted with AES-256-GCM.
The data key is wrapped by an Android Keystore key and never leaves the device. The previous
generation is kept as `wallet.enc.bak` and offered by the recovery screen if the file is damaged.
Plain files from versions up to 3.0.27 are migrated automatically on first launch.

## Backups

JSON backups (automatic and exported) are plain JSON unless a backup password is set on the
Backup page. With a password they are AES-256-GCM encrypted; the key is derived with
PBKDF2-SHA256 (210,000 iterations) and kept in `backupkey.enc` so automatic backups run
unattended. The password itself is not stored and cannot be recovered. Format and code:
`lib/backup_crypto.dart`. Excel exports are never encrypted.
