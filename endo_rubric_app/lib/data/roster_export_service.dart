import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/rubric_exam.dart';
import '../models/student.dart';

class RosterImportResult {
  final List<StudentRecord> students;
  final int skippedRows;
  final String fileName;

  const RosterImportResult({
    required this.students,
    required this.skippedRows,
    required this.fileName,
  });
}

class RosterExportService {
  static Future<RosterImportResult?> pickAndImportRoster({
    required int defaultSemester,
    String defaultCourseCode = '',
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final picked = result.files.first;
    final fileName = picked.name;
    final ext = p.extension(fileName).toLowerCase();

    List<List<String>> rows;
    if (ext == '.xlsx') {
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null) return null;
      final excel = Excel.decodeBytes(bytes);
      if (excel.tables.isEmpty) return null;
      final sheet = excel.tables.values.first;
      rows = sheet.rows
          .map(
            (r) => r.map((cell) => (cell?.value?.toString() ?? '').trim()).toList(),
          )
          .toList();
    } else {
      final String content;
      if (picked.bytes != null) {
        content = utf8.decode(picked.bytes!, allowMalformed: true);
      } else if (picked.path != null) {
        content = await File(picked.path!).readAsString();
      } else {
        return null;
      }
      final parsed = const CsvToListConverter(eol: '\n').convert(
        content.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
      );
      rows = parsed
          .map((r) => r.map((c) => c.toString().trim()).toList())
          .toList();
    }

    if (rows.isEmpty) {
      return RosterImportResult(
        students: const [],
        skippedRows: 0,
        fileName: fileName,
      );
    }

    final firstRow = rows.first.map((h) => h.toLowerCase()).toList();
    int idIdx = _findCol(firstRow, ['student_id', 'student id', 'id', 'code']);
    int nameIdx = _findCol(firstRow, ['student_name', 'student name', 'name', 'full name']);
    int semIdx = _findCol(firstRow, ['semester', 'sem']);
    int courseIdx = _findCol(firstRow, ['course_code', 'course code', 'course']);
    int clinicIdx = _findCol(firstRow, ['clinic']);
    int unitIdx = _findCol(firstRow, ['unit']);

    bool hasHeader = idIdx != -1 || nameIdx != -1;
    if (!hasHeader) {
      idIdx = 0;
      nameIdx = 1;
      semIdx = rows.first.length > 2 ? 2 : -1;
    } else {
      if (idIdx == -1) idIdx = 0;
      if (nameIdx == -1) nameIdx = idIdx == 0 ? 1 : 0;
    }

    final startRow = hasHeader ? 1 : 0;
    final now = DateTime.now().toUtc().toIso8601String();
    final students = <StudentRecord>[];
    int skipped = 0;

    for (int i = startRow; i < rows.length; i++) {
      final row = rows[i];
      if (row.every((c) => c.isEmpty)) continue;

      final id = _cell(row, idIdx);
      final name = _cell(row, nameIdx);
      if (id.isEmpty || name.isEmpty) {
        skipped++;
        continue;
      }

      final semText = _cell(row, semIdx).replaceAll(RegExp(r'[^0-9]'), '');
      final parsedSem = int.tryParse(semText);
      final semester = (parsedSem == 8 || parsedSem == 9 || parsedSem == 10)
          ? parsedSem!
          : defaultSemester;

      students.add(
        StudentRecord(
          studentId: id,
          studentName: name,
          semester: semester,
          courseCode: _cell(row, courseIdx).isNotEmpty
              ? _cell(row, courseIdx)
              : defaultCourseCode,
          clinic: _cell(row, clinicIdx),
          unit: _cell(row, unitIdx),
          updatedAt: now,
        ),
      );
    }

    return RosterImportResult(
      students: students,
      skippedRows: skipped,
      fileName: fileName,
    );
  }

  static int _findCol(List<String> headers, List<String> candidates) {
    for (final c in candidates) {
      final exact = headers.indexOf(c);
      if (exact != -1) return exact;
    }
    for (int i = 0; i < headers.length; i++) {
      for (final c in candidates) {
        if (headers[i].contains(c)) return i;
      }
    }
    return -1;
  }

  static String _cell(List<String> row, int idx) {
    if (idx < 0 || idx >= row.length) return '';
    return row[idx].trim();
  }

  static String _fmtTs(String iso) {
    if (iso.trim().isEmpty) return '';
    try {
      return DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  static List<String> get _exportHeaders => const [
        'Student ID',
        'Student Name',
        'Semester',
        'Course Code',
        'Clinic',
        'Unit',
        'Exam Date',
        'Status',
        'Exam Started At',
        'Diagnosis Confirmed By',
        'Assigned Examiner',
        'Assistant Staff',
        'Finished At',
        'Approved By',
        'Approved At',
        'Canals',
        'Canal Labels',
        'Access Cavity (/7)',
        'Cleaning & Shaping (/5)',
        'Master Cone (/2)',
        'Obturation (/2)',
        'Infection Control (/4)',
        'Final Total (/20)',
        'Deductions Applied',
        'Notes',
        'Radiograph Link',
      ];

  static Future<String> exportAndShareExcel({
    required List<RubricExam> exams,
    String label = 'All',
    Rect? sharePositionOrigin,
  }) async {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    final sheetName = 'Endo Grades';
    excel.rename(defaultSheet, sheetName);
    final sheet = excel[sheetName];

    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#0B2545'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    );

    for (int c = 0; c < _exportHeaders.length; c++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
      );
      cell.value = TextCellValue(_exportHeaders[c]);
      cell.cellStyle = headerStyle;
    }

    final sorted = List<RubricExam>.from(exams)
      ..sort((a, b) {
        final s = a.semester.compareTo(b.semester);
        if (s != 0) return s;
        return a.studentName.toLowerCase().compareTo(b.studentName.toLowerCase());
      });

    for (int r = 0; r < sorted.length; r++) {
      final e = sorted[r];
      final rowIdx = r + 1;
      final values = <CellValue>[
        TextCellValue(e.studentId),
        TextCellValue(e.studentName),
        IntCellValue(e.semester),
        TextCellValue(e.courseCode),
        TextCellValue(e.clinic),
        TextCellValue(e.unit),
        TextCellValue(e.examDate),
        TextCellValue(e.statusLabel),
        TextCellValue(_fmtTs(e.examStartedAt)),
        TextCellValue(e.diagnosisConfirmedBy),
        TextCellValue(e.assignedExaminerName),
        TextCellValue(e.assistantStaffName),
        TextCellValue(_fmtTs(e.finishedAt)),
        TextCellValue(e.approvedBy),
        TextCellValue(_fmtTs(e.approvedAt)),
        IntCellValue(e.canalCount),
        TextCellValue(e.activeCanalLabelsText),
        DoubleCellValue(e.accessScore),
        DoubleCellValue(e.cleaningShapingScore),
        DoubleCellValue(e.masterConeScore),
        DoubleCellValue(e.obturationScore),
        DoubleCellValue(e.infectionControlScore),
        DoubleCellValue(e.finalTotal),
        TextCellValue(e.deductionsSummary),
        TextCellValue(e.notes),
        TextCellValue(
          e.radiographDriveUrl.isNotEmpty
              ? e.radiographDriveUrl
              : (e.radiographLocalPath.isNotEmpty ? 'Saved locally (pending sync)' : ''),
        ),
      ];
      for (int c = 0; c < values.length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx))
            .value = values[c];
      }
    }

    final bytes = excel.save();
    if (bytes == null) {
      throw Exception('Failed to generate Excel workbook.');
    }

    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final safeLabel = label.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final filePath = p.join(dir.path, 'MSA_Endo_Grades_${safeLabel}_$stamp.xlsx');
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [XFile(filePath)],
      subject: 'MSA Endodontics Clinical Exam Grades ($label)',
      sharePositionOrigin: sharePositionOrigin,
    );
    return filePath;
  }

  static Future<String> exportAndShareCsv({
    required List<RubricExam> exams,
    String label = 'All',
    Rect? sharePositionOrigin,
  }) async {
    final sorted = List<RubricExam>.from(exams)
      ..sort((a, b) {
        final s = a.semester.compareTo(b.semester);
        if (s != 0) return s;
        return a.studentName.toLowerCase().compareTo(b.studentName.toLowerCase());
      });

    final rows = <List<dynamic>>[
      _exportHeaders,
      ...sorted.map(
        (e) => [
          e.studentId,
          e.studentName,
          e.semester,
          e.courseCode,
          e.clinic,
          e.unit,
          e.examDate,
          e.statusLabel,
          _fmtTs(e.examStartedAt),
          e.diagnosisConfirmedBy,
          e.assignedExaminerName,
          e.assistantStaffName,
          _fmtTs(e.finishedAt),
          e.approvedBy,
          _fmtTs(e.approvedAt),
          e.canalCount,
          e.activeCanalLabelsText,
          e.accessScore.toStringAsFixed(2),
          e.cleaningShapingScore.toStringAsFixed(2),
          e.masterConeScore.toStringAsFixed(2),
          e.obturationScore.toStringAsFixed(2),
          e.infectionControlScore.toStringAsFixed(2),
          e.finalTotal.toStringAsFixed(2),
          e.deductionsSummary,
          e.notes,
          e.radiographDriveUrl.isNotEmpty
              ? e.radiographDriveUrl
              : (e.radiographLocalPath.isNotEmpty ? 'Saved locally (pending sync)' : ''),
        ],
      ),
    ];

    final csvString = const ListToCsvConverter().convert(rows);
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final safeLabel = label.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final filePath = p.join(dir.path, 'MSA_Endo_Grades_${safeLabel}_$stamp.csv');
    final file = File(filePath);
    await file.writeAsString(csvString, flush: true);

    await Share.shareXFiles(
      [XFile(filePath)],
      subject: 'MSA Endodontics Clinical Exam Grades CSV ($label)',
      sharePositionOrigin: sharePositionOrigin,
    );
    return filePath;
  }
}
