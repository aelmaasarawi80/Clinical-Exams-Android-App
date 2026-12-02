import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/staff_member.dart';

class AppSettings {
  static const _keyScriptUrl = 'script_url';
  static const _keyApiSecret = 'api_secret';
  static const _keyCurrentStaff = 'current_staff';
  static const _keyCachedLogins = 'cached_logins';
  static const _keyLastSync = 'last_sync_iso';
  static const _keyCourseCodes = 'course_codes_map';
  static const _keyClinics = 'clinic_presets';
  static const _keyStudentsDirty = 'students_dirty_sync';

  static const Map<int, List<String>> defaultCourseCodes = {
    8: ['RES422', 'RES422z'],
    9: ['RES532', 'RES532n', 'RES532z'],
    10: ['RES542', 'RES542n', 'RES542z'],
  };

  static const List<String> defaultClinics = [
    'Clinic 1',
    'Clinic 2',
    'Clinic 3',
    'Clinic 4',
    'Clinic 5',
    'Clinic 6',
  ];

  final SharedPreferences _prefs;

  AppSettings(this._prefs);

  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(prefs);
  }

  String get scriptUrl => (_prefs.getString(_keyScriptUrl) ?? '').trim();
  String get apiSecret => (_prefs.getString(_keyApiSecret) ?? '').trim();
  bool get isCloudConfigured => scriptUrl.isNotEmpty && apiSecret.isNotEmpty;

  Future<void> saveCloudConfig({
    required String url,
    required String secret,
  }) async {
    await _prefs.setString(_keyScriptUrl, url.trim());
    await _prefs.setString(_keyApiSecret, secret.trim());
  }

  StaffMember? get currentStaff {
    final raw = _prefs.getString(_keyCurrentStaff);
    if (raw == null || raw.isEmpty) return null;
    try {
      return StaffMember.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCurrentStaff(StaffMember? staff) async {
    if (staff == null) {
      await _prefs.remove(_keyCurrentStaff);
    } else {
      await _prefs.setString(_keyCurrentStaff, jsonEncode(staff.toJson()));
    }
  }

  Future<void> cacheStaffCredential({
    required String email,
    required String pin,
    required StaffMember staff,
  }) async {
    final map = _getCachedCredentialsMap();
    map[email.trim().toLowerCase()] = {
      'pin': pin.trim(),
      'staff': staff.toJson(),
    };
    await _prefs.setString(_keyCachedLogins, jsonEncode(map));
  }

  StaffMember? tryOfflineLogin(String email, String pin) {
    final map = _getCachedCredentialsMap();
    final entry = map[email.trim().toLowerCase()];
    if (entry is Map && entry['pin'] == pin.trim() && entry['staff'] is Map) {
      return StaffMember.fromJson(
        Map<String, dynamic>.from(entry['staff'] as Map),
      );
    }
    return null;
  }

  Map<String, dynamic> _getCachedCredentialsMap() {
    final raw = _prefs.getString(_keyCachedLogins);
    if (raw == null || raw.isEmpty) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  String get lastSyncIso => _prefs.getString(_keyLastSync) ?? '';
  Future<void> setLastSyncIso(String iso) => _prefs.setString(_keyLastSync, iso);

  bool get studentsDirtySync => _prefs.getBool(_keyStudentsDirty) ?? false;
  Future<void> setStudentsDirtySync(bool dirty) =>
      _prefs.setBool(_keyStudentsDirty, dirty);

  Map<int, List<String>> get courseCodesBySemester {
    final raw = _prefs.getString(_keyCourseCodes);
    if (raw == null || raw.isEmpty) {
      return {
        for (final e in defaultCourseCodes.entries) e.key: List<String>.from(e.value),
      };
    }
    try {
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      List<String> parseFor(int sem) {
        final v = decoded[sem.toString()];
        if (v is List) {
          final cleaned = v.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
          if (cleaned.isNotEmpty) return cleaned;
        } else if (v is String && v.trim().isNotEmpty) {
          return v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        }
        return List<String>.from(defaultCourseCodes[sem]!);
      }

      return {8: parseFor(8), 9: parseFor(9), 10: parseFor(10)};
    } catch (_) {
      return {
        for (final e in defaultCourseCodes.entries) e.key: List<String>.from(e.value),
      };
    }
  }

  String defaultCourseCodeForSemester(int semester) {
    final list = courseCodesBySemester[semester] ?? defaultCourseCodes[8]!;
    return list.isNotEmpty ? list.first : '';
  }

  Future<void> saveCourseCodes(Map<int, List<String>> codes) async {
    final map = {
      for (final e in codes.entries)
        e.key.toString(): e.value.map((c) => c.trim()).where((c) => c.isNotEmpty).toList(),
    };
    await _prefs.setString(_keyCourseCodes, jsonEncode(map));
  }

  List<String> get clinicPresets {
    final list = _prefs.getStringList(_keyClinics);
    if (list == null || list.isEmpty) return List<String>.from(defaultClinics);
    return list;
  }

  Future<void> saveClinicPresets(List<String> clinics) async {
    final cleaned = clinics.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    await _prefs.setStringList(_keyClinics, cleaned);
  }
}
