import 'package:flutter/material.dart';

import '../../data/roster_export_service.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _urlCtrl;
  late TextEditingController _secretCtrl;
  late TextEditingController _sem8CodesCtrl;
  late TextEditingController _sem9CodesCtrl;
  late TextEditingController _sem10CodesCtrl;
  late TextEditingController _clinicsCtrl;

  int? _exportSemester;
  bool _testingConnection = false;
  String? _connectionMessage;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _urlCtrl = TextEditingController(text: s.scriptUrl);
    _secretCtrl = TextEditingController(text: s.apiSecret);
    final codes = s.courseCodesBySemester;
    _sem8CodesCtrl = TextEditingController(text: (codes[8] ?? const []).join(', '));
    _sem9CodesCtrl = TextEditingController(text: (codes[9] ?? const []).join(', '));
    _sem10CodesCtrl = TextEditingController(text: (codes[10] ?? const []).join(', '));
    _clinicsCtrl = TextEditingController(text: s.clinicPresets.join(', '));
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _secretCtrl.dispose();
    _sem8CodesCtrl.dispose();
    _sem9CodesCtrl.dispose();
    _sem10CodesCtrl.dispose();
    _clinicsCtrl.dispose();
    super.dispose();
  }

  Future<void> _testAndSaveCloud() async {
    setState(() {
      _testingConnection = true;
      _connectionMessage = null;
    });
    try {
      final res = await widget.controller.testCloudConnection(
        url: _urlCtrl.text,
        secret: _secretCtrl.text,
      );
      if (mounted) {
        setState(() {
          _connectionMessage =
              'Connected to "${res['spreadsheet_name']}" (${res['exam_count']} exams, ${res['student_count']} students).';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _connectionMessage = 'Error: $e');
      }
    } finally {
      if (mounted) setState(() => _testingConnection = false);
    }
  }

  Future<void> _savePresets() async {
    if (widget.controller.currentStaff?.isAdmin != true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.danger,
            content: Text('Only Admin / Coordinator can modify course codes and clinic rooms.'),
          ),
        );
      }
      return;
    }

    List<String> splitClean(String raw) =>
        raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

    await widget.controller.settings.saveCourseCodes({
      8: splitClean(_sem8CodesCtrl.text),
      9: splitClean(_sem9CodesCtrl.text),
      10: splitClean(_sem10CodesCtrl.text),
    });
    await widget.controller.settings.saveClinicPresets(splitClean(_clinicsCtrl.text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.success,
          content: Text('Course codes & clinic presets saved.'),
        ),
      );
    }
  }

  Rect _shareOriginRect(BuildContext btnContext) {
    final box = btnContext.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.size.width > 0 && box.size.height > 0) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    final size = MediaQuery.sizeOf(context);
    return Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1);
  }

  Future<void> _exportGrades({
    required bool excel,
    required Rect shareOrigin,
  }) async {
    final exams = widget.controller.exams.where((e) {
      if (_exportSemester != null && e.semester != _exportSemester) return false;
      return true;
    }).toList();

    if (exams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No exams available to export.')),
      );
      return;
    }
    final label = _exportSemester != null ? 'Sem$_exportSemester' : 'AllSemesters';
    try {
      if (excel) {
        await RosterExportService.exportAndShareExcel(
          exams: exams,
          label: label,
          sharePositionOrigin: shareOrigin,
        );
      } else {
        await RosterExportService.exportAndShareCsv(
          exams: exams,
          label: label,
          sharePositionOrigin: shareOrigin,
        );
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

    return Scaffold(
      appBar: AppBar(title: const Text('Settings, Sync & Export')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Master Grade Sheet Export
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.table_view_outlined, color: AppTheme.navy),
                          SizedBox(width: 8),
                          Text(
                            'Master Grade Sheet Export',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Export all ${ctrl.exams.length} stored exams (including section breakdown, deductions, examiners, and radiograph Drive links).',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        children: [null, 8, 9, 10].map((sem) {
                          return ChoiceChip(
                            label: Text(sem == null ? 'All Semesters' : 'Sem $sem'),
                            selected: _exportSemester == sem,
                            onSelected: (_) => setState(() => _exportSemester = sem),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Builder(
                              builder: (btnCtx) => FilledButton.icon(
                                onPressed: () => _exportGrades(
                                  excel: true,
                                  shareOrigin: _shareOriginRect(btnCtx),
                                ),
                                icon: const Icon(Icons.grid_on),
                                label: const Text('Export Excel (.xlsx)'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Builder(
                              builder: (btnCtx) => OutlinedButton.icon(
                                onPressed: () => _exportGrades(
                                  excel: false,
                                  shareOrigin: _shareOriginRect(btnCtx),
                                ),
                                icon: const Icon(Icons.description_outlined),
                                label: const Text('Export CSV'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Google Sheets & Drive Sync
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.cloud_sync_outlined, color: AppTheme.teal),
                          SizedBox(width: 8),
                          Text(
                            'Google Sheets & Drive Sync',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Grades sync directly to your department Google Sheet and radiograph images upload to your Google Drive folder.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _urlCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Google Apps Script Web App URL',
                          hintText: 'https://script.google.com/macros/s/.../exec',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _secretCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Department API Secret',
                        ),
                      ),
                      if (_connectionMessage != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _connectionMessage!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _connectionMessage!.startsWith('Connected')
                                ? AppTheme.success
                                : AppTheme.danger,
                          ),
                        ),
                      ],
                      if (ctrl.lastSyncSummary != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Last sync: ${ctrl.lastSyncSummary}',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                        ),
                      ],
                      if (ctrl.lastSyncError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Sync notice: ${ctrl.lastSyncError}',
                          style: const TextStyle(fontSize: 12.5, color: AppTheme.danger),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _testingConnection ? null : _testAndSaveCloud,
                              child: Text(
                                _testingConnection ? 'Testing...' : 'Test & Save URL',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: ctrl.isSyncing
                                  ? null
                                  : () async {
                                      final ok = await ctrl.syncNow();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ok
                                                ? (ctrl.lastSyncSummary ?? 'Synced')
                                                : (ctrl.lastSyncError ?? 'Sync failed'),
                                          ),
                                        ),
                                      );
                                    },
                              icon: const Icon(Icons.sync),
                              label: Text(
                                ctrl.isSyncing
                                    ? 'Syncing...'
                                    : 'Sync Now (${ctrl.pendingSyncCount})',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Course Codes & Clinics Presets (Admin Only)
              Builder(
                builder: (_) {
                  final isAdmin = staff?.isAdmin == true;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.tune, color: AppTheme.navy),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Course Codes & Clinic Rooms',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                              ),
                              if (!isAdmin)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppTheme.border),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.lock_outline,
                                        size: 14,
                                        color: Color(0xFF475569),
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Admin Only',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isAdmin
                                ? 'Separate multiple values with commas.'
                                : 'Only Admin / Coordinator accounts can edit course codes and clinic rooms.',
                            style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _sem8CodesCtrl,
                            enabled: isAdmin,
                            readOnly: !isAdmin,
                            decoration: const InputDecoration(
                              labelText: 'Semester 8 Course Codes',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _sem9CodesCtrl,
                            enabled: isAdmin,
                            readOnly: !isAdmin,
                            decoration: const InputDecoration(
                              labelText: 'Semester 9 Course Codes',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _sem10CodesCtrl,
                            enabled: isAdmin,
                            readOnly: !isAdmin,
                            decoration: const InputDecoration(
                              labelText: 'Semester 10 Course Codes',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _clinicsCtrl,
                            enabled: isAdmin,
                            readOnly: !isAdmin,
                            decoration: const InputDecoration(
                              labelText: 'Clinic Rooms / Presets',
                            ),
                          ),
                          if (isAdmin) ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.tonal(
                                onPressed: _savePresets,
                                child: const Text('Save Presets'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),

              // Account Card
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.navy,
                    foregroundColor: Colors.white,
                    child: Text(
                      (staff?.name.isNotEmpty == true ? staff!.name[0] : 'S').toUpperCase(),
                    ),
                  ),
                  title: Text(
                    staff?.name ?? 'Examiner',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${staff?.roleDisplayName ?? 'Staff'}'
                    '${staff?.isOfflineMode == true ? ' (Offline Mode)' : ' • ${staff?.email ?? ''}'}'
                    '\nSynced staff directory: ${ctrl.staffDirectory.length} (${ctrl.examinersDirectory.length} examiners)',
                  ),
                  trailing: TextButton.icon(
                    onPressed: ctrl.logout,
                    icon: const Icon(Icons.logout, color: AppTheme.danger),
                    label: const Text(
                      'Sign Out',
                      style: TextStyle(color: AppTheme.danger),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
