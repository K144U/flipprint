# Publishing FlipPrint to Google Play Store

Everything in FlipPrint is already configured for Google Play's 2025/2026 requirements:
- `targetSdk = 35`, `compileSdk = 36`, `minSdk = 24`
- 64-bit `arm64-v8a` support & Android 15+ **16 KB page-size** compliance
- R8 code shrinking + resource shrinking enabled
- Zero invasive storage permissions (`ACTION_OPEN_DOCUMENT` / `ACTION_SEND` / `PrintService`)
- Custom adaptive launcher icon + monochrome icon

Follow these 6 steps to publish on Google Play Console.

---

## Step 1: Set Your Final Application ID
Before your **first** Play Store upload (it cannot be changed later!), edit `applicationId` in `android/app/build.gradle.kts`:
```kotlin
applicationId = "io.github.k144u.flipprint" // or com.yourdomain.flipprint
```
*(You can keep `namespace = "org.flipprint.flipprint"` unchanged — only `applicationId` needs to be unique on Play Store.)*

---

## Step 2: Generate Your Permanent Upload Keystore
Run this once on your PC (and back up `upload-keystore.jks` + passwords in a password manager — if lost, Google Play requires a key reset):

```powershell
keytool -genkey -v -keystore android\upload-keystore.jks `
  -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Create `android/key.properties` (already in `.gitignore` — **never commit it!**):
```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=upload-keystore.jks
```

*(Optional for automated GitHub Releases: Base64-encode `upload-keystore.jks` and save `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, and `ANDROID_KEY_ALIAS` in GitHub Repo → Settings → Secrets → Actions.)*

---

## Step 3: Build the Signed Play Store App Bundle (`.aab`)
```powershell
flutter build appbundle --release
```
Output file to upload to Play Console:
```text
build/app/outputs/bundle/release/app-release.aab
```

---

## Step 4: Privacy Policy & Data Safety Form
- **Privacy Policy URL:**
  Enable GitHub Pages on `main` (Repo → Settings → Pages) or link directly to:
  `https://github.com/K144U/flipprint/blob/main/PRIVACY.md`
- **Data Safety Questionnaire:**
  - *Does your app collect or share any of the required user data types?* → **No**
  - *Is all of the user data collected by your app encrypted in transit?* → N/A (no data collected)
- **App Content Declarations:**
  - **Ads:** No, my app does not contain ads
  - **Camera permission:** Optional — used only on-device during Printer Calibration / QR Profile import to scan printed QR alignment markers; no images or video are ever stored or uploaded.
  - **Target Audience:** Everyone (or 13+ / All Ages)

---

## Step 5: Ready-to-Use Play Store Listing Copy

**App Name (≤ 30 chars):**
> FlipPrint: 2-Sided PDF Print

**Short Description (≤ 80 chars):**
> Print any PDF double-sided on any single-sided printer — offline & lossless.

**Full Description:**
> Turn any single-sided inkjet or laser printer into a reliable double-sided (duplex) printer — right from your phone.
>
> FlipPrint takes any PDF from WhatsApp, Google Drive, Gmail, Chrome, or Files and splits it losslessly into Pass 1 (Front) and Pass 2 (Back) with exact page ordering, automatic odd-page blank padding, and 180° rotation.
>
> **Key Features**
> • Works with EVERY printer brand (HP, Canon, Epson, Brother, Samsung, Mopria, Wi-Fi Direct, USB OTG) via Android's native Print Manager
> • Direct print integration: Share / Open With → FlipPrint, OR enable FlipPrint (Manual Duplex) right inside Android's system Print menu
> • 2-Sheet Printer Calibration + Live Camera Recognition: Print 2 test sheets, point your phone camera at Sheet 1, and FlipPrint auto-detects your printer's exact flip direction & page order — plus optional 1-sheet live camera verification
> • Persistent Checkpoints & Jam Recovery: Never waste paper on a printer error or jam — resume from the exact last cleanly printed page or reprint 1 single crumpled sheet
> • Safe Batch Mode: Print large 50–100+ page notes in safe 10-sheet batches to prevent double-feeds
> • 2-Up (4 pages/sheet) & Folded Booklet Mode: Save up to 75% paper or print ready-to-fold booklets
> • Photos to 2-Sided PDF: Share multiple photos from WhatsApp or Gallery to print double-sided
> • Community Printer Directory & Offline QR Profile Sharing
> • 100% Open Source (MIT), Offline, Zero Ads, Zero Tracking

**Required Store Graphics:**
- App Icon: `512 × 512` PNG
- Feature Graphic: `1024 × 500` PNG
- Phone Screenshots: 4–6 clean screenshots (Home Screen, Duplex Studio with Sheet Strip, 3D Flip Guide + Top-Sheet Check, Camera Calibration Scanner, Jam Recovery Sheet)

---

## Step 6: Closed Testing → Production
1. Sign up for a Google Play Console developer account (\$25 one-time fee).
2. Create a new app → upload `app-release.aab` to the **Closed Testing** track.
3. For personal developer accounts, invite **12 testers** to opt in for **14 continuous days** (friends, family, or open-source testers from GitHub!).
4. After 14 days, click **Apply for Production** and publish worldwide!
