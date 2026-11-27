import '../../../core/network/api_client.dart';
import '../../../core/network/paginated.dart';
import '../data/import_models.dart';

/// Two-step import: upload → server preview → confirm or cancel.
abstract class ImportsRepository {
  Future<ImportPreview> preview({
    required ImportType type,
    required List<int> bytes,
    required String fileName,
  });
  Future<ImportResult> confirm(String previewId);
  Future<void> cancel(String previewId);
  Future<Paginated<ImportRecord>> history({
    ImportType? type,
    int page = 1,
    int perPage = 20,
  });
  Future<DownloadedFile> template(ImportType type);
}
