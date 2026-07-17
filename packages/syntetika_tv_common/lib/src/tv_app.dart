import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class TvApp {
  static Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  static ThemeData get darkTheme => ThemeData.dark();
}
