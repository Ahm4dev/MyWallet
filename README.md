# MyWallet 3.0.27+427

Transaction performance update. See test/transaction_performance327_test.dart and verification/3.0.27. Earlier release notes and logs are historical.

Signing files are NOT stored in this repository. See GITHUB_BUILD_AR.md.

# MyWallet Flutter 3.0.26+426

Complete runtime source, Android configuration, assets, signing configuration, tests and parity fixtures.

Build with Flutter 3.24.5 / Dart 3.5.4, full JDK 17 and Android SDK 35 (some plugins also use SDK 34).

```sh
CI=true flutter pub get
CI=true flutter build apk --release --target-platform android-arm64 --split-debug-info=build/symbols
```

Or use `python3 tool/build_arm64.py`. Run `chmod +x android/gradlew` if needed.

The application ID is com.auditcafe.mywallet (previously com.auditcafe.mywallet.flutter); the signing certificate is unchanged. See RELEASE_NOTES_AR.md and VALIDATION_AR.md for changes, actual validation and limitations.

Tests are included under test/. Historical screenshot tests expect NotoColorEmoji at /usr/share/fonts/truetype/noto/NotoColorEmoji.ttf, a Flutter SDK link at ../toolchain/flutter and output directories under ../inspection/. Run CI=true flutter test --concurrency=1 after preparing those paths. The current focused checks are in test/release326_test.dart (and regression checks in test/release324_test.dart). Standalone original-JavaScript fixture comparisons are in tool/*_parity.dart.

The sibling verification folder includes the original reference and current validation logs. Build caches, SDKs and local machine configuration are excluded.
