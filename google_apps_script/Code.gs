/**
 * MSA University — Endodontics Clinical Grading Rubric Backend (v2)
 * Google Apps Script (Google Sheets + Google Drive)
 *
 * Staff Roles in `Staff` sheet (`role` column):
 *   - assistant : Assistant Staff (starts exam, enters marks, picks Examiner, submits for approval)
 *   - examiner  : Examiner (appears in Examiner & Diagnosis pickers, approves finished exams)
 *   - admin     : Course Coordinator (full access + appears in Examiner & Diagnosis pickers)
 *
 * Deploy as Web App:
 *   Execute as: Me
 *   Who has access: Anyone
 */

const DEFAULT_API_SECRET = 'MSA-ENDO-2026-CHANGE-ME';
const RADIOGRAPH_ROOT_FOLDER = 'MSA Endodontics Radiographs';
const MAKE_RADIOGRAPHS_LINK_VIEWABLE = true;

const SHEET_STAFF = 'Staff';
const SHEET_STUDENTS = 'Students';
const SHEET_EXAMS = 'Exams';

const STAFF_HEADERS = ['staff_id', 'name', 'email', 'pin', 'role', 'active'];
const STUDENT_HEADERS = [
  'student_id',
  'student_name',
  'semester',
  'course_code',
  'clinic',
  'unit',
  'updated_at',
];
const EXAM_HEADERS = [
  'exam_id',
  'student_id',
  'student_name',
  'semester',
  'course_code',
  'clinic',
  'unit',
  'exam_date',
  'status',
  'exam_started_at',
  'diagnosis_confirmed_by',
  'assigned_examiner_name',
  'assigned_examiner_email',
  'assistant_staff_name',
  'finished_at',
  'approved_by',
  'approved_at',
  'canal_count',
  'canal_labels',
  'access_score',
  'cs_score',
  'master_cone_score',
  'obturation_score',
  'infection_control_score',
  'final_total',
  'deductions_summary',
  'examiners',
  'notes',
  'radiograph_url',
  'radiograph_file_id',
  'updated_at',
  'updated_by',
  'rubric_json',
];

function getApiSecret_() {
  const props = PropertiesService.getScriptProperties();
  return props.getProperty('API_SECRET') || DEFAULT_API_SECRET;
}

/**
 * Run once manually from Apps Script editor to initialize or upgrade sheets & Drive folder.
 */
function initializeWorkspace() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  ensureSheet_(ss, SHEET_STAFF, STAFF_HEADERS, true);
  ensureSheet_(ss, SHEET_STUDENTS, STUDENT_HEADERS, false);
  const examsSheet = ensureSheet_(ss, SHEET_EXAMS, EXAM_HEADERS, false);

  // Ensure score columns are formatted as 0.00
  const headers = getSheetHeaders_(examsSheet);
  const scoreCols = [
    'access_score',
    'cs_score',
    'master_cone_score',
    'obturation_score',
    'infection_control_score',
    'final_total',
  ];
  if (examsSheet.getMaxRows() >= 2) {
    scoreCols.forEach((colName) => {
      const idx = headers.indexOf(colName);
      if (idx >= 0) {
        examsSheet
          .getRange(2, idx + 1, Math.max(1, examsSheet.getMaxRows() - 1), 1)
          .setNumberFormat('0.00');
      }
    });
  }

  getOrCreateRootFolder_();
  return {
    spreadsheetName: ss.getName(),
    sheets: [SHEET_STAFF, SHEET_STUDENTS, SHEET_EXAMS],
  };
}

function getSheetHeaders_(sheet) {
  if (sheet.getLastRow() === 0 || sheet.getLastColumn() === 0) return [];
  return sheet
    .getRange(1, 1, 1, sheet.getLastColumn())
    .getValues()[0]
    .map((h) => String(h || '').trim());
}

/**
 * Ensures the sheet exists and contains all required headers.
 * Safely appends any newly introduced headers to an existing sheet without breaking existing rows.
 */
function ensureSheet_(ss, name, expectedHeaders, seedDefaultStaff) {
  let sheet = ss.getSheetByName(name);
  if (!sheet) {
    sheet = ss.insertSheet(name);
  }
  if (sheet.getLastRow() === 0) {
    sheet.appendRow(expectedHeaders);
    const headerRange = sheet.getRange(1, 1, 1, expectedHeaders.length);
    headerRange
      .setBackground('#0B2545')
      .setFontColor('#FFFFFF')
      .setFontWeight('bold');
    sheet.setFrozenRows(1);
    sheet.autoResizeColumns(1, expectedHeaders.length);

    if (seedDefaultStaff) {
      sheet.appendRow([
        'EXM-001',
        'Dr. Example Examiner',
        'examiner@msa.edu.eg',
        '1234',
        'examiner',
        'TRUE',
      ]);
      sheet.appendRow([
        'AST-001',
        'Dr. Example Assistant',
        'assistant@msa.edu.eg',
        '1234',
        'assistant',
        'TRUE',
      ]);
    }
  } else {
    // Non-destructive upgrade: append any missing columns at the right
    const currentHeaders = getSheetHeaders_(sheet);
    const missing = expectedHeaders.filter((h) => currentHeaders.indexOf(h) === -1);
    if (missing.length > 0) {
      const startCol = currentHeaders.length + 1;
      const range = sheet.getRange(1, startCol, 1, missing.length);
      range.setValues([missing]);
      range.setBackground('#0B2545').setFontColor('#FFFFFF').setFontWeight('bold');
    }
  }
  return sheet;
}

function getOrCreateRootFolder_() {
  const folders = DriveApp.getFoldersByName(RADIOGRAPH_ROOT_FOLDER);
  if (folders.hasNext()) {
    return folders.next();
  }
  return DriveApp.createFolder(RADIOGRAPH_ROOT_FOLDER);
}

function getOrCreateSemesterFolder_(semester) {
  const root = getOrCreateRootFolder_();
  const folderName = 'Semester ' + String(semester || 'General');
  const sub = root.getFoldersByName(folderName);
  if (sub.hasNext()) {
    return sub.next();
  }
  return root.createFolder(folderName);
}

function jsonResponse_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(
    ContentService.MimeType.JSON
  );
}

function doGet(e) {
  return jsonResponse_({
    ok: true,
    service: 'MSA Endodontics Clinical Rubric API',
    version: '2.1.0',
    message: 'Use POST with action and api_secret.',
  });
}

function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      return jsonResponse_({ ok: false, error: 'Missing JSON request body.' });
    }

    const payload = JSON.parse(e.postData.contents);
    const expectedSecret = getApiSecret_();
    if (!payload.api_secret || String(payload.api_secret) !== String(expectedSecret)) {
      return jsonResponse_({ ok: false, error: 'Invalid department API secret.' });
    }

    const action = String(payload.action || '').trim();
    switch (action) {
      case 'ping':
        return jsonResponse_(handlePing_());
      case 'login':
        return jsonResponse_(handleLogin_(payload));
      case 'pull_all':
        return jsonResponse_(handlePullAll_());
      case 'sync_students':
        return jsonResponse_(handleSyncStudents_(payload));
      case 'upsert_exam':
        return jsonResponse_(handleUpsertExam_(payload));
      case 'delete_exam':
        return jsonResponse_(handleDeleteExam_(payload));
      case 'delete_student':
        return jsonResponse_(handleDeleteStudent_(payload));
      case 'upload_radiograph':
        return jsonResponse_(handleUploadRadiograph_(payload));
      default:
        return jsonResponse_({ ok: false, error: 'Unknown action: ' + action });
    }
  } catch (err) {
    return jsonResponse_({
      ok: false,
      error: err && err.message ? err.message : String(err),
    });
  }
}

function normalizeRole_(raw) {
  const r = String(raw || '').trim().toLowerCase();
  if (r.indexOf('assist') >= 0) return 'assistant';
  if (r.indexOf('admin') >= 0 || r.indexOf('coord') >= 0) return 'admin';
  return 'examiner';
}

function readObjectsDynamic_(sheet) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];
  const headers = getSheetHeaders_(sheet);
  const values = sheet.getRange(2, 1, lastRow - 1, headers.length).getValues();
  return values
    .filter((row) => row.some((cell) => String(cell).trim() !== ''))
    .map((row) => {
      const obj = {};
      headers.forEach((h, idx) => {
        obj[h] = row[idx];
      });
      return obj;
    });
}

function handlePing_() {
  const info = initializeWorkspace();
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const staff = readObjectsDynamic_(ss.getSheetByName(SHEET_STAFF));
  const students = readObjectsDynamic_(ss.getSheetByName(SHEET_STUDENTS));
  const exams = readObjectsDynamic_(ss.getSheetByName(SHEET_EXAMS));
  return {
    ok: true,
    spreadsheet_name: info.spreadsheetName,
    staff_count: staff.length,
    student_count: students.length,
    exam_count: exams.length,
    server_time: new Date().toISOString(),
  };
}

function handleLogin_(payload) {
  initializeWorkspace();
  const email = String(payload.email || '').trim().toLowerCase();
  const pin = String(payload.pin || '').trim();
  if (!email || !pin) {
    return { ok: false, error: 'Email and PIN are required.' };
  }

  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const staffList = readObjectsDynamic_(ss.getSheetByName(SHEET_STAFF));
  const match = staffList.find((s) => {
    const rowEmail = String(s.email || '').trim().toLowerCase();
    const rowPin = String(s.pin || '').trim();
    const active = String(s.active).trim().toUpperCase() !== 'FALSE';
    return rowEmail === email && rowPin === pin && active;
  });

  if (!match) {
    return { ok: false, error: 'Invalid staff email or PIN.' };
  }

  return {
    ok: true,
    staff: {
      staff_id: String(match.staff_id || ''),
      name: String(match.name || ''),
      email: String(match.email || '').trim().toLowerCase(),
      role: normalizeRole_(match.role),
    },
  };
}

function handlePullAll_() {
  initializeWorkspace();
  const ss = SpreadsheetApp.getActiveSpreadsheet();

  // Active staff directory (PINs are NEVER returned)
  const staff = readObjectsDynamic_(ss.getSheetByName(SHEET_STAFF))
    .filter((s) => String(s.active).trim().toUpperCase() !== 'FALSE')
    .map((s) => ({
      staff_id: String(s.staff_id || '').trim(),
      name: String(s.name || '').trim(),
      email: String(s.email || '').trim().toLowerCase(),
      role: normalizeRole_(s.role),
    }))
    .filter((s) => s.name !== '');

  const students = readObjectsDynamic_(ss.getSheetByName(SHEET_STUDENTS)).map((s) => ({
    student_id: String(s.student_id || '').trim(),
    student_name: String(s.student_name || '').trim(),
    semester: Number(s.semester) || 8,
    course_code: String(s.course_code || '').trim(),
    clinic: String(s.clinic || '').trim(),
    unit: String(s.unit || '').trim(),
    updated_at: String(s.updated_at || ''),
  }));

  const exams = readObjectsDynamic_(ss.getSheetByName(SHEET_EXAMS)).map((r) => ({
    exam_id: String(r.exam_id || ''),
    student_id: String(r.student_id || ''),
    student_name: String(r.student_name || ''),
    semester: Number(r.semester) || 8,
    course_code: String(r.course_code || ''),
    clinic: String(r.clinic || ''),
    unit: String(r.unit || ''),
    exam_date: String(r.exam_date || ''),
    status: String(r.status || 'in_progress'),
    exam_started_at: String(r.exam_started_at || ''),
    diagnosis_confirmed_by: String(r.diagnosis_confirmed_by || ''),
    assigned_examiner_name: String(r.assigned_examiner_name || ''),
    assigned_examiner_email: String(r.assigned_examiner_email || ''),
    assistant_staff_name: String(r.assistant_staff_name || ''),
    finished_at: String(r.finished_at || ''),
    approved_by: String(r.approved_by || ''),
    approved_at: String(r.approved_at || ''),
    canal_count: Number(r.canal_count) || 1,
    canal_labels: String(r.canal_labels || ''),
    access_score: Number(r.access_score) || 0,
    cs_score: Number(r.cs_score) || 0,
    master_cone_score: Number(r.master_cone_score) || 0,
    obturation_score: Number(r.obturation_score) || 0,
    infection_control_score: Number(r.infection_control_score) || 0,
    final_total: Number(r.final_total) || 0,
    deductions_summary: String(r.deductions_summary || ''),
    examiners: String(r.examiners || ''),
    notes: String(r.notes || ''),
    radiograph_url: String(r.radiograph_url || ''),
    radiograph_file_id: String(r.radiograph_file_id || ''),
    updated_at: String(r.updated_at || ''),
    updated_by: String(r.updated_by || ''),
    rubric_json: String(r.rubric_json || '{}'),
  }));

  return {
    ok: true,
    staff: staff,
    students: students,
    exams: exams,
    server_time: new Date().toISOString(),
  };
}

function handleSyncStudents_(payload) {
  const lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    initializeWorkspace();
    const incoming = Array.isArray(payload.students) ? payload.students : [];
    const ss = SpreadsheetApp.getActiveSpreadsheet();
    const sheet = ss.getSheetByName(SHEET_STUDENTS);
    const existing = readObjectsDynamic_(sheet);
    const now = new Date().toISOString();

    const byKey = new Map();
    existing.forEach((s) => {
      const key = String(s.student_id).trim() + '|' + String(s.semester).trim();
      byKey.set(key, s);
    });

    incoming.forEach((s) => {
      const id = String(s.student_id || '').trim();
      const name = String(s.student_name || '').trim();
      if (!id || !name) return;
      const sem = Number(s.semester) || 8;
      const key = id + '|' + String(sem);
      byKey.set(key, {
        student_id: id,
        student_name: name,
        semester: sem,
        course_code: String(s.course_code || '').trim(),
        clinic: String(s.clinic || '').trim(),
        unit: String(s.unit || '').trim(),
        updated_at: s.updated_at || now,
      });
    });

    const headers = getSheetHeaders_(sheet);
    const rows = Array.from(byKey.values()).map((s) =>
      headers.map((h) => (s[h] !== undefined ? s[h] : ''))
    );

    if (sheet.getLastRow() > 1) {
      sheet.getRange(2, 1, sheet.getLastRow() - 1, headers.length).clearContent();
    }
    if (rows.length > 0) {
      sheet.getRange(2, 1, rows.length, headers.length).setValues(rows);
    }

    return { ok: true, total_students: rows.length };
  } finally {
    lock.releaseLock();
  }
}

function mergeRubricJson_(existingJsonStr, incomingJsonStr) {
  try {
    const existing = JSON.parse(existingJsonStr || '{}');
    const incoming = JSON.parse(incomingJsonStr || '{}');
    if (!existing || !existing.stepAudit) return incoming;
    if (!incoming || !incoming.stepAudit) return incoming;

    const merged = Object.assign({}, existing, incoming);
    const mergedAudit = Object.assign({}, existing.stepAudit || {});
    const sections = ['access', 'cleaningShaping', 'masterCone', 'obturation', 'infectionControl'];

    sections.forEach((sec) => {
      const exTs =
        existing.stepAudit && existing.stepAudit[sec] ? existing.stepAudit[sec].updatedAt : '';
      const inTs =
        incoming.stepAudit && incoming.stepAudit[sec] ? incoming.stepAudit[sec].updatedAt : '';
      if (exTs && (!inTs || exTs > inTs)) {
        if (existing[sec] !== undefined) {
          merged[sec] = existing[sec];
        }
        mergedAudit[sec] = existing.stepAudit[sec];
      } else if (inTs) {
        mergedAudit[sec] = incoming.stepAudit[sec];
      }
    });

    merged.stepAudit = mergedAudit;
    if (existing.radiographDriveUrl && !incoming.radiographDriveUrl) {
      merged.radiographDriveUrl = existing.radiographDriveUrl;
      merged.radiographFileId = existing.radiographFileId || '';
    }
    return merged;
  } catch (e) {
    return JSON.parse(incomingJsonStr || '{}');
  }
}

function handleUpsertExam_(payload) {
  const lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    initializeWorkspace();
    const exam = payload.exam;
    if (!exam || !exam.exam_id) {
      return { ok: false, error: 'Missing exam payload or exam_id.' };
    }

    const ss = SpreadsheetApp.getActiveSpreadsheet();
    const sheet = ss.getSheetByName(SHEET_EXAMS);
    const headers = getSheetHeaders_(sheet);
    const lastRow = sheet.getLastRow();
    const examIdCol = headers.indexOf('exam_id') + 1;

    let targetRowIndex = -1;
    let existingRowObj = null;

    if (lastRow >= 2 && examIdCol > 0) {
      const idValues = sheet.getRange(2, examIdCol, lastRow - 1, 1).getValues();
      for (let i = 0; i < idValues.length; i++) {
        if (String(idValues[i][0]) === String(exam.exam_id)) {
          targetRowIndex = i + 2;
          const rowValues = sheet.getRange(targetRowIndex, 1, 1, headers.length).getValues()[0];
          existingRowObj = {};
          headers.forEach((h, idx) => {
            existingRowObj[h] = rowValues[idx];
          });
          break;
        }
      }
    }

    let finalRubricJson = String(exam.rubric_json || '{}');
    let radiographUrl = String(exam.radiograph_url || '');
    let radiographFileId = String(exam.radiograph_file_id || '');

    if (existingRowObj) {
      const mergedObj = mergeRubricJson_(existingRowObj.rubric_json, finalRubricJson);
      finalRubricJson = JSON.stringify(mergedObj);
      if (!radiographUrl && existingRowObj.radiograph_url) {
        radiographUrl = String(existingRowObj.radiograph_url);
        radiographFileId = String(existingRowObj.radiograph_file_id || '');
      }
    }

    const rowMap = {
      exam_id: String(exam.exam_id || ''),
      student_id: String(exam.student_id || ''),
      student_name: String(exam.student_name || ''),
      semester: Number(exam.semester) || 8,
      course_code: String(exam.course_code || ''),
      clinic: String(exam.clinic || ''),
      unit: String(exam.unit || ''),
      exam_date: String(exam.exam_date || ''),
      status: String(exam.status || 'in_progress'),
      exam_started_at: String(exam.exam_started_at || ''),
      diagnosis_confirmed_by: String(exam.diagnosis_confirmed_by || ''),
      assigned_examiner_name: String(exam.assigned_examiner_name || ''),
      assigned_examiner_email: String(exam.assigned_examiner_email || ''),
      assistant_staff_name: String(exam.assistant_staff_name || ''),
      finished_at: String(exam.finished_at || ''),
      approved_by: String(exam.approved_by || ''),
      approved_at: String(exam.approved_at || ''),
      canal_count: Number(exam.canal_count) || 1,
      canal_labels: String(exam.canal_labels || ''),
      access_score: Number(exam.access_score) || 0,
      cs_score: Number(exam.cs_score) || 0,
      master_cone_score: Number(exam.master_cone_score) || 0,
      obturation_score: Number(exam.obturation_score) || 0,
      infection_control_score: Number(exam.infection_control_score) || 0,
      final_total: Number(exam.final_total) || 0,
      deductions_summary: String(exam.deductions_summary || ''),
      examiners: String(exam.examiners || ''),
      notes: String(exam.notes || ''),
      radiograph_url: radiographUrl,
      radiograph_file_id: radiographFileId,
      updated_at: String(exam.updated_at || new Date().toISOString()),
      updated_by: String(exam.updated_by || ''),
      rubric_json: finalRubricJson,
    };

    const rowArray = headers.map((h) => (rowMap[h] !== undefined ? rowMap[h] : ''));

    if (targetRowIndex > 0) {
      sheet.getRange(targetRowIndex, 1, 1, headers.length).setValues([rowArray]);
    } else {
      sheet.appendRow(rowArray);
      targetRowIndex = sheet.getLastRow();
    }

    return {
      ok: true,
      exam_id: String(exam.exam_id),
      radiograph_url: radiographUrl,
      radiograph_file_id: radiographFileId,
      rubric_json: finalRubricJson,
    };
  } finally {
    lock.releaseLock();
  }
}

function handleUploadRadiograph_(payload) {
  const lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    initializeWorkspace();
    const base64Data = String(payload.base64_data || '');
    if (!base64Data) {
      return { ok: false, error: 'Missing base64_data for radiograph upload.' };
    }

    const mimeType = String(payload.mime_type || 'image/jpeg');
    const examId = String(payload.exam_id || '');
    const studentId = String(payload.student_id || 'UnknownID').replace(/[^a-zA-Z0-9_-]/g, '');
    const studentName = String(payload.student_name || 'Student')
      .trim()
      .replace(/[^a-zA-Z0-9_-]+/g, '_')
      .substring(0, 40);
    const semester = payload.semester || 8;
    const ext = mimeType.indexOf('png') >= 0 ? 'png' : 'jpg';
    const datePart = Utilities.formatDate(new Date(), Session.getScriptTimeZone(), 'yyyyMMdd_HHmm');
    const fileName = 'Sem' + semester + '_' + studentId + '_' + studentName + '_' + datePart + '.' + ext;

    const folder = getOrCreateSemesterFolder_(semester);

    if (payload.old_file_id) {
      try {
        const oldFile = DriveApp.getFileById(String(payload.old_file_id));
        oldFile.setTrashed(true);
      } catch (e) {}
    }

    const decoded = Utilities.base64Decode(base64Data);
    const blob = Utilities.newBlob(decoded, mimeType, fileName);
    const file = folder.createFile(blob);

    if (MAKE_RADIOGRAPHS_LINK_VIEWABLE) {
      file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
    }

    const fileId = file.getId();
    const fileUrl = file.getUrl();

    if (examId) {
      const ss = SpreadsheetApp.getActiveSpreadsheet();
      const sheet = ss.getSheetByName(SHEET_EXAMS);
      const headers = getSheetHeaders_(sheet);
      const idCol = headers.indexOf('exam_id') + 1;
      const urlCol = headers.indexOf('radiograph_url') + 1;
      const fidCol = headers.indexOf('radiograph_file_id') + 1;
      const lastRow = sheet.getLastRow();
      if (lastRow >= 2 && idCol > 0) {
        const idValues = sheet.getRange(2, idCol, lastRow - 1, 1).getValues();
        for (let i = 0; i < idValues.length; i++) {
          if (String(idValues[i][0]) === examId) {
            const rowNum = i + 2;
            if (urlCol > 0) sheet.getRange(rowNum, urlCol).setValue(fileUrl);
            if (fidCol > 0) sheet.getRange(rowNum, fidCol).setValue(fileId);
            break;
          }
        }
      }
    }

    return {
      ok: true,
      file_id: fileId,
      file_url: fileUrl,
      file_name: fileName,
    };
  } finally {
    lock.releaseLock();
  }
}

function handleDeleteExam_(payload) {
  const lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    initializeWorkspace();
    const examId = String(payload.exam_id || '').trim();
    if (!examId) {
      return { ok: false, error: 'Missing exam_id to delete.' };
    }

    const ss = SpreadsheetApp.getActiveSpreadsheet();
    const sheet = ss.getSheetByName(SHEET_EXAMS);
    const headers = getSheetHeaders_(sheet);
    const idCol = headers.indexOf('exam_id') + 1;
    const fidCol = headers.indexOf('radiograph_file_id') + 1;
    const lastRow = sheet.getLastRow();
    let deleted = 0;

    if (lastRow >= 2 && idCol > 0) {
      const idValues = sheet.getRange(2, idCol, lastRow - 1, 1).getValues();
      for (let i = idValues.length - 1; i >= 0; i--) {
        if (String(idValues[i][0]).trim() === examId) {
          const rowNum = i + 2;
          if (fidCol > 0) {
            const fileId = String(sheet.getRange(rowNum, fidCol).getValue() || '').trim();
            if (fileId) {
              try {
                DriveApp.getFileById(fileId).setTrashed(true);
              } catch (e) {}
            }
          }
          sheet.deleteRow(rowNum);
          deleted++;
        }
      }
    }

    return { ok: true, exam_id: examId, deleted: deleted };
  } finally {
    lock.releaseLock();
  }
}

function handleDeleteStudent_(payload) {
  const lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    initializeWorkspace();
    const studentId = String(payload.student_id || '').trim();
    const semester = String(payload.semester || '').trim();
    if (!studentId) {
      return { ok: false, error: 'Missing student_id to delete.' };
    }

    const ss = SpreadsheetApp.getActiveSpreadsheet();
    const sheet = ss.getSheetByName(SHEET_STUDENTS);
    const headers = getSheetHeaders_(sheet);
    const idCol = headers.indexOf('student_id') + 1;
    const semCol = headers.indexOf('semester') + 1;
    const lastRow = sheet.getLastRow();
    let deleted = 0;

    if (lastRow >= 2 && idCol > 0) {
      const values = sheet.getRange(2, 1, lastRow - 1, headers.length).getValues();
      for (let i = values.length - 1; i >= 0; i--) {
        const rowId = String(values[i][idCol - 1] || '').trim();
        const rowSem = semCol > 0 ? String(values[i][semCol - 1] || '').trim() : '';
        if (rowId === studentId && (!semester || rowSem === semester)) {
          sheet.deleteRow(i + 2);
          deleted++;
        }
      }
    }

    return { ok: true, student_id: studentId, semester: semester, deleted: deleted };
  } finally {
    lock.releaseLock();
  }
}
