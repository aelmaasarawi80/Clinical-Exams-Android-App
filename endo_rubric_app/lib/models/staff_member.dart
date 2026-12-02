class StaffMember {
  final String staffId;
  final String name;
  final String email;
  final String role; // 'assistant', 'examiner', or 'admin'
  final bool isOfflineMode;

  const StaffMember({
    required this.staffId,
    required this.name,
    required this.email,
    this.role = 'examiner',
    this.isOfflineMode = false,
  });

  String get normalizedRole {
    final r = role.trim().toLowerCase();
    if (r.contains('assist')) return 'assistant';
    if (r.contains('admin') || r.contains('coord')) return 'admin';
    return 'examiner';
  }

  bool get isAssistant => normalizedRole == 'assistant';
  bool get isExaminer => normalizedRole == 'examiner';
  bool get isAdmin => normalizedRole == 'admin';
  bool get canApproveExams => isExaminer || isAdmin;

  String get roleDisplayName {
    switch (normalizedRole) {
      case 'assistant':
        return 'Assistant Staff';
      case 'admin':
        return 'Coordinator';
      default:
        return 'Examiner';
    }
  }

  Map<String, dynamic> toJson() => {
        'staff_id': staffId,
        'name': name,
        'email': email.trim().toLowerCase(),
        'role': normalizedRole,
        'is_offline_mode': isOfflineMode,
      };

  Map<String, dynamic> toDbMap() => {
        'email': email.trim().toLowerCase(),
        'staff_id': staffId,
        'name': name.trim(),
        'role': normalizedRole,
      };

  factory StaffMember.fromJson(Map<String, dynamic> json) {
    return StaffMember(
      staffId: (json['staff_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString().trim().toLowerCase(),
      role: (json['role'] ?? 'examiner').toString(),
      isOfflineMode: json['is_offline_mode'] == true,
    );
  }
}
