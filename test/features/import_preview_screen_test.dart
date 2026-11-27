import 'package:final_sc/features/imports/data/import_models.dart';
import 'package:final_sc/features/imports/domain/imports_repository.dart';
import 'package:final_sc/features/imports/presentation/import_preview_screen.dart';
import 'package:final_sc/features/imports/presentation/imports_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_app.dart';

class MockImportsRepository extends Mock implements ImportsRepository {}

/// Pushes the preview from a host page so the pop result can be checked.
class _Host extends StatefulWidget {
  const _Host(this.preview);
  final ImportPreview preview;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Object? result = 'none';

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Text('result: $result'),
          ElevatedButton(
            onPressed: () async {
              final r = await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => ImportPreviewScreen(preview: widget.preview)),
              );
              setState(() => result = r);
            },
            child: const Text('open'),
          ),
        ]),
      );
}

void main() {
  late MockImportsRepository repo;
  final preview = ImportPreview.fromJson(importPreviewJson());

  setUp(() {
    repo = MockImportsRepository();
    when(() => repo.cancel(any())).thenAnswer((_) async {});
    when(() => repo.confirm(any())).thenAnswer(
        (_) async => const ImportResult(importId: 9, rowsSaved: 2, rowsRejected: 1));
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpScreen(tester, _Host(preview),
        overrides: [importsRepositoryProvider.overrideWithValue(repo)]);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('highlights rejected rows with their errors', (tester) async {
    await open(tester);

    expect(find.text('payments_nov.xlsx'), findsOneWidget);
    expect(find.text('2 OK'), findsOneWidget);
    expect(find.text('1 rejected'), findsOneWidget);
    expect(find.text('unknown matricule'), findsOneWidget);
    expect(find.text('amount: 50 000 FCFA'), findsWidgets);

    final errorCard = tester.widget<Card>(find.byKey(const Key('import_row_7')));
    final okCard = tester.widget<Card>(find.byKey(const Key('import_row_2')));
    final scheme = Theme.of(tester.element(find.byKey(const Key('import_row_7')))).colorScheme;
    expect(errorCard.color, scheme.errorContainer);
    expect(okCard.color, isNull);

    await tester.tap(find.text('Show rejected rows only'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import_row_2')), findsNothing);
    expect(find.byKey(const Key('import_row_7')), findsOneWidget);
  });

  testWidgets('confirm saves the valid rows and returns true', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('import_confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Confirm import'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();

    verify(() => repo.confirm('b2f1c0e4')).called(1);
    verifyNever(() => repo.cancel(any()));
    expect(find.text('result: true'), findsOneWidget);
  });

  testWidgets('cancel discards the preview and returns false', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('import_cancel')));
    await tester.pumpAndSettle();

    verify(() => repo.cancel('b2f1c0e4')).called(1);
    verifyNever(() => repo.confirm(any()));
    expect(find.text('result: false'), findsOneWidget);
  });
}
