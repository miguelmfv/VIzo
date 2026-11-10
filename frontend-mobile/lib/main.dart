// lib/main.dart

import 'package:face_app/features/auth/auth_gate.dart';
import 'package:flutter/material.dart';
import 'shared/themes/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VizoApp());
}

class VizoApp extends StatelessWidget {
  const VizoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vizo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      // O portão de sessão é a raiz: ele decide entre login e app, e reage
      // ao 401 devolvendo o usuário ao login de qualquer lugar.
      home: const AuthGate(),
    );
  }
}
