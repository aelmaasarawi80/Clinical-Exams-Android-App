import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/rubric_exam.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'exam_grading_screen.dart';

/// Dedicated Approvals inbox for Examiners & Coordinators.
class ApprovalsScreen extends StatelessWidget {
  final AppController controller;

  const ApprovalsScreen({super.key, required this.controller});

  String _fmtTs(String iso) {
    if (iso.trim().isEmpty) return '—';
    try {
      return DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  Future<void> _confirmApprove(BuildContext context, RubricExam exam) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve Exam?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${exam.studentName} (${exam.studentId})',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text('Final Total: ${exam.finalTotal.toStringAsFixed(2)} / 20'),
            if (exam.assistantStaffName.isNotEmpty)
              Text('Assistant Staff: ${exam.assistantStaffName}'),
            if (exam.diagnosisConfirmedBy.isNotEmpty)
              Text('Diagnosis Confirmed By: ${exam.diagnosisConfirmedBy}'),
            Text('Submitted: ${_fmtTs(exam.finishedAt)}'),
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
            label: const Text('Approve'),
          ),
        ],
      ),
    );

    if (yes == true) {
      await controller.approveExam(exam);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.success,
            content: Text('Approved ${exam.studentName}\'s exam.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = controller.pendingApprovalsForCurrentStaff;
    final staff = controller.currentStaff;
    final myEmail = staff?.email.trim().toLowerCase() ?? '';
    final myName = staff?.name.trim().toLowerCase() ?? '';

    final approvedByMe = controller.exams.where((e) {
      if (!e.isApproved) return false;
      if (staff?.isAdmin == true) return true;
      return e.approvedBy.trim().toLowerCase() == myName ||
          (myEmail.isNotEmpty && e.assignedExaminerEmail.trim().toLowerCase() == myEmail) ||
          (myName.isNotEmpty && e.assignedExaminerName.trim().toLowerCase() == myName);
    }).take(20).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Examiner Approvals',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              '${staff?.name ?? 'Examiner'} • ${pending.length} pending',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync now',
            onPressed: controller.isSyncing ? null : () => controller.syncNow(),
            icon: controller.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.syncNow(),
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (pending.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        size: 52,
                        color: AppTheme.success.withOpacity(0.5),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'No Exams Waiting for Approval',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Finished exams assigned to you during Access Cavity correction will appear here after syncing.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              Text(
                'Pending Your Approval (${pending.length})',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 10),
              ...pending.map(
                (exam) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ApprovalCard(
                    exam: exam,
                    fmtTs: _fmtTs,
                    onReview: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ExamGradingScreen(
                          controller: controller,
                          initialExam: exam,
                          initialStep: 6, // Open on Summary & Radiograph tab
                        ),
                      ),
                    ),
                    onApprove: () => _confirmApprove(context, exam),
                  ),
                ),
              ),
            ],
            if (approvedByMe.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Approved Exams (${approvedByMe.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 8),
              ...approvedByMe.map(
                (exam) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ExamGradingScreen(
                            controller: controller,
                            initialExam: exam,
                            initialStep: 6,
                          ),
                        ),
                      ),
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFDCFCE7),
                        foregroundColor: AppTheme.success,
                        child: Icon(Icons.verified, size: 20),
                      ),
                      title: Text(
                        '${exam.studentName} (${exam.studentId})',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Date: ${exam.examDate} • Assistant: ${exam.assistantStaffName.isEmpty ? '—' : exam.assistantStaffName}\n'
                        'Approved: ${_fmtTs(exam.approvedAt)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Text(
                        '${exam.finalTotal.toStringAsFixed(2)}/20',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.navy,
                        ),
                      ),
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

class _ApprovalCard extends StatelessWidget {
  final RubricExam exam;
  final String Function(String) fmtTs;
  final VoidCallback onReview;
  final VoidCallback onApprove;

  const _ApprovalCard({
    required this.exam,
    required this.fmtTs,
    required this.onReview,
    required this.onApprove,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppTheme.warning.withOpacity(0.5), width: 1.4),
      ),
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
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: AppTheme.navy,
                        ),
                      ),
                      Text(
                        'ID: ${exam.studentId} • Sem ${exam.semester}'
                        '${exam.courseCode.isNotEmpty ? ' • ${exam.courseCode}' : ''}'
                        '${exam.clinic.isNotEmpty ? ' • ${exam.clinic}' : ''}',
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
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailRow('Exam Date', exam.examDate),
                  _DetailRow('Started', fmtTs(exam.examStartedAt)),
                  _DetailRow('Finished', fmtTs(exam.finishedAt)),
                  _DetailRow(
                    'Assistant Staff',
                    exam.assistantStaffName.isEmpty ? '—' : exam.assistantStaffName,
                  ),
                  _DetailRow(
                    'Diagnosis Confirmed By',
                    exam.diagnosisConfirmedBy.isEmpty ? '—' : exam.diagnosisConfirmedBy,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Access ${exam.accessScore.toStringAsFixed(2)} • C&S ${exam.cleaningShapingScore.toStringAsFixed(2)} • Cone ${exam.masterConeScore.toStringAsFixed(2)} • Obt ${exam.obturationScore.toStringAsFixed(2)} • Inf ${exam.infectionControlScore.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onReview,
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Review Rubric'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                    onPressed: onApprove,
                    icon: const Icon(Icons.verified, size: 18),
                    label: const Text('Approve Exam'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 145,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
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
