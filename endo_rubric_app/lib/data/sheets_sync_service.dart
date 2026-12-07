import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/rubric_exam.dart';
import '../models/staff_member.dart';
import '../models/student.dart';
import 'radiograph_storage.dart';

class SheetsApiException implements Exception {
  final String message;
  SheetsApiException(this.message);

  @override
  String toString() => message;
}

/// Client for Google Apps Script Web App (Google Sheets + Google Drive).
/// Works on Android, iOS, and Flutter Web (Safari / Chrome PWA).
class SheetsSyncService {
  static const Duration _timeout = Duration(seconds: 40);

  Future<Map<String, dynamic>> _postAction({
    required String scriptUrl,
    required String apiSecret,
    required String action,
    Map<String, dynamic>? extra,
  }) async {
    final uri = Uri.tryParse(scriptUrl.trim());
    if (uri == null || !uri.hasScheme) {
      throw SheetsApiException('Invalid Google Apps Script URL.');
    }

    final body = <String, dynamic>{
      'api_secret': apiSecret.trim(),
      'action': action,
      if (extra != null) ...extra,
    };

    final client = http.Client();
    try {
      http.Response response;
      if (kIsWeb) {
        // On browsers (including iPhone/iPad Safari), sending text/plain avoids
        // CORS OPTIONS preflight (which Google Apps Script does not answer),
        // and the browser follows the 302 redirect to googleusercontent.com.
        response = await client
            .post(
              uri,
              headers: const {'Content-Type': 'text/plain; charset=utf-8'},
              body: jsonEncode(body),
            )
            .timeout(_timeout);
      } else {
        final request = http.Request('POST', uri)
          ..followRedirects = false
          ..headers['Content-Type'] = 'application/json; charset=utf-8'
          ..body = jsonEncode(body);

        final streamed = await client.send(request).timeout(_timeout);
        response = await http.Response.fromStream(streamed);

        int redirects = 0;
        while ((response.statusCode == 301 ||
                response.statusCode == 302 ||
                response.statusCode == 303 ||
                response.statusCode == 307) &&
            response.headers['location'] != null &&
            redirects < 5) {
          redirects++;
          final nextUri = Uri.parse(response.headers['location']!);
          response = await client.get(nextUri).timeout(_timeout);
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SheetsApiException(
          'Server returned HTTP ${response.statusCode}. Check your Apps Script deployment permissions ("Who has access: Anyone").',
        );
      }

      final dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        throw SheetsApiException(
          'Unexpected non-JSON response from Google Apps Script. Verify the Web App URL ends with /exec.',
        );
      }

      if (decoded is! Map<String, dynamic>) {
        throw SheetsApiException('Invalid JSON payload from server.');
      }
      if (decoded['ok'] != true) {
        throw SheetsApiException(
          (decoded['error'] ?? 'Unknown server error').toString(),
        );
      }
      return decoded;
    } on TimeoutException {
      throw SheetsApiException(
        'Connection timed out. Changes are safely saved offline.',
      );
    } on SheetsApiException {
      rethrow;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (e is http.ClientException ||
          msg.contains('socketexception') ||
          msg.contains('failed host lookup') ||
          msg.contains('xmlhttprequest') ||
          msg.contains('failed to fetch') ||
          msg.contains('network')) {
        throw SheetsApiException(
          'No internet connection. Changes are safely saved offline.',
        );
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> ping({
    required String scriptUrl,
    required String apiSecret,
  }) {
    return _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'ping',
    );
  }

  Future<StaffMember> login({
    required String scriptUrl,
    required String apiSecret,
    required String email,
    required String pin,
  }) async {
    final res = await _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'login',
      extra: {'email': email.trim(), 'pin': pin.trim()},
    );
    return StaffMember.fromJson(
      Map<String, dynamic>.from(res['staff'] as Map),
    );
  }

  Future<
      ({
        List<StaffMember> staff,
        List<StudentRecord> students,
        List<Map<String, dynamic>> rawExams,
      })> pullAll({
    required String scriptUrl,
    required String apiSecret,
  }) async {
    final res = await _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'pull_all',
    );

    final staff = ((res['staff'] as List?) ?? [])
        .whereType<Map>()
        .map((m) => StaffMember.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    final students = ((res['students'] as List?) ?? [])
        .whereType<Map>()
        .map((m) => StudentRecord.fromMap(Map<String, dynamic>.from(m)))
        .toList();

    final rawExams = ((res['exams'] as List?) ?? [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    return (staff: staff, students: students, rawExams: rawExams);
  }

  Future<void> syncStudents({
    required String scriptUrl,
    required String apiSecret,
    required List<StudentRecord> students,
  }) async {
    await _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'sync_students',
      extra: {'students': students.map((s) => s.toApiJson()).toList()},
    );
  }

  Future<Map<String, dynamic>> upsertExam({
    required String scriptUrl,
    required String apiSecret,
    required RubricExam exam,
  }) {
    return _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'upsert_exam',
      extra: {'exam': exam.toSheetsApiMap()},
    );
  }

  Future<void> deleteExam({
    required String scriptUrl,
    required String apiSecret,
    required String examId,
  }) async {
    await _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'delete_exam',
      extra: {'exam_id': examId},
    );
  }

  Future<void> deleteStudent({
    required String scriptUrl,
    required String apiSecret,
    required String studentId,
    required int semester,
  }) async {
    await _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'delete_student',
      extra: {'student_id': studentId, 'semester': semester},
    );
  }

  Future<({String fileId, String fileUrl})> uploadRadiograph({
    required String scriptUrl,
    required String apiSecret,
    required RubricExam exam,
    required String localFilePath,
  }) async {
    final bytes = await RadiographStorage.readBytes(localFilePath);
    if (bytes == null || bytes.isEmpty) {
      throw SheetsApiException('Local radiograph image file was not found.');
    }
    final base64Data = base64Encode(bytes);
    final lower = localFilePath.toLowerCase();
    final mimeType = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';

    final res = await _postAction(
      scriptUrl: scriptUrl,
      apiSecret: apiSecret,
      action: 'upload_radiograph',
      extra: {
        'exam_id': exam.examId,
        'student_id': exam.studentId,
        'student_name': exam.studentName,
        'semester': exam.semester,
        'mime_type': mimeType,
        'old_file_id': exam.radiographFileId,
        'base64_data': base64Data,
      },
    );

    return (
      fileId: (res['file_id'] ?? '').toString(),
      fileUrl: (res['file_url'] ?? '').toString(),
    );
  }
}
