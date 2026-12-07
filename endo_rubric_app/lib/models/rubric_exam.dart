import 'dart:convert';
import 'dart:math';

import 'staff_member.dart';

/// Rubric definition matching MSA University Endodontics Clinical Grading Rubric.
class CriterionDef {
  final String key;
  final String label;
  final double maxMark;

  const CriterionDef({
    required this.key,
    required this.label,
    required this.maxMark,
  });
}

class DeductionDef {
  final String key;
  final String label;
  final double penalty; // positive magnitude e.g. 4.0 means -4
  final String description;
  final String? asteriskTag; // null, '*', or '**'

  const DeductionDef({
    required this.key,
    required this.label,
    required this.penalty,
    required this.description,
    this.asteriskTag,
  });
}

class RubricDefinitions {
  static const double stepIncrement = 0.25;

  // Section 1: Access Cavity Preparation (Max 7)
  static const double accessMax = 7.0;
  static const List<CriterionDef> accessCriteria = [
    CriterionDef(key: 'site', label: 'Site', maxMark: 1.0),
    CriterionDef(key: 'size', label: 'Size', maxMark: 1.0),
    CriterionDef(key: 'complete_deroofing', label: 'Complete Deroofing', maxMark: 1.0),
    CriterionDef(
      key: 'flaring_straight_line',
      label: 'Flaring of the Walls / Straight Line Access',
      maxMark: 1.0,
    ),
    CriterionDef(key: 'intact_floor', label: 'Intact Pulp Chamber Floor', maxMark: 1.0),
    CriterionDef(key: 'complete_caries_removal', label: 'Complete Caries Removal', maxMark: 1.0),
    CriterionDef(key: 'pre_endo_buildup', label: 'Pre-endodontic Build Up', maxMark: 1.0),
  ];

  static const List<DeductionDef> accessDeductions = [
    DeductionDef(
      key: 'major_incomplete_deroofing',
      label: 'Major Incomplete Deroofing',
      penalty: 4.0,
      description: 'Holes in the roof or roof covering canals.',
    ),
    DeductionDef(
      key: 'major_gouging',
      label: 'Major Gouging',
      penalty: 4.0,
      description: 'Translucent wall (<1mm thickness).',
    ),
    DeductionDef(
      key: 'repairable_perforation',
      label: 'Repairable Perforation*',
      penalty: 4.0,
      description: 'The tooth is still restorable.',
      asteriskTag: '*',
    ),
    DeductionDef(
      key: 'non_repairable_perforation',
      label: 'Non-repairable Perforation**',
      penalty: 7.0,
      description: 'The tooth became non-restorable.',
      asteriskTag: '**',
    ),
  ];

  // Section 2: Cleaning and Shaping (Max 5, multi-canal 1..4)
  static const double cleaningShapingMax = 5.0;
  static const List<CriterionDef> cleaningShapingCriteria = [
    CriterionDef(key: 'working_length', label: 'Working Length Determination', maxMark: 1.0),
    CriterionDef(key: 'master_apical_file', label: 'Selection of Master Apical File', maxMark: 1.0),
    CriterionDef(key: 'apical_seat', label: 'Apical Seat', maxMark: 1.0),
    CriterionDef(key: 'apical_patency', label: 'Apical Patency / No Debris', maxMark: 1.0),
    CriterionDef(key: 'flaring_canals', label: 'Flaring of Canals', maxMark: 1.0),
  ];

  static const List<DeductionDef> cleaningShapingDeductions = [
    DeductionDef(
      key: 'missed_canal',
      label: 'Missed Canal',
      penalty: 3.0,
      description: 'Canal missed during instrumentation.',
    ),
    DeductionDef(
      key: 'ledge_separated_instrument',
      label: 'Ledge / Separated Instrument*',
      penalty: 3.0,
      description: 'Correctable procedural error during cleaning and shaping.',
      asteriskTag: '*',
    ),
    DeductionDef(
      key: 'repairable_inst_perforation',
      label: 'Repairable Instrumentation-Related Perforation*',
      penalty: 3.0,
      description: 'The tooth is still restorable.',
      asteriskTag: '*',
    ),
    DeductionDef(
      key: 'non_repairable_inst_perforation',
      label: 'Non-repairable Instrumentation-Related Perforation**',
      penalty: 5.0,
      description: 'The tooth became non-restorable.',
      asteriskTag: '**',
    ),
  ];

  // Section 3: Master Cone Selection (Max 2, multi-canal 1..4)
  static const double masterConeMax = 2.0;
  static const List<CriterionDef> masterConeCriteria = [
    CriterionDef(key: 'size', label: 'Size', maxMark: 0.5),
    CriterionDef(key: 'tactile', label: 'Tactile', maxMark: 0.5),
    CriterionDef(key: 'visually', label: 'Visually', maxMark: 0.5),
    CriterionDef(key: 'radiographically', label: 'Radiographically', maxMark: 0.5),
  ];

  // Section 4: Obturation (Max 2, multi-canal 1..4)
  static const double obturationMax = 2.0;
  static const List<CriterionDef> obturationCriteria = [
    CriterionDef(key: 'length', label: 'Length', maxMark: 0.5),
    CriterionDef(key: 'homogeneity', label: 'Homogeneity', maxMark: 0.5),
    CriterionDef(key: 'adaptation_to_walls', label: 'Adaptation to Walls', maxMark: 0.5),
    CriterionDef(key: 'pulp_chamber_cleaning', label: 'Pulp Chamber Cleaning', maxMark: 0.5),
  ];

  // Section 5: Infection Control (Max 4)
  static const double infectionControlMax = 4.0;
  static const List<CriterionDef> infectionControlCriteria = [
    CriterionDef(key: 'isolation', label: 'Isolation', maxMark: 2.0),
    CriterionDef(key: 'patient_safety', label: 'Patient Safety', maxMark: 1.0),
    CriterionDef(key: 'personal_safety', label: 'Personal Safety', maxMark: 1.0),
  ];

  static const double finalTotalMax = 20.0;

  static const List<String> commonCanalLabels = [
    'Single',
    'MB',
    'MB2',
    'ML',
    'DB',
    'DL',
    'D',
    'P',
    'B',
    'L',
  ];

  static const String retakeWithoutDeductionLegend =
      'Students Eligible to Retake the Practical Exam Without Grade Deduction:\n'
      '• Non-restorability identified after caries removal and/or removal of defective restoration.\n'
      '• Unexpected difficulty (anatomical complexity, calcifications) after confirmation by the supervisor.\n'
      '• Extremely uncooperative patient or medical emergency.';

  static const String retakeWithPenaltyLegend =
      '* Students Eligible to Retake With Grade Deduction (Retake Penalty):\n'
      'Correctable procedural error during access cavity preparation or cleaning and shaping requiring case escalation — deduction applies to retake score.';

  static const String ineligibleRetakeLegend =
      '** Students Not Eligible to Retake the Practical Exam:\n'
      'Non-correctable procedural error requiring case referral for extraction — full deduction applied to the step.';

  static const String multiCanalRuleLegend =
      'Multi-Canal Rule:\n'
      'In teeth with multiple canals, the grade for each step is calculated as the average of the scores of all canals for that step.';
}

double snapToQuarter(double value, double maxMark) {
  final snapped = (value * 4).round() / 4.0;
  return snapped.clamp(0.0, maxMark).toDouble();
}

double round2(double value) => (value * 100).round() / 100.0;

class StepAuditEntry {
  final String examinerName;
  final String examinerEmail;
  final String updatedAt;

  const StepAuditEntry({
    required this.examinerName,
    required this.examinerEmail,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'examinerName': examinerName,
        'examinerEmail': examinerEmail,
        'updatedAt': updatedAt,
      };

  factory StepAuditEntry.fromJson(Map<String, dynamic> json) {
    return StepAuditEntry(
      examinerName: (json['examinerName'] ?? '').toString(),
      examinerEmail: (json['examinerEmail'] ?? '').toString(),
      updatedAt: (json['updatedAt'] ?? '').toString(),
    );
  }
}

class AccessSectionData {
  final Map<String, double> scores;
  final Set<String> deductions;

  const AccessSectionData({
    required this.scores,
    required this.deductions,
  });

  factory AccessSectionData.initialMax() {
    return AccessSectionData(
      scores: {
        for (final c in RubricDefinitions.accessCriteria) c.key: c.maxMark,
      },
      deductions: <String>{},
    );
  }

  double get earnedSum {
    double sum = 0;
    for (final c in RubricDefinitions.accessCriteria) {
      sum += scores[c.key] ?? c.maxMark;
    }
    return round2(sum);
  }

  double get deductionSum {
    double sum = 0;
    for (final d in RubricDefinitions.accessDeductions) {
      if (deductions.contains(d.key)) {
        sum += d.penalty;
      }
    }
    return round2(sum);
  }

  double get total => round2(max(0.0, earnedSum - deductionSum));

  AccessSectionData copyWith({
    Map<String, double>? scores,
    Set<String>? deductions,
  }) {
    return AccessSectionData(
      scores: scores ?? Map<String, double>.from(this.scores),
      deductions: deductions ?? Set<String>.from(this.deductions),
    );
  }

  Map<String, dynamic> toJson() => {
        'scores': scores,
        'deductions': deductions.toList(),
      };

  factory AccessSectionData.fromJson(Map<String, dynamic>? json) {
    if (json == null) return AccessSectionData.initialMax();
    final rawScores = (json['scores'] as Map?) ?? {};
    final parsedScores = <String, double>{};
    for (final c in RubricDefinitions.accessCriteria) {
      final v = rawScores[c.key];
      parsedScores[c.key] = v is num ? snapToQuarter(v.toDouble(), c.maxMark) : c.maxMark;
    }
    final rawDed = (json['deductions'] as List?) ?? [];
    return AccessSectionData(
      scores: parsedScores,
      deductions: rawDed.map((e) => e.toString()).toSet(),
    );
  }
}

class CanalCleaningShapingData {
  final Map<String, double> scores;
  final Set<String> deductions;

  const CanalCleaningShapingData({
    required this.scores,
    required this.deductions,
  });

  factory CanalCleaningShapingData.initialMax() {
    return CanalCleaningShapingData(
      scores: {
        for (final c in RubricDefinitions.cleaningShapingCriteria) c.key: c.maxMark,
      },
      deductions: <String>{},
    );
  }

  double get earnedSum {
    double sum = 0;
    for (final c in RubricDefinitions.cleaningShapingCriteria) {
      sum += scores[c.key] ?? c.maxMark;
    }
    return round2(sum);
  }

  double get deductionSum {
    double sum = 0;
    for (final d in RubricDefinitions.cleaningShapingDeductions) {
      if (deductions.contains(d.key)) {
        sum += d.penalty;
      }
    }
    return round2(sum);
  }

  double get canalTotal => round2(max(0.0, earnedSum - deductionSum));

  CanalCleaningShapingData copyWith({
    Map<String, double>? scores,
    Set<String>? deductions,
  }) {
    return CanalCleaningShapingData(
      scores: scores ?? Map<String, double>.from(this.scores),
      deductions: deductions ?? Set<String>.from(this.deductions),
    );
  }

  Map<String, dynamic> toJson() => {
        'scores': scores,
        'deductions': deductions.toList(),
      };

  factory CanalCleaningShapingData.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CanalCleaningShapingData.initialMax();
    final rawScores = (json['scores'] as Map?) ?? {};
    final parsedScores = <String, double>{};
    for (final c in RubricDefinitions.cleaningShapingCriteria) {
      final v = rawScores[c.key];
      parsedScores[c.key] = v is num ? snapToQuarter(v.toDouble(), c.maxMark) : c.maxMark;
    }
    final rawDed = (json['deductions'] as List?) ?? [];
    return CanalCleaningShapingData(
      scores: parsedScores,
      deductions: rawDed.map((e) => e.toString()).toSet(),
    );
  }
}

class CleaningShapingSectionData {
  final List<CanalCleaningShapingData> canals;
  final Set<String> stepDeductions;

  const CleaningShapingSectionData({
    required this.canals,
    required this.stepDeductions,
  });

  factory CleaningShapingSectionData.initialMax() {
    return CleaningShapingSectionData(
      canals: List.generate(4, (_) => CanalCleaningShapingData.initialMax()),
      stepDeductions: <String>{},
    );
  }

  double stepDeductionSum() {
    double sum = 0;
    for (final d in RubricDefinitions.cleaningShapingDeductions) {
      if (stepDeductions.contains(d.key)) {
        sum += d.penalty;
      }
    }
    return round2(sum);
  }

  double averageBeforeStepDeductions(int canalCount) {
    final active = canalCount.clamp(1, 4);
    double sum = 0;
    for (int i = 0; i < active; i++) {
      sum += canals[i].canalTotal;
    }
    return round2(sum / active);
  }

  double totalForCanals(int canalCount) {
    final avg = averageBeforeStepDeductions(canalCount);
    return round2(max(0.0, avg - stepDeductionSum()));
  }

  CleaningShapingSectionData copyWith({
    List<CanalCleaningShapingData>? canals,
    Set<String>? stepDeductions,
  }) {
    return CleaningShapingSectionData(
      canals: canals ?? List<CanalCleaningShapingData>.from(this.canals),
      stepDeductions: stepDeductions ?? Set<String>.from(this.stepDeductions),
    );
  }

  Map<String, dynamic> toJson() => {
        'canals': canals.map((c) => c.toJson()).toList(),
        'stepDeductions': stepDeductions.toList(),
      };

  factory CleaningShapingSectionData.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CleaningShapingSectionData.initialMax();
    final rawCanals = (json['canals'] as List?) ?? [];
    final parsedCanals = List.generate(4, (i) {
      if (i < rawCanals.length && rawCanals[i] is Map) {
        return CanalCleaningShapingData.fromJson(
          Map<String, dynamic>.from(rawCanals[i] as Map),
        );
      }
      return CanalCleaningShapingData.initialMax();
    });
    final rawStepDed = (json['stepDeductions'] as List?) ?? [];
    return CleaningShapingSectionData(
      canals: parsedCanals,
      stepDeductions: rawStepDed.map((e) => e.toString()).toSet(),
    );
  }
}

class MultiCanalCriteriaSectionData {
  final List<Map<String, double>> canals;

  const MultiCanalCriteriaSectionData({required this.canals});

  factory MultiCanalCriteriaSectionData.initialMax(List<CriterionDef> criteria) {
    return MultiCanalCriteriaSectionData(
      canals: List.generate(
        4,
        (_) => {for (final c in criteria) c.key: c.maxMark},
      ),
    );
  }

  double canalTotal(int canalIndex, List<CriterionDef> criteria) {
    final map = canals[canalIndex.clamp(0, 3)];
    double sum = 0;
    for (final c in criteria) {
      sum += map[c.key] ?? c.maxMark;
    }
    return round2(sum);
  }

  double totalForCanals(int canalCount, List<CriterionDef> criteria) {
    final active = canalCount.clamp(1, 4);
    double sum = 0;
    for (int i = 0; i < active; i++) {
      sum += canalTotal(i, criteria);
    }
    return round2(sum / active);
  }

  MultiCanalCriteriaSectionData copyWith({
    List<Map<String, double>>? canals,
  }) {
    return MultiCanalCriteriaSectionData(
      canals: canals ??
          this.canals.map((m) => Map<String, double>.from(m)).toList(),
    );
  }

  Map<String, dynamic> toJson() => {'canals': canals};

  factory MultiCanalCriteriaSectionData.fromJson(
    Map<String, dynamic>? json,
    List<CriterionDef> criteria,
  ) {
    if (json == null) return MultiCanalCriteriaSectionData.initialMax(criteria);
    final rawCanals = (json['canals'] as List?) ?? [];
    final parsed = List.generate(4, (i) {
      final raw = (i < rawCanals.length && rawCanals[i] is Map)
          ? Map<String, dynamic>.from(rawCanals[i] as Map)
          : <String, dynamic>{};
      return {
        for (final c in criteria)
          c.key: raw[c.key] is num
              ? snapToQuarter((raw[c.key] as num).toDouble(), c.maxMark)
              : c.maxMark,
      };
    });
    return MultiCanalCriteriaSectionData(canals: parsed);
  }
}

class InfectionControlSectionData {
  final Map<String, double> scores;

  const InfectionControlSectionData({required this.scores});

  factory InfectionControlSectionData.initialMax() {
    return InfectionControlSectionData(
      scores: {
        for (final c in RubricDefinitions.infectionControlCriteria) c.key: c.maxMark,
      },
    );
  }

  double get total {
    double sum = 0;
    for (final c in RubricDefinitions.infectionControlCriteria) {
      sum += scores[c.key] ?? c.maxMark;
    }
    return round2(sum);
  }

  InfectionControlSectionData copyWith({Map<String, double>? scores}) {
    return InfectionControlSectionData(
      scores: scores ?? Map<String, double>.from(this.scores),
    );
  }

  Map<String, dynamic> toJson() => {'scores': scores};

  factory InfectionControlSectionData.fromJson(Map<String, dynamic>? json) {
    if (json == null) return InfectionControlSectionData.initialMax();
    final rawScores = (json['scores'] as Map?) ?? {};
    return InfectionControlSectionData(
      scores: {
        for (final c in RubricDefinitions.infectionControlCriteria)
          c.key: rawScores[c.key] is num
              ? snapToQuarter((rawScores[c.key] as num).toDouble(), c.maxMark)
              : c.maxMark,
      },
    );
  }
}

class RubricExam {
  final String examId;
  final String studentId;
  final String studentName;
  final int semester; // 8, 9, or 10
  final String courseCode;
  final String clinic;
  final String unit;
  final String examDate; // YYYY-MM-DD
  /// 'in_progress' | 'pending_approval' | 'approved' (legacy 'completed' treated as approved)
  final String status;

  // Two-role workflow fields
  final String examStartedAt; // ISO UTC timestamp when Assistant marked exam started
  final String diagnosisConfirmedBy; // Staff member who confirmed diagnosis
  final String assignedExaminerName; // Examiner selected at Access Cavity correction
  final String assignedExaminerEmail; // Examiner email for Approval inbox routing
  final String assistantStaffName; // Assistant staff member entering marks
  final String finishedAt; // ISO UTC timestamp when submitted for Examiner approval
  final String approvedBy; // Examiner name who approved
  final String approvedAt; // ISO UTC timestamp when Examiner approved

  final int canalCount; // 1..4
  final List<String> canalLabels; // length 4
  final AccessSectionData access;
  final CleaningShapingSectionData cleaningShaping;
  final MultiCanalCriteriaSectionData masterCone;
  final MultiCanalCriteriaSectionData obturation;
  final InfectionControlSectionData infectionControl;
  final String notes;
  final String radiographLocalPath;
  final String radiographDriveUrl;
  final String radiographFileId;
  final bool radiographNeedsUpload;
  final Map<String, StepAuditEntry> stepAudit;
  final String updatedAt;
  final String updatedBy;
  final String syncStatus; // 'pending' | 'synced' | 'error'

  const RubricExam({
    required this.examId,
    required this.studentId,
    required this.studentName,
    required this.semester,
    this.courseCode = '',
    this.clinic = '',
    this.unit = '',
    required this.examDate,
    this.status = 'in_progress',
    this.examStartedAt = '',
    this.diagnosisConfirmedBy = '',
    this.assignedExaminerName = '',
    this.assignedExaminerEmail = '',
    this.assistantStaffName = '',
    this.finishedAt = '',
    this.approvedBy = '',
    this.approvedAt = '',
    this.canalCount = 1,
    this.canalLabels = const ['Canal 1', 'Canal 2', 'Canal 3', 'Canal 4'],
    required this.access,
    required this.cleaningShaping,
    required this.masterCone,
    required this.obturation,
    required this.infectionControl,
    this.notes = '',
    this.radiographLocalPath = '',
    this.radiographDriveUrl = '',
    this.radiographFileId = '',
    this.radiographNeedsUpload = false,
    this.stepAudit = const {},
    required this.updatedAt,
    this.updatedBy = '',
    this.syncStatus = 'pending',
  });

  factory RubricExam.createNew({
    required String examId,
    required String studentId,
    required String studentName,
    required int semester,
    String courseCode = '',
    String clinic = '',
    String unit = '',
    required String examDate,
    int canalCount = 1,
    String updatedBy = '',
    String examStartedAt = '',
    String diagnosisConfirmedBy = '',
    String assistantStaffName = '',
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    return RubricExam(
      examId: examId,
      studentId: studentId.trim(),
      studentName: studentName.trim(),
      semester: semester,
      courseCode: courseCode.trim(),
      clinic: clinic.trim(),
      unit: unit.trim(),
      examDate: examDate,
      status: 'in_progress',
      examStartedAt: examStartedAt,
      diagnosisConfirmedBy: diagnosisConfirmedBy.trim(),
      assistantStaffName: assistantStaffName.trim(),
      canalCount: canalCount.clamp(1, 4),
      canalLabels: const ['Canal 1', 'Canal 2', 'Canal 3', 'Canal 4'],
      access: AccessSectionData.initialMax(),
      cleaningShaping: CleaningShapingSectionData.initialMax(),
      masterCone: MultiCanalCriteriaSectionData.initialMax(
        RubricDefinitions.masterConeCriteria,
      ),
      obturation: MultiCanalCriteriaSectionData.initialMax(
        RubricDefinitions.obturationCriteria,
      ),
      infectionControl: InfectionControlSectionData.initialMax(),
      updatedAt: now,
      updatedBy: updatedBy,
      syncStatus: 'pending',
    );
  }

  bool get isExamStarted => examStartedAt.trim().isNotEmpty;
  bool get isPendingApproval => status == 'pending_approval';
  bool get isApproved => status == 'approved' || status == 'completed';
  bool get isCompleted => isApproved;

  /// Once an exam is approved by an examiner, ONLY that same examiner can edit
  /// or modify its marks. Unapproved exams remain editable by clinic staff.
  bool canBeEditedBy(StaffMember? staff) {
    if (!isApproved) return true;
    if (staff == null) return false;

    final myName = staff.name.trim().toLowerCase();
    final myEmail = staff.email.trim().toLowerCase();
    final approverName = approvedBy.trim().toLowerCase();
    final assignedName = assignedExaminerName.trim().toLowerCase();
    final assignedEmail = assignedExaminerEmail.trim().toLowerCase();

    if (approverName.isNotEmpty) {
      if (myName.isNotEmpty && myName == approverName) return true;
      if (assignedName.isNotEmpty &&
          approverName == assignedName &&
          assignedEmail.isNotEmpty &&
          myEmail == assignedEmail) {
        return true;
      }
      return false;
    }

    // Fallback for legacy 'completed' records created before approvedBy was tracked
    if (assignedEmail.isNotEmpty && myEmail == assignedEmail) return true;
    if (assignedName.isNotEmpty && myName == assignedName) return true;
    return false;
  }

  String get statusLabel {
    if (isApproved) return 'Approved';
    if (isPendingApproval) return 'Pending Approval';
    return 'In Progress';
  }

  double get accessScore => access.total;
  double get cleaningShapingScore => cleaningShaping.totalForCanals(canalCount);
  double get masterConeScore =>
      masterCone.totalForCanals(canalCount, RubricDefinitions.masterConeCriteria);
  double get obturationScore =>
      obturation.totalForCanals(canalCount, RubricDefinitions.obturationCriteria);
  double get infectionControlScore => infectionControl.total;

  double get finalTotal => round2(
        accessScore +
            cleaningShapingScore +
            masterConeScore +
            obturationScore +
            infectionControlScore,
      );

  List<String> get activeCanalLabels =>
      canalLabels.take(canalCount.clamp(1, 4)).toList();

  String get activeCanalLabelsText => activeCanalLabels.join(', ');

  String get deductionsSummary {
    final items = <String>[];
    for (final d in RubricDefinitions.accessDeductions) {
      if (access.deductions.contains(d.key)) {
        items.add('Access: ${d.label} (-${d.penalty.toStringAsFixed(0)})');
      }
    }
    for (final d in RubricDefinitions.cleaningShapingDeductions) {
      if (cleaningShaping.stepDeductions.contains(d.key)) {
        items.add('C&S Step: ${d.label} (-${d.penalty.toStringAsFixed(0)})');
      }
    }
    for (int i = 0; i < canalCount.clamp(1, 4); i++) {
      final cDed = cleaningShaping.canals[i].deductions;
      for (final d in RubricDefinitions.cleaningShapingDeductions) {
        if (cDed.contains(d.key)) {
          items.add(
            'C&S (${canalLabels[i]}): ${d.label} (-${d.penalty.toStringAsFixed(0)})',
          );
        }
      }
    }
    return items.join('; ');
  }

  String get examinersSummary {
    final names = <String>{};
    if (assignedExaminerName.trim().isNotEmpty) {
      names.add('Examiner: ${assignedExaminerName.trim()}');
    }
    if (assistantStaffName.trim().isNotEmpty) {
      names.add('Assistant: ${assistantStaffName.trim()}');
    }
    for (final entry in stepAudit.values) {
      if (entry.examinerName.trim().isNotEmpty &&
          entry.examinerName.trim() != assignedExaminerName.trim() &&
          entry.examinerName.trim() != assistantStaffName.trim()) {
        names.add(entry.examinerName.trim());
      }
    }
    if (names.isEmpty && updatedBy.trim().isNotEmpty) {
      names.add(updatedBy.trim());
    }
    return names.join(' | ');
  }

  bool get hasRadiograph =>
      radiographLocalPath.isNotEmpty || radiographDriveUrl.isNotEmpty;

  RubricExam copyWith({
    String? examId,
    String? studentId,
    String? studentName,
    int? semester,
    String? courseCode,
    String? clinic,
    String? unit,
    String? examDate,
    String? status,
    String? examStartedAt,
    String? diagnosisConfirmedBy,
    String? assignedExaminerName,
    String? assignedExaminerEmail,
    String? assistantStaffName,
    String? finishedAt,
    String? approvedBy,
    String? approvedAt,
    int? canalCount,
    List<String>? canalLabels,
    AccessSectionData? access,
    CleaningShapingSectionData? cleaningShaping,
    MultiCanalCriteriaSectionData? masterCone,
    MultiCanalCriteriaSectionData? obturation,
    InfectionControlSectionData? infectionControl,
    String? notes,
    String? radiographLocalPath,
    String? radiographDriveUrl,
    String? radiographFileId,
    bool? radiographNeedsUpload,
    Map<String, StepAuditEntry>? stepAudit,
    String? updatedAt,
    String? updatedBy,
    String? syncStatus,
  }) {
    return RubricExam(
      examId: examId ?? this.examId,
      studentId: studentId ?? this.studentId,
      studentName: studentName ?? this.studentName,
      semester: semester ?? this.semester,
      courseCode: courseCode ?? this.courseCode,
      clinic: clinic ?? this.clinic,
      unit: unit ?? this.unit,
      examDate: examDate ?? this.examDate,
      status: status ?? this.status,
      examStartedAt: examStartedAt ?? this.examStartedAt,
      diagnosisConfirmedBy: diagnosisConfirmedBy ?? this.diagnosisConfirmedBy,
      assignedExaminerName: assignedExaminerName ?? this.assignedExaminerName,
      assignedExaminerEmail: assignedExaminerEmail ?? this.assignedExaminerEmail,
      assistantStaffName: assistantStaffName ?? this.assistantStaffName,
      finishedAt: finishedAt ?? this.finishedAt,
      approvedBy: approvedBy ?? this.approvedBy,
      approvedAt: approvedAt ?? this.approvedAt,
      canalCount: (canalCount ?? this.canalCount).clamp(1, 4),
      canalLabels: canalLabels ?? List<String>.from(this.canalLabels),
      access: access ?? this.access,
      cleaningShaping: cleaningShaping ?? this.cleaningShaping,
      masterCone: masterCone ?? this.masterCone,
      obturation: obturation ?? this.obturation,
      infectionControl: infectionControl ?? this.infectionControl,
      notes: notes ?? this.notes,
      radiographLocalPath: radiographLocalPath ?? this.radiographLocalPath,
      radiographDriveUrl: radiographDriveUrl ?? this.radiographDriveUrl,
      radiographFileId: radiographFileId ?? this.radiographFileId,
      radiographNeedsUpload: radiographNeedsUpload ?? this.radiographNeedsUpload,
      stepAudit: stepAudit ?? Map<String, StepAuditEntry>.from(this.stepAudit),
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  Map<String, dynamic> toRubricPayloadJson() => {
        'canalCount': canalCount,
        'canalLabels': canalLabels,
        'examStartedAt': examStartedAt,
        'diagnosisConfirmedBy': diagnosisConfirmedBy,
        'assignedExaminerName': assignedExaminerName,
        'assignedExaminerEmail': assignedExaminerEmail,
        'assistantStaffName': assistantStaffName,
        'finishedAt': finishedAt,
        'approvedBy': approvedBy,
        'approvedAt': approvedAt,
        'access': access.toJson(),
        'cleaningShaping': cleaningShaping.toJson(),
        'masterCone': masterCone.toJson(),
        'obturation': obturation.toJson(),
        'infectionControl': infectionControl.toJson(),
        'stepAudit': stepAudit.map((k, v) => MapEntry(k, v.toJson())),
        'radiographDriveUrl': radiographDriveUrl,
        'radiographFileId': radiographFileId,
      };

  Map<String, dynamic> toDbMap() => {
        'exam_id': examId,
        'student_id': studentId,
        'student_name': studentName,
        'semester': semester,
        'course_code': courseCode,
        'clinic': clinic,
        'unit': unit,
        'exam_date': examDate,
        'status': status,
        'exam_started_at': examStartedAt,
        'diagnosis_confirmed_by': diagnosisConfirmedBy,
        'assigned_examiner_name': assignedExaminerName,
        'assigned_examiner_email': assignedExaminerEmail,
        'assistant_staff_name': assistantStaffName,
        'finished_at': finishedAt,
        'approved_by': approvedBy,
        'approved_at': approvedAt,
        'canal_count': canalCount,
        'access_score': accessScore,
        'cs_score': cleaningShapingScore,
        'master_cone_score': masterConeScore,
        'obturation_score': obturationScore,
        'infection_control_score': infectionControlScore,
        'final_total': finalTotal,
        'notes': notes,
        'radiograph_local_path': radiographLocalPath,
        'radiograph_drive_url': radiographDriveUrl,
        'radiograph_file_id': radiographFileId,
        'radiograph_needs_upload': radiographNeedsUpload ? 1 : 0,
        'updated_at': updatedAt,
        'updated_by': updatedBy,
        'sync_status': syncStatus,
        'rubric_json': jsonEncode(toRubricPayloadJson()),
      };

  Map<String, dynamic> toSheetsApiMap() => {
        'exam_id': examId,
        'student_id': studentId,
        'student_name': studentName,
        'semester': semester,
        'course_code': courseCode,
        'clinic': clinic,
        'unit': unit,
        'exam_date': examDate,
        'status': status,
        'exam_started_at': examStartedAt,
        'diagnosis_confirmed_by': diagnosisConfirmedBy,
        'assigned_examiner_name': assignedExaminerName,
        'assigned_examiner_email': assignedExaminerEmail,
        'assistant_staff_name': assistantStaffName,
        'finished_at': finishedAt,
        'approved_by': approvedBy,
        'approved_at': approvedAt,
        'canal_count': canalCount,
        'canal_labels': activeCanalLabelsText,
        'access_score': accessScore,
        'cs_score': cleaningShapingScore,
        'master_cone_score': masterConeScore,
        'obturation_score': obturationScore,
        'infection_control_score': infectionControlScore,
        'final_total': finalTotal,
        'deductions_summary': deductionsSummary,
        'examiners': examinersSummary,
        'notes': notes,
        'radiograph_url': radiographDriveUrl,
        'radiograph_file_id': radiographFileId,
        'updated_at': updatedAt,
        'updated_by': updatedBy,
        'rubric_json': jsonEncode(toRubricPayloadJson()),
      };

  factory RubricExam.fromDbOrApiMap(
    Map<String, dynamic> map, {
    String? existingLocalRadiographPath,
    bool existingNeedsUpload = false,
    String? overrideSyncStatus,
  }) {
    Map<String, dynamic> parsedPayload = {};
    final rawJson = (map['rubric_json'] ?? '{}').toString();
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        parsedPayload = decoded;
      }
    } catch (_) {}

    final rawLabels = parsedPayload['canalLabels'];
    final labels = List<String>.generate(4, (i) {
      if (rawLabels is List && i < rawLabels.length && rawLabels[i].toString().trim().isNotEmpty) {
        return rawLabels[i].toString();
      }
      return 'Canal ${i + 1}';
    });

    final rawAudit = parsedPayload['stepAudit'];
    final auditMap = <String, StepAuditEntry>{};
    if (rawAudit is Map) {
      rawAudit.forEach((key, value) {
        if (value is Map) {
          auditMap[key.toString()] = StepAuditEntry.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }

    final canalCount = int.tryParse(
          (parsedPayload['canalCount'] ?? map['canal_count'] ?? '1').toString(),
        ) ??
        1;

    String pickStr(String mapKey, String payloadKey) {
      final m = (map[mapKey] ?? '').toString().trim();
      if (m.isNotEmpty) return m;
      return (parsedPayload[payloadKey] ?? '').toString().trim();
    }

    final driveUrl = (map['radiograph_drive_url'] ??
            map['radiograph_url'] ??
            parsedPayload['radiographDriveUrl'] ??
            '')
        .toString();
    final fileId = (map['radiograph_file_id'] ??
            parsedPayload['radiographFileId'] ??
            '')
        .toString();

    return RubricExam(
      examId: (map['exam_id'] ?? '').toString(),
      studentId: (map['student_id'] ?? '').toString(),
      studentName: (map['student_name'] ?? '').toString(),
      semester: int.tryParse((map['semester'] ?? '8').toString()) ?? 8,
      courseCode: (map['course_code'] ?? '').toString(),
      clinic: (map['clinic'] ?? '').toString(),
      unit: (map['unit'] ?? '').toString(),
      examDate: (map['exam_date'] ?? '').toString(),
      status: (map['status'] ?? 'in_progress').toString(),
      examStartedAt: pickStr('exam_started_at', 'examStartedAt'),
      diagnosisConfirmedBy: pickStr('diagnosis_confirmed_by', 'diagnosisConfirmedBy'),
      assignedExaminerName: pickStr('assigned_examiner_name', 'assignedExaminerName'),
      assignedExaminerEmail: pickStr('assigned_examiner_email', 'assignedExaminerEmail'),
      assistantStaffName: pickStr('assistant_staff_name', 'assistantStaffName'),
      finishedAt: pickStr('finished_at', 'finishedAt'),
      approvedBy: pickStr('approved_by', 'approvedBy'),
      approvedAt: pickStr('approved_at', 'approvedAt'),
      canalCount: canalCount.clamp(1, 4),
      canalLabels: labels,
      access: AccessSectionData.fromJson(
        parsedPayload['access'] is Map
            ? Map<String, dynamic>.from(parsedPayload['access'] as Map)
            : null,
      ),
      cleaningShaping: CleaningShapingSectionData.fromJson(
        parsedPayload['cleaningShaping'] is Map
            ? Map<String, dynamic>.from(parsedPayload['cleaningShaping'] as Map)
            : null,
      ),
      masterCone: MultiCanalCriteriaSectionData.fromJson(
        parsedPayload['masterCone'] is Map
            ? Map<String, dynamic>.from(parsedPayload['masterCone'] as Map)
            : null,
        RubricDefinitions.masterConeCriteria,
      ),
      obturation: MultiCanalCriteriaSectionData.fromJson(
        parsedPayload['obturation'] is Map
            ? Map<String, dynamic>.from(parsedPayload['obturation'] as Map)
            : null,
        RubricDefinitions.obturationCriteria,
      ),
      infectionControl: InfectionControlSectionData.fromJson(
        parsedPayload['infectionControl'] is Map
            ? Map<String, dynamic>.from(parsedPayload['infectionControl'] as Map)
            : null,
      ),
      notes: (map['notes'] ?? '').toString(),
      radiographLocalPath:
          existingLocalRadiographPath ?? (map['radiograph_local_path'] ?? '').toString(),
      radiographDriveUrl: driveUrl,
      radiographFileId: fileId,
      radiographNeedsUpload: existingNeedsUpload ||
          (map['radiograph_needs_upload'] == 1 || map['radiograph_needs_upload'] == true),
      stepAudit: auditMap,
      updatedAt: (map['updated_at'] ?? '').toString(),
      updatedBy: (map['updated_by'] ?? '').toString(),
      syncStatus: overrideSyncStatus ?? (map['sync_status'] ?? 'synced').toString(),
    );
  }
}
