import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/dialogs.dart';
import '../../students/data/student_models.dart';
import '../data/cards_repositories.dart';
import '../domain/cards_repository.dart';

final cardsRepositoryProvider = Provider<CardsRepository>((ref) {
  if (ref.watch(appConfigProvider).useMock) {
    return CardsMockRepository(ref.watch(mockDbProvider));
  }
  return CardsApiRepository(ref.watch(apiClientProvider));
});

const disableReasons = ['lost', 'stolen', 'damaged'];

/// Asks for a reason and confirmation, then disables the card.
/// Returns true when the card was disabled.
Future<bool> confirmAndDisableCard(
  BuildContext context,
  WidgetRef ref, {
  required StudentCard card,
  required String studentName,
}) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (context) => _DisableCardDialog(card: card, studentName: studentName),
  );
  if (reason == null || !context.mounted) return false;
  try {
    await ref.read(cardsRepositoryProvider).disable(card.id, reason: reason);
    if (context.mounted) showSnack(context, context.tr('card_disabled_done'));
    return true;
  } catch (e) {
    if (context.mounted) showErrorSnack(context, e);
    return false;
  }
}

class _DisableCardDialog extends StatefulWidget {
  const _DisableCardDialog({required this.card, required this.studentName});
  final StudentCard card;
  final String studentName;

  @override
  State<_DisableCardDialog> createState() => _DisableCardDialogState();
}

class _DisableCardDialogState extends State<_DisableCardDialog> {
  String _reason = disableReasons.first;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(context.tr('card_disable_title')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.tr('card_disable_message', {
          'uid': widget.card.cardUid,
          'name': widget.studentName,
        })),
        const SizedBox(height: 12),
        RadioGroup<String>(
          groupValue: _reason,
          onChanged: (v) => setState(() => _reason = v ?? _reason),
          child: Column(children: [
            for (final r in disableReasons)
              RadioListTile<String>(
                value: r,
                title: Text(context.tr('card_reason_$r')),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
          ]),
        ),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: scheme.error, foregroundColor: scheme.onError),
          onPressed: () => Navigator.pop(context, _reason),
          child: Text(context.tr('card_disable')),
        ),
      ],
    );
  }
}
