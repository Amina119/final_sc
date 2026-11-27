import '../../../core/mock/mock_db.dart';
import '../../../core/network/api_client.dart';
import '../domain/reports_repository.dart';
import 'report_models.dart';

class ReportsApiRepository implements ReportsRepository {
  ReportsApiRepository(this._api);
  final ApiClient _api;

  @override
  Future<DownloadedFile> download(ReportQuery query) => _api.download(
        '/reports/${query.type.apiValue}',
        query: query.toQuery(),
        fallbackFileName: query.fallbackFileName,
      );
}

class ReportsMockRepository implements ReportsRepository {
  ReportsMockRepository(this._db);
  final MockDb _db;

  @override
  Future<DownloadedFile> download(ReportQuery query) async {
    await _db.delay();
    return _db.fakeFile(query.fallbackFileName);
  }
}
