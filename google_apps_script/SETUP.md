# MSA Endodontics — Free Google Sheets & Drive Backend Setup (3 Minutes)

This backend uses your free Google account (**Google Sheets** for live grades, staff accounts, and student rosters + **15 GB Google Drive** for case radiograph composite images). Zero servers, zero credit cards, zero monthly fees.

---

## Step 1: Create the Master Google Sheet
1. Go to [sheets.new](https://sheets.new) signed into the department Google account.
2. Rename the spreadsheet to **`MSA Endodontics Clinical Exams`**.

## Step 2: Add the Apps Script Backend
1. In the spreadsheet menu, click **Extensions → Apps Script**.
2. Delete any default `myFunction` code in `Code.gs`.
3. Copy and paste the full contents of [`Code.gs`](Code.gs) into the editor.
4. Change `DEFAULT_API_SECRET` at the top (line 14) to your own secret phrase (for example: `MSA-ENDO-2026-SECRET`), OR set `API_SECRET` under **Project Settings (gear icon) → Script Properties**.
5. Click **Save** (`Ctrl+S`).

## Step 3: Initialize Sheets & Permissions
1. In the top toolbar dropdown, select **`initializeWorkspace`** and click **Run**.
2. Google will ask for permissions ("Google hasn't verified this app"):
   - Click **Review Permissions** → pick your Google account → **Advanced** → **Go to Untitled project (unsafe)** → **Allow**.
3. Check your Google Sheet — you will now see three formatted tabs:
   - **`Staff`** — Add your faculty members (`staff_id`, `name`, `email`, `pin`, `role`, `active`). A starter row (`admin@msa.edu.eg` / PIN `1234`) is pre-added so you can test immediately.
   - **`Students`** — Paste your semester roster directly here, OR import a CSV/Excel file from inside the mobile app.
   - **`Exams`** — Populated automatically as staff grade and sync exams! Includes direct clickable Google Drive links to each student's radiograph image.
4. In Google Drive, a folder named **`MSA Endodontics Radiographs`** is created automatically (organized into `Semester 8`, `Semester 9`, `Semester 10` subfolders).

## Step 4: Deploy as Web App
1. Click **Deploy → New deployment** (top-right).
2. Click the gear icon next to *Select type* and choose **Web app**.
3. Configure:
   - **Description:** `MSA Endodontics Rubric API v1`
   - **Execute as:** `Me`
   - **Who has access:** `Anyone` *(access is still protected by your `API_SECRET` and staff email/PIN)*
4. Click **Deploy** and copy the **Web app URL** (ends with `/exec`).

## Step 5: Connect the Mobile App
1. Open the **MSA Endodontics Rubric** app on Android (or iOS).
2. Tap **Cloud Sync Settings** (on the Login screen or Settings tab).
3. Paste the **Web app URL** and your **Department API Secret**, then tap **Test & Save Connection**.
4. Staff members can now log in with their **Email + PIN** from the `Staff` tab!

---

### Notes on Updating Later
If you ever edit `Code.gs`, click **Deploy → Manage deployments → Edit (pencil) → Version: New version → Deploy** so the same URL stays active for all staff devices.
