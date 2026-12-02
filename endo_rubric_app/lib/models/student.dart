class StudentRecord {
  final String studentId;
  final String studentName;
  final int semester; // 8, 9, or 10
  final String courseCode;
  final String clinic;
  final String unit;
  final String updatedAt;

  const StudentRecord({
    required this.studentId,
    required this.studentName,
    required this.semester,
    this.courseCode = '',
    this.clinic = '',
    this.unit = '',
    this.updatedAt = '',
  });

  String get compositeKey => '${studentId.trim()}|$semester';

  StudentRecord copyWith({
    String? studentId,
    String? studentName,
    int? semester,
    String? courseCode,
    String? clinic,
    String? unit,
    String? updatedAt,
  }) {
    return StudentRecord(
      studentId: studentId ?? this.studentId,
      studentName: studentName ?? this.studentName,
      semester: semester ?? this.semester,
      courseCode: courseCode ?? this.courseCode,
      clinic: clinic ?? this.clinic,
      unit: unit ?? this.unit,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'composite_key': compositeKey,
        'student_id': studentId.trim(),
        'student_name': studentName.trim(),
        'semester': semester,
        'course_code': courseCode.trim(),
        'clinic': clinic.trim(),
        'unit': unit.trim(),
        'updated_at': updatedAt,
      };

  Map<String, dynamic> toApiJson() => {
        'student_id': studentId.trim(),
        'student_name': studentName.trim(),
        'semester': semester,
        'course_code': courseCode.trim(),
        'clinic': clinic.trim(),
        'unit': unit.trim(),
        'updated_at': updatedAt,
      };

  factory StudentRecord.fromMap(Map<String, dynamic> map) {
    return StudentRecord(
      studentId: (map['student_id'] ?? '').toString().trim(),
      studentName: (map['student_name'] ?? '').toString().trim(),
      semester: int.tryParse((map['semester'] ?? '8').toString()) ?? 8,
      courseCode: (map['course_code'] ?? '').toString().trim(),
      clinic: (map['clinic'] ?? '').toString().trim(),
      unit: (map['unit'] ?? '').toString().trim(),
      updatedAt: (map['updated_at'] ?? '').toString(),
    );
  }
}
