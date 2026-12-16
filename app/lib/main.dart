import 'package:flutter/material.dart';

import 'app_services.dart';
import 'platform/bootstrap.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await bootstrap();
  runApp(ServicesScope(services: services, child: const DiVisitApp()));
}
