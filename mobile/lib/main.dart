import 'package:flutter/material.dart';

import 'app.dart';
import 'services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Services.init();
  final s = Services.instance;
  s.updateDiscovery();
  // Pair once, then reconnect automatically on launch.
  s.connection.resume();
  runApp(const RabtApp());
}
