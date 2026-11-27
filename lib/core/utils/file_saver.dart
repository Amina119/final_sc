import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../network/api_client.dart';

/// Lets the user choose where to save a server-generated file.
/// Returns false if the user cancelled.
Future<bool> saveDownloadedFile(DownloadedFile file) async {
  final uri = await FilePicker.saveFile(
    fileName: file.fileName,
    bytes: file.bytes,
    mimeType: _mimeType(file.fileName),
  );
  return uri != null;
}

/// Opens the system share sheet (WhatsApp, e-mail, Drive…).
Future<void> shareDownloadedFile(DownloadedFile file) async {
  final dir = await getTemporaryDirectory();
  final path = '${dir.path}${Platform.pathSeparator}${file.fileName}';
  await File(path).writeAsBytes(file.bytes, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(path, mimeType: _mimeType(file.fileName))],
    subject: file.fileName,
  ));
}

String _mimeType(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.xlsx')) {
    return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  }
  return 'application/octet-stream';
}
