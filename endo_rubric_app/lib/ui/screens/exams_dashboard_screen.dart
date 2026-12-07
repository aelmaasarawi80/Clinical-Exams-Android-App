import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/roster_export_service.dart';
import '../../models/rubric_exam.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'exam_grading_screen.dart';
import 'new_exam_sheet.dart';

class ExamsDashboardScreen extends StatefulWidget {
  final AppController controller;

  const ExamsDashboardScreen({super.key, required this.controller});

  @override
  State<ExamsDashboardScreen> createState() => _ExamsDashboardScreenState();
}

class _ExamsDashboardScreenState extends State<ExamsDashboardScreen> {
  int? _semesterFilter; // null = All, or 8, 9, 10
  String _statusFilter = 'all'; // 'all' | 'in_progress' | 'pending_approval' | 'approved'
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<RubricExam> get _filteredExams {
    final q = _searchCtrl.text.trim().toLowerCase();
    return widget.controller.exams.where((e) {
      if (_semesterFilter != null && e.semester != _semesterFilter) return false;
      if (_statusFilter == 'in_progress' && (e.isPendingApproval || e.isApproved)) {
        return false;
      }
      if (_statusFilter == 'pending_approval' && !e.isPendingApproval) return false;
      if (_statusFilter == 'approved' && !e.isApproved) return false;
      if (q.isNotEmpty) {
        final match = e.studentName.toLowerCase().contains(q) ||
            e.studentId.toLowerCase().contains(q) ||
            e.courseCode.toLowerCase().contains(q) ||
            e.clinic.toLowerCase().contains(q) ||
            e.assignedExaminerName.toLowerCase().contains(q) ||
            e.assistantStaffName.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _openNewExam() async {
    final created = await showModalBottomSheet<RubricExam>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => NewExamSheet(
        controller: widget.controller,
        initialSemester: _semesterFilter ?? 8,
      ),
    );
    if (created != null && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ExamGradingScreen(
            controller: widget.controller,
            initialExam: created,
            initialStep: created.isExamStarted ? 1 : 0,
          ),
        ),
      );
    }
  }

  Future<void> _exportFiltered({required bool asExcel}) async {
    final list = _filteredExams;
    if (list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No exams to export for the current filter.')),
      );
      return;
    }
    final label = _semesterFilter != null ? 'Sem$_semesterFilter' : 'AllSemesters';
    try {
      if (asExcel) {
        await RosterExportService.exportAndShareExcel(exams: list, label: label);
      } else {
        await RosterExportService.exportAndShareCsv(exams: list, label: label);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final staff = ctrl.currentStaff;
    final filtered = _filteredExams;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MSA Endodontics Exams', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text('Clinical Grading Rubric', style: TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Export Grades',
            icon: const Icon(Icons.file_download_outlined),
            onSelected: (v) => _exportFiltered(asExcel: v == 'xlsx'),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'xlsx', child: Text('Export Excel (.xlsx)')),
              PopupMenuItem(value: 'csv', child: Text('Export CSV (.csv)')),
            ],
          ),
          IconButton(
            tooltip: 'Sync with Google Sheets',
            onPressed: ctrl.isSyncing
                ? null
                : () async {
                    final ok = await ctrl.syncNow();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? (ctrl.lastSyncSummary ?? 'Synced successfully')
                              : (ctrl.lastSyncError ?? 'Sync failed'),
                        ),
                      ),
                    );
                  },
            icon: ctrl.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : Badge(
                    isLabelVisible: ctrl.pendingSyncCount > 0,
                    label: Text('${ctrl.pendingSyncCount}'),
                    child: const Icon(Icons.sync),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        onPressed: _openNewExam,
        icon: const Icon(Icons.add),
        label: const Text('New Exam'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ctrl.syncNow(),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  staff?.name ?? 'Staff',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.navy,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: staff?.isAssistant == true
                                      ? AppTheme.teal.withOpacity(0.14)
                                      : AppTheme.gold.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  staff?.roleDisplayName ?? 'Staff',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: staff?.isAssistant == true
                                        ? AppTheme.teal
                                        : AppTheme.navy,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: ctrl.isCloudConfigured
                                ? (ctrl.pendingSyncCount > 0
                                    ? AppTheme.warning.withOpacity(0.14)
                                    : AppTheme.success.withOpacity(0.12))
                                : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            !ctrl.isCloudConfigured
                                ? 'Local Offline Mode'
                                : (ctrl.pendingSyncCount > 0
                                    ? '${ctrl.pendingSyncCount} pending sync'
                                    : 'Google Sheets synced'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: !ctrl.isCloudConfigured
                                  ? const Color(0xFF475569)
                                  : (ctrl.pendingSyncCount > 0
                                      ? AppTheme.warning
                                      : AppTheme.success),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Search student, ID, examiner, assistant, or course...',
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final sem in [null, 8, 9, 10])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(sem == null ? 'All Sem' : 'Sem $sem'),
                                selected: _semesterFilter == sem,
                                onSelected: (_) => setState(() => _semesterFilter = sem),
                              ),
                            ),
                          const SizedBox(width: 8),
                          for (final st in const [
                            ('all', 'All'),
                            ('in_progress', 'In Progress'),
                            ('pending_approval', 'Pending Approval'),
                            ('approved', 'Approved'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(st.$2),
                                selected: _statusFilter == st.$1,
                                onSelected: (_) => setState(() => _statusFilter = st.$1),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.assignment_outlined,
                          size: 56,
                          color: AppTheme.navy.withOpacity(0.3),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No Exams Yet',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tap "New Exam" to mark an exam as started, enter who confirmed diagnosis, and begin grading.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (isWide)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 460,
                    mainAxisExtent: 182,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _ExamCard(
                      exam: filtered[i],
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ExamGradingScreen(
                            controller: ctrl,
                            initialExam: filtered[i],
                            initialStep: filtered[i].isPendingApproval ? 6 : 1,
                          ),
                        ),
                      ),
                      onDelete: () => _confirmDelete(filtered[i]),
                    ),
                    childCount: filtered.length,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _ExamCard(
                    exam: filtered[i],
                    onOpen: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ExamGradingScreen(
                          controller: ctrl,
                          initialExam: filtered[i],
                          initialStep: filtered[i].isPendingApproval ? 6 : 1,
                        ),
                      ),
                    ),
                    onDelete: () => _confirmDelete(filtered[i]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(RubricExam exam) async {
    if (!exam.canBeEditedBy(widget.controller.currentStaff)) {
      final approver = exam.approvedBy.isNotEmpty
          ? exam.approvedBy
          : 'the approving examiner';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            'Locked: approved by $approver. Only $approver can edit or delete this exam.',
          ),
        ),
      );
      return;
    }

    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Exam?'),
        content: Text(
          'Permanently remove ${exam.studentName} (${exam.studentId}) from this device and Google Sheets?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await widget.controller.deleteExam(exam.examId);
    }
  }
}

class _ExamCard extends StatelessWidget {
  final RubricExam exam;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _ExamCard({
    required this.exam,
    required this.onOpen,
    required this.onDelete,
  });

  String _shortTime(String iso) {
    if (iso.isEmpty) return '';
    try {
      return DateFormat('hh:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = exam.isApproved
        ? AppTheme.success
        : (exam.isPendingApproval ? AppTheme.warning : AppTheme.navy);

    return Card(
      child: InkWell(
        onTap: onOpen,
        onLongPress: onDelete,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exam.studentName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                            color: AppTheme.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${exam.studentId} • Sem ${exam.semester}'
                          '${exam.courseCode.isNotEmpty ? ' • ${exam.courseCode}' : ''}',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.navy,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '${exam.finalTotal.toStringAsFixed(2)} / 20',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _MiniBadge(label: exam.statusLabel, color: statusColor),
                  if (exam.isExamStarted)
                    _MiniBadge(
                      label: 'Started ${_shortTime(exam.examStartedAt)}',
                      color: AppTheme.teal,
                    ),
                  _MiniBadge(
                    label: '${exam.canalCount} Canal${exam.canalCount > 1 ? 's' : ''}',
                    color: AppTheme.navy,
                  ),
                  if (exam.hasRadiograph)
                    const _MiniBadge(label: 'X-Ray ✓', color: AppTheme.teal),
                  if (exam.syncStatus != 'synced' || exam.radiographNeedsUpload)
                    const _MiniBadge(label: 'Pending Sync', color: AppTheme.warning),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Examiner: ${exam.assignedExaminerName.isEmpty ? 'Unassigned' : exam.assignedExaminerName}'
                '${exam.assistantStaffName.isNotEmpty ? ' • Asst: ${exam.assistantStaffName}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Access ${exam.accessScore.toStringAsFixed(2)} • C&S ${exam.cleaningShapingScore.toStringAsFixed(2)} • Cone ${exam.masterConeScore.toStringAsFixed(2)} • Obt ${exam.obturationScore.toStringAsFixed(2)} • Inf ${exam.infectionControlScore.toStringAsFixed(2)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
