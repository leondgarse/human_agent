import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/shell.dart';
import 'ui/theme.dart';

void main() {
  runApp(const ProviderScope(child: HumanAgentApp()));
}

class HumanAgentApp extends StatelessWidget {
  const HumanAgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Human Skills',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Phone-first layout: on wide windows keep a phone-width column.
      builder: (context, child) => ColoredBox(
        color: const Color(0xFFECECE6),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: child,
          ),
        ),
      ),
      home: const AppShell(),
    );
  }
}
