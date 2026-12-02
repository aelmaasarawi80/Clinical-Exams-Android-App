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
