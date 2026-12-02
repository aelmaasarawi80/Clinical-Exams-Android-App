import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/rubric_exam.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/canal_selector_bar.dart';
import '../widgets/quarter_mark_slider.dart';
import '../widgets/radiograph_card.dart';

class ExamGradingScreen extends StatefulWidget {
  final AppController controller;
  final RubricExam initialExam;

  const ExamGradingScreen({
    super.key,
    required this.controller,
    required this.initialExam,
  });

  @override
  State<ExamGradingScreen> createState() => _ExamGradingScreenState();
}

class _ExamGradingScreenState extends State<ExamGradingScreen> {
  late RubricExam _exam;
  late TextEditingController _notesCtrl;
  int _activeStep = 0; // 0..5
  int _selectedCanal = 0;
  bool _csDeductionApplyToStep = false;
  bool _hasUnsavedChanges = false;
  bool _isSaving = false;

  static const _stepTitles = [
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
    if (_exam.cleaningShaping.stepDeductions.isNotEmpty) {
      _csDeductionApplyToStep = true;
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  String get _staffName => widget.controller.currentStaff?.name ?? 'Examiner';
  String get _staffEmail => widget.controller.currentStaff?.email ?? '';

  void _mutateExam(RubricExam Function(RubricExam current) updater, {String? auditSection}) {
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

  Future<void> _save({required bool markCompleted}) async {
    setState(() => _isSaving = true);
    final updated = _exam.copyWith(
      notes: _notesCtrl.text.trim(),
      status: markCompleted ? 'completed' : 'in_progress',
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
          markCompleted
              ? 'Exam completed (${updated.finalTotal.toStringAsFixed(2)} / 20) and queued for sync.'
              : 'Progress saved (${updated.finalTotal.toStringAsFixed(2)} / 20). Any staff member can continue.',
        ),
        backgroundColor: markCompleted ? AppTheme.success : AppTheme.navy,
      ),
    );
    if (markCompleted) {
      Navigator.of(context).pop();
    }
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
      await _save(markCompleted: _exam.isCompleted);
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
        return '${_exam.accessScore.toStringAsFixed(2)}/7';
      case 1:
        return '${_exam.cleaningShapingScore.toStringAsFixed(2)}/5';
      case 2:
        return '${_exam.masterConeScore.toStringAsFixed(2)}/2';
      case 3:
        return '${_exam.obturationScore.toStringAsFixed(2)}/2';
      case 4:
        return '${_exam.infectionControlScore.toStringAsFixed(2)}/4';
      default:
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
              'Graded by ${entry.examinerName}${timeLabel.isNotEmpty ? ' • $timeLabel' : ''}',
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
      children: items
          .map(
            (w) => SizedBox(
              width: 340,
              child: w,
            ),
          )
          .toList(),
    );
  }

  Widget _buildAccessSection(bool isWide) {
    final access = _exam.access;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Access Cavity Preparation',
          subtitle: 'Earned ${access.earnedSum.toStringAsFixed(2)} - Deductions ${access.deductionSum.toStringAsFixed(2)}',
          scoreText: '${_exam.accessScore.toStringAsFixed(2)} / 7',
        ),
        const SizedBox(height: 8),
        _buildAuditBanner('access'),
        _buildCriteriaGrid(
          RubricDefinitions.accessCriteria.map((c) {
            return QuarterMarkSlider(
              label: c.label,
              value: access.scores[c.key] ?? c.maxMark,
              maxMark: c.maxMark,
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
                  onSelectCanal: (i) => setState(() => _selectedCanal = i),
                  onAddCanal: _addCanal,
                  onRemoveLastCanal: _exam.canalCount > 1 ? _removeLastCanal : null,
                  onRenameCanal: _renameCanal,
                ),
                if (_exam.canalCount > 1) ...[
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
          onToggle: (key, checked) {
            _mutateExam(
              (cur) {
                if (_csDeductionApplyToStep && cur.canalCount > 1) {
                  final set = Set<String>.from(cur.cleaningShaping.stepDeductions);
                  checked ? set.add(key) : set.remove(key);
                  return cur.copyWith(
                    cleaningShaping: cur.cleaningShaping.copyWith(stepDeductions: set),
                  );
                } else {
                  final list = List<CanalCleaningShapingData>.from(cur.cleaningShaping.canals);
                  final set = Set<String>.from(list[activeCanalIdx].deductions);
                  checked ? set.add(key) : set.remove(key);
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
                  onSelectCanal: (i) => setState(() => _selectedCanal = i),
                  onAddCanal: _addCanal,
                  onRemoveLastCanal: _exam.canalCount > 1 ? _removeLastCanal : null,
                  onRenameCanal: _renameCanal,
                ),
                if (_exam.canalCount > 1) ...[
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
              trailingAction: (applyToAllKey == c.key && _exam.canalCount > 1)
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
          title: 'Case Radiographs & Final Summary',
          subtitle: 'Attach case radiograph composite, add notes, and finalize exam',
          scoreText: '${_exam.finalTotal.toStringAsFixed(2)} / 20',
        ),
        const SizedBox(height: 12),
        RadiographCard(
          examId: _exam.examId,
          localPath: _exam.radiographLocalPath,
          driveUrl: _exam.radiographDriveUrl,
          needsUpload: _exam.radiographNeedsUpload,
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
                  'Examiner Notes',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Clinical remarks, procedural notes, retake eligibility remarks...',
                  ),
                  onChanged: (_) {
                    if (!_hasUnsavedChanges) {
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
                _SummaryRow('Cleaning & Shaping (${_exam.canalCount} canal${_exam.canalCount > 1 ? 's' : ''})', _exam.cleaningShapingScore, 5),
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
                if (_exam.examinersSummary.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Examiners: ${_exam.examinersSummary}',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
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
        return _buildAccessSection(isWide);
      case 1:
        return _buildCleaningShapingSection(isWide);
      case 2:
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
      case 3:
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
      case 4:
        return _buildInfectionControlSection(isWide);
      default:
        return _buildFinishAndRadiographSection();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth >= 900;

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
        body: isTablet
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
                  // Mobile horizontal step ribbon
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
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: Row(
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
                    onPressed: _isSaving ? null : () => _save(markCompleted: false),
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
                else
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppTheme.teal),
                      onPressed: _isSaving ? null : () => _save(markCompleted: true),
                      icon: const Icon(Icons.check_circle_outline, size: 19),
                      label: Text(_exam.isCompleted ? 'Update Exam' : 'Complete Exam'),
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

  const _DeductionsCard({
    required this.title,
    required this.deductions,
    required this.selectedKeys,
    required this.onToggle,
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
                onChanged: (v) => onToggle(d.key, v == true),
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
