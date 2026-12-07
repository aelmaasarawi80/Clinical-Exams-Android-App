import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/rubric_exam.dart';
import '../models/student.dart';

/// Browser-backed local persistence for Flutter Web / iPhone & iPad Safari PWA.
class LocalDb {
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
