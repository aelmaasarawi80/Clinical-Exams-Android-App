import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/rubric_exam.dart';
import '../../models/student.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

/// Modal bottom sheet / dialog to start a new exam by picking from the student roster OR typing manually.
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

  late int _semester;
  int _canalCount = 1;
  DateTime _examDate = DateTime.now();
  bool _manualEntry = false;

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

    final exam = await widget.controller.createNewExam(
      studentId: id,
      studentName: name,
      semester: _semester,
      courseCode: _courseCtrl.text.trim(),
      clinic: _clinicCtrl.text.trim(),
      unit: _unitCtrl.text.trim(),
      examDate: DateFormat('yyyy-MM-dd').format(_examDate),
      canalCount: _canalCount,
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
              // Semester selector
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

              // Toggle roster picker vs manual entry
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
                    label: const Text('Start Grading (All Marks Start at Max)'),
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
