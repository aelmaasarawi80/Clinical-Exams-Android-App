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
  List<RubricExam> _exams = [];
  List<StudentRecord> _students = [];
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _lastSyncError;
  String? _lastSyncSummary;

  AppController({
    required this.settings,
    SheetsSyncService? syncService,
  }) : syncService = syncService ?? SheetsSyncService();

  StaffMember? get currentStaff => _currentStaff;
  List<RubricExam> get exams => _exams;
  List<StudentRecord> get students => _students;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  String? get lastSyncError => _lastSyncError;
  String? get lastSyncSummary => _lastSyncSummary;
  bool get isCloudConfigured => settings.isCloudConfigured;

  int get pendingSyncCount => _exams
      .where((e) => e.syncStatus != 'synced' || e.radiographNeedsUpload)
      .length;

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    _currentStaff = settings.currentStaff;
    _exams = await LocalDb.getAllExams();
    _students = await LocalDb.getAllStudents();

    _isLoading = false;
    notifyListeners();

    if (_currentStaff != null && settings.isCloudConfigured) {
      // Soft background refresh on app launch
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
        // Fallback to cached offline login if there is no internet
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
        'Google Sheets backend is not connected yet. Configure Cloud Sync Settings or use Offline Quick Start.',
      );
    }
  }

  Future<void> loginOfflineLocal({required String examinerName}) async {
    final trimmed = examinerName.trim();
    if (trimmed.isEmpty) {
      throw SheetsApiException('Please enter your name to begin grading.');
    }
    final staff = StaffMember(
      staffId: 'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      email: '${trimmed.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '.')}@msa.edu.eg',
      role: 'examiner',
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
  }) async {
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
      updatedBy: _currentStaff?.name ?? 'Examiner',
    );
    await LocalDb.upsertExam(exam);
    _exams = await LocalDb.getAllExams();
    notifyListeners();
    return exam;
  }

  Future<void> saveExam(RubricExam exam, {bool triggerSync = true}) async {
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

  Future<void> deleteExam(String examId) async {
    await LocalDb.deleteExam(examId);
    _exams = await LocalDb.getAllExams();
    notifyListeners();
  }

  Future<void> addOrImportStudents(List<StudentRecord> incoming) async {
    await LocalDb.upsertStudents(incoming);
    await settings.setStudentsDirtySync(true);
    _students = await LocalDb.getAllStudents();
    notifyListeners();

    if (settings.isCloudConfigured) {
      syncNow(silent: true);
    }
  }

  Future<void> deleteStudent(String compositeKey) async {
    await LocalDb.deleteStudent(compositeKey);
    _students = await LocalDb.getAllStudents();
    notifyListeners();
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

  /// Offline-first bi-directional sync with Google Sheets & Google Drive.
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

      // 1. Push any pending exams & radiograph images
      final pending = await LocalDb.getPendingSyncExams();
      for (var exam in pending) {
        // Upload radiograph to Google Drive first if needed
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

        // Upsert exam row to Google Sheets (section-merged on server)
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
            'rubric_json': serverRes['rubric_json'] ??
                exam.toDbMap()['rubric_json'],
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

      // 3. Pull latest Students & Exams from Google Sheets (for multi-staff collaboration)
      final pulled = await syncService.pullAll(
        scriptUrl: url,
        apiSecret: secret,
      );

      if (pulled.students.isNotEmpty) {
        await LocalDb.upsertStudents(pulled.students);
      }

      for (final raw in pulled.rawExams) {
        final examId = (raw['exam_id'] ?? '').toString();
        if (examId.isEmpty) continue;
        final local = await LocalDb.getExamById(examId);
        // Never overwrite an exam that still has un-synced local changes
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

      _exams = await LocalDb.getAllExams();
      _students = await LocalDb.getAllStudents();
      final nowIso = DateTime.now().toIso8601String();
      await settings.setLastSyncIso(nowIso);
      _lastSyncSummary =
          'Synced (${pulled.rawExams.length} exams, ${pulled.students.length} students'
          '${uploadedExams > 0 ? ', ↑$uploadedExams exams' : ''}'
          '${uploadedImages > 0 ? ', ↑$uploadedImages radiographs' : ''})';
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
