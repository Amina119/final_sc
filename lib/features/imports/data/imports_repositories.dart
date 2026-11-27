import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/paginated.dart';
import '../../../core/utils/json.dart';
import '../domain/imports_repository.dart';
import 'import_models.dart';

class ImportsApiRepository implements ImportsRepository {
  ImportsApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<ImportPreview> preview({
    required ImportType type,
    required List<int> bytes,
    required String fileName,
  }) async =>
      ImportPreview.fromJson(asJson(await _api.upload(
        '/imports/preview',
        fields: {'type': type.name},
        fileField: 'file',
        bytes: bytes,
        fileName: fileName,
      )));

  @override
  Future<ImportResult> confirm(String previewId) async => ImportResult.fromJson(
      asJson(await _api.post('/imports/$previewId/confirm')));

  @override
  Future<void> cancel(String previewId) => _api.delete('/imports/$previewId');

  @override
  Future<Paginated<ImportRecord>> history({
    ImportType? type,
    int page = 1,
    int perPage = 20,
  }) async =>
      Paginated.fromJson(
          await _api.get('/imports',
              query: {'type': type?.name, 'page': page, 'per_page': perPage}),
          ImportRecord.fromJson);

  @override
  Future<DownloadedFile> template(ImportType type) => _api.download(
        '/imports/templates/${type.name}',
        fallbackFileName: '${type.name}_template.xlsx',
      );
}

class ImportsMockRepository implements ImportsRepository {
  ImportsMockRepository(this._db);
  final MockDb _db;

  @override
  Future<ImportPreview> preview({
    required ImportType type,
    required List<int> bytes,
    required String fileName,
  }) async {
    await _db.delay();
    final rows = type == ImportType.students ? _studentRows() : _paymentRows();
    final ok = rows.where((r) => r['status'] == 'ok').length;
    final preview = {
      'preview_id': _db.randomHex(8).toLowerCase(),
      'type': type.name,
      'file_name': fileName,
      'rows_total': rows.length,
      'rows_ok': ok,
      'rows_rejected': rows.length - ok,
      'rows': rows,
      'expires_at': toApiDateTime(DateTime.now().add(const Duration(minutes: 30))),
    };
    _db.previews[preview['preview_id'] as String] = preview;
    return ImportPreview.fromJson(preview);
  }

  List<Json> _studentRows() {
    final base = 2000 + _db.nextId();
    return [
      for (var i = 0; i < 5; i++)
        {
          'row': i + 2,
          'status': 'ok',
          'data': {
            'matricule': 'ICTU2025${base + i}',
            'full_name': 'New Student ${i + 1}',
            'level': 'Level 1',
            'speciality': 'SWE',
            'group': 'L1 SWE A',
          },
        },
      {
        'row': 7,
        'status': 'error',
        'data': {'matricule': 'ICTU20241001', 'full_name': 'Duplicate', 'level': 'Level 1', 'speciality': 'SWE', 'group': 'L1 SWE A'},
        'errors': ['matricule already exists'],
      },
      {
        'row': 8,
        'status': 'error',
        'data': {'matricule': 'ICTU2025${base + 9}', 'full_name': 'Unknown Group', 'level': 'Level 1', 'speciality': 'SWE', 'group': 'Z9'},
        'errors': ['unknown group'],
      },
    ];
  }

  List<Json> _paymentRows() {
    final today = toApiDate(_db.today);
    return [
      for (var i = 0; i < 6; i++)
        {
          'row': i + 2,
          'status': 'ok',
          'data': {
            'matricule': _db.students[i * 3]['matricule'],
            'amount': 50000,
            'payment_date': today,
            'receipt_no': 'R-${6000 + _db.nextId()}',
          },
        },
      {
        'row': 8,
        'status': 'error',
        'data': {'matricule': 'XX999', 'amount': 50000, 'payment_date': today, 'receipt_no': 'R-6100'},
        'errors': ['unknown matricule'],
      },
      {
        'row': 9,
        'status': 'error',
        'data': {'matricule': _db.students[1]['matricule'], 'payment_date': today, 'receipt_no': 'R-6101'},
        'errors': ['amount is required', 'receipt_no already used'],
      },
    ];
  }

  @override
  Future<ImportResult> confirm(String previewId) async {
    await _db.delay();
    final preview = _db.previews.remove(previewId) ?? _db.notFound('Preview');
    final okRows = (preview['rows'] as List).where((r) => r['status'] == 'ok');
    final importId = _db.nextId();
    for (final row in okRows) {
      final data = asJson(row['data']);
      if (preview['type'] == 'students') {
        _db.students.add({
          'id': _db.nextId(),
          'matricule': data['matricule'],
          'full_name': data['full_name'],
          'level_id': 1,
          'speciality_id': 1,
          'group_id': 1,
          'is_active': true,
          'amount_paid': 0,
        });
      } else {
        final student = _db.students.firstWhere((s) => s['matricule'] == data['matricule']);
        student['amount_paid'] = asInt(student['amount_paid']) + asInt(data['amount']);
        _db.payments.add({
          'id': _db.nextId(),
          'student_id': student['id'],
          'amount': data['amount'],
          'payment_date': data['payment_date'],
          'receipt_no': data['receipt_no'],
          'import_id': importId,
        });
      }
    }
    _db.imports.insert(0, {
      'id': importId,
      'import_type': preview['type'],
      'file_name': preview['file_name'],
      'uploaded_by': _db.currentUserRef,
      'rows_ok': preview['rows_ok'],
      'rows_rejected': preview['rows_rejected'],
      'created_at': toApiDateTime(DateTime.now()),
    });
    return ImportResult.fromJson({
      'import_id': importId,
      'rows_saved': preview['rows_ok'],
      'rows_rejected': preview['rows_rejected'],
    });
  }

  @override
  Future<void> cancel(String previewId) async {
    await _db.delay();
    _db.previews.remove(previewId);
  }

  @override
  Future<Paginated<ImportRecord>> history({ImportType? type, int page = 1, int perPage = 20}) async {
    await _db.delay();
    final rows = _db.imports.where((i) => type == null || i['import_type'] == type.name).toList();
    return Paginated.fromJson(_db.pageOf(rows, page, perPage), ImportRecord.fromJson);
  }

  @override
  Future<DownloadedFile> template(ImportType type) async {
    await _db.delay();
    return _db.fakeFile('${type.name}_template.xlsx');
  }
}
