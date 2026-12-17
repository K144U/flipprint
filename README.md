# FlipPrint

[![FlipPrint CI](https://github.com/K144U/flipprint/actions/workflows/ci.yml/badge.svg)](https://github.com/K144U/flipprint/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-teal.svg)](LICENSE)

**Open-source manual duplex (2-sided) PDF printing for every single-sided printer — right from your phone.**

FlipPrint takes any PDF (from WhatsApp, Google Drive, Gmail, Chrome, or Files), splits it losslessly into **Pass 1 (Front)** and **Pass 2 (Back)** with exact page ordering, automatic odd-page blank padding, and 180° rotation when needed, and prints through your phone's native print system so it works with **every** printer brand (HP, Canon, Epson, Brother, Samsung, Mopria, Wi-Fi Direct, USB OTG, and AirPrint).

---

## Features
- **Works with every printer:** Hands Pass 1 and Pass 2 to Android's native `PrintManager` or iOS AirPrint (`UIPrintInteractionController`), so any printer already working on your phone works immediately.
- **Direct print from WhatsApp, Google Drive & more:**
  - **Android:** Supports both **Share / Open With → FlipPrint** *and* a native **Virtual Android `PrintService`** (`FlipPrint (Manual Duplex)`) that appears directly inside Android's system **Print** dialog.
  - **iOS:** Supports **Share / Open In → FlipPrint** from WhatsApp, Drive, Safari, Mail, and Files.
- **2-Sheet Printer Calibration + Live Camera Recognition:** Prints 2 lightweight test sheets (`1`/`3` on front, `X`/`Y` on back) with dual QR alignment markers. Point your phone camera at the back of Sheet `1` to auto-detect page order, 0°/180° orientation, and even catch same-side printing mistakes — plus run an optional 1-sheet live camera verification check with 1-tap Auto-Fix.
- **Persistent Checkpoints & Jam Recovery:** Automatically saves your active PDF and progress across app restarts and printer errors. If your printer jams mid-Pass-1 or mid-Pass-2, tap the last cleanly printed page to print **only the remaining sheets** — or fix 1 single crumpled sheet without wasting paper.
- **Smart Odd-Page Handling:** On odd-page PDFs (e.g. 5 pages), FlipPrint automatically inserts a matching-size blank page in the exact Pass 2 slot (leading blank for reverse-order inkjets, trailing blank for face-down lasers) — so you **never** have to manually pull out the last page before flipping the stack.
- **2-Up (4 pages/sheet) & Folded Booklet Mode:** Save up to 75% paper with side-by-side 2-Up duplex or print saddle-stitch folded booklets with subtle center fold tick marks.
- **Safe Batch Mode & Top-Sheet Guard:** Split large 30–100+ page PDFs into safe 5/10/20-sheet batches with checkpoints between batches, a Pass 2 **Top-Sheet Check**, mixed portrait/landscape auto-alignment, and a gentle 10-second ink-dry timer for inkjets.
- **WhatsApp / Gallery Photos → 2-Sided PDF:** Select multiple note photos in WhatsApp or Gallery → **Share → FlipPrint**, or tap **Print Photos 2-Sided** inside the app.
- **Community Printer Directory & Offline QR Profile Sharing:** Search 20+ popular HP, Epson, Canon, Brother, Samsung & Pantum models offline, or share/import any calibrated printer profile via QR code in 1 second.
- **Lossless Vector Quality:** Manipulates the PDF page tree directly using **PDFBox-Android** (Apache 2.0) on Android and Apple's built-in **PDFKit** on iOS — zero blurry rasterization, instant splitting, and 100% offline.

See [docs/PLAY_STORE_GUIDE.md](docs/PLAY_STORE_GUIDE.md) for the complete step-by-step Google Play Store publishing checklist.
- **Book (Long-Edge) & Flip-Up (Short-Edge)** binding + custom page ranges (`1-5, 8, 10-12`) + sheet-by-sheet blueprint preview.

---

## How It Works
```text
Any PDF (WhatsApp / Drive / Print Menu / Files)
                │
                ▼
     ┌─────────────────────┐
     │  DuplexPlanner      │  Pure Dart kinematics engine (verified for all 32
     │  + PrinterProfile   │  printer feed/flip combinations across odd & even N)
     └──────────┬──────────┘
                │
       ┌────────┴────────┐
       ▼                 ▼
 Pass 1 (Front)    Pass 2 (Back)
 Lossless Vector   Lossless Vector + Auto Blank Pad + Auto 180° Rotation
       │                 │
       ▼                 ▼
 OS Print Dialog ──▶ Flip stack as guided ──▶ OS Print Dialog (Any Real Printer)
```

---

## Project Structure
- `lib/core/engine/` — Pure Dart `DuplexPlanner` + physical print simulator, `PageRangeParser`, and `CalibrationPdfGenerator`.
- `lib/core/models/` — `PrinterProfile` (presets + calibration factory + JSON serialization).
- `lib/core/services/` — `NativeDuplexBridge` (`MethodChannel` / `EventChannel`) & offline `ProfileRepository`.
- `lib/ui/` — Material 3 screens (`HomeScreen`, `DuplexJobView`, `CalibrationWizardScreen`, `ProfilesScreen`) + custom paper-flip illustration.
- `android/app/src/main/kotlin/org/flipprint/flipprint/` — Native Kotlin `PdfDuplexEngine` (PDFBox-Android), `FlipPrintService` (Android Virtual `PrintService`), `PdfFilePrintDocumentAdapter`, and `MainActivity` Intent bridge.
- `ios/Runner/` — Native Swift `FlipPrintIosBridge` (`PDFKit` + AirPrint `UIPrintInteractionController` + `CFBundleDocumentTypes` Open-In).

---

## Building Locally

### Prerequisites
- Flutter SDK (stable)
- JDK 17
- Android SDK (API 35 / 36)

### Run Tests & Static Analysis
```bash
flutter pub get
flutter analyze
flutter test
```

### Build Android APK (for installing on your phone)
```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

### Build Google Play Store App Bundle (`.aab`)
1. Update `applicationId` in `android/app/build.gradle.kts` to your unique reverse-domain ID (e.g. `com.yourname.flipprint`).
2. Generate an upload keystore and create `android/key.properties` (never commit this file!):
   ```properties
   storePassword=YOUR_STORE_PASSWORD
   keyPassword=YOUR_KEY_PASSWORD
   keyAlias=upload
   storeFile=upload-keystore.jks
   ```
3. Build the signed App Bundle:
   ```bash
   flutter build appbundle --release
   # Output: build/app/outputs/bundle/release/app-release.aab
   ```
4. Host [PRIVACY.md](PRIVACY.md) via GitHub Pages for your Play Console privacy policy URL.

---

## License
Released under the [MIT License](LICENSE).
