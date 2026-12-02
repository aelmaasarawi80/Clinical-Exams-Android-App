class StaffMember {
  final String staffId;
  final String name;
  final String email;
  final String role; // 'admin' or 'examiner'
  final bool isOfflineMode;

  const StaffMember({
    required this.staffId,
    required this.name,
    required this.email,
    this.role = 'examiner',
    this.isOfflineMode = false,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  Map<String, dynamic> toJson() => {
        'staff_id': staffId,
        'name': name,
        'email': email,
        'role': role,
        'is_offline_mode': isOfflineMode,
      };

  factory StaffMember.fromJson(Map<String, dynamic> json) {
    return StaffMember(
      staffId: (json['staff_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      role: (json['role'] ?? 'examiner').toString(),
      isOfflineMode: json['is_offline_mode'] == true,
    );
  }
}
