import 'package:flutter/material.dart';

import '../../models/exam_analytics.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'exam_grading_screen.dart';

/// Examiner & Admin-only analytics dashboard showing overall, per-semester,
/// and per-course participation (took exam vs. did not take).
class AnalyticsDashboardScreen extends StatefulWidget {
  final AppController controller;

  const AnalyticsDashboardScreen({super.key, required this.controller});

  @override
  State<AnalyticsDashboardScreen> createState() =>
      _AnalyticsDashboardScreenState();
}

class _AnalyticsDashboardScreenState extends State<AnalyticsDashboardScreen> {
  int? _semesterFilter; // null = All, or 8, 9, 10

  void _openScopeStudents(ExamScopeStats scope, {bool startOnNotTaken = true}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ScopeStudentsSheet(
        scope: scope,
        controller: widget.controller,
        initialShowNotTaken: startOnNotTaken && scope.didNotTakeCount > 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final staff = ctrl.currentStaff;
    final analytics = ExamDashboardAnalytics.compute(
      students: ctrl.students,
      exams: ctrl.exams,
      configuredCoursesBySemester: ctrl.settings.courseCodesBySemester,
    );

    final visibleSemesters = _semesterFilter == null
        ? analytics.semesters
        : analytics.semesters
            .where((s) => s.semester == _semesterFilter)
            .toList();

    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Exam Progress Dashboard',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              '${staff?.roleDisplayName ?? 'Examiner'} • ${staff?.name ?? ''}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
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
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Badge(
                    isLabelVisible: ctrl.pendingSyncCount > 0,
                    label: Text('${ctrl.pendingSyncCount}'),
                    child: const Icon(Icons.sync),
                  ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ctrl.syncNow(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
              children: [
                if (ctrl.students.isEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: AppTheme.warning,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No student roster is loaded yet. Import your CSV/Excel roster in the Roster tab (or tap Sync) to track students who have not taken the exam.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF92400E),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // 1. Overall Summary Card
                _OverallHeroCard(
                  stats: analytics.overall,
                  onTapTaken: () => _openScopeStudents(
                    analytics.overall,
                    startOnNotTaken: false,
                  ),
                  onTapNotTaken: () => _openScopeStudents(
                    analytics.overall,
                    startOnNotTaken: true,
                  ),
                ),

                const SizedBox(height: 16),

                // 2. Semester Filter Row
                Row(
                  children: [
                    const Text(
                      'Semester & Course Breakdown',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.navy,
                      ),
                    ),
                    const Spacer(),
                    if (analytics.overall.totalStudents > 0)
                      Text(
                        'Tap any card to view students',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [null, 8, 9, 10].map((sem) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(sem == null ? 'All Semesters' : 'Semester $sem'),
                          selected: _semesterFilter == sem,
                          onSelected: (_) =>
                              setState(() => _semesterFilter = sem),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Semester Cards (each containing its Course rows)
                if (isWide && visibleSemesters.length > 1)
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: visibleSemesters.map((semData) {
                      return SizedBox(
                        width: 515,
                        child: _SemesterBreakdownCard(
                          data: semData,
                          onTapScope: (scope, {bool startOnNotTaken = true}) =>
                              _openScopeStudents(
                            scope,
                            startOnNotTaken: startOnNotTaken,
                          ),
                        ),
                      );
                    }).toList(),
                  )
                else
                  ...visibleSemesters.map(
                    (semData) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _SemesterBreakdownCard(
                        data: semData,
                        onTapScope: (scope, {bool startOnNotTaken = true}) =>
                            _openScopeStudents(
                          scope,
                          startOnNotTaken: startOnNotTaken,
                        ),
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

class _OverallHeroCard extends StatelessWidget {
  final ExamScopeStats stats;
  final VoidCallback onTapTaken;
  final VoidCallback onTapNotTaken;

  const _OverallHeroCard({
    required this.stats,
    required this.onTapTaken,
    required this.onTapNotTaken,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (stats.completionRate * 100).toStringAsFixed(1);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.navy, AppTheme.navyLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.analytics_outlined, color: AppTheme.gold, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Overall Department Progress',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.gold,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$pct% Taken',
                  style: const TextStyle(
                    color: AppTheme.navy,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _HeroMetricTile(
                  label: 'Total Students',
                  value: '${stats.totalStudents}',
                  accentColor: Colors.white,
                  onTap: onTapTaken,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HeroMetricTile(
                  label: 'Took Exam',
                  value: '${stats.tookExamCount}',
                  accentColor: const Color(0xFF4ADE80),
                  onTap: onTapTaken,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HeroMetricTile(
                  label: 'Did Not Take',
                  value: '${stats.didNotTakeCount}',
                  accentColor: const Color(0xFFFBBF24),
                  onTap: onTapNotTaken,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SegmentedProgressBar(
            total: stats.totalStudents,
            approved: stats.approvedCount,
            pending: stats.pendingApprovalCount,
            inProgress: stats.inProgressCount,
            trackColor: Colors.white.withOpacity(0.18),
            height: 10,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendDot(
                color: const Color(0xFF4ADE80),
                text: 'Approved: ${stats.approvedCount}',
                lightText: true,
              ),
              _LegendDot(
                color: const Color(0xFFFBBF24),
                text: 'Pending Approval: ${stats.pendingApprovalCount}',
                lightText: true,
              ),
              _LegendDot(
                color: const Color(0xFF60A5FA),
                text: 'In Progress: ${stats.inProgressCount}',
                lightText: true,
              ),
              if (stats.averageScore != null)
                _LegendDot(
                  color: AppTheme.gold,
                  text: 'Avg: ${stats.averageScore!.toStringAsFixed(2)} / 20',
                  lightText: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accentColor;
  final VoidCallback onTap;

  const _HeroMetricTile({
    required this.label,
    required this.value,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withOpacity(0.10),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SemesterBreakdownCard extends StatelessWidget {
  final SemesterAnalytics data;
  final void Function(ExamScopeStats scope, {bool startOnNotTaken}) onTapScope;

  const _SemesterBreakdownCard({
    required this.data,
    required this.onTapScope,
  });

  @override
  Widget build(BuildContext context) {
    final s = data.summary;
    final pct = (s.completionRate * 100).toStringAsFixed(0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: s.totalStudents > 0
                  ? () => onTapScope(s, startOnNotTaken: s.didNotTakeCount > 0)
                  : null,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.navy,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Semester ${data.semester}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${s.totalStudents} student${s.totalStudents == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                        Text(
                          '$pct%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: AppTheme.navy,
                          ),
                        ),
                        if (s.totalStudents > 0)
                          const Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: Color(0xFF94A3B8),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _CompactCountPill(
                            label: 'Took Exam',
                            count: s.tookExamCount,
                            color: AppTheme.success,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CompactCountPill(
                            label: 'Did Not Take',
                            count: s.didNotTakeCount,
                            color: s.didNotTakeCount > 0
                                ? AppTheme.danger
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _SegmentedProgressBar(
                      total: s.totalStudents,
                      approved: s.approvedCount,
                      pending: s.pendingApprovalCount,
                      inProgress: s.inProgressCount,
                      trackColor: const Color(0xFFE2E8F0),
                      height: 8,
                    ),
                    if (s.tookExamCount > 0) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          _LegendDot(
                            color: AppTheme.success,
                            text: 'Approved ${s.approvedCount}',
                          ),
                          _LegendDot(
                            color: AppTheme.warning,
                            text: 'Pending ${s.pendingApprovalCount}',
                          ),
                          _LegendDot(
                            color: const Color(0xFF2563EB),
                            text: 'In Progress ${s.inProgressCount}',
                          ),
                          if (s.averageScore != null)
                            _LegendDot(
                              color: AppTheme.navy,
                              text: 'Avg ${s.averageScore!.toStringAsFixed(2)}/20',
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 22),
            if (data.courses.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'No students or exams recorded in this semester yet.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              )
            else ...[
              const Text(
                'By Course Code',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 8),
              ...data.courses.map(
                (course) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _CourseRowTile(
                    course: course,
                    onTap: () => onTapScope(
                      course,
                      startOnNotTaken: course.didNotTakeCount > 0,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CourseRowTile extends StatelessWidget {
  final ExamScopeStats course;
  final VoidCallback onTap;

  const _CourseRowTile({required this.course, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pct = (course.completionRate * 100).toStringAsFixed(0);
    return Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      course.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: AppTheme.navy,
                      ),
                    ),
                  ),
                  _TinyTag(
                    text: 'Took: ${course.tookExamCount}',
                    color: AppTheme.success,
                  ),
                  const SizedBox(width: 6),
                  _TinyTag(
                    text: 'Not Taken: ${course.didNotTakeCount}',
                    color: course.didNotTakeCount > 0
                        ? AppTheme.danger
                        : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: AppTheme.navy,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _SegmentedProgressBar(
                total: course.totalStudents,
                approved: course.approvedCount,
                pending: course.pendingApprovalCount,
                inProgress: course.inProgressCount,
                trackColor: const Color(0xFFE2E8F0),
                height: 6,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactCountPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _CompactCountPill({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  final String text;
  final Color color;

  const _TinyTag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.11),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String text;
  final bool lightText;

  const _LegendDot({
    required this.color,
    required this.text,
    this.lightText = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: lightText ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
      ],
    );
  }
}

class _SegmentedProgressBar extends StatelessWidget {
  final int total;
  final int approved;
  final int pending;
  final int inProgress;
  final Color trackColor;
  final double height;

  const _SegmentedProgressBar({
    required this.total,
    required this.approved,
    required this.pending,
    required this.inProgress,
    required this.trackColor,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final safeTotal = total <= 0 ? 1 : total;
    final remaining = (total - approved - pending - inProgress).clamp(0, safeTotal);

    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: total <= 0
            ? Container(color: trackColor)
            : Row(
                children: [
                  if (approved > 0)
                    Expanded(
                      flex: approved,
                      child: Container(color: AppTheme.success),
                    ),
                  if (pending > 0)
                    Expanded(
                      flex: pending,
                      child: Container(color: AppTheme.warning),
                    ),
                  if (inProgress > 0)
                    Expanded(
                      flex: inProgress,
                      child: Container(color: const Color(0xFF3B82F6)),
                    ),
                  if (remaining > 0)
                    Expanded(
                      flex: remaining,
                      child: Container(color: trackColor),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Interactive drill-down sheet listing students who Did Not Take vs Took Exam.
class _ScopeStudentsSheet extends StatefulWidget {
  final ExamScopeStats scope;
  final AppController controller;
  final bool initialShowNotTaken;

  const _ScopeStudentsSheet({
    required this.scope,
    required this.controller,
    required this.initialShowNotTaken,
  });

  @override
  State<_ScopeStudentsSheet> createState() => _ScopeStudentsSheetState();
}

class _ScopeStudentsSheetState extends State<_ScopeStudentsSheet> {
  late bool _showNotTaken;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _showNotTaken = widget.initialShowNotTaken;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scope;
    final query = _searchCtrl.text.trim().toLowerCase();
    final sourceList = _showNotTaken ? s.notTakenEntries : s.takenEntries;
    final filtered = sourceList.where((e) {
      if (query.isEmpty) return true;
      return e.student.studentName.toLowerCase().contains(query) ||
          e.student.studentId.toLowerCase().contains(query) ||
          e.student.courseCode.toLowerCase().contains(query) ||
          e.student.clinic.toLowerCase().contains(query);
    }).toList();

    final subtitle = s.semester != null && s.courseCode != null
        ? 'Semester ${s.semester} • ${s.tookExamCount}/${s.totalStudents} took exam'
        : '${s.tookExamCount}/${s.totalStudents} took exam (${s.didNotTakeCount} remaining)';

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.navy,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.person_off_outlined, size: 18),
                      label: Text('Did Not Take (${s.didNotTakeCount})'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text('Took Exam (${s.tookExamCount})'),
                    ),
                  ],
                  selected: {_showNotTaken},
                  onSelectionChanged: (v) =>
                      setState(() => _showNotTaken = v.first),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search student by Name, ID, Course, or Clinic...',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          _showNotTaken
                              ? 'All students in this group have taken the exam!'
                              : 'No students in this group have taken the exam yet.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, idx) {
                          final item = filtered[idx];
                          final st = item.student;
                          final exam = item.exam;

                          Color badgeColor = AppTheme.danger;
                          String badgeText = 'Not Taken';
                          if (exam != null) {
                            if (exam.isApproved) {
                              badgeColor = AppTheme.success;
                              badgeText =
                                  '${exam.finalTotal.toStringAsFixed(2)}/20 • Approved';
                            } else if (exam.isPendingApproval) {
                              badgeColor = AppTheme.warning;
                              badgeText =
                                  '${exam.finalTotal.toStringAsFixed(2)}/20 • Pending';
                            } else {
                              badgeColor = const Color(0xFF2563EB);
                              badgeText =
                                  '${exam.finalTotal.toStringAsFixed(2)}/20 • In Progress';
                            }
                          }

                          return Card(
                            child: ListTile(
                              onTap: exam == null
                                  ? null
                                  : () {
                                      Navigator.pop(context);
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ExamGradingScreen(
                                            controller: widget.controller,
                                            initialExam: exam,
                                          ),
                                        ),
                                      );
                                    },
                              leading: CircleAvatar(
                                backgroundColor: badgeColor.withOpacity(0.12),
                                foregroundColor: badgeColor,
                                child: Text(
                                  'S${st.semester}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              title: Text(
                                st.studentName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                              subtitle: Text(
                                'ID: ${st.studentId}'
                                '${st.courseCode.isNotEmpty ? ' • ${st.courseCode}' : ''}'
                                '${st.clinic.isNotEmpty ? ' • ${st.clinic}' : ''}'
                                '${st.unit.isNotEmpty ? ' U${st.unit}' : ''}'
                                '${!item.isFromRoster ? ' • (Manual entry)' : ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: _TinyTag(
                                text: badgeText,
                                color: badgeColor,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
