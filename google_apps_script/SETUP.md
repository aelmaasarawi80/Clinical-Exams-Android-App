# MSA Endodontics — Free Google Sheets & Drive Backend Setup (v2 — Roles & Approvals)

This backend uses your free Google account (**Google Sheets** for live grades, staff roles, and student rosters + **15 GB Google Drive** for case radiograph composite images).

---

## Staff Roles (`Staff` Sheet)
In the **`Staff`** tab, set the `role` column for each staff member to:
- **`examiner`** — Appears in the **Examiner** picker (at Access Cavity) and **Diagnosis Confirmed By** picker, and sees a dedicated **Approvals** tab to review and approve finished exams assigned to them.
- **`assistant`** — **Assistant Staff** who starts the exam (with timestamp + who confirmed diagnosis), enters all rubric marks, selects the Examiner during Access Cavity correction, attaches the case radiograph, and submits the exam for Examiner approval.
- **`admin`** — Course Coordinator (same approval/picker privileges as Examiner + oversees all exams).

---

## First-Time Setup (3 Minutes)
*(Tip: If Chrome has multiple Google accounts signed in, open an **Incognito window** with only the single Google account that owns the sheet before clicking **Extensions → Apps Script**.)*

1. Go to [sheets.new](https://sheets.new) and name it **`MSA Endodontics Clinical Exams`**.
2. Click **Extensions → Apps Script**, clear `Code.gs`, and paste the full contents of [`Code.gs`](Code.gs).
3. Change `DEFAULT_API_SECRET` on line 16 to your department secret phrase and press **Save** (`Ctrl+S`).
4. Select **`initializeWorkspace`** in the top toolbar dropdown and click **Run** (approve permissions once).
   - Your spreadsheet will now have **`Staff`**, **`Students`**, and **`Exams`** tabs (with two starter rows in `Staff`: one `examiner` and one `assistant` so you can see the format).
5. Click **Deploy → New deployment → Web app**:
   - **Execute as:** `Me`
   - **Who has access:** `Anyone`
6. Copy the **Web app URL** (`/exec`) and enter it with your **Department API Secret** in the mobile app.

---

## Upgrading From v1 to v2 (If You Already Deployed Earlier)
1. Open your existing Google Sheet → **Extensions → Apps Script**.
2. Replace everything in `Code.gs` with the new [`Code.gs`](Code.gs) *(keep your same `DEFAULT_API_SECRET`!)*.
3. Click **Save**, run **`initializeWorkspace`** once (it safely adds the new workflow columns to your existing `Exams` sheet without deleting any data).
4. Click **Deploy → Manage deployments → Edit (pencil) → Version: New version → Deploy** *(keeps the exact same URL for all phones!)*.
5. In the **`Staff`** tab, set each staff member's `role` column to **`assistant`** or **`examiner`**.
