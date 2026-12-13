import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'app_controller.dart';
import 'core/api_client.dart';
import 'core/db.dart';
import 'data/geo_repository.dart';
import 'data/kandang_repository.dart';
import 'data/magma_repository.dart';
import 'services/location_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  final store = await LocalStore.open();
  final notif = NotificationService();
  await notif.init();
  final api = ApiClient();
  final app = AppController(
    store: store,
    kandangRepo: KandangRepository(store),
    magma: MagmaRepository(api),
    geo: GeoRepository(api, store),
    notif: notif,
    location: LocationService(),
  );
  await app.init();
  runApp(ProviderScope(
    overrides: [appProvider.overrideWithValue(app)],
    child: const SigapApp(),
  ));
}
