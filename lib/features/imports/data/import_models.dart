import '../../../core/models/refs.dart';
import '../../../core/utils/json.dart';

enum ImportType {
  students,
  payments;

  static ImportType? fromApi(Object? value) =>
      ImportType.values.where((t) => t.name == value).firstOrNull;
}

class ImportPreviewRow {
  const ImportPreviewRow({
    required this.row,
    required this.status,
    required this.data,
    this.errors = const [],
  });

  factory ImportPreviewRow.fromJson(Json json) => ImportPreviewRow(
        row: asInt(json['row']),
        status: asString(json['status']),
        data: asJson(json['data']),
        errors: asStringList(json['errors']),
      );

  final int row;
  final String status;
  final Json data;
  final List<String> errors;

  bool get isError => status != 'ok';
}

class ImportPreview {
  const ImportPreview({
    required this.previewId,
    required this.type,
    required this.fileName,
    required this.rowsTotal,
    required this.rowsOk,
    required this.rowsRejected,
    required this.rows,
    this.expiresAt,
  });

  factory ImportPreview.fromJson(Json json) => ImportPreview(
        previewId: asString(json['preview_id']),
        type: ImportType.fromApi(json['type']) ?? ImportType.students,
        fileName: asString(json['file_name']),
        rowsTotal: asInt(json['rows_total']),
        rowsOk: asInt(json['rows_ok']),
        rowsRejected: asInt(json['rows_rejected']),
        rows: asList(json['rows'], ImportPreviewRow.fromJson),
        expiresAt: asDateTime(json['expires_at']),
      );

  final String previewId;
  final ImportType type;
  final String fileName;
  final int rowsTotal;
  final int rowsOk;
  final int rowsRejected;
  final List<ImportPreviewRow> rows;
  final DateTime? expiresAt;
}

class ImportResult {
  const ImportResult({
    required this.importId,
    required this.rowsSaved,
    required this.rowsRejected,
  });

  factory ImportResult.fromJson(Json json) => ImportResult(
        importId: asInt(json['import_id']),
        rowsSaved: asInt(json['rows_saved']),
        rowsRejected: asInt(json['rows_rejected']),
      );

  final int importId;
  final int rowsSaved;
  final int rowsRejected;
}

class ImportRecord {
  const ImportRecord({
    required this.id,
    required this.importType,
    required this.fileName,
    required this.rowsOk,
    required this.rowsRejected,
    this.uploadedBy,
    this.createdAt,
  });

  factory ImportRecord.fromJson(Json json) => ImportRecord(
        id: asInt(json['id']),
        importType: ImportType.fromApi(json['import_type']),
        fileName: asString(json['file_name']),
        uploadedBy: PersonRef.maybe(json['uploaded_by']),
        rowsOk: asInt(json['rows_ok']),
        rowsRejected: asInt(json['rows_rejected']),
        createdAt: asDateTime(json['created_at']),
      );

  final int id;
  final ImportType? importType;
  final String fileName;
  final PersonRef? uploadedBy;
  final int rowsOk;
  final int rowsRejected;
  final DateTime? createdAt;
}
