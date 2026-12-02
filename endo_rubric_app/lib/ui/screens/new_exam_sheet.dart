import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/rubric_exam.dart';
import '../../models/student.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

/// Modal bottom sheet to start a new exam: pick student, enter Diagnosis Confirmed By,
/// and mark the exam as started with an automatic timestamp.
class NewExamSheet extends StatefulWidget {
  final AppController controller;
  final int initialSemester;

  const NewExamSheet({
    super.key,
    required this.controller,
    this.initialSemester = 8,
  });

  @override
  State<NewExamSheet> createState() => _NewExamSheetState();
}

class _NewExamSheetState extends State<NewExamSheet> {
  final _searchCtrl = TextEditingController();
  final _studentNameCtrl = TextEditingController();
  final _studentIdCtrl = TextEditingController();
  final _courseCtrl = TextEditingController();
  final _clinicCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _diagnosisByCtrl = TextEditingController();

  late int _semester;
  int _canalCount = 1;
  DateTime _examDate = DateTime.now();
  bool _manualEntry = false;
  bool _markStartedNow = true;

  @override
  void initState() {
    super.initState();
    _semester = widget.initialSemester;
    _courseCtrl.text = widget.controller.settings.defaultCourseCodeForSemester(_semester);
    if (widget.controller.students.isEmpty) {
      _manualEntry = true;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _studentNameCtrl.dispose();
    _studentIdCtrl.dispose();
    _courseCtrl.dispose();
    _clinicCtrl.dispose();
    _unitCtrl.dispose();
    _diagnosisByCtrl.dispose();
    super.dispose();
  }

  void _selectStudent(StudentRecord student) {
    setState(() {
      _studentIdCtrl.text = student.studentId;
      _studentNameCtrl.text = student.studentName;
      _semester = student.semester;
      _courseCtrl.text = student.courseCode.isNotEmpty
          ? student.courseCode
          : widget.controller.settings.defaultCourseCodeForSemester(student.semester);
      if (student.clinic.isNotEmpty) _clinicCtrl.text = student.clinic;
      if (student.unit.isNotEmpty) _unitCtrl.text = student.unit;
      _manualEntry = true;
    });
  }

  Future<void> _startExam() async {
    final name = _studentNameCtrl.text.trim();
    final id = _studentIdCtrl.text.trim();
    if (name.isEmpty || id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter both Student Name and Student ID.')),
      );
      return;
    }

    if (_markStartedNow && _diagnosisByCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter or select the staff member who confirmed the diagnosis.'),
        ),
      );
      return;
    }

    final exam = await widget.controller.createNewExam(
      studentId: id,
      studentName: name,
      semester: _semester,
      courseCode: _courseCtrl.text.trim(),
      clinic: _clinicCtrl.text.trim(),
      unit: _unitCtrl.text.trim(),
      examDate: DateFormat('yyyy-MM-dd').format(_examDate),
      canalCount: _canalCount,
      examStartedAt: _markStartedNow ? DateTime.now().toUtc().toIso8601String() : '',
      diagnosisConfirmedBy: _diagnosisByCtrl.text.trim(),
    );

    if (mounted) {
      Navigator.of(context).pop(exam);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.controller.settings;
    final coursePresets = settings.courseCodesBySemester[_semester] ?? const [];
    final clinicPresets = settings.clinicPresets;
    final staffList = widget.controller.staffDirectory;
    final query = _searchCtrl.text.trim().toLowerCase();

    final matchingStudents = widget.controller.students.where((s) {
      if (query.isEmpty) return s.semester == _semester;
      return s.studentName.toLowerCase().contains(query) ||
          s.studentId.toLowerCase().contains(query);
    }).take(25).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Start Clinical Exam',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Semester', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [8, 9, 10].map((sem) {
                  final selected = _semester == sem;
                  return ChoiceChip(
                    label: Text('Semester $sem'),
                    selected: selected,
                    selectedColor: AppTheme.navy,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppTheme.navy,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _semester = sem;
                        _courseCtrl.text = settings.defaultCourseCodeForSemester(sem);
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),

              if (widget.controller.students.isNotEmpty) ...[
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.people_outline),
                      label: Text('Pick from Roster'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.edit_note),
                      label: Text('Exam Details'),
                    ),
                  ],
                  selected: {_manualEntry},
                  onSelectionChanged: (v) => setState(() => _manualEntry = v.first),
                ),
                const SizedBox(height: 12),
              ],

              if (!_manualEntry) ...[
                TextField(
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search student by Name or ID...',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 240),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTheme.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: matchingStudents.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'No students match this filter. Switch to "Exam Details" to enter manually.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: matchingStudents.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final st = matchingStudents[idx];
                            return ListTile(
                              dense: true,
                              title: Text(
                                st.studentName,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                'ID: ${st.studentId} • Sem ${st.semester}'
                                '${st.courseCode.isNotEmpty ? ' • ${st.courseCode}' : ''}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _selectStudent(st),
                            );
                          },
                        ),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _studentNameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Student Name *',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _studentIdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Student ID *',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Diagnosis Confirmed By + Mark Exam Started
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.play_circle_outline, color: AppTheme.navy, size: 20),
                          SizedBox(width: 6),
                          Text(
                            'Exam Start & Diagnosis Confirmation',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppTheme.navy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (staffList.isNotEmpty) ...[
                        const Text(
                          'Quick select staff who confirmed diagnosis:',
                          style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: staffList.map((s) {
                            final selected =
                                _diagnosisByCtrl.text.trim().toLowerCase() ==
                                    s.name.trim().toLowerCase();
                            return ChoiceChip(
                              label: Text('${s.name} (${s.roleDisplayName})'),
                              selected: selected,
                              onSelected: (_) =>
                                  setState(() => _diagnosisByCtrl.text = s.name),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                      ],
                      TextField(
                        controller: _diagnosisByCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Diagnosis Confirmed By *',
                          hintText: 'Staff member name who confirmed diagnosis',
                          prefixIcon: Icon(Icons.verified_outlined),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _markStartedNow,
                        onChanged: (v) => setState(() => _markStartedNow = v),
                        title: const Text(
                          'Mark Exam as Started Now',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        subtitle: Text(
                          _markStartedNow
                              ? 'Will record timestamp: ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}'
                              : 'You can mark started later in the Start & Diagnosis tab',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                const Text('Course Code', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                if (coursePresets.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: coursePresets.map((code) {
                        final isSelected = _courseCtrl.text.trim() == code;
                        return ChoiceChip(
                          label: Text(code),
                          selected: isSelected,
                          onSelected: (_) => setState(() => _courseCtrl.text = code),
                        );
                      }).toList(),
                    ),
                  ),
                TextField(
                  controller: _courseCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Course Code (or type custom)',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _clinicCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Clinic',
                          hintText: 'e.g. Clinic 2',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _unitCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          hintText: 'e.g. 14',
                        ),
                      ),
                    ),
                  ],
                ),
                if (clinicPresets.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: clinicPresets
                        .map(
                          (c) => ActionChip(
                            label: Text(c, style: const TextStyle(fontSize: 12)),
                            onPressed: () => setState(() => _clinicCtrl.text = c),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Number of Canals',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [1, 2, 3, 4].map((count) {
                              return ChoiceChip(
                                label: Text('$count'),
                                selected: _canalCount == count,
                                onSelected: (_) => setState(() => _canalCount = count),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Exam Date',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _examDate,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2032),
                            );
                            if (picked != null) setState(() => _examDate = picked);
                          },
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text(DateFormat('dd MMM yyyy').format(_examDate)),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _startExam,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      _markStartedNow
                          ? 'Mark Exam Started & Open Rubric'
                          : 'Create Draft & Open Rubric',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
