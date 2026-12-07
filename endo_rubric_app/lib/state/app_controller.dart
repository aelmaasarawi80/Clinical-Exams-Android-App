import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/app_settings.dart';
import '../data/local_db.dart';
import '../data/radiograph_storage.dart';
import '../data/sheets_sync_service.dart';
import '../models/rubric_exam.dart';
import '../models/staff_member.dart';
import '../models/student.dart';

class AppController extends ChangeNotifier {
  final AppSettings settings;
  final SheetsSyncService syncService;
  final Uuid _uuid = const Uuid();

  StaffMember? _currentStaff;
  List<StaffMember> _staffDirectory = [];
  List<RubricExam> _exams = [];
  List<StudentRecord> _students = [];
  int _pendingDeletesCount = 0;
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _lastSyncError;
  String? _lastSyncSummary;

  AppController({
    required this.settings,
    SheetsSyncService? syncService,
  }) : syncService = syncService ?? SheetsSyncService();

  StaffMember? get currentStaff => _currentStaff;
  List<StaffMember> get staffDirectory => _staffDirectory;
  List<StaffMember> get examinersDirectory =>
      _staffDirectory.where((s) => s.canApproveExams).toList();
  List<RubricExam> get exams => _exams;
  List<StudentRecord> get students => _students;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  String? get lastSyncError => _lastSyncError;
  String? get lastSyncSummary => _lastSyncSummary;
  bool get isCloudConfigured => settings.isCloudConfigured;

  int get pendingSyncCount =>
      _exams
          .where((e) => e.syncStatus != 'synced' || e.radiographNeedsUpload)
          .length +
      _pendingDeletesCount;

  /// Exams waiting for the currently logged-in Examiner (or all pending exams for Coordinator/Admin).
  List<RubricExam> get pendingApprovalsForCurrentStaff {
    final staff = _currentStaff;
    if (staff == null || !staff.canApproveExams) return const [];
    final myEmail = staff.email.trim().toLowerCase();
    final myName = staff.name.trim().toLowerCase();

    return _exams.where((e) {
      if (!e.isPendingApproval) return false;
      if (staff.isAdmin) return true;
      final assignedEmail = e.assignedExaminerEmail.trim().toLowerCase();
      final assignedName = e.assignedExaminerName.trim().toLowerCase();
      if (assignedEmail.isNotEmpty && myEmail.isNotEmpty) {
        return assignedEmail == myEmail;
      }
      if (assignedName.isNotEmpty && myName.isNotEmpty) {
        return assignedName == myName;
      }
      return false;
    }).toList();
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    _currentStaff = settings.currentStaff;
    _staffDirectory = await LocalDb.getStaffDirectory();
    _exams = await LocalDb.getAllExams();
    _students = await LocalDb.getAllStudents();
    _pendingDeletesCount = (await LocalDb.getPendingDeletes()).length;

    _isLoading = false;
    notifyListeners();

    if (_currentStaff != null && settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<void> loginOnlineOrCached({
    required String email,
    required String pin,
  }) async {
    if (settings.isCloudConfigured) {
      try {
        final staff = await syncService.login(
          scriptUrl: settings.scriptUrl,
          apiSecret: settings.apiSecret,
          email: email,
          pin: pin,
        );
        await settings.cacheStaffCredential(email: email, pin: pin, staff: staff);
        await settings.saveCurrentStaff(staff);
        _currentStaff = staff;
        notifyListeners();
        await syncNow(silent: true);
        return;
      } on SheetsApiException catch (e) {
        if (e.message.toLowerCase().contains('no internet')) {
          final cached = settings.tryOfflineLogin(email, pin);
          if (cached != null) {
            await settings.saveCurrentStaff(cached);
            _currentStaff = cached;
            notifyListeners();
            return;
          }
        }
        rethrow;
      }
    } else {
      throw SheetsApiException(
        'Google Sheets backend is not connected yet. Configure Cloud Sync Settings or use Offline Start.',
      );
    }
  }

  Future<void> loginOfflineLocal({
    required String examinerName,
    String role = 'assistant',
  }) async {
    final trimmed = examinerName.trim();
    if (trimmed.isEmpty) {
      throw SheetsApiException('Please enter your name to begin.');
    }
    final staff = StaffMember(
      staffId: 'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      email: '${trimmed.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '.')}@msa.edu.eg',
      role: role,
      isOfflineMode: true,
    );
    await settings.saveCurrentStaff(staff);
    _currentStaff = staff;
    notifyListeners();
  }

  Future<void> logout() async {
    await settings.saveCurrentStaff(null);
    _currentStaff = null;
    notifyListeners();
  }

  Future<RubricExam> createNewExam({
    required String studentId,
    required String studentName,
    required int semester,
    required String courseCode,
    required String clinic,
    required String unit,
    required String examDate,
    int canalCount = 1,
    String examStartedAt = '',
    String diagnosisConfirmedBy = '',
  }) async {
    final staff = _currentStaff;
    final exam = RubricExam.createNew(
      examId: _uuid.v4(),
      studentId: studentId,
      studentName: studentName,
      semester: semester,
      courseCode: courseCode,
      clinic: clinic,
      unit: unit,
      examDate: examDate,
      canalCount: canalCount,
      updatedBy: staff?.name ?? 'Staff',
      examStartedAt: examStartedAt,
      diagnosisConfirmedBy: diagnosisConfirmedBy,
      assistantStaffName: staff?.isAssistant == true ? staff!.name : (staff?.name ?? ''),
    );
    await LocalDb.upsertExam(exam);
    _exams = await LocalDb.getAllExams();
    notifyListeners();
    if (settings.isCloudConfigured) {
      syncNow(silent: true);
    }
    return exam;
  }

  Future<void> saveExam(RubricExam exam, {bool triggerSync = true}) async {
    final existing = await LocalDb.getExamById(exam.examId);
    if (existing != null &&
        existing.isApproved &&
        !existing.canBeEditedBy(_currentStaff)) {
      final approver = existing.approvedBy.isNotEmpty
          ? existing.approvedBy
          : 'the approving examiner';
      throw StateError(
        'This exam was approved by $approver and can only be edited by $approver.',
      );
    }

    final toSave = exam.copyWith(
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      updatedBy: _currentStaff?.name ?? exam.updatedBy,
      syncStatus: 'pending',
    );
    await LocalDb.upsertExam(toSave);
    _exams = await LocalDb.getAllExams();
    notifyListeners();

    if (triggerSync && settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<void> approveExam(RubricExam exam) async {
    if (exam.isApproved && !exam.canBeEditedBy(_currentStaff)) {
      final approver = exam.approvedBy.isNotEmpty
          ? exam.approvedBy
          : 'the approving examiner';
      throw StateError(
        'This exam was already approved by $approver and cannot be modified by another user.',
      );
    }

    final staff = _currentStaff;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final approved = exam.copyWith(
      status: 'approved',
      assignedExaminerName: exam.assignedExaminerName.isNotEmpty
          ? exam.assignedExaminerName
          : (staff?.name ?? ''),
      assignedExaminerEmail: exam.assignedExaminerEmail.isNotEmpty
          ? exam.assignedExaminerEmail
          : (staff?.email ?? ''),
      approvedBy: staff?.name ?? exam.assignedExaminerName,
      approvedAt: nowIso,
      updatedAt: nowIso,
      updatedBy: staff?.name ?? exam.updatedBy,
      syncStatus: 'pending',
    );
    await LocalDb.upsertExam(approved);
    _exams = await LocalDb.getAllExams();
    notifyListeners();

    if (settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<void> deleteExam(String examId) async {
    final existing = await LocalDb.getExamById(examId);
    if (existing != null &&
        existing.isApproved &&
        !existing.canBeEditedBy(_currentStaff)) {
      final approver = existing.approvedBy.isNotEmpty
          ? existing.approvedBy
          : 'the approving examiner';
      throw StateError(
        'This exam was approved by $approver and cannot be deleted by another user.',
      );
    }

    await LocalDb.deleteExam(examId);
    if (settings.isCloudConfigured) {
      await LocalDb.queueDelete('exam', examId);
    }
    _exams = await LocalDb.getAllExams();
    _pendingDeletesCount = (await LocalDb.getPendingDeletes()).length;
    notifyListeners();

    if (settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<void> addOrImportStudents(List<StudentRecord> incoming) async {
    for (final s in incoming) {
      await LocalDb.clearPendingDelete('student', s.compositeKey);
    }
    await LocalDb.upsertStudents(incoming);
    await settings.setStudentsDirtySync(true);
    _students = await LocalDb.getAllStudents();
    _pendingDeletesCount = (await LocalDb.getPendingDeletes()).length;
    notifyListeners();

    if (settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<void> deleteStudent(String compositeKey) async {
    await LocalDb.deleteStudent(compositeKey);
    if (settings.isCloudConfigured) {
      await LocalDb.queueDelete('student', compositeKey);
    }
    _students = await LocalDb.getAllStudents();
    _pendingDeletesCount = (await LocalDb.getPendingDeletes()).length;
    notifyListeners();

    if (settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<Map<String, dynamic>> testCloudConnection({
    required String url,
    required String secret,
  }) async {
    final res = await syncService.ping(scriptUrl: url, apiSecret: secret);
    await settings.saveCloudConfig(url: url, secret: secret);
    notifyListeners();
    return res;
  }

  Future<bool> syncNow({bool silent = false}) async {
    if (_isSyncing) return false;
    if (!settings.isCloudConfigured) {
      if (!silent) {
        _lastSyncError = 'Connect Google Sheets in Settings to enable cloud sync.';
        notifyListeners();
      }
      return false;
    }

    _isSyncing = true;
    _lastSyncError = null;
    notifyListeners();

    try {
      final url = settings.scriptUrl;
      final secret = settings.apiSecret;
      int uploadedExams = 0;
      int uploadedImages = 0;
      int deletedRemote = 0;
      String? deleteWarning;

      // 0. Push any pending deletions FIRST so deleted records never resurrect on pull
      final pendingDeletes = await LocalDb.getPendingDeletes();
      for (final item in pendingDeletes) {
        try {
          if (item.entityType == 'exam') {
            await syncService.deleteExam(
              scriptUrl: url,
              apiSecret: secret,
              examId: item.entityKey,
            );
            await LocalDb.clearPendingDelete(item.entityType, item.entityKey);
            deletedRemote++;
          } else if (item.entityType == 'student') {
            final parts = item.entityKey.split('|');
            final studentId = parts.isNotEmpty ? parts[0] : item.entityKey;
            final semester = parts.length > 1 ? (int.tryParse(parts[1]) ?? 8) : 8;
            await syncService.deleteStudent(
              scriptUrl: url,
              apiSecret: secret,
              studentId: studentId,
              semester: semester,
            );
            await LocalDb.clearPendingDelete(item.entityType, item.entityKey);
            deletedRemote++;
          }
        } on SheetsApiException catch (e) {
          // If server Apps Script hasn't been updated to v2.1 yet, keep delete queued locally
          // so the record stays hidden on this device while alerting the user.
          if (e.message.toLowerCase().contains('unknown action')) {
            deleteWarning =
                'Update Google Apps Script (Code.gs v2.1) and redeploy to permanently remove deleted rows from Google Sheets.';
          } else {
            rethrow;
          }
        }
      }

      // 1. Push any pending exams & radiograph images
      final pending = await LocalDb.getPendingSyncExams();
      for (var exam in pending) {
        if (exam.radiographNeedsUpload && exam.radiographLocalPath.isNotEmpty) {
          final uploadRes = await syncService.uploadRadiograph(
            scriptUrl: url,
            apiSecret: secret,
            exam: exam,
            localFilePath: exam.radiographLocalPath,
          );
          exam = exam.copyWith(
            radiographDriveUrl: uploadRes.fileUrl,
            radiographFileId: uploadRes.fileId,
            radiographNeedsUpload: false,
          );
          await LocalDb.upsertExam(exam);
          await RadiographStorage.releaseLocalCacheAfterUpload(
            exam.radiographLocalPath,
          );
          uploadedImages++;
        }

        final serverRes = await syncService.upsertExam(
          scriptUrl: url,
          apiSecret: secret,
          exam: exam,
        );

        final merged = RubricExam.fromDbOrApiMap(
          {
            ...exam.toDbMap(),
            'radiograph_drive_url':
                serverRes['radiograph_url'] ?? exam.radiographDriveUrl,
            'radiograph_file_id':
                serverRes['radiograph_file_id'] ?? exam.radiographFileId,
            'rubric_json': serverRes['rubric_json'] ?? exam.toDbMap()['rubric_json'],
          },
          existingLocalRadiographPath: exam.radiographLocalPath,
          existingNeedsUpload: false,
          overrideSyncStatus: 'synced',
        );
        await LocalDb.upsertExam(merged);
        uploadedExams++;
      }

      // 2. Push locally imported students if dirty
      if (settings.studentsDirtySync && _students.isNotEmpty) {
        await syncService.syncStudents(
          scriptUrl: url,
          apiSecret: secret,
          students: _students,
        );
        await settings.setStudentsDirtySync(false);
      }

      // 3. Pull latest Staff directory, Students, and Exams from Google Sheets
      final pulled = await syncService.pullAll(
        scriptUrl: url,
        apiSecret: secret,
      );

      final blockedExamDeletes = await LocalDb.getPendingDeleteKeys('exam');
      final blockedStudentDeletes = await LocalDb.getPendingDeleteKeys('student');

      if (pulled.staff.isNotEmpty) {
        await LocalDb.replaceStaffDirectory(pulled.staff);
      }

      final filteredRemoteStudents = pulled.students
          .where((s) => !blockedStudentDeletes.contains(s.compositeKey))
          .toList();
      if (filteredRemoteStudents.isNotEmpty) {
        await LocalDb.upsertStudents(filteredRemoteStudents);
      }
      // Remove locally cached students that were deleted in Google Sheets
      if (!settings.studentsDirtySync) {
        final remoteStudentKeys =
            filteredRemoteStudents.map((s) => s.compositeKey).toSet();
        final currentLocalStudents = await LocalDb.getAllStudents();
        for (final localSt in currentLocalStudents) {
          if (!remoteStudentKeys.contains(localSt.compositeKey)) {
            await LocalDb.deleteStudent(localSt.compositeKey);
          }
        }
      }

      final remoteExamIds = <String>{};
      for (final raw in pulled.rawExams) {
        final examId = (raw['exam_id'] ?? '').toString().trim();
        if (examId.isEmpty) continue;
        if (blockedExamDeletes.contains(examId)) continue;
        remoteExamIds.add(examId);

        final local = await LocalDb.getExamById(examId);
        if (local != null &&
            (local.syncStatus != 'synced' || local.radiographNeedsUpload)) {
          continue;
        }
        final remoteExam = RubricExam.fromDbOrApiMap(
          raw,
          existingLocalRadiographPath: local?.radiographLocalPath ?? '',
          existingNeedsUpload: false,
          overrideSyncStatus: 'synced',
        );
        await LocalDb.upsertExam(remoteExam);
      }

      // Remove locally synced exams that were deleted remotely (on another device or in Sheets)
      final currentLocalExams = await LocalDb.getAllExams();
      for (final localEx in currentLocalExams) {
        if (localEx.syncStatus == 'synced' &&
            !localEx.radiographNeedsUpload &&
            !remoteExamIds.contains(localEx.examId)) {
          await LocalDb.deleteExam(localEx.examId);
        }
      }

      _staffDirectory = await LocalDb.getStaffDirectory();
      _exams = await LocalDb.getAllExams();
      _students = await LocalDb.getAllStudents();
      _pendingDeletesCount = (await LocalDb.getPendingDeletes()).length;
      final nowIso = DateTime.now().toIso8601String();
      await settings.setLastSyncIso(nowIso);
      _lastSyncError = deleteWarning;
      _lastSyncSummary =
          'Synced (${remoteExamIds.length} exams, ${pulled.staff.length} staff'
          '${uploadedExams > 0 ? ', ↑$uploadedExams exams' : ''}'
          '${uploadedImages > 0 ? ', ↑$uploadedImages radiographs' : ''}'
          '${deletedRemote > 0 ? ', ✕$deletedRemote deleted' : ''})';
      _isSyncing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _lastSyncError = e.toString();
      _isSyncing = false;
      notifyListeners();
      return false;
    }
  }
}
