import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/rubric_exam.dart';
import '../models/staff_member.dart';
import '../models/student.dart';

/// Browser-backed local persistence for Flutter Web / iPhone & iPad Safari PWA.
class LocalDb {
  static const _kPendingDeletes = 'msa_web_pending_deletes_v1';
  static const _kStaffDirectory = 'msa_web_staff_directory_v1';
  static const _kStudents = 'msa_web_students_v1';
  static const _kExams = 'msa_web_exams_v1';

  static Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  static Future<Map<String, Map<String, dynamic>>> _readMap(String key) async {
    final prefs = await _prefs;
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return <String, Map<String, dynamic>>{};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      );
    } catch (_) {
      return <String, Map<String, dynamic>>{};
    }
  }

  static Future<void> _writeMap(
    String key,
    Map<String, Map<String, dynamic>> data,
  ) async {
    final prefs = await _prefs;
    await prefs.setString(key, jsonEncode(data));
  }

  // ---- Pending Deletes Queue ----

  static String _deleteKey(String entityType, String entityKey) =>
      '$entityType::$entityKey';

  static Future<void> queueDelete(String entityType, String entityKey) async {
    final map = await _readMap(_kPendingDeletes);
    map[_deleteKey(entityType, entityKey)] = {
      'entity_type': entityType,
      'entity_key': entityKey,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    await _writeMap(_kPendingDeletes, map);
  }

  static Future<List<({String entityType, String entityKey})>>
      getPendingDeletes() async {
    final map = await _readMap(_kPendingDeletes);
    final rows = map.values.toList()
      ..sort(
        (a, b) => (a['created_at'] ?? '')
            .toString()
            .compareTo((b['created_at'] ?? '').toString()),
      );
    return rows
        .map(
          (r) => (
            entityType: (r['entity_type'] ?? '').toString(),
            entityKey: (r['entity_key'] ?? '').toString(),
          ),
        )
        .toList();
  }

  static Future<Set<String>> getPendingDeleteKeys(String entityType) async {
    final map = await _readMap(_kPendingDeletes);
    return map.values
        .where((r) => (r['entity_type'] ?? '').toString() == entityType)
        .map((r) => (r['entity_key'] ?? '').toString())
        .toSet();
  }

  static Future<void> clearPendingDelete(
    String entityType,
    String entityKey,
  ) async {
    final map = await _readMap(_kPendingDeletes);
    map.remove(_deleteKey(entityType, entityKey));
    await _writeMap(_kPendingDeletes, map);
  }

  // ---- Staff Directory ----

  static Future<List<StaffMember>> getStaffDirectory() async {
    final map = await _readMap(_kStaffDirectory);
    final list = map.values.map((r) => StaffMember.fromJson(r)).toList();
    list.sort((a, b) {
      final r = a.role.compareTo(b.role);
      if (r != 0) return r;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  static Future<void> replaceStaffDirectory(List<StaffMember> staff) async {
    final map = <String, Map<String, dynamic>>{};
    for (final s in staff) {
      if (s.email.trim().isEmpty) continue;
      map[s.email.trim().toLowerCase()] = s.toDbMap();
    }
    await _writeMap(_kStaffDirectory, map);
  }

  // ---- Students ----

  static Future<List<StudentRecord>> getAllStudents() async {
    final map = await _readMap(_kStudents);
    final list = map.values.map((r) => StudentRecord.fromMap(r)).toList();
    list.sort((a, b) {
      final s = a.semester.compareTo(b.semester);
      if (s != 0) return s;
      return a.studentName.toLowerCase().compareTo(b.studentName.toLowerCase());
    });
    return list;
  }

  static Future<void> upsertStudents(List<StudentRecord> students) async {
    if (students.isEmpty) return;
    final map = await _readMap(_kStudents);
    for (final s in students) {
      map[s.compositeKey] = s.toMap();
    }
    await _writeMap(_kStudents, map);
  }

  static Future<void> deleteStudent(String compositeKey) async {
    final map = await _readMap(_kStudents);
    map.remove(compositeKey);
    await _writeMap(_kStudents, map);
  }

  // ---- Exams ----

  static Future<List<RubricExam>> getAllExams() async {
    final map = await _readMap(_kExams);
    final list = map.values.map((r) => RubricExam.fromDbOrApiMap(r)).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  static Future<RubricExam?> getExamById(String examId) async {
    final map = await _readMap(_kExams);
    final row = map[examId];
    if (row == null) return null;
    return RubricExam.fromDbOrApiMap(row);
  }

  static Future<void> upsertExam(RubricExam exam) async {
    final map = await _readMap(_kExams);
    map[exam.examId] = exam.toDbMap();
    await _writeMap(_kExams, map);
  }

  static Future<void> deleteExam(String examId) async {
    final map = await _readMap(_kExams);
    map.remove(examId);
    await _writeMap(_kExams, map);
  }

  static Future<List<RubricExam>> getPendingSyncExams() async {
    final all = await getAllExams();
    final pending = all
        .where((e) => e.syncStatus != 'synced' || e.radiographNeedsUpload)
        .toList();
    pending.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    return pending;
  }
}
