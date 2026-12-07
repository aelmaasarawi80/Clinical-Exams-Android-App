# MSA Endodontics — Paperless Clinical Grading Rubric (Android & iOS)

Paperless clinical exam grading system built directly from `Clinical Grading Rubric.pdf` for **Semesters 8, 9, and 10**, backed by **Google Sheets** (live grades, staff accounts, student rosters) and **Google Drive** (15 GB free storage for case radiograph images).

## Project Structure
- `endo_rubric_app/` — Cross-platform Flutter app (Android & iOS, adaptive smartphone + tablet layout).
- `google_apps_script/Code.gs` — Free Google Sheets + Google Drive backend script.
- `google_apps_script/SETUP.md` — 3-minute Google Sheets & Drive deployment guide.
- `sample_roster.csv` — Sample student list you can import into the app to test immediately.

## Key Features
- **Starts at Max, 0.25-Mark Sliders:** Every rubric criterion defaults to full marks (`0.5`, `1.0`, or `2.0`) and drags smoothly in `0.25` increments (with `-`/`+` fine-tune buttons and haptic clicks).
- **Exact 20-Mark Rubric Math:**
  - **Access Cavity Preparation (`/7`):** 7 criteria (`1` each) + procedural deductions (`-4`, `-4`, `-4*`, `-7**`), floored at `0`.
  - **Cleaning & Shaping (`/5`):** 5 criteria (`1` each) averaged across 1–4 canals + per-canal or whole-step procedural deductions (`-3`, `-3*`, `-3*`, `-5**`), floored at `0`.
  - **Master Cone Selection (`/2`):** 4 criteria (`0.5` each) averaged across 1–4 canals.
  - **Obturation (`/2`):** 4 criteria (`0.5` each) averaged across 1–4 canals, with 1-tap *Apply all* on Pulp Chamber Cleaning.
  - **Infection Control (`/4`):** Isolation (`2`), Patient Safety (`1`), Personal Safety (`1`).
- **Collaborative Step-by-Step Drafts:** Save exams as `In Progress` after each step (Access → C&S → Master Cone → Obturation → Infection Control) so any staff member can continue grading. Section-level timestamps prevent offline edits by two examiners from overwriting each other.
- **Composite Radiograph Upload:** Capture via Camera or pick from Gallery at the end of the exam, zoom fullscreen, queue offline, and upload automatically into `MSA Endodontics Radiographs / Semester X` in Google Drive with clickable links in Google Sheets.
- **Pre-loaded Course Codes (Editable in Settings):**
  - Semester 8: `RES422`, `RES422z`
  - Semester 9: `RES532`, `RES532n`, `RES532z`
  - Semester 10: `RES542`, `RES542n`, `RES542z`
- **Roster Import & Master Grade Export:** Import students from `.csv` or `.xlsx` and export/share master `.xlsx` or `.csv` grade sheets directly from the app.

## Building the Android APK

### Option A — Automated Build on GitHub (No local SDK setup needed)
1. Push this folder to a GitHub repository.
2. Open the **Actions** tab → **Build MSA Endodontics Android APK** → click **Run workflow**.
3. Download the **`MSA-Endodontics-Rubric-APK`** artifact (`app-release.apk`) and install it on Android phones/tablets.

### Option B — Local Build on Windows
1. Install **Git**, **Java 17 (JDK)**, **Flutter SDK**, and **Android Studio / Android Command-line Tools**.
2. Run inside `endo_rubric_app/`:
   ```powershell
   flutter create --org eg.edu.msa.endo --project-name endo_rubric_app --platforms=android,ios .
   python scripts/configure_platforms.py
   flutter pub get
   flutter test
   flutter build apk --release
   ```
3. Your installable APK will be at:
   `endo_rubric_app\build\app\outputs\flutter-apk\app-release.apk`

## Installing on iPhone & iPad (Zero Apple IDs — Recommended)

The easiest way to share the app with all faculty on iPhones and iPads (no Apple IDs, no passwords, no USB cables, no 7-day expiration) is the **installable Web App (PWA)** hosted free on **GitHub Pages**:

1. In your GitHub repo, open **Settings → Pages → Build and deployment → Source** and choose **GitHub Actions**.
2. Push to `main` (or run **Actions → Deploy MSA Endodontics Web App (iPhone & iPad PWA)**).
3. Send staff your live GitHub Pages link (e.g. `https://<username>.github.io/<repo-name>/`).
4. On any **iPhone or iPad**:
   - Open the link in **Safari**.
   - Tap the **Share** button (square with up arrow) → **Add to Home Screen** → **Add**.
   - Launch **MSA Endo** from the Home Screen! It opens full-screen, uses the iPhone camera/gallery for radiographs, saves drafts locally, exports `.xlsx`/`.csv`, and syncs live with the exact same Google Sheets & Google Drive backend as Android.

## Optional: Building an Unsigned Native iOS `.ipa` (Sideloadly / TestFlight)

No Mac is required — GitHub Actions builds the unsigned iOS `.ipa` on a cloud macOS runner, and you install it onto your iPhone/iPad from Windows using **Sideloadly** (free Apple ID).

### Step 1 — Build the Unsigned `.ipa` on GitHub
1. Push the updated repository (including `.github/workflows/build-ios-ipa.yml` and `endo_rubric_app/`) to GitHub.
2. Open the **Actions** tab → **Build MSA Endodontics iOS IPA (Unsigned)** → click **Run workflow**.
3. Wait for the `macos-latest` job to complete (typically ~6–10 minutes), then download the **`MSA-Endodontics-Rubric-iOS-IPA`** artifact.
4. Unzip the downloaded archive to extract **`MSA-Endodontics-Rubric-unsigned.ipa`**.

### Step 2 — Install on iPhone / iPad via Sideloadly (Windows)
1. Install **iTunes** (non-Microsoft Store version from Apple) and **iCloud** for Windows if not already installed, then install **Sideloadly** (`sideloadly.io`).
2. Connect your iPhone or iPad to your Windows PC via USB and tap **Trust This Computer** on the device.
3. Open **Sideloadly**:
   - Select your connected iPhone/iPad under **iDevice**.
   - Drag and drop **`MSA-Endodontics-Rubric-unsigned.ipa`** into the IPA box.
   - Enter your **Apple ID** (free Apple ID works; a secondary Apple ID is fine too) and click **Start**.
4. Once installed on your iPhone/iPad:
   - Trust your profile: **Settings → General → VPN & Device Management → [Your Apple ID] → Trust**.
   - On **iOS 16+**, enable Developer Mode if prompted: **Settings → Privacy & Security → Developer Mode → On** (requires one restart).
5. Launch **MSA Endo Rubric** and connect your Google Sheets Web App URL + Department Secret in Settings (same backend as Android).

### Important Notes for Free Apple ID Sideloading
- **7-Day Re-sign Window:** Apple expires free-signed apps after 7 days. Enable **Wi-Fi Refresh** in Sideloadly (or reconnect via USB once a week) to refresh the signature — your local exams, roster, and cached radiographs are preserved across refreshes.
- **Upgrading to Permanent / Department-Wide Distribution:** Whenever the department decides to use an **Apple Developer Program ($99/year)** account, the same codebase can be published to **TestFlight** or as an **Unlisted App Store** app so staff install via a single link with no 7-day refreshes.
