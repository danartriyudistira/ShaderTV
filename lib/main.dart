import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syntetika_tv_common/syntetika_tv_common.dart';
import 'screen.dart';

void main() async {
  await TvApp.initialize();
  runApp(const ProviderScope(child: ShaderTVApp()));
}

class ShaderTVApp extends StatelessWidget {
  const ShaderTVApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: ShaderScreen(),
      ),
    );
  }
}
