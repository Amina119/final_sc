import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );

  // "Remember me": reuse a still-valid token from secure storage.
  final session = container.read(sessionProvider.notifier);
  await session.restore();
  if (container.read(appConfigProvider).useMock && session.user != null) {
    container.read(mockDbProvider).currentUserId = session.user!.id;
  }

  runApp(UncontrolledProviderScope(
    container: container,
    child: const CampusPassApp(),
  ));
}
