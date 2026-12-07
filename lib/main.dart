import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'ui/mission_control.dart';

void main() {
  runApp(
    const ProviderScope(
      child: HumanAgentApp(),
    ),
  );
}

class HumanAgentApp extends StatelessWidget {
  const HumanAgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Human Agent Protocol',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8F7F2),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        fontFamily: 'monospace',
        useMaterial3: true,
      ),
      home: const MissionControl(),
    );
  }
}
