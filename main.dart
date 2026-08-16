import 'package:flutter/material.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const CrmAutoDialerApp());
}

class CrmAutoDialerApp extends StatelessWidget {
  const CrmAutoDialerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CRM Auto-Dialer',
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      // Auth (login/signup) is PLANNED, not implemented yet — see
      // README "Next engineering task". App opens straight to the
      // outreach-lists home screen for now so Phase 1 import/validation
      // work is directly testable.
      home: const HomeScreen(),
    );
  }
}
