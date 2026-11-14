import 'package:flutter/material.dart';

import 'core/auth/app_services.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_gate.dart';
import 'data/mock_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppServices.use(AppServices.create());

  // Setiap pengiriman dari server mengatur mulai atau berhentinya pelacakan,
  // dan data hasil antrean ikut menyelaraskan alur lokal.
  FlowState.onSynced = AppServices.I.tracking.onShipment;
  AppServices.I.outbox.onShipment = FlowState.sync;

  await AppServices.I.outbox.initialize();

  runApp(const LogiTrackApp());
}

class LogiTrackApp extends StatelessWidget {
  const LogiTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LogiTrack',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AuthGate(),
    );
  }
}
