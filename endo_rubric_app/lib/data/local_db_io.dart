import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/rubric_exam.dart';
import '../models/student.dart';

class LocalDb {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'msa_endo_rubric.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE students (
            composite_key TEXT PRIMARY KEY,
            student_id TEXT NOT NULL,
            student_name TEXT NOT NULL,
            semester INTEGER NOT NULL,
            course_code TEXT NOT NULL DEFAULT '',
            clinic TEXT NOT NULL DEFAULT '',
            unit TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL DEFAULT ''
          )
        ''');

        await db.execute('''
          CREATE TABLE exams (
            exam_id TEXT PRIMARY KEY,
            student_id TEXT NOT NULL,
            student_name TEXT NOT NULL,
            semester INTEGER NOT NULL,
            course_code TEXT NOT NULL DEFAULT '',
            clinic TEXT NOT NULL DEFAULT '',
            unit TEXT NOT NULL DEFAULT '',
            exam_date TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'in_progress',
            canal_count INTEGER NOT NULL DEFAULT 1,
            access_score REAL NOT NULL DEFAULT 7.0,
            cs_score REAL NOT NULL DEFAULT 5.0,
            master_cone_score REAL NOT NULL DEFAULT 2.0,
            obturation_score REAL NOT NULL DEFAULT 2.0,
            infection_control_score REAL NOT NULL DEFAULT 4.0,
            final_total REAL NOT NULL DEFAULT 20.0,
            notes TEXT NOT NULL DEFAULT '',
            radiograph_local_path TEXT NOT NULL DEFAULT '',
            radiograph_drive_url TEXT NOT NULL DEFAULT '',
            radiograph_file_id TEXT NOT NULL DEFAULT '',
            radiograph_needs_upload INTEGER NOT NULL DEFAULT 0,
            updated_at TEXT NOT NULL,
            updated_by TEXT NOT NULL DEFAULT '',
            sync_status TEXT NOT NULL DEFAULT 'pending',
            rubric_json TEXT NOT NULL
          )
        ''');

        await db.execute(
          'CREATE INDEX idx_exams_semester ON exams (semester)',
        );
        await db.execute(
          'CREATE INDEX idx_exams_updated_at ON exams (updated_at DESC)',
        );
        await db.execute(
          'CREATE INDEX idx_students_semester ON students (semester)',
        );
      },
    );
    return _db!;
  }

  // ---- Students ----

  static Future<List<StudentRecord>> getAllStudents() async {
    final db = await database;
    final rows = await db.query(
      'students',
      orderBy: 'semester ASC, student_name COLLATE NOCASE ASC',
    );
    return rows.map((r) => StudentRecord.fromMap(r)).toList();
  }

  static Future<void> upsertStudents(List<StudentRecord> students) async {
    if (students.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final s in students) {
      batch.insert(
        'students',
        s.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<void> deleteStudent(String compositeKey) async {
    final db = await database;
    await db.delete(
      'students',
      where: 'composite_key = ?',
      whereArgs: [compositeKey],
    );
  }

  // ---- Exams ----

  static Future<List<RubricExam>> getAllExams() async {
    final db = await database;
    final rows = await db.query('exams', orderBy: 'updated_at DESC');
    return rows.map((r) => RubricExam.fromDbOrApiMap(r)).toList();
  }

  static Future<RubricExam?> getExamById(String examId) async {
    final db = await database;
    final rows = await db.query(
      'exams',
      where: 'exam_id = ?',
      whereArgs: [examId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return RubricExam.fromDbOrApiMap(rows.first);
  }

  static Future<void> upsertExam(RubricExam exam) async {
    final db = await database;
    await db.insert(
      'exams',
      exam.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> deleteExam(String examId) async {
    final db = await database;
    await db.delete('exams', where: 'exam_id = ?', whereArgs: [examId]);
  }

  static Future<List<RubricExam>> getPendingSyncExams() async {
    final db = await database;
    final rows = await db.query(
      'exams',
      where: "sync_status != 'synced' OR radiograph_needs_upload = 1",
      orderBy: 'updated_at ASC',
    );
    return rows.map((r) => RubricExam.fromDbOrApiMap(r)).toList();
  }
}
