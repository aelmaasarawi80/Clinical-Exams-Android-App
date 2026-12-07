import 'package:flutter_test/flutter_test.dart';
import 'package:endo_rubric_app/models/exam_analytics.dart';
import 'package:endo_rubric_app/models/rubric_exam.dart';
import 'package:endo_rubric_app/models/staff_member.dart';
import 'package:endo_rubric_app/models/student.dart';

void main() {
  group('MSA Endodontics Rubric Scoring Engine', () {
    test('new exam starts at full 20.00 marks across all 5 sections', () {
      final exam = RubricExam.createNew(
        examId: 'test-1',
        studentId: '20220101',
        studentName: 'Test Student',
        semester: 8,
        examDate: '2026-12-01',
      );

      expect(exam.accessScore, 7.0);
      expect(exam.cleaningShapingScore, 5.0);
      expect(exam.masterConeScore, 2.0);
      expect(exam.obturationScore, 2.0);
      expect(exam.infectionControlScore, 4.0);
      expect(exam.finalTotal, 20.0);
    });

    test('quarter-mark snapping enforces 0.25 increments within bounds', () {
      expect(snapToQuarter(0.74, 1.0), 0.75);
      expect(snapToQuarter(0.12, 0.5), 0.0);
      expect(snapToQuarter(0.38, 0.5), 0.5);
      expect(snapToQuarter(1.62, 2.0), 1.5);
      expect(snapToQuarter(-1.0, 1.0), 0.0);
      expect(snapToQuarter(3.0, 2.0), 2.0);
    });

    test('access procedural deductions floor section at 0 without reducing other sections', () {
      final exam = RubricExam.createNew(
        examId: 'test-2',
        studentId: '20220102',
        studentName: 'Deduction Student',
        semester: 9,
        examDate: '2026-12-01',
      );

      final updated = exam.copyWith(
        access: exam.access.copyWith(
          scores: {
            ...exam.access.scores,
            'site': 0.5,
            'size': 0.5,
            'complete_deroofing': 0.5,
            'flaring_straight_line': 0.5,
            'intact_floor': 0.5,
            'complete_caries_removal': 0.0,
            'pre_endo_buildup': 0.0,
          },
          deductions: {'major_gouging'}, // earned 2.5 - 4.0 -> floors at 0.0
        ),
      );

      expect(updated.access.earnedSum, 2.5);
      expect(updated.accessScore, 0.0);
      // Remaining sections stay untouched: 5 + 2 + 2 + 4 = 13.0
      expect(updated.finalTotal, 13.0);
    });

    test('multi-canal averaging works accurately across 3 canals', () {
      var exam = RubricExam.createNew(
        examId: 'test-3',
        studentId: '20220103',
        studentName: 'Molar Student',
        semester: 10,
        examDate: '2026-12-01',
        canalCount: 3,
      );

      // Canal 1 = 5.0, Canal 2 = 4.25, Canal 3 = 3.5 -> average = 12.75 / 3 = 4.25
      final canals = List<CanalCleaningShapingData>.from(exam.cleaningShaping.canals);
      canals[1] = canals[1].copyWith(
        scores: {...canals[1].scores, 'apical_seat': 0.25},
      );
      canals[2] = canals[2].copyWith(
        scores: {
          ...canals[2].scores,
          'working_length': 0.5,
          'apical_patency': 0.5,
          'flaring_canals': 0.5,
        },
      );

      exam = exam.copyWith(
        cleaningShaping: exam.cleaningShaping.copyWith(canals: canals),
      );

      expect(exam.cleaningShapingScore, 4.25);
      expect(exam.finalTotal, 19.25);
    });

    test('serialization round-trip preserves scores, canals, deductions, and audit', () {
      final original = RubricExam.createNew(
        examId: 'test-4',
        studentId: '20220104',
        studentName: 'Roundtrip Student',
        semester: 10,
        courseCode: 'END-502',
        clinic: 'Clinic B',
        unit: '12',
        examDate: '2026-12-01',
        canalCount: 2,
      ).copyWith(
        access: AccessSectionData.initialMax().copyWith(deductions: {'major_gouging'}),
        stepAudit: {
          'access': const StepAuditEntry(
            examinerName: 'Dr. Ahmed',
            examinerEmail: 'ahmed@msa.edu.eg',
            updatedAt: '2026-12-01T10:00:00Z',
          ),
        },
        radiographDriveUrl: 'https://drive.google.com/file/d/abc/view',
      );

      final restored = RubricExam.fromDbOrApiMap(original.toDbMap());
      expect(restored.examId, original.examId);
      expect(restored.canalCount, 2);
      expect(restored.accessScore, 3.0);
      expect(restored.finalTotal, 16.0);
      expect(restored.stepAudit['access']?.examinerName, 'Dr. Ahmed');
      expect(restored.radiographDriveUrl, 'https://drive.google.com/file/d/abc/view');
    });

    test('two-role workflow fields persist through DB and API maps', () {
      final started = RubricExam.createNew(
        examId: 'test-5',
        studentId: '20220105',
        studentName: 'Workflow Student',
        semester: 9,
        examDate: '2026-12-02',
        examStartedAt: '2026-12-02T09:00:00Z',
        diagnosisConfirmedBy: 'Dr. Hany',
        assistantStaffName: 'Dr. Salma Assistant',
      ).copyWith(
        assignedExaminerName: 'Dr. Tarek Examiner',
        assignedExaminerEmail: 'tarek@msa.edu.eg',
        finishedAt: '2026-12-02T11:30:00Z',
        status: 'pending_approval',
      );

      expect(started.isExamStarted, isTrue);
      expect(started.isPendingApproval, isTrue);
      expect(started.isApproved, isFalse);
      expect(started.statusLabel, 'Pending Approval');

      final restoredPending = RubricExam.fromDbOrApiMap(started.toSheetsApiMap());
      expect(restoredPending.examStartedAt, '2026-12-02T09:00:00Z');
      expect(restoredPending.diagnosisConfirmedBy, 'Dr. Hany');
      expect(restoredPending.assignedExaminerName, 'Dr. Tarek Examiner');
      expect(restoredPending.assignedExaminerEmail, 'tarek@msa.edu.eg');
      expect(restoredPending.assistantStaffName, 'Dr. Salma Assistant');
      expect(restoredPending.finishedAt, '2026-12-02T11:30:00Z');

      final approved = restoredPending.copyWith(
        status: 'approved',
        approvedBy: 'Dr. Tarek Examiner',
        approvedAt: '2026-12-02T11:45:00Z',
      );
      expect(approved.isApproved, isTrue);
      expect(approved.statusLabel, 'Approved');
    });
  });

  group('Examiner & Admin Exam Progress Analytics', () {
    test('computes overall, per-semester, and per-course took vs not-taken counts accurately', () {
      const roster = [
        StudentRecord(studentId: '101', studentName: 'Ali', semester: 8, courseCode: 'RES422'),
        StudentRecord(studentId: '102', studentName: 'Mona', semester: 8, courseCode: 'RES422'),
        StudentRecord(studentId: '103', studentName: 'Omar', semester: 8, courseCode: 'RES422z'),
        StudentRecord(studentId: '201', studentName: 'Sara', semester: 9, courseCode: 'RES532'),
        StudentRecord(studentId: '202', studentName: 'Nour', semester: 9, courseCode: 'RES532'),
      ];

      final exams = [
        // Ali took RES422 (approved)
        RubricExam.createNew(
          examId: 'e1',
          studentId: '101',
          studentName: 'Ali',
          semester: 8,
          courseCode: 'RES422',
          examDate: '2026-12-07',
        ).copyWith(status: 'approved'),
        // Duplicate/older attempt for Ali should still count Ali once
        RubricExam.createNew(
          examId: 'e1-old',
          studentId: '101',
          studentName: 'Ali',
          semester: 8,
          courseCode: 'RES422',
          examDate: '2026-12-06',
        ).copyWith(status: 'in_progress'),
        // Sara took RES532 (pending approval)
        RubricExam.createNew(
          examId: 'e2',
          studentId: '201',
          studentName: 'Sara',
          semester: 9,
          courseCode: 'RES532',
          examDate: '2026-12-07',
        ).copyWith(status: 'pending_approval'),
        // Manual exam student not yet in roster (Sem 10, RES542)
        RubricExam.createNew(
          examId: 'e3',
          studentId: '301',
          studentName: 'Youssef',
          semester: 10,
          courseCode: 'RES542',
          examDate: '2026-12-07',
        ),
      ];

      final analytics = ExamDashboardAnalytics.compute(
        students: roster,
        exams: exams,
      );

      // Overall: 5 roster + 1 manual = 6 total; 3 took exam, 3 did not take
      expect(analytics.overall.totalStudents, 6);
      expect(analytics.overall.tookExamCount, 3);
      expect(analytics.overall.didNotTakeCount, 3);
      expect(analytics.overall.approvedCount, 1);
      expect(analytics.overall.pendingApprovalCount, 1);
      expect(analytics.overall.inProgressCount, 1);

      // Semester 8: 3 total, 1 took (Ali), 2 did not take (Mona, Omar)
      final sem8 = analytics.semesters.firstWhere((s) => s.semester == 8);
      expect(sem8.summary.totalStudents, 3);
      expect(sem8.summary.tookExamCount, 1);
      expect(sem8.summary.didNotTakeCount, 2);

      final res422 = sem8.courses.firstWhere((c) => c.title == 'RES422');
      expect(res422.totalStudents, 2);
      expect(res422.tookExamCount, 1);
      expect(res422.didNotTakeCount, 1);

      final res422z = sem8.courses.firstWhere((c) => c.title == 'RES422z');
      expect(res422z.totalStudents, 1);
      expect(res422z.tookExamCount, 0);
      expect(res422z.didNotTakeCount, 1);

      // Semester 9: 2 total, 1 took (Sara), 1 did not take (Nour)
      final sem9 = analytics.semesters.firstWhere((s) => s.semester == 9);
      expect(sem9.summary.totalStudents, 2);
      expect(sem9.summary.tookExamCount, 1);
      expect(sem9.summary.didNotTakeCount, 1);

      // Semester 10: 1 manual entry -> 1 total, 1 took, 0 did not take
      final sem10 = analytics.semesters.firstWhere((s) => s.semester == 10);
      expect(sem10.summary.totalStudents, 1);
      expect(sem10.summary.tookExamCount, 1);
      expect(sem10.summary.didNotTakeCount, 0);
    });
  });

  group('Approved Exam Edit Lock', () {
    test('unapproved exams are editable by any staff; approved exams only by the approving examiner', () {
      const assistant = StaffMember(
        staffId: 'S1',
        name: 'Dr. Salma',
        email: 'salma@msa.edu.eg',
        role: 'assistant',
      );
      const examinerA = StaffMember(
        staffId: 'S2',
        name: 'Dr. Tarek',
        email: 'tarek@msa.edu.eg',
        role: 'examiner',
      );
      const examinerB = StaffMember(
        staffId: 'S3',
        name: 'Dr. Hany',
        email: 'hany@msa.edu.eg',
        role: 'examiner',
      );
      const admin = StaffMember(
        staffId: 'S4',
        name: 'Course Coordinator',
        email: 'admin@msa.edu.eg',
        role: 'admin',
      );

      final draft = RubricExam.createNew(
        examId: 'lock-1',
        studentId: '20220500',
        studentName: 'Lock Test Student',
        semester: 9,
        examDate: '2026-12-07',
      );

      // Before approval: everyone can edit
      expect(draft.canBeEditedBy(assistant), isTrue);
      expect(draft.canBeEditedBy(examinerA), isTrue);
      expect(draft.canBeEditedBy(examinerB), isTrue);

      // After approval by Dr. Tarek: ONLY Dr. Tarek can edit
      final approved = draft.copyWith(
        status: 'approved',
        assignedExaminerName: 'Dr. Tarek',
        assignedExaminerEmail: 'tarek@msa.edu.eg',
        approvedBy: 'Dr. Tarek',
        approvedAt: '2026-12-07T10:00:00Z',
      );

      expect(approved.canBeEditedBy(examinerA), isTrue);
      expect(approved.canBeEditedBy(examinerB), isFalse);
      expect(approved.canBeEditedBy(assistant), isFalse);
      expect(approved.canBeEditedBy(admin), isFalse);
      expect(approved.canBeEditedBy(null), isFalse);
    });
  });
}
