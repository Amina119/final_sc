import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../network/api_client.dart';
import '../utils/file_saver.dart';
import 'dialogs.dart';

/// Bottom sheet offering to save or share a server-generated file.
Future<void> offerFileActions(BuildContext context, DownloadedFile file) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(file.fileName),
            subtitle: Text('${(file.bytes.length / 1024).toStringAsFixed(1)} KB'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: Text(context.tr('save_to_device')),
            onTap: () async {
              Navigator.pop(sheetContext);
              try {
                final saved = await saveDownloadedFile(file);
                if (saved && context.mounted) showSnack(context, context.tr('file_saved'));
              } catch (e) {
                if (context.mounted) showErrorSnack(context, e);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: Text(context.tr('share')),
            onTap: () async {
              Navigator.pop(sheetContext);
              try {
                await shareDownloadedFile(file);
              } catch (e) {
                if (context.mounted) showErrorSnack(context, e);
              }
            },
          ),
        ]),
      ),
    );
