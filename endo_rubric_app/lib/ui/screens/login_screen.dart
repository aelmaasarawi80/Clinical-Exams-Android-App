import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final AppController controller;

  const LoginScreen({super.key, required this.controller});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _offlineNameCtrl = TextEditingController();
  bool _useOfflineMode = false;
  String _offlineRole = 'assistant'; // 'assistant' or 'examiner'
  bool _isBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _useOfflineMode = !widget.controller.isCloudConfigured;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pinCtrl.dispose();
    _offlineNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      if (_useOfflineMode) {
        await widget.controller.loginOfflineLocal(
          examinerName: _offlineNameCtrl.text,
          role: _offlineRole,
        );
      } else {
        await widget.controller.loginOnlineOrCached(
          email: _emailCtrl.text,
          pin: _pinCtrl.text,
        );
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _openCloudConfigDialog() async {
    final urlCtrl = TextEditingController(text: widget.controller.settings.scriptUrl);
    final secretCtrl = TextEditingController(text: widget.controller.settings.apiSecret);
    bool testing = false;
    String? statusMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Connect Google Sheets Backend'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paste the deployed Google Apps Script Web App URL and your Department Secret.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Apps Script Web App URL',
                    hintText: 'https://script.google.com/macros/s/.../exec',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: secretCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Department API Secret',
                  ),
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    statusMsg!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: statusMsg!.startsWith('Connected')
                          ? AppTheme.success
                          : AppTheme.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: testing ? null : () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDlgState(() {
                        testing = true;
                        statusMsg = null;
                      });
                      try {
                        final res = await widget.controller.testCloudConnection(
                          url: urlCtrl.text,
                          secret: secretCtrl.text,
                        );
                        setDlgState(() {
                          statusMsg =
                              'Connected to "${res['spreadsheet_name']}" (${res['staff_count']} staff, ${res['student_count']} students).';
                        });
                        if (mounted) {
                          setState(() => _useOfflineMode = false);
                        }
                      } catch (e) {
                        setDlgState(() => statusMsg = e.toString());
                      } finally {
                        setDlgState(() => testing = false);
                      }
                    },
              child: Text(testing ? 'Testing...' : 'Test & Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: AppTheme.navy,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.medical_services_outlined,
                              color: AppTheme.gold,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'MSA Endodontics',
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.navy,
                                  ),
                                ),
                                Text(
                                  'Clinical Grading Rubric • Semesters 8, 9 & 10',
                                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.cloud_outlined),
                            label: Text('Staff Sign In'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.offline_bolt_outlined),
                            label: Text('Offline Start'),
                          ),
                        ],
                        selected: {_useOfflineMode},
                        onSelectionChanged: (v) => setState(() {
                          _useOfflineMode = v.first;
                          _error = null;
                        }),
                      ),
                      const SizedBox(height: 18),
                      if (!_useOfflineMode) ...[
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Staff Email',
                            hintText: 'name@msa.edu.eg',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pinCtrl,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Staff PIN',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                          onSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _openCloudConfigDialog,
                            icon: Icon(
                              widget.controller.isCloudConfigured
                                  ? Icons.check_circle_outline
                                  : Icons.settings_outlined,
                              size: 18,
                            ),
                            label: Text(
                              widget.controller.isCloudConfigured
                                  ? 'Google Sheets Connected (Edit)'
                                  : 'Configure Google Sheets URL',
                            ),
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'Choose your role to grade or test offline. Role is pulled automatically from Google Sheets when signed in online.',
                          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'assistant',
                              icon: Icon(Icons.badge_outlined),
                              label: Text('Assistant Staff'),
                            ),
                            ButtonSegment(
                              value: 'examiner',
                              icon: Icon(Icons.verified_outlined),
                              label: Text('Examiner'),
                            ),
                          ],
                          selected: {_offlineRole},
                          onSelectionChanged: (v) => setState(() => _offlineRole = v.first),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _offlineNameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: _offlineRole == 'assistant'
                                ? 'Assistant Staff Name'
                                : 'Examiner Name',
                            hintText: 'e.g. Dr. Mohamed Ahmed',
                            prefixIcon: const Icon(Icons.person_outline),
                          ),
                          onSubmitted: (_) => _submit(),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppTheme.danger, fontSize: 12.5),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _isBusy ? null : _submit,
                        child: _isBusy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _useOfflineMode ? 'Continue Offline' : 'Sign In',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
