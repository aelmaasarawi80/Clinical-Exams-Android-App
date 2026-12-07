import 'rubric_exam.dart';
import 'student.dart';

/// Represents a single student and their latest exam record (if they took it).
class StudentExamEntry {
  final StudentRecord student;
  final RubricExam? exam;
  final bool isFromRoster;

  const StudentExamEntry({
    required this.student,
    required this.exam,
    required this.isFromRoster,
  });

  bool get tookExam => exam != null;
}

/// Aggregated exam participation stats for a scope (Overall, Semester, or Course).
class ExamScopeStats {
  final String title;
  final int? semester;
  final String? courseCode;
  final List<StudentExamEntry> entries;

  const ExamScopeStats({
    required this.title,
    this.semester,
    this.courseCode,
    required this.entries,
  });

  int get totalStudents => entries.length;

  List<StudentExamEntry> get takenEntries =>
      entries.where((e) => e.tookExam).toList();

  List<StudentExamEntry> get notTakenEntries =>
      entries.where((e) => !e.tookExam).toList();

  int get tookExamCount => takenEntries.length;
  int get didNotTakeCount => notTakenEntries.length;

  int get approvedCount =>
      takenEntries.where((e) => e.exam!.isApproved).length;

  int get pendingApprovalCount =>
      takenEntries.where((e) => e.exam!.isPendingApproval).length;

  int get inProgressCount => takenEntries
      .where((e) => !e.exam!.isApproved && !e.exam!.isPendingApproval)
      .length;

  double get completionRate =>
      totalStudents == 0 ? 0.0 : tookExamCount / totalStudents;

  double? get averageScore {
    if (takenEntries.isEmpty) return null;
    double sum = 0;
    for (final e in takenEntries) {
      sum += e.exam!.finalTotal;
    }
    return sum / takenEntries.length;
  }
}

/// Semester summary along with its per-course breakdown.
class SemesterAnalytics {
  final int semester;
  final ExamScopeStats summary;
  final List<ExamScopeStats> courses;

  const SemesterAnalytics({
    required this.semester,
    required this.summary,
    required this.courses,
  });
}

/// Complete analytics snapshot computed from the Student Roster and Exams list.
class ExamDashboardAnalytics {
  final ExamScopeStats overall;
  final List<SemesterAnalytics> semesters;

  const ExamDashboardAnalytics({
    required this.overall,
    required this.semesters,
  });

  static String _studentKey(String studentId, int semester) =>
      '${studentId.trim().toLowerCase()}|$semester';

  static int _statusRank(RubricExam exam) {
    if (exam.isApproved) return 3;
    if (exam.isPendingApproval) return 2;
    return 1;
  }

  static bool _isBetterExam(RubricExam candidate, RubricExam existing) {
    final rankDiff = _statusRank(candidate) - _statusRank(existing);
    if (rankDiff != 0) return rankDiff > 0;
    return candidate.updatedAt.compareTo(existing.updatedAt) >= 0;
  }

  /// Computes Overall, per-Semester (8, 9, 10), and per-Course participation stats.
  factory ExamDashboardAnalytics.compute({
    required List<StudentRecord> students,
    required List<RubricExam> exams,
    Map<int, List<String>> configuredCoursesBySemester = const {},
  }) {
    // 1. Pick the primary/latest exam per unique (studentId, semester)
    final bestExamByKey = <String, RubricExam>{};
    for (final exam in exams) {
      final key = _studentKey(exam.studentId, exam.semester);
      final existing = bestExamByKey[key];
      if (existing == null || _isBetterExam(exam, existing)) {
        bestExamByKey[key] = exam;
      }
    }

    // 2. Build unified unique student entries (roster students + any manual exam students)
    final entriesByKey = <String, StudentExamEntry>{};

    for (final student in students) {
      final key = _studentKey(student.studentId, student.semester);
      final exam = bestExamByKey[key];
      final effectiveCourse = student.courseCode.trim().isNotEmpty
          ? student.courseCode.trim()
          : (exam?.courseCode.trim() ?? '');
      entriesByKey[key] = StudentExamEntry(
        student: effectiveCourse != student.courseCode
            ? student.copyWith(courseCode: effectiveCourse)
            : student,
        exam: exam,
        isFromRoster: true,
      );
    }

    for (final entry in bestExamByKey.entries) {
      if (entriesByKey.containsKey(entry.key)) continue;
      final exam = entry.value;
      entriesByKey[entry.key] = StudentExamEntry(
        student: StudentRecord(
          studentId: exam.studentId,
          studentName: exam.studentName,
          semester: exam.semester,
          courseCode: exam.courseCode.trim(),
          clinic: exam.clinic,
          unit: exam.unit,
          updatedAt: exam.updatedAt,
        ),
        exam: exam,
        isFromRoster: false,
      );
    }

    final allEntries = entriesByKey.values.toList()
      ..sort((a, b) {
        final s = a.student.semester.compareTo(b.student.semester);
        if (s != 0) return s;
        return a.student.studentName
            .toLowerCase()
            .compareTo(b.student.studentName.toLowerCase());
      });

    final overall = ExamScopeStats(
      title: 'All Semesters',
      entries: allEntries,
    );

    // 3. Build Semester 8, 9, 10 summaries + per-course groups
    final semesterSet = <int>{8, 9, 10};
    for (final e in allEntries) {
      semesterSet.add(e.student.semester);
    }
    final sortedSemesters = semesterSet.toList()..sort();

    final semesterList = <SemesterAnalytics>[];
    for (final sem in sortedSemesters) {
      final semEntries =
          allEntries.where((e) => e.student.semester == sem).toList();
      final semSummary = ExamScopeStats(
        title: 'Semester $sem',
        semester: sem,
        entries: semEntries,
      );

      // Group entries by normalized course code (preserve nice display casing)
      final courseEntries = <String, List<StudentExamEntry>>{};
      final courseDisplay = <String, String>{};

      // Seed configured courses so department courses always appear in consistent order
      final configured = configuredCoursesBySemester[sem] ?? const [];
      for (final rawCode in configured) {
        final trimmed = rawCode.trim();
        if (trimmed.isEmpty) continue;
        final norm = trimmed.toLowerCase();
        courseDisplay[norm] = trimmed;
        courseEntries[norm] = <StudentExamEntry>[];
      }

      for (final item in semEntries) {
        final rawCode = item.student.courseCode.trim();
        final norm = rawCode.isEmpty ? '__unassigned__' : rawCode.toLowerCase();
        courseDisplay.putIfAbsent(
          norm,
          () => rawCode.isEmpty ? 'Unassigned Course' : rawCode,
        );
        courseEntries.putIfAbsent(norm, () => <StudentExamEntry>[]).add(item);
      }

      // Show courses that have students/exams, plus configured courses when semester has activity
      final courseStats = <ExamScopeStats>[];
      final keys = courseEntries.keys.toList()
        ..sort((a, b) {
          if (a == '__unassigned__') return 1;
          if (b == '__unassigned__') return -1;
          return (courseDisplay[a] ?? a).compareTo(courseDisplay[b] ?? b);
        });

      for (final key in keys) {
        final list = courseEntries[key]!;
        if (list.isEmpty) continue;
        final label = courseDisplay[key]!;
        courseStats.add(
          ExamScopeStats(
            title: label,
            semester: sem,
            courseCode: key == '__unassigned__' ? '' : label,
            entries: list,
          ),
        );
      }

      semesterList.add(
        SemesterAnalytics(
          semester: sem,
          summary: semSummary,
          courses: courseStats,
        ),
      );
    }

    return ExamDashboardAnalytics(
      overall: overall,
      semesters: semesterList,
    );
  }
}
