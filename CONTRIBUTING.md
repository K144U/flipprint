# Contributing to FlipPrint

Thank you for helping make double-sided printing effortless on every printer!

## Ways to Contribute
- **Test on real printers:** Share feedback on your inkjet or laser printer's calibration results so we can refine default presets.
- **Bug reports & feature requests:** Open a GitHub Issue with your phone OS, printer model, and PDF page count.
- **Pull requests:** Improvements to the duplex engine, native Android/iOS bridges, accessibility, or translations are always welcome.

## Development Setup
1. Install **Flutter (stable)**, **JDK 17**, and **Android SDK (API 35/36)**.
2. Fetch packages:
   ```bash
   flutter pub get
   ```
3. Run static analysis and the full test suite (including the exhaustive physical kinematics simulator):
   ```bash
   flutter analyze
   flutter test
   ```
4. Build an Android APK:
   ```bash
   flutter build apk --release
   ```

## Pull Request Checklist
- Keep `lib/core/engine/` 100% pure Dart with unit tests.
- Never add proprietary/closed-source PDF libraries — keep all dependencies compatible with the MIT license.
- Ensure `flutter analyze` and `flutter test` pass cleanly.
