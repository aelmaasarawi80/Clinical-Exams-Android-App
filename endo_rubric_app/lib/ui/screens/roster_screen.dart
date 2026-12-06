import 'package:flutter/material.dart';

import '../../data/roster_export_service.dart';
import '../../models/student.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

class RosterScreen extends StatefulWidget {
  final AppController controller;

  const RosterScreen({super.key, required this.controller});

  @override
  State<RosterScreen> createState() => _RosterScreenState();
}

class _RosterScreenState extends State<RosterScreen> {
  int? _semesterFilter;
  final _searchCtrl = TextEditingController();
  bool _importing = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _importRoster() async {
    int chosenSem = _semesterFilter ?? 8;
    final confirmed = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Import Student Roster (CSV / Excel)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Columns detected automatically:\nStudent ID, Student Name, Semester, Course Code, Clinic, Unit',
                style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 14),
              const Text(
                'Default semester (if file has no Semester column):',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [8, 9, 10].map((s) {
                  return ChoiceChip(
                    label: Text('Sem $s'),
                    selected: chosenSem == s,
                    onSelected: (_) => setDlgState(() => chosenSem = s),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, chosenSem),
              icon: const Icon(Icons.upload_file),
              label: const Text('Choose File'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == null) return;
    setState(() => _importing = true);
    try {
      final result = await RosterExportService.pickAndImportRoster(
        defaultSemester: confirmed,
        defaultCourseCode:
            widget.controller.settings.defaultCourseCodeForSemester(confirmed),
      );
      if (result != null && mounted) {
        if (result.students.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No valid student rows found in the selected file.'),
            ),
          );
        } else {
          await widget.controller.addOrImportStudents(result.students);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppTheme.success,
              content: Text(
                'Imported ${result.students.length} students from ${result.fileName}'
                '${result.skippedRows > 0 ? ' (${result.skippedRows} skipped)' : ''}.',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _addSingleStudentDialog() async {
    final idCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final courseCtrl = TextEditingController(
      text: widget.controller.settings.defaultCourseCodeForSemester(_semesterFilter ?? 8),
    );
    final clinicCtrl = TextEditingController();
    final unitCtrl = TextEditingController();
    int sem = _semesterFilter ?? 8;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Add Student'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Student Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(labelText: 'Student ID *'),
                ),
                const SizedBox(height: 10),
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
                const SizedBox(height: 10),
                TextField(
                  controller: courseCtrl,
                  decoration: const InputDecoration(labelText: 'Course Code'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: clinicCtrl,
                        decoration: const InputDecoration(labelText: 'Clinic'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: unitCtrl,
                        decoration: const InputDecoration(labelText: 'Unit'),
                      ),
                    ),
                  ],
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && idCtrl.text.trim().isNotEmpty && nameCtrl.text.trim().isNotEmpty) {
      await widget.controller.addOrImportStudents([
        StudentRecord(
          studentId: idCtrl.text.trim(),
          studentName: nameCtrl.text.trim(),
          semester: sem,
          courseCode: courseCtrl.text.trim(),
          clinic: clinicCtrl.text.trim(),
          unit: unitCtrl.text.trim(),
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        ),
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final students = widget.controller.students.where((s) {
      if (_semesterFilter != null && s.semester != _semesterFilter) return false;
      if (q.isNotEmpty) {
        return s.studentName.toLowerCase().contains(q) ||
            s.studentId.toLowerCase().contains(q) ||
            s.courseCode.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Student Roster (${widget.controller.students.length})'),
        actions: [
          IconButton(
            tooltip: 'Add Student',
            onPressed: _addSingleStudentDialog,
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
          IconButton(
            tooltip: 'Import CSV / Excel',
            onPressed: _importing ? null : _importRoster,
            icon: _importing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.upload_file),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search student by Name, ID, or Course Code...',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [null, 8, 9, 10].map((sem) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(sem == null ? 'All' : 'Sem $sem'),
                                selected: _semesterFilter == sem,
                                onSelected: (_) => setState(() => _semesterFilter = sem),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _importing ? null : _importRoster,
                      icon: const Icon(Icons.table_chart_outlined, size: 18),
                      label: const Text('Import CSV/XLSX'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: students.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.groups_outlined,
                            size: 56,
                            color: AppTheme.navy.withOpacity(0.3),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No Students Loaded',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Import a CSV or Excel (.xlsx) roster here, or paste students into the Google Sheet "Students" tab and tap Sync.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: students.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final st = students[idx];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppTheme.navy.withOpacity(0.1),
                            foregroundColor: AppTheme.navy,
                            child: Text(
                              'S${st.semester}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                          ),
                          title: Text(
                            st.studentName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            'ID: ${st.studentId}'
                            '${st.courseCode.isNotEmpty ? ' • ${st.courseCode}' : ''}'
                            '${st.clinic.isNotEmpty ? ' • ${st.clinic}' : ''}'
                            '${st.unit.isNotEmpty ? ' U${st.unit}' : ''}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Color(0xFF94A3B8)),
                            onPressed: () async {
                              final yes = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete Student?'),
                                  content: Text(
                                    'Remove ${st.studentName} (${st.studentId}) from the roster and Google Sheets?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppTheme.danger,
                                      ),
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (yes == true) {
                                await widget.controller.deleteStudent(st.compositeKey);
                              }
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
