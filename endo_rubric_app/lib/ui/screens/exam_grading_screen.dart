import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/rubric_exam.dart';
import '../../models/staff_member.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/canal_selector_bar.dart';
import '../widgets/quarter_mark_slider.dart';
import '../widgets/radiograph_card.dart';

class ExamGradingScreen extends StatefulWidget {
  final AppController controller;
  final RubricExam initialExam;
  final int initialStep;

  const ExamGradingScreen({
    super.key,
    required this.controller,
    required this.initialExam,
    this.initialStep = 1, // Default to Access Cavity if already started, else 0
  });

  @override
  State<ExamGradingScreen> createState() => _ExamGradingScreenState();
}

class _ExamGradingScreenState extends State<ExamGradingScreen> {
  late RubricExam _exam;
  late TextEditingController _notesCtrl;
  late TextEditingController _diagnosisCtrl;
  late TextEditingController _examinerCustomCtrl;
  late TextEditingController _assistantCtrl;

  late int _activeStep; // 0..6
  int _selectedCanal = 0;
  bool _csDeductionApplyToStep = false;
  bool _hasUnsavedChanges = false;
  bool _isSaving = false;

  static const _stepTitles = [
    'Start & Diag',
    'Access',
    'C&S',
    'Master Cone',
    'Obturation',
    'Infection',
    'X-Ray & Finish',
  ];

  @override
  void initState() {
    super.initState();
    _exam = widget.initialExam;
    _notesCtrl = TextEditingController(text: _exam.notes);
    _diagnosisCtrl = TextEditingController(text: _exam.diagnosisConfirmedBy);
    _examinerCustomCtrl = TextEditingController(text: _exam.assignedExaminerName);
    _assistantCtrl = TextEditingController(
      text: _exam.assistantStaffName.isNotEmpty
          ? _exam.assistantStaffName
          : (widget.controller.currentStaff?.isAssistant == true
              ? widget.controller.currentStaff!.name
              : ''),
    );

    // If exam hasn't been marked started yet, land on Step 0 (Start & Diagnosis)
    _activeStep = _exam.isExamStarted ? widget.initialStep.clamp(0, 6) : 0;

    if (_exam.cleaningShaping.stepDeductions.isNotEmpty) {
      _csDeductionApplyToStep = true;
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _diagnosisCtrl.dispose();
    _examinerCustomCtrl.dispose();
    _assistantCtrl.dispose();
    super.dispose();
  }

  StaffMember? get _currentStaff => widget.controller.currentStaff;
  String get _staffName => _currentStaff?.name ?? 'Staff';
  String get _staffEmail => _currentStaff?.email ?? '';
  bool get _isLockedForCurrentUser => !_exam.canBeEditedBy(_currentStaff);
  String get _approverDisplay => _exam.approvedBy.isNotEmpty
      ? _exam.approvedBy
      : (_exam.assignedExaminerName.isNotEmpty
          ? _exam.assignedExaminerName
          : 'the approving examiner');

  String _formatTimestamp(String iso) {
    if (iso.trim().isEmpty) return 'Not recorded';
    try {
      return DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  void _mutateExam(RubricExam Function(RubricExam current) updater, {String? auditSection}) {
    if (_isLockedForCurrentUser) return;
    setState(() {
      var next = updater(_exam);
      if (auditSection != null) {
        final audit = Map<String, StepAuditEntry>.from(next.stepAudit);
        audit[auditSection] = StepAuditEntry(
          examinerName: _staffName,
          examinerEmail: _staffEmail,
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        );
        next = next.copyWith(stepAudit: audit);
      }
      _exam = next;
      _hasUnsavedChanges = true;
    });
  }

  Future<void> _saveDraft() async {
    if (_isLockedForCurrentUser) return;
    setState(() => _isSaving = true);
    final updated = _exam.copyWith(
      notes: _notesCtrl.text.trim(),
      diagnosisConfirmedBy: _diagnosisCtrl.text.trim(),
      assignedExaminerName: _examinerCustomCtrl.text.trim(),
      assistantStaffName: _assistantCtrl.text.trim(),
    );
    await widget.controller.saveExam(updated);
    if (!mounted) return;
    setState(() {
      _exam = updated;
      _hasUnsavedChanges = false;
      _isSaving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Progress saved (${updated.finalTotal.toStringAsFixed(2)} / 20). Queued for Google Sheets sync.',
        ),
        backgroundColor: AppTheme.navy,
      ),
    );
  }

  Future<void> _finishAndSendForApproval() async {
    if (_isLockedForCurrentUser) return;
    final examinerName = _examinerCustomCtrl.text.trim();
    if (examinerName.isEmpty) {
      final picked = await _promptSelectExaminerDialog();
      if (!picked) return;
    }

    setState(() => _isSaving = true);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final assistantName = _assistantCtrl.text.trim().isNotEmpty
        ? _assistantCtrl.text.trim()
        : _staffName;

    final updated = _exam.copyWith(
      notes: _notesCtrl.text.trim(),
      diagnosisConfirmedBy: _diagnosisCtrl.text.trim(),
      assignedExaminerName: _examinerCustomCtrl.text.trim(),
      assistantStaffName: assistantName,
      examStartedAt: _exam.examStartedAt.isNotEmpty ? _exam.examStartedAt : nowIso,
      finishedAt: nowIso,
      status: 'pending_approval',
    );
    await widget.controller.saveExam(updated);
    if (!mounted) return;
    setState(() {
      _exam = updated;
      _hasUnsavedChanges = false;
      _isSaving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Submitted for ${updated.assignedExaminerName}\'s approval (${updated.finalTotal.toStringAsFixed(2)} / 20).',
        ),
        backgroundColor: AppTheme.teal,
      ),
    );
    Navigator.of(context).pop();
  }

  Future<void> _approveAsExaminer() async {
    if (_isLockedForCurrentUser) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve Clinical Exam?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Student: ${_exam.studentName} (${_exam.studentId})'),
            Text('Final Score: ${_exam.finalTotal.toStringAsFixed(2)} / 20'),
            if (_exam.assistantStaffName.isNotEmpty)
              Text('Assistant Staff: ${_exam.assistantStaffName}'),
            const SizedBox(height: 8),
            const Text(
              'Approving will record your name and timestamp and sync to the Google Sheet.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.verified),
            label: const Text('Approve Exam'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSaving = true);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updated = _exam.copyWith(
      notes: _notesCtrl.text.trim(),
      diagnosisConfirmedBy: _diagnosisCtrl.text.trim(),
      assignedExaminerName: _examinerCustomCtrl.text.trim().isNotEmpty
          ? _examinerCustomCtrl.text.trim()
          : _staffName,
      assignedExaminerEmail: _exam.assignedExaminerEmail.isNotEmpty
          ? _exam.assignedExaminerEmail
          : _staffEmail,
      assistantStaffName: _assistantCtrl.text.trim(),
      finishedAt: _exam.finishedAt.isNotEmpty ? _exam.finishedAt : nowIso,
      approvedBy: _staffName,
      approvedAt: nowIso,
      status: 'approved',
    );
    await widget.controller.saveExam(updated);
    if (!mounted) return;
    setState(() {
      _exam = updated;
      _hasUnsavedChanges = false;
      _isSaving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Exam approved by $_staffName and synced.'),
        backgroundColor: AppTheme.success,
      ),
    );
    Navigator.of(context).pop();
  }

  Future<bool> _promptSelectExaminerDialog() async {
    final examiners = widget.controller.examinersDirectory;
    final ctrl = TextEditingController(text: _examinerCustomCtrl.text);
    String selectedEmail = _exam.assignedExaminerEmail;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Select Examiner for Approval'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose the Examiner who corrected the Access Cavity / marked this exam so it appears in their Approval inbox:',
                  style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 12),
                if (examiners.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: examiners.map((ex) {
                      final isSel = ctrl.text.trim().toLowerCase() == ex.name.toLowerCase();
                      return ChoiceChip(
                        label: Text(ex.name),
                        selected: isSel,
                        onSelected: (_) {
                          setDlgState(() {
                            ctrl.text = ex.name;
                            selectedEmail = ex.email;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: ctrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Examiner Name *',
                    hintText: 'e.g. Dr. Ahmed ...',
                  ),
                  onChanged: (_) => selectedEmail = '',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Confirm Examiner'),
            ),
          ],
        ),
      ),
    );

    if (result == true && ctrl.text.trim().isNotEmpty) {
      _examinerCustomCtrl.text = ctrl.text.trim();
      _mutateExam(
        (cur) => cur.copyWith(
          assignedExaminerName: ctrl.text.trim(),
          assignedExaminerEmail: selectedEmail,
        ),
      );
      return true;
    }
    return false;
  }

  Future<bool> _confirmLeaveIfDirty() async {
    if (!_hasUnsavedChanges) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved Changes'),
        content: const Text('Save your grading progress before leaving this exam?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('Discard', style: TextStyle(color: AppTheme.danger)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save Draft'),
          ),
        ],
      ),
    );
    if (choice == 'save') {
      await _saveDraft();
      return true;
    }
    return choice == 'discard';
  }

  Future<void> _editMetadataDialog() async {
    final courseCtrl = TextEditingController(text: _exam.courseCode);
    final clinicCtrl = TextEditingController(text: _exam.clinic);
    final unitCtrl = TextEditingController(text: _exam.unit);
    int sem = _exam.semester;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final coursePresets = widget.controller.settings.courseCodesBySemester[sem] ?? const [];
          return AlertDialog(
            title: const Text('Edit Exam Info'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_exam.studentName} (${_exam.studentId})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    children: [8, 9, 10].map((s) {
                      return ChoiceChip(
                        label: Text('Sem $s'),
                        selected: sem == s,
                        onSelected: (_) => setDlgState(() {
                          sem = s;
                          courseCtrl.text = widget.controller.settings
                              .defaultCourseCodeForSemester(s);
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: coursePresets
                        .map(
                          (c) => ActionChip(
                            label: Text(c),
                            onPressed: () => setDlgState(() => courseCtrl.text = c),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: courseCtrl,
                    decoration: const InputDecoration(labelText: 'Course Code'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: clinicCtrl,
                    decoration: const InputDecoration(labelText: 'Clinic'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(labelText: 'Unit'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Update'),
              ),
            ],
          );
        },
      ),
    );

    if (saved == true) {
      _mutateExam(
        (cur) => cur.copyWith(
          semester: sem,
          courseCode: courseCtrl.text.trim(),
          clinic: clinicCtrl.text.trim(),
          unit: unitCtrl.text.trim(),
        ),
      );
    }
  }

  Future<void> _renameCanal(int idx) async {
    final nextLabel = await showCanalLabelDialog(
      context,
      canalIndex: idx,
      currentLabel: _exam.canalLabels[idx],
    );
    if (nextLabel != null) {
      _mutateExam((cur) {
        final labels = List<String>.from(cur.canalLabels);
        labels[idx] = nextLabel;
        return cur.copyWith(canalLabels: labels);
      });
    }
  }

  void _addCanal() {
    if (_exam.canalCount >= 4) return;
    _mutateExam((cur) => cur.copyWith(canalCount: cur.canalCount + 1));
    setState(() => _selectedCanal = _exam.canalCount - 1);
  }

  void _removeLastCanal() {
    if (_exam.canalCount <= 1) return;
    _mutateExam((cur) => cur.copyWith(canalCount: cur.canalCount - 1));
    if (_selectedCanal >= _exam.canalCount) {
      setState(() => _selectedCanal = _exam.canalCount - 1);
    }
  }

  String _stepScoreBadge(int index) {
    switch (index) {
      case 0:
        return _exam.isExamStarted ? 'Started ✓' : 'Start';
      case 1:
        return '${_exam.accessScore.toStringAsFixed(2)}/7';
      case 2:
        return '${_exam.cleaningShapingScore.toStringAsFixed(2)}/5';
      case 3:
        return '${_exam.masterConeScore.toStringAsFixed(2)}/2';
      case 4:
        return '${_exam.obturationScore.toStringAsFixed(2)}/2';
      case 5:
        return '${_exam.infectionControlScore.toStringAsFixed(2)}/4';
      default:
        if (_exam.isApproved) return 'Approved ✓';
        if (_exam.isPendingApproval) return 'Pending';
        return _exam.hasRadiograph ? 'X-Ray ✓' : 'Finish';
    }
  }

  Widget _buildAuditBanner(String sectionKey) {
    final entry = _exam.stepAudit[sectionKey];
    if (entry == null) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Text(
          'All criteria start at maximum — drag sliders down in 0.25 increments where needed.',
          style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
        ),
      );
    }
    String timeLabel = '';
    try {
      final dt = DateTime.parse(entry.updatedAt).toLocal();
      timeLabel = DateFormat('dd MMM, HH:mm').format(dt);
    } catch (_) {}

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_user_outlined, size: 16, color: AppTheme.success),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Entered by ${entry.examinerName}${timeLabel.isNotEmpty ? ' • $timeLabel' : ''}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF166534),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCriteriaGrid(List<Widget> items, bool isWide) {
    if (!isWide) {
      return Column(
        children: items
            .map((w) => Padding(padding: const EdgeInsets.only(bottom: 10), child: w))
            .toList(),
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: items.map((w) => SizedBox(width: 340, child: w)).toList(),
    );
  }

  Widget _buildStartAndDiagnosisSection() {
    final staffList = widget.controller.staffDirectory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Exam Start & Diagnosis Confirmation',
          subtitle: 'Step 0 — Record exam start timestamp and diagnosis confirmation',
          scoreText: _exam.isExamStarted ? 'Started ✓' : 'Not Started',
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _exam.isExamStarted ? Icons.check_circle : Icons.schedule,
                      color: _exam.isExamStarted ? AppTheme.success : AppTheme.warning,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _exam.isExamStarted
                                ? 'Exam Marked as Started'
                                : 'Exam Not Started Yet',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                            ),
                          ),
                          Text(
                            _exam.isExamStarted
                                ? 'Timestamp: ${_formatTimestamp(_exam.examStartedAt)}'
                                : 'Tap the button below when the student starts the exam.',
                            style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!_isLockedForCurrentUser) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _exam.isExamStarted ? AppTheme.navy : AppTheme.teal,
                      ),
                      onPressed: () {
                        final nowIso = DateTime.now().toUtc().toIso8601String();
                        _mutateExam(
                          (cur) => cur.copyWith(
                            examStartedAt: nowIso,
                            assistantStaffName: _assistantCtrl.text.trim().isNotEmpty
                                ? _assistantCtrl.text.trim()
                                : _staffName,
                          ),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Exam start timestamp recorded: ${_formatTimestamp(nowIso)}',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        _exam.isExamStarted
                            ? 'Update Exam Start Timestamp to Now'
                            : 'Mark Exam as Started Now',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Staff Member Who Confirmed Diagnosis',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Select from the department staff list or type the staff member\'s name.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
                if (staffList.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: staffList.map((s) {
                      final selected = _diagnosisCtrl.text.trim().toLowerCase() ==
                          s.name.trim().toLowerCase();
                      return ChoiceChip(
                        label: Text('${s.name} (${s.roleDisplayName})'),
                        selected: selected,
                        onSelected: _isLockedForCurrentUser
                            ? null
                            : (_) {
                                _diagnosisCtrl.text = s.name;
                                _mutateExam(
                                  (cur) => cur.copyWith(diagnosisConfirmedBy: s.name),
                                );
                              },
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _diagnosisCtrl,
                  enabled: !_isLockedForCurrentUser,
                  readOnly: _isLockedForCurrentUser,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Diagnosis Confirmed By',
                    prefixIcon: Icon(Icons.verified_outlined),
                  ),
                  onChanged: (v) {
                    _mutateExam((cur) => cur.copyWith(diagnosisConfirmedBy: v.trim()));
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _assistantCtrl,
                  enabled: !_isLockedForCurrentUser,
                  readOnly: _isLockedForCurrentUser,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Assistant Staff Entering Marks',
                    hintText: 'Name of assistant staff member',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  onChanged: (v) {
                    _mutateExam((cur) => cur.copyWith(assistantStaffName: v.trim()));
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAccessSection(bool isWide) {
    final access = _exam.access;
    final examiners = widget.controller.examinersDirectory;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Access Cavity Preparation',
          subtitle:
              'Earned ${access.earnedSum.toStringAsFixed(2)} - Deductions ${access.deductionSum.toStringAsFixed(2)}',
          scoreText: '${_exam.accessScore.toStringAsFixed(2)} / 7',
        ),
        const SizedBox(height: 10),

        // Examiner Assignment Card (Required at Access Cavity Correction!)
        Card(
          color: const Color(0xFFF8FAFC),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: _exam.assignedExaminerName.isEmpty
                  ? AppTheme.gold
                  : AppTheme.teal.withOpacity(0.5),
              width: 1.4,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _exam.assignedExaminerName.isEmpty
                          ? Icons.person_search
                          : Icons.how_to_reg,
                      color: _exam.assignedExaminerName.isEmpty
                          ? AppTheme.warning
                          : AppTheme.teal,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Examiner (Access Cavity Correction)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: AppTheme.navy,
                            ),
                          ),
                          Text(
                            'Select who is marking this exam so it appears in their Approvals queue when finished.',
                            style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (examiners.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: examiners.map((ex) {
                      final isSelected =
                          _examinerCustomCtrl.text.trim().toLowerCase() ==
                              ex.name.trim().toLowerCase();
                      return ChoiceChip(
                        selected: isSelected,
                        selectedColor: AppTheme.navy,
                        label: Text(
                          ex.name,
                          style: TextStyle(
                            color: isSelected ? Colors.white : AppTheme.navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onSelected: _isLockedForCurrentUser
                            ? null
                            : (_) {
                                _examinerCustomCtrl.text = ex.name;
                                _mutateExam(
                                  (cur) => cur.copyWith(
                                    assignedExaminerName: ex.name,
                                    assignedExaminerEmail: ex.email,
                                  ),
                                  auditSection: 'access',
                                );
                              },
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _examinerCustomCtrl,
                  enabled: !_isLockedForCurrentUser,
                  readOnly: _isLockedForCurrentUser,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: examiners.isEmpty
                        ? 'Examiner Name *'
                        : 'Selected Examiner (or type custom)',
                    prefixIcon: const Icon(Icons.school_outlined),
                  ),
                  onChanged: (v) {
                    // Match email if name matches directory
                    final match = examiners.where(
                      (e) => e.name.trim().toLowerCase() == v.trim().toLowerCase(),
                    );
                    _mutateExam(
                      (cur) => cur.copyWith(
                        assignedExaminerName: v.trim(),
                        assignedExaminerEmail: match.isNotEmpty ? match.first.email : '',
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        _buildAuditBanner('access'),
        _buildCriteriaGrid(
          RubricDefinitions.accessCriteria.map((c) {
            return QuarterMarkSlider(
              label: c.label,
              value: access.scores[c.key] ?? c.maxMark,
              maxMark: c.maxMark,
              enabled: !_isLockedForCurrentUser,
              onChanged: (v) {
                _mutateExam(
                  (cur) => cur.copyWith(
                    access: cur.access.copyWith(
                      scores: {...cur.access.scores, c.key: v},
                    ),
                  ),
                  auditSection: 'access',
                );
              },
            );
          }).toList(),
          isWide,
        ),
        const SizedBox(height: 14),
        _DeductionsCard(
          title: 'Procedural Error Deductions (Access)',
          deductions: RubricDefinitions.accessDeductions,
          selectedKeys: access.deductions,
          enabled: !_isLockedForCurrentUser,
          onToggle: (key, checked) {
            _mutateExam(
              (cur) {
                final set = Set<String>.from(cur.access.deductions);
                if (checked) {
                  set.add(key);
                } else {
                  set.remove(key);
                }
                return cur.copyWith(access: cur.access.copyWith(deductions: set));
              },
              auditSection: 'access',
            );
          },
        ),
      ],
    );
  }

  Widget _buildCleaningShapingSection(bool isWide) {
    final cs = _exam.cleaningShaping;
    final activeCanalIdx = _selectedCanal.clamp(0, _exam.canalCount - 1);
    final canalData = cs.canals[activeCanalIdx];
    final canalScores = List.generate(
      _exam.canalCount,
      (i) => cs.canals[i].canalTotal,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Cleaning & Shaping',
          subtitle: _exam.canalCount > 1
              ? 'Average of ${_exam.canalCount} canals'
                  '${cs.stepDeductionSum() > 0 ? ' - ${cs.stepDeductionSum().toStringAsFixed(0)} step deduction' : ''}'
              : 'Single canal total',
          scoreText: '${_exam.cleaningShapingScore.toStringAsFixed(2)} / 5',
        ),
        const SizedBox(height: 8),
        _buildAuditBanner('cleaningShaping'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CanalSelectorBar(
                  canalCount: _exam.canalCount,
                  selectedIndex: activeCanalIdx,
                  canalLabels: _exam.canalLabels,
                  canalScores: canalScores,
                  canalMax: 5.0,
                  enabled: !_isLockedForCurrentUser,
                  onSelectCanal: (i) => setState(() => _selectedCanal = i),
                  onAddCanal: _addCanal,
                  onRemoveLastCanal: _exam.canalCount > 1 ? _removeLastCanal : null,
                  onRenameCanal: _renameCanal,
                ),
                if (!_isLockedForCurrentUser && _exam.canalCount > 1) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        _mutateExam(
                          (cur) {
                            final src = cur.cleaningShaping.canals[activeCanalIdx];
                            final updated = List<CanalCleaningShapingData>.generate(4, (i) {
                              if (i < cur.canalCount) {
                                return CanalCleaningShapingData(
                                  scores: Map<String, double>.from(src.scores),
                                  deductions: Set<String>.from(src.deductions),
                                );
                              }
                              return cur.cleaningShaping.canals[i];
                            });
                            return cur.copyWith(
                              cleaningShaping: cur.cleaningShaping.copyWith(canals: updated),
                            );
                          },
                          auditSection: 'cleaningShaping',
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Copied ${_exam.canalLabels[activeCanalIdx]} scores to all ${_exam.canalCount} canals.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_all, size: 18),
                      label: Text('Copy ${_exam.canalLabels[activeCanalIdx]} → All Canals'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildCriteriaGrid(
          RubricDefinitions.cleaningShapingCriteria.map((c) {
            return QuarterMarkSlider(
              label: c.label,
              value: canalData.scores[c.key] ?? c.maxMark,
              maxMark: c.maxMark,
              enabled: !_isLockedForCurrentUser,
              onChanged: (v) {
                _mutateExam(
                  (cur) {
                    final list = List<CanalCleaningShapingData>.from(cur.cleaningShaping.canals);
                    list[activeCanalIdx] = list[activeCanalIdx].copyWith(
                      scores: {...list[activeCanalIdx].scores, c.key: v},
                    );
                    return cur.copyWith(
                      cleaningShaping: cur.cleaningShaping.copyWith(canals: list),
                    );
                  },
                  auditSection: 'cleaningShaping',
                );
              },
            );
          }).toList(),
          isWide,
        ),
        const SizedBox(height: 14),
        if (_exam.canalCount > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Apply C&S deductions to:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(_exam.canalLabels[activeCanalIdx]),
                    ),
                    const ButtonSegment(
                      value: true,
                      label: Text('Whole Step'),
                    ),
                  ],
                  selected: {_csDeductionApplyToStep},
                  onSelectionChanged: (v) =>
                      setState(() => _csDeductionApplyToStep = v.first),
                ),
              ],
            ),
          ),
        _DeductionsCard(
          title: _csDeductionApplyToStep && _exam.canalCount > 1
              ? 'Procedural Deductions (Applied to C&S Step Total)'
              : 'Procedural Deductions (${_exam.canalLabels[activeCanalIdx]})',
          deductions: RubricDefinitions.cleaningShapingDeductions,
          selectedKeys: _csDeductionApplyToStep && _exam.canalCount > 1
              ? cs.stepDeductions
              : canalData.deductions,
          enabled: !_isLockedForCurrentUser,
          onToggle: (key, checked) {
            _mutateExam(
              (cur) {
                if (_csDeductionApplyToStep && cur.canalCount > 1) {
                  final set = Set<String>.from(cur.cleaningShaping.stepDeductions);
                  if (checked) {
                    set.add(key);
                  } else {
                    set.remove(key);
                  }
                  return cur.copyWith(
                    cleaningShaping: cur.cleaningShaping.copyWith(stepDeductions: set),
                  );
                } else {
                  final list = List<CanalCleaningShapingData>.from(cur.cleaningShaping.canals);
                  final set = Set<String>.from(list[activeCanalIdx].deductions);
                  if (checked) {
                    set.add(key);
                  } else {
                    set.remove(key);
                  }
                  list[activeCanalIdx] = list[activeCanalIdx].copyWith(deductions: set);
                  return cur.copyWith(
                    cleaningShaping: cur.cleaningShaping.copyWith(canals: list),
                  );
                }
              },
              auditSection: 'cleaningShaping',
            );
          },
        ),
      ],
    );
  }

  Widget _buildMultiCanalSection({
    required bool isWide,
    required String title,
    required String auditKey,
    required double sectionScore,
    required double maxTotal,
    required List<CriterionDef> criteria,
    required MultiCanalCriteriaSectionData sectionData,
    required RubricExam Function(RubricExam cur, MultiCanalCriteriaSectionData next)
        applySection,
    String? applyToAllKey,
  }) {
    final activeCanalIdx = _selectedCanal.clamp(0, _exam.canalCount - 1);
    final canalScores = List.generate(
      _exam.canalCount,
      (i) => sectionData.canalTotal(i, criteria),
    );
    final currentMap = sectionData.canals[activeCanalIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: title,
          subtitle: _exam.canalCount > 1
              ? 'Average of ${_exam.canalCount} canals'
              : 'Single canal total',
          scoreText: '${sectionScore.toStringAsFixed(2)} / ${maxTotal.toStringAsFixed(0)}',
        ),
        const SizedBox(height: 8),
        _buildAuditBanner(auditKey),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CanalSelectorBar(
                  canalCount: _exam.canalCount,
                  selectedIndex: activeCanalIdx,
                  canalLabels: _exam.canalLabels,
                  canalScores: canalScores,
                  canalMax: maxTotal,
                  enabled: !_isLockedForCurrentUser,
                  onSelectCanal: (i) => setState(() => _selectedCanal = i),
                  onAddCanal: _addCanal,
                  onRemoveLastCanal: _exam.canalCount > 1 ? _removeLastCanal : null,
                  onRenameCanal: _renameCanal,
                ),
                if (!_isLockedForCurrentUser && _exam.canalCount > 1) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        _mutateExam(
                          (cur) {
                            final src = Map<String, double>.from(currentMap);
                            final nextCanals = List.generate(4, (i) {
                              if (i < cur.canalCount) {
                                return Map<String, double>.from(src);
                              }
                              return Map<String, double>.from(sectionData.canals[i]);
                            });
                            return applySection(
                              cur,
                              MultiCanalCriteriaSectionData(canals: nextCanals),
                            );
                          },
                          auditSection: auditKey,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Copied ${_exam.canalLabels[activeCanalIdx]} scores to all canals.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_all, size: 18),
                      label: Text('Copy ${_exam.canalLabels[activeCanalIdx]} → All Canals'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildCriteriaGrid(
          criteria.map((c) {
            final currentVal = currentMap[c.key] ?? c.maxMark;
            return QuarterMarkSlider(
              label: c.label,
              value: currentVal,
              maxMark: c.maxMark,
              enabled: !_isLockedForCurrentUser,
              trailingAction: (!_isLockedForCurrentUser &&
                      applyToAllKey == c.key &&
                      _exam.canalCount > 1)
                  ? TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        _mutateExam(
                          (cur) {
                            final nextCanals = List.generate(4, (i) {
                              final m = Map<String, double>.from(sectionData.canals[i]);
                              if (i < cur.canalCount) m[c.key] = currentVal;
                              return m;
                            });
                            return applySection(
                              cur,
                              MultiCanalCriteriaSectionData(canals: nextCanals),
                            );
                          },
                          auditSection: auditKey,
                        );
                      },
                      child: const Text('Apply all', style: TextStyle(fontSize: 12)),
                    )
                  : null,
              onChanged: (v) {
                _mutateExam(
                  (cur) {
                    final nextCanals = sectionData.canals
                        .map((m) => Map<String, double>.from(m))
                        .toList();
                    nextCanals[activeCanalIdx][c.key] = v;
                    return applySection(
                      cur,
                      MultiCanalCriteriaSectionData(canals: nextCanals),
                    );
                  },
                  auditSection: auditKey,
                );
              },
            );
          }).toList(),
          isWide,
        ),
      ],
    );
  }

  Widget _buildInfectionControlSection(bool isWide) {
    final inf = _exam.infectionControl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Infection Control',
          subtitle: 'Isolation (2) + Patient Safety (1) + Personal Safety (1)',
          scoreText: '${_exam.infectionControlScore.toStringAsFixed(2)} / 4',
        ),
        const SizedBox(height: 8),
        _buildAuditBanner('infectionControl'),
        _buildCriteriaGrid(
          RubricDefinitions.infectionControlCriteria.map((c) {
            return QuarterMarkSlider(
              label: c.label,
              value: inf.scores[c.key] ?? c.maxMark,
              maxMark: c.maxMark,
              enabled: !_isLockedForCurrentUser,
              onChanged: (v) {
                _mutateExam(
                  (cur) => cur.copyWith(
                    infectionControl: cur.infectionControl.copyWith(
                      scores: {...cur.infectionControl.scores, c.key: v},
                    ),
                  ),
                  auditSection: 'infectionControl',
                );
              },
            );
          }).toList(),
          isWide,
        ),
      ],
    );
  }

  Widget _buildFinishAndRadiographSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Case Radiographs & Approval Summary',
          subtitle: 'Attach case radiograph composite, verify staff details, and submit or approve',
          scoreText: '${_exam.finalTotal.toStringAsFixed(2)} / 20',
        ),
        const SizedBox(height: 12),

        // Workflow & Staff Audit Card
        Card(
          color: _exam.isApproved
              ? const Color(0xFFF0FDF4)
              : (_exam.isPendingApproval ? const Color(0xFFFFFBEB) : Colors.white),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _exam.isApproved
                          ? Icons.verified
                          : (_exam.isPendingApproval
                              ? Icons.hourglass_top_rounded
                              : Icons.pending_actions),
                      color: _exam.isApproved
                          ? AppTheme.success
                          : (_exam.isPendingApproval ? AppTheme.warning : AppTheme.navy),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Status: ${_exam.statusLabel}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _MetaInfoLine('Exam Started', _formatTimestamp(_exam.examStartedAt)),
                _MetaInfoLine(
                  'Diagnosis Confirmed By',
                  _diagnosisCtrl.text.trim().isEmpty ? 'Not entered' : _diagnosisCtrl.text.trim(),
                ),
                _MetaInfoLine(
                  'Examiner (Access Cavity)',
                  _examinerCustomCtrl.text.trim().isEmpty
                      ? 'Not selected yet'
                      : _examinerCustomCtrl.text.trim(),
                ),
                _MetaInfoLine(
                  'Assistant Staff',
                  _assistantCtrl.text.trim().isEmpty ? 'Not entered' : _assistantCtrl.text.trim(),
                ),
                if (_exam.finishedAt.isNotEmpty)
                  _MetaInfoLine('Submitted for Approval', _formatTimestamp(_exam.finishedAt)),
                if (_exam.isApproved && _exam.approvedBy.isNotEmpty)
                  _MetaInfoLine(
                    'Approved By',
                    '${_exam.approvedBy} (${_formatTimestamp(_exam.approvedAt)})',
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        RadiographCard(
          examId: _exam.examId,
          localPath: _exam.radiographLocalPath,
          driveUrl: _exam.radiographDriveUrl,
          needsUpload: _exam.radiographNeedsUpload,
          readOnly: _isLockedForCurrentUser,
          onImageAttached: (path) {
            _mutateExam(
              (cur) => cur.copyWith(
                radiographLocalPath: path,
                radiographNeedsUpload: true,
              ),
            );
          },
          onImageRemoved: () {
            _mutateExam(
              (cur) => cur.copyWith(
                radiographLocalPath: '',
                radiographDriveUrl: '',
                radiographFileId: '',
                radiographNeedsUpload: false,
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Examiner / Assistant Notes',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesCtrl,
                  enabled: !_isLockedForCurrentUser,
                  readOnly: _isLockedForCurrentUser,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Clinical remarks, procedural notes, retake eligibility remarks...',
                  ),
                  onChanged: (_) {
                    if (!_isLockedForCurrentUser && !_hasUnsavedChanges) {
                      setState(() => _hasUnsavedChanges = true);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Score Breakdown',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                ),
                const SizedBox(height: 10),
                _SummaryRow('Access Cavity Preparation', _exam.accessScore, 7),
                _SummaryRow(
                  'Cleaning & Shaping (${_exam.canalCount} canal${_exam.canalCount > 1 ? 's' : ''})',
                  _exam.cleaningShapingScore,
                  5,
                ),
                _SummaryRow('Master Cone Selection', _exam.masterConeScore, 2),
                _SummaryRow('Obturation', _exam.obturationScore, 2),
                _SummaryRow('Infection Control', _exam.infectionControlScore, 4),
                const Divider(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'FINAL TOTAL',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: AppTheme.navy,
                        ),
                      ),
                    ),
                    Text(
                      '${_exam.finalTotal.toStringAsFixed(2)} / 20',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        color: AppTheme.navy,
                      ),
                    ),
                  ],
                ),
                if (_exam.deductionsSummary.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      'Deductions: ${_exam.deductionsSummary}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ExpansionTile(
            leading: const Icon(Icons.info_outline, color: AppTheme.navy),
            title: const Text(
              'Official Rubric Footnotes & Definitions',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(RubricDefinitions.multiCanalRuleLegend, style: TextStyle(fontSize: 12.5)),
              SizedBox(height: 10),
              Text(RubricDefinitions.retakeWithoutDeductionLegend, style: TextStyle(fontSize: 12.5)),
              SizedBox(height: 10),
              Text(RubricDefinitions.retakeWithPenaltyLegend, style: TextStyle(fontSize: 12.5)),
              SizedBox(height: 10),
              Text(RubricDefinitions.ineligibleRetakeLegend, style: TextStyle(fontSize: 12.5)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveStepBody(bool isWide) {
    switch (_activeStep) {
      case 0:
        return _buildStartAndDiagnosisSection();
      case 1:
        return _buildAccessSection(isWide);
      case 2:
        return _buildCleaningShapingSection(isWide);
      case 3:
        return _buildMultiCanalSection(
          isWide: isWide,
          title: 'Master Cone Selection',
          auditKey: 'masterCone',
          sectionScore: _exam.masterConeScore,
          maxTotal: 2.0,
          criteria: RubricDefinitions.masterConeCriteria,
          sectionData: _exam.masterCone,
          applySection: (cur, next) => cur.copyWith(masterCone: next),
        );
      case 4:
        return _buildMultiCanalSection(
          isWide: isWide,
          title: 'Obturation',
          auditKey: 'obturation',
          sectionScore: _exam.obturationScore,
          maxTotal: 2.0,
          criteria: RubricDefinitions.obturationCriteria,
          sectionData: _exam.obturation,
          applySection: (cur, next) => cur.copyWith(obturation: next),
          applyToAllKey: 'pulp_chamber_cleaning',
        );
      case 5:
        return _buildInfectionControlSection(isWide);
      default:
        return _buildFinishAndRadiographSection();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth >= 900;
    final canApprove = _currentStaff?.canApproveExams == true;

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirmLeaveIfDirty();
        if (leave && mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _exam.studentName,
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
              ),
              Text(
                'ID ${_exam.studentId} • Sem ${_exam.semester}'
                '${_exam.courseCode.isNotEmpty ? ' • ${_exam.courseCode}' : ''}'
                '${_exam.clinic.isNotEmpty ? ' • ${_exam.clinic}' : ''}'
                '${_exam.unit.isNotEmpty ? ' U${_exam.unit}' : ''}',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
          actions: [
            if (!_isLockedForCurrentUser)
              IconButton(
                tooltip: 'Edit exam details',
                icon: const Icon(Icons.edit_note),
                onPressed: _editMetadataDialog,
              ),
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.gold,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${_exam.finalTotal.toStringAsFixed(2)} / 20',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: AppTheme.navy,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_isLockedForCurrentUser)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                color: const Color(0xFFFFFBEB),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 18, color: AppTheme.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Approved & Locked — Only $_approverDisplay (the approving examiner) can edit these marks.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: isTablet
                  ? Row(
                      children: [
                        Container(
                          width: 245,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            border: Border(right: BorderSide(color: AppTheme.border)),
                          ),
                          child: ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: _stepTitles.length,
                            itemBuilder: (_, idx) {
                              final selected = idx == _activeStep;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: ListTile(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  selected: selected,
                                  selectedTileColor: AppTheme.navy.withOpacity(0.1),
                                  title: Text(
                                    _stepTitles[idx],
                                    style: TextStyle(
                                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                      color: selected ? AppTheme.navy : const Color(0xFF334155),
                                    ),
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: selected ? AppTheme.navy : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      _stepScoreBadge(idx),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: selected ? Colors.white : AppTheme.navy,
                                      ),
                                    ),
                                  ),
                                  onTap: () => setState(() => _activeStep = idx),
                                ),
                              );
                            },
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: _buildActiveStepBody(true),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: List.generate(_stepTitles.length, (idx) {
                                final selected = idx == _activeStep;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    selected: selected,
                                    selectedColor: AppTheme.navy,
                                    label: Text(
                                      '${_stepTitles[idx]} (${_stepScoreBadge(idx)})',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected ? Colors.white : AppTheme.navy,
                                      ),
                                    ),
                                    onSelected: (_) => setState(() => _activeStep = idx),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                            child: _buildActiveStepBody(false),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: _isLockedForCurrentUser
                ? Row(
                    children: [
                      if (_activeStep > 0)
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _activeStep--),
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: const Text('Previous'),
                        ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.lock_outline, size: 16, color: Color(0xFF64748B)),
                            SizedBox(width: 6),
                            Text(
                              'Read-Only',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_activeStep < _stepTitles.length - 1)
                        FilledButton.icon(
                          onPressed: () => setState(() => _activeStep++),
                          icon: const Icon(Icons.arrow_forward, size: 18),
                          label: Text('Next: ${_stepTitles[_activeStep + 1]}'),
                        ),
                    ],
                  )
                : Row(
                    children: [
                      if (_activeStep > 0)
                        IconButton.outlined(
                          tooltip: 'Previous step',
                          onPressed: () => setState(() => _activeStep--),
                          icon: const Icon(Icons.arrow_back),
                        ),
                      if (_activeStep > 0) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isSaving ? null : _saveDraft,
                          icon: const Icon(Icons.save_outlined, size: 19),
                          label: const Text('Save Draft'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_activeStep < _stepTitles.length - 1)
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => setState(() => _activeStep++),
                            icon: const Icon(Icons.arrow_forward, size: 19),
                            label: Text('Next: ${_stepTitles[_activeStep + 1]}'),
                          ),
                        )
                      else if (canApprove)
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                            onPressed: _isSaving ? null : _approveAsExaminer,
                            icon: const Icon(Icons.verified, size: 19),
                            label: Text(_exam.isApproved ? 'Re-Approve' : 'Approve Exam'),
                          ),
                        )
                      else
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: AppTheme.teal),
                            onPressed: _isSaving ? null : _finishAndSendForApproval,
                            icon: const Icon(Icons.send_rounded, size: 19),
                            label: Text(
                              _exam.isPendingApproval ? 'Resend Approval' : 'Finish & Submit',
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _MetaInfoLine extends StatelessWidget {
  final String label;
  final String value;

  const _MetaInfoLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 155,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String scoreText;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.scoreText,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.navy.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            scoreText,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppTheme.navy,
            ),
          ),
        ),
      ],
    );
  }
}

class _DeductionsCard extends StatelessWidget {
  final String title;
  final List<DeductionDef> deductions;
  final Set<String> selectedKeys;
  final void Function(String key, bool checked) onToggle;
  final bool enabled;

  const _DeductionsCard({
    required this.title,
    required this.deductions,
    required this.selectedKeys,
    required this.onToggle,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFFBFB),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selectedKeys.isNotEmpty
              ? AppTheme.danger.withOpacity(0.45)
              : const Color(0xFFFECACA),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: AppTheme.danger, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.danger,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...deductions.map((d) {
              final active = selectedKeys.contains(d.key);
              return CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: AppTheme.danger,
                value: active,
                onChanged: enabled ? (v) => onToggle(d.key, v == true) : null,
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        d.label,
                        style: TextStyle(
                          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                          color: active ? AppTheme.danger : const Color(0xFF1E293B),
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: active ? AppTheme.danger : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '-${d.penalty.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: active ? Colors.white : AppTheme.danger,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  d.description,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final double score;
  final int max;

  const _SummaryRow(this.label, this.score, this.max);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          Text(
            '${score.toStringAsFixed(2)} / $max',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
